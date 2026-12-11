# inference-server-setups

Reproducible records of local inference-server setups that were measured on real hardware: the Strata launch
preset, the model run config (including the anti-repetition sampling block) and the matching Hermes model preset.

Every setup here is the artifact that was actually running, copied verbatim — not a description of it.

## Setups

| Setup | Model | Context | Engine | Measured decode |
|---|---|---|---|---|
| `qwen4-35b-a3b-iq3_s-128k` | Qwen4-35B-A3B GSQ-RCO IQ3_S | 131072 | Strata control 0.1.78, CUDA | 118.5 → 144.0 tok/s |
| `qwen4-35b-a3b-iq3_s-256k` | Qwen4-35B-A3B GSQ-RCO IQ3_S | 262144 | Strata control 0.1.78, CUDA | 149.2 tok/s (median of 5) |

Both contexts share one model run config: the anti-repetition sampling and the loop guards are per model, not per
context. The context lives in the launch preset (`--max-context`), so the 256K setup is the same install config
plus a preset that asks for 262144.

Hardware the numbers were taken on: RTX 4090 Laptop GPU (16 GiB, driver 620.85.02), 62 GiB RAM, Linux 7.3.6.

## Layout

```
strata/
  launch-presets/gsq-rco-iq3_s-128k-hermes-tuned.json     the preset you launch (spec 3, andy's flags)
  launch-presets/gsq-rco-iq3_s-256k-hermes-tuned.json     the same at 262144 context
  model-configs/strata-qwen4-35b-a3b-gsq-rco-iq3_s.json   the installed run config (sampling + loop guards)
  tuning-presets/gsq-rco-iq3_s-128k-hermes-tuned.json     the tuning-preset store record (--spec 3)
hermes/
  model-presets/strata-qwen4-iq3-s-128k.yaml              config.yaml fragment (endpoint only, no sampling)
  model-presets/strata-qwen4-iq3-s-256k.yaml              the same for the 256K preset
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

## Anti-repetition sampling

Qwen's own guidance: non-thinking `temperature 0.7 / top_p 0.8 / top_k 20 / min_p 0`, `presence_penalty`
0–2 to reduce repetition; thinking `temperature 0.6–1.0 / top_p 0.95 / top_k 20`; and never greedy decoding
("DO NOT use greedy decoding, as it can lead to performance degradation and endless repetitions" —
<https://qwen.readthedocs.io/en/latest/getting_started/quickstart.html>). llama.cpp practice for loop-prone
quantized models: `repeat_penalty 1.1` (never ≥ 1.3) and `repeat_last_n 256` so the penalty sees paragraph-level
cycles.

The model card's defaults cover the non-thinking case but give thinking mode no penalty at all, and this install
has `thinking: on, effort: high` — exactly the repeating setup. So the run config carries:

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

## Applying

```sh
./scripts/apply.sh --dry-run     # show what would change
./scripts/apply.sh               # copy both presets + the model config into place (timestamped backups)
./scripts/apply.sh --hermes      # also add the model aliases to the Hermes profiles listed
```

Manual equivalent:

```sh
cp strata/launch-presets/gsq-rco-iq3_s-128k-hermes-tuned.json  ~/.config/strata/launch-presets/
cp strata/launch-presets/gsq-rco-iq3_s-256k-hermes-tuned.json  ~/.config/strata/launch-presets/
cp strata/model-configs/strata-qwen4-35b-a3b-gsq-rco-iq3_s.json ~/.local/share/strata/install/
strata launch --preset "GSQ-RCO-IQ3_S 128K Hermes Tuned" --no-tui   # or the 256K one
```

## Using it from Hermes

The alias only names the endpoint — Hermes has no config key for sampling on a custom provider, so the
anti-repetition values stay server-side and apply to every client:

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
