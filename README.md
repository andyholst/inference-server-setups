# inference-server-setups

Reproducible records of local inference-server setups that were measured on real hardware: the Strata launch
preset, the model run config (including the anti-repetition sampling block) and the matching Hermes model preset.

Every setup here is the artifact that was actually running, copied verbatim — not a description of it.

## Setups

| Setup | Model | Context | Engine | Measured decode |
|---|---|---|---|---|
| `qwen4-35b-a3b-iq3_s-128k` | Qwen4-35B-A3B GSQ-RCO IQ3_S | 131072 | Strata control 0.1.78, CUDA | 118.5 → 144.0 tok/s |
| `qwen4-35b-a3b-iq3_s-256k` | Qwen4-35B-A3B GSQ-RCO IQ3_S | 262144 | Strata control 0.1.78, CUDA | 149.2 tok/s (median of 5) |
| `qwen4-35b-a3b-iq2_s-128k` | Qwen4-35B-A3B GSQ-RCO IQ2_S | 131072 | Strata control 0.1.78, CUDA, MTP drafter | 295.6 tok/s (median of 4×256 greedy) |

The first two rows are the tuned IQ3_S installs. The third is **the setup this host is running now**, and the one to
pick: on this hardware (RTX 4090 Laptop 16 GiB, 62 GiB RAM) and for long agentic sessions it is the fastest measured
here by a wide margin, and the interactive Hermes sessions run against it. It is a separate install — smaller quant,
no tuning sweep, MTP drafter on — so its run config looks different from the IQ3_S one. See "Currently serving" below.

Both IQ3_S contexts share one model run config: the anti-repetition sampling and the loop guards are per model, not per
context. The context lives in the launch preset (`--max-context`), so the 256K setup is the same install config
plus a preset that asks for 262144.

Hardware the numbers were taken on: RTX 4090 Laptop GPU (16 GiB, driver 620.85.02), 62 GiB RAM, Linux 7.3.6.

## Layout

```
strata/
  launch-presets/gsq-rco-iq3_s-128k-hermes-tuned.json     the preset you launch (spec 3, andy's flags)
  launch-presets/gsq-rco-iq3_s-256k-hermes-tuned.json     the same at 262144 context
  launch-presets/gsq-rco-iq2_s-128k.json                  the IQ2_S preset, copied verbatim from the run of 2026-12-11
  model-configs/strata-qwen4-35b-a3b-gsq-rco-iq3_s.json   the installed run config (sampling + loop guards)
  model-configs/strata-qwen4-35b-a3b-gsq-rco-iq2_s.json   the IQ2_S installed config (sampling + loop guards since the 2026-12-11 loop; MTP drafter on)
  tuning-presets/gsq-rco-iq3_s-128k-hermes-tuned.json     the tuning-preset store record (--spec 3)
hermes/
  model-presets/strata-qwen4-iq3-s-128k.yaml              config.yaml fragment (endpoint only, no sampling)
  model-presets/strata-qwen4-iq3-s-256k.yaml              the same for the 256K preset
  model-presets/strata-qwen4-iq2-s-128k.yaml              the same for the IQ2_S setup
scripts/
  apply.sh                                                copies the files into place, with backups
```

There is no 256K tuning-preset record on purpose: the sweep measured at 131072, and `--spec 3` is carried into
the 256K preset as a launch flag rather than copied into a tuning record that would claim a measurement never
taken at that context.

## What was tuned, and why

`strata tune auto` (thorough, 30 engine runs, 49.8 min) swept seven knobs against the model. Only one survived:

| arm | result |
|---|---|
| `--spec 3` (shorter speculative window) | **won 3/3 rounds, +4.7 % … +7.2 %**; 5/5 pairs faster overall |
| `--kv-resident 65536` | dropped, −10.9 % |
| `--adapt-every 1 --adapt-swaps 80 --adapt-decay 0.97` | dropped, −10.7 % |
| `--adapt-decay 0.9` | dropped, −6.3 % |
| pin-by-need, control thread on last core, grow-on-demand KV | no gain above noise |

