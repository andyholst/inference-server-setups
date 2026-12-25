#!/bin/sh
# Mistral 5 Nano NemoChonk-Nano-95B-A7B (every build the Strata engine ships), latest HF CLI through uv, one file at a time.
# Layout: ~/models/nemochonk/nemochonk-nano-95b-a7b/<build>/   + shared/ (DMTP5 shard, Vision shard, tokenizer/)
# Four `.strata` packs: Ultra (47.2 GiB), Compact (35.5 GiB), Kujirachan CHiPS-Abliterated Ultra (47.2 GiB)
# and Kujirachan CHiPS-Abliterated Compact (35.5 GiB); five ISTA-DASLab GSQ-RCO GGUFs
# (IQ2_XXS 26.2 GiB .. IQ3_S 37.2 GiB). Each build folder links the shared companions
# and tokenizer/ by relative symlink; a plain `hf download` of the repo at the pinned revision fills them.
# The CHiPS repo keeps the official file names (setup.py REMOTE_FILENAMES maps the engine's
# CHiPS names onto them), so the downloaded pack is renamed to the engine's name; Kujirachan's
# CHiPS GGUFs are NOT loadable by strata-nemochonk (Q5_K/Q6_K/Q2_K/Q3_K/IQ1_S/MXFP4 types and
# 2-shard splits) — the packs above carry the same CHiPS edit natively, so no GGUFs from that repo.
set -eu
export HF_TOKEN=$(grep -m1 '^export HF_TOKEN=' "$HOME/.bashrc" | sed 's/^export HF_TOKEN="\{0,1\}\([^"]*\)"\{0,1\}$/\1/')
hf() { uvx --from huggingface-hub hf "$@"; }
NEM_REV=d3b310494081437ae27c6617e733d733ce43a098    # strata-engine/NemoChonk-Nano-95B-A7B-Preview-Strata (setup.py nemochonk_family.HF_REVISION)
CHIPS_REV=4df19563a6ffb0e1cb9b54263d86ecca28671766   # Kujirachan/NemoChonk-Nano-95B-A7B-Preview-CHiPS-Abliterated-Strata (setup.py nemochonk_family.CHIPS_REVISION)
GSQ_REV=113bcf6123acaa456a3cba0e9427f029387358e4     # ISTA-DASLab/NemoChonk-Nano-95B-A7B-Preview-GSQ-RCO-GGUF (setup.py nemochonk_family.GSQRCO_REVISION)
R=strata-engine/NemoChonk-Nano-95B-A7B-Preview-Strata
CH=Kujirachan/NemoChonk-Nano-95B-A7B-Preview-CHiPS-Abliterated-Strata
G=ISTA-DASLab/NemoChonk-Nano-95B-A7B-Preview-GSQ-RCO-GGUF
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

echo "== Kujirachan CHiPS-Abliterated packs (CHiPS repo, official file names, renamed to the engine's names)"
for n in Ultra Compact; do
  lc=$(echo "$n" | tr 'A-Z' 'a-z')
  echo "== CHiPS-$n"
  mkdir -p "$N/chips-$lc"
  hf download "$CH" "NemoChonk-Nano-95B-A7B-$n.strata" --revision "$CHIPS_REV" --local-dir "$N/chips-$lc"
  mv -f "$N/chips-$lc/NemoChonk-Nano-95B-A7B-$n.strata" "$N/chips-$lc/NemoChonk-Nano-95B-A7B-CHiPS-Abliterated-$n.strata"
  link "$N/chips-$lc"
done

echo "== GSQ-RCO GGUF builds (ISTA-DASLab repo, shared DMTP5 + Vision + tokenizer)"
for q in IQ2_XXS IQ2_XS IQ2_S IQ3_XXS IQ3_S; do
  lc=gsq-rco-$(echo "$q" | tr 'A-Z' 'a-z')
  echo "== GSQ-RCO $q"
  mkdir -p "$N/$lc"
  hf download "$G" "NemoChonk-Nano-95B-A7B-Preview-GSQ-RCO-$q.gguf" --revision "$GSQ_REV" --local-dir "$N/$lc"
  link "$N/$lc"
done

echo "=== done ==="; du -sh "$N"