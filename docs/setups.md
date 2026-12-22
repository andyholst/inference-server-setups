# Models and shipped builds

The builds this repo carries presets and run configs for, and how they appear in the menu. Product inventory, not
instructions — the README covers how to use them.

## The models, and what each is for

Six families are wired here. All six are MoE models (a token touches a few billion of the parameters), all six
are served at 128K, 256K and 512K, and all six fit this box only because Strata keeps the experts in RAM and the n-gram
tables on SSD (see [why.md](why.md)).

| Family | Size | Why it is here | Best for |
|---|---|---|---|
| **Qwen3.8-Flash-Next** | 125B total / 6B active per token, 48 layers × 512 experts, plus a 51B n-gram embedding | the strongest thing that runs on a 16 GiB card; long context and vision in one model | long agentic sessions (128K-256K of real prompt), code and analysis where quality matters more than speed; it is the slowest of the three here (~68 tok/s decode, 470 tok/s prefill measured) |
| **Swift 1.5** | UkisAI's fine-tune of Qwen3.8-Flash-Next (three GSQ-RCO sizes) | the same 125B-class architecture with shorter thinking; a separate `swift` family in `setup.py` | the Flash-Next lane when shorter reasoning is wanted; IQ2_XS/IQ3_XXS/IQ3_S |
| **Qwen4-35B-A3B** | 35B total / ~3B active | the daily driver: fastest measured build (295.6 tok/s with the MTP drafter), vision, and `.strata` tiers that fit a 16 GiB card alone | interactive work, tool loops, anything where latency matters; the tiers (Compact 15.3 GB, Balanced 24.9 GB, Ultra 28.1 GB) trade quality for VRAM/RAM |
| **Inkling-2-Mini** | small MoE, ~10-20 GB per build | the cheapest complete model in the menu; native `.strata` packs plus a DFlash2 draft head | quick checks, small RAM budgets, a second opinion; the 10.5 GB SQ-10 fits where nothing else does |
| **Ornith-1.5-35B-A3B** | 35B total / 3B active MoE (`qwen35moe`), 21.7-37.8 GB per build | Ornith AI's own 35B-A3B family with its own tokenizer; an own-path family in `setup.py` | another 35B-A3B at Q4_K_M/Q5_K_M/Q6_K/Q8_0, on the same engine path as Qwen3.6-35B-A3B |
| **Mistral 5 Nano NemoChonk-Nano-95B-A7B** | 95B total / 6.7B active, Ultra 47.2 GiB / Compact 35.5 GiB `.strata` | Mistral AI's Mistral 5 Nano as Strata's own `.strata` packs (`NEMOCHONK_FAMILIES`); the engine places the experts by the PC's memory | a 95B-class model at native 262K, with the DMTP5 drafter and Vision shard; the packs need no extra engine flags |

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

Measured decode and prefill, the tuning levers behind each preset, and how to measure your own build:
[benchmarks.md](benchmarks.md).

Every build is served at **three contexts** — 128K (131072), 256K (262144) and 512K (524288): 49 builds × 3 =
147 launch presets, menu rows 01-49 (128K), 50-98 (same builds, 256K) and 99-147 (512K). Each Hermes home gets
that menu as three provider rows (`strata`, `strata-256k`, `strata-512k`, the same model ids) plus three route
aliases. A `-256k` / `-512k` marker lives on the alias name and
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
`NemoChonk Compact` ← `Ultra`, both `extra` empty): the extra flags are family-level. A build with neither a config nor a base is the one thing the repo will not invent: its
row prints `ok-pending-config`/`HIDDEN` instead of a preset nothing was measured for.
