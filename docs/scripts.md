# Scripts — usage reference

Every script here is installed by `./scripts/apply.sh`; the repo copy is the source of truth and the installed
copy must stay byte-identical (`apply.sh` copies, it does not generate). Headers in each script repeat the short
form of what is below.

| Script | Installed to | One line |
|---|---|---|
| `scripts/apply.sh` | run from the repo | puts presets, run configs, the wrapper and the fetch scripts where the engine and Hermes look |
| `scripts/strata-serve` | `~/bin/strata-serve` | lists the builds in `~/models`, writes a run config, serves it |
| `scripts/polystrata-serve` + `scripts/polystrata_serve.py` | `~/bin/` | lists PolyStrata's supported catalog, reuses local GGUFs, and prepares or starts a selected model |
| `models/fetch-all.sh` | `~/models/fetch-all.sh` | resumable download/update of the whole set, revision-diffed |
| `models/fetch-mlx.sh` | `~/models/fetch-mlx.sh` | the omarchy-mlx (Apple GPU / Vulkan) lane: 81 curated MLX presets into `~/models/mlx/` |
| `models/fetch-qwen4.sh` | `~/models/fetch-qwen4.sh` | Qwen4-35B-A3B quants + the `.strata` tiers, pinned revisions |
| `models/fetch-inkling.sh` | `~/models/fetch-inkling.sh` | Inkling-2-Mini builds, pinned revisions |
| `models/fetch-flashnext.sh` | `~/models/fetch-flashnext.sh` | Qwen3.8-Flash-Next UD-IQ1_M + UD-Q2_0, one shared n-gram table |
| `models/fetch-swift.sh` | `~/models/fetch-swift.sh` | Swift 1.5 builds: IQ2_XS, IQ3_XXS, IQ3_S (two shards each), shared mmproj |
| `models/fetch-ornith.sh` | `~/models/fetch-ornith.sh` | Ornith-1.5-35B-A3B: Q4_K_M, Q5_K_M, Q6_K, Q8_0, shared mmproj |
| `models/fetch-nemochonk.sh` | `~/models/fetch-nemochonk.sh` | Mistral 5 Nano NemoChonk-Nano-95B-A7B: Ultra, Compact, shared DMTP5 + Vision shards + tokenizer |
| `scripts/bench.sh` | run from the repo | measures a running server: decode tok/s, prefill, `--row` for `docs/benchmarks.md` |

---

## apply.sh

```sh
./scripts/apply.sh            # presets + model configs + wrapper + fetch scripts
./scripts/apply.sh --hermes   # ... and all four providers, all four aliases, the served default, in every home
./scripts/apply.sh --dry-run  # print what would be written, write nothing
./scripts/apply.sh --verify   # read every home back: do all four provider rows match the presets/engine?
```

| Flag | Effect |
|---|---|
| `--dry-run`, `-n` | report only |
| `--hermes` | also write `providers.strata` / `providers.strata-256k` / `providers.strata-512k` / `providers.strata-1m`, the four route aliases and `model.default` into the default home and the 18 profiles listed in `PROFILES` |
| `--verify` | change nothing; read `providers.strata`, `providers.strata-256k`, `providers.strata-512k` and `providers.strata-1m` back from every home and fail (exit 1, naming the missing/unexpected id) unless all four carry exactly the ids `served_ids` returns: the preset ids minus the builds the installed engine's `gsq_hidden` refuses on this host |

What it writes, and from where:

