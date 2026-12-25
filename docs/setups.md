# Models and shipped builds

The builds this repo carries presets and run configs for, and how they appear in the menu. Product inventory, not
instructions — the README covers how to use them.

## The models, and what each is for

Ten families are wired here. Nine are MoE models (a token touches a few billion of the parameters) and Muse-Glimmer
1.5 30B is dense; every family is served at 128K, 256K and 512K except where the engine's own context table caps it
(Hy4-Flash tops out at 131072, Ling-3.2-Air at 262144), and all fit this box only because Strata keeps the experts in
RAM and the n-gram tables on SSD (see [why.md](why.md)).

| Family | Size | Why it is here | Best for |
|---|---|---|---|
| **Qwen3.8-Flash-Next** | 125B total / 6B active per token, 48 layers × 512 experts, plus a 51B n-gram embedding | the strongest thing that runs on a 16 GiB card; long context and vision in one model | long agentic sessions (128K-256K of real prompt), code and analysis where quality matters more than speed; it is the slowest of the three here (~68 tok/s decode, 470 tok/s prefill measured) |
| **Swift 1.5** | UkisAI's fine-tune of Qwen3.8-Flash-Next (three GSQ-RCO sizes) | the same 125B-class architecture with shorter thinking; a separate `swift` family in `setup.py` | the Flash-Next lane when shorter reasoning is wanted; IQ2_XS/IQ3_XXS/IQ3_S |
| **Qwen4-35B-A3B** | 35B total / ~3B active | the daily driver: fastest measured build (295.6 tok/s with the MTP drafter), vision, and `.strata` tiers that fit a 16 GiB card alone | interactive work, tool loops, anything where latency matters; the tiers (Compact 15.3 GB, Balanced 24.9 GB, Ultra 28.1 GB) trade quality for VRAM/RAM |
| **Inkling-2-Mini** | small MoE, ~10-20 GB per build | the cheapest complete model in the menu; native `.strata` packs plus a DFlash2 draft head | quick checks, small RAM budgets, a second opinion; the 10.5 GB SQ-10 fits where nothing else does |
| **Ornith-1.5-35B-A3B** | 35B total / 3B active MoE (`qwen35moe`), 21.7-37.8 GB per build | Ornith AI's own 35B-A3B family with its own tokenizer; an own-path family in `setup.py` | another 35B-A3B at Q4_K_M/Q5_K_M/Q6_K/Q8_0, on the same engine path as Qwen3.6-35B-A3B |
| **Mistral 5 Nano NemoChonk-Nano-95B-A7B** | 95B total / 6.7B active, Ultra 47.2 GiB / Compact 35.5 GiB `.strata` | Mistral AI's Mistral 5 Nano as Strata's own `.strata` packs (`NEMOCHONK_FAMILIES`); the engine places the experts by the PC's memory | a 95B-class model at native 262K, with the DMTP5 drafter and Vision shard; the packs need no extra engine flags |
| **DeepSeek-V4.1-Flash-1214** | GSQ-RCO IQ1_S (96.7 GiB) / IQ1_M (112.7 GiB) / IQ2_XXS (129.3 GiB), 5 shards each + Engram IQ4 table, DSpark-3 drafter, ViT vision (`DSV41_FAMILIES`) | IST Austria DASLab's 1.50-2.00 bpw GGUFs of DeepSeek's 1M YaRN-context multimodal Flash model, MIT-licensed | the DeepSeek lane on a 12-32 GB card with 96-128 GB of RAM and the hot expert VRAM pool |
| **Meta Muse-Glimmer 1.5 30B** | 30B dense, 12 GGUF builds 11.0-55.7 GB, DFlash-2 drafter, ViT-G/14, 1M context (`GLIMMER_FAMILIES`) | Meta Superintelligence Labs' dense multimodal model, in three GGUF lines (ISTA GSQ-RCO, Unsloth, Meta's own INT4 packs), Apache-2.0 | the dense lane: the 11-16 GB GSQ builds run full-GPU on a 16 GB card with DFlash-2 |
| **Tencent Hy4-Flash** | 220B total / 12B active, `.strata` packs SQ-64 62.0 GB / SQ-96 89.6 GB / SQ-128 113.7 GB + shared Engram-Q8 (`HY4_FAMILIES`) | Strata's own quantization of Tencent's model; runs from RAM and the SSD, answers one request at a time | the biggest model in the menu, on a PC with 62 GB of RAM and up |
| **inclusionAI Ling-3.2-Air** | 104B total / 7.4B active, `.strata` pack SQ-96 86.8 GB + Vision + MTP sidecar (`LING32_FAMILIES`) | Strata's own quantization of inclusionAI's model; one build, pictures and tool calls, thinking on or off | a 104B-class model from 8 GB of video memory up, what does not fit read from RAM/SSD |

