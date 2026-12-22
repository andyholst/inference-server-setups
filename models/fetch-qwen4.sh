#!/bin/sh
# Qwen4-35B-A3B + the Strata-engine variants, downloaded with the latest HF CLI (uv), one file at a time.
# Layout: ~/models/qwen4/qwen4-35b-a3b/<quant>/        GGUF quants (GGUF shard 1 + links to shared/)
#         ~/models/qwen4/qwen4-35b-a3b/shared/         tokenizer, mmproj, the PLE tables
#         ~/models/qwen4/qwen4-35b-a3b/ad-uncensored-<quant>/  AtomicChat's AD quants (root-level shards)
#         ~/models/qwen4/qwen4-35b-a3b-strata/<tier>/  the Strata .strata builds
set -eu
export HF_TOKEN=$(grep -m1 '^export HF_TOKEN=' "$HOME/.bashrc" | sed 's/^export HF_TOKEN="\{0,1\}\([^"]*\)"\{0,1\}$/\1/')
hf() { uvx --from huggingface-hub hf "$@"; }
UNS=3260a77d6f04ad2a5b227b1915b6a1d148140fad     # unsloth/Qwen4-35B-A3B-GGUF (setup.py 0.1.80 pin)
ISTA=38e9fe264223145a2c0b52e77d569da0a1161e9f    # ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF (adds Q3_K* , Q4_K_S)
ABL=6e9fe5b00021fe8b28d062e8467598b855819dc0     # SC117/Qwen4-35B-A3B-abliterated-GSQ-RCO-GGUF
UKIS=e7d39139c8de44ba535ae9b10c56bfa34870f160    # ukisai/Swift-Qwen4-35B-A3B-GSQ-RCO-GGUF
ATOM=c2fc3f679f1b67e461fb304a25985f73804dfbf5    # AtomicChat/Qwen4-35B-A3B-Uncensored-GGUF (control 0.1.89 ATOMIC pin)
ABIR=8146eb9103ec713fe1b0d34d8d3e93a90283e2ff     # Abiray/Qwen4-35B-A3B-GSQ-RCO-Uncensored-abliterated-GGUF (control 0.1.89 ABIRAY pin)
# 0.1.80's HF_REVISION field is e45bb9529f2e6c3f4c2c91984926a3e1619f296d, which is a
# revision of the BASE model Qwen/Qwen4-35B-A3B and only survives here in the MTP
# file name; asking the strata repo for it 404s. The strata repo's own head 7075570a
# serves the v3 tiers and the ptq MTP whose sizes and sha256 match setup.py's pins.
STR=7075570aadec5c33168c9295521d032bc2b83c48     # strata-engine/Qwen4-35B-A3B-Strata
Q4=$HOME/models/qwen4/qwen4-35b-a3b
STRATA=$HOME/models/qwen4/qwen4-35b-a3b-strata
PLE_IQ4NL=Qwen4-35B-A3B-UD-Q4_K_XL-00002-of-00002.gguf
PLE_Q5=Qwen4-35B-A3B-UD-Q5_K_XL-00002-of-00002.gguf
PLE_Q8=Qwen4-35B-A3B-UD-Q6_K_XL-00002-of-00002.gguf
PLE_Q4=Qwen4-35B-A3B-PLE-Q4.gguf                 # low-RAM table, published whole in the strata repo
# The tiers read their Q8_0 table from a file named Qwen4-35B-A3B-PLE-Q8_0.gguf, and
# setup.py pins THAT file (21,760,423,792 B, sha d40e5a44). The UD-Q6_K_XL last shard
# carries the same table inside a GGUF container 63,824 B larger with a different file
# hash: usable (the engine loads it), but not what the pin names.
PLE_Q8_STD=Qwen4-35B-A3B-PLE-Q8_0.gguf

flat() { for d in "$1"/UD-*/; do [ -d "$d" ] && mv "$d"*.gguf "$1"/ && rmdir "$d"; done; }
link() { q=$1; ple=$2
  ln -sfn ../shared/tokenizer "$q/tokenizer"
  ln -sf ../shared/mmproj-BF16.gguf "$q/"
  ln -sf "../shared/$ple" "$q/"
  rm -rf "$q/.cache"; }
