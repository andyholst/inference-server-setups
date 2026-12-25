# What this setup does, and why Strata

## What it does

It runs models that normally need a server — Qwen3.8-Flash-Next (125B parameters, 6B active per token, plus a 51B
n-gram table) and its Swift 1.5 fine-tune, Qwen4-35B-A3B, Inkling-2-Mini, Ornith-1.5-35B-A3B and Mistral 5 Nano NemoChonk-Nano-95B-A7B — on **one laptop
GPU with 16 GiB of VRAM and 62 GiB of RAM**, and exposes them as an OpenAI- and Anthropic-compatible endpoint on
`http://127.0.0.1:8080/v1`. Hermes (or any client)
talks to it with a model id, at 128K, 256K or 512K context, with no cloud in the path.

What this repo adds on top of the engine: the model menu, the run configs that make those builds behave (sampling,
loop guards, context), the wrapper that lists/configures/serves/verifies/tunes them, the downloaders that keep
`~/models` complete and current, and the Hermes wiring that makes the served model selectable in every profile.

## Why Strata

Strata treats the whole machine as a memory hierarchy instead of pretending the model fits in VRAM
([engine reference](https://github.com/Niko1221/Strata/blob/main/docs/DETAILS.md)):

- **VRAM is a cache**: the most-used experts of the MoE sit on the card (in this class of box, roughly 10–97 % of the
  experts a token asks for, depending on card size and quant).
- **RAM holds all the experts**, and when a token needs one that is not on the card, the **CPU computes that expert
  in RAM** while the GPU works on the rest — the CPU is a co-processor, not a fallback.
- **SSD holds the big lookup table** (the n-gram / PLE embedding, ~29 GB for Flash-Next) and the engine reads a few
  rows per token, which is why a 16 GiB card can carry a 125B model at all.
- **A speculation head that ships with the model** (MTP/DFlash2) drafts tokens and the big model verifies them in
  one pass — the engine's own docs quote 1.6–1.8× on that path, and this repo measured `--spec 3` at +4.7…+7.2 % over
  `--spec 8` on top of it.
- **KV streaming and a conversation cache**: part of the KV cache lives in VRAM (`--kv-resident`), the rest in pinned
  host RAM, with an SSD spill tier for long sessions — that is what makes 262,144 tokens of context possible here.

It is MIT licensed, C++/CUDA, reuses parts of llama.cpp/ggml, and has builds for NVIDIA, AMD (Strix Halo included),
Intel Arc and Mac. It serves one model per port — which is why this repo's model menu is a menu of *installed* builds,
not of simultaneously loaded ones.

## Why document it in a repo

Because the artifact is the **configuration**, and the configuration is where the performance and the failures live.

- **A preset is not reproducible from a model name.** The same pack at the same context ran 125.4 tok/s with
  `--spec 8` and 144.0 tok/s with `--spec 3`; `--kv-resident 65536` cost 10.9 %. None of that is visible in "IQ3_S".
- **The engine recommends from what it detects.** Its RAM/VRAM probe decided KV streaming and expert workers here;
  run inside a sandbox that reports 4 GB of RAM, the same command writes a config tuned for a 4 GB machine. A record
  of the intended config is how that gets caught.
- **Files move upstream.** Quants get re-cut, a repo swaps a shard, a tier becomes v3. The downloaders pin revisions,
  diff them run to run (`~/models/.revisions`) and verify size and sha256 afterwards.
- **Hermes wiring has sharp edges.** Providers collapse into one picker row when they share a `base_url`
  spelling; a `-256k`/`-512k` model id 404s because the server serves one id; compaction pinned to one build id silently
  compacts a 256K/512K window at 37.5 %. Each of those cost a debugging session and is now written down once.
- **A 51B-row n-gram table is 28.8 GB.** It is identical across builds, so the download plan stores it once and links
  it — knowledge that lives in the scripts, not in a chat log.
- **Loop guards are empirical.** Long agentic replies degenerated until the sampling block, the 2048-token penalty
  window and `reasoning_loop_recovery: "stop"` were in the config; the evidence is in `loop-guards.md`.

## What this repo gives you, beyond the benchmark numbers

| Piece | What it is for |
|---|---|
| `strata/launch-presets/` (310) | one preset per build per context: `strata launch --preset "<id> 128K"` starts exactly the setup that was measured |
| `strata/model-configs/` | the installed run configs, carrying the sampling block and loop guards per build |
| `scripts/strata-serve` | list what is on disk with a state (`READY`/`PARTIAL`/`ABSENT`), write a run config, serve, verify, tune, keep presets current |
| `models/fetch-*.sh` + `DOWNLOAD-COMMANDS.md` | complete, resumable, revision-pinned downloads with the shared-table dedupe |
| `hermes/model-presets/` + `apply.sh --hermes` | two providers, two aliases, compaction that follows the pick, installed and re-verified across 19 homes |
| `docs/benchmarks.md` + `scripts/bench.sh` | numbers with their flags and method, and a probe you can point at your own build |
| `docs/quants.md` | every fetched build: download size, RAM class, what the quant is, when to pick it |
| `docs/getting-models.md`, `docs/scripts.md`, `docs/loop-guards.md`, `docs/setups.md` | the manual route, the full CLI surface, the failure modes, the inventory |

Operational rules the repo encodes, learned the hard way: 128K context floor (smaller asks are refused), never serve
from a partial file, no vision unless asked, one model per port, and a preset whose context does not match what the
server runs will let a conversation run past the window and loop.

## What it does not do

- It does not make a small machine fast: this is a 125B-class model on a laptop card — tens of tokens per second, not
  hundreds, and prefill is measured in hundreds to low thousands of tokens per second, not tens of thousands.
- It does not load two models at once (one model per port), and it does not download anything on the serve path.
- The numbers here are one host's; they are comparable to each other, not to a datacenter row in someone else's table.
