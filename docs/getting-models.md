# Getting the models — manual

`models/fetch-*.sh` are conveniences over `hf download`. This page is the manual path: the layout the engine
requires, the commands per family, how to verify what arrived, and how to repair a bad download. The exact pinned
revision of every file is in [`../models/DOWNLOAD-COMMANDS.md`](../models/DOWNLOAD-COMMANDS.md) — that file is the
per-repo command list; this one is the contract around it.

## 1. Prerequisites

```sh
# the HF CLI, newest, without installing into your environment
hf() { uvx --from huggingface-hub hf "$@"; }

# a token (gated repos answer 401 without one); the fetch scripts read this same line
echo 'export HF_TOKEN=hf_xxx' >> ~/.bashrc && . ~/.bashrc
```

Disk, measured on this host after a full set: `~/models/qwen4/qwen4-35b-a3b` 389 GB, `…-strata` 102 GB,
`~/models/inkling/inkling-2-mini` 71 GB, `~/models/flashnext` 104 GB. Add ~2 GB per build for the prepared pack
that the first serve cuts under `~/models/packs/`.

## 2. The layout contract

The engine is pointed at a **folder per build**; nothing is keyed off the file name alone.

```
~/models/<family-dir>/<build>/        every shard the build needs, at top level (real file or symlink)
~/models/<family-dir>/shared/         files more than one build of that family reads
```

Three rules make the difference between "works" and "unsupported or truncated tensor" an hour later:

1. **Every shard of the build sits in the build's folder**, at the top level — either the file itself or a symlink
   to `../shared/<name>` / `<QUANT>/<name>` inside the same tree. A subfolder the loader never looks into is the
   same as a missing file.
2. **Shared files live once.** The n-gram (PLE) tables, tokenizers and projectors are byte-identical across
   builds; store one copy under `shared/` and link it into each build folder:
   ```sh
   ln -sfn ../shared/mmproj-BF16.gguf            "$build/"
   ln -sfn ../shared/<table>.gguf                "$build/"
   ```
3. **Never rename a fetched file.** `hf` resumes and skips by the repo-relative name; a renamed file is downloaded
   again on every run. Keep the repo name and add the loader's expected name as a symlink
   (e.g. `Inkling-2-Mini-DFlash2-mix.safetensors` → `dflash2.safetensors`).

## 3. Fetch one build by hand

```sh
R=unsloth/Qwen3.8-Flash-Next-GGUF; U=f5d175de2cf7f720d45d6064019a81fcf056e986
Q=$HOME/models/flashnext/qwen3.8-flash-next-unsloth/ud-iq1_m
mkdir -p "$Q"
hf download $R UD-IQ1_M/Qwen3.8-Flash-Next-UD-IQ1_M-00001-of-00003.gguf \
             UD-IQ1_M/Qwen3.8-Flash-Next-UD-IQ1_M-00002-of-00003.gguf --revision $U --local-dir "$Q"
mv "$Q"/UD-IQ1_M/*.gguf "$Q"/ && rmdir "$Q"/UD-IQ1_M && rm -rf "$Q/.cache"
```

The families and their repositories:

