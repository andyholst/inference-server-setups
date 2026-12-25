#!/usr/bin/env bash
# setup-mlx-server.sh — install (or repair) the omarchy-mlx inference engine and the `mlx-server` picker.
#
# Engine: upstream omarchy-mlx (github.com/joshuaswarren/omarchy-mlx) — MLX on the Apple GPU through
# Mesa's Borealis/Aurora Vulkan driver on Omarchy (Apple Silicon Linux). What lands where:
#
#   ~/.local/share/mlx-omarchy/venv          the runtime (mlx + mlx_lm 0.31.3 + mlx_omarchy_serve)
#   ~/.local/bin/mlx-omarchy-serve            the memory-admission-checked OpenAI-compatible server
#                                             (also mlx-omarchy, mlx-omarchy-info, mlx-omarchy-chat,
#                                             mlx-omarchy-demo, omarchy-mlx-serve, mlx-omarchy-parakeet)
#   ~/.local/share/mlx-omarchy/scripts/vendor vendored qwen4_exp / qwen4_moe model packages for the
#                                             pinned mlx-lm line (the release installer skips them; without
#                                             them Qwen4-35B-A3B — model_type qwen4_moe — and SelfForge-35B
#                                             MLX — qwen4_exp — fail with "Model type ... not supported")
#   ~/.local/bin/mlx-server                   this repo's picker/launcher (scripts/mlx_server.py), pinned
#                                             to the omarchy-mlx venv; serves through mlx_lm server
#   ~/bin/mlx-server                          symlink to the above when ~/bin exists
#
# The [omarchy] pacman packages (omarchy-mlx / omarchy-mlx-vulkan 0.7.40-5) are retired when present:
# their private Honeykrisp ICD predates M5/Aurora and enumerates no GPU on an M5 Pro (use --keep-package
# to leave them installed, or --check to see what would be retired). The system vulkan-aurora ICD stays
# in use; the upstream release selects it on its own (no VK_ICD_FILENAMES override is set here).
#
# USAGE
#   ./setup-mlx-server.sh                 install/repair, then verify (idempotent)
#   ./setup-mlx-server.sh --check         report what is installed and what would change, install nothing
#   ./setup-mlx-server.sh --force         reinstall the release and the vendored Qwen4 models
#   ./setup-mlx-server.sh --keep-package  leave a preinstalled [omarchy] omarchy-mlx package alone
#   ./setup-mlx-server.sh --no-vendor     skip the vendored Qwen4 model packages
#   OMARCHY_MLX_VERSION=v0.7.58 ...       pin the upstream release (default v0.7.58; "latest" allowed)
#   MLX_SERVER_PORT=8090 ...              default port baked into the mlx-server shim
#   MLX_SERVER_PREFIX=...                 where mlx_server.py is installed (~/.local/share/mlx-server)
#   MLX_REQUIRED_TYPES=qwen4_moe,qwen4_exp  model types that must resolve (comma-separated)
#
# After it: `mlx-omarchy-serve serve <catalog id | HF repo | dir>` or `mlx-server --list`
set -uo pipefail

MODE=install; FORCE=0; KEEP_PACKAGE=0; VENDOR=1; PORT=${MLX_SERVER_PORT:-8090}
while [ $# -gt 0 ]; do
  case $1 in
    --check|--dry-run) MODE=check ;;
    --force)           FORCE=1 ;;
    --keep-package)    KEEP_PACKAGE=1 ;;
    --no-vendor)       VENDOR=0 ;;
    -h|--help)         sed -n '2,/^set -uo/p' "$0" | sed '$d'; exit 0 ;;
    *) echo "unknown option: $1 (try --help)" >&2; exit 2 ;;
  esac
  shift
done

NOTE() { printf '%s\n' "$*"; }
WARN() { printf 'WARN: %s\n' "$*" >&2; }
FAILED=0
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