The tuner's own verdict was `already_fastest` / `noisy_but_nothing_better` (noise 5.1 %), so it saved the preset
unchanged. Re-measured here on the same prompt, three greedy runs each:

| window | tok/s | mean |
|---|---|---|
| `--spec 8` (original) | 104.6, 134.6, 137.2 | **125.4** |
| `--spec 3` | 135.1, 150.8, 146.3 | **144.0** |
| `--spec 3` (re-check after restart) | 110.1, 147.6, 149.7 | 135.8 |

The first request after a start is always cold, which is most of the spread.

The 256K preset carries the same `--spec 3` and the same flags; measured on the same prompt, five greedy runs:
154.0, 149.9, 149.2, 147.6, 146.9 tok/s (median 149.2). Starting it costs about 30 GiB of RAM for the larger KV
(`--kv-resident 64768` keeps that many cells in VRAM, the rest is pinned host memory).

## Currently serving: Qwen4-35B-A3B IQ2_S with the MTP drafter

This is the setup on this host as of 2026-12-11 and the recommended one for this hardware and for long agentic work
(Strata control 0.1.78, engine 0.1.77-cuda13, sm_89): the `qwen4-35b-a3b-gsq-rco-iq2_s` pack at 131072 context on
port 8080, MTP drafter on. `/v1/models` reports `max_model_len: 131072`; `/health` reports `loaded: true`.

The engine argv, verbatim from `~/.local/state/strata/launch/gsq-rco-iq2_s-128k-2.engine.log` (wrapped here, one
line on disk):

```
.../shapes/q4_lite/engine/0.1.77-linux-x86_64-cuda-cuda13/strata --serve \
  --pack /home/asimov/models/packs/qwen4-35b-a3b-gsq-rco-iq2_s \
  --native /home/asimov/models/models/qwen4-35b-a3b/trunk40-GSQ-RCO-IQ2_S.gguf \
  --native-dense-gguf /home/asimov/models/models/qwen4-35b-a3b/trunk40-GSQ-RCO-IQ2_S.gguf \
  --ple-gguf /home/asimov/models/models/qwen4-35b-a3b/Qwen4-35B-A3B-UD-Q6_K_XL-00002-of-00002.gguf \
  --expert-profile /home/asimov/models/models/qwen4-35b-a3b/expert-profile-40x256.bin \
  --expert-cache auto --prefill 4096 --vram-reserve-mib 512 --kv int8 --max-context 131072 \
  --kv-resident 32768 --conversation-cache-mib 13056 \
  --mtp /home/asimov/models/models/qwen4-35b-a3b/mtp-rt-blk40 --spec 3 --spec-min-p 0.5
```

### Where the flags come from

- The launch preset (`strata/launch-presets/gsq-rco-iq2_s-128k.json`, stored as `GSQ-RCO-IQ2_S 128K (2)`) is what the
  person launched: IQ2_S pack, 131072 context, port 8080, `tune: skip`.
- `strata/model-configs/strata-qwen4-35b-a3b-gsq-rco-iq2_s.json` is the installed config. Its `args` still end in
  `--spec 2` — the plain GGUF start.
- The `qwen4_mtp` + `qwen4_mtp_mode: auto` + `qwen4_mtp_spec: 3` block turns the drafter on. `serve/qwen4_kind.py`
  then strips `--spec`/`--spec-min-p` for a GGUF build and re-adds `--spec 3 --spec-min-p 0.5` from `qwen4_mtp_spec`,
  so the engine runs `--spec 3` and not the `--spec 2` written in `args`. Editing `--spec` in `args` does nothing
  while MTP is on.
- `--conversation-cache-mib 13056` is not in the config either: `strata_control/conversation_cache_size.py` raises
  the engine's 8 GiB auto cap to 40 % of the free RAM above the floor (capped at 25 % of RAM and 128 GiB) on a PC
  with the RAM. 13056 MiB is what this 62 GiB host got.

### What it costs (startup log)

- PLE table 20.3 GiB from the `--ple-gguf` file, in mapped host memory (`--ple-io ram` chosen by the residency
  policy; not locked because `RLIMIT_MEMLOCK` is 0 — `ulimit -l unlimited` is measured up to 6 % faster decode).