| Source | Target |
|---|---|
| `strata/launch-presets/*.json` | `~/.config/strata/launch-presets/` |
| `strata/model-configs/*.json` | `~/.local/share/strata/install/` |
| `strata/tuning-presets/*.json` | `~/.config/strata/presets/<32-hex id>.json` (validated `strata.preset/1`) |
| `scripts/strata-serve`, `scripts/polystrata-serve`, `scripts/polystrata_serve.py` | `~/bin/` |
| `models/DOWNLOAD-COMMANDS.md`, `fetch-all.sh`, `fetch-mlx.sh`, `fetch-qwen4.sh`, `fetch-inkling.sh`, `fetch-flashnext.sh`, `fetch-swift.sh`, `fetch-ornith.sh`, `fetch-nemochonk.sh`, `fetch-dsv41.sh`, `fetch-glimmer.sh`, `fetch-hy4.sh`, `fetch-ling32.sh` | `~/models/` |
| `mlx/model-presets.json` | `~/models/mlx-presets.json` (also installed to `~/.local/share/mlx-server/model-presets.json` by `setup-mlx-server.sh`) |

Behaviour worth knowing: every replaced file keeps a `.bak-<timestamp>` beside it and the script prunes its own
older backups; it re-seals the Qwen4 anti-repetition block into every Qwen4 run config it finds (see
`docs/loop-guards.md`); with `--hermes` it re-reads `/v1/models` and warns when a home's `model.default` is not the
id the server is serving (offline: the repo default is used and the top-level default is left untouched). It does
not start, stop or download anything.

---

## polystrata-serve

```sh
polystrata-serve --list --json
polystrata-serve --installed --json
polystrata-serve --family FAMILY --json
polystrata-serve --family FAMILY --model SIZE --context N --dry-run --json
polystrata-serve --family FAMILY --model MODEL --context N --install --json
polystrata-serve --family FAMILY --model MODEL --context N --serve
```

`POLYSTRATA_SOURCE_DIR` must point to a checkout of `https://github.com/simplexai-labs/PolyStrata`; its
`terminal/setup.py` is the source of the supported family/model/context catalog. `POLYSTRATA_INSTALL_DIR`
(default `~/.local/share/polystrata/current`), `STRATA_INSTALL_DIR`, and `MODELS_DIR` locate the existing run
configs and GGUFs. `--custom-gguf FILE_OR_FOLDER` reuses an existing model without downloading it. If no unique
local GGUF matches, installation/serve requires `--custom-gguf` or an explicit `--allow-download`.

The selection JSON includes the family, model, context options, default presets, local files, and the exact
`setup.sh` commands. `--dry-run` prints those commands and changes nothing. `--install` adds `--no-start`;
`--serve` is the explicit server-starting action. Existing Strata run configs are shown as `strata-only`; they
are not silently treated as PolyStrata installations.

---

## strata-serve

```sh
strata-serve [<model>] [flags] [-- <serve flags>]
```

`<model>` is a row number from `--list`, a name (`iq3_s`, `ud-q2_0`, `balanced`, `qwen4-35b-a3b-ud-q4_k_m`) or an
entry with `-256k` / `-512k` / `--context 262144` / `--context 524288`. With no model it opens the picker (fzf, then gum, then numbers).

### Modes

| Flag | What it does |
|---|---|
| `-l`, `--list` | every model at 128K, 256K and 512K with its state, quant/size, GGUF vs `.strata`, whether a run config exists, and its folder |
| `--presets` | per row: is its 128K/256K/512K launch preset there, current (`ok`), `ok-pending-config` (preset checked and right, run config not written yet), `missing`, `stale:<ctx>` or `wrong-model`; exits 1 when any row is red |
| `--print-config <model>` | print the run config path and exit |
| `--setup-only <model>` | run `strata install` for that row (verifies shards, cuts the pack) and **write the launch preset**, then stop — no server |
| `-n`, `--dry-run` | print the `strata install` and `strata serve` commands, run neither |
| `--refresh [model]` | rebuild the default run config from the files on disk, then serve |
| `--verify [model...]` | for each downloaded model, in turn: start, wait for `/health`, stop, next |
| `--tune [model...]` | `strata tune auto` at 128K per tunable row; a new preset is kept only when decode tok/s rose |

### Flags that belong to the run config (rebuild it)