MLX_HOME=${MLX_OMARCHY_HOME:-$HOME/.local/share/mlx-omarchy}
VENV=$MLX_HOME/venv
PY=$VENV/bin/python
BINDIR=$HOME/.local/bin
PREFIX=${MLX_SERVER_PREFIX:-$HOME/.local/share/mlx-server}
LAUNCHER=$BINDIR/mlx-server
REPO=${OMARCHY_MLX_REPO:-joshuaswarren/omarchy-mlx}
VERSION=${OMARCHY_MLX_VERSION:-v0.7.58}
REQUIRED=${MLX_REQUIRED_TYPES:-qwen4_moe,qwen4_exp}
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT

# ── 1. platform ──────────────────────────────────────────────────────────────
OS=$(uname -s); ARCH=$(uname -m)
[ "$OS" = Linux ] || die "omarchy-mlx is the Apple-Silicon Linux lane; this is $OS"
[ "$ARCH" = aarch64 ] || [ "$ARCH" = arm64 ] || die "omarchy-mlx needs aarch64 (this is $ARCH)"
GPU_MODEL=$(tr '\0' ' ' < /proc/device-tree/model 2>/dev/null | sed 's/ *$//')
if [ -z "$GPU_MODEL" ] && ! grep -qi 'apple,agx' /sys/class/drm/card*/device/uevent 2>/dev/null; then
  die "no Apple GPU found (device-tree model empty and no apple,agx DRM device); omarchy-mlx needs Apple Silicon"
fi
NOTE "platform : Linux $ARCH — ${GPU_MODEL:-Apple GPU}"
[ "$(id -u)" = 0 ] && die "run this as your user, not root (the engine installs under \$HOME)"

# ── 2. a stale [omarchy] pacman omarchy-mlx shadows ~/.local/bin and cannot drive M5 ──
PKG_VER=$(pacman -Q omarchy-mlx 2>/dev/null | awk '{print $2}') || PKG_VER=
if [ -n "$PKG_VER" ]; then
  if [ "$KEEP_PACKAGE" = 1 ]; then
    NOTE "package  : [omarchy] omarchy-mlx $PKG_VER installed — kept (--keep-package); /usr/bin/mlx-omarchy* shadows ~/.local/bin"
  elif [ "$MODE" = check ]; then
    NOTE "package  : [omarchy] omarchy-mlx $PKG_VER installed — would retire it (pacman -Rns omarchy-mlx omarchy-mlx-vulkan); pass --keep-package to keep it"
  else
    NOTE "package  : retiring [omarchy] omarchy-mlx $PKG_VER (private old Honeykrisp ICD; older than the upstream release)"
    if sudo pacman -Rns --noconfirm omarchy-mlx omarchy-mlx-vulkan >/dev/null 2>&1; then
      NOTE "           retired — ~/.local/bin/mlx-omarchy* is now the one on PATH"
    else
      WARN "could not retire the pacman packages — remove them yourself: sudo pacman -Rns omarchy-mlx omarchy-mlx-vulkan"
    fi
  fi
else
  NOTE "package  : no [omarchy] omarchy-mlx package installed (the upstream release provides the launchers)"
fi

# ── 3. the upstream omarchy-mlx release ──────────────────────────────────────
resolve_version() {
  if [ "$VERSION" = latest ]; then
    VERSION=$(curl -fsSL "https://api.github.com/repos/$REPO/releases/latest" 2>/dev/null |
      python3 -c 'import json,sys; print(json.load(sys.stdin)["tag_name"])' 2>/dev/null) || VERSION=
    [ -n "$VERSION" ] || die "could not resolve the latest omarchy-mlx release (set OMARCHY_MLX_VERSION=vX.Y.Z)"
  fi
}
engine_version() {
  [ -x "$PY" ] || return 1
  "$PY" -c 'import importlib.metadata as m; print(m.version("mlx-omarchy"))' 2>/dev/null
}
MARKER=$MLX_HOME/.setup-mlx-server.release

resolve_version
INSTALLED=$(engine_version) || INSTALLED=
NOTE "engine   : omarchy-mlx release $VERSION (installed: ${INSTALLED:-absent})"

