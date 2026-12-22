# Quants, tiers and the files that are not weights

Every build this repo fetches, what it is, and when to pick it. Sizes are what the engine's own table reports as the
download for that build (`download_gb` in `setup.py` of the terminal component); the RAM figure is what the engine
budgets for it beside the card.

Rule of thumb: **download size ≈ model on disk, RAM ≈ download + room for the KV cache and the arena.** The card
holds the hot experts; the rest lives in RAM and is computed by the CPU.

## Qwen4-35B-A3B — 35B total, ~3B active

| build | GB | what it is | pick it when |
|---|---|---|---|
| `.strata` Compact | 15.3 | engine pack, QAT, fits the card alone | 16 GiB card, RAM tight, best speed per GB |
| `.strata` Balanced | 24.9 | engine pack, QAT, middle tier | the default "just works" tier |
| `.strata` Ultra | 28.1 | engine pack, highest quality of the tiers | quality first, VRAM to spare |
| `GSQ-RCO-IQ2_S` | 13.4 | ISTA group-scaled 2-bit | smallest GGUF that still holds the plot |
| `GSQ-RCO-Q2_K_XL` | 14.5 | ISTA 2-bit K-quant mix | a bit more quality than IQ2_S |
| `GSQ-RCO-IQ3_XXS` | 15.5 | ISTA 3-bit i-quant | the balanced GGUF choice |
| `GSQ-RCO-IQ3_S` | 16.6 | ISTA 3.5-bit i-quant, closest to the full model | quality over speed |
| `GSQ-RCO-Q3_K_XXS` | 14.5 | ISTA K-quant, 3.0 bpw (Strata 0.2.32+) | small K-quant, 16 GiB cards |
| `GSQ-RCO-Q3_K` | 16.6 | ISTA K-quant, 3.5 bpw (Strata 0.2.32+) | size/quality balance, 16-24 GiB |
| `GSQ-RCO-Q3_K_XL` | 18.8 | ISTA K-quant, 4.0 bpw (Strata 0.2.32+) | higher quality, 24 GiB cards |
| `GSQ-RCO-Q4_K_S` | 20.9 | ISTA K-quant, 4.5 bpw (Strata 0.2.32+) | best ISTA quality, 24 GiB+ |
| `UD-Q4_K_XL` | 24.7 | Unsloth dynamic 4-bit, K-quant experts | the measured daily driver (295.6 tok/s with MTP) |
| `UD-Q4_K_M` | 23.7 | Unsloth dynamic 4-bit, medium | ~1 GB smaller than Q4_K_XL |
| `UD-IQ4_XS` | 20.5 | Unsloth dynamic ~4-bit i-quant | between IQ3_S and Q4_K_XL in quality |
| `UD-IQ3_XXS` | 17.2 | Unsloth dynamic 3-bit i-quant | small and quick |
| `UD-Q5_K_XL` | 27.8 | Unsloth dynamic 5-bit | near-Q8 quality, 108 GB RAM class |
| `UD-Q6_K_XL` | 30.5 | Unsloth dynamic 6-bit | quality, 118 GB RAM class |
| `UD-Q8_K_XL` | 40.5 | Unsloth dynamic 8-bit | reference quality on a big box |
| `GSQ-RCO-…-abliterated` (IQ3_XXS 15.5 / IQ2_S 13.4) | 13.4-15.5 | SC117's refusal-free re-quant | when refusals matter for the task |
| `Swift-…` (IQ2_S / Q2_K_XL / IQ3_XXS / IQ3_S) | 13.4-16.6 | ukisai's fine-tune of the same quants | a different writing/coding flavour |
| `AD-Uncensored-…` (IQ2_XXS 11.6 / IQ2_XS 12.7 / IQ3_S 19.6 / IQ4_XS 22.6 / Q4_K_M 24.5 / Q5_K_M 28.3 / Q6_K 32.4 / Q8_0 38.2) | 11.6-38.2 | AtomicChat's uncensored v6 re-quant, eight quants | refusal-free at any size; the Q8_0 shard carries no `AD-` in its name |
| `GSQ-RCO-Q4_K_S-abliterated` | 21.1 | Abiray's abliterated K-quant (78 middle-layer tensors abliterated) | the best K-quant without refusals |

