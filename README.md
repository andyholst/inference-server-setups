# inference-server-setups

Presets, run configs and a service wrapper for running large local models with the **Strata engine**, plus the
matching model presets that make them selectable from **Hermes**. The repo is the artifact layer: nothing here
builds an engine or downloads a model by itself.

It runs models that normally need a server on one 16 GiB laptop card: a 125B-parameter MoE at 262,144 tokens of
context, served on `127.0.0.1:8080` with an OpenAI-compatible API, and selectable from Hermes by model id.

## What it runs

| Model | Size | Good for |
|---|---|---|
| **Qwen3.8-Flash-Next** | 125B total / 6B active per token, 48 layers × 512 experts + a 51B n-gram table | long agentic sessions at 128K–256K, code and analysis — quality first, ~68 tok/s decode here |
| **Swift 1.5** | UkisAI's fine-tune of Qwen3.8-Flash-Next, GSQ-RCO IQ2_XS/IQ3_XXS/IQ3_S | the same 125B-class model with shorter thinking; wired at 128K–256K |
| **Qwen4-35B-A3B** | 35B total / ~3B active | everyday work and tool loops — the fastest build here, 295.6 tok/s with its MTP drafter |
| **Inkling-2-Mini** | small MoE, 10–20 GB per build | quick checks and small budgets; the 10.5 GB build fits where nothing else does; its context cap is 262144, so 128K and 256K rows only |
| **Ornith-1.5-35B-A3B** | 35B total / 3B active MoE (qwen35moe), 21.7–37.8 GB per build | a second 35B-A3B family with its own tokenizer; Q4_K_M through Q8_0; its context cap is 262144, so 128K and 256K rows only |
| **Mistral 5 Nano NemoChonk-Nano-95B-A7B** | 95B total / 6.7B active, 9 builds: `.strata` packs Ultra (47.2 GiB), Compact (35.5 GiB), Kujirachan CHiPS-Abliterated Ultra/Compact (47.2/35.5 GiB) and five ISTA GSQ-RCO GGUFs IQ2_XXS (26.2 GiB)–IQ3_S (37.2 GiB) | Mistral 5's Nano MoE; native 262K context, DMTP5 drafter and Vision shard, experts placed by the engine (VRAM / RAM / SSD); wired 128K–1M, `models/fetch-nemochonk.sh` |
| **DeepSeek-V4.1-Flash-1214** | GSQ-RCO IQ1_S (96.7 GiB), IQ1_M (112.7 GiB), IQ2_XXS (129.3 GiB), 5 shards each + shared Engram IQ4 table, DSpark-3 drafter and mmproj | IST Austria DASLab's 1.50-2.00 bpw GGUFs of DeepSeek's 1M-context multimodal Flash model; wired at 128K-1M, `models/fetch-dsv41.sh` |
| **Meta Muse-Glimmer 1.5 30B** | dense multimodal; 23 builds from GSQ-RCO IQ2_XS (11.0 GB) to BF16 (55.7 GB), DFlash-2 drafter, ViT-G/14 vision, 1M context | Meta's 30B dense model in the GGUF lines (ISTA GSQ-RCO, Unsloth, Meta's own packs) plus the 11 Kujirachan CHiPS-Abliterated GGUFs (4 GSQ-RCO-CHiPS + 7 CHiPS); wired 128K–1M, `models/fetch-glimmer.sh` |
| **Tencent Hy4-Flash** | 220B total / 12B active, `.strata` packs SQ-64 (62.0 GB), SQ-96 (89.6 GB), SQ-128 (113.7 GB) + shared Engram-Q8 and Vision | the biggest thing the menu carries; its context table tops out at 128K, so these rows have no 256K/512K twin, `models/fetch-hy4.sh` |
| **inclusionAI Ling-3.2-Air** | 104B total / 7.4B active, `.strata` pack SQ-96 (86.8 GB) + Vision + MTP sidecar | one build, pictures and tool calls; the family's context cap is 262144, so it has 128K and 256K rows only, `models/fetch-ling32.sh` |

Nine of these are MoE models and Muse-Glimmer is dense; all are wired at 128K, 256K, 512K and 1M except where the
engine's own context table caps a family (Hy4-Flash at 128K; Ling-3.2-Air, Inkling-2-Mini and
Ornith-1.5-35B-A3B at 256K; Qwen3.8-Flash-Next and Swift 1.5 at 512K), and all run because Strata
treats the machine as a memory hierarchy: VRAM caches the most-used experts, RAM holds all of them with the CPU
computing the missing ones in parallel, and the SSD holds the n-gram table the model reads a few rows of per token.
What that buys, what it costs, and what each quant/tier name means: [docs/why.md](docs/why.md) and
[docs/setups.md](docs/setups.md).