if [ "$MODE" = check ]; then
  if [ -z "$INSTALLED" ]; then
    NOTE "           would install the $VERSION release into $MLX_HOME"
  elif [ "$FORCE" = 1 ]; then
    NOTE "           would reinstall $VERSION over the installed $INSTALLED"
  elif [ ! -f "$MARKER" ]; then
    NOTE "           installed $INSTALLED (release tag not recorded — a normal run records $VERSION)"
  elif [ "$(cat "$MARKER" 2>/dev/null || echo)" != "$VERSION" ]; then
    NOTE "           installed release $(cat "$MARKER"); re-run with --force to replace it with $VERSION"
  else
    NOTE "           present — re-run with --force to reinstall"
  fi
fi
if [ "$MODE" = install ] && [ -n "$INSTALLED" ] && [ "$FORCE" = 0 ] && [ ! -f "$MARKER" ]; then
  # an earlier manual install.sh run left no marker; record the target release for this tree
  printf '%s\n' "$VERSION" > "$MARKER"
  NOTE "           recorded release marker $VERSION for the existing install ($INSTALLED)"
fi

if [ "$MODE" = install ] && { [ -z "$INSTALLED" ] || [ "$FORCE" = 1 ]; }; then
  command -v curl >/dev/null 2>&1 || die "curl is required"
  command -v git >/dev/null 2>&1 || die "git is required (for the vendored Qwen4 packages)"
  [ -x /usr/bin/python3 ] || die "Python 3.14 at /usr/bin/python3 is required (the omarchy-mlx wheel is cp314)"
  NOTE "--- installing omarchy-mlx $VERSION (upstream install.sh)"
  curl -fsSL "https://raw.githubusercontent.com/$REPO/$VERSION/install.sh" -o "$TMP/install.sh" \
    || die "could not download install.sh at $VERSION from $REPO"
  if PATH=/usr/bin:$PATH MLX_OMARCHY_VERSION="$VERSION" MLX_OMARCHY_HOME="$MLX_HOME" \
       bash "$TMP/install.sh" > "$TMP/install.log" 2>&1; then
    tail -6 "$TMP/install.log" | sed 's/^/    /'
    printf '%s\n' "$VERSION" > "$MARKER"
    INSTALLED=$(engine_version) || INSTALLED=
    NOTE "    installed mlx-omarchy $INSTALLED"
  else
    tail -25 "$TMP/install.log" | sed 's/^/    /'
    die "omarchy-mlx install.sh failed (log tail above)"
  fi
fi

if [ ! -x "$PY" ]; then
  WARN "engine interpreter missing: $PY"
  [ "$MODE" = check ] || FAILED=$((FAILED+1))
fi

# ── 4. vendored Qwen4 model packages (qwen4_exp, qwen4_moe) ─────────────────
vendor_state() { # prints "ok" when qwen4_moe and qwen4_exp resolve, else what is missing
  [ -x "$PY" ] || { echo "engine absent"; return; }
  MLX_OMARCHY_ALLOW_NON_APPLE= "$PY" - <<'PY' 2>/dev/null
from mlx_lm.utils import _get_classes
missing = []
for t in ("qwen4_moe", "qwen4_exp"):
    try:
        _get_classes({"model_type": t})
    except Exception:
        missing.append(t)
print("ok" if not missing else "missing " + ", ".join(missing))
PY
}
VENDOR_DIR=$MLX_HOME/scripts/vendor/mlx_lm_qwen4_exp/models
if [ "$VENDOR" = 1 ]; then
  vstate=$(vendor_state); vstate=${vstate:-unavailable}
  NOTE "qwen4    : vendored model packages: $vstate"
  if [ "$vstate" != ok ] || [ "$FORCE" = 1 ]; then
    if [ "$MODE" = check ]; then
      NOTE "           would fetch scripts/vendor/mlx_lm_qwen4_exp/models @ $VERSION and run install-vendored-mlx-lm-models.sh"
    else
      [ -x "$PY" ] || die "no engine venv at $VENV — the release install must succeed first"
      command -v git >/dev/null 2>&1 || die "git is required for the vendored Qwen4 model packages"
      NOTE "--- fetching vendored Qwen4 model packages ($REPO @ $VERSION)"
      if git clone -q --depth 1 --branch "$VERSION" --filter=blob:none --sparse \
           "https://github.com/$REPO.git" "$TMP/repo" >/dev/null 2>&1 &&
         git -C "$TMP/repo" sparse-checkout set scripts/vendor/mlx_lm_qwen4_exp/models >/dev/null 2>&1; then
        if [ -d "$TMP/repo/scripts/vendor/mlx_lm_qwen4_exp/models" ]; then
          mkdir -p "$MLX_HOME/scripts/vendor"
          rm -rf "$MLX_HOME/scripts/vendor/mlx_lm_qwen4_exp"
          cp -R "$TMP/repo/scripts/vendor/mlx_lm_qwen4_exp" "$MLX_HOME/scripts/vendor/"
          bash "$MLX_HOME/scripts/install-vendored-mlx-lm-models.sh" "$VENV" | sed 's/^/    /'
        else
          WARN "release $VERSION does not carry scripts/vendor/mlx_lm_qwen4_exp/models — Qwen4 packs may not load"
          FAILED=$((FAILED+1))
        fi
      else
        WARN "could not fetch the vendored Qwen4 model packages @ $VERSION"
        FAILED=$((FAILED+1))
      fi
      vstate=$(vendor_state); vstate=${vstate:-unavailable}
      NOTE "    qwen4 after install: $vstate"
      [ "$vstate" = ok ] || FAILED=$((FAILED+1))
    fi
  fi