quant() { q=$1; shift; files=$1; shift   # quant <dir> <repo files...>
  mkdir -p "$q"; hf download "$@" --local-dir "$q"; flat "$q"; }

echo "== shared: PLE Q8_0 (21.8 GB)"; hf download unsloth/Qwen4-35B-A3B-GGUF "UD-Q6_K_XL/$PLE_Q8" --revision $UNS --local-dir "$Q4/shared"; flat "$Q4/shared"
echo "== shared: PLE-Q8_0 as the engine publishes it (21.8 GB)"; hf download strata-engine/Qwen4-35B-A3B-Strata "$PLE_Q8_STD" --revision $STR --local-dir "$Q4/shared"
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
# the 2026-12-16 K-quant set (Strata 0.2.32): Q3_K 16.6, Q3_K_XL 18.8, Q3_K_XXS 14.5, Q4_K_S 20.9 GB
for n in Q3_K Q3_K_XL Q3_K_XXS Q4_K_S; do
  lc=$(echo "$n" | tr 'A-Z' 'a-z')
  echo "== GSQ-RCO-$n"
  quant "$Q4/gsq-rco-$lc" x ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF "Qwen4-35B-A3B-GSQ-RCO-$n-00001-of-00002.gguf" --revision $ISTA
  link "$Q4/gsq-rco-$lc" $PLE_Q8
done
# the refusal-free (abliterated) GSQ-RCO builds the engine lists (setup.py ABL_BUILDS:
# IQ3_XXS and IQ2_S; SC117's IQ3_S re-quant has no build id in the engine, so it is
# not fetched here)
echo "== GSQ-RCO-IQ3_XXS-abliterated"; quant "$Q4/gsq-rco-iq3_xxs-abliterated" x SC117/Qwen4-35B-A3B-abliterated-GSQ-RCO-GGUF Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS-abliterated-00001-of-00002.gguf --revision $ABL; link "$Q4/gsq-rco-iq3_xxs-abliterated" $PLE_Q8
echo "== GSQ-RCO-IQ2_S-abliterated"; quant "$Q4/gsq-rco-iq2_s-abliterated" x SC117/Qwen4-35B-A3B-abliterated-GSQ-RCO-GGUF Qwen4-35B-A3B-GSQ-RCO-IQ2_S-abliterated-00001-of-00002.gguf --revision $ABL; link "$Q4/gsq-rco-iq2_s-abliterated" $PLE_Q8
# UkisAI's Swift fine-tune of the same GSQ-RCO builds
for n in IQ2_S Q2_K_XL IQ3_XXS IQ3_S; do
  lc=$(echo "$n" | tr 'A-Z' 'a-z')
  echo "== Swift-GSQ-RCO-$n"
  quant "$Q4/ukisai-gsq-rco-$lc" x ukisai/Swift-Qwen4-35B-A3B-GSQ-RCO-GGUF "Swift-Qwen4-35B-A3B-GSQ-RCO-$n-00001-of-00002.gguf" --revision $UKIS
  link "$Q4/ukisai-gsq-rco-$lc" $PLE_Q8
done
# AtomicChat's uncensored v6 builds (control 0.1.89 ATOMIC_BUILDS, added 2026-12-20):
# all eight quants; every file sits at the repo root, and the Q8_0 shard carries no
# "AD-" in its name, the other seven do. The PLE table follows the engine's own
# GGUF_QUANTS pins per quant family ("ple": IQ4_NL / Q5_1 / Q8_0).
for n in IQ2_XXS IQ2_XS IQ3_S IQ4_XS Q4_K_M Q5_K_M Q6_K Q8_0; do
  lc=$(echo "$n" | tr 'A-Z' 'a-z')
  case "$n" in
    IQ2_XXS | IQ2_XS | IQ3_S) ple=$PLE_IQ4NL ;;
    IQ4_XS | Q4_K_M | Q5_K_M) ple=$PLE_Q5 ;;
    *) ple=$PLE_Q8 ;;
  esac
  if [ "$n" = Q8_0 ]; then stem=Qwen4-35B-A3B-Uncensored-Q8_0; else stem=Qwen4-35B-A3B-Uncensored-AD-$n; fi
  echo "== AD-Uncensored-$n"
  quant "$Q4/ad-uncensored-$lc" x AtomicChat/Qwen4-35B-A3B-Uncensored-GGUF "$stem-00001-of-00002.gguf" --revision $ATOM
  link "$Q4/ad-uncensored-$lc" $ple
