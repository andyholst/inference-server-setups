# Hermes model presets

A Hermes "preset" here is one entry under `model.aliases` in a profile's `config.yaml`. It carries the
**endpoint only** — model id, provider, base URL, key env var, context window. Hermes does not forward sampling
parameters to a custom provider (the chat-completions transport sends `temperature` only when a provider *plugin*
pins it; `extra_body` comes from provider code, not config), so `presence_penalty`, `repetition_penalty`, `top_k`
and friends cannot live here. They live in the server's model config, which fills them in for every request that
omits them — Hermes included.

## Files

`model-presets/strata-aliases.yaml` holds every alias the host carries — 48 of them, one per served build per
context plus the short `strata` / `strata-256k` pair: the `<name>` alias carries the model id, endpoint and 131072
context window (128K), and the `<name>-256k` alias the same model id with 262144 (256K). It is generated from a live
`config.yaml`, so it records what an install leaves behind; `scripts/apply.sh` writes the same set by walking
`strata/launch-presets/*-128k.json` and pairing each with its `-256k` preset.

`profile-default.yaml` is the sanitized inference-side snapshot of the default profile's `~/.hermes/config.yaml`:
only `model`, `providers`, `auxiliary`, `delegation`, `compression` and `context`, with no API keys, paths or
profile/personal settings (plugins, skills, approvals, kanban, telemetry, update paths). All 19 homes on the host
(default + 18 profiles) carry the identical model/provider block, so this one file represents them; it matches
`model-presets/strata-aliases.yaml` alias for alias (48 aliases, 23 provider models, both contexts: 24 aliases at
131072 and 24 at 262144). The providers list itself stays one entry per model id at 131072; the context window for
a 256K run comes from the `-256k` alias's `context_window: 262144`.

A 262144 run is `strata-serve <row>-256k` (or `--context 262144`), which writes `--max-context 262144` into the
installed run config and into `args_written`; a 128K launch writes 131072 back. An alias's `context_window` must
match whatever context the engine it points at is actually serving: use the `-256k` alias while the 256K row runs,
the plain alias while the 128K row runs.
The README's "Using it from Hermes" has the per-profile command if another machine still disagrees with
`/v1/models` → `max_model_len`.

## Adding it

`hermes config set` is the supported path (the file itself is protected from direct edits):

```sh
K=model.aliases.strata-qwen4-iq3-s-128k
# every home on this host: "" is the default profile, the rest live under profiles/
for p in "" ai-matrix-trends hermes-llm llgenie-architect llgenie-tester local-llm \
         llgenie-business-analyst llgenie-ci-pipelines-maintainer llgenie-documentation-maintainer \
         llgenie-engine-improver llgenie-issse-implementer llgenie-planner llgenie-pr-merge-conflict \
         llgenie-pr-reviever llgenie-product-manager llgenie-security llgenie-status-keeper \
         probe-lane-2836 singularity; do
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

The reverse drift has the same effect at the client: on 2026-12-11, 13 of the 19 homes still claimed 131072 for
`strata-qwen4-iq2-s` while the engine was serving 262144, so long agent sessions were trimmed against a stale window.
The 19 homes are brought to the same window by `scripts/apply.sh --hermes`, and `compression.threshold_tokens` is
kept below it — the loop fix this repo records in the top-level README, "The client side of the same loop".