fi
[ -n "${vstate:-}" ] || vstate=$(vendor_state)

# ── 4b. KV facts for off-catalog local packs (Qwen4-35B etc.) ───────────────
# omarchy-mlx budgets a local directory with kv_bytes_per_token=None and refuses any
# --context above 4096 ("KV-per-token unknown"). Qwen4-35B-A3B is not in its catalog,
# so infer KV bytes/token from the local config.json (full-attention layers only, K and
# V, fp16/bf16) and hand it to the budget. Idempotent; marked in the patched file.
KVPATCH_PY="$(mktemp)"
cat > "$KVPATCH_PY" <<'PY'
import os, sys
from pathlib import Path
home = Path(os.environ.get("MLX_HOME") or os.path.expanduser("~/.local/share/mlx-omarchy"))
p = home / "mlx_omarchy_serve" / "__main__.py"
if not p.is_file():
    print("no mlx_omarchy_serve/__main__.py"); sys.exit(0)
s = p.read_text()
MARK = "# mlx-setup-kv-facts"
HELPER = '''
# mlx-setup-kv-facts: infer KV bytes/token for local checkpoints that are not in the catalog
def _local_kv_bytes_per_token(model_dir):
    """Full-attention K+V bytes per token from a local config.json (fp16/bf16), or None."""
    try:
        cfg = json.loads((Path(model_dir) / "config.json").read_text())
    except Exception:
        return None
    tc = cfg.get("text_config") if isinstance(cfg.get("text_config"), dict) else cfg
    layers = tc.get("layer_types") or []
    if layers:
        n_full = sum(1 for t in layers if str(t) == "full_attention")
    else:
        n_full = int(tc.get("num_hidden_layers") or 0)
    kv_heads = tc.get("num_key_value_heads") or tc.get("num_attention_heads")
    head_dim = tc.get("head_dim")
    if not head_dim:
        hidden, heads = tc.get("hidden_size"), tc.get("num_attention_heads")
        if hidden and heads:
            head_dim = int(hidden) // int(heads)
    if not (n_full and kv_heads and head_dim):
        return None
    return int(n_full) * 2 * int(kv_heads) * int(head_dim) * 2
'''
if MARK not in s:
    anchor = "def hf_cache_dir(*, create: bool = True) -> Path:"
    if anchor not in s:
        print("anchor not found upstream changed, not patched"); sys.exit(1)
    s = s.replace(anchor, HELPER + "\n\n" + anchor, 1)
