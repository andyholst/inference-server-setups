#!/bin/sh
# DeepSeek-V4.1-Flash-1214 GSQ-RCO (the three GGUF builds the Strata engine ships), latest HF CLI through uv, one file at a time.
# Layout: ~/models/deepseek41/  (one flat family folder: all builds' shards, the shared Engram IQ4 table, the DSpark-3 drafter and the vision mmproj)
# Three builds: IQ1_S (96.7 GiB, 5 shards), IQ1_M (112.7 GiB, 5 shards), IQ2_XXS (95.7 GiB, 5 shards).
# The Engram IQ4_NL table, the dspark MXFP4 drafter and the mmproj Q8_0 live once at the family root,
# the same files every build's folder reads (setup.py dsv41_family.ENGRAM_IQ4_FILE / DSPARK_FILE / MMPROJ_FILE).
set -eu
export HF_TOKEN=$(grep -m1 '^export HF_TOKEN=' "$HOME/.bashrc" | sed 's/^export HF_TOKEN="\{0,1\}\([^"]*\)"\{0,1\}$/\1/')
hf() { uvx --from huggingface-hub hf "$@"; }
DSV41_REV=main    # ISTA-DASLab/DeepSeek-V4.1-Flash-1214-GSQ-RCO-GGUF (setup.py dsv41-sources.json gsq_revision)
R=ISTA-DASLab/DeepSeek-V4.1-Flash-1214-GSQ-RCO-GGUF
N=$HOME/models/deepseek41
ENGRAM=DeepSeek-V4.1-Flash-1214-Engram-IQ4_NL.gguf
DSPARK=dspark-DeepSeek-V4.1-Flash-1214-MXFP4.gguf
MMPROJ=mmproj-DeepSeek-V4.1-Flash-1214-Q8_0.gguf

mkdir -p "$N"
for f in "$ENGRAM" "$DSPARK" "$MMPROJ"; do
  echo "== shared: $f"
  hf download "$R" "$f" --revision "$DSV41_REV" --local-dir "$N"
done

for q in IQ1_S IQ1_M IQ2_XXS; do
  echo "== $q shards"
  for i in 1 2 3 4 5; do
    hf download "$R" "DeepSeek-V4.1-Flash-1214-GSQ-RCO-$q-0000$i-of-00005.gguf" --revision "$DSV41_REV" --local-dir "$N"
  done
  rm -rf "$N/.cache"
done

echo "=== done ==="; du -sh "$N"