done
# Abiray's abliterated Q4_K_S (control 0.1.89 ABIRAY_BUILDS): ISTA's K-quant Q4_K_S
# with 78 middle-layer tensors abliterated, served as GSQ-RCO-Q4_K_S-abliterated.
# Its file name puts "Uncensored" first, where SC117's abliterated rows put the
# quant first; the engine pins the Q8_0 PLE table for it.
echo "== GSQ-RCO-Q4_K_S-abliterated"
quant "$Q4/gsq-rco-q4_k_s-abliterated" x Abiray/Qwen4-35B-A3B-GSQ-RCO-Uncensored-abliterated-GGUF Qwen4-35B-A3B-Uncensored-GSQ-RCO-Q4_K_S-00001-of-00002.gguf --revision $ABIR
link "$Q4/gsq-rco-q4_k_s-abliterated" $PLE_Q8

echo "== Strata engine builds (.strata)"
# What setup.py 0.1.80 checks these files against, and why the names below look
# odd: FILES pins the CURRENT generation by size and sha256 under the plain tier
# names, while Compact and Balanced are published under a "-v3" REMOTE name that
# REMOTE_NAMES maps onto the plain one, so the download has to be renamed after it
# lands. FILES_V2 keeps the earlier generation, which setup still runs and offers
# to update in place (old -> *.v2-old, new -> *.v3-update, then the plain name).
# A .v2-old left beside the pack is read by the engine's update recovery as a
# crashed swap and makes the next serve revert v3 back to v2, so an earlier
# generation is archived under v2/<tier>/ instead.
MTP_REMOTE=Qwen4-35B-A3B-MTP-ptq-e45bb9529f2e.strata   # name carries the revision prefix
MTP_BYTES=375226368
SIDECARS=(Qwen4-35B-A3B-Vision.strata Qwen4-35B-A3B-Loop.safetensors)
LINKS=(Qwen4-35B-A3B-MTP.strata Qwen4-35B-A3B-Vision.strata Qwen4-35B-A3B-Loop.safetensors)
tier_remote() { case $1 in Compact|Balanced) echo "Qwen4-35B-A3B-$1-v3.strata" ;; *) echo "Qwen4-35B-A3B-$1.strata" ;; esac; }
tier_bytes() { case $1 in Compact) echo 15262613504 ;; Balanced) echo 24869666816 ;; *) echo 28078309376 ;; esac; }
tier_v2_dir() { printf '%s/v2/%s\n' "$STRATA" "$(printf '%s' "$1" | tr 'A-Z' 'a-z')"; }
archive_old() { # <dir> <file> <tier>: archive an earlier generation under v2/<tier>/
  local p=$1 f=$2 t=$3 a; a=$(tier_v2_dir "$t"); mkdir -p "$a"; mv -f "$p/$f" "$a/$f"
}
mkdir -p "$STRATA/shared"
# Every engine file lands as a real file, never as a link: a link sitting where
# the download wants to write makes hf stat its own metadata through the link and
# die with ELOOP ("Too many levels of symbolic links"), and a self-referential one
# (X -> X, which the old multi-source `ln -sf` left in shared/) never resolves at
# all. Clear the destination first, then download.
for t in Compact Balanced Ultra; do
  d="$STRATA/$(echo $t | tr 'A-Z' 'a-z')"; mkdir -p "$d"
  dst="$d/Qwen4-35B-A3B-$t.strata"; remote=$(tier_remote "$t")
  [ -L "$dst" ] && rm -f "$dst"
  # an earlier generation sitting under the plain name is archived, not overwritten;
  # a crashed-update .v2-old marker is cleared the same way, and a complete staged
  # .v3-update pack is put in place of an older plain file
  if [ -f "$dst.v2-old" ]; then
    if [ ! -f "$dst" ]; then
      mv -f "$dst.v2-old" "$dst"
    else
      mkdir -p "$(tier_v2_dir "$t")"
      mv -f "$dst.v2-old" "$(tier_v2_dir "$t")/Qwen4-35B-A3B-$t.strata"
    fi
  fi
  if [ "$(stat -c %s "$dst" 2>/dev/null || echo 0)" != "$(tier_bytes "$t")" ]; then
    if [ "$(stat -c %s "$d/.v3-update/Qwen4-35B-A3B-$t.strata" 2>/dev/null || echo 0)" = "$(tier_bytes "$t")" ]; then
      [ -f "$dst" ] && archive_old "$d" "Qwen4-35B-A3B-$t.strata" "$t"
      mv -f "$d/.v3-update/Qwen4-35B-A3B-$t.strata" "$dst"
    elif [ -f "$dst" ]; then
      archive_old "$d" "Qwen4-35B-A3B-$t.strata" "$t"
    fi
  fi
  [ -d "$d/.v3-update" ] && rm -rf "$d/.v3-update"
  if [ ! -f "$dst" ]; then
    hf download strata-engine/Qwen4-35B-A3B-Strata "$remote" --revision $STR --local-dir "$d"
    [ "$remote" = "Qwen4-35B-A3B-$t.strata" ] || mv -f "$d/$remote" "$dst"
  fi