old_local = 'memory = {"weights_bytes": weights_override, "kv_bytes_per_token": None, "peak_estimate_bytes": None}\n    elif resolved.entry is not None:'
new_local = ('memory = {"weights_bytes": weights_override,\n'
             '                  "kv_bytes_per_token": _local_kv_bytes_per_token(resolved.local_path),\n'
             '                  "peak_estimate_bytes": None}\n    elif resolved.entry is not None:')
if old_local in s:
    s = s.replace(old_local, new_local, 1)
elif MARK not in s:
    print("local memory line not found, not patched"); sys.exit(1)
p.write_text(s)
print("patched" if MARK in s else "not patched")
PY
if [ "$MODE" = check ]; then
  if grep -q '# mlx-setup-kv-facts' "$MLX_HOME/mlx_omarchy_serve/__main__.py" 2>/dev/null; then
    NOTE "kv facts : off-catalog local KV inference patch present"
  else
    NOTE "kv facts : offline local KV patch missing (context > 4096 refused for local packs; run without --check)"
  fi
elif [ -x "$PY" ]; then
  NOTE "--- off-catalog KV facts (local packs beyond 4096 ctx)"
  kvout=$(MLX_HOME="$MLX_HOME" "$PY" "$KVPATCH_PY" 2>&1) || true
  NOTE "    off-catalog KV: $kvout"
  printf '%s\n' "$kvout" | grep -q '^patched$' || [ "$kvout" = "no mlx_omarchy_serve/__main__.py" ] || \
    WARN "could not apply the off-catalog KV patch ($kvout)"
fi
rm -f "$KVPATCH_PY"

# ── 5. GPU + model-type verification (real work, not --help) ─────────────────
if [ -x "$PY" ]; then
  NOTE "--- GPU + model support"
  if command -v mlx-omarchy-info >/dev/null 2>&1; then
    INFO=$(unset MLX_OMARCHY_ALLOW_NON_APPLE; mlx-omarchy-info 2>&1 || true)
    printf '%s\n' "$INFO" | grep -E '^  (device|driver |driver info|ICD |ane available|ane module):' | sed 's/^/    /'
    if printf '%s\n' "$INFO" | grep -q 'backend unavailable\|no Vulkan physical devices'; then
      WARN "mlx-omarchy-info did not report a GPU — check vulkan-aurora / Mesa Borealis"
      [ "$MODE" = check ] || FAILED=$((FAILED+1))
    fi
  else
    NOTE "    mlx-omarchy-info not on PATH (is $BINDIR on PATH?)"
  fi
  out=$(unset MLX_OMARCHY_ALLOW_NON_APPLE; REQUIRED="$REQUIRED" "$PY" - <<'PY' 2>&1
import importlib, os
import mlx.core as mx
import mlx_lm
from mlx_lm.utils import _get_classes, MODEL_REMAPPING

print("mlx %s | mlx-lm %s | device %s" % (mx.__version__, mlx_lm.__version__, mx.default_device()))
a = mx.random.normal((256, 256), dtype=mx.float16)
mx.eval(a @ a)
print("gpu matmul: ok")

popular = ["qwen4_moe", "qwen4_exp", "qwen3_5", "qwen3_5_moe", "qwen3", "qwen3_next",
           "gemma4", "gemma4_text", "glm4_moe", "inkling2_loop", "deepseek_v3", "mistral3"]
ok, bad = [], []
for t in popular:
    try:
        M, _ = _get_classes({"model_type": t})
        ok.append(t)
    except Exception:
        bad.append(t)
print("popular model types: %d/%d ok%s" % (len(ok), len(popular), (" (missing: %s)" % " ".join(bad)) if bad else ""))
missing = []
for t in [t for t in os.environ.get("REQUIRED", "").split(",") if t]:
    try:
        _get_classes({"model_type": t})
    except Exception:
        missing.append(t)
if missing:
    print("MISSING-REQUIRED", " ".join(missing))
PY
)
  printf '%s\n' "$out" | sed 's/^/    /'
  if printf '%s\n' "$out" | grep -q 'MISSING-REQUIRED'; then
    WARN "required model type(s) unresolved: $REQUIRED"
    [ "$MODE" = check ] || FAILED=$((FAILED+1))
  fi
  if printf '%s\n' "$out" | grep -q 'device cpu'; then
    WARN "MLX fell back to the CPU device — the Vulkan GPU backend did not initialise"
    [ "$MODE" = check ] || FAILED=$((FAILED+1))
  fi
