#!/bin/sh
# Copy this repository's setup files into place, with timestamped backups.
#
#   ./scripts/apply.sh --dry-run          show what would change, change nothing
#   ./scripts/apply.sh                    copy the launch presets, the model run configs,
#                                         strata-serve into ~/bin and the download scripts
#                                         + DOWNLOAD-COMMANDS.md into ~/models
#   ./scripts/apply.sh --hermes           also add the model aliases to the Hermes profiles below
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

PRESETS="gsq-rco-iq3_s-128k-hermes-tuned.json gsq-rco-iq3_s-256k-hermes-tuned.json gsq-rco-iq2_s-128k.json gsq-rco-iq2_s-256k.json"
CONFIGS="strata-qwen4-35b-a3b-gsq-rco-iq3_s.json strata-qwen4-35b-a3b-gsq-rco-iq2_s.json strata-qwen4-35b-a3b-gsq-rco-iq3_xxs.json"
PRESET_DIR=$HOME/.config/strata/launch-presets
CONFIG_DIR=$HOME/.local/share/strata/install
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

if [ "$HERMES" = 1 ]; then
  if ! command -v hermes >/dev/null 2>&1; then
    echo "hermes not on PATH: skipping the model aliases" >&2
    exit 0
  fi
  add_alias "" strata-qwen4-iq3-s-128k qwen4-35b-a3b-gsq-rco-iq3_s 131072
  add_alias "" strata-qwen4-iq3-s-256k qwen4-35b-a3b-gsq-rco-iq3_s 262144
  add_alias "" strata-qwen4-iq2-s-128k qwen4-35b-a3b-gsq-rco-iq2_s 131072
  add_alias "" strata-qwen4-iq2-s-256k qwen4-35b-a3b-gsq-rco-iq2_s 262144
  # the short alias follows the IQ2_S preset that is serving now (the 256K one in this record)
  add_alias "" strata-qwen4-iq2-s      qwen4-35b-a3b-gsq-rco-iq2_s 262144
  for p in $PROFILES; do
    add_alias "-p $p" strata-qwen4-iq3-s-128k qwen4-35b-a3b-gsq-rco-iq3_s 131072
    add_alias "-p $p" strata-qwen4-iq3-s-256k qwen4-35b-a3b-gsq-rco-iq3_s 262144
    add_alias "-p $p" strata-qwen4-iq2-s-128k qwen4-35b-a3b-gsq-rco-iq2_s 131072
    add_alias "-p $p" strata-qwen4-iq2-s-256k qwen4-35b-a3b-gsq-rco-iq2_s 262144
    add_alias "-p $p" strata-qwen4-iq2-s      qwen4-35b-a3b-gsq-rco-iq2_s 262144
  done
fi

cat <<'NEXT'

Next:
  strata-serve                    # pick a model from ~/models, set up its run config, strata serve it
  strata-serve --list             # what is in ~/models: ready, downloading, partial, config written
  strata-serve -n gsq-rco-iq2_s   # print the two commands for one model, run neither
  strata-serve --verify           # start each downloaded model, check /health, stop it, next
  # every model is written at >=128K context and without pictures (--vision no)
  strata launch --preset "GSQ-RCO-IQ3_S 128K Hermes Tuned" --no-tui    # or the 256K one
  strata launch --preset "GSQ-RCO-IQ2_S 128K" --no-tui                 # the IQ2_S + MTP setup at 131072
  strata launch --preset "GSQ-RCO-IQ2_S 256K" --no-tui                 # the same at 262144 (serving now)
  curl -s http://127.0.0.1:8080/v1/models | head -c 200
  curl -s http://127.0.0.1:8080/props | head -c 400                    # n_ctx + the server's sampling defaults

The Qwen4 model run configs carry the anti-repetition sampling block, so it applies to every client that starts the
model from the installed config (including Hermes) and at every context the model is launched with. They also carry
repeat_stop_tokens 256, reasoning_loop_recovery "stop" and reasoning_budget_tokens 16384: "recover" is inert on Qwen4
(it searches for the long xhigh effort sentence, which the Qwen4 template never writes), so "stop" plus the budget is
what actually ends a looping reply. An alias's context_window must match the preset the server runs with: 131072 for
128K, 262144 for 256K -- a 256K launch also writes 262144 into the installed config's --max-context.
NEXT
