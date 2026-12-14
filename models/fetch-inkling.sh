#!/bin/sh
# Inkling-2-Mini (every build the Strata engine supports), latest HF CLI through uv, one file at a time.
# Layout: ~/models/inkling/inkling-2-mini/<build>/   + shared/ (tokenizer, config, dflash2 drafter)
set -eu
export HF_TOKEN=$(grep -m1 '^export HF_TOKEN=' "$HOME/.bashrc" | sed 's/^export HF_TOKEN="\{0,1\}\([^"]*\)"\{0,1\}$/\1/')
hf() { uvx --from huggingface-hub hf "$@"; }
ST=5623ceb47d7a01db827460ce1c23e7818a75661b      # strata-engine/Inkling-2-Mini-Strata
DF=04ecd36faef74e696f0a7b6b3c119264442a6234      # strata-engine/Inkling-2-Mini-DFlash2
ISTA=f0da1097633dd7c2f5733e4077cff861be122245    # ISTA-DASLab/Inkling-2-Mini-GSQ-RCO-GGUF
UNS=8078d149286eec7193795413b9e0643da6d11fa1     # unsloth/Inkling-2-Mini-GGUF
I=$HOME/models/inkling/inkling-2-mini
links() { q=$1
  ln -sf ../shared/dflash2.safetensors ../shared/tokenizer.json ../shared/tokenizer_config.json \
          ../shared/chat_template.jinja ../shared/config.json ../shared/special_tokens_map.json "$q/"
  rm -rf "$q/.cache"; }

mkdir -p "$I/shared"
echo "== shared: tokenizer + config"
hf download strata-engine/Inkling-2-Mini-Strata --include 'tokenizer.json' --include 'tokenizer_config.json' \
  --include 'chat_template.jinja' --include 'config.json' --include 'special_tokens_map.json' \
  --revision $ST --local-dir "$I/shared"
echo "== shared: dflash2 drafter (552 MB)"
# older runs renamed the file to dflash2.safetensors; move it back so hf sees it
# under its repo name and skips the download instead of fetching it again
if [ -f "$I/shared/dflash2.safetensors" ] && [ ! -L "$I/shared/dflash2.safetensors" ] \
   && [ ! -e "$I/shared/Inkling-2-Mini-DFlash2-mix.safetensors" ]; then
  mv "$I/shared/dflash2.safetensors" "$I/shared/Inkling-2-Mini-DFlash2-mix.safetensors"
fi
hf download strata-engine/Inkling-2-Mini-DFlash2 Inkling-2-Mini-DFlash2-mix.safetensors --revision $DF --local-dir "$I/shared"
# keep the repo-named file (so a re-run finds it and skips the download) and expose
# the stable name the loaders use as a symlink
ln -sfn Inkling-2-Mini-DFlash2-mix.safetensors "$I/shared/dflash2.safetensors"
rm -rf "$I/shared/.cache"

echo "== SQ-20 (19.4 GB)"; mkdir -p "$I/sq-20"
hf download strata-engine/Inkling-2-Mini-Strata Inkling-2-Mini-SQv2-20.strata Inkling-2-Mini-Vision-v2.strata --revision $ST --local-dir "$I/sq-20"; links "$I/sq-20"
echo "== SQ-15 (14.3 GB)"; mkdir -p "$I/sq-15"
hf download strata-engine/Inkling-2-Mini-Strata Inkling-2-Mini-SQ-15.strata Inkling-2-Mini-Vision-v2.strata --revision $ST --local-dir "$I/sq-15"; links "$I/sq-15"
echo "== SQ-10 (10.5 GB)"; mkdir -p "$I/sq-10"
hf download strata-engine/Inkling-2-Mini-Strata Inkling-2-Mini-SQ-10.strata Inkling-2-Mini-Vision-v2.strata --revision $ST --local-dir "$I/sq-10"; links "$I/sq-10"
echo "== GSQ-RCO-IQ3_S (11.4 GB)"; mkdir -p "$I/gsq-rco-iq3_s"
hf download ISTA-DASLab/Inkling-2-Mini-GSQ-RCO-GGUF Inkling-2-Mini-GSQ-RCO-IQ3_S.gguf --revision $ISTA --local-dir "$I/gsq-rco-iq3_s"; links "$I/gsq-rco-iq3_s"
echo "== UD-Q4_K_XL (17.6 GB)"; mkdir -p "$I/ud-q4_k_xl"
hf download unsloth/Inkling-2-Mini-GGUF Inkling-2-Mini-UD-Q4_K_XL.gguf --revision $UNS --local-dir "$I/ud-q4_k_xl"; links "$I/ud-q4_k_xl"

echo "=== done ==="; du -sh "$I"