fi

# ── 6. the mlx-server picker shim (scripts/mlx_server.py) ────────────────────
if [ "$MODE" = check ]; then
  if [ -x "$LAUNCHER" ]; then NOTE "launcher : $LAUNCHER present"; else NOTE "launcher : would write $LAUNCHER (+ ~/bin symlink when present)"; fi
else
  HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
  PAYLOAD=
  for c in "$HERE/mlx_server.py" "$HERE/../scripts/mlx_server.py" "$HERE/scripts/mlx_server.py"; do
    [ -f "$c" ] && { PAYLOAD=$c; break; }
  done
  if [ -n "$PAYLOAD" ] && [ -x "$PY" ]; then
    mkdir -p "$PREFIX" "$BINDIR"
    install -m 0644 "$PAYLOAD" "$PREFIX/mlx_server.py"
    PRESETS_SRC=$HERE/../mlx/model-presets.json
    [ -f "$PRESETS_SRC" ] || PRESETS_SRC=$HERE/mlx/model-presets.json
    if [ -f "$PRESETS_SRC" ]; then
      install -m 0644 "$PRESETS_SRC" "$PREFIX/model-presets.json"
      NOTE "    presets : $PREFIX/model-presets.json (from $PRESETS_SRC)"
    else
      WARN "mlx/model-presets.json not found beside $HERE — run scripts/apply.sh to install the preset list"
    fi
    cat > "$LAUNCHER" <<LAUNCH
#!/usr/bin/env bash
# mlx-server — generated by inference-server-setups/scripts/setup-mlx-server.sh
# The logic is $PREFIX/mlx_server.py; this shim pins the omarchy-mlx interpreter.
set -uo pipefail
export MLX_SERVER_PREFIX="$PREFIX"
export MLX_SERVER_PY="$PY"
export MLX_SERVER_PYLIB=""
export MLX_SERVER_ICD=""
export MLX_OMARCHY_HOME="$MLX_HOME"
export MLX_SERVER_PORT="\${MLX_SERVER_PORT:-$PORT}"
export MLX_SERVER_PRESETS="$PREFIX/model-presets.json"
export MLX_REQUIRED_TYPES="\${MLX_REQUIRED_TYPES:-$REQUIRED}"
exec "$PY" "$PREFIX/mlx_server.py" "\$@"
LAUNCH
    chmod +x "$LAUNCHER"
    [ -d "$HOME/bin" ] && ln -sfn "$LAUNCHER" "$HOME/bin/mlx-server"
    extra=; [ -d "$HOME/bin" ] && extra=" (+ ~/bin/mlx-server)"
    NOTE "--- launcher: $LAUNCHER$extra"
    NOTE "    payload : $PREFIX/mlx_server.py (from $PAYLOAD)"
  else
    WARN "mlx_server.py or the engine interpreter not found — the mlx-server launcher was not written"
    FAILED=$((FAILED+1))
  fi
fi

NOTE ""
if [ "$FAILED" -gt 0 ]; then NOTE "=== setup finished with $FAILED problem(s) — see WARN lines above"; exit 1; fi
if [ "$MODE" = check ]; then NOTE "=== check only — nothing installed"; exit 0; fi
NOTE "=== omarchy-mlx ready (mlx-omarchy $INSTALLED, qwen4: $vstate)"
NOTE "  serve a model : mlx-omarchy-serve serve <catalog id | HF repo | dir> [--port 8090]"
NOTE "  curated menu  : mlx-omarchy-serve catalog list && mlx-omarchy-serve recommend"
NOTE "  repo picker   : mlx-server --list   (mlx-server --check, mlx-server --support qwen4)"
NOTE "  fetch models  : ./fetch-mlx.sh --check   (installed to ~/models/fetch-mlx.sh by apply.sh)"
