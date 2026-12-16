#!/usr/bin/env bash
# setup-mlx-server.sh — install (or repair) a local MLX inference server and a `mlx-server` launcher.
#
# Why a script instead of "pip install mlx-lm": on Omarchy aarch64 MLX is NOT a pip package — it is the
# packaged Vulkan build (`omarchy-mac-ml` → /usr/lib/omarchy-mlx/venv, libmlx.so with the Borealis ICD).
# Stock `pip install mlx` would pull a wheel that cannot see this GPU. So this installs the ONE thing the
# packaged venv lacks and the model cards require: mlx-lm from git MAIN (PyPI's release has no qwen4_exp,
# and qwen4_moe/qwen4_exp packs fail to load with `Model type qwen4_moe not supported`).
#
# What lands where (Linux / Omarchy):
#   ~/.local/share/mlx-server/pylib/        mlx-lm @ git (main or $MLX_LM_REF), --no-deps, --target
#                                          (site-packages shadowing, so the packaged mlx is kept)
#   ~/.local/bin/mlx-server                 launcher: sets PYTHONPATH + VK_ICD_FILENAMES, execs
#                                          `python -m mlx_lm.server` on 127.0.0.1:8090
#   ~/bin/mlx-server                        symlink to the above when ~/bin exists
#
# macOS (Apple Silicon): the same launcher, but mlx itself is pip-installed into a private venv and no
# ICD override is needed (Metal). Nothing else in this repo changes.
#
# USAGE
#   ./setup-mlx-server.sh              install/repair, then verify (idempotent; re-runs upgrade the overlay)
#   ./setup-mlx-server.sh --check      report what is installed and what would change, install nothing
#   ./setup-mlx-server.sh --force      reinstall the mlx-lm overlay even if it is already current
#   MLX_LM_REF=<sha|branch> ./setup-mlx-server.sh   pin the mlx-lm revision (default: main)
#   MLX_SERVER_PORT=8090 ./setup-mlx-server.sh      bake a different default port into the launcher
#
# After it: `mlx-server --list` then `mlx-server ~/models/selfforge/selfforge-35b-mlx-3bit`
set -uo pipefail

MODE=install; FORCE=0; PORT=${MLX_SERVER_PORT:-8090}
while [ $# -gt 0 ]; do
  case $1 in
    --check|--dry-run) MODE=check ;;
    --force)           FORCE=1 ;;
    -h|--help)         sed -n '2,/^set -uo/p' "$0" | sed '$d'; exit 0 ;;
    *) echo "unknown option: $1 (try --help)" >&2; exit 2 ;;
  esac
  shift
done

