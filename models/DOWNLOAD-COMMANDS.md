# HF download commands — Strata engine models (nothing is fetched through Strata)

Latest HF CLI through uv (resolves 2.7.0, always latest):
```sh
hf() { uvx --from huggingface-hub hf "$@"; }
```

Layout (one folder per quant, one shared folder per model, each runnable with `strata launch --model-path <dir>`):
```
~/models/qwen4/qwen4-35b-a3b/<quant>/                  GGUF quants
~/models/qwen4/qwen4-35b-a3b/shared/                   tokenizer/ + mmproj-BF16.gguf + the 3 PLE tables
~/models/qwen4/qwen4-35b-a3b-strata/<compact|balanced|ultra>/
~/models/inkling/inkling-2-mini/<build>/               sq-20 sq-15 sq-10 gsq-rco-iq3_s ud-q4_k_xl
~/models/inkling/inkling-2-mini/shared/                tokenizer + config + dflash2.safetensors
```

Everything, sequential and resumable: `sh ~/models/fetch-qwen4.sh && sh ~/models/fetch-inkling.sh`

## Qwen4 — shared files (once)
```sh
Q4=$HOME/models/qwen4/qwen4-35b-a3b; mkdir -p $Q4/shared/tokenizer
hf download strata-engine/Qwen4-35B-A3B-Strata --include 'tokenizer/*' --local-dir $Q4/shared
hf download unsloth/Qwen4-35B-A3B-GGUF mmproj-BF16.gguf \
  --revision 85a51187d937d87d799be9a10fa30732ee31432c --local-dir $Q4/shared
hf download unsloth/Qwen4-35B-A3B-GGUF UD-Q4_K_XL/Qwen4-35B-A3B-UD-Q4_K_XL-00002-of-00002.gguf \
  --revision 85a51187d937d87d799be9a10fa30732ee31432c --local-dir $Q4/shared      # PLE IQ4_NL 11.5 GB
hf download unsloth/Qwen4-35B-A3B-GGUF UD-Q5_K_XL/Qwen4-35B-A3B-UD-Q5_K_XL-00002-of-00002.gguf \
  --revision 85a51187d937d87d799be9a10fa30732ee31432c --local-dir $Q4/shared      # PLE Q5_1   15.4 GB
hf download unsloth/Qwen4-35B-A3B-GGUF UD-Q6_K_XL/Qwen4-35B-A3B-UD-Q6_K_XL-00002-of-00002.gguf \
  --revision 85a51187d937d87d799be9a10fa30732ee31432c --local-dir $Q4/shared      # PLE Q8_0   21.8 GB
for d in $Q4/shared/UD-*/; do mv "$d"*.gguf $Q4/shared/ && rmdir "$d"; done; rm -rf $Q4/shared/.cache
link() { q=$1; ple=$2; ln -sfn ../shared/tokenizer $q/tokenizer
         ln -sf ../shared/mmproj-BF16.gguf ../shared/$ple $q/; rm -rf $q/.cache; }
```

