#!/bin/sh
# Ornith-1.5-35B-A3B (every build the Strata engine supports), latest HF CLI through uv, one file at a time.
# Layout: ~/models/ornith/ornith-1.5-35b-a3b/<build>/   + shared/ (mmproj, the shared picture reader)
# One GGUF per size (Q4_K_M, Q5_K_M, Q6_K, Q8_0); the engine cuts the tokenizer from the file on install.
set -eu
export HF_TOKEN=$(grep -m1 '^export HF_TOKEN=' "$HOME/.bashrc" | sed 's/^export HF_TOKEN="\{0,1\}\([^"]*\)"\{0,1\}$/\1/')
hf() { uvx --from huggingface-hub hf "$@"; }
ORN=12393612fd4f730ff5aadc23e9b8f9648aa49ceb    # ornith-ai/Ornith-1.5-35B-A3B-GGUF (setup.py HF_REVISIONS)
O=$HOME/models/ornith/ornith-1.5-35b-a3b
MM=mmproj-Ornith-1.5-35B-BF16.gguf
link() { q=$1
  ln -sfn ../shared/$MM "$q/$MM"
  rm -rf "$q/.cache"; }

mkdir -p "$O/shared"
echo "== shared: $MM"
hf download ornith-ai/Ornith-1.5-35B-A3B-GGUF "$MM" --revision $ORN --local-dir "$O/shared"
rm -rf "$O/shared/.cache"

for n in Q4_K_M Q5_K_M Q6_K Q8_0; do
  lc=$(echo "$n" | tr 'A-Z' 'a-z')
  echo "== $n"
  mkdir -p "$O/$lc"
  hf download ornith-ai/Ornith-1.5-35B-A3B-GGUF "Ornith-1.5-35B-$n.gguf" --revision $ORN --local-dir "$O/$lc"
  link "$O/$lc"
done

echo "=== done ==="; du -sh "$O"