REPO=${MLX_LM_REPO:-https://github.com/ml-explore/mlx-lm.git}
REF=${MLX_LM_REF:-main}
PREFIX=${MLX_SERVER_PREFIX:-$HOME/.local/share/mlx-server}
PYLIB=$PREFIX/pylib
BINDIR=$HOME/.local/bin
LAUNCHER=$BINDIR/mlx-server
OMARCHY_VENV=/usr/lib/omarchy-mlx/venv
ICD=${MLX_ICD:-/usr/share/vulkan/icd.d/asahi_icd.aarch64.json}
NOTE() { printf '%s\n' "$*"; }
WARN() { printf 'WARN: %s\n' "$*" >&2; }
FAILED=0
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

# ── 1. platform + interpreter ────────────────────────────────────────────────
OS=$(uname -s); ARCH=$(uname -m); PY=; VENV_MODE=shadow
if [ "$OS" = Darwin ]; then
  VENV_MODE=venv
  [ "$ARCH" = arm64 ] || die "MLX needs Apple Silicon (this is $ARCH)"
  VENV=$PREFIX/venv
  PY=$VENV/bin/python
  NOTE "platform : macOS $ARCH — private venv, Metal backend"
else
  [ "$ARCH" = aarch64 ] || die "MLX needs aarch64 (this is $ARCH)"
  command -v pacman >/dev/null 2>&1 || die "expected an Omarchy/pacman host; see README for other distros"
  if [ ! -x "$OMARCHY_VENV/bin/python" ]; then
    NOTE "platform : Linux $ARCH — omarchy-mlx is NOT installed"
    NOTE "  sudo pacman -S --needed --noconfirm --assume-installed omarchy-ane-dkms omarchy-mac-ml"
    NOTE "  (--assume-installed is required: this kernel carries the ANE driver in-tree and has no"
    NOTE "   build tree, so the DKMS dependency can only fail in its build hook)"
    die "install omarchy-mac-ml first, then re-run"
  fi
  PY=$OMARCHY_VENV/bin/python
  NOTE "platform : Linux $ARCH — packaged MLX at $OMARCHY_VENV (Vulkan)"
fi
ver() { "$1" -c 'import sys;print("%d.%d"%sys.version_info[:2])'; }
PYV=$(ver "$PY"); NOTE "interpreter: $PY (python $PYV)"

# ── 2. MLX itself must work before anything is installed on top of it ────────
probe_device() { # probe_device <python> — prints the MLX device or fails
  local p=$1 icd=${2:-}
  [ -n "$icd" ] && [ -f "$icd" ] && export VK_ICD_FILENAMES="$icd"
  "$p" - <<'PY' 2>&1
import mlx.core as mx
print("mlx %s | device: %s" % (mx.__version__, mx.default_device()))
a = mx.random.normal((256, 256), dtype=mx.float16)
mx.eval(a @ a)
print("gpu compute: ok")
PY
}
if [ "$VENV_MODE" = shadow ]; then
  NOTE "--- MLX probe (Vulkan ICD: $ICD)"
  if ! probe_device "$PY" "$ICD"; then
    WARN "MLX could not initialise. The ICD packaged in omarchy-mlx-vulkan targets M1/M2 and enumerates"
    WARN "no devices on M3+/M5; force the system Borealis driver instead:"
    WARN "  VK_ICD_FILENAMES=$ICD mlx-omarchy-info"
    [ "$MODE" = check ] || FAILED=$((FAILED+1))
  fi
  if [ "$(pacman -Q omarchy-mlx 2>/dev/null | awk '{print $2}')" = "" ]; then WARN "omarchy-mlx not reported by pacman"; fi
else
  NOTE "--- MLX probe (macOS Metal)"
  if [ ! -x "$PY" ] && [ "$MODE" = check ]; then NOTE "  venv absent — would create $PREFIX/venv"
  elif [ -x "$PY" ]; then probe_device "$PY" || WARN "MLX import failed in $PREFIX/venv"
  fi
fi

# ── 3. the mlx-lm overlay ───────────────────────────────────────────────────
overlay_state() { # prints the installed overlay version, or nothing
  [ -d "$PYLIB/mlx_lm" ] || return 1
  PYTHONPATH=$PYLIB "$PY" -c 'import mlx_lm;print(mlx_lm.__version__)' 2>/dev/null
}
packaged_state() { "$PY" -c 'import mlx_lm;print(mlx_lm.__version__)' 2>/dev/null; }
pkg_ver=$(packaged_state)
ovl_ver=$(overlay_state); ovl_rc=$?
NOTE "--- mlx-lm: packaged ${pkg_ver:-absent} | overlay ${ovl_ver:-absent}"
NOTE "    overlay target: $PYLIB   (git $REPO @ $REF)"
if [ "$MODE" = check ]; then
  if [ $ovl_rc -ne 0 ] || [ "$FORCE" = 1 ]; then NOTE "    would install: pip install --no-deps --upgrade --target $PYLIB 'mlx-lm @ $REPO @ $REF'"
  else NOTE "    overlay present — re-run with --force to refresh it"; fi
fi

# third-party deps mlx-lm imports; anything already on the interpreter's path is left alone, and mlx
# itself is never installed here (the packaged build must win)
DEPS="transformers tokenizers numpy huggingface_hub protobuf yaml jinja2 sentencepiece regex safetensors"
missing() { # missing <python> -> module names not importable
  local p=$1 m mod out=
  for m in $DEPS; do
    mod=$m; [ "$m" = yaml ] && mod=yaml
    "$p" -c "import $mod" >/dev/null 2>&1 || out="$out $m"
  done
  printf '%s' "$out"
}

if [ "$MODE" = install ]; then
  "$PY" -m pip --version >/dev/null 2>&1 || die "pip is missing in $OMARCHY_VENV — install python-pip for the venv owner"
  if [ "$VENV_MODE" = venv ] && [ ! -x "$PY" ]; then
    NOTE "--- creating $PREFIX/venv"
    python3 -m venv "$PREFIX/venv" || die "python3 -m venv failed"
  fi
  if [ $ovl_rc -ne 0 ] || [ "$FORCE" = 1 ]; then
    NOTE "--- installing mlx-lm overlay ($REF)"
    rm -rf "$PYLIB.new"; mkdir -p "$PYLIB.new"
    # --no-deps: pulling deps would drag a stock `mlx` wheel over the packaged Vulkan build
    "$PY" -m pip install --no-deps --no-cache-dir --upgrade --target "$PYLIB.new" \
        "mlx-lm @ git+$REPO@$REF" >/dev/null 2>&1 || { rm -rf "$PYLIB.new"; die "mlx-lm install failed"; }
    rm -rf "$PYLIB"; mv "$PYLIB.new" "$PYLIB"
    ovl_ver=$(overlay_state) || die "overlay installed but import fails: $PYLIB"
    NOTE "    installed mlx-lm $ovl_ver"
  fi
  miss=$(missing "$PY")
  if [ -n "$miss" ]; then
    NOTE "--- installing missing deps:$miss"
    # shellcheck disable=SC2086
    "$PY" -m pip install --no-cache-dir --upgrade --target "$PYLIB" $miss >/dev/null 2>&1 \
      || WARN "some deps failed to install — run: PYTHONPATH=$PYLIB $PY -m pip install --target $PYLIB$miss"
  fi
fi

# ── 4. does the overlay actually give us the model implementations? ─────────
# only the types this repo's models need gate the exit code; the rest are reported
REQUIRED=${MLX_REQUIRED_TYPES:-qwen4_exp}
probe_model_types() {
  local p=$1 out
  out=$(REQUIRED="$REQUIRED" PYTHONPATH=$PYLIB "$p" - <<'PY' 2>&1
import importlib, os, mlx_lm
req = [t for t in os.environ["REQUIRED"].split(",") if t]
print("mlx_lm", mlx_lm.__version__, "from", mlx_lm.__file__)
for m in ("qwen4_exp", "qwen4_moe", "qwen3_5_moe", "qwen3_next"):
    try:
        importlib.import_module("mlx_lm.models." + m); print("  ", m, "ok")
    except Exception:
        print("  ", m, "ABSENT")
for t in req:
    try:
        importlib.import_module("mlx_lm.models." + t)
    except Exception:
        print("MISSING-REQUIRED", t)
PY
)
  printf '%s\n' "$out"
  printf '%s' "$out" | grep -q 'MISSING-REQUIRED' && return 1 || return 0
}
NOTE "--- model implementations (overlay)"
if probe_model_types "$PY"; then NOTE "    ok"; else
  WARN "qwen4_exp is not in this mlx-lm build — a SelfForge/Qwen4 MoE pack will fail to load."
  WARN "Fix: MLX_LM_REF=<sha on main> ./setup-mlx-server.sh --force"
  [ "$MODE" = check ] || FAILED=$((FAILED+1))
fi

# ── 5. the launcher ─────────────────────────────────────────────────────────
if [ "$MODE" = install ]; then
  mkdir -p "$BINDIR"
  cat > "$LAUNCHER" <<LAUNCH
#!/usr/bin/env bash
# mlx-server — generated by inference-server-setups/scripts/setup-mlx-server.sh
# Serves an MLX model directory or HF repo behind an OpenAI-compatible API.
#   mlx-server --list
#   mlx-server ~/models/selfforge/selfforge-35b-mlx-3bit
#   mlx-server <dir> --port 8090 [any other mlx_lm.server flag]
set -uo pipefail
PREFIX="$PREFIX"
PY="$PY"
PYLIB=$PREFIX/pylib
MODELS_DIR=\${MODELS_DIR:-\$HOME/models}
PORT=\${MLX_SERVER_PORT:-$PORT}
HOST=\${MLX_SERVER_HOST:-127.0.0.1}
ICD="$ICD"
export PYTHONPATH=\$PYLIB\${PYTHONPATH:+:\$PYTHONPATH}
[ -f "\$ICD" ] && export VK_ICD_FILENAMES=\$ICD

list() { find "\$MODELS_DIR" -maxdepth 4 -name config.json -printf '%h\n' 2>/dev/null | sort; }
[ \$# -eq 0 ] && { echo "usage: mlx-server <model-dir|hf-repo> [mlx_lm.server flags]   (--list to see \$MODELS_DIR)" >&2; exit 2; }
case \$1 in
  --list|-l) list; exit 0 ;;
  -h|--help) sed -n '2,9p' "\$0" | sed 's/^# \{0,1\}//'; echo; echo "mlx_lm.server flags are passed through:"; "\$PY" -m mlx_lm.server --help 2>&1 | head -20; exit 0 ;;