Published comparisons (not measured here): an RTX 5090 running Qwen3.8-Flash-Next under Strata scored Tier A in an
independent 2026 benchmark, ~1.5 points behind the same model on a datacenter B300, at ~159 tok/s — the same shape of
result this repo's numbers show on a smaller card (see `benchmarks.md` for ours).

Per-build sizes, what each quant is and when to pick it: [quants.md](quants.md).

What the variants in the menu mean:

- **`UD-…` sizes** are Unsloth's dynamic quants (mixed bit-widths, K-quant experts): the widest quality-per-GB range,
  from `UD-IQ1_M`/`UD-Q2_0` up.
- **`GSQ-RCO-…` sizes** are ISTA-DASLab's group-scaled, code-book-optimised quants — the reference builds the engine
  documents and quickly benchmarks.
- **`.strata` tiers** (Compact / Balanced / Ultra) are the engine's own packs: pre-split, pre-profiled, no first-serve
  preparation, and the only way to run a 35B model inside 16 GiB of VRAM alone.
- **abliterated / Swift / Coder** are re-tunes and re-quants of the same base model (refusal-free, a different
  fine-tune, a code-tuned variant) — same menu mechanics, different behaviour.
- **MTP / DFlash2 drafters** are the speculation heads that make decode 1.6-1.8x faster; the drafter is per family,
  and the fetch scripts bring the one the engine picks.

## Shipped builds

| Setup | Model | Context | Engine |
|---|---|---|---|
| `qwen4-35b-a3b-iq3_s-128k` | Qwen4-35B-A3B GSQ-RCO IQ3_S | 131072 | Strata control 0.1.78, CUDA |
| `qwen4-35b-a3b-iq2_s-128k` | Qwen4-35B-A3B GSQ-RCO IQ2_S | 131072 | Strata control 0.1.78, CUDA, MTP drafter |

Also served: Qwen3.8-Flash-Next — Unsloth UD-IQ1_M (39.2 GB) and UD-Q2_0 (41.7 GB), three shards each with one
shared 28.8 GB n-gram table linked into both. Files: `models/fetch-flashnext.sh`; run configs:
`strata-serve --setup-only ud-iq1_m` / `ud-q2_0`.
Swift 1.5 — IQ2_XS (68.0 GB, two shards), IQ3_XXS (75.8 GB), IQ3_S (83.6 GB): `models/fetch-swift.sh`, rows
`strata-serve --setup-only swift-iq2_xs` and siblings.
Ornith-1.5-35B-A3B — Q4_K_M (21.7 GB), Q5_K_M (25.3 GB), Q6_K (29.2 GB), Q8_0 (37.8 GB): `models/fetch-ornith.sh`,
one GGUF per size (no pack; the install cuts the tokenizer from the file).
Mistral 5 Nano NemoChonk-Nano-95B-A7B — Ultra (47.2 GiB), Compact (35.5 GiB): `models/fetch-nemochonk.sh`, one
`.strata` pack per build; the shared DMTP5 (1.0 GiB), Vision (1.6 GiB) shards and `tokenizer/` are linked into each
build folder.
DeepSeek-V4.1-Flash-1214 — GSQ-RCO IQ1_S, IQ1_M, IQ2_XXS (5 shards each): `models/fetch-dsv41.sh`, a flat
`~/models/deepseek41` folder with the shared Engram IQ4_NL table, the DSpark-3 MXFP4 drafter and the Q8_0 mmproj
beside the shards.
Meta Muse-Glimmer 1.5 30B — 12 GGUFs (GSQ-RCO IQ2_XS/IQ2_S/IQ3_XXS/IQ3_S, Unsloth NVFP4/UD-Q4_K_XL/UD-IQ4_XS/
UD-Q5_K_XL/UD-Q6_K_XL/Q8_0/BF16, Meta INT4-Q4_K): `models/fetch-glimmer.sh`, flat `~/models/glimmer` with the shared
dflash Q4_K drafter and the Q8_0/BF16/INT4 mmprojs.
Tencent Hy4-Flash — SQ-64, SQ-96, SQ-128 `.strata` packs + shared Engram-Q8 and Vision: `models/fetch-hy4.sh`, flat
`~/models/hy4-flash`.
inclusionAI Ling-3.2-Air — the SQ-96 pack + Vision + the MTP sidecar: `models/fetch-ling32.sh`, flat
`~/models/ling-3.2-air`; the SQ-96 file answers 404 at the published repo as of 2026-12-23, so that row is
DOWNLOADING/ABSENT until upstream uploads it.