| Flag | Values |
|---|---|
| `--context N` | 131072 (default and floor) … up to what the build supports; a smaller ask is refused |
| `--kv F` | `int8`, `q4_0`, `k8v4`, `fp16`, `fp8`, `k8v8` |
| `--vision W` | `off`, `on`, `gpu`, `cpu` |
| `--mtp W` | `on`, `off`, `auto` |
| `--loop on\|off` | the `.strata` builds carry their own PLE table |

### Flags passed through to `strata serve`

`--host`, `--port`, `--parallel`, `--batch-groups`, `--max-queue`, `--queue-timeout`, `--ready-file`,
`--shutdown-timeout`, `--engine`, `--output`, and anything after `--` verbatim.

### Settings (environment)

| Variable | Default | Meaning |
|---|---|---|
| `STRATA_MODELS_ROOT` | `~/models` | where the downloaded models live |
| `STRATA_DATA_DIR` | the models root | engine data folder (packs, prepared files) |
| `STRATA_INSTALL_DIR` | `~/.local/share/strata/install` | where run configs live |
| `STRATA_PRESET_DIR` | `~/.config/strata/launch-presets` | where launch presets are written |
| `STRATA_SERVE_PICKER` | `auto` | `auto` \| `fzf` \| `gum` \| `plain` |
| `STRATA_SETUPS_DIR` | this repo | checkout that receives new tuned presets |
| `STRATA_TUNE_MODE` | `quick` | `quick` \| `thorough` |
| `STRATA_TUNE_TIME` | — | minutes per model (`strata tune auto --time`) |
| `STRATA_TUNE_GOAL` | `speed` | `speed` \| `room` \| `room:<MiB>` |
| `STRATA_TUNE_EXTRA` | — | extra words for `strata tune auto` |

### Row states

| State | Meaning | Runnable |
|---|---|---|
| `READY` | the row's file is present, within 3 % of the plan's size, no `.incomplete`/`.part` beside it | yes |
| `READY v2` | the earlier generation of a replaced tier (Compact/Balanced); setup offers an in-place update | yes |
| `PARTIAL` | the file is there but truncated | no |
| `DOWNLOADING` | the folder exists, the file does not (or a resume marker is live) | no |
| `ABSENT` | no folder at all | no |
| `HIDDEN` | the weights are here, but the installed engine's own table refuses the build on this card (`gsq_hidden`: on NVIDIA the two `Q2_K_XL` builds are Intel-Arc-only for now); the row stays visible with the engine's reason under the list, the picker leaves it out, and `strata-serve <row>` refuses with that sentence | no |

Exit codes: `0` served/printed, `1` refused (missing or partial weights, port already serving another model),
`2` bad usage, `9` malformed `ENTRIES` row.

---

## fetch-all.sh

```sh
./fetch-all.sh                 # everything missing or outdated, resumable
./fetch-all.sh --check         # what WOULD be downloaded, fetch nothing
./fetch-all.sh --force         # re-download every file even if unchanged
./fetch-all.sh --only qwen4    # or: strata | inkling | flashnext | swift | ornith | nemochonk | dsv41 | glimmer | hy4 | ling
```

| Env | Effect |
|---|---|
| `MODELS_DIR` | models root (default `~/models`) |
| `FLASH_QUANTS` | narrow the Flash-Next part, e.g. `FLASH_QUANTS=UD-Q2_0` |
| `SWIFT_QUANTS` | narrow Swift 1.5, e.g. `SWIFT_QUANTS=IQ3_S` |
| `ORNITH_QUANTS` | narrow Ornith-1.5-35B-A3B, e.g. `ORNITH_QUANTS=Q8_0` |
| `NEMOCHONK_QUANTS` | narrow NemoChonk-Nano-95B-A7B, e.g. `NEMOCHONK_QUANTS=Compact` (default: all 9 builds) |
| `DSV41_QUANTS` | narrow DeepSeek V4.1 Flash, e.g. `DSV41_QUANTS=IQ1_S` (default `IQ1_S IQ1_M IQ2_XXS`) |
| `GLIMMER_QUANTS` | narrow Muse-Glimmer 1.5 30B, e.g. `GLIMMER_QUANTS=IQ2_XS` (default: all 23 builds) |
| `HY4_QUANTS` | narrow Hy4-Flash, e.g. `HY4_QUANTS=SQ-96` (default `SQ-64 SQ-96 SQ-128`) |
| `LING_QUANTS` | narrow Ling-3.2-Air, e.g. `LING_QUANTS=SQ-96` |