## Inkling-2-Mini — small MoE, the cheapest complete model here

| build | GB | what it is | pick it when |
|---|---|---|---|
| `SQ-10` | 10.5 | native `.strata` pack, 10-bit-class | the smallest thing that still answers well |
| `SQ-15` | 14.3 | native pack, middle | the balanced default for this family |
| `SQ-20` | 19.4 | native pack (SQv2), highest | quality first at this size |
| `GSQ-RCO-IQ3_S` | 11.4 | GGUF 3.5-bit i-quant | GGUF path, low RAM |
| `UD-Q4_K_XL` | 17.6 | Unsloth dynamic 4-bit | GGUF path, more quality |

## Qwen3.8-Flash-Next — 125B total, 6B active, + a 51B n-gram table

The engine's table lists these; **this repo fetches only the two bold ones**, because they are the two smallest that
still run on a 16 GiB card with 62 GiB of RAM. Every build's download includes the 28.8 GB n-gram table once.

| build | GB | what it is | pick it when |
|---|---|---|---|
| **`UD-IQ1_M`** | 68.0 | Unsloth dynamic ~1-bit (v3.1), the smallest download; 48 GB RAM class | the card is the limit and you still want 125B |
| **`UD-Q2_0`** | 70.5 | Unsloth dynamic 2-bit (v3.1); 48 GB RAM class | a little more quality, same footprint |
| `UD-IQ2_XS` | 75.8 | 2-bit i-quant (v3.1) | more quality, ~8 % bigger |
| `UD-Q2_K_XL` | 79.6 | 2-bit with some 3-bit experts | between Q2_0 and IQ3_XXS |
| `UD-IQ3_XXS` | 83.6 | 3-bit i-quant (v3.1) | the quality/speed knee if RAM allows |
| `UD-Q3_K_XL` | 89.5 | 3-bit with some 4-bit experts | higher quality, bigger |
| `Q2_0` / `IQ2_XS` / `IQ3_XXS` / `IQ3_S` | 66.4-83.6 | ISTA's original GSQ-RCO sizes, the reference builds | benchmarking against the engine's own numbers |
| `IQ1_M` (Coder) | 58.4 | the Coder's only size: half the experts, 3.5-bit | code tasks at the smallest footprint |
| `Gyro-S` / `Gyro-M` | 58.5 / 92.0 | low-VRAM variants (27.6 / 35 GB VRAM+RAM together) | a 16 GB card that must keep more experts resident |

In the default 62 GiB host, `UD-IQ1_M` and `UD-Q2_0` fit with the KV cache; `IQ3_S`-class sizes need a 64 GB box and
are not fetched here.

## Swift 1.5 — UkisAI's fine-tune of Qwen3.8-Flash-Next

A separate `swift` family in `setup.py`: three GSQ-RCO sizes, two shards each, plus the shared
`mmproj-Swift-Qwen3.8-Flash-Next-BF16.gguf`.

| build | GB | what it is | pick it when |
|---|---|---|---|
| `IQ2_XS` | 68.0 | 2-bit i-quant | smallest Swift build, 48 GB RAM class |
| `IQ3_XXS` | 75.8 | 3-bit i-quant | balanced quality for a 60 GB box |
| `IQ3_S` | 83.6 | 3.5-bit i-quant, its own tier since #1651 | best quality, 64 GB PC |

`Q2_0` is qwen-only in setup.py; the upstream repo's newer `IQ3_S_G8` is not named by setup.py and is not fetched.

## Ornith-1.5-35B-A3B — 35B total, 3B active MoE (`qwen35moe`)

