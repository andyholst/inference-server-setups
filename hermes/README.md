# Hermes model presets

A Hermes "preset" here is one entry under `model.aliases` in a profile's `config.yaml`. It carries the
**endpoint only** — model id, provider, base URL, key env var, context window. Hermes does not forward sampling
parameters to a custom provider (the chat-completions transport sends `temperature` only when a provider *plugin*
pins it; `extra_body` comes from provider code, not config), so `presence_penalty`, `repetition_penalty`, `top_k`
and friends cannot live here. They live in the server's model config, which fills them in for every request that
omits them — Hermes included.

## Files

| file | alias | context |
|---|---|---|
| `model-presets/strata-qwen4-iq3-s-128k.yaml` | `strata-qwen4-iq3-s-128k` | 131072 (what the server actually serves) |
| `model-presets/strata-qwen4-iq3-s-256k.yaml` | `strata-qwen4-iq3-s-256k` | 262144 |
| `model-presets/strata-qwen4-iq2-s-128k.yaml` | `strata-qwen4-iq2-s-128k` | 131072 (the IQ2_S + MTP server serving today) |

The host's `strata-qwen4-iq2-s` alias claimed 262144 while the server serves 131072; it was corrected on
2026-12-11. The README's "Using it from Hermes" has the per-profile command if another machine still over-claims.

## Adding it

`hermes config set` is the supported path (the file itself is protected from direct edits):

```sh
K=model.aliases.strata-qwen4-iq3-s-128k
for p in "" ai-matrix-trends hermes-llm llgenie-architect; do   # "" = the default profile
  P=""; [ -n "$p" ] && P="-p $p"
  hermes $P config set $K.model         qwen4-35b-a3b-gsq-rco-iq3_s --force
  hermes $P config set $K.provider      custom                        --force
  hermes $P config set $K.base_url      http://127.0.0.1:8080/v1      --force
  hermes $P config set $K.key_env       STRATA_API_KEY                --force
  hermes $P config set $K.context_window 131072                      --force
done
```

Then select it per run: `hermes -p <profile> -m strata-qwen4-iq3-s-128k`.

The alias must not claim more context than the server reports (`/v1/models` → `max_model_len`), or a long session
runs past what the engine holds and the oldest turns are dropped — one of the documented causes of looping.