The only script that keeps state: it asks the HF API for each repo's current revision, compares it with
`~/models/.revisions`, and re-fetches only files whose contents changed. Files are stored at their repo-relative
path with the loader's name as a symlink beside it, so `hf` can resume an interrupted file and never re-download a
complete one. Nothing is deleted. Flash-Next's shard 3 (the n-gram table) is stored once in
`…/qwen3.8-flash-next-unsloth/shared/` and linked into both builds, recorded in `shared/.table-oids`.

Exit codes: `0` everything present and size-verified, `1` at least one download or verification failed (re-run to
resume), `2` bad usage.

---

## fetch-qwen4.sh

Qwen4-35B-A3B in one shot, at the revisions `setup.py` pins: unsloth UD quants, ISTA GSQ-RCO, the abliterated and
Swift re-quants, the shared tokenizer/PLE tables, and the three `.strata` tiers (Compact, Balanced, Ultra).
`set -e`, no flags; safe to re-run (complete files are skipped). Layout `~/models/qwen4/qwen4-35b-a3b/<quant>/`
and `…-strata/<tier>/`.

## fetch-inkling.sh

Inkling-2-Mini: SQ-20 / SQ-15 / SQ-10, GSQ-RCO-IQ3_S, UD-Q4_K_XL, plus the shared tokenizer/config and the 552 MB
DFlash2 drafter. `set -e`, no flags, layout `~/models/inkling/inkling-2-mini/<build>/`.

## fetch-flashnext.sh

Qwen3.8-Flash-Next, Unsloth's UD-IQ1_M and UD-Q2_0 only (three shards each, shard 3 shared once).
`./fetch-flashnext.sh --check` prints the plan; `FLASH_QUANTS=UD-Q2_0` narrows it; `MODELS_DIR` moves the root.
Layout `~/models/flashnext/qwen3.8-flash-next-unsloth/<build>/`.

## fetch-swift.sh

Swift 1.5 (Qwen3.8-Flash-Next fine-tune), the three sizes `setup.py` offers: IQ2_XS, IQ3_XXS, IQ3_S — two shards
each plus the shared `mmproj-Swift-Qwen3.8-Flash-Next-BF16.gguf`. `set -e`, no flags, layout
`~/models/flashnext/swift-1.5/<build>/` + `shared/`.

## fetch-ornith.sh

Ornith-1.5-35B-A3B: Q4_K_M, Q5_K_M, Q6_K, Q8_0 — one GGUF per size plus the shared
`mmproj-Ornith-1.5-35B-BF16.gguf`. `set -e`, no flags, layout `~/models/ornith/ornith-1.5-35b-a3b/<build>/` + `shared/`.

## fetch-nemochonk.sh

Mistral 5 Nano NemoChonk-Nano-95B-A7B: 9 builds — two Strata packs (Ultra, Compact), two Kujirachan
CHiPS-Abliterated packs (downloaded under Kujirachan's file names, renamed to the engine's
`NemoChonk-Nano-95B-A7B-CHiPS-Abliterated-<build>.strata`) and five ISTA-DASLab GSQ-RCO GGUFs
(IQ2_XXS..IQ3_S). One `.strata` pack or GGUF per build plus the shared `NemoChonk-Nano-95B-A7B-DMTP5.strata`,
`NemoChonk-Nano-95B-A7B-Vision.strata` and `tokenizer/` (linked into each build folder). Three pinned revs:
Strata `d3b31049…`, Kujirachan CHiPS `4df19563…`, ISTA GSQ-RCO `113bcf61…`. `set -e`, no flags, layout
`~/models/nemochonk/nemochonk-nano-95b-a7b/<build>/` + `shared/`.

