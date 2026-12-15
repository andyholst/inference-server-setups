#!/bin/sh
# Copy this repository's setup files into place, with timestamped backups.
#
#   ./scripts/apply.sh --dry-run          show what would change, change nothing
#   ./scripts/apply.sh                    copy the launch presets, the model run configs,
#                                         strata-serve into ~/bin and the download scripts
#                                         + DOWNLOAD-COMMANDS.md into ~/models
#   ./scripts/apply.sh --hermes           also write the two providers (strata 131072, strata-256k 262144,
#                                         the same model ids strata serve reports) and the model aliases
#                                         into the Hermes homes listed below
#
# Nothing is deleted; every target that is replaced keeps a .bak-<timestamp> copy beside it.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
STAMP=$(date +%Y%m%d-%H%M%S)
DRY=0
HERMES=0
PROFILES="ai-matrix-trends hermes-llm llgenie-architect llgenie-business-analyst llgenie-ci-pipelines-maintainer llgenie-documentation-maintainer llgenie-engine-improver llgenie-issse-implementer llgenie-planner llgenie-pr-merge-conflict llgenie-pr-reviever llgenie-product-manager llgenie-security llgenie-status-keeper llgenie-tester local-llm probe-lane-2836 singularity"

for arg in "$@"; do
  case $arg in
    --dry-run|-n) DRY=1 ;;
    --hermes) HERMES=1 ;;
    *) echo "unknown option: $arg" >&2; exit 2 ;;
  esac
done

PRESETS=$(cd "$ROOT/strata/launch-presets" && ls *.json)   # one preset per served model
CONFIGS="strata-qwen4-35b-a3b-gsq-rco-iq3_s.json strata-qwen4-35b-a3b-gsq-rco-iq2_s.json strata-qwen4-35b-a3b-gsq-rco-iq3_xxs.json"
PRESET_DIR=$HOME/.config/strata/launch-presets
CONFIG_DIR=$HOME/.local/share/strata/install
TUNING_DIR=$HOME/.config/strata/presets    # `strata presets` store: one <id>.json per tuned preset
BIN_DIR=$HOME/bin
MODELS_DIR=$HOME/models
DOWNLOADS="DOWNLOAD-COMMANDS.md fetch-all.sh fetch-qwen4.sh fetch-inkling.sh"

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
for d in $DOWNLOADS; do
  copy "$ROOT/models/$d" "$MODELS_DIR"
done

# one alias per preset: its name, the model id and the context that preset starts the server with
add_alias() {   # add_alias <profile flag or ""> <alias> <model> <context>
  flag=$1; alias=$2; model=$3; ctx=$4
  K=model.aliases.$alias
  if [ "$DRY" = 1 ]; then
    echo "hermes $flag config set $K.* ($model, provider, base_url, key_env, context_window $ctx)"
    return
  fi
  # shellcheck disable=SC2086
  hermes $flag config set "$K.model"          "$model"                      --force >/dev/null
  hermes $flag config set "$K.provider"       custom                        --force >/dev/null
  hermes $flag config set "$K.base_url"       http://127.0.0.1:8080/v1      --force >/dev/null
  hermes $flag config set "$K.key_env"        STRATA_API_KEY                --force >/dev/null
  hermes $flag config set "$K.context_window" "$ctx"                        --force >/dev/null
  echo "hermes ${flag:-default}: $K -> $ctx"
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
  ids=$(cd "$ROOT/strata/launch-presets" && for f in *-128k.json; do
          python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d["family"]+"-"+d["model"].lower())' "$f"
        done | grep -v q2_k_xl | sort -u)
  n=$(printf '%s\n' "$ids" | grep -c .)
  if [ "$DRY" = 1 ]; then
    echo "hermes $pflag config set providers.$pname (name, base_url $purl, key_env, api_mode, context_length $pctx, $n model ids as strata serve spells them)"
    return
  fi
  block=$(printf '%s\n' "$ids" | python3 -c '
import json, sys
name, ctx, url = sys.argv[1], int(sys.argv[2]), sys.argv[3]
models = {l.strip(): {"context_length": ctx} for l in sys.stdin if l.strip()}
print(json.dumps({
    "name": name, "base_url": url,
    "default_model": "qwen4-35b-a3b-ud-iq3_xxs", "key_env": "STRATA_API_KEY",
    "api_mode": "chat_completions", "context_length": ctx,
    "discover_models": False, "models": models,
}, sort_keys=True))' "$pname" "$pctx" "$purl")
  # shellcheck disable=SC2086
  hermes $pflag config set "providers.$pname" "$block" --force >/dev/null
  echo "hermes ${pflag:-default}: providers.$pname -> $pctx at $purl, $n model ids"
}

