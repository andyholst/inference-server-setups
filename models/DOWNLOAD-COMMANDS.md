# HF download commands — Strata engine models (nothing is fetched through Strata)
#
# The contract around these commands — folder-per-build layout, shared-file links, verification, resume and
# repair — is docs/getting-models.md in this repository. Fetch scripts: fetch-all.sh (all ten parts),
# fetch-qwen4.sh, fetch-inkling.sh, fetch-flashnext.sh, fetch-swift.sh, fetch-ornith.sh, fetch-nemochonk.sh,
# fetch-dsv41.sh, fetch-glimmer.sh, fetch-hy4.sh, fetch-ling32.sh. Script reference: docs/scripts.md.

Latest HF CLI through uv (resolves 2.7.0, always latest):
```sh
hf() { uvx --from huggingface-hub hf "$@"; }
```

Scope: the families this box runs — **Qwen4-35B-A3B**, **Inkling-2-Mini**, **Qwen3.8-Flash-Next**
with ONLY Unsloth's UD-IQ1_M + UD-Q2_0, the **Swift 1.5** fine-tune of the same model (IQ2_XS, IQ3_XXS,
IQ3_S), **Ornith-1.5-35B-A3B** (Q4_K_M, Q5_K_M, Q6_K, Q8_0) and **Mistral 5 Nano NemoChonk-Nano-95B-A7B**
(Ultra, Compact, CHiPS-Abliterated Ultra/Compact `.strata` packs + five GSQ-RCO GGUFs) — with every build the
engine's own table lists for Qwen4, Inkling, Swift,
Ornith and NemoChonk (`QWEN4_FAMILIES` / `INKLING_FAMILIES` / `FAMILIES["swift"]` / `OWN_PATH_FAMILIES["ornith"]`
/ `NEMOCHONK_FAMILIES` in the terminal component's `setup.py`). Every other Flash-Next family/size
(qwen, coder, gyro, unsloth's larger sizes) and Strata's remaining families (Qwen3.6-35B-A3B, Hy4-Flash,
Ling-3.2-Air) are out of scope here.

Layout (one folder per quant, one shared folder per model, each runnable with `strata launch --model-path <dir>`):
```
~/models/qwen4/qwen4-35b-a3b/<quant>/                  GGUF quants
~/models/qwen4/qwen4-35b-a3b/shared/                   tokenizer/ + mmproj-BF16.gguf + the 4 PLE tables
~/models/qwen4/qwen4-35b-a3b-strata/<compact|balanced|ultra>/
~/models/inkling/inkling-2-mini/<build>/               sq-20 sq-15 sq-10 gsq-rco-iq3_s ud-q4_k_xl
~/models/inkling/inkling-2-mini/shared/                tokenizer + config + dflash2.safetensors
~/models/flashnext/qwen3.8-flash-next-unsloth/<build>/ ud-iq1_m ud-q2_0 (3 shards each)
~/models/flashnext/qwen3.8-flash-next-unsloth/shared/  mmproj + the one n-gram table both link to
~/models/flashnext/swift-1.5/<build>/                  iq2_xs iq3_xxs iq3_s (2 shards each)
~/models/flashnext/swift-1.5/shared/                   mmproj-Swift-Qwen3.8-Flash-Next-BF16.gguf
~/models/ornith/ornith-1.5-35b-a3b/<build>/            q4_k_m q5_k_m q6_k q8_0 (one GGUF each)
~/models/ornith/ornith-1.5-35b-a3b/shared/             mmproj-Ornith-1.5-35B-BF16.gguf
~/models/nemochonk/nemochonk-nano-95b-a7b/<build>/     ultra compact chips-ultra chips-compact (one .strata pack
                                                       each, CHiPS packs renamed to the engine's names),
                                                       gsq-rco-iq2_xxs gsq-rco-iq2_xs gsq-rco-iq2_s gsq-rco-iq3_xxs
                                                       gsq-rco-iq3_s (one GGUF each)
~/models/nemochonk/nemochonk-nano-95b-a7b/shared/      NemoChonk-Nano-95B-A7B-DMTP5.strata, -Vision.strata, tokenizer/
~/models/deepseek41/                                   flat family folder: the 3 quant builds (5 shards each),
                                                       DeepSeek-V4.1-Flash-1214-Engram-IQ4_NL.gguf,
                                                       dspark-DeepSeek-V4.1-Flash-1214-MXFP4.gguf,
                                                       mmproj-DeepSeek-V4.1-Flash-1214-Q8_0.gguf
~/models/glimmer/                                      flat family folder: 23 build GGUFs (12 base + 11 Kujirachan
                                                       CHiPS-Abliterated) +
                                                       dflash-Muse-Glimmer-1.5-30B-Q4_K.gguf, mmproj Q8_0 + BF16,
                                                       dflash-Muse-Glimmer-1.5-30B-INT4-Q4_K.gguf, mmproj INT4
~/models/hy4-flash/                                    flat family folder: sq-64 sq-96 sq-128 (.strata),
                                                       Hy4-Flash-Engram-Q8.strata, Hy4-Flash-Vision.strata
~/models/ling-3.2-air/                                 flat family folder: Ling-3.2-Air-SQ-96.strata,
                                                       Ling-3.2-Air-Vision.strata, Ling-3.2-Air-MTP.strata
```

Everything, sequential, resumable and revision-diffed: `sh ~/models/fetch-all.sh` (`--check` lists what
it would fetch, `--only qwen4|strata|inkling|flashnext|swift|ornith|nemochonk|dsv41|glimmer|hy4|ling` fetches one
part, `FLASH_QUANTS=UD-Q2_0` /
`SWIFT_QUANTS=IQ3_S` / `ORNITH_QUANTS=Q8_0` / `NEMOCHONK_QUANTS=Compact` / `DSV41_QUANTS=IQ1_S` /
`GLIMMER_QUANTS=IQ2_XS` / `HY4_QUANTS=SQ-96` narrows a part). `fetch-qwen4.sh` /
`fetch-inkling.sh` / `fetch-flashnext.sh` / `fetch-swift.sh` / `fetch-ornith.sh` / `fetch-nemochonk.sh` /
`fetch-dsv41.sh` / `fetch-glimmer.sh` / `fetch-hy4.sh` / `fetch-ling32.sh` remain
the single-shot per-family versions.

## Qwen4 — shared files (once)
```sh
Q4=$HOME/models/qwen4/qwen4-35b-a3b; mkdir -p $Q4/shared/tokenizer
U=3260a77d6f04ad2a5b227b1915b6a1d148140fad        # unsloth/Qwen4-35B-A3B-GGUF
STR=7075570aadec5c33168c9295521d032bc2b83c48      # strata-engine/Qwen4-35B-A3B-Strata
hf download strata-engine/Qwen4-35B-A3B-Strata --include 'tokenizer/*' --revision $STR --local-dir $Q4/shared
hf download unsloth/Qwen4-35B-A3B-GGUF mmproj-BF16.gguf \
  --revision $U --local-dir $Q4/shared
hf download unsloth/Qwen4-35B-A3B-GGUF UD-Q4_K_XL/Qwen4-35B-A3B-UD-Q4_K_XL-00002-of-00002.gguf \
  --revision $U --local-dir $Q4/shared      # PLE IQ4_NL 11.5 GB
hf download unsloth/Qwen4-35B-A3B-GGUF UD-Q5_K_XL/Qwen4-35B-A3B-UD-Q5_K_XL-00002-of-00002.gguf \
  --revision $U --local-dir $Q4/shared      # PLE Q5_1   15.4 GB
hf download unsloth/Qwen4-35B-A3B-GGUF UD-Q6_K_XL/Qwen4-35B-A3B-UD-Q6_K_XL-00002-of-00002.gguf \
  --revision $U --local-dir $Q4/shared      # PLE Q8_0   21.8 GB
# the fourth table the engine pins: Qwen4-35B-A3B-PLE-Q4.gguf (11.5 GB), published whole in the
# strata repo — the low-RAM alternative to the Q8_0 table
hf download strata-engine/Qwen4-35B-A3B-Strata Qwen4-35B-A3B-PLE-Q4.gguf --revision $STR --local-dir $Q4/shared
for d in $Q4/shared/UD-*/; do mv "$d"*.gguf $Q4/shared/ && rmdir "$d"; done; rm -rf $Q4/shared/.cache
link() { q=$1; ple=$2; ln -sfn ../shared/tokenizer $q/tokenizer
         ln -sf ../shared/mmproj-BF16.gguf ../shared/$ple $q/; rm -rf $q/.cache; }
```

## Qwen4 GGUF quants — Unsloth (rev 3260a77d6f04ad2a5b227b1915b6a1d148140fad)
```sh
U=3260a77d6f04ad2a5b227b1915b6a1d148140fad; R=unsloth/Qwen4-35B-A3B-GGUF
Q=$Q4/ud-q4_k_xl;   mkdir -p $Q; hf download $R UD-Q4_K_XL/Qwen4-35B-A3B-UD-Q4_K_XL-00001-of-00002.gguf --revision $U --local-dir $Q; mv $Q/UD-Q4_K_XL/*.gguf $Q/; rmdir $Q/UD-Q4_K_XL; link $Q Qwen4-35B-A3B-UD-Q4_K_XL-00002-of-00002.gguf
Q=$Q4/ud-q4_k_m;    mkdir -p $Q; hf download $R UD-Q4_K_M/Qwen4-35B-A3B-UD-Q4_K_M-00001-of-00002.gguf   --revision $U --local-dir $Q; mv $Q/UD-Q4_K_M/*.gguf $Q/; rmdir $Q/UD-Q4_K_M; link $Q Qwen4-35B-A3B-UD-Q4_K_XL-00002-of-00002.gguf
Q=$Q4/ud-iq4_xs;    mkdir -p $Q; hf download $R UD-IQ4_XS/Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf   --revision $U --local-dir $Q; mv $Q/UD-IQ4_XS/*.gguf $Q/; rmdir $Q/UD-IQ4_XS; link $Q Qwen4-35B-A3B-UD-Q4_K_XL-00002-of-00002.gguf
Q=$Q4/ud-iq3_xxs;   mkdir -p $Q; hf download $R UD-IQ3_XXS/Qwen4-35B-A3B-UD-IQ3_XXS-00001-of-00002.gguf --revision $U --local-dir $Q; mv $Q/UD-IQ3_XXS/*.gguf $Q/; rmdir $Q/UD-IQ3_XXS; link $Q Qwen4-35B-A3B-UD-Q4_K_XL-00002-of-00002.gguf
Q=$Q4/ud-q5_k_xl;   mkdir -p $Q; hf download $R UD-Q5_K_XL/Qwen4-35B-A3B-UD-Q5_K_XL-00001-of-00002.gguf   --revision $U --local-dir $Q; mv $Q/UD-Q5_K_XL/*.gguf $Q/; rmdir $Q/UD-Q5_K_XL; link $Q Qwen4-35B-A3B-UD-Q5_K_XL-00002-of-00002.gguf
Q=$Q4/ud-q6_k_xl;   mkdir -p $Q; hf download $R UD-Q6_K_XL/Qwen4-35B-A3B-UD-Q6_K_XL-00001-of-00002.gguf   --revision $U --local-dir $Q; mv $Q/UD-Q6_K_XL/*.gguf $Q/; rmdir $Q/UD-Q6_K_XL; link $Q Qwen4-35B-A3B-UD-Q6_K_XL-00002-of-00002.gguf
Q=$Q4/ud-q8_k_xl;   mkdir -p $Q; hf download $R UD-Q8_K_XL/Qwen4-35B-A3B-UD-Q8_K_XL-00001-of-00002.gguf   --revision $U --local-dir $Q; mv $Q/UD-Q8_K_XL/*.gguf $Q/; rmdir $Q/UD-Q8_K_XL; link $Q Qwen4-35B-A3B-UD-Q6_K_XL-00002-of-00002.gguf
```
24.7 / 23.7 / 20.5 / 17.2 / 27.8 / 30.5 / 40.5 GB. UD-Q4_K_M's second shard is the same IQ4_NL PLE
table as UD-Q4_K_XL's, so both link the one shared file.

## Qwen4 GGUF quants — ISTA-DASLab GSQ-RCO (rev 38e9fe264223145a2c0b52e77d569da0a1161e9f, files at repo root)
```sh
S=38e9fe264223145a2c0b52e77d569da0a1161e9f; R=ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF
Q=$Q4/gsq-rco-iq2_s;   mkdir -p $Q; hf download $R Qwen4-35B-A3B-GSQ-RCO-IQ2_S-00001-of-00002.gguf   --revision $S --local-dir $Q; link $Q Qwen4-35B-A3B-UD-Q6_K_XL-00002-of-00002.gguf
Q=$Q4/gsq-rco-q2_k_xl; mkdir -p $Q; hf download $R Qwen4-35B-A3B-GSQ-RCO-Q2_K_XL-00001-of-00002.gguf --revision $S --local-dir $Q; link $Q Qwen4-35B-A3B-UD-Q6_K_XL-00002-of-00002.gguf
Q=$Q4/gsq-rco-iq3_xxs; mkdir -p $Q; hf download $R Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS-00001-of-00002.gguf --revision $S --local-dir $Q; link $Q Qwen4-35B-A3B-UD-Q6_K_XL-00002-of-00002.gguf
Q=$Q4/gsq-rco-iq3_s;   mkdir -p $Q; hf download $R Qwen4-35B-A3B-GSQ-RCO-IQ3_S-00001-of-00002.gguf   --revision $S --local-dir $Q; link $Q Qwen4-35B-A3B-UD-Q6_K_XL-00002-of-00002.gguf
# the 2026-12-16 K-quant set (the four quants the Strata 0.2.32 notes list)
Q=$Q4/gsq-rco-q3_k;     mkdir -p $Q; hf download $R Qwen4-35B-A3B-GSQ-RCO-Q3_K-00001-of-00002.gguf     --revision $S --local-dir $Q; link $Q Qwen4-35B-A3B-UD-Q6_K_XL-00002-of-00002.gguf
Q=$Q4/gsq-rco-q3_k_xl;  mkdir -p $Q; hf download $R Qwen4-35B-A3B-GSQ-RCO-Q3_K_XL-00001-of-00002.gguf  --revision $S --local-dir $Q; link $Q Qwen4-35B-A3B-UD-Q6_K_XL-00002-of-00002.gguf
Q=$Q4/gsq-rco-q3_k_xxs; mkdir -p $Q; hf download $R Qwen4-35B-A3B-GSQ-RCO-Q3_K_XXS-00001-of-00002.gguf --revision $S --local-dir $Q; link $Q Qwen4-35B-A3B-UD-Q6_K_XL-00002-of-00002.gguf
Q=$Q4/gsq-rco-q4_k_s;   mkdir -p $Q; hf download $R Qwen4-35B-A3B-GSQ-RCO-Q4_K_S-00001-of-00002.gguf   --revision $S --local-dir $Q; link $Q Qwen4-35B-A3B-UD-Q6_K_XL-00002-of-00002.gguf
```
13.4 / 14.5 / 15.5 / 16.6 GB for the IQ set, **16.6 / 18.8 / 14.5 / 20.9 GB** for Q3_K / Q3_K_XL / Q3_K_XXS / Q4_K_S — all eight use the shared **Q8_0** PLE table. The repo also publishes `mmproj-Qwen4-35B-A3B-BF16.gguf` (0.9 GB, the vision projector) and `ngram-Q8_0` (21.8 GB, half the size of the 41 GB BF16 n-gram table that `WITH_NGRAM=1` fetches); neither is in the default plan.

## Qwen4 — refusal-free (abliterated) GSQ-RCO, SC117 (rev 6e9fe5b00021fe8b28d062e8467598b855819dc0, files at repo root)
```sh
A=6e9fe5b00021fe8b28d062e8467598b855819dc0; R=SC117/Qwen4-35B-A3B-abliterated-GSQ-RCO-GGUF
Q=$Q4/gsq-rco-iq3_xxs-abliterated; mkdir -p $Q; hf download $R Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS-abliterated-00001-of-00002.gguf --revision $A --local-dir $Q; link $Q Qwen4-35B-A3B-UD-Q6_K_XL-00002-of-00002.gguf
Q=$Q4/gsq-rco-iq2_s-abliterated;   mkdir -p $Q; hf download $R Qwen4-35B-A3B-GSQ-RCO-IQ2_S-abliterated-00001-of-00002.gguf   --revision $A --local-dir $Q; link $Q Qwen4-35B-A3B-UD-Q6_K_XL-00002-of-00002.gguf
```
15.5 / 13.4 GB — the same GSQ-RCO quants with the refusal direction removed. One HF file per
quant (the second shard is the shared 40.96 GB PLE table), so only shard 1 is fetched. The repo also
publishes an IQ3_S (16.6 GB) re-quant, but `setup.py` ABL_BUILDS names only these two, so nothing here
fetches it: the engine would refuse to set it up.

## Qwen4 — UkisAI Swift fine-tune of the GSQ-RCO builds (rev e7d39139c8de44ba535ae9b10c56bfa34870f160)
```sh
K=e7d39139c8de44ba535ae9b10c56bfa34870f160; R=ukisai/Swift-Qwen4-35B-A3B-GSQ-RCO-GGUF
for n in IQ2_S Q2_K_XL IQ3_XXS IQ3_S; do
  lc=$(echo $n | tr 'A-Z' 'a-z'); Q=$Q4/ukisai-gsq-rco-$lc; mkdir -p $Q
  hf download $R Swift-Qwen4-35B-A3B-GSQ-RCO-$n-00001-of-00002.gguf --revision $K --local-dir $Q
  link $Q Qwen4-35B-A3B-UD-Q6_K_XL-00002-of-00002.gguf
done
```
13.4 / 14.5 / 15.5 / 16.6 GB — shard 1 only, Q8_0 PLE table linked.

## Qwen4 — AtomicChat AD-Uncensored v8 re-quants (rev c2fc3f679f1b67e461fb304a25985f73804dfbf5, files at repo root)
```sh
M=c2fc3f679f1b67e461fb304a25985f73804dfbf5; R=AtomicChat/Qwen4-35B-A3B-AD-Uncensored-Q8-0000-v8-GGUF
for n in IQ2_XXS IQ2_XS IQ3_S IQ4_XS Q4_K_M Q5_K_M Q6_K Q8_0; do
  lc=$(echo $n | tr 'A-Z' 'a-z'); Q=$Q4/ad-uncensored-$lc; mkdir -p $Q
  hf download $R Qwen4-35B-A3B-AD-Uncensored-$lc-00001-of-00002.gguf --revision $M --local-dir $Q
  link $Q Qwen4-35B-A3B-UD-Q6_K_XL-00002-of-00002.gguf
done
```
11.6 / 12.7 / 19.6 / 22.6 / 24.5 / 28.3 / 32.4 / 38.2 GB — the refusal-free v6 re-quant in eight
quants, one HF file per quant (the second shard is the shared PLE table). Each quant has its own PLE
table published in the strata repo at rev 3a3404d04991a884613243d297b40d3144541289 (IQ2_XXS 11.5,
IQ2_XS 12.3, IQ3_S 18.2, IQ4_XS 20.8, Q4_K_S 21.2, Q4_K_M 23.0, Q5_K_M 26.6, Q6_K 30.8, Q8_0 35.1 GB);
the `link` above points at the shared **Q8_0** table, and any per-quant table can be fetched from
`strata-engine/Qwen4-35B-A3B-AD-Uncensored-Q8-0000-<quant>-GGUF`. The Q8_0 shard carries no `AD-` in
its name. The Q2_K_XL re-quant is Intel-Arc-only and not in the plan.

## Qwen4 — Abiray GSQ-RCO-Q4_K_S-abliterated (rev 8146eb9103ec713fe1b0d34d8d3e93a90283e2ff, files at repo root)
```sh
B=8146eb9103ec713fe1b0d34d8d3e93a90283e2ff; R=Abiray/Qwen4-35B-A3B-GSQ-RCO-Q4_K_S-abliterated-GGUF
Q=$Q4/gsq-rco-q4_k_s-abliterated; mkdir -p $Q
hf download $R Qwen4-35B-A3B-GSQ-RCO-Q4_K_S-abliterated-00001-of-00002.gguf --revision $B --local-dir $Q
link $Q Qwen4-35B-A3B-UD-Q6_K_XL-00002-of-00002.gguf
```
21.1 GB — 78 middle-layer tensors abliterated from the Q4_K_S K-quant, one HF file per build. The
repo also publishes `Qwen4-35B-A3B-GSQ-RCO-Q4.gguf` (11.5 GB, rev d9731e65220499576a33788798928950473839b5).

## Qwen4 — Strata engine builds (.strata; rev 7075570aadec5c33168c9295521d032bc2b83c48)
```sh
STRDIR=$HOME/models/qwen4/qwen4-35b-a3b-strata; mkdir -p $STRDIR/compact $STRDIR/balanced $STRDIR/ultra
S=7075570aadec5c33168c9295521d032bc2b83c48
# setup.py 0.1.80 pins the CURRENT tiers as the v3 QAT bytes (Compact 15.3, Balanced 24.9 GB)
# while the files are still published under a "-v3" name: REMOTE_NAMES maps that to the plain
# local name, so download the -v3 remote and land it as the plain one. Ultra's remote name is
# already plain and its bytes did not change. The earlier Compact/Balanced (11.5 / 22.6 GB) stay
# in FILES_V2: setup still runs them and offers an in-place update (old -> *.v2-old,
# new -> *.v3-update, then the plain name), so a folder holding one keeps working and needs no
# second copy on disk. If you keep the earlier generation anyway, archive it OUTSIDE the tier
# folder (v2/compact, v2/balanced): a *.v2-old left beside the pack looks like a crashed update
# to the engine and its recovery restores it over the current pack on the next serve.
hf download strata-engine/Qwen4-35B-A3B-Strata Qwen4-35B-A3B-Compact-v3.strata  --revision $S --local-dir $STRDIR/compact
mv $STRDIR/compact/Qwen4-35B-A3B-Compact-v3.strata  $STRDIR/compact/Qwen4-35B-A3B-Compact.strata
hf download strata-engine/Qwen4-35B-A3B-Strata Qwen4-35B-A3B-Balanced-v3.strata --revision $S --local-dir $STRDIR/balanced
mv $STRDIR/balanced/Qwen4-35B-A3B-Balanced-v3.strata $STRDIR/balanced/Qwen4-35B-A3B-Balanced.strata
hf download strata-engine/Qwen4-35B-A3B-Strata Qwen4-35B-A3B-Ultra.strata    --revision $S --local-dir $STRDIR/ultra
# MTP is published under a name carrying the base-model revision and used as MTP.strata. The
# pre-0.1.80 twin (Qwen4-35B-A3B-MTP.strata, an earlier co-trained sidecar, sha a88c15d2...) is
# not current: setup refetches it by itself, so replace it rather than keep it.
hf download strata-engine/Qwen4-35B-A3B-Strata \
  Qwen4-35B-A3B-MTP-ptq-e45bb9529f2e.strata Qwen4-35B-A3B-Vision.strata Qwen4-35B-A3B-Loop.safetensors \
  --revision $S --local-dir $STRDIR/shared
ln -sfn Qwen4-35B-A3B-MTP-ptq-e45bb9529f2e.strata $STRDIR/shared/Qwen4-35B-A3B-MTP.strata
for t in compact balanced ultra; do
  ln -sfn ../../qwen4-35b-a3b/shared/tokenizer $STRDIR/$t/tokenizer
  # the tier reads its PLE table from its own folder under this exact name, so the
  # UD-Q6_K_XL last shard (the Q8_0 table) is linked under it; setup refuses to
  # start a tier whose folder has no Qwen4-35B-A3B-PLE-Q8_0.gguf
  ln -sfn ../../qwen4-35b-a3b/shared/Qwen4-35B-A3B-UD-Q6_K_XL-00002-of-00002.gguf \
          $STRDIR/$t/Qwen4-35B-A3B-PLE-Q8_0.gguf
  # ...and the low-RAM table beside it, under its own published name
  ln -sfn ../../qwen4-35b-a3b/shared/Qwen4-35B-A3B-PLE-Q4.gguf \
          $STRDIR/$t/Qwen4-35B-A3B-PLE-Q4.gguf
  for f in Qwen4-35B-A3B-MTP.strata Qwen4-35B-A3B-Vision.strata Qwen4-35B-A3B-Loop.safetensors; do
    ln -sfn ../shared/$f $STRDIR/$t/$f
  done
done; rm -rf $STRDIR/*/.cache $STRDIR/shared/.cache
```
Compact 15.3 / Balanced 24.9 / Ultra 28.1 GB (the earlier Compact 11.5 / Balanced 22.6 GB are the
FILES_V2 generation); MTP 375 MB, Vision 893 MB, Loop 147 MB. Every folder also needs the PLE table
as `Qwen4-35B-A3B-PLE-Q8_0.gguf`. The engine publishes that table as a file of its own
(21,760,423,792 B, sha d40e5a44) and pins it; the last shard of the UD-Q6_K_XL GGUF carries the
same table inside a GGUF container that is 63,824 B larger with a different file hash. The shard
loads (served Compact/Balanced/Ultra and every GSQ/UD build accept it), so a tree that has only the
shard keeps working, but a pin-exact tree fetches the standalone file — `fetch-qwen4.sh` does, and
links the shard only when the standalone is absent. The 41 GB `ngram/…-BF16.gguf`
table is only read by the -ngram path: `WITH_NGRAM=1` in `fetch-qwen4.sh` fetches it.

Sizes and sha256 that decide whether a file is current, read from the installed control component
(`strata_control/qwen4_family.py` in `~/.local/share/strata/components/control/<version>/`):

| file | current bytes | sha256 |
|---|---|---|
| Qwen4-35B-A3B-Compact.strata (v3) | 15,262,613,504 | 8719b8a8… |
| Qwen4-35B-A3B-Balanced.strata (v3) | 24,869,666,816 | ee776ee9… |
| Qwen4-35B-A3B-Ultra.strata | 28,078,309,376 | 63c6473c… |
| Qwen4-35B-A3B-MTP.strata | 375,226,368 | 33251c4b… |
| Qwen4-35B-A3B-Vision.strata | 893,190,144 | 950cf192… |
| Qwen4-35B-A3B-Loop.safetensors | 147,355,424 | 072faae7… |

`scripts/strata-serve --list` reads those same tables and reports a file that matches a FILES_V2 pin
as `READY-V2` (runnable, update offered) instead of dressing an old tier up as the current one.

Two traps in this section, both hit on 2026-12-12: never `ln -sf` a file onto itself (a plain
`Qwen4-35B-A3B-MTP.strata -> Qwen4-35B-A3B-MTP.strata` link makes `hf download` fail with
`OSError: [Errno 40] Too many levels of symbolic links` on its own metadata), and never leave a
link where a download writes — clear the destination before `hf download`. `fetch-qwen4.sh` /
`fetch-all.sh --only strata` do both and are the supported path.

## Inkling-2-Mini
```sh
I=$HOME/models/inkling/inkling-2-mini; mkdir -p $I/shared
ST=5623ceb47d7a01db827460ce1c23e7818a75661b; DF=04ecd36faef74e696f0a7b6b3c119264442a6234
hf download strata-engine/Inkling-2-Mini-Strata --include 'tokenizer.json' --include 'tokenizer_config.json' \
  --include 'chat_template.jinja' --include 'config.json' --include 'special_tokens_map.json' \
  --revision $ST --local-dir $I/shared
hf download strata-engine/Inkling-2-Mini-DFlash2 Inkling-2-Mini-DFlash2-mix.safetensors --revision $DF --local-dir $I/shared
# keep the repo-named file (so a re-run skips the 552 MB) and expose the loader name as a
# symlink — renaming the file instead makes every run fetch it again
ln -sfn Inkling-2-Mini-DFlash2-mix.safetensors $I/shared/dflash2.safetensors; rm -rf $I/shared/.cache
L() { q=$1; ln -sf ../shared/dflash2.safetensors ../shared/tokenizer.json ../shared/tokenizer_config.json \
      ../shared/chat_template.jinja ../shared/config.json ../shared/special_tokens_map.json $q/; rm -rf $q/.cache; }
Q=$I/sq-20;         mkdir -p $Q; hf download strata-engine/Inkling-2-Mini-Strata Inkling-2-Mini-SQv2-20.strata Inkling-2-Mini-Vision-v2.strata --revision $ST --local-dir $Q; L $Q
Q=$I/sq-15;         mkdir -p $Q; hf download strata-engine/Inkling-2-Mini-Strata Inkling-2-Mini-SQ-15.strata   Inkling-2-Mini-Vision-v2.strata --revision $ST --local-dir $Q; L $Q
Q=$I/sq-10;         mkdir -p $Q; hf download strata-engine/Inkling-2-Mini-Strata Inkling-2-Mini-SQ-10.strata   Inkling-2-Mini-Vision-v2.strata --revision $ST --local-dir $Q; L $Q
Q=$I/gsq-rco-iq3_s; mkdir -p $Q; hf download ISTA-DASLab/Inkling-2-Mini-GSQ-RCO-GGUF Inkling-2-Mini-GSQ-RCO-IQ3_S.gguf --revision f0da1097633dd7c2f5733e4077cff861be122245 --local-dir $Q; L $Q
Q=$I/ud-q4_k_xl;    mkdir -p $Q; hf download unsloth/Inkling-2-Mini-GGUF Inkling-2-Mini-UD-Q4_K_XL.gguf --revision 8078d149286eec7193795413b9e0643da6d11fa1 --local-dir $Q; L $Q
```
19.4 / 14.3 / 10.5 / 11.4 / 17.6 GB

## Qwen3.8-Flash-Next — Unsloth UD-IQ1_M + UD-Q2_0 (rev f5d175de2cf7f720d45d6064019a81fcf056e986)
```sh
FN=$HOME/models/flashnext/qwen3.8-flash-next-unsloth
SH=$FN/shared
U=f5d175de2cf7f720d45d6064019a81fcf056e986; R=unsloth/Qwen3.8-Flash-Next-GGUF
mkdir -p $SH
hf download $R mmproj-BF16.gguf --revision $U --local-dir $SH
# every size is three shards -- 1 the header, 2 the weights, 3 the n-gram (PLE) table the engine
# reads beside them -- and shard 3 is the SAME file (same sha256) in UD-IQ1_M and UD-Q2_0, so it
# is stored once in shared/ and each build links its own shard-3 name at it
hf download $R UD-IQ1_M/Qwen3.8-Flash-Next-UD-IQ1_M-00003-of-00003.gguf --revision $U --local-dir $SH
mv $SH/UD-IQ1_M/*.gguf $SH/; rmdir $SH/UD-IQ1_M
S() { q=$1; lc=$(printf '%s' $q | tr A-Z a-z); Q=$FN/$lc; mkdir -p $Q
      hf download $R $q/Qwen3.8-Flash-Next-$q-00001-of-00003.gguf $q/Qwen3.8-Flash-Next-$q-00002-of-00003.gguf --revision $U --local-dir $Q
      mv $Q/$q/*.gguf $Q/; rmdir $Q/$q
      ln -sf ../shared/Qwen3.8-Flash-Next-UD-IQ1_M-00003-of-00003.gguf $Q/Qwen3.8-Flash-Next-$q-00003-of-00003.gguf
      ln -sf ../shared/mmproj-BF16.gguf $Q/; rm -rf $Q/.cache; }
S UD-IQ1_M; S UD-Q2_0
```
39.2 + 41.7 GB of weights, 28.8 GB of n-gram table stored once, 0.9 GB projector (68.0 / 70.5 GB each
including the table). `sh ~/models/fetch-flashnext.sh` does exactly this and skips what is already current.
No other Unsloth size is fetched here.

## Swift 1.5 — UkisAI's fine-tune of Qwen3.8-Flash-Next (rev 99bb8f7f95c7aa7b24a36a7786a4f657b30f5d3d)
```sh
SW=$HOME/models/flashnext/swift-1.5; SH=$SW/shared
K=99bb8f7f95c7aa7b24a36a7786a4f657b30f5d3d; R=ukisai/Swift-1.5-Qwen3.8-Flash-Next-GSQ-RCO-GGUF
mkdir -p $SH
hf download $R mmproj-Swift-Qwen3.8-Flash-Next-BF16.gguf --revision $K --local-dir $SH
# each size is two shards at the repo root; shard 2 is the n-gram table half, and shard 1 is
# what the run config's --native and --ple-gguf both point at
for n in IQ2_XS IQ3_XXS IQ3_S; do
  lc=$(echo $n | tr A-Z a-z); Q=$SW/$lc; mkdir -p $Q
  hf download $R Swift-Qwen3.8-Flash-Next-GSQ-RCO-$n-00001-of-00002.gguf \
                Swift-Qwen3.8-Flash-Next-GSQ-RCO-$n-00002-of-00002.gguf --revision $K --local-dir $Q
  ln -sfn ../shared/mmproj-Swift-Qwen3.8-Flash-Next-BF16.gguf $Q/; rm -rf $Q/.cache
done
```
IQ2_XS 68.0 / IQ3_XXS 75.8 / IQ3_S 83.6 GB (both shards). Q2_0 is qwen-only in setup.py; the upstream
repo's newer IQ3_S_G8 is not a build setup.py names, so it stays out. `sh ~/models/fetch-swift.sh` does
this in one shot.

## Ornith-1.5-35B-A3B — Ornith AI (rev 12393612fd4f730ff5aadc23e9b8f9648aa49ceb)
```sh
O=$HOME/models/ornith/ornith-1.5-35b-a3b; SH=$O/shared
K=12393612fd4f730ff5aadc23e9b8f9648aa49ceb; R=ornith-ai/Ornith-1.5-35B-A3B-GGUF
mkdir -p $SH
hf download $R mmproj-Ornith-1.5-35B-BF16.gguf --revision $K --local-dir $SH
for n in Q4_K_M Q5_K_M Q6_K Q8_0; do
  lc=$(echo $n | tr A-Z a-z); Q=$O/$lc; mkdir -p $Q
  hf download $R Ornith-1.5-35B-$n.gguf --revision $K --local-dir $Q
  ln -sfn ../shared/mmproj-Ornith-1.5-35B-BF16.gguf $Q/; rm -rf $Q/.cache
done
```
Q4_K_M 21.7 / Q5_K_M 25.3 / Q6_K 29.2 / Q8_0 37.8 GB (one GGUF each, no pack; the install cuts the
tokenizer from the file). The BF16 GGUF in the repo is not offered for this engine path. `sh
~/models/fetch-ornith.sh` does this in one shot.

## Mistral 5 Nano NemoChonk-Nano-95B-A7B — three repos, one shared folder + per-build folders
```sh
N=$HOME/models/nemochonk/nemochonk-nano-95b-a7b; SH=$N/shared
K=d3b310494081437ae27c6617e733d733ce43a098; R=strata-engine/NemoChonk-Nano-95B-A7B-Preview-Strata
KC=4df19563a6ffb0e1cb9b54263d86ecca28671766; CH=Kujirachan/NemoChonk-Nano-95B-A7B-Preview-CHiPS-Abliterated-Strata
KG=113bcf6123acaa456a3cba0e9427f029387358e4; G=ISTA-DASLab/NemoChonk-Nano-95B-A7B-Preview-GSQ-RCO-GGUF
mkdir -p $SH/tokenizer
hf download $R --include 'tokenizer/*' --revision $K --local-dir $SH
for f in NemoChonk-Nano-95B-A7B-DMTP5.strata NemoChonk-Nano-95B-A7B-Vision.strata; do
  hf download $R $f --revision $K --local-dir $SH
done
rm -rf $SH/.cache
for n in Ultra Compact; do
  lc=$(echo $n | tr A-Z a-z); Q=$N/$lc; mkdir -p $Q
  hf download $R NemoChonk-Nano-95B-A7B-$n.strata --revision $K --local-dir $Q
  ln -sfn ../shared/NemoChonk-Nano-95B-A7B-DMTP5.strata $Q/
  ln -sfn ../shared/NemoChonk-Nano-95B-A7B-Vision.strata $Q/
  ln -sfn ../shared/tokenizer $Q/tokenizer
  rm -rf $Q/.cache
done
# Kujirachan's CHiPS repo publishes the official file names; rename the pack to the engine's name
for n in Ultra Compact; do
  lc=$(echo $n | tr A-Z a-z); Q=$N/chips-$lc; mkdir -p $Q
  hf download $CH NemoChonk-Nano-95B-A7B-$n.strata --revision $KC --local-dir $Q
  mv -f $Q/NemoChonk-Nano-95B-A7B-$n.strata $Q/NemoChonk-Nano-95B-A7B-CHiPS-Abliterated-$n.strata
  ln -sfn ../shared/NemoChonk-Nano-95B-A7B-DMTP5.strata $Q/
  ln -sfn ../shared/NemoChonk-Nano-95B-A7B-Vision.strata $Q/
  ln -sfn ../shared/tokenizer $Q/tokenizer
  rm -rf $Q/.cache
done
# GSQ-RCO GGUFs, one GGUF per build folder, same shared sidecars
for q in IQ2_XXS IQ2_XS IQ2_S IQ3_XXS IQ3_S; do
  lc=gsq-rco-$(echo $q | tr A-Z a-z); Q=$N/$lc; mkdir -p $Q
  hf download $G NemoChonk-Nano-95B-A7B-Preview-GSQ-RCO-$q.gguf --revision $KG --local-dir $Q
  ln -sfn ../shared/NemoChonk-Nano-95B-A7B-DMTP5.strata $Q/
  ln -sfn ../shared/NemoChonk-Nano-95B-A7B-Vision.strata $Q/
  ln -sfn ../shared/tokenizer $Q/tokenizer
  rm -rf $Q/.cache
done
```
Ultra 47.2 GiB / Compact 35.5 GiB, CHiPS-Abliterated Ultra 47.2 GiB / CHiPS-Abliterated Compact 35.5 GiB
(one `.strata` pack each) and five GSQ-RCO GGUFs 26.2-37.2 GiB. `tokenizer/` is the Tekken
v15 tokenizer (tekken.json for the engine; tokenizer.json + chat_template.jinja for the server) — the engine
refuses the pack without it. DMTP5 is the 1.0 GiB drafter shard, Vision the 1.6 GiB picture shard; every build
folder links all three. `sh
~/models/fetch-nemochonk.sh` does this in one shot.

Next: `strata-serve --setup-only <model>` writes the run config and its launch preset, then
`./scripts/apply.sh --hermes` from the repo puts the model in every Hermes home's menu (README, "Adding a model to
the menu").

## SelfForge-35B — joshuaswarren (gen-3.2, a Qwen4-35B-A3B fine-tune)

Not a Strata pack: these are plain GGUF quants for llama.cpp and two self-contained MLX packs. Same layout
contract as everything else here — one folder per build, metadata once in `shared/`, repo names kept.

```
~/models/selfforge/selfforge-35b/shared/          tokenizer.json tokenizer_config.json chat_template.jinja
                                                  adapter_model.safetensors adapter_config.json (the rank-64 LoRA)
~/models/selfforge/selfforge-35b/iq2_xs/          SelfForge-35B-gen3.2-IQ2_XS.gguf    23.1 GB
~/models/selfforge/selfforge-35b/iq2_s/           SelfForge-35B-gen3.2-IQ2_S.gguf     23.3 GB
~/models/selfforge/selfforge-35b/q4_k_m/          SelfForge-35B-gen3.2-Q4_K_M.gguf    36.1 GB
~/models/selfforge/selfforge-35b-mlx-3bit/        5 shards + config/tokenizer          24.7 GB
~/models/selfforge/selfforge-35b-mlx-4bit/        7 shards + config/tokenizer          31.8 GB
```

```sh
# the three GGUF quants are whole files at the repo root (no shards, no PLE/mmproj sidecar)
S=8750440995eb135f75e7185921cbee1c2cab52e4        # joshuaswarren/SelfForge-35B
Q=$HOME/models/selfforge/selfforge-35b
mkdir -p $Q/{shared,iq2_xs,iq2_s,q4_k_m}
hf download joshuaswarren/SelfForge-35B tokenizer.json tokenizer_config.json chat_template.jinja \
   adapter_config.json adapter_model.safetensors --revision $S --local-dir $Q/shared
hf download joshuaswarren/SelfForge-35B SelfForge-35B-gen3.2-IQ2_XS.gguf --revision $S --local-dir $Q/iq2_xs
hf download joshuaswarren/SelfForge-35B SelfForge-35B-gen3.2-IQ2_S.gguf  --revision $S --local-dir $Q/iq2_s
hf download joshuaswarren/SelfForge-35B SelfForge-35B-gen3.2-Q4_K_M.gguf --revision $S --local-dir $Q/q4_k_m
for d in iq2_xs iq2_s q4_k_m; do
  for f in tokenizer.json tokenizer_config.json chat_template.jinja; do ln -sfn ../shared/$f $Q/$d/$f; done
done
rm -rf $Q/*/.cache $Q/shared/.cache

# the MLX packs are separate repos, each a complete model directory (all files, not just the shards)
M3=038d76ad03226bee7ef1c300e18460daa49e02d0       # joshuaswarren/SelfForge-35B-MLX-3bit
M4=ef8a1cb4a4e62fa99662841da0b6fa9703ba8184       # joshuaswarren/SelfForge-35B-MLX-4bit
for p in "3bit $M3" "4bit $M4"; do set -- $p
  D=$HOME/models/selfforge/selfforge-35b-mlx-$1; mkdir -p $D
  hf download joshuaswarren/SelfForge-35B-MLX-$1 --revision $2 --local-dir $D
  rm -rf $D/.cache
done
```

`sh ~/models/fetch-selfforge.sh` does exactly this (plus per-file revision diffing and size verification;
`--check` first, `--only gguf|mlx|iq2_s|…` to narrow). Two notes that cost real time otherwise:

- **Xet is 8x slower on this host** (5.8 vs 44.9 MB/s measured on the same file), so the script exports
  `HF_HUB_DISABLE_XET=1` unless `HF_HUB_XET=1`. An `HF_TOKEN` (from `~/.bashrc`) matters: ~43 MB/s sustained,
  and that ceiling is shared across parallel fetches, so more streams do not go faster.
- **MLX runs on the omarchy-mlx engine** (Apple GPU through Mesa Borealis/Aurora Vulkan), not PyPI's
  `mlx-lm`: `scripts/setup-mlx-server.sh` installs the pinned upstream release (v0.7.58) plus the
  vendored `qwen4_exp` / `qwen4_moe` model packages the release installer skips, so `qwen4_moe` and
  `qwen4_exp` packs load. The SelfForge MLX packs live under `~/models/selfforge/` (above); the 81
  curated MLX presets — Qwen4-35B-A3B (with 19 abliterated/uncensored/cyber packs), Qwen3.8, Qwen3.5, Gemma 4, GLM-4.7, MiniMax, Kimi,
  LFM2.5, Ministral 3, Inkling 2, Bonsai, Laya — live under `~/models/mlx/<id>/` and are fetched by
  `sh ~/models/fetch-mlx.sh` (see `mlx/model-presets.json` and `docs/scripts.md`).

Serve:

```sh
llama-server -m $Q/iq2_s/SelfForge-35B-gen3.2-IQ2_S.gguf --alias selfforge-35b --jinja -c 32768 \
  -ctk q8_0 -ctv q8_0 --port 8080           # llama.cpp v1.1.1+ has LLM_ARCH_QWEN4EXP
mlx-server ~/models/selfforge/selfforge-35b-mlx-3bit --port 8090    # after setup-mlx-server.sh
```

## MLX lane — the 81 omarchy-mlx presets (`fetch-mlx.sh` + `mlx/model-presets.json`)

The omarchy-mlx / Apple-GPU-Vulkan lane's own presets are listed in `mlx/model-presets.json` (installed
as `~/models/mlx-presets.json` by `apply.sh`, and `~/.local/share/mlx-server/model-presets.json` by
`setup-mlx-server.sh`) and fetched into `~/models/mlx/<id>/`:

```sh
sh ~/models/fetch-mlx.sh --check          # plan + sizes, downloads nothing
sh ~/models/fetch-mlx.sh --only qwen4     # Qwen4-35B-A3B group (oQ4e-mtp, 4bit, 4bit-text, 3/5/6/8-bit…)
sh ~/models/fetch-mlx.sh --only uncensored # the 19 abliterated/uncensored/Heretic/Cyber Qwen4 packs
sh ~/models/fetch-mlx.sh --only cyber     # the 9 Cyber / CyberSec security fine-tunes of Qwen4
sh ~/models/fetch-mlx.sh --only qwen4,qwen3.8-27b-4bit,gemma-4-e4b-it-4bit
sh ~/models/fetch-mlx.sh --only all       # every non-huge preset; --only huge adds the >100 GB packs
mlx-server --presets                      # READY/ABSENT + engine support per preset
mlx-omarchy-serve serve ~/models/mlx/qwen4-35b-a3b-oq4e-mtp --port 8090
```

It resolves each repo's current HF head (the preset's pinned revision is the offline fallback), keeps
its own `~/models/.revisions-mlx`, verifies every file's remote size, and is also reachable from
`fetch-all.sh --only mlx` (or the default run; `MLX_ONLY=qwen4` narrows it). Families covered: Qwen4,
Qwen3.8, Qwen3.5, Qwen3, Gemma 4, GLM-4.7, MiniMax M2.x, Kimi K2.x, LFM2.5, Ministral 3, Inkling 2,
Bonsai, Laya.

