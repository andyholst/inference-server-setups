#!/bin/sh
# Qwen4-35B-A3B + the Strata-engine variants, downloaded with the latest HF CLI (uv), one file at a time.
# Layout: ~/models/qwen4/qwen4-35b-a3b/<quant>/        GGUF quants (GGUF shard 1 + links to shared/)
#         ~/models/qwen4/qwen4-35b-a3b/shared/         tokenizer, mmproj, the PLE tables
#         ~/models/qwen4/qwen4-35b-a3b-strata/<tier>/  the Strata .strata builds
set -eu
export HF_TOKEN=$(grep -m1 '^export HF_TOKEN=' "$HOME/.bashrc" | sed 's/^export HF_TOKEN="\{0,1\}\([^"]*\)"\{0,1\}$/\1/')
hf() { uvx --from huggingface-hub hf "$@"; }
UNS=3260a77d6f04ad2a5b227b1915b6a1d148140fad     # unsloth/Qwen4-35B-A3B-GGUF
ISTA=5ad37d0645bfce69cab202c1077fad1243e25bed    # ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF
ABL=2f4456647037c838b232c4a935f0eb73d7739bc2     # SC117/Qwen4-35B-A3B-abliterated-GSQ-RCO-GGUF
UKIS=e7d39139c8de44ba535ae9b10c56bfa34870f160    # ukisai/Swift-Qwen4-35B-A3B-GSQ-RCO-GGUF
STR=7075570aadec5c33168c9295521d032bc2b83c48     # strata-engine/Qwen4-35B-A3B-Strata
Q4=$HOME/models/qwen4/qwen4-35b-a3b
STRATA=$HOME/models/qwen4/qwen4-35b-a3b-strata
PLE_IQ4NL=Qwen4-35B-A3B-UD-Q4_K_XL-00002-of-00002.gguf
PLE_Q5=Qwen4-35B-A3B-UD-Q5_K_XL-00002-of-00002.gguf
PLE_Q8=Qwen4-35B-A3B-UD-Q6_K_XL-00002-of-00002.gguf
PLE_Q4=Qwen4-35B-A3B-PLE-Q4.gguf                 # low-RAM table, published whole in the strata repo

flat() { for d in "$1"/UD-*/; do [ -d "$d" ] && mv "$d"*.gguf "$1"/ && rmdir "$d"; done; }
link() { q=$1; ple=$2
  ln -sfn ../shared/tokenizer "$q/tokenizer"
  ln -sf ../shared/mmproj-BF16.gguf "$q/"
  ln -sf "../shared/$ple" "$q/"
  rm -rf "$q/.cache"; }
quant() { q=$1; shift; files=$1; shift   # quant <dir> <repo files...>
  mkdir -p "$q"; hf download "$@" --local-dir "$q"; flat "$q"; }

echo "== shared: PLE Q8_0 (21.8 GB)"; hf download unsloth/Qwen4-35B-A3B-GGUF "UD-Q6_K_XL/$PLE_Q8" --revision $UNS --local-dir "$Q4/shared"; flat "$Q4/shared"
echo "== shared: PLE-Q4 (11.5 GB, low-RAM table)"; hf download strata-engine/Qwen4-35B-A3B-Strata "$PLE_Q4" --revision $STR --local-dir "$Q4/shared"
echo "== GSQ-RCO-IQ2_S shard 1 (13.4 GB)"; quant "$Q4/gsq-rco-iq2_s" x ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF Qwen4-35B-A3B-GSQ-RCO-IQ2_S-00001-of-00002.gguf --revision $ISTA; link "$Q4/gsq-rco-iq2_s" $PLE_Q8
echo "== shared: PLE IQ4_NL (11.5 GB)"; hf download unsloth/Qwen4-35B-A3B-GGUF "UD-Q4_K_XL/$PLE_IQ4NL" --revision $UNS --local-dir "$Q4/shared"; flat "$Q4/shared"
echo "== shared: PLE Q5_1 (15.4 GB)"; hf download unsloth/Qwen4-35B-A3B-GGUF "UD-Q5_K_XL/$PLE_Q5" --revision $UNS --local-dir "$Q4/shared"; flat "$Q4/shared"