## fetch-dsv41.sh

DeepSeek-V4.1-Flash-1214 GSQ-RCO: IQ1_S, IQ1_M, IQ2_XXS — 5 shards each, 103.8/121.0/138.8 GB, in one flat
`~/models/deepseek41` folder together with the Engram IQ4_NL table, the dspark MXFP4 drafter and the Q8_0 mmproj
(the engine reads all three by filename from the family root). `set -e`, no flags, `DSV41_QUANTS` narrows the quants.

## fetch-glimmer.sh

Meta Muse-Glimmer 1.5 30B: 23 GGUFs from five repos (`ISTA-DASLab/Muse-Glimmer-1.5-30B-GSQ-RCO-GGUF`,
`unsloth/Muse-Glimmer-1.5-30B-GGUF`, `meta-models/Muse-Glimmer-1.5-30B-GGUF`,
`Kujirachan/Muse-Glimmer-1.5-30B-GSQ-RCO-CHiPS-Abliterated-GGUF`,
`Kujirachan/Muse-Glimmer-1.5-30B-CHiPS-Abliterated-GGUF`, each at its pinned revision) into one
flat `~/models/glimmer`, plus the Q4_K/INT4 dflash drafters and the Q8_0/BF16/INT4 mmprojs; the 11 Kujirachan
CHiPS GGUFs read the same shared sidecars. `set -e`, no flags,
`GLIMMER_QUANTS` narrows the builds.

## fetch-hy4.sh

Tencent Hy4-Flash: SQ-64, SQ-96, SQ-128 `.strata` packs + `Hy4-Flash-Engram-Q8.strata` (63.0 GiB) and
`Hy4-Flash-Vision.strata` (0.89 GiB), flat `~/models/hy4-flash`, repo `strata-engine/Hy4-Flash-Strata`. `set -e`,
no flags, `HY4_QUANTS` narrows the packs.

## fetch-ling32.sh

inclusionAI Ling-3.2-Air: the `Ling-3.2-Air-SQ-96.strata` pack (80.9 GiB) + `Ling-3.2-Air-Vision.strata` (0.81 GiB)
+ `Ling-3.2-Air-MTP.strata` (0.92 GiB), flat `~/models/ling-3.2-air`, repo `strata-engine/Ling-3.2-Air-Strata`.
The sidecars download; as of 2026-12-23 the SQ-96 pack answers 404 at the published repo, so this script exits 1 on
that file until upstream uploads it.

## fetch-selfforge.sh

`joshuaswarren/SelfForge-35B` (gen-3.2, a Qwen4-35B-A3B fine-tune) into
`~/models/selfforge/selfforge-35b/<iq2_xs|iq2_s|q4_k_m>/` + `shared/` and the two self-contained MLX packs
`~/models/selfforge/selfforge-35b-mlx-{3bit,4bit}/` — 10 files, 139.9 GB.

| flag / env | effect |
|---|---|
| `--check` | print the queue and the total size at the resolved revisions, fetch nothing |
| `--force` | re-download every file even if unchanged (`--force-download` to hf) |
| `--only gguf\|mlx` | the three GGUF quants + shared, or just the two MLX packs |
| `--only iq2_xs\|iq2_s\|q4_k_m\|mlx-3bit\|mlx-4bit` | one build |
| `FETCH_JOBS` (default 4) | downloads in flight; the HF ceiling here is ~43 MB/s total, so more streams do not help |
| `HF_HUB_XET=1` | use the Xet transfer path (5.8 MB/s measured vs 44.9 for plain HTTP, which is the default here) |
| `MODELS_DIR` | move the root off `~/models` |
| `HF_TOKEN` | read from `~/.bashrc` when unset (authenticated pulls; anonymous ones are throttled harder) |

