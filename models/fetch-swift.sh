#!/bin/sh
# Swift 1.5 (Qwen3.8-Flash-Next fine-tune, the builds the Strata engine supports), latest HF CLI through uv, one file at a time.
# Layout: ~/models/flashnext/swift-1.5/<build>/   + shared/ (mmproj, the shared picture reader)
# Sizes: IQ2_XS, IQ3_XXS, IQ3_S (two shards each); Q2_0 is qwen-only in setup.py.
set -eu
export HF_TOKEN=$(grep -m1 '^export HF_TOKEN=' "$HOME/.bashrc" | sed 's/^export HF_TOKEN="\{0,1\}\([^"]*\)"\{0,1\}$/\1/')
hf() { uvx --from huggingface-hub hf "$@"; }
SW=99bb8f7f95c7aa7b24a36a7786a4f657b30f5d3d     # ukisai/Swift-1.5-Qwen3.8-Flash-Next-GSQ-RCO-GGUF (setup.py HF_REVISIONS)
S=$HOME/models/flashnext/swift-1.5
MM=mmproj-Swift-Qwen3.8-Flash-Next-BF16.gguf
link() { q=$1
  ln -sfn ../shared/$MM "$q/$MM"
  rm -rf "$q/.cache"; }

mkdir -p "$S/shared"
echo "== shared: $MM"
hf download ukisai/Swift-1.5-Qwen3.8-Flash-Next-GSQ-RCO-GGUF "$MM" --revision $SW --local-dir "$S/shared"
rm -rf "$S/shared/.cache"

for n in IQ2_XS IQ3_XXS IQ3_S; do
  lc=$(echo "$n" | tr 'A-Z' 'a-z')
  echo "== $n (2 shards)"
  mkdir -p "$S/$lc"
  hf download ukisai/Swift-1.5-Qwen3.8-Flash-Next-GSQ-RCO-GGUF \
    "Swift-Qwen3.8-Flash-Next-GSQ-RCO-$n-00001-of-00002.gguf" \
    "Swift-Qwen3.8-Flash-Next-GSQ-RCO-$n-00002-of-00002.gguf" \
    --revision $SW --local-dir "$S/$lc"
  link "$S/$lc"
done

echo "=== done ==="; du -sh "$S"