## Qwen4 GGUF quants — Unsloth (rev 85a51187d937d87d799be9a10fa30732ee31432c)
```sh
U=85a51187d937d87d799be9a10fa30732ee31432c; R=unsloth/Qwen4-35B-A3B-GGUF
Q=$Q4/ud-q4_k_xl;   mkdir -p $Q; hf download $R UD-Q4_K_XL/Qwen4-35B-A3B-UD-Q4_K_XL-00001-of-00002.gguf --revision $U --local-dir $Q; mv $Q/UD-Q4_K_XL/*.gguf $Q/; rmdir $Q/UD-Q4_K_XL; link $Q Qwen4-35B-A3B-UD-Q4_K_XL-00002-of-00002.gguf
Q=$Q4/ud-iq4_xs;    mkdir -p $Q; hf download $R UD-IQ4_XS/Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf   --revision $U --local-dir $Q; mv $Q/UD-IQ4_XS/*.gguf $Q/; rmdir $Q/UD-IQ4_XS; link $Q Qwen4-35B-A3B-UD-Q4_K_XL-00002-of-00002.gguf
Q=$Q4/ud-iq3_xxs;   mkdir -p $Q; hf download $R UD-IQ3_XXS/Qwen4-35B-A3B-UD-IQ3_XXS-00001-of-00002.gguf --revision $U --local-dir $Q; mv $Q/UD-IQ3_XXS/*.gguf $Q/; rmdir $Q/UD-IQ3_XXS; link $Q Qwen4-35B-A3B-UD-Q4_K_XL-00002-of-00002.gguf
Q=$Q4/ud-q5_k_xl;   mkdir -p $Q; hf download $R UD-Q5_K_XL/Qwen4-35B-A3B-UD-Q5_K_XL-00001-of-00002.gguf   --revision $U --local-dir $Q; mv $Q/UD-Q5_K_XL/*.gguf $Q/; rmdir $Q/UD-Q5_K_XL; link $Q Qwen4-35B-A3B-UD-Q5_K_XL-00002-of-00002.gguf
Q=$Q4/ud-q6_k_xl;   mkdir -p $Q; hf download $R UD-Q6_K_XL/Qwen4-35B-A3B-UD-Q6_K_XL-00001-of-00002.gguf   --revision $U --local-dir $Q; mv $Q/UD-Q6_K_XL/*.gguf $Q/; rmdir $Q/UD-Q6_K_XL; link $Q Qwen4-35B-A3B-UD-Q6_K_XL-00002-of-00002.gguf
Q=$Q4/ud-q8_k_xl;   mkdir -p $Q; hf download $R UD-Q8_K_XL/Qwen4-35B-A3B-UD-Q8_K_XL-00001-of-00002.gguf   --revision $U --local-dir $Q; mv $Q/UD-Q8_K_XL/*.gguf $Q/; rmdir $Q/UD-Q8_K_XL; link $Q Qwen4-35B-A3B-UD-Q6_K_XL-00002-of-00002.gguf
```
24.7 / 20.5 / 17.2 / 27.8 / 30.5 / 40.5 GB

## Qwen4 GGUF quants — ISTA-DASLab GSQ-RCO (rev 57c1c9fe6aeb68330d48cbe970f17e514896ba88, files at repo root)
```sh
S=57c1c9fe6aeb68330d48cbe970f17e514896ba88; R=ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF
Q=$Q4/gsq-rco-iq2_s;   mkdir -p $Q; hf download $R Qwen4-35B-A3B-GSQ-RCO-IQ2_S-00001-of-00002.gguf   --revision $S --local-dir $Q; link $Q Qwen4-35B-A3B-UD-Q6_K_XL-00002-of-00002.gguf
Q=$Q4/gsq-rco-q2_k_xl; mkdir -p $Q; hf download $R Qwen4-35B-A3B-GSQ-RCO-Q2_K_XL-00001-of-00002.gguf --revision $S --local-dir $Q; link $Q Qwen4-35B-A3B-UD-Q6_K_XL-00002-of-00002.gguf
Q=$Q4/gsq-rco-iq3_xxs; mkdir -p $Q; hf download $R Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS-00001-of-00002.gguf --revision $S --local-dir $Q; link $Q Qwen4-35B-A3B-UD-Q6_K_XL-00002-of-00002.gguf
Q=$Q4/gsq-rco-iq3_s;   mkdir -p $Q; hf download $R Qwen4-35B-A3B-GSQ-RCO-IQ3_S-00001-of-00002.gguf   --revision $S --local-dir $Q; link $Q Qwen4-35B-A3B-UD-Q6_K_XL-00002-of-00002.gguf
```
13.4 / 14.5 / 15.5 / 16.6 GB — all four use the shared **Q8_0** PLE table.

