# Benchmarks

Numbers measured on this host, and the procedure that produced them, so a new build can be added and compared
instead of guessed at. Records only — the shipped values live in `strata/model-configs/` and `strata/launch-presets/`.

**Host:** RTX 4090 Laptop GPU (16 GiB, driver 620.85.02), 62 GiB RAM, Linux 7.3.6, Strata control 0.1.78-0.1.80,
engine 0.1.77-cuda13 (sm_89).

## Method

- Greedy (`temperature 0`), one fixed prompt, N repeats; the first request after a start is cold and is reported,
  not hidden.
- Decode rate is `(completion_tokens - 1) / wall_time` for that request — the prompt is short, so its prefill is a
  small part of the number; prefill is measured separately as `prompt_tokens / wall_time` with `max_tokens 1`.
- The server runs `--parallel 1`: a second client serialises behind the first, so anything measured while another
  session is generating is labelled **under load** and is not a ceiling.
- Reproduce with `./scripts/bench.sh` (this repo) or the engine's own tuner, `strata tune run` (below).

## Records

| build | context | method | decode | prefill | taken |
|---|---|---|---|---|---|
| `qwen4-35b-a3b-gsq-rco-iq2_s` + MTP | 131072 | 4×256 greedy | 295.6 tok/s (median) | — | 2026-12-12 |
| `qwen4-35b-a3b-gsq-rco-iq3_s` | 131072 | 3×256 greedy, `--spec 8` | 125.4 tok/s (104.6 / 134.6 / 137.2) | — | 2026-12-12 |
| `qwen4-35b-a3b-gsq-rco-iq3_s` | 131072 | 3×256 greedy, `--spec 3` | 144.0 tok/s (135.1 / 150.8 / 146.3) | — | 2026-12-12 |
| `qwen4-35b-a3b-gsq-rco-iq3_s` | 262144 | 5×256 greedy, `--spec 3` | 149.2 tok/s median (154.0 / 149.9 / 149.2 / 147.6 / 146.9) | — | 2026-12-12 |
| `qwen4-35b-a3b-gsq-rco-iq2_s` + MTP | 262144 | live traffic, **under load** | 168.1 … 222.5 tok/s (80k–105k prompts: 380–385) | ≈2,900–3,000 tok/s | 2026-12-11 |
| `qwen3.8-flash-next-unsloth-ud-iq1_m` | 262144 | 3×64 greedy, `bench.sh` | 68.2 tok/s median (37.5 / 68.2 / 86.4) | 470 tok/s @ 20,052 tok | 2026-12-15 |

Read the Flash-Next row as a first-cold-contact number on an idle-but-warming server: each repeat was faster
(37.5 → 68.2 → 86.4), so the median is still climbing. Re-run `./scripts/bench.sh --reps 5` on a warm server before
quoting it.

## Tuning levers — what each one bought

From the `strata tune auto` sweep (thorough, 30 engine runs, 49.8 min) and targeted A/B runs. Only `--spec` moved
decode; everything else cost speed or was inside the noise.

| lever | measured effect | verdict |
|---|---|---|
| `--spec 3` (shorter speculative window) | won 3/3 rounds, **+4.7 % … +7.2 %**; 5/5 pairs faster | **shipped** (all presets) |
| `--spec 8` (the original) | 125.4 tok/s mean vs 144.0 | superseded |
| `--kv-resident 65536` vs 32768 | **−10.9 %** | dropped |
| `--adapt-every 1 --adapt-swaps 80 --adapt-decay 0.97` | −10.7 % | dropped |
| `--adapt-decay 0.9` | −6.3 % | dropped |
| pin-by-need, control thread on the last core, grow-on-demand KV | no gain above the 5.1 % noise floor | dropped |
| `ulimit -l unlimited` (lock the PLE table in RAM) | up to **+6 %** decode | host setting, not a config flag |
| `--parallel N` | +10–25 % speed per request at N=1 vs N>1 on this card | left at 1 |
| `--kv-streaming` on a 62 GiB host | fits (needs ~16 GB), keeps the KV in RAM and more experts in VRAM | setup switched it **off** here when its RAM probe read 4 GB in a sandbox; `--kv-streaming on` at install turns it on |

## KV residency at 262144 — measured, no gain

`--kv-resident 32768` is 12.5 % of a 262144-cell context; the IQ3_S 256K preset uses 64768 (24.7 %). Matching it
was tried on the IQ2_S pack and did not pay for the VRAM:

| `--kv-resident` | VRAM serving | 256 tokens, short prompt | 256 tokens, 37,332-token prompt | block reads missing VRAM |
|---|---|---|---|---|
| 32768 (kept) | 14,186 MiB | 231.6 tok/s (229.5 / 235.5 / 231.6) | 215.7 tok/s (195.1 / 215.7 / 221.3) | 5.1 % |
| 64768 (tried) | 14,514 MiB | 233.3 tok/s (229.0 / 233.3 / 236.0) | 188.3 tok/s (— / 183.8 / 188.3) | 2.8 % |

Doubling the reservation halves the streamed K/V traffic for +328 MiB of VRAM; decode does not move (+0.7 % on the
short prompt, no gain on the long one). Both arms ran under another client's load — a clean sweep needs an idle
port 8080 (see below).

## How to measure a build

```sh
# 1) the quick probe — needs a server that is already up, never starts one
strata-serve <model>                       # serve it (one model per port)
curl -s 127.0.0.1:8080/health              # model, max_context, loaded
./scripts/bench.sh                         # 3x128 greedy + a long-prompt prefill probe
./scripts/bench.sh --reps 5 --tokens 256 --json /tmp/run.json --row
#   --row prints the markdown row to paste into the table above; --json keeps the raw record

# 2) the engine's own tuner — boots its own engine, so it needs port 8080 free
strata-serve --tune <model>                # strata tune auto at 128K; keeps a preset only on a speed-up
strata tune run --engine <engine-path> --backend cuda --model <model> --context 262144 --repeats 3

# 3) a smoke test that the build starts and answers at all
strata-serve --verify <model>
```

Rules that keep the numbers comparable: idle port, same prompt, greedy, the same `max_tokens`, note the context
(128K and 256K are different measurements), and say when another client was generating.

## Adding a record

Append one row to **Records** — the table is the comparison, prose is not:

```
| `<family>-<build>` | <context> | <reps>x<tokens> greedy[, flags] | <median> tok/s (<runs>) | <prefill tok/s @ prompt tok> | <YYYY-MM-DD> |
```

`./scripts/bench.sh --row` prints exactly that row. Keep under-load numbers labelled, keep superseded rows
(strikethrough-free: the taken date is what separates them), and if a flag changed, say which one in the method
column — a record without its flags is not a benchmark.

## Sampling defaults actually loaded

Not a benchmark, but verified the same way and worth keeping next to the numbers: the run config's `sampling`
block reaches the server. Two independent reads on the IQ2_S 256K server —

- `runtime/launch-<model>.server.log`: `[strata] sampling defaults from the config: temperature=0.7, top_p=0.8,
  top_k=20, min_p=0.0, presence_penalty=1.5, repetition_penalty=1.1, penalty_last_n=256`
- `GET /props` → `default_generation_settings.params` with the same values and `n_ctx: 262144`.

Requests that name no sampling inherit those; an explicit `temperature: 0` stays greedy. Why the block exists:
[`loop-guards.md`](loop-guards.md).
