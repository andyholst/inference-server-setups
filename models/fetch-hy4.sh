#!/bin/sh
# Tencent Hy4-Flash (the three .strata packs the Strata engine ships), latest HF CLI through uv, one file at a time.
# Layout: ~/models/hy4-flash/  (one flat family folder: all three packs, the shared Engram-Q8 shard and the Vision shard)
# SQ-64 (57.8 GiB), SQ-96 (83.4 GiB), SQ-128 (105.9 GiB), Engram-Q8 (63.0 GiB) and Vision (0.89 GiB).
# Every build shares the Engram and Vision shards; setup.py hy4_family reads them by filename from the family folder.
set -eu
export HF_TOKEN=$(grep -m1 '^export HF_TOKEN=' "$HOME/.bashrc" | sed 's/^export HF_TOKEN="\{0,1\}\([^"]*\)"\{0,1\}$/\1/')
hf() { uvx --from huggingface-hub hf "$@"; }
HY4_REV=main    # strata-engine/Hy4-Flash-Strata (setup.py hy4-sources.json base)
R=strata-engine/Hy4-Flash-Strata
N=$HOME/models/hy4-flash

mkdir -p "$N"
for f in Hy4-Flash-Engram-Q8.strata Hy4-Flash-Vision.strata; do
  echo "== shared: $f"
  hf download "$R" "$f" --revision "$HY4_REV" --local-dir "$N"
done

for p in SQ-64 SQ-96 SQ-128; do
  echo "== $p"
  hf download "$R" "Hy4-Flash-$p.strata" --revision "$HY4_REV" --local-dir "$N"
done
rm -rf "$N/.cache"

echo "=== done ==="; du -sh "$N"
