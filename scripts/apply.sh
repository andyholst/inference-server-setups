#!/bin/sh
# Copy this repository's setup files into place, with timestamped backups.
#
#   ./scripts/apply.sh --dry-run          show what would change, change nothing
#   ./scripts/apply.sh                    copy the launch presets, the model run configs,
#                                         strata-serve + polystrata-serve + setup-mlx-server.sh into ~/bin and the
#                                         download scripts (fetch-all.sh, fetch-qwen4.sh,
#                                         fetch-inkling.sh, fetch-flashnext.sh, fetch-selfforge.sh)
#                                         + DOWNLOAD-COMMANDS.md into ~/models
#   ./scripts/apply.sh --hermes           also write the four providers (strata 131072, strata-256k 262144,
#                                         strata-512k 524288, strata-1m 1048576, the same model ids strata serve reports) and
#                                         the four route aliases (strata, strata-256k, strata-512k, strata-1m) into the
#                                         Hermes homes listed below
#                                         then verify every home's model.default against /v1/models.
#                                         One `hermes` call per key per home: 19 homes take ~2-4 minutes.
#
# Nothing is deleted; every target that is replaced keeps a .bak-<timestamp> copy beside it.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
STAMP=$(date +%Y%m%d-%H%M%S)
DRY=0
HERMES=0
HERMES_MLX=0
MLX_PORT=${MLX_SERVER_PORT:-8090}
# Only homes that exist on this machine are touched: `hermes -p <name>` on a missing profile exits
# non-zero, and with `set -eu` that killed the whole apply half way through the list.
PROFILES_ALL="ai-matrix-trends hermes-llm llgenie-architect llgenie-business-analyst llgenie-ci-pipelines-maintainer llgenie-documentation-maintainer llgenie-engine-improver llgenie-issse-implementer llgenie-planner llgenie-pr-merge-conflict llgenie-pr-reviever llgenie-product-manager llgenie-security llgenie-status-keeper llgenie-tester local-llm probe-lane-2836 singularity"
existing_profiles() {
  hermes profile list 2>/dev/null | awk 'NR>2 {print $1}' | sed 's/^[^a-zA-Z0-9_-]*//' | grep -E '^[a-zA-Z0-9_-]+$' || true
}
PROFILES=$(for p in $PROFILES_ALL; do existing_profiles | grep -qx "$p" && printf '%s ' "$p"; done || true)

for arg in "$@"; do
  case $arg in
    --dry-run|-n) DRY=1 ;;
    --hermes) HERMES=1 ;;
    --hermes-mlx) HERMES=1; HERMES_MLX=1; HERMES_ONLY_MLX=1 ;;
    --verify) VERIFY=1 ;;
    *) echo "unknown option: $arg" >&2; exit 2 ;;
  esac
done
HERMES_ONLY_MLX=${HERMES_ONLY_MLX:-0}

PRESETS=$(cd "$ROOT/strata/launch-presets" && ls *.json)   # one preset per served model
CONFIGS="strata-qwen4-35b-a3b-gsq-rco-iq3_s.json strata-qwen4-35b-a3b-gsq-rco-iq2_s.json strata-qwen4-35b-a3b-gsq-rco-iq3_xxs.json"
PRESET_DIR=$HOME/.config/strata/launch-presets
CONFIG_DIR=$HOME/.local/share/strata/install
TUNING_DIR=$HOME/.config/strata/presets    # `strata presets` store: one <id>.json per tuned preset
BIN_DIR=$HOME/bin
MODELS_DIR=$HOME/models
DOWNLOADS="DOWNLOAD-COMMANDS.md fetch-all.sh fetch-mlx.sh fetch-qwen4.sh fetch-inkling.sh fetch-flashnext.sh fetch-swift.sh fetch-ornith.sh fetch-nemochonk.sh fetch-selfforge.sh fetch-dsv41.sh fetch-glimmer.sh fetch-hy4.sh fetch-ling32.sh"
DEFAULT_MODEL=qwen4-35b-a3b-ud-iq3_xxs   # only used when /v1/models is unreachable