## DeepSeek V4.1 Flash — `ISTA-DASLab/DeepSeek-V4.1-Flash-1214-GSQ-RCO-GGUF`, one flat family folder
```sh
R=ISTA-DASLab/DeepSeek-V4.1-Flash-1214-GSQ-RCO-GGUF
N=$HOME/models/deepseek41
# the sidecars every build reads, once at the family root (setup.py dsv41_family.ENGRAM_IQ4_FILE /
# DSPARK_FILE / MMPROJ_FILE — the engine reads them by filename from the family folder)
for f in DeepSeek-V4.1-Flash-1214-Engram-IQ4_NL.gguf dspark-DeepSeek-V4.1-Flash-1214-MXFP4.gguf \
         mmproj-DeepSeek-V4.1-Flash-1214-Q8_0.gguf; do
  hf download "$R" "$f" --revision main --local-dir "$N"
done
# per quant (IQ1_S, IQ1_M, IQ2_XXS): all 5 shards, flat at the same root
for q in IQ1_S IQ1_M IQ2_XXS; do
  for i in 1 2 3 4 5; do
    hf download "$R" "DeepSeek-V4.1-Flash-1214-GSQ-RCO-$q-0000$i-of-00005.gguf" --revision main --local-dir "$N"
  done
done
rm -rf "$N/.cache"
```
`sh ~/models/fetch-dsv41.sh` does this in one shot (`DSV41_QUANTS` narrows the quant list), with the completeness
rule the menu enforces: a build is READY only when all 5 shards of its quant are present — a missing shard is a
missing build, not a partial one — every file passes the 48-byte GGUF header check, and a size floor rejects
GitHub-LFS pointer stubs. IQ1_S 103.8 GB, IQ1_M 121.0 GB, IQ2_XXS 138.8 GB across the 5 shards.

