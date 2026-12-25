# Hermes model presets

A Hermes "preset" here is one entry under `model.aliases` in a profile's `config.yaml`. It carries the
**endpoint only** — model id, provider, base URL, key env var, context window. Hermes does not forward sampling
parameters to a custom provider (the chat-completions transport sends `temperature` only when a provider *plugin*
pins it; `extra_body` comes from provider code, not config), so `presence_penalty`, `repetition_penalty`, `top_k`
and friends cannot live here. They live in the server's model config, which fills them in for every request that
omits them — Hermes included.

## Files

`model-presets/strata-aliases.yaml` holds the FOUR route aliases the host carries — `strata` (131072),
`strata-256k` (262144), `strata-512k` (524288) and `strata-1m` (1048576). All four name the model the server is serving (each home's own `model.default` when
`/v1/models` is unreachable), and the quartet is a shortcut, not the model menu: the menu is the four provider rows,
85 model ids at each context, and `model.provider: custom:strata-512k` resolves from the `providers:` entry with no
alias at all. An earlier install wrote 48 aliases — one per build per context — which restated that menu a third
time (`strata` was byte-identical to `strata-ud-iq3_xxs`, as was its `-256k` twin) and implied 38 builds were
selectable when the server holds one at a time. `scripts/apply.sh` writes the aliases map wholesale, which is what
purges them.

**The 256K/512K rows are claims about the running preset, not a licence.** `strata` (131072), `strata-256k`
(262144) and `strata-512k` (524288) are the same socket at three contexts; the 262144 and 524288 figures are only
true while the served model was launched with the matching `-256k` / `-512k` launch preset
(`strata/launch-presets/*-256k.json` / `*-512k.json`). Pick the 256K row against a 128K
run and the conversation is admitted to a window the server does not have — the repo's own
`docs/loop-guards.md` failure shape. Check `/v1/models` (`max_model_len`) before trusting any of the numbers.

**A `strata-terminal` box does not use :8080.** The repo's CB rows assume the engine front end on
127.0.0.1:8080 (`strata serve`). Where the release Terminal runs instead — as on this host, on
127.0.0.1:8082 with `inkling-2-mini-sq-15` — `apply.sh --hermes` would REPLACE that working `providers.strata`
row with the 8080 one and leave the lane dead. On such a host write the pair by hand against the port that
answers, keeping the two `base_url` spellings distinct:

```sh
hermes config set providers.strata-256k '{"name":"Strata Inkling 256k (local)","api":"http://localhost:8082/v1",
 "key_env":"STRATA_API_KEY","default_model":"inkling-2-mini-sq-15","discover_models":false,
 "models":{"inkling-2-mini-sq-15":{"context_length":262144}}}' --force
```


`profile-default.yaml` is the sanitized inference-side snapshot of the default profile's `~/.hermes/config.yaml`:
only `model`, `providers`, `auxiliary`, `delegation`, `compression` and `context`, with no API
keys, paths or profile/personal settings (plugins, skills, approvals, kanban, telemetry, update paths). All 19 homes
on the host (default + 18 profiles) carry the identical model/provider block, so this one file represents them; it
matches `model-presets/strata-aliases.yaml` alias for alias (4 aliases: `strata` at 131072, `strata-256k` at 262144,
`strata-512k` at 524288, `strata-1m` at 1048576). There are **four** custom providers — `strata` at 131072, `strata-256k` at 262144,
`strata-512k` at 524288 and `strata-1m` at 1048576 — and all four list the
same 85 model ids (85 ids × 4 rows = 340 provider rows per home), spelled exactly as `strata serve` reports them on
`/v1/models` (`qwen4-35b-a3b-ud-q6_k_xl`, …). `model-presets/strata-providers.yaml` records those four blocks. The
context-capped families ride the list at every context because the list is the same quartet, and the menu is what
enforces their caps: hy4-flash tops out at 128K, ling-3.2-air, inkling-2-mini and ornith-1.5-35b-a3b at 256K,
Qwen3.8-Flash-Next and Swift 1.5 at 512K, so no row of theirs exists at the higher
contexts.

**The four providers must not share one `base_url` *spelling*.** `/model` is built from `providers:` rows grouped by
`(base_url, credential, api_mode, extra_headers)`, and a group keeps only its FIRST row
(`hermes_cli/model_switch_providers.py:1020`). With both blocks on `http://127.0.0.1:8080/v1` the picker showed a
single `strata` row of 38 ids at 131072 and `strata-256k` was simply absent — the 262144 set was unreachable from the
picker. So `strata` names the socket `127.0.0.1`, `strata-256k` names it `localhost`, `strata-512k` names it
`strata.localhost` and `strata-1m` names it `strata-1m.localhost`: same loopback listener, four grouping keys,
four rows. `strata.localhost` is a real
`*.localhost` name — systemd-resolved answers it `::1` on this host, and the same refuse-then-fall-back
behaviour measured `200` from it — `strata.localhost` is NOT a reserved spelling (`strata-1m.localhost` is the
same class of name). `scripts/apply.sh --hermes`
writes exactly that quartet; setting any two
equal silently drops that provider's row from every home.