Exit 0 only when every file matches the size at the revision it was resolved to and every link resolves;
otherwise it lists the failures and exits 1, and a re-run resumes from the bytes already on disk.

## fetch-mlx.sh

The MLX (safetensors) lane for the omarchy-mlx / Apple-GPU-Vulkan engine: downloads the curated presets
from `mlx/model-presets.json` into `~/models/mlx/<id>/` — one folder per preset, files at their
repo-relative names. 81 presets as of 2026-12-25: **Qwen4-35B-A3B** (oQ4e/oQ3e/oQ5e/oQ6e/oQ8e+MTP,
3/4/6/8-bit and text-only variants, plus 19 abliterated/uncensored/cyber packs: huihui-ai abliterated
oQ3e/oQ6e/oQ8e+MTP, Heretic v2, Uncensored v2, abuarchive mixed 4/2-bit, Shiftedx AEON4 LIBERATED,
AtomicChat AD-Uncensored 4/8-bit, sergiogmn Cyber 4/6/8-bit, Birdlex CyberSec-Agent, CreeJee
Heretic-Cyber 4-bit and oQ3e/oQ5e/oQ6e/oQ8e+MTP), **Qwen3.8** (27B 4/8-bit, bf16, mxfp4, nvfp4, mxfp8; 35B-A3B
Distill bf16 + oQ8), **Qwen3.5** (0.8B–122B), **Qwen3-4B-Instruct-2507**, **Gemma 4**
(E2B/E4B/26B-A4B/31B), **GLM-4.7** (Flash 4/8-bit/bf16/mxfp4, REAP-50, GLM-4.7 4-bit), **MiniMax**
(M2.7/M2.1/M2.5), **Kimi** (K2.5, K2.7-Code), **LFM2.5**, **Ministral 3**, **Inkling 2**, **Bonsai**
and **Laya**. Strata and llama.cpp cannot load these; the GGUF builds of the same families stay in
`fetch-qwen4.sh` / `fetch-inkling.sh` / … .

| flag / env | effect |
|---|---|
| `--check` | print the plan + total size at the resolved revisions, fetch nothing |
| `--force` | re-download every file even if unchanged (`--force-download` to hf) |
| `--only all\|<group>[,<group\|id>…]` | narrow by group (`qwen4`, `uncensored`, `cyber`, `qwen3.8`, `qwen3.5`, `gemma4`, `glm4.7`, `minimax`, `kimi`, `lfm2.5`, `ministral3`, `inkling2`, `small`, `recent`, `popular`, `huge`) or by preset id; `all` (default) skips the `huge` (>100 GB) packs — `--only huge` or `--only all,huge` includes them |
| `FETCH_JOBS` (default 4) | downloads in flight |
| `MLX_PRESETS` | explicit preset list (default: `~/models/mlx-presets.json`, repo `mlx/model-presets.json`, `~/.local/share/mlx-server/model-presets.json`) |
| `MODELS_DIR` | move the root off `~/models` |
| `HF_TOKEN` | read from `~/.bashrc` when unset |
| `HF_HUB_XET=1` | use the Xet transfer path (plain HTTP is the default here) |

The HF head of each repo is resolved per run against `~/models/.revisions-mlx`; the revision pinned in
the preset is the fallback when the API is unreachable. Exit 0 only when every file matches the size
at the resolved revision.

`models/fetch-all.sh` carries it as `--only mlx` (and in the default run); `MLX_ONLY=qwen4|small|huge|<id>`
narrows it from there.

## setup-mlx-server.sh

