#!/bin/sh
# Qwen4-35B-A3B + the Strata-engine variants, downloaded with the latest HF CLI (uv), one file at a time.
# Layout: ~/models/qwen4/qwen4-35b-a3b/<quant>/        GGUF quants (GGUF shard 1 + links to shared/)
#         ~/models/qwen4/qwen4-35b-a3b/shared/         tokenizer, mmproj, the 3 PLE tables
#         ~/models/qwen4/qwen4-35b-a3b-strata/<tier>/  the Strata .strata builds
set -eu
export HF_TOKEN=$(grep -m1 '^export HF_TOKEN=' "$HOME/.bashrc" | sed 's/^export HF_TOKEN="\{0,1\}\([^"]*\)"\{0,1\}$/\1/')
hf() { uvx --from huggingface-hub hf "$@"; }
UNS=85a51187d937d87d799be9a10fa30732ee31432c     # unsloth/Qwen4-35B-A3B-GGUF
ISTA=57c1c9fe6aeb68330d48cbe970f17e514896ba88    # ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF
Q4=$HOME/models/qwen4/qwen4-35b-a3b
STRATA=$HOME/models/qwen4/qwen4-35b-a3b-strata
PLE_IQ4NL=Qwen4-35B-A3B-UD-Q4_K_XL-00002-of-00002.gguf
PLE_Q5=Qwen4-35B-A3B-UD-Q5_K_XL-00002-of-00002.gguf
PLE_Q8=Qwen4-35B-A3B-UD-Q6_K_XL-00002-of-00002.gguf

flat() { for d in "$1"/UD-*/; do [ -d "$d" ] && mv "$d"*.gguf "$1"/ && rmdir "$d"; done; }
link() { q=$1; ple=$2
  ln -sfn ../shared/tokenizer "$q/tokenizer"
  ln -sf ../shared/mmproj-BF16.gguf "$q/"
  ln -sf "../shared/$ple" "$q/"
  rm -rf "$q/.cache"; }
quant() { q=$1; shift; files=$1; shift   # quant <dir> <repo files...>
  mkdir -p "$q"; hf download "$@" --local-dir "$q"; flat "$q"; }

echo "== shared: PLE Q8_0 (21.8 GB)"; hf download unsloth/Qwen4-35B-A3B-GGUF "UD-Q6_K_XL/$PLE_Q8" --revision $UNS --local-dir "$Q4/shared"; flat "$Q4/shared"
echo "== GSQ-RCO-IQ2_S shard 1 (13.4 GB)"; quant "$Q4/gsq-rco-iq2_s" x ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF Qwen4-35B-A3B-GSQ-RCO-IQ2_S-00001-of-00002.gguf --revision $ISTA; link "$Q4/gsq-rco-iq2_s" $PLE_Q8
echo "== shared: PLE IQ4_NL (11.5 GB)"; hf download unsloth/Qwen4-35B-A3B-GGUF "UD-Q4_K_XL/$PLE_IQ4NL" --revision $UNS --local-dir "$Q4/shared"; flat "$Q4/shared"
echo "== shared: PLE Q5_1 (15.4 GB)"; hf download unsloth/Qwen4-35B-A3B-GGUF "UD-Q5_K_XL/$PLE_Q5" --revision $UNS --local-dir "$Q4/shared"; flat "$Q4/shared"

echo "== UD-Q4_K_XL"; quant "$Q4/ud-q4_k_xl" x unsloth/Qwen4-35B-A3B-GGUF UD-Q4_K_XL/Qwen4-35B-A3B-UD-Q4_K_XL-00001-of-00002.gguf --revision $UNS; link "$Q4/ud-q4_k_xl" $PLE_IQ4NL
echo "== UD-IQ4_XS"; quant "$Q4/ud-iq4_xs" x unsloth/Qwen4-35B-A3B-GGUF UD-IQ4_XS/Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf --revision $UNS; link "$Q4/ud-iq4_xs" $PLE_IQ4NL
echo "== UD-IQ3_XXS"; quant "$Q4/ud-iq3_xxs" x unsloth/Qwen4-35B-A3B-GGUF UD-IQ3_XXS/Qwen4-35B-A3B-UD-IQ3_XXS-00001-of-00002.gguf --revision $UNS; link "$Q4/ud-iq3_xxs" $PLE_IQ4NL
echo "== UD-Q5_K_XL"; quant "$Q4/ud-q5_k_xl" x unsloth/Qwen4-35B-A3B-GGUF UD-Q5_K_XL/Qwen4-35B-A3B-UD-Q5_K_XL-00001-of-00002.gguf --revision $UNS; link "$Q4/ud-q5_k_xl" $PLE_Q5
echo "== UD-Q6_K_XL"; quant "$Q4/ud-q6_k_xl" x unsloth/Qwen4-35B-A3B-GGUF UD-Q6_K_XL/Qwen4-35B-A3B-UD-Q6_K_XL-00001-of-00002.gguf --revision $UNS; link "$Q4/ud-q6_k_xl" $PLE_Q8
echo "== UD-Q8_K_XL"; quant "$Q4/ud-q8_k_xl" x unsloth/Qwen4-35B-A3B-GGUF UD-Q8_K_XL/Qwen4-35B-A3B-UD-Q8_K_XL-00001-of-00002.gguf --revision $UNS; link "$Q4/ud-q8_k_xl" $PLE_Q8
echo "== GSQ-RCO-Q2_K_XL"; quant "$Q4/gsq-rco-q2_k_xl" x ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF Qwen4-35B-A3B-GSQ-RCO-Q2_K_XL-00001-of-00002.gguf --revision $ISTA; link "$Q4/gsq-rco-q2_k_xl" $PLE_Q8
echo "== GSQ-RCO-IQ3_XXS"; quant "$Q4/gsq-rco-iq3_xxs" x ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS-00001-of-00002.gguf --revision $ISTA; link "$Q4/gsq-rco-iq3_xxs" $PLE_Q8
echo "== GSQ-RCO-IQ3_S"; quant "$Q4/gsq-rco-iq3_s" x ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF Qwen4-35B-A3B-GSQ-RCO-IQ3_S-00001-of-00002.gguf --revision $ISTA; link "$Q4/gsq-rco-iq3_s" $PLE_Q8