Measured decode and prefill, the tuning levers behind each preset, and how to measure your own build:
[benchmarks.md](benchmarks.md).

Every build is served at **four contexts** — 128K (131072), 256K (262144), 512K (524288) and 1M (1048576) — where its family's
context table allows it: 86 builds at 128K, 83 at 256K, 73 at 512K, 68 at 1M = 310 launch presets, menu rows
01-86 (128K), 87-169 (same builds, 256K), 170-242 (512K) and 243-310 (1M). hy4-flash rows stop at 128K (its
`CONTEXTS` table tops out at 131072), ling-3.2-air, inkling-2-mini and ornith-1.5-35b-a3b rows stop at 256K
(262144) and Qwen3.8-Flash-Next and Swift 1.5 rows stop at 512K; a build with no row twin at a context is not
served there. Each Hermes home gets
that menu as four provider rows (`strata`, `strata-256k`, `strata-512k`, `strata-1m`, the same model ids) plus four route
aliases. A `-256k` / `-512k` / `-1m` marker lives on the alias name and
on the provider's `context_length`, never in a model id — the server serves one id per build, so an id like
`<id>-256k` answers 404.

**Where a preset's flags come from.** The `extra` block of every preset is the engine-written run config's own
argument list (paths and context stripped), so a preset starts the build the way the installed engine sets it up:
the presets of builds that have a config on this host carry their own build's config verbatim (all but Compact;
new families' presets whose build has no config yet carry the family defaults). The two `Q2_K_XL` builds have no config on this card
by design — the engine's table refuses them here (`gsq_hidden`, Intel-Arc-only expert types for now) — so their
presets (2 builds × 3 contexts) carry the block of the build they are based on: `GSQ-RCO-Q2_K_XL` ← `GSQ-RCO-IQ2_S`,
`UkisAI-GSQ-RCO-Q2_K_XL` ← `UkisAI-GSQ-RCO-IQ2_S`. The other sibling-carried sizes (Swift 1.5, Ornith, NemoChonk Compact,
and the nine new AD-Uncensored / `GSQ-RCO-Q4_K_S-abliterated` builds — the abliterated file is that K-quant with
78 tensors abliterated, so its flags are its base's) carry the block of the
sibling that was installed here (`Swift 1.5 IQ3_XXS/IQ3_S` ← `IQ2_XS`; `Ornith Q4_K_M/Q5_K_M/Q6_K` ← `Q8_0`;
`NemoChonk Compact` ← `Ultra`, both `extra` empty): the extra flags are family-level. The four new families
(deepseek41, glimmer, hy4-flash, ling-3.2-air) have no config written on this host — nothing of theirs is
downloaded here — so their presets carry the family defaults, and a 512K preset is its build's 256K block with
`context` 524288 (flags are family-level; the context is the only thing a context twin changes). A build with
neither a config nor a base is the one thing the repo will not invent: its
row prints `ok-pending-config`/`HIDDEN` instead of a preset nothing was measured for.
