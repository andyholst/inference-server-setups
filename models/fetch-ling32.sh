#!/bin/sh
# inclusionAI Ling-3.2-Air (the one .strata pack the Strata engine ships), latest HF CLI through uv, one file at a time.
# Layout: ~/models/ling-3.2-air/  (one flat family folder: the SQ-96 pack, the Vision shard and the MTP draft sidecar)
# SQ-96 (80.9 GiB, one file on every machine), Vision (0.81 GiB, picture input) and MTP (0.92 GiB, the default drafting sidecar).
# NOTE 2026-12-23: strata-engine/Ling-3.2-Air-Strata ships Vision and MTP today; the SQ-96 pack answers 404 at
# the main revision, so the pack download finishes when upstream uploads it. The sidecars fetch fine.
set -eu
export HF_TOKEN=$(grep -m1 '^export HF_TOKEN=' "$HOME/.bashrc" | sed 's/^export HF_TOKEN="\{0,1\}\([^"]*\)"\{0,1\}$/\1/')
hf() { uvx --from huggingface-hub hf "$@"; }
LING_REV=main    # strata-engine/Ling-3.2-Air-Strata (setup.py ling32-sources.json base)
R=strata-engine/Ling-3.2-Air-Strata
N=$HOME/models/ling-3.2-air

mkdir -p "$N"
for f in Ling-3.2-Air-Vision.strata Ling-3.2-Air-MTP.strata; do
  echo "== shared: $f"
  hf download "$R" "$f" --revision "$LING_REV" --local-dir "$N"
done

echo "== SQ-96"
hf download "$R" "Ling-3.2-Air-SQ-96.strata" --revision "$LING_REV" --local-dir "$N"
rm -rf "$N/.cache"

echo "=== done ==="; du -sh "$N"
