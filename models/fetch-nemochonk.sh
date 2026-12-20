#!/bin/sh
# Mistral 5 Nano NemoChonk-Nano-95B-A7B (every build the Strata engine ships), latest HF CLI through uv, one file at a time.
# Layout: ~/models/nemochonk/nemochonk-nano-95b-a7b/<build>/   + shared/ (DMTP5 shard, Vision shard, tokenizer/)
# Two `.strata` packs: Ultra (47.2 GiB) and Compact (35.5 GiB). Each build folder links the shared companions
# and tokenizer/ by relative symlink; a plain `hf download` of the repo at the pinned revision fills them.
set -eu
export HF_TOKEN=$(grep -m1 '^export HF_TOKEN=' "$HOME/.bashrc" | sed 's/^export HF_TOKEN="\{0,1\}\([^"]*\)"\{0,1\}$/\1/')
hf() { uvx --from huggingface-hub hf "$@"; }
NEM_REV=d3b310494081437ae27c6617e733d733ce43a098    # strata-engine/NemoChonk-Nano-95B-A7B-Preview-Strata (setup.py nemochonk_family.HF_REVISION)
R=strata-engine/NemoChonk-Nano-95B-A7B-Preview-Strata
N=$HOME/models/nemochonk/nemochonk-nano-95b-a7b
SH=$N/shared
DMTP5=NemoChonk-Nano-95B-A7B-DMTP5.strata
VISION=NemoChonk-Nano-95B-A7B-Vision.strata
link() { q=$1
  ln -sfn ../shared/$DMTP5 "$q/$DMTP5"
  ln -sfn ../shared/$VISION "$q/$VISION"
  ln -sfn ../shared/tokenizer "$q/tokenizer"
  rm -rf "$q/.cache"; }

mkdir -p "$SH/tokenizer"
echo "== shared: tokenizer/"
hf download "$R" --include 'tokenizer/*' --revision "$NEM_REV" --local-dir "$SH"
rm -rf "$SH/.cache"
for f in "$DMTP5" "$VISION"; do
  echo "== shared: $f"
  hf download "$R" "$f" --revision "$NEM_REV" --local-dir "$SH"
done
rm -rf "$SH/.cache"

for n in Ultra Compact; do
  lc=$(echo "$n" | tr 'A-Z' 'a-z')
  echo "== $n"
  mkdir -p "$N/$lc"
  hf download "$R" "NemoChonk-Nano-95B-A7B-$n.strata" --revision "$NEM_REV" --local-dir "$N/$lc"
  link "$N/$lc"
done

echo "=== done ==="; du -sh "$N"