**Compaction follows the model you pick.** `compression.threshold_tokens` is unset (an absolute cap of 98304 stops a
256K/512K model at 37.5% of its window), so `threshold: 0.75` applies to the window the selected model resolves — 98304
at 131072, 196608 at 262144, 393216 at 524288. Every `auxiliary.*` task is `provider: auto` with no `model`, so compaction, title
generation and memory rewrite run on the model that is selected instead of 404ing on a build the server is not
serving; `delegation` carries no route, so children inherit the parent's. The window is resolved from an alias's
`context_window` first, then the provider entry's `models.<id>.context_length` (or the entry-level
`context_length`), matched on base URL. There is no `model_overrides` section: an earlier install wrote the same
numbers four times over (four provider spellings — `strata`, `custom:strata`, `strata-256k`,
`custom:strata-256k` — × 23 ids = 92 stanzas per home), and because the four providers differ in base-url spelling
the URL-scoped lookup already answers correctly for all routes. Deleting the table was measured to leave every
route's resolved window unchanged (262144 on the `localhost` row, 524288 on the `strata.localhost` row, 131072 on the `127.0.0.1` row).

No model id ever carries a `-256k`/`-512k` suffix. The server serves one id per build; an id like
`qwen4-35b-a3b-ud-q6_k_xl-256k` exists nowhere on it, so picking it answered
`HTTP 404: … currently serving 'qwen4-35b-a3b-ud-q6_k_xl'`. The 256K/512K context is carried by the provider
(`context_length: 262144` / `524288`) and by the `-256k` / `-512k` alias's `context_window`, never by the model id.

A 262144 run is `strata-serve <row>-256k`, a 524288 run `strata-serve <row>-512k` (or `--context 262144` / `--context 524288`),
which writes `--max-context 262144` / `524288` into the
installed run config and into `args_written`; a 128K launch writes 131072 back. An alias's `context_window` must
match whatever context the engine it points at is actually serving: use the `-256k` alias while the 256K row runs,
the `-512k` alias while the 512K row runs, the plain alias while the 128K row runs.
The README's "Using it from Hermes" has the per-profile command if another machine still disagrees with
`/v1/models` → `max_model_len`.

## Adding it

`hermes config set` is the supported path (the file itself is protected from direct edits):

```sh
K=model.aliases.strata        # or model.aliases.strata-256k / model.aliases.strata-512k
# every home on this host: "" is the default profile, the rest live under profiles/
for p in "" ai-matrix-trends hermes-llm llgenie-architect llgenie-tester local-llm \
         llgenie-business-analyst llgenie-ci-pipelines-maintainer llgenie-documentation-maintainer \
         llgenie-engine-improver llgenie-issse-implementer llgenie-planner llgenie-pr-merge-conflict \
         llgenie-pr-reviever llgenie-product-manager llgenie-security llgenie-status-keeper \
         probe-lane-2836 singularity; do
  P=""; [ -n "$p" ] && P="-p $p"
  hermes $P config set $K.model         qwen4-35b-a3b-ukisai-gsq-rco-iq3_s --force
  hermes $P config set $K.provider      custom                        --force
  hermes $P config set $K.base_url      http://127.0.0.1:8080/v1      --force
  hermes $P config set $K.key_env       STRATA_API_KEY                --force
  hermes $P config set $K.context_window 131072                      --force
done
```

Then select it per run: `hermes -p <profile> -m strata` (or `-m strata-256k` / `-m strata-512k`).

`./scripts/apply.sh --hermes` is the whole thing in one call: it writes all four providers
(`strata` 131072, `strata-256k` 262144, `strata-512k` 524288, `strata-1m` 1048576 — same ids, as `strata serve` spells them), the four route aliases, and the
served model as each home's `model.default`/`model.provider`/`model.context_window`, then re-reads `/v1/models` and
fails if any home's default is an id the server would 404.

The alias must not claim more context than the server reports (`/v1/models` → `max_model_len`), or a long session
runs past what the engine holds and the oldest turns are dropped — one of the documented causes of looping.

The reverse drift has the same effect at the client: on 2026-12-11, 13 of the 19 homes still claimed 131072 for
`strata-qwen4-iq2-s` while the engine was serving 262144, so long agent sessions were trimmed against a stale window.
The 19 homes are brought to the same window by `scripts/apply.sh --hermes`, and `compression.threshold_tokens` is
kept below it — the loop fix this repo records in the top-level README, "The client side of the same loop".
