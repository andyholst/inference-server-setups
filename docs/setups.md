# Shipped setups

The builds this repo carries presets and run configs for, and how they appear in the menu. Product inventory, not
instructions — the README covers how to use them.

| Setup | Model | Context | Engine |
|---|---|---|---|
| `qwen4-35b-a3b-iq3_s-128k` | Qwen4-35B-A3B GSQ-RCO IQ3_S | 131072 | Strata control 0.1.78, CUDA |
| `qwen4-35b-a3b-iq2_s-128k` | Qwen4-35B-A3B GSQ-RCO IQ2_S | 131072 | Strata control 0.1.78, CUDA, MTP drafter |

Also served: Qwen3.8-Flash-Next — Unsloth UD-IQ1_M (39.2 GB) and UD-Q2_0 (41.7 GB), three shards each with one
shared 28.8 GB n-gram table linked into both. Files: `models/fetch-flashnext.sh`; run configs:
`strata-serve --setup-only ud-iq1_m` / `ud-q2_0`.

Measured decode and prefill, the tuning levers behind each preset, and how to measure your own build:
[benchmarks.md](benchmarks.md).

Every build is served at **two contexts** — 128K (131072) and 256K (262144): 27 builds × 2 = 54 launch presets,
menu rows 01-27 (128K) and 28-54 (same builds, 256K). Each Hermes home gets that menu as two provider rows
(`strata`, `strata-256k`, the same model ids) plus two route aliases. A `-256k` marker lives on the alias name and
on the provider's `context_length`, never in a model id — the server serves one id per build, so an id like
`<id>-256k` answers 404.