- KV streaming: 32768 of 131072 cells per QSA layer in VRAM, 1.29 GiB pinned host RAM.
- MTP draft layer 542 MiB VRAM; expert arena ≈ 9 GiB host RAM with AVX-2 CPU expert kernels; PCIe probe 2.0 GB/s
  → `pcie_frac 0.05`; 16 Ada exact speed switches on by default (`STRATA_SM89_PERF=0` turns them off).

### Measured

- Decode, 4 × 256 greedy tokens (temperature 0, thinking on): 250.7 / 286.0 / 296.7 / 295.6 tok/s, median 295.6.
  A 256-token run right after start read 224.3 tok/s.
- Prefill: 3406 tokens in 14.85 s ≈ 229 tok/s, taken while a second client was mid-generation — treat it as
  contended, not a prefill record.
- The server runs `--parallel 1`, so two clients serialize: a 512-token request submitted while the other Hermes
  session was generating took 42–99 s wall for the same 512 tokens. That is queueing, not the model.

### Sampling

As of the 2026-12-11 repetition loop, this installed config carries the same `sampling` block and loop guards as
the IQ3_S one (temperature 0.7 / top_p 0.8 / top_k 20 / min_p 0, presence_penalty 1.5, repetition_penalty 1.1,
penalty_last_n 256, repeat_stop_tokens 256, reasoning_loop_recovery recover). Before that it had none: requests
naming no sampling fell through to the server's Qwen4 card defaults (`serve/server_parts/http_api.py`,
`MODEL_CARD_SAMPLING["qwen4exp_q4_lite"]`) — thinking `temperature 1.0 / top_p 0.95 / top_k 20` with NO penalty,
non-thinking `temperature 0.7 / top_p 0.8 / top_k 20 / presence_penalty 1.5`. An explicit `temperature: 0` stays
greedy. A restart of the launch preset picks the block up.

## Anti-repetition sampling

Qwen's own guidance: non-thinking `temperature 0.7 / top_p 0.8 / top_k 20 / min_p 0`, `presence_penalty`
0–2 to reduce repetition; thinking `temperature 0.6–1.0 / top_p 0.95 / top_k 20`; and never greedy decoding
("DO NOT use greedy decoding, as it can lead to performance degradation and endless repetitions" —
<https://qwen.readthedocs.io/en/latest/getting_started/quickstart.html>). llama.cpp practice for loop-prone
quantized models: `repeat_penalty 1.1` (never ≥ 1.3) and `repeat_last_n 256` so the penalty sees paragraph-level
cycles.

The model card's defaults cover the non-thinking case but give thinking mode no penalty at all, and the IQ3_S install
has `thinking: on, effort: high` — exactly the repeating setup. So the IQ3_S run config carries:

```json
"sampling": {
  "temperature": 0.7, "top_p": 0.8, "top_k": 20, "min_p": 0.0,
  "presence_penalty": 1.5, "repetition_penalty": 1.1, "penalty_last_n": 256
},
"repeat_stop_tokens": 256,
"reasoning_loop_recovery": "recover"
```

`sampling` is the server's default for requests that name no sampling (request fields win; an explicit
`temperature: 0` stays greedy, but the penalty fields still merge in). `repeat_stop_tokens` ends a reply that
repeats one token 256 times in a row. `reasoning_loop_recovery` detects repeated passages in the thinking
(coverage ≥ 0.25 over the last 2,000 words) and resumes with the low-effort instruction instead of grinding.

The IQ2_S config in "Currently serving" ran long interactive sessions on the card defaults without looping, until
2026-12-11 it entered repetition mode in long agentic sessions (engine log: 29k–35k-token runaway generations from
fresh prompts and 18k–26k-token generations over 60k–120k reused contexts, MTP/suffix draft acceptance 80–93 %).
The block above was copied into the IQ2_S installed config, the live launch json and this repo's record on
2026-12-11 (`.bak-20261211-222649` backups beside each).

## Applying