## Muse-Glimmer 1.5 30B — five repos, one flat family folder
```sh
GSQ=ISTA-DASLab/Muse-Glimmer-1.5-30B-GSQ-RCO-GGUF   # rev 50d3ef7c9a9df569ab7ada95cb9bd816bb9279e1
UNS=unsloth/Muse-Glimmer-1.5-30B-GGUF               # rev 3fd47b689ebdc2e160b537717cae869a85e1811a
META=meta-models/Muse-Glimmer-1.5-30B-GGUF          # rev 916bf4e6737f6e99751310a7d4c569f21da516aa
KJ_GSQ=Kujirachan/Muse-Glimmer-1.5-30B-GSQ-RCO-CHiPS-Abliterated-GGUF   # rev 9e3e604a7b647394e010210f46a21a3c8cc1be33
KJ_UNS=Kujirachan/Muse-Glimmer-1.5-30B-CHiPS-Abliterated-GGUF           # rev aabba3b4719fd57174013a62edaf77c0accb6708
N=$HOME/models/glimmer
# the drafter + picture readers the engine reads by filename from the family folder
for f in dflash-Muse-Glimmer-1.5-30B-Q4_K.gguf mmproj-Muse-Glimmer-1.5-30B-Q8_0.gguf mmproj-Muse-Glimmer-1.5-30B-BF16.gguf; do
  hf download "$GSQ" "$f" --revision 50d3ef7c9a9df569ab7ada95cb9bd816bb9279e1 --local-dir "$N"
done
for f in dflash-Muse-Glimmer-1.5-30B-INT4-Q4_K.gguf mmproj-Muse-Glimmer-1.5-30B-INT4.gguf; do
  hf download "$META" "$f" --revision 916bf4e6737f6e99751310a7d4c569f21da516aa --local-dir "$N"
done
for q in GSQ-RCO-IQ2_XS GSQ-RCO-IQ2_S GSQ-RCO-IQ3_XXS GSQ-RCO-IQ3_S; do
  hf download "$GSQ" "Muse-Glimmer-1.5-30B-$q.gguf" --revision 50d3ef7c9a9df569ab7ada95cb9bd816bb9279e1 --local-dir "$N"
done
for q in NVFP4 UD-Q4_K_XL UD-Q5_K_XL UD-Q6_K_XL Q8_0 BF16 UD-IQ4_XS; do
  hf download "$UNS" "Muse-Glimmer-1.5-30B-$q.gguf" --revision 3fd47b689ebdc2e160b537717cae869a85e1811a --local-dir "$N"
done
hf download "$META" "Muse-Glimmer-1.5-30B-INT4-Q4_K.gguf" --revision 916bf4e6737f6e99751310a7d4c569f21da516aa --local-dir "$N"
# Kujirachan CHiPS GGUFs, the same shared dflash + mmproj sidecars
for q in IQ2_XS IQ2_S IQ3_XXS IQ3_S; do
  hf download "$KJ_GSQ" "Muse-Glimmer-1.5-30B-GSQ-RCO-CHiPS-Abliterated-$q.gguf" --revision 9e3e604a7b647394e010210f46a21a3c8cc1be33 --local-dir "$N"
done
for q in NVFP4 UD-Q4_K_XL UD-IQ4_XS UD-Q5_K_XL UD-Q6_K_XL Q8_0 BF16; do
  hf download "$KJ_UNS" "Muse-Glimmer-1.5-30B-CHiPS-Abliterated-$q.gguf" --revision aabba3b4719fd57174013a62edaf77c0accb6708 --local-dir "$N"
done
```
`sh ~/models/fetch-glimmer.sh` (quants from `GLIMMER_QUANTS`): one GGUF per build, 23 builds, 11.0-55.7 GB each.