echo "== Strata engine builds (.strata)"
SHARED=(Qwen4-35B-A3B-MTP-ptq-e45bb9529f2e.strata Qwen4-35B-A3B-Vision.strata Qwen4-35B-A3B-Loop.safetensors)
LINKS=(Qwen4-35B-A3B-MTP.strata Qwen4-35B-A3B-Vision.strata Qwen4-35B-A3B-Loop.safetensors)
mkdir -p "$STRATA/shared"
# Every engine file lands as a real file, never as a link: a link sitting where
# the download wants to write makes hf stat its own metadata through the link and
# die with ELOOP ("Too many levels of symbolic links"), and a self-referential one
# (X -> X, which the old multi-source `ln -sf` left in shared/) never resolves at
# all. Clear the destination first, then download.
for t in Compact Balanced Ultra; do
  d="$STRATA/$(echo $t | tr 'A-Z' 'a-z')"
  mkdir -p "$d"
  [ -L "$d/Qwen4-35B-A3B-$t.strata" ] && rm -f "$d/Qwen4-35B-A3B-$t.strata"
  hf download strata-engine/Qwen4-35B-A3B-Strata "Qwen4-35B-A3B-$t.strata" --local-dir "$d"
done
for f in "${SHARED[@]}" "${LINKS[@]}"; do
  [ -L "$STRATA/shared/$f" ] && rm -f "$STRATA/shared/$f"
done
hf download strata-engine/Qwen4-35B-A3B-Strata "${SHARED[@]}" --local-dir "$STRATA/shared"
# the MTP file is published under a content-hashed name and used as MTP.strata
if [ -f "$STRATA/shared/${SHARED[0]}" ] && [ ! -e "$STRATA/shared/Qwen4-35B-A3B-MTP.strata" ]; then
  mv -f "$STRATA/shared/${SHARED[0]}" "$STRATA/shared/Qwen4-35B-A3B-MTP.strata"
fi
for t in compact balanced ultra; do
  ln -sfn ../../qwen4-35b-a3b/shared/tokenizer "$STRATA/$t/tokenizer"
  ln -sfn "../../qwen4-35b-a3b/shared/$PLE_Q8" "$STRATA/$t/$PLE_Q8"
  # setup looks the PLE table up as Qwen4-35B-A3B-PLE-Q8_0.gguf, but it is published
  # as the last shard of the UD-Q6_K_XL GGUF: link the shard under that name too
  ln -sfn "../../qwen4-35b-a3b/shared/$PLE_Q8" "$STRATA/$t/Qwen4-35B-A3B-PLE-Q8_0.gguf"
  for f in "${LINKS[@]}"; do
    ln -sfn "../shared/$f" "$STRATA/$t/$f"
  done
done
# v3 builds (".strata v3, QAT"): the same Compact/Balanced tier re-trained, in its
# own folder so a run picks v2 or v3 explicitly (setup only knows the tier names)
for t in compact balanced; do
  case $t in compact) C=Compact ;; balanced) C=Balanced ;; esac
  d="$STRATA/$t-v3"; mkdir -p "$d"
  [ -L "$d/Qwen4-35B-A3B-$C-v3.strata" ] && rm -f "$d/Qwen4-35B-A3B-$C-v3.strata"
  hf download strata-engine/Qwen4-35B-A3B-Strata "Qwen4-35B-A3B-$C-v3.strata" --local-dir "$d"
  ln -sfn ../../qwen4-35b-a3b/shared/tokenizer "$d/tokenizer"
  ln -sfn "../../qwen4-35b-a3b/shared/$PLE_Q8" "$d/Qwen4-35B-A3B-PLE-Q8_0.gguf"
  for f in "${LINKS[@]}"; do
    ln -sfn "../shared/$f" "$d/$f"
  done
done
rm -rf "$STRATA"/*/.cache "$STRATA/shared/.cache" "$Q4"/*/.cache "$Q4/shared/.cache"
echo "=== done ==="; du -sh "$Q4" "$STRATA"