```sh
./scripts/apply.sh --dry-run     # show what would change
./scripts/apply.sh               # copy the presets + the model configs into place (timestamped backups)
./scripts/apply.sh --hermes      # also add the model aliases to the Hermes profiles listed
```

Manual equivalent:

```sh
cp strata/launch-presets/gsq-rco-iq3_s-128k-hermes-tuned.json  ~/.config/strata/launch-presets/
cp strata/launch-presets/gsq-rco-iq3_s-256k-hermes-tuned.json  ~/.config/strata/launch-presets/
cp strata/launch-presets/gsq-rco-iq2_s-128k.json               ~/.config/strata/launch-presets/
cp strata/model-configs/strata-qwen4-35b-a3b-gsq-rco-iq3_s.json ~/.local/share/strata/install/
cp strata/model-configs/strata-qwen4-35b-a3b-gsq-rco-iq2_s.json ~/.local/share/strata/install/
strata launch --preset "GSQ-RCO-IQ3_S 128K Hermes Tuned" --no-tui   # or the 256K one
strata launch --preset "GSQ-RCO-IQ2_S 128K (2)" --no-tui            # the IQ2_S + MTP setup
```

## Using it from Hermes

The alias only names the endpoint — Hermes has no config key for sampling on a custom provider, so the
sampling stays server-side: the IQ3_S config's anti-repetition block, or the Qwen4 card defaults when the
IQ2_S config (which has none) is the one loaded.

```yaml
strata-qwen4-iq3-s-128k:
  model: qwen4-35b-a3b-gsq-rco-iq3_s
  provider: custom
  base_url: http://127.0.0.1:8080/v1
  key_env: STRATA_API_KEY
  context_window: 131072      # the 128K preset

strata-qwen4-iq3-s-256k:
  model: qwen4-35b-a3b-gsq-rco-iq3_s
  provider: custom
  base_url: http://127.0.0.1:8080/v1
  key_env: STRATA_API_KEY
  context_window: 262144      # the 256K preset

strata-qwen4-iq2-s-128k:      # the IQ2_S + MTP setup that is serving today
  model: qwen4-35b-a3b-gsq-rco-iq2_s
  provider: custom
  base_url: http://127.0.0.1:8080/v1
  key_env: STRATA_API_KEY
  context_window: 131072      # the IQ2_S preset's --max-context
```

The `strata-qwen4-iq2-s` alias the profiles default to was corrected to `context_window: 131072` on 2026-12-11 —
it had claimed 262144, more than the running IQ2_S server serves. On another machine, or after restoring an old
config, make it match the preset:

```sh
for p in "" ai-matrix-trends hermes-llm llgenie-architect llgenie-tester local-llm; do
  hermes ${p:+-p $p} config set model.aliases.strata-qwen4-iq2-s.context_window 131072 --force
done
```

`context_window` must match the preset the server was started with (`/v1/models` → `max_model_len`): 131072 for
the 128K preset, 262144 for the 256K one. An alias claiming more than the running engine holds lets a conversation
run past the window, the oldest turns are dropped, and the model starts looping — one of the documented causes.

Add it to a profile with:

```sh
hermes -p <profile> config set model.aliases.strata-qwen4-iq3-s-128k.model qwen4-35b-a3b-gsq-rco-iq3_s --force
# ... provider, base_url, key_env, context_window
hermes -p <profile> -m strata-qwen4-iq3-s-128k
```

## Notes

- The run config's absolute paths point at this machine's model tree (`/home/asimov/models/...`). Adjust them if
  your files live elsewhere; `strata models explain` prints what the launcher looks for.
- Thinking is on, and `max_tokens` counts the thinking: below ~1024 tokens the reply is all reasoning and no
  answer (the server reserves answer room only from 1024 up).
- The tuning preset (`tuning-presets/`) is a record; `strata presets effective` may report "the amount of memory
  changed" and defer it. The launch preset is what actually supplies `--spec 3`.
- `--spec 3` changes draft behaviour, so answers can differ slightly from `--spec 8` (the tuner prints this as
  `placement`). That trade was accepted for the speed gain.