done
# a tier off its pin is a silent wrong-generation install (the plain remote name still
# publishes the earlier 11.5/22.6 GB bytes), so report it instead of carrying on
for t in Compact Balanced Ultra; do
  d="$STRATA/$(echo $t | tr 'A-Z' 'a-z')"; cur=$(stat -c %s "$d/Qwen4-35B-A3B-$t.strata" 2>/dev/null || echo 0)
  [ "$cur" = "$(tier_bytes "$t")" ] || echo "WARN: strata $t is $cur B, pin is $(tier_bytes "$t") B - re-fetch it" >&2
done
for f in "$MTP_REMOTE" "${SIDECARS[@]}"; do
  [ -L "$STRATA/shared/$f" ] && rm -f "$STRATA/shared/$f"
done
hf download strata-engine/Qwen4-35B-A3B-Strata "$MTP_REMOTE" "${SIDECARS[@]}" --revision $STR --local-dir "$STRATA/shared"
# the tier folders link MTP under the plain name; keep the revision-named download
# and point the stable name at it, so hf download sees the file it published and
# does not pull 375 MB again on the next run
if [ -f "$STRATA/shared/$MTP_REMOTE" ]; then
  ln -sfn "$MTP_REMOTE" "$STRATA/shared/Qwen4-35B-A3B-MTP.strata"
fi
# The 41 GB ngram table is only read by the -ngram path, so it stays out of the
# default run: WITH_NGRAM=1 fetches it.
if [ "${WITH_NGRAM:-0}" = 1 ]; then
  echo "== shared: ngram BF16 table (41 GB)"
  hf download unsloth/Qwen4-35B-A3B-GGUF "ngram/Qwen4-35B-A3B-ngram-BF16.gguf" --revision $UNS --local-dir "$Q4/shared"
  [ -d "$Q4/shared/ngram" ] && { mv -f "$Q4/shared/ngram/"*.gguf "$Q4/shared/"; rmdir "$Q4/shared/ngram"; }
fi
tier_links() { d=$1
  ln -sfn ../../qwen4-35b-a3b/shared/tokenizer "$d/tokenizer"
  ln -sfn "../../qwen4-35b-a3b/shared/$PLE_Q8" "$d/$PLE_Q8"
  # setup looks the PLE tables up under these names: the Q8_0 table under the name the
  # engine pins, the low-RAM Q4 one under its own published name. The pin-named file is
  # preferred; the UD-Q6_K_XL shard is the fallback for trees fetched before it existed.
  if [ -f "$Q4/shared/$PLE_Q8_STD" ]; then ple_q8=$PLE_Q8_STD; else ple_q8=$PLE_Q8; fi
  ln -sfn "../../qwen4-35b-a3b/shared/$ple_q8" "$d/Qwen4-35B-A3B-PLE-Q8_0.gguf"
  ln -sfn "../../qwen4-35b-a3b/shared/$PLE_Q4" "$d/Qwen4-35B-A3B-PLE-Q4.gguf"
  for f in "${LINKS[@]}"; do
    ln -sfn "../shared/$f" "$d/$f"
  done
}
for t in compact balanced ultra; do tier_links "$STRATA/$t"; done
rm -rf "$STRATA"/*/.cache "$STRATA/shared/.cache" "$Q4"/*/.cache "$Q4/shared/.cache"
echo "=== done ==="; du -sh "$Q4" "$STRATA"