| Family | Repositories | Pinned command list |
|---|---|---|
| Qwen4-35B-A3B | `unsloth/Qwen4-35B-A3B-GGUF`, `ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF`, `SC117/…-abliterated-GSQ-RCO-GGUF`, `ukisai/Swift-Qwen4-35B-A3B-GSQ-RCO-GGUF`, `strata-engine/Qwen4-35B-A3B-Strata` | DOWNLOAD-COMMANDS §Qwen4 |
| Inkling-2-Mini | `strata-engine/Inkling-2-Mini-Strata`, `…-DFlash2`, `ISTA-DASLab/Inkling-2-Mini-GSQ-RCO-GGUF`, `unsloth/Inkling-2-Mini-GGUF` | DOWNLOAD-COMMANDS §Inkling |
| Qwen3.8-Flash-Next | `unsloth/Qwen3.8-Flash-Next-GGUF` (UD builds), `ISTA-DASLab/Qwen3.8-Flash-Next-GSQ-RCO-GGUF` (original sizes), `…-Coder-GGUF`, `ukisai/Swift-1.5-Qwen3.8-Flash-Next-GSQ-RCO-GGUF` | DOWNLOAD-COMMANDS §Flash-Next |
| Swift 1.5 | `ukisai/Swift-1.5-Qwen3.8-Flash-Next-GSQ-RCO-GGUF` (IQ2_XS, IQ3_XXS, IQ3_S) | DOWNLOAD-COMMANDS §Swift 1.5 |
| Ornith-1.5-35B-A3B | `ornith-ai/Ornith-1.5-35B-A3B-GGUF` (Q4_K_M, Q5_K_M, Q6_K, Q8_0) | DOWNLOAD-COMMANDS §Ornith |
| Mistral 5 Nano NemoChonk-Nano-95B-A7B | `strata-engine/NemoChonk-Nano-95B-A7B-Preview-Strata` (Ultra, Compact + DMTP5/Vision shards + tokenizer), `Kujirachan/NemoChonk-Nano-95B-A7B-Preview-CHiPS-Abliterated-Strata` (CHiPS Ultra/Compact packs, renamed to the engine's names), `ISTA-DASLab/NemoChonk-Nano-95B-A7B-Preview-GSQ-RCO-GGUF` (IQ2_XXS, IQ2_XS, IQ2_S, IQ3_XXS, IQ3_S) | DOWNLOAD-COMMANDS §NemoChonk |
| DeepSeek-V4.1-Flash-1214 | `strata-engine/DeepSeek-V4.1-Flash-1214-GSQ-RCO` (layout contract), `ISTA-DASLab/DeepSeek-V4.1-Flash-1214-GSQ-RCO-GGUF` (IQ1_S, IQ1_M, IQ2_XXS + Engram IQ4_NL, DSpark-3 MXFP4 drafter, mmproj) | DOWNLOAD-COMMANDS §DeepSeek V4.1 Flash |
| Muse-Glimmer 1.5 30B | `strata-engine/Muse-Glimmer-1.5-30B-GSQ-RCO` (IQ2_XS, IQ2_S, IQ3_XXS, IQ3_S), `strata-engine/Muse-Glimmer-1.5-30B-Unsloth` (NVFP4, UD-Q4_K_XL, UD-IQ4_XS, UD-Q5_K_XL, UD-Q6_K_XL, Q8_0, BF16), `Meta-MUSE/Muse-Glimmer-1.5-30B-INT4-GGUF` (Q4_K), `Kujirachan/Muse-Glimmer-1.5-30B-GSQ-RCO-CHiPS-Abliterated-GGUF` (4 GSQ-RCO CHiPS GGUFs), `Kujirachan/Muse-Glimmer-1.5-30B-CHiPS-Abliterated-GGUF` (NVFP4, UD-Q4_K_XL, UD-IQ4_XS, UD-Q5_K_XL, UD-Q6_K_XL, Q8_0, BF16) | DOWNLOAD-COMMANDS §Muse-Glimmer |
| Hy4-Flash | `strata-engine/Hy4-Flash-SQ` (SQ-64, SQ-96, SQ-128 `.strata` packs + Engram-Q8 + Vision) | DOWNLOAD-COMMANDS §Hy4-Flash |
| Ling-3.2-Air | `strata-engine/Ling-3.2-Air-SQ` (the SQ-96 pack + Vision + the MTP sidecar) | DOWNLOAD-COMMANDS §Ling-3.2-Air |

## 4. Verify what arrived

Three independent checks, cheapest first.

```sh
# a) size against the plan (the API reports the exact byte count per file)
hf_oid() { curl -sfL "https://huggingface.co/api/models/$1/tree/main?recursive=true" \
           | jq -r --arg p "$2" '.[]|select(.path==$p)|"\(.size) \(.lfs.oid // "")"'; }
hf_oid unsloth/Qwen3.8-Flash-Next-GGUF UD-IQ1_M/Qwen3.8-Flash-Next-UD-IQ1_M-00002-of-00003.gguf
stat -Lc %s "$HOME/models/flashnext/qwen3.8-flash-next-unsloth/ud-iq1_m/Qwen3.8-Flash-Next-UD-IQ1_M-00002-of-00003.gguf"

# b) sha256 against the LFS oid the same API call printed
sha256sum "$HOME/models/…/Qwen3.8-Flash-Next-UD-IQ1_M-00002-of-00003.gguf" | cut -d' ' -f1

# c) no leftovers, no dead links
find ~/models -name '*.incomplete' -o -name '*.part'
find ~/models -type l ! -exec test -e {} \; -print
```

`strata-serve --list` does (a) for you: `READY` means the row's file is present and within 3 % of the plan,
`PARTIAL` means truncated, `DOWNLOADING` means the folder exists without the file.

## 5. Resume, or repair

- **Re-run.** `hf` skips a file whose hash already matches and resumes a `.incomplete` from its offset. All seven
  fetch scripts are safe to re-run any number of times.
- **Stale resume markers.** A `.incomplete`/`.part` left by a killed run makes a finished build look busy. If the
  real file beside it is complete and newer, delete the marker (`fetch-all.sh` prunes these itself).
- **Truncated file.** Delete it and re-run; nothing else in the folder depends on it.
- **Broken symlink.** Points at a `shared/` file that is missing — fetch that file, or drop the link and fetch the
  original into the build folder.

## 6. Turn a download into a menu entry

```sh
strata-serve --setup-only <model>        # verifies the shards, cuts the pack, writes the run config + launch preset
./scripts/apply.sh --hermes              # puts the id in every Hermes home's provider rows
strata-serve --list ; strata-serve --presets
```

Full walkthrough, including the `ENTRIES` row: README, *Adding a model to the menu*.

## 7. Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `401` / `403` from a repo | no `HF_TOKEN`, or the repo is gated | export `HF_TOKEN` (see above) |
| `unsupported or truncated tensor` at first serve | a shard is missing, or one is still `.incomplete` | `strata-serve --list` → `PARTIAL` row; re-fetch that file |
| `strata serve` says the model file is not found | the shard sits in a subfolder, not the build folder's top level | `mv <QUANT>/*.gguf .` and link `shared/` |
| a re-run downloads a file that is already there | the file was renamed away from its repo name | restore the repo name, link the loader name |
| the picker lists a row as `ABSENT` but the files exist | wrong `STRATA_MODELS_ROOT`, or the folder name differs from the `ENTRIES` row | compare with `strata-serve --list`'s FOLDER column |
| every serve refetches 28.8 GB | the n-gram table is in a build folder instead of `shared/` | move it to `shared/`, link it in both builds |
| the load is killed half way, and the log says `this computer's memory guard (systemd-oomd) ended Strata` | systemd-oomd stops a cgroup whose memory pressure stays above its 60 % threshold for 10 s, and loading a 19–42 GB model does exactly that inside an interactive terminal's own cgroup | start the server in a transient user scope that the guard deprioritises: `systemd-run --user --unit=strata-128k -p ManagedOOMPreference=avoid --working-directory=<this repo> -- ./scripts/strata-serve <row> --port 8080`. Measured on this host: Inkling SQ-15/SQ-20 and the two 39/41 GB Flash-Next builds load and answer that way, and were killed in the terminal's own scope (`Marked … for killing … 80.06% > 60.00%`); `systemctl --user stop strata-128k` stops it |