esac
MODEL=\$1; shift
exec "\$PY" -m mlx_lm.server --model "\$MODEL" --host "\$HOST" --port "\$PORT" "\$@"
LAUNCH
  chmod +x "$LAUNCHER"
  [ -d "$HOME/bin" ] && ln -sfn "$LAUNCHER" "$HOME/bin/mlx-server"
  extra=; [ -d "$HOME/bin" ] && extra=" (+ ~/bin/mlx-server)"
  NOTE "--- launcher: $LAUNCHER$extra"
fi

# ── 6. a real request, not a --help ────────────────────────────────────────
if [ "$MODE" = install ]; then
  NOTE "--- smoke test (served model: whatever the overlay imports, no weights)"
  PYTHONPATH=$PYLIB VK_ICD_FILENAMES=$ICD "$PY" - <<'PY'
import mlx.core as mx, mlx_lm
from mlx_lm import load
print("import ok:", mlx_lm.__version__, "| device:", mx.default_device())
PY
fi

NOTE ""
if [ "$FAILED" -gt 0 ]; then NOTE "=== setup finished with $FAILED problem(s) — see WARN lines above"; exit 1; fi
if [ "$MODE" = check ]; then NOTE "=== check only — nothing installed"; exit 0; fi
NOTE "=== mlx server installed"
NOTE "  mlx-server --list"
NOTE "  mlx-server ~/models/selfforge/selfforge-35b-mlx-3bit --port $PORT"
NOTE "  curl -s localhost:$PORT/v1/models"