Installs the **omarchy-mlx** inference engine (upstream `joshuaswarren/omarchy-mlx`: MLX on the Apple
GPU via Mesa Borealis/Aurora Vulkan) and the `mlx-server` picker on an Apple-Silicon Omarchy host.

What lands where:

- `~/.local/share/mlx-omarchy/venv` — the runtime (`mlx` + `mlx_lm` 0.31.3 + `mlx_omarchy_serve`)
- `~/.local/bin/{mlx-omarchy,mlx-omarchy-serve,omarchy-mlx-serve,mlx-omarchy-info,mlx-omarchy-chat,mlx-omarchy-demo,mlx-omarchy-parakeet}`
  — the upstream release launchers; `mlx-omarchy-serve serve <target>` is the memory-admission-checked
  OpenAI-compatible server (with `recommend`, `plan`, `pull`, `catalog`, `reserve`)
- `~/.local/share/mlx-omarchy/scripts/vendor/mlx_lm_qwen4_exp/models/{qwen4_exp,qwen4_moe}` — the
  vendored Qwen4 model packages the release installer skips; without them Qwen4-35B-A3B (`qwen4_moe`)
  and SelfForge-35B MLX (`qwen4_exp`) fail with `Model type qwen4_moe not supported`
- `~/.local/share/mlx-omarchy/mlx_omarchy_serve/__main__.py` — patched in place (marker
  `# mlx-setup-kv-facts`) to infer `kv_bytes_per_token` from a local pack's `config.json`
  (full-attention layers, fp16 K+V) so off-catalog local directories such as Qwen4-35B can be
  admitted above 4096 context; without the patch omarchy-mlx refuses any `--context > 4096`
  with "KV-per-token unknown"
- `~/.local/bin/mlx-server` (+ `~/bin/mlx-server`) — the shim for `scripts/mlx_server.py`, pinned to
  the omarchy-mlx venv, default port 8090, `MLX_SERVER_PRESETS` at the installed preset list
- `~/.local/share/mlx-server/{mlx_server.py,model-presets.json}` — the picker logic + curated presets

The `[omarchy]` pacman packages `omarchy-mlx` / `omarchy-mlx-vulkan` (0.7.40-5) are retired when
present: their private Honeykrisp ICD predates M5/Aurora and enumerates no GPU on an M5 Pro. No ICD
override is written; omarchy-mlx picks the system `vulkan-aurora` / `aurora_icd.aarch64.json`.

| flag / env | effect |
|---|---|
| `--check` | report installed release, vendored models, GPU/ANE state and model-type support; change nothing |
| `--force` | reinstall the release and the vendored Qwen4 packages |
| `--keep-package` | leave a preinstalled `[omarchy]` omarchy-mlx package alone |
| `--no-vendor` | skip the vendored Qwen4 model packages |
| `OMARCHY_MLX_VERSION` (default `v0.7.58`, `latest` allowed) | upstream release tag |
| `MLX_SERVER_PORT` (default 8090) | default port baked into the `mlx-server` shim |
| `MLX_SERVER_PREFIX` | where `mlx_server.py` + `model-presets.json` are installed |
| `MLX_REQUIRED_TYPES` (default `qwen4_moe,qwen4_exp`) | model types that must resolve |

Verifies with real work, not `--help`: `mlx-omarchy-info` (Apple GPU + Borealis/Aurora ICD + ANE), a
GPU matmul through the venv, and `_get_classes` resolution for the required and recent model types
(`qwen4_moe`, `qwen4_exp`, `qwen3_5`, `qwen3_5_moe`, `qwen3`, `qwen3_next`, `gemma4`, `gemma4_text`,
`glm4_moe`, `inkling2_loop`, `deepseek_v3`, `mistral3`).

## mlx-server (installed by setup-mlx-server.sh)