echo "== UD-Q4_K_XL"; quant "$Q4/ud-q4_k_xl" x unsloth/Qwen4-35B-A3B-GGUF UD-Q4_K_XL/Qwen4-35B-A3B-UD-Q4_K_XL-00001-of-00002.gguf --revision $UNS; link "$Q4/ud-q4_k_xl" $PLE_IQ4NL
echo "== UD-Q4_K_M"; quant "$Q4/ud-q4_k_m" x unsloth/Qwen4-35B-A3B-GGUF UD-Q4_K_M/Qwen4-35B-A3B-UD-Q4_K_M-00001-of-00002.gguf --revision $UNS; link "$Q4/ud-q4_k_m" $PLE_IQ4NL
echo "== UD-IQ4_XS"; quant "$Q4/ud-iq4_xs" x unsloth/Qwen4-35B-A3B-GGUF UD-IQ4_XS/Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf --revision $UNS; link "$Q4/ud-iq4_xs" $PLE_IQ4NL
echo "== UD-IQ3_XXS"; quant "$Q4/ud-iq3_xxs" x unsloth/Qwen4-35B-A3B-GGUF UD-IQ3_XXS/Qwen4-35B-A3B-UD-IQ3_XXS-00001-of-00002.gguf --revision $UNS; link "$Q4/ud-iq3_xxs" $PLE_IQ4NL
echo "== UD-Q5_K_XL"; quant "$Q4/ud-q5_k_xl" x unsloth/Qwen4-35B-A3B-GGUF UD-Q5_K_XL/Qwen4-35B-A3B-UD-Q5_K_XL-00001-of-00002.gguf --revision $UNS; link "$Q4/ud-q5_k_xl" $PLE_Q5
echo "== UD-Q6_K_XL"; quant "$Q4/ud-q6_k_xl" x unsloth/Qwen4-35B-A3B-GGUF UD-Q6_K_XL/Qwen4-35B-A3B-UD-Q6_K_XL-00001-of-00002.gguf --revision $UNS; link "$Q4/ud-q6_k_xl" $PLE_Q8
echo "== UD-Q8_K_XL"; quant "$Q4/ud-q8_k_xl" x unsloth/Qwen4-35B-A3B-GGUF UD-Q8_K_XL/Qwen4-35B-A3B-UD-Q8_K_XL-00001-of-00002.gguf --revision $UNS; link "$Q4/ud-q8_k_xl" $PLE_Q8
echo "== GSQ-RCO-Q2_K_XL"; quant "$Q4/gsq-rco-q2_k_xl" x ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF Qwen4-35B-A3B-GSQ-RCO-Q2_K_XL-00001-of-00002.gguf --revision $ISTA; link "$Q4/gsq-rco-q2_k_xl" $PLE_Q8
echo "== GSQ-RCO-IQ3_XXS"; quant "$Q4/gsq-rco-iq3_xxs" x ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS-00001-of-00002.gguf --revision $ISTA; link "$Q4/gsq-rco-iq3_xxs" $PLE_Q8
echo "== GSQ-RCO-IQ3_S"; quant "$Q4/gsq-rco-iq3_s" x ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF Qwen4-35B-A3B-GSQ-RCO-IQ3_S-00001-of-00002.gguf --revision $ISTA; link "$Q4/gsq-rco-iq3_s" $PLE_Q8
# the refusal-free (abliterated) GSQ-RCO builds the engine lists
echo "== GSQ-RCO-IQ3_XXS-abliterated"; quant "$Q4/gsq-rco-iq3_xxs-abliterated" x SC117/Qwen4-35B-A3B-abliterated-GSQ-RCO-GGUF Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS-abliterated-00001-of-00002.gguf --revision $ABL; link "$Q4/gsq-rco-iq3_xxs-abliterated" $PLE_Q8
echo "== GSQ-RCO-IQ2_S-abliterated"; quant "$Q4/gsq-rco-iq2_s-abliterated" x SC117/Qwen4-35B-A3B-abliterated-GSQ-RCO-GGUF Qwen4-35B-A3B-GSQ-RCO-IQ2_S-abliterated-00001-of-00002.gguf --revision $ABL; link "$Q4/gsq-rco-iq2_s-abliterated" $PLE_Q8
# UkisAI's Swift fine-tune of the same GSQ-RCO builds
for n in IQ2_S Q2_K_XL IQ3_XXS IQ3_S; do
  lc=$(echo "$n" | tr 'A-Z' 'a-z')
  echo "== Swift-GSQ-RCO-$n"
  quant "$Q4/ukisai-gsq-rco-$lc" x ukisai/Swift-Qwen4-35B-A3B-GSQ-RCO-GGUF "Swift-Qwen4-35B-A3B-GSQ-RCO-$n-00001-of-00002.gguf" --revision $UKIS
  link "$Q4/ukisai-gsq-rco-$lc" $PLE_Q8