## Qwen4 — Strata engine builds (.strata; hosted on `main`, no pinned revision published)
```sh
STR=$HOME/models/qwen4/qwen4-35b-a3b-strata; mkdir -p $STR/compact $STR/balanced $STR/ultra
hf download strata-engine/Qwen4-35B-A3B-Strata Qwen4-35B-A3B-Compact.strata  --local-dir $STR/compact
hf download strata-engine/Qwen4-35B-A3B-Strata Qwen4-35B-A3B-Balanced.strata --local-dir $STR/balanced
hf download strata-engine/Qwen4-35B-A3B-Strata Qwen4-35B-A3B-Ultra.strata    --local-dir $STR/ultra
# v3 builds (".strata v3, QAT", 2026-12): the Compact and Balanced tiers re-trained.
# Same served model id as v2 (setup.py only accepts Compact/Balanced/Ultra), own folders
# so a run picks v2 or v3 explicitly. No Ultra-v3 has been published.
hf download strata-engine/Qwen4-35B-A3B-Strata Qwen4-35B-A3B-Compact-v3.strata  --local-dir $STR/compact-v3
hf download strata-engine/Qwen4-35B-A3B-Strata Qwen4-35B-A3B-Balanced-v3.strata --local-dir $STR/balanced-v3
hf download strata-engine/Qwen4-35B-A3B-Strata \
  Qwen4-35B-A3B-MTP-ptq-e45bb9529f2e.strata Qwen4-35B-A3B-Vision.strata Qwen4-35B-A3B-Loop.safetensors \
  --local-dir $STR/shared
mv $STR/shared/Qwen4-35B-A3B-MTP-ptq-e45bb9529f2e.strata $STR/shared/Qwen4-35B-A3B-MTP.strata
for t in compact balanced ultra; do
  ln -sfn ../../qwen4-35b-a3b/shared/tokenizer $STR/$t/tokenizer
  # the tier reads its PLE table from its own folder under this exact name, so the
  # UD-Q6_K_XL last shard (the Q8_0 table) is linked under it; setup refuses to
  # start a tier whose folder has no Qwen4-35B-A3B-PLE-Q8_0.gguf
  ln -sfn ../../qwen4-35b-a3b/shared/Qwen4-35B-A3B-UD-Q6_K_XL-00002-of-00002.gguf \
          $STR/$t/Qwen4-35B-A3B-PLE-Q8_0.gguf
  for f in Qwen4-35B-A3B-MTP.strata Qwen4-35B-A3B-Vision.strata Qwen4-35B-A3B-Loop.safetensors; do
    ln -sfn ../shared/$f $STR/$t/$f
  done
done; rm -rf $STR/*/.cache $STR/shared/.cache
```
Compact 11.5 / Balanced 22.6 / Ultra 28.1 GB (v3: Compact 15.3 / Balanced 24.9 GB); MTP 375 MB,
Vision 893 MB, Loop 147 MB. Every tier folder also needs the PLE table as
`Qwen4-35B-A3B-PLE-Q8_0.gguf` — the repo publishes it under that name, and it is byte-identical
to the last shard of the UD-Q6_K_XL GGUF, so linking that shard is the same thing without a
20 GiB download.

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
mv $I/shared/Inkling-2-Mini-DFlash2-mix.safetensors $I/shared/dflash2.safetensors; rm -rf $I/shared/.cache
L() { q=$1; ln -sf ../shared/dflash2.safetensors ../shared/tokenizer.json ../shared/tokenizer_config.json \
      ../shared/chat_template.jinja ../shared/config.json ../shared/special_tokens_map.json $q/; rm -rf $q/.cache; }
Q=$I/sq-20;         mkdir -p $Q; hf download strata-engine/Inkling-2-Mini-Strata Inkling-2-Mini-SQv2-20.strata Inkling-2-Mini-Vision-v2.strata --revision $ST --local-dir $Q; L $Q
Q=$I/sq-15;         mkdir -p $Q; hf download strata-engine/Inkling-2-Mini-Strata Inkling-2-Mini-SQ-15.strata   Inkling-2-Mini-Vision-v2.strata --revision $ST --local-dir $Q; L $Q
Q=$I/sq-10;         mkdir -p $Q; hf download strata-engine/Inkling-2-Mini-Strata Inkling-2-Mini-SQ-10.strata   Inkling-2-Mini-Vision-v2.strata --revision $ST --local-dir $Q; L $Q
Q=$I/gsq-rco-iq3_s; mkdir -p $Q; hf download ISTA-DASLab/Inkling-2-Mini-GSQ-RCO-GGUF Inkling-2-Mini-GSQ-RCO-IQ3_S.gguf --revision 357051619a8805c032e58a9976cea9bddb0832cd --local-dir $Q; L $Q
Q=$I/ud-q4_k_xl;    mkdir -p $Q; hf download unsloth/Inkling-2-Mini-GGUF Inkling-2-Mini-UD-Q4_K_XL.gguf --revision 8078d149286eec7193795413b9e0643da6d11fa1 --local-dir $Q; L $Q
```
19.4 / 14.3 / 10.5 / 11.4 / 17.6 GB

## Verify and start
```sh
strata launch --model-path $Q4/gsq-rco-iq2_s --plan
strata launch --model-path $Q4/gsq-rco-iq2_s --context 262144 --port 8080 --parallel 1 \
  --tune skip --vision off --yes --no-tui
strata launch --model-path $STR/balanced/Qwen4-35B-A3B-Balanced.strata --plan
strata launch --model-path $I/sq-20/Inkling-2-Mini-SQv2-20.strata --plan
```