## What it gives you

- **A menu of ready builds** from `~/models` at 128K, 256K, 512K and 1M — 86 builds at 128K, 83 at 256K,
  73 at 512K, 68 at 1M: 310 picker rows and 310 launch presets, one per build per context it can serve.
- **`strata-serve`** — lists what is on disk, writes a model's run config, serves it on `:8080`, verifies it, tunes it.
- **Run configs that encode the operating experience** — one generation per tier, the anti-repetition sampling block
  and loop guards that keep long agentic replies from degenerating.
- **Hermes wiring** — four providers (`strata` 128K, `strata-256k` 256K, `strata-512k` 512K, `strata-1m` 1M) and four route
  aliases in every home, with compaction that follows the model you pick.
- **Downloaders that pin and verify** — `models/fetch-*.sh`, `models/DOWNLOAD-COMMANDS.md`, `docs/getting-models.md`.
- **Measured records** — [docs/benchmarks.md](docs/benchmarks.md) and `scripts/bench.sh` for your own build.

Recorded on: RTX 4090 Laptop GPU (16 GiB, driver 620.85.02), 62 GiB RAM, Linux 7.3.6.

## Quick start

Nothing here builds; the repo holds the presets, configs and wrapper, and `apply.sh` puts them where the engine
and Hermes look. Prerequisite: a Strata install (its own `setup.sh`) and a writable `~/models`.

```sh
git clone https://github.com/andyholst/inference-server-setups && cd inference-server-setups

./scripts/apply.sh --dry-run     # what would land where
./scripts/apply.sh --hermes      # presets + run configs + strata-serve (~/bin) + fetch scripts (~/models)
                                 # + all four providers in every Hermes home
./scripts/apply.sh --verify      # read every home back: all four provider rows must carry the ids the
                                 # presets and the installed engine offer (exit 1 when one does not)

strata-serve --list              # what is on disk: READY rows are runnable, ABSENT ones need a download
strata-serve                     # picker: writes that build's run config and serves it on :8080
hermes -m strata                 # use the served model from Hermes (or -m strata-256k / -m strata-512k)
```