## Hy4-Flash — `strata-engine/Hy4-Flash-Strata`, three packs + the shared Engram and Vision
```sh
R=strata-engine/Hy4-Flash-Strata
N=$HOME/models/hy4-flash
for f in Hy4-Flash-Engram-Q8.strata Hy4-Flash-Vision.strata; do
  hf download "$R" "$f" --revision main --local-dir "$N"
done
for p in SQ-64 SQ-96 SQ-128; do
  hf download "$R" "Hy4-Flash-$p.strata" --revision main --local-dir "$N"
done
rm -rf "$N/.cache"
```
`sh ~/models/fetch-hy4.sh` (`HY4_QUANTS`). Engram-Q8 63.0 GiB, Vision 0.89 GiB; the packs are 57.8/83.4/105.9 GiB
(62.0/89.6/113.7 GB in the menu). This family's context table tops out at 128K, and the packs state the RAM the
engine wants (62/90/114 GB).

## Ling-3.2-Air — `strata-engine/Ling-3.2-Air-Strata`, the one pack + Vision + MTP
```sh
R=strata-engine/Ling-3.2-Air-Strata
N=$HOME/models/ling-3.2-air
for f in Ling-3.2-Air-Vision.strata Ling-3.2-Air-MTP.strata; do
  hf download "$R" "$f" --revision main --local-dir "$N"
done
hf download "$R" "Ling-3.2-Air-SQ-96.strata" --revision main --local-dir "$N"
rm -rf "$N/.cache"
```
`sh ~/models/fetch-ling32.sh` (`LING_QUANTS`). Vision 0.81 GiB and the MTP sidecar 0.92 GiB download fine; as of
2026-12-23 the `Ling-3.2-Air-SQ-96.strata` pack answers **404** at the published repo, so that row stays
DOWNLOADING/ABSENT until upstream uploads it. Context cap 262144, so the family has 128K and 256K rows.

## Verify and start
```sh
strata launch --model-path $Q4/gsq-rco-iq2_s --plan
strata launch --model-path $Q4/gsq-rco-iq2_s --context 262144 --port 8080 --parallel 1 \
  --tune skip --vision off --yes --no-tui
strata launch --model-path $STRDIR/balanced/Qwen4-35B-A3B-Balanced.strata --plan
strata launch --model-path $I/sq-20/Inkling-2-Mini-SQv2-20.strata --plan
```