An own-path family in `setup.py` (same architecture, tensor layout, tokenizer and MTP block as Qwen3.6-35B-A3B):
one GGUF per size, no pack, plus `mmproj-Ornith-1.5-35B-BF16.gguf`. The BF16 GGUF is not offered for this path.

| build | GB | what it is | pick it when |
|---|---|---|---|
| `Q4_K_M` | 21.7 | 4-bit, the smallest | the 16-24 GiB class |
| `Q5_K_M` | 25.3 | 5-bit | a middle step |
| `Q6_K` | 29.2 | 6-bit, closer to full | near-full quality, 32 GB RAM class |
| `Q8_0` | 37.8 | 8-bit, closest to full | reference quality, 40+ GB RAM class |

## Mistral 5 Nano NemoChonk-Nano-95B-A7B — 95B total, 6.7B active (`nemochonk`)

Strata's own `.strata` quantization of Mistral AI's Mistral 5 Nano; a `nemochonk` family in `setup.py`
(`NEMOCHONK_FAMILIES`). Two packs, one `.strata` file each (no GGUF here), plus the shared DMTP5 drafter
(`NemoChonk-Nano-95B-A7B-DMTP5.strata`, 1.0 GiB) and Vision shard (`NemoChonk-Nano-95B-A7B-Vision.strata`,
1.6 GiB) and the `tokenizer/` folder (tekken.json + tokenizer.json, chat_template.jinja, generation_config.json).
The engine places the experts by the PC's memory (VRAM / RAM / SSD) from one file.

| build | GiB | what it is | pick it when |
|---|---|---|---|
| `Ultra` | 47.2 | full-quality pack, 4.25-bit MXFP4 experts | best quality; ~47 GiB of VRAM + RAM together for full speed |
| `Compact` | 35.5 | part of the experts re-coded to 3 and 2 bits | a PC with ~40 GiB of VRAM + RAM together |

## Files that are not weights — but are part of the download

| file | size | what it does |
|---|---|---|
| `tokenizer/` (Qwen4), `tokenizer.json` + `config.json` (Inkling) | MBs | vocabulary and chat template; the engine refuses to start without it |
| `mmproj-*.gguf` (Qwen4, Flash-Next), `mmproj-Swift-…`, `mmproj-Ornith-…` | 0.9 GB | the vision encoder projector — pictures only; installs are `--vision no` by default |
| `NemoChonk-Nano-95B-A7B-{DMTP5,Vision}.strata`, `tokenizer/` | 1.0 / 1.6 GiB + ~55 MB | drafting shard, picture shard and Tekken v15 tokenizer — the engine refuses a pack without `tokenizer/tekken.json` |
| `Qwen4-35B-A3B-PLE-Q8_0.gguf` | 21.8 GB | the big n-gram (PLE) table the engine pins for Qwen4; the per-tier builds link it |
| `…-PLE-Q4.gguf` | 11.5 GB | the low-RAM alternative to the Q8_0 table |
| `Qwen3.8-Flash-Next-…-00003-of-00003.gguf` | 28.8 GB | Flash-Next's own n-gram table; identical in every size, so the scripts store it once in `shared/` |
| `MTP-*.strata` / `mtp-rt` | ~0.5-5 GB | the speculative draft head (Qwen4): holds the decode speed-up |
| `Inkling-2-Mini-DFlash2-mix.safetensors` | 1.2 GB | Inkling's draft head |
| `*Vision*.strata` (Inkling) | ~1 GB | the vision shard for the Inkling packs |
| `Loop.safetensors` (Qwen4) | small | the loop-control vector a preset can apply |
| expert profiles / packs | 1.5-27 GB | cut by the first `strata install` under `~/models/packs/`, not downloaded |

## Where the sizes come from

`setup.py` of the engine's terminal component, `MODELS[...]["download_gb"]` and `["ram_gb"]` — read back with:

```sh
grep -A3 '"UD-Q2_0": {' ~/.local/share/strata/components/control/*/setup.py | head
```

The measured speed of the two builds that have numbers here: `benchmarks.md`. What each name means in the menu:
`setups.md`.