No models yet? `./models/fetch-all.sh` downloads the whole set resumably (`--check` lists what is missing,
`--only qwen4|strata|inkling|flashnext|swift|ornith|nemochonk|dsv41|glimmer|hy4|ling` narrows it). Doing it by hand, or repairing a bad download:
[docs/getting-models.md](docs/getting-models.md) (layout contract, `hf` commands, verification, troubleshooting)
with the pinned per-file commands in [models/DOWNLOAD-COMMANDS.md](models/DOWNLOAD-COMMANDS.md). Then
`strata-serve --setup-only <model>` + `./scripts/apply.sh --hermes` — steps 2 and 5 of
[Adding a model to the menu](#adding-a-model-to-the-menu--the-five-steps). Every script's flags, env vars and exit
codes: [docs/scripts.md](docs/scripts.md).

## Layout

```
strata/
  launch-presets/*.json                 one preset per build per context (310: 86 at 128K, 83 at 256K, 73 at
                                        512K, 68 at 1M). Vision off, plus the engine
                                        flags that build's run config was written with. `strata launch
                                        --preset "<model id> 128K"` looks one up by slug; `strata-serve
                                        --presets` reports any missing or stale for its row.
  model-configs/strata-qwen4-…-iq3_s.json     the installed run config: sampling, repeat_stop_tokens,
  model-configs/strata-qwen4-…-iq2_s.json     reasoning_loop_recovery "stop", reasoning_budget_tokens
  model-configs/strata-qwen4-…-iq3_xxs.json   16384, --max-context in args and args_written
  tuning-presets/gsq-rco-iq3_s-128k-hermes-tuned.json
                                        the `strata tune auto` record for the IQ3_S sweep (--spec 3);
                                        apply.sh installs it into ~/.config/strata/presets/<id>.json
hermes/
  model-presets/strata-aliases.yaml     the four route aliases (strata 131072, strata-256k 262144,
                                        strata-512k 524288, strata-1m 1048576; endpoint only)
  model-presets/strata-providers.yaml   the four custom providers, each listing the model ids strata serve reports
  profile-default.yaml                  sanitized default-profile inference config (no keys/paths)
scripts/
  apply.sh                              installs the presets, run configs, wrapper and download scripts, then
                                        writes all four providers, all four aliases and the served default into
                                        every home and verifies each home's model.default against /v1/models
  strata-serve                          the non-TUI picker: lists the builds in ~/models at all four
                                        contexts, writes the picked model's run config (and its launch
                                        preset), serves it
  setup-mlx-server.sh                   installs the omarchy-mlx engine (upstream release: mlx +
                                        mlx-omarchy-serve over Mesa Borealis/Aurora Vulkan) into
                                        ~/.local/share/mlx-omarchy, adds the vendored Qwen4 model packages
                                        (qwen4_exp/qwen4_moe — the release installer skips them), retires
                                        the stale [omarchy] omarchy-mlx pacman packages, and writes the
                                        mlx-server picker shim pinned to that venv
  mlx_server.py                         the mlx-server logic: --list (all packs), --presets (curated
                                        mlx/model-presets.json with READY/ABSENT), --support, --check,
                                        picker, and serve via mlx_lm server
mlx/
  model-presets.json                    81 curated MLX presets for omarchy-mlx: Qwen4-35B-A3B (all quants +
                                        19 abliterated/uncensored/Heretic/Cyber packs; groups uncensored, cyber),
                                        Qwen3.8, Qwen3.5, Gemma 4, GLM-4.7, MiniMax, Kimi, LFM2.5,
                                        Ministral 3, Inkling 2, Bonsai, Laya — with repo, pinned revision,
                                        model_type, quant, size, context, engine (mlx-lm / module:*) and groups
models/
  DOWNLOAD-COMMANDS.md                  the download plan for ~/models: layout, sources, pinned revisions
  fetch-all.sh  fetch-mlx.sh            the resumable downloads; --check reports what is missing
                                        (fetch-mlx.sh = the MLX lane: ~/models/mlx/<preset>)
  fetch-qwen4.sh  fetch-inkling.sh  fetch-flashnext.sh  fetch-swift.sh  fetch-ornith.sh  fetch-nemochonk.sh
  fetch-dsv41.sh  fetch-glimmer.sh  fetch-hy4.sh  fetch-ling32.sh
  fetch-selfforge.sh                    joshuaswarren/SelfForge-35B: 3 GGUF quants + 2 MLX packs (140 GB)
```

## The other lanes — omarchy-mlx (Apple GPU / Vulkan) and SelfForge-35B

Two engines besides Strata run Qwen4 and the newer MLX models on this machine: **omarchy-mlx**
(the Apple-GPU inference server over Mesa Borealis/Aurora Vulkan, `mlx-omarchy-serve`) and
**llama.cpp** for the GGUF quants. They are separate lanes — Strata can serve neither MLX packs nor
GGUF without its own setup, and the MLX server cannot load GGUF.

### omarchy-mlx — the default local server on Apple Silicon Linux

```sh
./scripts/setup-mlx-server.sh --check     # what is installed / what would change
./scripts/setup-mlx-server.sh             # install omarchy-mlx v0.7.58 + vendored Qwen4 packages + mlx-server
mlx-omarchy-info                          # GPU: Apple M5 Pro, Mesa Borealis, ICD aurora_icd
mlx-omarchy-serve catalog list            # the upstream curated catalog with memory verdicts
mlx-omarchy-serve recommend               # what fits this SoC
mlx-server --presets                      # 81 repo presets: READY/ABSENT under ~/models/mlx, engine support
mlx-server --support qwen4                # model_types the installed mlx-lm implements
mlx-server --params qwen4-35b-a3b-3bit-text  # default serve parameter list (128K) + exact command
./models/fetch-mlx.sh --check             # the MLX download plan (Qwen4, Qwen3.8/3.5, Gemma 4, …)
./models/fetch-mlx.sh --only qwen4        # fetch a group (or an id); resumable, revision-diffed
mlx-omarchy-serve serve mlx-community/Qwen4-35B-A3B-oQ4e-mtp --port 8090   # memory-admission server
mlx-server qwen4-35b-a3b-3bit-text        # 128K default; context menu (128k/256k/512k/1m), --edit, --ctx
```

`mlx-server` defaults to a **128K** serve parameter list (`--context 131072 --prefill-step-size 32
--prompt-cache-size 0 --host 127.0.0.1 --port 8090`, plus `--weights-gib` from the preset/pack) and
serves through omarchy-mlx's admission server. From a terminal it opens a strata-launch-style screen
showing that parameter list: Enter serves the defaults (128K), or choose **change context** (32K/64K/128K/
256K/512K/1M/custom) or **edit all parameters** (context, prefill step, weights, prompt cache, host,
port); `MLX_PICKER=fzf|gum|plain` picks the menu backend. `--ctx 256k|512k|1m` skips the menu, `--edit`
goes straight to the editor, `--params` prints the list and command to edit by hand, and `--no-prompt`
keeps scripts on the defaults.

`apply.sh --hermes-mlx` wires the MLX lane into Hermes with four providers and four aliases — `mlx`
(131072), `mlx-256k` (262144), `mlx-512k` (524288), `mlx-1m` (1048576) — on distinct base_url spellings
(`127.0.0.1`, `localhost`, `mlx.localhost`, `mlx-1m.localhost`), the same shape as the strata quartet.

`setup-mlx-server.sh` pins the upstream release (default `v0.7.58`, `OMARCHY_MLX_VERSION=vX` or
`latest`), installs it under `~/.local/share/mlx-omarchy` with launchers in `~/.local/bin`, then
adds the **vendored Qwen4 model packages** (`qwen4_exp`, `qwen4_moe`) that the release installer
skips — without them Qwen4-35B-A3B (`qwen4_moe`) and SelfForge-35B MLX (`qwen4_exp`) fail with
`Model type qwen4_moe not supported`. It also applies a small idempotent patch to
`mlx_omarchy_serve/__main__.py` that infers `kv_bytes_per_token` from a local pack's `config.json`
(full-attention layers × 2 × KV heads × head_dim × 2 bytes) for packs outside its catalog — without
it omarchy-mlx refuses every `--context` above 4096 for a local Qwen4 directory ("KV-per-token
unknown"). It retires the older `[omarchy]` pacman packages
(`omarchy-mlx`/`omarchy-mlx-vulkan` 0.7.40-5): their private Honeykrisp ICD predates M5/Aurora and
enumerates no GPU on an M5 Pro. `--keep-package` leaves them installed; `--no-vendor` skips the
Qwen4 packages.

`mlx-server` is the MLX counterpart of `strata-serve`: `--list` reads every pack under `~/models`
(MLX + GGUF, state/arch/quant/size/support), `--presets` reads `mlx/model-presets.json` (id, family,
model_type, engine, quant, size, context, state on disk), `--support` asks the installed mlx-lm
which `model_type`s it implements, `--check` does a real GPU matmul and required-type import, and
`--presets`/`--list` never start anything. Serving is `mlx-server <preset|dir|hf-repo>` (through
`mlx_lm server`) or `mlx-omarchy-serve serve <target>` (admission-checked, memory-budgeted; the
module-backend presets `laya-mlx` and `bonsai-2-27b-mlx-2bit` need this path).

**The 62 MLX presets** (`mlx/model-presets.json`, fetched to `~/models/mlx/<id>/`):

| family | presets |
|---|---|
| Qwen4 | Qwen4-35B-A3B — oQ4e/oQ3e/oQ5e/oQ6e/oQ8e+MTP, 3/4/6/8-bit, text-only variants, plus 19 abliterated/uncensored/Heretic/Cyber packs (`--only uncensored`, `--only cyber`) (24–62 GB) |
| Qwen3.8 | Qwen3.8-27B 4/8-bit, bf16, mxfp4, nvfp4, mxfp8; 35B-A3B Distill bf16 + oQ8 (15–72 GB) |
| Qwen3.5 | Qwen3.5-9B/4B/2B/0.8B, 27B-4bit, 35B-A3B 4/8-bit, 122B-A10B 4-bit (0.7–70 GB) |
| Qwen3 | Qwen3-4B-Instruct-2507 4-bit |
| Gemma 4 | E2B/E4B/26B-A4B/31B 4-bit |
| GLM-4.7 | Flash 4/8-bit/bf16/mxfp4, REAP-50 mixed + mxfp4, GLM-4.7 4-bit |
| MiniMax / Kimi | M2.7 4/6-bit, M2.1 4-bit, M2.5 3-bit; K2.5, K2.7-Code 4-bit / DQ3_K_M (huge) |
| LFM2.5 / Ministral 3 | LFM2.5-24B-A2B/8B-A1B/2.6B/1.2B; Ministral 3 14B-Instruct/Reasoning, 8B, 3B |
| Inkling 2 | Mini oQ4e/oQ3e/oQ2.5e+MTP, Small oQ4e (huge) |
| Bonsai / Laya | Ternary-Bonsai-2-27B 2-bit, Laya decisions — module backends of mlx-omarchy-serve |

`fetch-mlx.sh` resolves the current HF head per repo (pinned revision in the preset is the fallback),
skips the `huge` (>100 GB) packs unless you name them (`--only huge`, `--only all,huge`), and is wired
into `fetch-all.sh` as `--only mlx` (plus the default run; `MLX_ONLY=qwen4` narrows it). The GGUF
builds of the same families stay in their own fetch scripts (`fetch-qwen4.sh`, `fetch-inkling.sh`,
`fetch-selfforge.sh`, …) for the Strata / llama.cpp lanes.

Catalog entries without a serve backend in this build are not in the presets: DeepSeek-V4.1-Flash
(`deepseek_v41`), Hy4.1-flash (`hy_v4_flash`), MiniMax-M3.1-Flash (`minimax_m3_vl`) and Gemma-4-12B
(`gemma4_unified`).

### SelfForge-35B on llama.cpp and MLX

`Qwen/Qwen4-35B-A3B` is a 56.4B-total / ~3B-active MoE (`qwen4exp`: 256 experts, 8 per token, 30 of 40 layers
linear-attention, untied 248K vocab). Two engines run it here without Strata, and this repo carries the parts
for both:

```sh
./models/fetch-selfforge.sh --check       # 10 files, 139.9 GB: iq2_xs iq2_s q4_k_m + mlx-3bit mlx-4bit
./models/fetch-selfforge.sh               # resumable, revision-diffed, size-verified

./scripts/setup-mlx-server.sh             # omarchy-mlx engine (Vulkan) + vendored Qwen4 packages + mlx-server
mlx-server --check                        # venv, GPU device, and the model types that must import
mlx-server --presets                      # curated preset list with READY/ABSENT under ~/models
mlx-server --list                         # menu of ~/models: state, arch, mlx-lm support, quant, size
mlx-server --support                      # every model_type THIS mlx-lm implements
mlx-server                                # picker (fzf → gum → number) and serve the pick
mlx-server ~/models/selfforge/selfforge-35b-mlx-3bit --port 8090
```

`mlx-server` is the MLX counterpart of `strata-serve`: it does not take a model list from a README, it asks the
engine. It lists **every** build under `~/models` — the MLX packs and the GGUF quants, one row each — with a
`LANE` column. For an MLX pack it reads `config.json`, resolves `model_type` through mlx-lm's own
`MODEL_REMAPPING`, imports the resulting module and reports `MLX-LM yes|no`. For a GGUF it reads the file's own
metadata block (`general.architecture`, `general.size_label`) and reports the `llama.cpp` lane, which
`mlx_lm.server` cannot load. State (`READY` / `DOWNLOADING` / `PARTIAL` / `ABSENT`) comes from the shard index
and hf's resume markers, plus the quant bits and the size. It refuses to serve a pack whose state or
architecture does not hold up, instead of failing 20 GB into a load:

```
STATE        LANE  NAME                              ARCH         MLX-LM QUANT        SIZE  NOTE
READY        mlx   selfforge/selfforge-35b-mlx-3bit  qwen4_exp    yes    3b        24.7 GB
READY        mlx   selfforge/selfforge-35b-mlx-4bit  qwen4_exp    yes    4b        31.8 GB
READY        gguf  selfforge/selfforge-35b/iq2_s     qwen4exp     n/a    -         23.3 GB  256x23B
READY        gguf  selfforge/selfforge-35b/iq2_xs    qwen4exp     n/a    -         23.1 GB  256x23B
READY        gguf  selfforge/selfforge-35b/q4_k_m    qwen4exp     n/a    -         36.1 GB  256x23B
```

What it reports here (mlx-lm `0.32.3.dev30+g7c8a2a6f1` over mlx `0.32.4.dev…-vulkan`, 126 model packages):

| model of interest | `model_type` | resolved package | loads |
|---|---|---|---|
| SelfForge-35B MLX 3-bit / 4-bit | `qwen4_exp` | `qwen4_exp` | **yes** — imports, and the 2B qwen3_5 pack served a real completion |
| Qwen4 base / llama.cpp quants | `qwen4exp` (GGUF `general.architecture`) | n/a (GGUF lane) | llama.cpp v1.1.1+ only |
| Qwen3.5-2B (cache) | `qwen3_5` | `qwen3_5` | yes — `mlx-server mlx-community/Qwen3.5-2B-MLX-4bit` answered |
| Qwen3.5 MoE | `qwen3_5_moe` | `qwen3_5` (remapped) | yes, via the remap |
| Qwen4 MoE non-pack checkpoints | `qwen4_moe` | `qwen4_moe` | **no** — no module in this build; the published SelfForge MLX packs are `qwen4_exp`, not this |

Two claims worth correcting, both checked against the files rather than the cards: the canonical model card says
the MLX quants "use the qwen4_moe architecture path" (both packs actually declare `qwen4_exp`), and it points at
`mlx-lm` **main** — PyPI's `mlx-lm` 0.32.2 has no `qwen4_exp` and fails with `Model type qwen4_moe not
supported`, which is exactly what this overlay exists to avoid.

Measured here (M5 Pro 48 GB, Linux/asahi, MLX over the Vulkan Borealis ICD — not Metal):

| pack | size | result |
|---|---|---|
| 3-bit | 24.7 GB | loads in ~90 s, answers real requests, **6.7–8.2 tok/s** on 96–115-token answers, coherent code and prose; 39 of 44 GiB resident |
| 4-bit | 31.8 GB | **does not load on this host**: `vkAllocateMemory failed: VK_ERROR_OUT_OF_DEVICE_MEMORY` (31.8 GB of weights against 31.6 GB free) |

So on a 48 GB Apple-Silicon box the 3-bit pack is the one that works, and the 4-bit needs the macOS GPU wired
limit raised (`sudo sysctl iogpu.wired_limit_mb=34000`) with nothing else on the GPU — on a 32/36 GB Mac it is out
of reach entirely. `mlx-server` now prints that fit warning (pack size vs free memory) before the load instead of
letting it die with a Vulkan OOM 20 GB in. Decode on the Vulkan path is the MoE gather, not bandwidth: 3.5 bpw ×
~1.5 GB of active weights per token against 273 GB/s allows ~180 tok/s, and the author's 14–20 tok/s is an M1
Ultra on Metal — the lane a Mac gets.

| lane | needs | fits |
|---|---|---|
| GGUF `IQ2_XS` 23.1 GB / `IQ2_S` 23.3 GB | llama.cpp that knows `LLM_ARCH_QWEN4EXP` (v1.1.1+) | 36 GB Mac / 24 GB card |
| GGUF `Q4_K_M` 36.1 GB | same | ~48 GB, tight |
| MLX 3-bit 24.7 GB | mlx-lm **git main** (PyPI's release has no `qwen4_exp`) | 36 GB Mac |
| MLX 4-bit 31.8 GB | same | 48 GB+ |

The MLX lane is the omarchy-mlx engine installed by `setup-mlx-server.sh`: the upstream release under
`~/.local/share/mlx-omarchy` (its `mlx` is the Apple-GPU Vulkan build; the system `vulkan-aurora` ICD is
used, no private ICD is installed), plus the vendored `qwen4_exp`/`qwen4_moe` modules the release
installer skips. Older notes below measured an overlay build on the packaged `omarchy-mac-ml` venv; the
Qwen4 result is what the vendored packages now give every install (`qwen4_moe` -> `qwen4_exp`).

Both lanes keep the same layout contract as every other family here: a folder per build, shared files once in
`<family>/<build>/shared/`, nothing renamed (the loader names are symlinks), and `--check` before anything is
fetched.

Note for downloads: the Xet transfer path measures 5.8 MB/s on this host against 44.9 MB/s for plain HTTP, so
`fetch-selfforge.sh` sets `HF_HUB_DISABLE_XET=1` unless `HF_HUB_XET=1` is given. An `HF_TOKEN` from `~/.bashrc`
is used when present (~43 MB/s sustained, shared across the parallel fetches).

The `.strata` trees carry one generation per tier (Compact 15.3 GB, Balanced 24.9 GB, Ultra 28.1 GB — the `-v3`
packs setup pins). Earlier bytes are archives under `v2/<tier>/`, never parked as `*.v2-old` beside the pack: the
engine reads that as a crashed update and restores it over the current pack on the next serve.

## Applying

```sh
./scripts/apply.sh --dry-run     # show what would change
./scripts/apply.sh               # presets + model configs + strata-serve (~/bin) + the download scripts (~/models)
./scripts/apply.sh --hermes      # also write all four providers, all four aliases and the served default into all 19 homes
```

Manual equivalent:

```sh
cp strata/launch-presets/*.json  ~/.config/strata/launch-presets/
cp strata/model-configs/*.json   ~/.local/share/strata/install/
cp scripts/strata-serve          ~/bin/
strata launch --preset "qwen4-35b-a3b-gsq-rco-iq2_s 128K" --no-tui
```

## Adding a model to the menu — the five steps

Any new build follows this path; nothing in the engine downloads a model by itself.

```sh
# 1. fetch the files into ~/models/<family>/<build>/ beside a shared/ folder
#    (layout and pinned revisions: models/DOWNLOAD-COMMANDS.md)
./models/fetch-flashnext.sh                    # or fetch-swift.sh / fetch-ornith.sh / fetch-nemochonk.sh
#    / fetch-dsv41.sh / fetch-glimmer.sh / fetch-hy4.sh / fetch-ling32.sh
#    or fetch-all.sh --only flashnext|swift|ornith|nemochonk|qwen4|strata|inkling|dsv41|glimmer|hy4|ling

# 2. write its run config AND its launch preset — this is `strata install`: it checks every shard by
#    SHA-256, cuts the pack, writes ~/.local/share/strata/install/strata-<family>-<model>.json and
#    ~/.config/strata/launch-presets/<family>-<model>-128k.json
strata-serve --setup-only ud-iq1_m
strata-serve --setup-only ud-iq1_m-256k        # the -256k suffix writes the 256K preset too

# 3. copy the presets into the repo — apply.sh installs from here, and apply.sh --hermes derives the
#    Hermes model ids from these files (family + "-" + model, lower-cased)
cp -p ~/.config/strata/launch-presets/unsloth-ud-iq1_m-*.json strata/launch-presets/

# 4. add one row per build to ENTRIES in scripts/strata-serve
#    "<family>|<model>|<gguf|strata>|<folder under ~/models>|<file that must exist>||<label> <size> GB"

# 5. push it everywhere, then check
./scripts/apply.sh --hermes                    # presets + wrapper + download scripts + both provider rows
strata-serve --list                            # the new rows: READY, cfg:yes
strata-serve --presets                         # its 128K/256K presets: ok
git add -A && git commit -m 'models: add <build> to the served set'
```

A row reads `ABSENT` when its files are missing, `DOWNLOADING` when the folder exists without the file, `PARTIAL`
for a truncated file. None of those blocks `apply.sh` — the id appears in the menu as soon as its preset exists.

## Serving any model in `~/models` from a menu

`~/bin/strata-serve` (kept here as `scripts/strata-serve`) is the non-TUI counterpart of `strata launch`: it lists
the builds in `~/models` and, for the one picked, writes that model's run config and starts `strata serve --profile`.
Rows 01-86 are the builds at 128K, 87-169 the same builds at 256K, 170-242 at 512K, 243-310 at 1M; hy4-flash
rows stop at 128K, ling-3.2-air, inkling-2-mini and ornith-1.5-35b-a3b rows stop at 256K, and
Qwen3.8-Flash-Next and Swift 1.5 rows stop at 512K, per the engine's context tables. What each row is made of:
[docs/setups.md](docs/setups.md).

```sh
strata-serve                       # picker (fzf, then gum, then numbers) -> run config -> strata serve
strata-serve --list                # STATE (ready / downloading / partial / absent), quant + size, config written?
strata-serve gsq-rco-iq2_s --port 8080
strata-serve -n balanced           # print the install + serve commands for one model, run neither
strata-serve --setup-only 06       # write that row's run config (+ preset) and stop
strata-serve --verify [model...]   # each downloaded model: start, wait for /health, stop, next
strata-serve --tune [model...]     # strata tune auto at 128K; keep a new preset only on a decode speed-up
strata-serve --context 262144      # --context --kv --vision --mtp rebuild the run config
```

What it holds to, beyond the launcher's defaults:

- **128K floor.** every install carries `--context`, 131072 by default; a smaller ask is refused, a bigger one is
  written (`--context 262144` or `524288`).
- **Complete weights only.** a row is READY when the file the plan fetches is present, within 3 % of its size, and
  no `.incomplete`/`.part` is left beside it. Otherwise the run is refused before setup sees it — a truncated copy
  surfaces much later as `unsupported or truncated tensor`, after 27 GB of splitting.
- **No pictures.** installs use `--vision no`; a config that still has vision on is rewritten once.
- **Nothing to answer on start.** the serve is exec'd with stdin on `/dev/null`.
- **It never turns a serve into a download.** `--gguf-dir` reads the files in place; weights come only from
  `models/fetch-*.sh`.

The first serve of a model cuts its prepared files once — the trunk view and the pack under the data folder
(`~/models/packs/<family>-<model>`, 27 GB for `UD-Q4_K_XL`, ~1.5 GB for an Unsloth 1-bit build) — and later serves
only read the run config.

## Using it from Hermes

The alias names the endpoint only: Hermes has no config key for sampling on a custom provider, so sampling stays
server-side, in the run config.

```yaml
providers:
  strata:                       # 128K
    name: strata
    base_url: http://127.0.0.1:8080/v1
    key_env: STRATA_API_KEY
    api_mode: chat_completions
    context_length: 131072
    discover_models: false
    models:                     # exactly the ids /v1/models reports
      qwen4-35b-a3b-gsq-rco-iq2_s: {context_length: 131072}
      qwen3.8-flash-next-unsloth-ud-iq1_m: {context_length: 131072}
  strata-256k:                  # the SAME ids at 262144, base_url spelled localhost
    base_url: http://localhost:8080/v1
    context_length: 262144
  strata-512k:                  # the SAME ids at 524288, base_url spelled strata.localhost
    base_url: http://strata.localhost:8080/v1
    context_length: 524288
  strata-1m:                    # the SAME ids at 1048576, base_url spelled strata-1m.localhost
    base_url: http://strata-1m.localhost:8080/v1
    context_length: 1048576

model:
  aliases:                      # four route aliases, not a per-build copy of the menu
    strata:
      model: qwen4-35b-a3b-ukisai-gsq-rco-iq3_s   # whatever the server serves
      provider: custom
      base_url: http://127.0.0.1:8080/v1
      key_env: STRATA_API_KEY
      context_window: 131072    # 262144 on the strata-256k alias, 524288 on the strata-512k alias, 1048576 on the strata-1m alias
```

- **The `base_url` values must differ by spelling.** `/model` groups `providers:` rows by
  `(base_url, credential, api_mode, extra_headers)` and keeps only the first of a group, so two identical spellings
  make `strata-256k`/`strata-512k`/`strata-1m` disappear from the picker. `apply.sh --hermes` writes the four spellings
  (`127.0.0.1`, `localhost`, `strata.localhost`, `strata-1m.localhost` — all reach the same `:8080`) into every home.
- **Four aliases, not one per build.** Per-model aliases restated the provider menu and implied a choice the server
  never has — it serves one model at a time.
- **`context_window` must match the running preset** (`/v1/models` → `max_model_len`). An alias claiming more lets
  a conversation run past the window; the oldest turns are dropped and the model starts looping.

Compaction follows the model you pick — the defaults point at one fixed model, which is wrong on a one-at-a-time
server:

| key | wrong shape | what `apply.sh` writes |
| --- | --- | --- |
| `compression.threshold_tokens` | absolute cap, e.g. 98304 — compacts 256K at 37.5 % of its window | unset; `threshold: 0.75` scales with the window (98304 at 131072, 196608 at 262144, 393216 at 524288) |
| `auxiliary.*` | pinned to one build id — every side call 404s while another build is served | `provider: auto`, no `model`: side calls run on the selected model |
| `delegation.model` / `.provider` | pinned to a build id | empty: a child inherits the parent's route |

Add it to a profile with:

```sh
hermes -p <profile> config set model.aliases.strata.model qwen4-35b-a3b-ukisai-gsq-rco-iq3_s --force
hermes -p <profile> -m strata
```

`./scripts/apply.sh --hermes` does that for every home and then verifies that each home's `model.default` is the id
the server is serving. `hermes/README.md` has the full explanation of the preset shape.

## Notes

- The run configs' absolute paths point at this machine's tree (`/home/asimov/models/...`); adjust them elsewhere.
  `strata models explain` prints what the launcher looks for.
- Thinking is on and `max_tokens` counts it: below ~1024 tokens the reply is all reasoning and no answer.
- The tuning preset under `strata/tuning-presets/` is a record; the launch preset is what supplies `--spec 3`.
  `strata-serve --tune [model...]` runs the 128K sweep per tunable row and only keeps a preset when decode rose.
- `--spec 3` changes draft behaviour, so answers can differ slightly from `--spec 8`; that trade was accepted for
  the speed gain.

## Documentation map

| File | What it answers |
|---|---|
| this README | what the repo is, the setups, layout, quick start, applying, adding a model, the menu, the Hermes side |
| `docs/getting-models.md` | the manual route: layout contract, `hf` commands per family, verification, resume/repair, troubleshooting |
| `docs/scripts.md` | every flag, env var and exit code of `apply.sh`, `strata-serve` and the four fetch scripts |
| `models/DOWNLOAD-COMMANDS.md` | the pinned revision and exact `hf` command for every file in `~/models` |
| `hermes/README.md` | what a Hermes model preset is, the four providers, why they differ by `base_url` spelling |
| `docs/why.md` | what this setup does, why Strata, why the configs are worth recording, what is gained and what is not |
| `docs/quants.md` | every build we fetch: size, what the quant is, and when to pick it (plus the non-weight files) |
| `docs/setups.md` | every model family: what each is for, what the quant/tier names mean, and which builds ship at which contexts |
| `docs/benchmarks.md` | measured decode/prefill per build, the tuning levers with what each bought, and `scripts/bench.sh` |
| `docs/loop-guards.md` | the anti-repetition sampling block and loop guards, and the measurements behind them |
| `scripts/strata-serve` header | every flag and env knob of the picker/service wrapper |
| `scripts/apply.sh` header | what each mode installs, and which homes `--hermes` writes |

## License

MIT — see [LICENSE](LICENSE). The models, quants and engine images downloaded by these scripts carry their own
licenses (Qwen Community License 1.0 for the Qwen builds; check each repository before redistributing).