if [ "$HERMES" = 1 ]; then
  if ! command -v hermes >/dev/null 2>&1; then
    echo "hermes not on PATH: skipping the model aliases" >&2
    exit 0
  fi
  set_provider "" strata 131072 http://127.0.0.1:8080/v1
  set_provider "" strata-256k 262144 http://localhost:8080/v1
  for p in $PROFILES; do
    set_provider "-p $p" strata 131072 http://127.0.0.1:8080/v1
    set_provider "-p $p" strata-256k 262144 http://localhost:8080/v1
  done
  # one alias per model and context: the <x> alias is the 128K launch, the <x>-256k
  # alias is the same model id with a 262144 context_window. Named the way the model
  # id reads: qwen4-35b-a3b-<x> -> strata-<x>, inkling-2-mini-<x> -> strata-inkling-<x>.
  add_alias "" strata qwen4-35b-a3b-ud-iq3_xxs 131072
  add_alias "" strata-256k qwen4-35b-a3b-ud-iq3_xxs 262144
  while IFS='|' read -r mid ctx; do
    [ -n "$mid" ] || continue
    # the two Q2_K_XL builds are listed in strata-serve but the engine refuses
    # them on this GPU (sm_89) and no run config is written for them: no aliases
    case $mid in *q2_k_xl*) continue ;; esac
    case $mid in
      qwen4-35b-a3b-*)   a=strata-${mid#qwen4-35b-a3b-} ;;
      inkling-2-mini-*)  a=strata-inkling-${mid#inkling-2-mini-} ;;
      *)                 a=strata-$mid ;;
    esac
    add_alias "" "$a" "$mid" "$ctx"
    add_alias "" "${a}-256k" "$mid" 262144
    for p in $PROFILES; do
      add_alias "-p $p" "$a" "$mid" "$ctx"
      add_alias "-p $p" "${a}-256k" "$mid" 262144
    done
  done <<EOF
$(cd "$ROOT/strata/launch-presets" && for f in *-128k.json; do
    python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); f=d["family"]; print(f+"-"+d["model"].lower()+"|"+str(d.get("context") or 131072))' "$f"
  done)