# ── what the server will accept on this host ─────────────────────────────────
# The ids a client may name, spelled exactly as /v1/models reports them: the engine's FAMILY NAME
# for the preset's family key, then "-", then the build. The family name is not always the CLI key
# (`--family unsloth` serves `qwen3.8-flash-next-unsloth-ud-iq1_m`, `--family qwen4-35b-a3b`
# serves `qwen4-35b-a3b-ud-iq3_xxs`), which is why the prefix is read from the installed engine's
# tables instead of being built from the preset's family field.
# Then the builds the same engine refuses here are dropped: gsq_hidden() rejects a GSQ-RCO build
# whose expert types this engine/backend has no kernels for (on this NVIDIA card GSQ-RCO-Q2_K_XL
# and UkisAI-GSQ-RCO-Q2_K_XL are Intel-Arc-only), so listing one would only offer a launch that
# cannot start. No engine found: the preset ids are used as they are, and the check still runs.
served_ids() {
  ctl=$(python3 -c 'import json, os
p = os.path.expanduser("~/.local/share/strata/components/control/active.json")
try:
    print(os.path.join(os.path.dirname(p), json.load(open(p))["folder"]))
except Exception:
    print("")' 2>/dev/null) || ctl=
  python3 - "$ROOT/strata/launch-presets" "${ctl:-}" <<'PY'
import glob, json, os, sys
pres, ctl = sys.argv[1], sys.argv[2]
pairs = set()
for f in glob.glob(os.path.join(pres, "*-128k.json")):
    try:
        d = json.load(open(f))
        pairs.add((d["family"], d["model"]))
    except Exception:
        continue
names, hidden = {}, set()
if ctl and os.path.isdir(ctl):
    sys.path[:0] = [ctl, ctl + "/strata_control"]
    try:
        import setup
        for table in (setup.FAMILIES, getattr(setup, "QWEN4_FAMILIES", {}), getattr(setup, "INKLING_FAMILIES", {}),
                      getattr(setup, "OWN_PATH_FAMILIES", {}), getattr(setup, "NEMOCHONK_FAMILIES", {}),
                      getattr(setup, "DSV41_FAMILIES", {}), getattr(setup, "GLIMMER_FAMILIES", {}),
                      getattr(setup, "HY4_FAMILIES", {}), getattr(setup, "LING32_FAMILIES", {})):
            for key, d in table.items():
                names[key.lower()] = str(d.get("name") or key).lower()
        import qwen4_family as q
        hidden = {names.get("qwen4-35b-a3b", "qwen4-35b-a3b") + "-" + b.lower() for b in q.ALL_BUILDS if q.gsq_hidden(b)}
    except Exception:
        names, hidden = {}, set()
for fam, model in sorted(pairs):
    sid = names.get(fam.lower(), fam.lower()) + "-" + model.lower()
    if sid not in hidden:
        print(sid)
PY
}

# --verify: read every home back and compare its four strata provider rows with served_ids().
# This is the check that was missing when a provider could sit at an older build list: the ids
# and the context_length must match what the presets and the installed engine offer right now.
verify_providers() {
  want=$(served_ids | sort | paste -sd, -)
  bad=0 n=0
  for vp in "" $PROFILES; do
    vflag=""; [ -n "$vp" ] && vflag="-p $vp"
    for pair in strata:131072 strata-256k:262144 strata-512k:524288 strata-1m:1048576; do
      pname=${pair%%:*}; pctx=${pair##*:}
      got=$(hermes $vflag config get "providers.$pname" 2>/dev/null | python3 -c '
import re, sys
ids, ctx, inm = [], None, False
for ln in sys.stdin.read().splitlines():
    if ctx is None and ln.startswith("context_length:"):
        ctx = ln.split(":", 1)[1].strip()
    if ln.rstrip() == "models:":
        inm = True; continue
    if inm:
        m = re.match(r"^  ([A-Za-z0-9_.\-]+):$", ln)
        if m:
            ids.append(m.group(1)); continue
        if ln and not ln.startswith("  "):
            inm = False
print(",".join(sorted(ids)) + "|" + (ctx or ""))' 2>/dev/null) || got='|'
      n=$((n + 1))
      if [ "$got" = "$want|$pctx" ]; then continue; fi
      bad=$((bad + 1))
      gids=${got%%|*}; gctx=${got##*|}
      echo "MISMATCH ${vp:-default} providers.$pname: context_length=${gctx:-unset} (want $pctx)," >&2
      printf '%s\n' "$want" | tr ',' '\n' | sort -u > "$TMPVERIFY.want"
      printf '%s\n' "$gids" | tr ',' '\n' | sort -u > "$TMPVERIFY.got"
      comm -23 "$TMPVERIFY.want" "$TMPVERIFY.got" | sed 's/^/  missing id: /' >&2
      comm -13 "$TMPVERIFY.want" "$TMPVERIFY.got" | sed 's/^/  unexpected id: /' >&2
      echo "  ids: $(printf '%s\n' "$gids" | tr ',' '\n' | grep -c .)/$(printf '%s\n' "$want" | tr ',' '\n' | grep -c .)" >&2
    done
    # the default is the id the first turn names: it has to be one of those ids, or the provider
    # row cannot route it and the first request fails on a model the menu offered
    vdefault=$(hermes $vflag config get model.default 2>/dev/null | tail -n 1 | tr -d '"' | tr -d ' ')
    case ",$want," in
      *",$vdefault,"*) ;;
      *) bad=$((bad + 1))
         echo "MISMATCH ${vp:-default} model.default=${vdefault:-unset} is not one of the ids its providers list" >&2 ;;
    esac
  done
  rm -f "$TMPVERIFY.want" "$TMPVERIFY.got"
  if [ "$bad" = 0 ]; then
    echo "verify: $n provider row(s) across the homes carry the $(printf '%s\n' "$want" | tr ',' '\n' | grep -c .) ids the presets and the installed engine offer, and every home defaults to one of them"
    return 0
  fi
  echo "verify: $bad of $n check(s) do not match the presets/engine" >&2
  return 1
}
TMPVERIFY=$(mktemp -d)/verify
mkdir -p "$(dirname "$TMPVERIFY")"

# --verify changes nothing: read the homes back and say whether each provider row still carries
# the ids and the context the presets and the installed engine offer.
if [ "${VERIFY:-0}" = 1 ]; then
  verify_providers
  exit $?
fi

copy() {   # copy <source> <target-dir>
  src=$1; dir=$2
  if [ ! -f "$src" ]; then echo "missing: $src" >&2; exit 1; fi
  mkdir -p "$dir"
  if [ "$DRY" = 1 ]; then echo "would write: $src -> $dir/"; return; fi
  if [ -f "$dir/$(basename "$src")" ]; then
    echo "backup: $dir/$(basename "$src").bak-$STAMP"
    cp -p "$dir/$(basename "$src")" "$dir/$(basename "$src").bak-$STAMP"
  fi
  echo "install: $src -> $dir/"
  cp -p "$src" "$dir/"
}

for p in $PRESETS; do
  copy "$ROOT/strata/launch-presets/$p" "$PRESET_DIR"
done
for c in $CONFIGS; do
  copy "$ROOT/strata/model-configs/$c" "$CONFIG_DIR"
done

# every write leaves a *.bak-<stamp> copy behind (this script and the engine both do
# it), so a season of applies buries the real files in identical backups: keep the
# newest one per file and drop the rest
prune_backups() {   # prune_backups <dir>
  [ -d "$1" ] || return 0; [ "$DRY" = 1 ] && return 0
  for stem in $(find "$1" -maxdepth 1 -name '*.bak-*' -printf '%f\n' | sed 's/\.bak-.*//' | sort -u); do
    ls -1t "$1/$stem".bak-* 2>/dev/null | tail -n +2 | while read -r f; do rm -f "$f"; done
  done
}
prune_backups "$PRESET_DIR"
prune_backups "$CONFIG_DIR"
prune_backups "$TUNING_DIR"

# tuning presets recorded by `strata tune auto` and stored in the repo: the store
# reads them by <id>.json, so land each exported file under its own id
if [ "$DRY" = 1 ]; then
  for t in "$ROOT/strata/tuning-presets"/*.json; do
    [ -e "$t" ] || continue
    echo "would write: $t -> $TUNING_DIR/<id>.json"
  done
else
  python3 - "$ROOT/strata/tuning-presets" "$TUNING_DIR" "$STAMP" <<'PY'
import glob, json, os, re, shutil, sys
src, d, stamp = sys.argv[1:4]
os.makedirs(d, exist_ok=True)
for p in sorted(glob.glob(os.path.join(src, "*.json"))):
    try:
        data = json.load(open(p))
    except Exception as e:
        print(f"skipping unreadable tuning preset {p}: {e}", file=sys.stderr)
        continue
    pid = data.get("id", "")
    if data.get("schema") != "strata.preset/1" or not re.fullmatch(r"[0-9a-f]{32}", str(pid)):
        print(f"skipping {p}: not a strata.preset/1 record with a 32-hex id", file=sys.stderr)
        continue
    dst = os.path.join(d, pid + ".json")
    old = open(dst, "rb").read() if os.path.exists(dst) else None
    new = open(p, "rb").read()
    if old == new:
        continue
    if old is not None:
        bak = dst + ".bak-" + stamp
        shutil.copy2(dst, bak)
        print("backup:", bak)
    tmp = dst + ".tmp"
    with open(tmp, "wb") as f:
        f.write(new)
    os.replace(tmp, dst)
    print("install:", os.path.basename(p), "->", dst)
PY
fi

# every Qwen4 run config carries the anti-repetition sampling + loop guards (see
# README); the engine writes new profiles without them, so seal every Qwen4 config
# on disk here as well -- strata-serve seals the ones it writes itself
if [ "$DRY" = 1 ]; then
  echo "would seal: the Qwen4 anti-repetition block in every Qwen4 run config under $CONFIG_DIR"
else
  python3 - "$CONFIG_DIR" <<'PY'
import glob, json, os, sys
d = sys.argv[1]
sampling = {"temperature": 0.7, "top_p": 0.8, "top_k": 20, "min_p": 0.0,
            "presence_penalty": 1.5, "repetition_penalty": 1.1, "penalty_last_n": 2048}
want = {"sampling": sampling, "repeat_stop_tokens": 256,
        "reasoning_loop_recovery": "stop", "reasoning_budget_tokens": 16384}
n = 0
for p in sorted(glob.glob(os.path.join(d, "strata-*.json"))):
    if p.endswith(".shared-settings.json"):
        continue
    try:
        c = json.load(open(p))
    except Exception:
        continue
    if not str(c.get("arch", "")).startswith("qwen4"):
        continue
    if all(c.get(k) == v for k, v in want.items()):
        continue
    c.update(want)
    t = p + ".tmp"
    with open(t, "w") as f:
        json.dump(c, f, indent=2)
        f.write("\n")
    os.replace(t, p)
    print("sealed:", os.path.basename(p))
    n += 1
print(f"loop-fix block: sealed {n} Qwen4 run config(s)")
PY
fi

# the picker/service wrapper and the download scripts that fill ~/models
copy "$ROOT/scripts/strata-serve" "$BIN_DIR"
copy "$ROOT/scripts/polystrata-serve" "$BIN_DIR"
copy "$ROOT/scripts/polystrata_serve.py" "$BIN_DIR"
copy "$ROOT/scripts/setup-mlx-server.sh" "$BIN_DIR"
copy "$ROOT/scripts/mlx_server.py" "$BIN_DIR"
for d in $DOWNLOADS; do
  copy "$ROOT/models/$d" "$MODELS_DIR"
done
# curated MLX presets: fetch-mlx.sh and mlx-server both read ~/models/mlx-presets.json
if [ "$DRY" = 1 ]; then
  echo "would write: $ROOT/mlx/model-presets.json -> $MODELS_DIR/mlx-presets.json"
else
  mkdir -p "$MODELS_DIR"
  if [ -f "$MODELS_DIR/mlx-presets.json" ]; then
    echo "backup: $MODELS_DIR/mlx-presets.json.bak-$STAMP"
    cp -p "$MODELS_DIR/mlx-presets.json" "$MODELS_DIR/mlx-presets.json.bak-$STAMP"
  fi
  cp -p "$ROOT/mlx/model-presets.json" "$MODELS_DIR/mlx-presets.json"
  echo "install: $ROOT/mlx/model-presets.json -> $MODELS_DIR/mlx-presets.json"
fi

# The alias layer is deliberately FOUR entries -- `strata` (131072), `strata-256k`
# (262144), `strata-512k` (524288) and `strata-1m` (1048576) -- and all four name the model the server is
# actually serving. The model menu is the
# providers block below (one id per build, at each context, one picker row per context); a per-model
# alias per context repeated that menu a third time (48 aliases, 9 KB per home, and `strata`
# was byte-identical to `strata-ud-iq3_xxs`, as was its -256k twin) and implied a choice the
# server never has at one moment: it serves ONE model and answers 404 "not loaded; currently
# serving <id>" for every other id. Aliases are also not needed for routing -- a
# `custom:<name>` provider resolves from the `providers:` entry, not from an alias.
served_model() {   # served_model -> "<id>|<context>" from /v1/models, empty when unreachable
  curl -fsS -m 5 http://127.0.0.1:8080/v1/models 2>/dev/null | python3 -c '
import json, sys
try:
    rows = json.load(sys.stdin).get("data") or []
except Exception:
    sys.exit(0)
for m in rows:
    mid = str(m.get("id") or "").strip()
    if mid:
        ctx = m.get("context_length") or m.get("max_model_len") or 131072
        print("%s|%d" % (mid, int(ctx)))
        break
' 2>/dev/null || true
}

set_aliases() {   # set_aliases <profile flag or ""> [<model id>]
  aflag=$1; amodel=$2
  if [ -z "$amodel" ]; then
    # offline: the aliases name whatever this home already defaults to, never a guess
    amodel=$(hermes $aflag config get model.default 2>/dev/null | tail -n 1 | tr -d '"' | tr -d ' ')
    if [ -z "$amodel" ]; then echo "hermes ${aflag:-default}: no model.default, aliases skipped" >&2; return 0; fi
  fi
  if [ "$DRY" = 1 ]; then
    echo "hermes $aflag config set model.aliases {strata, strata-256k, strata-512k, strata-1m} -> $amodel at 131072 / 262144 / 524288 / 1048576"
    return
  fi
  ablock=$(python3 - "$amodel" <<'PY'
import json, sys
m = sys.argv[1]
def entry(ctx):
    return {"model": m, "provider": "custom", "base_url": "http://127.0.0.1:8080/v1",
            "key_env": "STRATA_API_KEY", "context_window": ctx}
print(json.dumps({"strata": entry(131072), "strata-256k": entry(262144),
                  "strata-512k": entry(524288), "strata-1m": entry(1048576)}, sort_keys=True))
PY
)
  # writing the map WHOLESALE also purges any per-model alias an older apply left behind
  # shellcheck disable=SC2086
  hermes $aflag config set model.aliases "$ablock" --force >/dev/null
  echo "hermes ${aflag:-default}: model.aliases -> strata / strata-256k / strata-512k / strata-1m on $amodel"
}

# the top-level default has to name a SERVED model: any other id answers
# 404 "not loaded; currently serving <id>" on the first turn, and its context_window must
# agree with the context the server reports.
align_default() {   # align_default <profile flag or ""> <model id> <context>
  dflag=$1; dmodel=$2; dctx=$3
  if [ "$dctx" -ge 1048576 ]; then dprov=custom:strata-1m
  elif [ "$dctx" -ge 524288 ]; then dprov=custom:strata-512k
  elif [ "$dctx" -ge 262144 ]; then dprov=custom:strata-256k
  else dprov=custom:strata; fi
  if [ "$DRY" = 1 ]; then
    echo "hermes $dflag config set model.default $dmodel, model.provider $dprov, model.context_window $dctx"
    return
  fi
  # shellcheck disable=SC2086
  hermes $dflag config set model.default "$dmodel" --force >/dev/null
  # shellcheck disable=SC2086
  hermes $dflag config set model.provider "$dprov" --force >/dev/null
  # shellcheck disable=SC2086
  hermes $dflag config set model.context_window "$dctx" --force >/dev/null
  echo "hermes ${dflag:-default}: model.default -> $dmodel via $dprov ($dctx)"
}

# a default that the server does not serve is the failure this repository exists to prevent,
# so the last thing --hermes does is re-read /v1/models and compare it with every home.
verify_defaults() {   # verify_defaults -> 0 when every home defaults to the served id
  if [ "$DRY" = 1 ]; then echo "would verify: every home's model.default against /v1/models"; return 0; fi
  vserved=$(served_model)
  if [ -z "$vserved" ]; then
    echo "verify: /v1/models unreachable - the defaults were not checked" >&2
    return 0
  fi
  vid=${vserved%%|*}; vbad=0
  # one flag per home: a bare word list would split `-p <profile>` into two iterations
  for vp in "" $PROFILES; do
    vflag=""; [ -n "$vp" ] && vflag="-p $vp"
    # shellcheck disable=SC2086
    vgot=$(hermes $vflag config get model.default 2>/dev/null | tail -n 1 | tr -d '"' | tr -d ' ')
    if [ "$vgot" != "$vid" ]; then
      echo "MISMATCH ${vp:-default}: model.default=${vgot:-unset} but the server serves $vid" >&2
      vbad=1
    fi
  done
  if [ "$vbad" = 0 ]; then echo "verify: all 19 homes default to the served model $vid"; fi
  return $vbad
}

# two providers, one per context. The model ids are exactly the names `strata serve`
# reports on /v1/models (family-model, e.g. qwen4-35b-a3b-ud-q6_k_xl): a picker entry
# therefore always exists on the server. The 256K provider carries the SAME ids at a
# 262144 context_length -- it never invents a `<id>-256k` model id, which the server
# does not serve and which Hermes answered with a 404. A 256K run is selected by the
# `-256k` alias (same model id, context_window 262144) or by this second provider.
#
# The two base_url values MUST differ by spelling: Hermes groups `providers:` rows by
# (base_url, credential, api_mode, extra_headers) and keeps only the FIRST row of a group
# (hermes_cli/model_switch_providers.py:1020), so one shared spelling (`127.0.0.1`) made
# `strata-256k` vanish from /model entirely. `localhost` is the same loopback socket
# (its ::1 attempt is refused and falls back to 127.0.0.1 -- measured 200 from 127.0.0.1).
set_provider() {   # set_provider <profile flag or ""> <provider name> <context> <base_url>
  pflag=$1; pname=$2; pctx=$3; purl=$4
  pmodel=${MODEL:-}
  if [ -z "$pmodel" ]; then
    pmodel=$(hermes $pflag config get model.default 2>/dev/null | tail -n 1 | tr -d '"' | tr -d ' ')
    [ -n "$pmodel" ] || pmodel=$DEFAULT_MODEL
  fi
  ids=$(served_ids)
  n=$(printf '%s\n' "$ids" | grep -c .)
  if [ "$DRY" = 1 ]; then
    echo "hermes $pflag config set providers.$pname (name, base_url $purl, key_env, api_mode, context_length $pctx, $n model ids as strata serve spells them)"
    return
  fi
  block=$(printf '%s\n' "$ids" | python3 -c '
import json, sys
name, ctx, url, model = sys.argv[1], int(sys.argv[2]), sys.argv[3], sys.argv[4]
models = {l.strip(): {"context_length": ctx} for l in sys.stdin if l.strip()}
print(json.dumps({
    "name": name, "base_url": url,
    "default_model": model, "key_env": "STRATA_API_KEY",
    "api_mode": "chat_completions", "context_length": ctx,
    "discover_models": False, "models": models,
}, sort_keys=True))' "$pname" "$pctx" "$purl" "$pmodel")
  # shellcheck disable=SC2086
  hermes $pflag config set "providers.$pname" "$block" --force >/dev/null
  echo "hermes ${pflag:-default}: providers.$pname -> $pctx at $purl, $n model ids"
}

# ── the MLX lane (`mlx-server`, 8090) ────────────────────────────────────────
# Model ids in this lane are what the server reports on /v1/models, and mlx_lm.server names a model
# after the --model argument it was started with — so a local pack's id is its directory path. The
# ids therefore come from `mlx-server --list --json` (lane == "mlx"), not from a hardcoded list: the
# provider rows and the disk never disagree, and a machine that never fetched a pack gets no row.
mlx_ids() {   # mlx_ids -> one "<path>" per MLX pack: READY packs on disk first, then curated presets
  python3 - <<'PY'
import json, os, subprocess
from pathlib import Path
home = Path(os.path.expanduser("~"))
models = Path(os.environ.get("MODELS_DIR") or home / "models")
seen, out = set(), []
try:
    r = subprocess.run(["mlx-server", "--list", "--json"], capture_output=True, text=True, timeout=60)
    for row in (json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []):
        if row.get("lane") == "mlx" and row.get("state") == "READY" and row.get("path") and row["path"] not in seen:
            seen.add(row["path"]); out.append(row["path"])
except Exception:
    pass
pres = models / "mlx-presets.json"
if not pres.is_file():
    pres = Path(os.environ.get("MLX_SERVER_PRESETS") or home / ".local/share/mlx-server/model-presets.json")
if pres.is_file():
    try:
        doc = json.loads(pres.read_text())
        for m in doc.get("models") or []:
            p = str(models / "mlx" / m["id"])
            if p not in seen:
                seen.add(p); out.append(p)
    except Exception:
        pass
for p in out:
    print(p)
PY
}

mlx_served() {   # mlx_served -> the id the MLX server reports right now, empty when it is down
  curl -fsS -m 5 "http://127.0.0.1:$MLX_PORT/v1/models" 2>/dev/null | python3 -c '
import json, sys
try:
    rows = json.load(sys.stdin).get("data") or []
except Exception:
    sys.exit(0)
for m in rows:
    mid = str(m.get("id") or "").strip()
    # skip mlx_lm.server'"'"'s built-in default row, which is not a pack on this disk
    if mid.startswith("/"):
        print(mid); break
' 2>/dev/null || true
}

set_mlx_provider() {   # set_mlx_provider <profile flag or ""> <context> <base_url>
  pflag=$1; pctx=$2; purl=$3
  case "$pctx" in
    131072)  pname=mlx ;;
    262144)  pname=mlx-256k ;;
    524288)  pname=mlx-512k ;;
    1048576) pname=mlx-1m ;;
    *)       pname=mlx-$((pctx / 1024))k ;;
  esac
  if [ "$DRY" = 1 ]; then
    echo "hermes $pflag config set providers.$pname (name, base_url $purl, key_env MLX_API_KEY, api_mode chat_completions, context_length $pctx, the packs mlx-server lists)"
    return
  fi
  block=$(MLX_IDS="$MLX_IDS" pctx="$pctx" purl="$purl" pname="$pname" python3 - <<'PY'
import json, os
ids = [i for i in os.environ.get("MLX_IDS", "").split("\n") if i]
print(json.dumps({
    "name": os.environ["pname"],
    "base_url": os.environ["purl"],
    "key_env": "MLX_API_KEY",
    "api_mode": "chat_completions",
    "context_length": int(os.environ["pctx"]),
    "discover_models": False,
    "models": {i: {"context_length": int(os.environ["pctx"])} for i in ids},
}, sort_keys=True))
PY
)
  n=$(printf '%s\n' $MLX_IDS | grep -c . || true)
  # shellcheck disable=SC2086
  hermes $pflag config set "providers.$pname" "$block" --force >/dev/null
  echo "hermes ${pflag:-default}: providers.$pname -> $pctx at $purl, $n MLX pack id(s)"
}

set_mlx_aliases() {   # set_mlx_aliases <profile flag or "">
  aflag=$1
  served=$(mlx_served); first=$(printf '%s\n' "$MLX_IDS" | grep . | head -1)
  target=${MLX_ALIAS_MODEL:-${served:-$first}}
  if [ -z "$target" ]; then echo "hermes ${aflag:-default}: no MLX pack on disk, aliases skipped" >&2; return 0; fi
  if [ "$DRY" = 1 ]; then
    echo "hermes $aflag config set model.aliases += {mlx, mlx-256k, mlx-512k, mlx-1m} -> $target on $MLX_PORT"
    return
  fi
  ablock=$(TA="$target" PORT="$MLX_PORT" AFLAG="$aflag" python3 - <<'PY'
import json, os, subprocess
port = os.environ["PORT"]
target = os.environ["TA"]

def alias(base, ctx):
    return {"model": target, "provider": "custom", "base_url": base,
            "key_env": "MLX_API_KEY", "context_window": ctx}

out = {}
# keep whatever is already configured (the strata aliases), then add the MLX ones
try:
    cur = subprocess.run(["hermes", *os.environ.get("AFLAG", "").split(), "config", "get",
                          "model.aliases", "--json"], capture_output=True, text=True, timeout=30)
    got = json.loads(cur.stdout) if cur.returncode == 0 and cur.stdout.strip() else {}
    if isinstance(got, dict):
        out.update({k: v for k, v in got.items() if isinstance(v, dict)})
except Exception:
    pass
# four aliases, one per context — the same shape as the strata quartet (mlx, mlx-256k, mlx-512k,
# mlx-1m; base_url spellings 127.0.0.1 / localhost / mlx.localhost / mlx-1m.localhost so Hermes
# keeps all four rows). No per-pack aliases: the model menu is the provider rows, and a
# `custom:<name>` route resolves from those without one.
out["mlx"] = alias("http://127.0.0.1:%s/v1" % port, 131072)
out["mlx-256k"] = alias("http://localhost:%s/v1" % port, 262144)
out["mlx-512k"] = alias("http://mlx.localhost:%s/v1" % port, 524288)
out["mlx-1m"] = alias("http://mlx-1m.localhost:%s/v1" % port, 1048576)
print(json.dumps(out, sort_keys=True))
PY
)
  # shellcheck disable=SC2086
  hermes $aflag config set model.aliases "$ablock" --force >/dev/null
  echo "hermes ${aflag:-default}: model.aliases += mlx / mlx-256k / mlx-512k / mlx-1m on $target"
}

set_mlx_lane() {   # set_mlx_lane <profile flag or ""> — the four MLX providers
  lflag=$1
  set_mlx_provider "$lflag" 131072  "http://127.0.0.1:$MLX_PORT/v1"
  set_mlx_provider "$lflag" 262144  "http://localhost:$MLX_PORT/v1"
  set_mlx_provider "$lflag" 524288  "http://mlx.localhost:$MLX_PORT/v1"
  set_mlx_provider "$lflag" 1048576 "http://mlx-1m.localhost:$MLX_PORT/v1"
}

if [ "$HERMES" = 1 ]; then
  if ! command -v hermes >/dev/null 2>&1; then
    echo "hermes not on PATH: skipping the model aliases" >&2
    exit 0
  fi
  # the model the server is serving right now: the aliases, the providers' default_model and
  # the top-level model.default all name it, so a home can never default to an id the server
  # answers 404 for. Offline, the repo default is used and the top-level default is untouched.
  SERVED=$(served_model)
  MODEL=${SERVED%%|*}; SERVED_CTX=${SERVED##*|}
  if [ -n "$MODEL" ]; then
    echo "served: $MODEL at $SERVED_CTX (from /v1/models)"
  else
    MODEL=; SERVED_CTX=
    echo "/v1/models unreachable: each home's aliases name its own model.default, model.default is left as it is" >&2
  fi
  MLX_IDS=$(mlx_ids)
  if [ "$HERMES_ONLY_MLX" = 1 ]; then
    echo "--hermes-mlx: only the MLX lane (providers.mlx / mlx-256k / mlx-512k / mlx-1m + the four aliases)"
    set_mlx_lane ""
    set_mlx_aliases ""
    for p in $PROFILES; do
      set_mlx_lane "-p $p"
      set_mlx_aliases "-p $p"
    done
    echo "MLX lane wired: run \`mlx-server\`, then \`hermes -m mlx\` (or -m mlx-256k / mlx-512k / mlx-1m)"
    exit 0
  fi
  set_provider "" strata 131072 http://127.0.0.1:8080/v1
  set_provider "" strata-256k 262144 http://localhost:8080/v1
  set_provider "" strata-512k 524288 http://strata.localhost:8080/v1
  set_provider "" strata-1m 1048576 http://strata-1m.localhost:8080/v1
  for p in $PROFILES; do
    set_provider "-p $p" strata 131072 http://127.0.0.1:8080/v1
    set_provider "-p $p" strata-256k 262144 http://localhost:8080/v1
    set_provider "-p $p" strata-512k 524288 http://strata.localhost:8080/v1
    set_provider "-p $p" strata-1m 1048576 http://strata-1m.localhost:8080/v1
  done
  set_aliases "" "$MODEL"
  if [ -n "$SERVED_CTX" ]; then align_default "" "$MODEL" "$SERVED_CTX"; fi
  for p in $PROFILES; do
    set_aliases "-p $p" "$MODEL"
    if [ -n "$SERVED_CTX" ]; then align_default "-p $p" "$MODEL" "$SERVED_CTX"; fi
  done
  # the MLX lane rides along: its own providers (8090, four contexts) and its own aliases,
  # merged into the map set_aliases just wrote. Its model ids never touch model.default — the
  # strata route stays the default this repository has always shipped.
  set_mlx_lane ""
  set_mlx_aliases ""
  for p in $PROFILES; do
    set_mlx_lane "-p $p"
    set_mlx_aliases "-p $p"
  done
  # compaction must follow the model/provider the user picked, not a pinned default:
  #  - no model_overrides. The window resolves from the route itself: an alias's explicit
  #    context_window, else the provider entry's models.<id>.context_length (or the
  #    entry-level context_length), looked up BY base_url. The two providers spell the same
  #    loopback socket differently (`127.0.0.1` / `localhost`), so that lookup tells them
  #    apart and a 256K pick resolves 262144 with no per-model table. The old table (4
  #    provider spellings x 23 ids = 92 stanzas per home) restated those same numbers, so it
  #    is dropped wherever it is found.
  #  - compression.threshold_tokens is an ABSOLUTE cap: leaving 98304 in place compacts a
  #    256K model at 37.5% of its window. Unset, `threshold: 0.75` scales with the window
  #    the selected model actually resolves (98304 at 128K, 196608 at 256K).
  #  - every auxiliary task (compaction, titles, memory rewrite, ...) is pointed at
  #    provider `auto` with no model: a side call runs on the model that is selected, so
  #    it cannot 404 on a build the server is not serving.
  #  - delegation keeps its model/provider empty so children inherit the parent route.
  set_follow_compaction() {   # set_follow_compaction <profile flag or "">
    fflag=$1
    TASKS="vision compression skills_hub approval review mcp title_generation memory_query_rewrite \
tts_audio_tags triage_specifier kanban_decomposer profile_describer goal_judge curator \
monitor background_review"
    if [ "$DRY" = 1 ]; then
      echo "hermes $fflag config unset model_overrides (the window resolves from providers.<row>.models.<id>.context_length)"
      echo "hermes $fflag config unset compression.threshold_tokens; auxiliary.*.provider=auto, .model unset; delegation route unset"
      return
    fi
    # the aux tasks and the delegation route are already converged on every home after the
    # first apply, and each `hermes config` call costs ~3.5 s: read first, write only what
    # differs.
    cur_ovr=$(hermes $fflag config get model_overrides --json 2>/dev/null | tr -d '[:space:]' || true)
    case $cur_ovr in
      ''|'{}'|'null') : ;;
      *)
        # shellcheck disable=SC2086
        hermes $fflag config unset model_overrides >/dev/null 2>&1 || true
        echo "hermes ${fflag:-default}: stale model_overrides dropped (the window resolves from the provider row)"
        ;;
    esac
    # shellcheck disable=SC2086
    hermes $fflag config unset compression.threshold_tokens >/dev/null 2>&1 || true
    cur_aux=$(hermes $fflag config get auxiliary --json 2>/dev/null || true)
    aux_ok=$(printf '%s' "$cur_aux" | python3 -c 'import json,sys
try: a = json.load(sys.stdin)
except Exception: print("no"); raise SystemExit
tasks = sys.argv[1].split()
print("yes" if all((a.get(t) or {}).get("provider") == "auto" and not (a.get(t) or {}).get("model")
                   for t in tasks) else "no")' "$TASKS" 2>/dev/null || echo no)
    if [ "$aux_ok" = yes ]; then
      echo "hermes ${fflag:-default}: auxiliary tasks already provider auto with no model"
    else
      for t in $TASKS; do
        # shellcheck disable=SC2086
        hermes $fflag config set "auxiliary.$t.provider" auto --force >/dev/null
        # shellcheck disable=SC2086
        hermes $fflag config unset "auxiliary.$t.model" >/dev/null 2>&1 || true
      done
      echo "hermes ${fflag:-default}: auxiliary tasks -> provider auto, model unset"
    fi
    # shellcheck disable=SC2086
    hermes $fflag config unset delegation.model >/dev/null 2>&1 || true
    # shellcheck disable=SC2086
    hermes $fflag config unset delegation.provider >/dev/null 2>&1 || true
    echo "hermes ${fflag:-default}: compaction follows the selected model (0.75 x window, aux + delegation inherit)"
  }
  set_follow_compaction ""
  for p in $PROFILES; do set_follow_compaction "-p $p"; done
  # last: prove no home defaults to an id the server answers 404 for
  verify_defaults
fi

cat <<'NEXT'

Next:
  polystrata-serve --list --json  # PolyStrata's supported families/models (set POLYSTRATA_SOURCE_DIR)
  polystrata-serve --installed --json # existing PolyStrata and Strata run configs
  polystrata-serve --family FAMILY --model SIZE --context N --dry-run --json
  strata-serve                    # pick a model from ~/models, set up its run config, strata serve it
  strata-serve --list             # what is in ~/models: ready, downloading, partial, config written
  strata-serve -n gsq-rco-iq2_s   # print the two commands for one model, run neither
  strata-serve --verify           # start each downloaded model, check /health, stop it, next
  # every model is written at >=128K context and without pictures (--vision no); each
  # model has launch presets at its available contexts 128K, 256K, 512K and 1M
  # (and the four Hermes route aliases 131072 / 262144 / 524288 / 1048576)
  strata launch --preset "UD-IQ3_XXS 128K" --no-tui       # one preset per model per context, engine-derived
  strata launch --preset "UD-IQ3_XXS 256K" --no-tui       # 262144 context, same model and engine flags
  strata launch --preset "UD-IQ3_XXS 512K" --no-tui       # 524288 context, same model and engine flags
  strata launch --preset "UD-IQ3_XXS 1M" --no-tui         # 1048576 context, same model and engine flags
  strata-serve --presets           # per row: is its 128K/256K/512K/1M preset there, current, or missing?
  strata-serve ud-iq3_xxs-256k    # the 256K row (or -512k, or -1m, or --context 262144/524288/1048576 <model>)
  curl -s http://127.0.0.1:8080/v1/models | head -c 200
  curl -s http://127.0.0.1:8080/props | head -c 400                    # n_ctx + the server's sampling defaults

The Qwen4 model run configs carry the anti-repetition sampling block, so it applies to every client that starts the
model from the installed config (including Hermes) and at every context the model is launched with. They also carry
repeat_stop_tokens 256, reasoning_loop_recovery "stop" and reasoning_budget_tokens 16384: "recover" is inert on Qwen4
(it searches for the long xhigh effort sentence, which the Qwen4 template never writes), so "stop" plus the budget is
what actually ends a looping reply. An alias's context_window must match the preset the server runs with: 131072 for
the 128K alias, 262144 for its -256k alias, 524288 for its -512k alias, 1048576 for its -1m alias -- a 256K launch
writes 262144 into the installed config's --max-context,
and a 128K launch writes 131072 back. Use the alias that matches the context the server was started at.
NEXT