The MLX counterpart of `strata-serve`. The logic is `scripts/mlx_server.py`, installed to
`~/.local/share/mlx-server/mlx_server.py`; `~/.local/bin/mlx-server` is a shim that pins the omarchy-mlx
interpreter and the preset list.

| command | what it does |
|---|---|
| `mlx-server --list` | every build under `MODELS_DIR` — MLX packs (a dir with `config.json`) and GGUF quants (a dir with a `.gguf`, whose metadata block is read for `general.architecture`/size_label) — with `STATE` (READY / DOWNLOADING / PARTIAL / ABSENT), `LANE` (`mlx`/`gguf`), `ARCH`, `MLX-LM yes\|no\|n/a`, quant bits, size, note |
| `mlx-server --list --json` | the same rows as JSON (for scripts) |
| `mlx-server --presets [PATTERN]` | the curated `mlx/model-presets.json` list — id, family, model_type, engine (`mlx-lm` or `module:*`), quant, size, context, and `READY`/`ABSENT` per `~/models/mlx/<id>` — the MLX twin of `strata-serve --presets`; `--presets --json` emits the rows |
| `mlx-server --support [PATTERN]` | the model types the **installed** mlx-lm implements, read from its own `mlx_lm/models/` tree (modules + packages), plus the `MODEL_REMAPPING` table |
| `mlx-server --check` | interpreter, venv, mlx/mlx-lm versions, GPU device, a real matmul, presets path, and the required/recent model types |
| `mlx-server --params [TARGET]` | print the **default serve parameter list** (128K context) — context, prefill step, weights, prompt cache, host:port, admitted server — plus the exact command, and exit |
| `mlx-server` | picker: fzf, then gum, then a numbered prompt over the READY **and** supported rows; then the strata-launch-style parameter screen — Enter serves the defaults (128K), change context, or edit all parameters; `MLX_PICKER=fzf\|gum\|plain` |
| `mlx-server <preset\|dir\|hf-repo> [--ctx 128k\|256k\|512k\|1m] [--edit] [flags]` | serve that model through omarchy-mlx's admission server (a preset id resolves to `~/models/mlx/<id>`; a `module:*` preset points at `mlx-omarchy-serve serve`). Default context is **128K** (`131072`); from a terminal a launch screen opens showing the defaults (Enter accepts; change context; edit all parameters: context, prefill step, weights, prompt cache, host, port), `--ctx` sets the context directly without a menu, `--edit` goes straight to the editor, `--no-prompt` skips the screen for scripts. `--host` / `--port` are ours, everything else goes to the server. A pack larger than ~75 % of free memory gets a **fit warning** before the load |

Support is decided by the engine, not by a list in a README: `model_type` from the pack's `config.json`
is resolved through mlx-lm's `MODEL_REMAPPING` and then imported. A pack whose module is absent is
reported `no`, and a `READY`/`no` or incomplete pack is **refused** before the load starts.
`MODELS_DIR` (default `~/models`) moves the menu.

With the omarchy-mlx v0.7.58 venv + vendored Qwen4 packages, `mlx-lm 0.31.3` resolves 121 model types:
`qwen4_moe` (`qwen4_exp`), `qwen4_exp`, `qwen3_5`, `qwen3_5_moe`, `qwen3`, `qwen3_next`, `gemma4`,
`gemma4_text`, `glm4_moe`, `glm4_moe_lite`, `inkling2`/`inkling2_loop`, `kimi_k25`, `minimax`, `lfm2`,
`lfm2_moe`, `mistral3`/`ministral3`, `deepseek_v3`/`v32`, and the rest. The module backends
(`mlx_omarchy_laya`, `mlx_omarchy_bonsai2`) are served by `mlx-omarchy-serve`, not by `mlx_lm server`.

---

## Manual equivalent

Every script is a thin layer over `hf download`, and anything can be fetched by hand — the layout contract and the
per-repo commands are in [`getting-models.md`](getting-models.md) and `../models/DOWNLOAD-COMMANDS.md`.