done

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
  hf download strata-engine/Qwen4-35B-A3B-Strata "Qwen4-35B-A3B-$t.strata" --revision $STR --local-dir "$d"
done
for f in "${SHARED[@]}" "${LINKS[@]}"; do
  [ -L "$STRATA/shared/$f" ] && rm -f "$STRATA/shared/$f"
done
hf download strata-engine/Qwen4-35B-A3B-Strata "${SHARED[@]}" --revision $STR --local-dir "$STRATA/shared"
# the MTP file is published under a content-hashed name and used as MTP.strata
if [ -f "$STRATA/shared/${SHARED[0]}" ] && [ ! -e "$STRATA/shared/Qwen4-35B-A3B-MTP.strata" ]; then
  mv -f "$STRATA/shared/${SHARED[0]}" "$STRATA/shared/Qwen4-35B-A3B-MTP.strata"
fi
tier_links() { d=$1
  ln -sfn ../../qwen4-35b-a3b/shared/tokenizer "$d/tokenizer"
  ln -sfn "../../qwen4-35b-a3b/shared/$PLE_Q8" "$d/$PLE_Q8"
  # setup looks the PLE tables up under these names: the Q8_0 one is published as
  # the last shard of the UD-Q6_K_XL GGUF, the low-RAM Q4 one is published whole
  ln -sfn "../../qwen4-35b-a3b/shared/$PLE_Q8" "$d/Qwen4-35B-A3B-PLE-Q8_0.gguf"
  ln -sfn "../../qwen4-35b-a3b/shared/$PLE_Q4" "$d/Qwen4-35B-A3B-PLE-Q4.gguf"
  for f in "${LINKS[@]}"; do
    ln -sfn "../shared/$f" "$d/$f"
  done
}
for t in compact balanced ultra; do tier_links "$STRATA/$t"; done
# v3 builds (".strata v3, QAT"): the same Compact/Balanced tier re-trained, in its
# own folder so a run picks v2 or v3 explicitly (setup only knows the tier names).
# The file keeps the remote -v3 name: strata-serve's rows point at it, and setup's
# own update path would write those bytes over the tier's local name in place.
for t in compact balanced; do
  case $t in compact) C=Compact ;; balanced) C=Balanced ;; esac
  d="$STRATA/$t-v3"; mkdir -p "$d"
  f="Qwen4-35B-A3B-$C-v3.strata"
  [ -L "$d/$f" ] && rm -f "$d/$f"
  hf download strata-engine/Qwen4-35B-A3B-Strata "$f" --revision $STR --local-dir "$d"
  tier_links "$d"
done
rm -rf "$STRATA"/*/.cache "$STRATA/shared/.cache" "$Q4"/*/.cache "$Q4/shared/.cache"
echo "=== done ==="; du -sh "$Q4" "$STRATA"