EOF

  # compaction must follow the model/provider the user picked, not a pinned default:
  #  - model_overrides is keyed by PROVIDER name (explicit, wins before the URL-scoped
  #    custom_providers lookup, which is first-entry-wins and cannot tell two providers on
  #    one port apart). Both spellings are written because the runtime accepts
  #    `strata-256k` and `custom:strata-256k` alike.
  #  - compression.threshold_tokens is an ABSOLUTE cap: leaving 98304 in place compacts a
  #    256K model at 37.5% of its window. Unset, `threshold: 0.75` scales with the window
  #    the selected model actually resolves (98304 at 128K, 196608 at 256K).
  #  - every auxiliary task (compaction, titles, memory rewrite, ...) is pointed at
  #    provider `auto` with no model: a side call runs on the model that is selected, so
  #    it cannot 404 on a build the server is not serving.
  #  - delegation keeps its model/provider empty so children inherit the parent route.
  set_follow_compaction() {   # set_follow_compaction <profile flag or "">
    fflag=$1
    fids=$(cd "$ROOT/strata/launch-presets" && for f in *-128k.json; do
             python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d["family"]+"-"+d["model"].lower())' "$f"
           done | grep -v q2_k_xl | sort -u)
    ovr=$(printf '%s\n' "$fids" | python3 -c '
import json, sys
ids = [l.strip() for l in sys.stdin if l.strip()]
def sec(ctx):
    return {i: {"context_window": ctx} for i in ids}
print(json.dumps({
    "strata": sec(131072), "custom:strata": sec(131072),
    "strata-256k": sec(262144), "custom:strata-256k": sec(262144),
}, sort_keys=True))')
    if [ "$DRY" = 1 ]; then
      echo "hermes $fflag config set model_overrides (per provider, 131072 / 262144)"
      echo "hermes $fflag config unset compression.threshold_tokens; auxiliary.*.provider=auto, .model unset; delegation route unset"
      return
    fi
    # shellcheck disable=SC2086
    hermes $fflag config set model_overrides "$ovr" --force >/dev/null
    # shellcheck disable=SC2086
    hermes $fflag config unset compression.threshold_tokens >/dev/null 2>&1
    for t in vision compression skills_hub approval review mcp title_generation memory_query_rewrite \
             tts_audio_tags triage_specifier kanban_decomposer profile_describer goal_judge curator \
             monitor background_review; do
      # shellcheck disable=SC2086
      hermes $fflag config set "auxiliary.$t.provider" auto --force >/dev/null
      # shellcheck disable=SC2086
      hermes $fflag config unset "auxiliary.$t.model" >/dev/null 2>&1
    done
    # shellcheck disable=SC2086
    hermes $fflag config unset delegation.model >/dev/null 2>&1
    # shellcheck disable=SC2086
    hermes $fflag config unset delegation.provider >/dev/null 2>&1
    echo "hermes ${fflag:-default}: compaction follows the selected model (0.75 x window, aux + delegation inherit)"
  }
  set_follow_compaction ""
  for p in $PROFILES; do set_follow_compaction "-p $p"; done
fi

cat <<'NEXT'

Next:
  strata-serve                    # pick a model from ~/models, set up its run config, strata serve it
  strata-serve --list             # what is in ~/models: ready, downloading, partial, config written
  strata-serve -n gsq-rco-iq2_s   # print the two commands for one model, run neither
  strata-serve --verify           # start each downloaded model, check /health, stop it, next
  # every model is written at >=128K context and without pictures (--vision no); each
  # model has a 128K and a 256K launch preset (and a 128K / -256k Hermes alias)
  strata launch --preset "UD-IQ3_XXS 128K" --no-tui       # one preset per model per context, engine-derived
  strata launch --preset "UD-IQ3_XXS 256K" --no-tui       # 262144 context, same model and engine flags
  strata-serve --presets           # per row: is its 128K/256K preset there, current, or missing?
  strata-serve ud-iq3_xxs-256k    # the 256K row (or -n gsq-rco-iq2_s-256k, or --context 262144 gsq-rco-iq2_s)
  curl -s http://127.0.0.1:8080/v1/models | head -c 200
  curl -s http://127.0.0.1:8080/props | head -c 400                    # n_ctx + the server's sampling defaults

The Qwen4 model run configs carry the anti-repetition sampling block, so it applies to every client that starts the
model from the installed config (including Hermes) and at every context the model is launched with. They also carry
repeat_stop_tokens 256, reasoning_loop_recovery "stop" and reasoning_budget_tokens 16384: "recover" is inert on Qwen4
(it searches for the long xhigh effort sentence, which the Qwen4 template never writes), so "stop" plus the budget is
what actually ends a looping reply. An alias's context_window must match the preset the server runs with: 131072 for
the 128K alias, 262144 for its -256k alias -- a 256K launch writes 262144 into the installed config's --max-context,
and a 128K launch writes 131072 back. Use the alias that matches the context the server was started at.
NEXT
