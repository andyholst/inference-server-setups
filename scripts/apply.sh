#!/bin/sh
# Copy this repository's setup files into place, with timestamped backups.
#
#   ./scripts/apply.sh --dry-run          show what would change, change nothing
#   ./scripts/apply.sh                    copy the Strata launch presets + model run config
#   ./scripts/apply.sh --hermes           also add the model aliases to the Hermes profiles below
#
# Nothing is deleted; every target that is replaced keeps a .bak-<timestamp> copy beside it.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
STAMP=$(date +%Y%m%d-%H%M%S)
DRY=0
HERMES=0
PROFILES="ai-matrix-trends hermes-llm llgenie-architect llgenie-tester local-llm"

for arg in "$@"; do
  case $arg in
    --dry-run|-n) DRY=1 ;;
    --hermes) HERMES=1 ;;
    *) echo "unknown option: $arg" >&2; exit 2 ;;
  esac
done

PRESETS="gsq-rco-iq3_s-128k-hermes-tuned.json gsq-rco-iq3_s-256k-hermes-tuned.json gsq-rco-iq2_s-128k.json"
CONFIGS="strata-qwen4-35b-a3b-gsq-rco-iq3_s.json strata-qwen4-35b-a3b-gsq-rco-iq2_s.json"
PRESET_DIR=$HOME/.config/strata/launch-presets
CONFIG_DIR=$HOME/.local/share/strata/install

copy() {   # copy <source> <target-dir>
  src=$1; dir=$2
  if [ ! -f "$src" ]; then echo "missing: $src" >&2; exit 1; fi
  mkdir -p "$dir"
  if [ -f "$dir/$(basename "$src")" ]; then
    echo "backup: $dir/$(basename "$src").bak-$STAMP"
    [ "$DRY" = 1 ] || cp -p "$dir/$(basename "$src")" "$dir/$(basename "$src").bak-$STAMP"
  fi
  echo "install: $src -> $dir/"
  [ "$DRY" = 1 ] || cp -p "$src" "$dir/"
}

for p in $PRESETS; do
  copy "$ROOT/strata/launch-presets/$p" "$PRESET_DIR"
done
for c in $CONFIGS; do
  copy "$ROOT/strata/model-configs/$c" "$CONFIG_DIR"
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
  for p in $PROFILES; do
    add_alias "-p $p" strata-qwen4-iq3-s-128k qwen4-35b-a3b-gsq-rco-iq3_s 131072
    add_alias "-p $p" strata-qwen4-iq3-s-256k qwen4-35b-a3b-gsq-rco-iq3_s 262144
    add_alias "-p $p" strata-qwen4-iq2-s-128k qwen4-35b-a3b-gsq-rco-iq2_s 131072
  done
fi

cat <<'NEXT'

Next:
  strata launch --preset "GSQ-RCO-IQ3_S 128K Hermes Tuned" --no-tui    # or the 256K one
  strata launch --preset "GSQ-RCO-IQ2_S 128K (2)" --no-tui             # the IQ2_S + MTP setup
  curl -s http://127.0.0.1:8080/v1/models | head -c 200

The IQ3_S model run config supplies the anti-repetition sampling, so it applies to every client
that starts the model from the installed config (including Hermes). The IQ2_S config carries no
sampling block: requests that name none get the server's Qwen4 card defaults. An alias's context_window
must match the preset the server runs with: 131072 for 128K or IQ2_S, 262144 for 256K.
NEXT
