#!/bin/sh
# Meta Muse-Glimmer 1.5 30B (every build the Strata engine ships), latest HF CLI through uv, one file at a time.
# Layout: ~/models/glimmer/  (one flat family folder: all 23 build GGUFs, the shared DFlash drafter and the vision mmprojs)
# Official GSQ-RCO repo (pinned rev): IQ2_XS, IQ2_S, IQ3_XXS, IQ3_S, the shared dflash Q4_K drafter,
#   mmproj Q8_0 (the default picture reader) and mmproj BF16.
# Unsloth repo (pinned rev): NVFP4, UD-Q4_K_XL, UD-Q5_K_XL, UD-Q6_K_XL, Q8_0, BF16, UD-IQ4_XS.
# meta-models repo (pinned rev): INT4-Q4_K with its own INT4 dflash/mmproj sidecars.
# Kujirachan CHiPS repos (pinned revs): 4 GSQ-RCO-CHiPS GGUFs (IQ2_XS, IQ2_S, IQ3_XXS, IQ3_S) from
#   Kujirachan/Muse-Glimmer-1.5-30B-GSQ-RCO-CHiPS-Abliterated-GGUF and the 7 offered CHiPS Abliterated
#   GGUFs (NVFP4, UD-Q4_K_XL, UD-IQ4_XS, UD-Q5_K_XL, UD-Q6_K_XL, Q8_0, BF16) from
#   Kujirachan/Muse-Glimmer-1.5-30B-CHiPS-Abliterated-GGUF; the CHiPS GGUFs read the same shared
#   dflash Q4_K drafter and mmproj sidecars, so no extra sidecars are fetched.
# setup.py reads the sidecar by filename from the family folder, so everything lives flat at the root.
set -eu
export HF_TOKEN=$(grep -m1 '^export HF_TOKEN=' "$HOME/.bashrc" | sed 's/^export HF_TOKEN="\{0,1\}\([^"]*\)"\{0,1\}$/\1/')
hf() { uvx --from huggingface-hub hf "$@"; }
GSQ_REV=50d3ef7c9a9df569ab7ada95cb9bd816bb9279e1    # ISTA-DASLab/Muse-Glimmer-1.5-30B-GSQ-RCO-GGUF (setup.py glimmer-sources.json gsq_revision)
UNS_REV=3fd47b689ebdc2e160b537717cae869a85e1811a    # unsloth/Muse-Glimmer-1.5-30B-GGUF (setup.py glimmer-sources.json)
META_REV=916bf4e6737f6e99751310a7d4c569f21da516aa   # meta-models/Muse-Glimmer-1.5-30B-GGUF (setup.py glimmer-sources.json)
KJ_GSQ_REV=9e3e604a7b647394e010210f46a21a3c8cc1be33     # Kujirachan/Muse-Glimmer-1.5-30B-GSQ-RCO-CHiPS-Abliterated-GGUF (setup.py glimmer_family.KUJIRACHAN_GSQ_REVISION)
KJ_UNS_REV=aabba3b4719fd57174013a62edaf77c0accb6708     # Kujirachan/Muse-Glimmer-1.5-30B-CHiPS-Abliterated-GGUF (setup.py glimmer_family.KUJIRACHAN_UNSLOTH_REVISION)
GSQ=ISTA-DASLab/Muse-Glimmer-1.5-30B-GSQ-RCO-GGUF
UNS=unsloth/Muse-Glimmer-1.5-30B-GGUF
META=meta-models/Muse-Glimmer-1.5-30B-GGUF
KJ_GSQ=Kujirachan/Muse-Glimmer-1.5-30B-GSQ-RCO-CHiPS-Abliterated-GGUF
KJ_UNS=Kujirachan/Muse-Glimmer-1.5-30B-CHiPS-Abliterated-GGUF
N=$HOME/models/glimmer

mkdir -p "$N"
echo "== shared: dflash-Q4_K drafter, mmproj Q8_0 + BF16"
for f in dflash-Muse-Glimmer-1.5-30B-Q4_K.gguf mmproj-Muse-Glimmer-1.5-30B-Q8_0.gguf mmproj-Muse-Glimmer-1.5-30B-BF16.gguf; do
  hf download "$GSQ" "$f" --revision "$GSQ_REV" --local-dir "$N"
done
echo "== shared: INT4 dflash + mmproj"
for f in dflash-Muse-Glimmer-1.5-30B-INT4-Q4_K.gguf mmproj-Muse-Glimmer-1.5-30B-INT4.gguf; do
  hf download "$META" "$f" --revision "$META_REV" --local-dir "$N"
done

echo "== GSQ-RCO builds"
for q in GSQ-RCO-IQ2_XS GSQ-RCO-IQ2_S GSQ-RCO-IQ3_XXS GSQ-RCO-IQ3_S; do
  hf download "$GSQ" "Muse-Glimmer-1.5-30B-$q.gguf" --revision "$GSQ_REV" --local-dir "$N"
done

echo "== Unsloth builds"
for q in NVFP4 UD-Q4_K_XL UD-Q5_K_XL UD-Q6_K_XL Q8_0 BF16 UD-IQ4_XS; do
  hf download "$UNS" "Muse-Glimmer-1.5-30B-$q.gguf" --revision "$UNS_REV" --local-dir "$N"
done

echo "== INT4-Q4_K (meta-models)"
hf download "$META" "Muse-Glimmer-1.5-30B-INT4-Q4_K.gguf" --revision "$META_REV" --local-dir "$N"

echo "== Kujirachan GSQ-RCO-CHiPS builds"
for q in IQ2_XS IQ2_S IQ3_XXS IQ3_S; do
  hf download "$KJ_GSQ" "Muse-Glimmer-1.5-30B-GSQ-RCO-CHiPS-Abliterated-$q.gguf" --revision "$KJ_GSQ_REV" --local-dir "$N"
done

echo "== Kujirachan CHiPS-Abliterated builds"
for q in NVFP4 UD-Q4_K_XL UD-IQ4_XS UD-Q5_K_XL UD-Q6_K_XL Q8_0 BF16; do
  hf download "$KJ_UNS" "Muse-Glimmer-1.5-30B-CHiPS-Abliterated-$q.gguf" --revision "$KJ_UNS_REV" --local-dir "$N"
done
rm -rf "$N/.cache"

echo "=== done ==="; du -sh "$N"
