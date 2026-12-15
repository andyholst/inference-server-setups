# inference-server-setups

Reproducible records of local inference-server setups that were measured on real hardware: the Strata launch
preset, the model run config (including the anti-repetition sampling block) and the matching Hermes model preset.

Every setup here is the artifact that was actually running, copied verbatim — not a description of it.

## Setups

| Setup | Model | Context | Engine | Measured decode |
|---|---|---|---|---|
| `qwen4-35b-a3b-iq3_s-128k` | Qwen4-35B-A3B GSQ-RCO IQ3_S | 131072 | Strata control 0.1.78, CUDA | 118.5 → 144.0 tok/s |
| `qwen4-35b-a3b-iq2_s-128k` | Qwen4-35B-A3B GSQ-RCO IQ2_S | 131072 | Strata control 0.1.78, CUDA, MTP drafter | 295.6 tok/s (median of 4×256 greedy) |

The first row is the tuned IQ3_S install. The second is the IQ2_S install at 128K, the fastest measured here.

**Also served, not measured yet:** Qwen3.8-Flash-Next (Unsloth UD-IQ1_M 39.2 GB and UD-Q2_0 41.7 GB, three shards
each, one shared 28.8 GB n-gram table linked into both). They are in the menu and in every home's provider rows;
no decode/prompt numbers have been taken on them here. Fetch with `models/fetch-flashnext.sh` (or
`fetch-all.sh --only flashnext`), write their run configs with `strata-serve --setup-only ud-iq1_m` / `ud-q2_0`.

Both served models are listed at **two contexts**: 128K (131072) and 256K (262144). The wrapper's model list carries
each of the 27 builds twice (rows 01-27 are 128K, rows 28-54 the same models at 256K), `strata/launch-presets/` ships
a preset for each build at each context (54 files), and every Hermes home gets that menu as **two provider rows**
plus **two route aliases** — `strata` (131072) and `strata-256k` (262144), both naming the model the server is
actually serving. The alias layer is a shortcut, not a second copy of the menu: per-model aliases were tried (48 of
them, one per build per context) and said 46 things twice while implying a choice the server never has at one moment.

Each home also carries **two custom providers**, `strata` (131072) and `strata-256k` (262144), and both list the
**same model ids** — exactly the names `strata serve` reports on `/v1/models` (`qwen4-35b-a3b-ud-q6_k_xl`, …). No
model id ever carries a `-256k` suffix: the server does not serve one, and a picker entry for it answered
`HTTP 404: … currently serving 'qwen4-35b-a3b-ud-q6_k_xl'`. The `-256k` marker lives on the alias NAME and in the
provider's `context_length`, never in a model id.

A 256K row is the 128K row with the context changed: `strata-serve <name>-256k`, `strata-serve --context 262144
<name>`, or a 256K row number (28-54) starts the same model with `--context 262144` and writes 262144 into the
installed run config's `--max-context` (in `args` and `args_written`); a 128K launch writes 131072 back. The
sampling block and loop guards are per model, so both contexts load the same one. Use the Hermes alias whose
`context_window` matches the context the server was started at. The measurement sections below were taken while the
first 256K preset set existed; where they name a preset path, that path is historical, and the 256K presets are
shipped again in this repo.

Hardware the numbers were taken on: RTX 4090 Laptop GPU (16 GiB, driver 620.85.02), 62 GiB RAM, Linux 7.3.6.

## Layout

```
strata/
  launch-presets/*.json                                  one preset per served model per context (54): 27 at 128K
                                                         (context 131072) and the same 27 at 256K (context 262144).
                                                         Vision off, and the engine flags that model's run config
                                                         was written with. Name is "<model id> 128K" / "<model
                                                         id> 256K" and the file is slug(name).json, which is how
                                                         `strata launch --preset` looks one up. `strata-serve
                                                         --presets` reports any preset missing or stale for its row.
  model-configs/strata-qwen4-35b-a3b-gsq-rco-iq3_s.json   the installed run config (sampling, repeat_stop_tokens,
                                                         reasoning_loop_recovery "stop", reasoning_budget_tokens
                                                         16384, --max-context 131072 in args and args_written)
  model-configs/strata-qwen4-35b-a3b-gsq-rco-iq2_s.json   the IQ2_S installed config (same sampling + loop guards +
                                                         thinking budget; MTP drafter on)
  model-configs/strata-qwen4-35b-a3b-gsq-rco-iq3_xxs.json  the IQ3_XXS installed config (same sampling + loop
                                                         guards + thinking budget; MTP drafter on)
  tuning-presets/gsq-rco-iq3_s-128k-hermes-tuned.json     tuning-preset store record for the IQ3_S sweep (--spec 3);
                                                         apply.sh installs it into ~/.config/strata/presets/<id>.json
                                                         so `strata presets list` / `show` see it on the host
hermes/
  model-presets/strata-aliases.yaml                       the two route aliases (strata 131072, strata-256k 262144;
                                                          endpoint only, no sampling)
  model-presets/strata-providers.yaml                     the two custom providers (strata 131072, strata-256k
                                                          262144), each listing the model ids strata serve reports
  profile-default.yaml                                    sanitized default-profile inference config (model, providers,
                                                          auxiliary, delegation, compression, context; no keys/paths)
scripts/
  apply.sh                                                installs the presets, the run configs, the wrapper and
                                                         the download scripts, then writes both providers, the two
                                                         route aliases and the served default into every home, and
                                                         verifies each home's model.default against /v1/models;
                                                         prunes its own backups
  strata-serve                                            lists the builds in ~/models at both contexts (128K and
                                                         256K), writes the picked model's run config for the
                                                         chosen context (parameters only, no download), keeps its
                                                         presets current and starts `strata serve --profile`
models/
  DOWNLOAD-COMMANDS.md                                    the download plan for ~/models: folder layout,
                                                          sources and pinned revisions
  fetch-qwen4.sh  fetch-inkling.sh  fetch-all.sh          the resumable chain those commands run; --check reports
                                                          what is missing, WITH_V2=1 also keeps the earlier
                                                          Compact/Balanced generation under v2/<tier>/
```

The strata trees carry one generation per tier by default (Compact 15.3 GB, Balanced 24.9 GB, Ultra 28.1 GB — the
`-v3` packs the 0.1.80 FILES table pins). `WITH_V2=1 ./fetch-all.sh` also fetches the earlier Compact (11.5 GB) and
Balanced (22.6 GB) bytes and archives them under `v2/compact/` and `v2/balanced/`; Ultra never had one. They are
archives, not served builds — the wrapper reads the plain names. Never park the old generation as `*.v2-old` beside
the pack: the engine's update recovery reads that as a crashed swap and restores it over the current pack on the
next serve, silently reverting v3 to v2.

There is no 256K tuning-preset record on purpose: the sweep measured at 131072, and `--spec 3` is carried into
the 256K preset as a launch flag rather than copied into a tuning record that would claim a measurement never
taken at that context (the shipped 256K presets carry the same engine flags as their 128K twin).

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

## Currently serving: Qwen4-35B-A3B IQ2_S at 256K, with the MTP drafter

This is the setup on this host as of 2026-12-11 22:45 and the recommended one for this hardware and for long agentic
work (Strata control 0.1.78, engine 0.1.77-cuda13, sm_89): the `qwen4-35b-a3b-gsq-rco-iq2_s` pack at **262144**
context on port 8080, MTP drafter on, and the same anti-repetition sampling block as the 128K preset. `/health`
reports `max_context: 262144` and `loaded: true`; `/v1/models` reports `max_model_len: 262144`; `/props` reports
`n_ctx: 262144` with the config's sampling parameters as the server defaults (see "Sampling").

The engine argv, verbatim from `~/.local/state/strata/launch/gsq-rco-iq2_s-256k.engine.log` (wrapped here, one
line on disk):

```
.../shapes/q4_lite/engine/0.1.77-linux-x86_64-cuda-cuda13/strata --serve \
  --pack /home/asimov/models/packs/qwen4-35b-a3b-gsq-rco-iq2_s \
  --native /home/asimov/models/models/qwen4-35b-a3b/trunk40-GSQ-RCO-IQ2_S.gguf \
  --native-dense-gguf /home/asimov/models/models/qwen4-35b-a3b/trunk40-GSQ-RCO-IQ2_S.gguf \
  --ple-gguf /home/asimov/models/models/qwen4-35b-a3b/Qwen4-35B-A3B-UD-Q6_K_XL-00002-of-00002.gguf \
  --expert-profile /home/asimov/models/models/qwen4-35b-a3b/expert-profile-40x256.bin \
  --expert-cache auto --prefill 4096 --vram-reserve-mib 512 --kv int8 --max-context 262144 \
  --kv-resident 32768 --conversation-cache-mib 13056 \
  --mtp /home/asimov/models/models/qwen4-35b-a3b/mtp-rt-blk40 --spec 3 --spec-min-p 0.5
```

It is the 128K setup above with `--max-context 262144`. Nothing else in the IQ2_S run config differs: same quant,
same MTP drafter, same sampling block, same `--kv-resident 32768`, same conversation cache.

### Where the flags come from

- The launch preset the person used at the time ("GSQ-RCO-IQ2_S 256K", created 22:45:30) is no longer in this repo:
  IQ2_S pack, 262144 context, port 8080, `tune: skip`. Today the same run comes from `strata-serve --context 262144`.
- `strata/model-configs/strata-qwen4-35b-a3b-gsq-rco-iq2_s.json` is the installed config, and the launcher now
  records the context it was launched with: both `args` and `args_written` carry `--max-context 262144`. The context
  is therefore not a preset-only value — a 256K launch leaves the installed config claiming 262144, and a later 128K
  launch rewrites it to 131072.
- Its `args` still end in `--spec 2` — the plain GGUF start. The `qwen4_mtp` + `qwen4_mtp_mode: auto` +
  `qwen4_mtp_spec: 3` block turns the drafter on, and `serve/qwen4_kind.py` strips `--spec`/`--spec-min-p` for a
  GGUF build and re-adds `--spec 3 --spec-min-p 0.5` from `qwen4_mtp_spec`, so the engine runs `--spec 3` and not
  the `--spec 2` written in `args`. Editing `--spec` in `args` does nothing while MTP is on.
- `--conversation-cache-mib 13056` is not in the config either: `strata_control/conversation_cache_size.py` raises
  the engine's 8 GiB auto cap to 40 % of the free RAM above the floor (capped at 25 % of RAM and 128 GiB) on a PC
  with the RAM. 13056 MiB is what this 62 GiB host got. The engine also opened an SSD spill tier under
  `~/models/conversation-spill/` with up to 32768 MiB.

### What it costs (startup log)

- PLE table 20.3 GiB from the `--ple-gguf` file, in mapped host memory (`--ple-io ram` chosen by the residency
  policy; not locked because `RLIMIT_MEMLOCK` is 0 — `ulimit -l unlimited` is measured up to 6 % faster decode).
- KV streaming: 32768 of 262144 cells per QSA layer in VRAM, the K/V in 2.58 GiB of pinned host RAM. At 256K that
  resident share is 12.5 % of the context (the same `--kv-resident 32768` is 25 % of 131072), so long sessions
  stream most of the KV — the log shows 94.92 % of 3,656,100 block reads hitting VRAM with 747.9 MiB read from RAM
  in one long run. The IQ3_S 256K preset uses `--kv-resident 64768` for exactly this reason; raising the IQ2_S
  preset to match was measured on 2026-12-11 and bought nothing — see "KV residency at 262144" below.
- MTP draft layer 542 MiB VRAM; expert arena ≈ 9 GiB host RAM with AVX-2 CPU expert kernels; PCIe probe 1.8 GB/s
  → `pcie_frac 0.05`, raised to a 0.10 PCIe share for 15 pool workers at serve time; 16 Ada exact speed switches on
  by default (`STRATA_SM89_PERF=0` turns them off).

### Measured

- No clean 256K decode measurement was taken: the engine has been serving interactive sessions since it started.
  What the live log shows (contended — other clients were generating), for scale only: replies of 257 tokens at
  222.5 tok/s, 513 tokens at 168.1 tok/s and 1118 tokens at 177.0 tok/s; a 262-token run during prefill read
  224.3 tok/s on the 128K preset, so treat all of these as under-load figures, not the preset's ceiling.
- Prefill at this context is real: 56,986 tokens read in 19 s (≈3,000 tok/s) and 89,596 in 31 s (≈2,900 tok/s) from
  a cold cache; a 130,232-token prompt read in 2 s off the conversation cache.
- The server runs `--parallel 1`, so two clients serialize: a 128-token greedy probe submitted while another client
  was prefilling a 17k prompt took 90 s wall. That is queueing, not the model — the same tokens come back in
  seconds on an idle server.

### KV residency at 262144: measured, no gain

`--kv-resident 32768` is 12.5 % of a 262144-cell context, and the IQ3_S 256K preset uses 64768 (24.7 %). Raising
the IQ2_S value to match was tried on 2026-12-11 and did not pay for the VRAM it costs:

| `--kv-resident` | VRAM while serving | short prompt, 256 tokens | 37,332-token prompt, 256 tokens | block reads that missed VRAM |
|---|---|---|---|---|
| 32768 (kept) | 14,186 MiB | 231.6 tok/s (229.5 / 235.5 / 231.6) | 215.7 tok/s (195.1 / 215.7 / 221.3) | 5.1 % |
| 64768 (tried) | 14,514 MiB | 233.3 tok/s (229.0 / 233.3 / 236.0) | 188.3 tok/s (— / 183.8 / 188.3) | 2.8 % |

Method: the same install and preset, `temperature 0`, `max_tokens 256`, three runs per prompt, the server
restarted between the two arms; the decode rate is the engine's own `[strata] done: … tok/s` line, not a wall-clock
estimate. Doubling the reservation halves the streamed K/V traffic (the miss share above) for +328 MiB of VRAM, and
decode does not move: +0.7 % on the short prompt (noise) and no gain on the long one.

The long-prompt numbers are the weakest part of that table and are labelled as such: both arms ran while this
host's interactive session was generating 80k–105k-token replies, the server is `--parallel 1`, and one 64768 run
returned no engine rate line at all. What the live traffic does show is the useful part — 80k–105k-token replies
decode at 380–385 tok/s with MTP draft acceptance at 98.6–99 %, so KV streaming is not what limits decode here.
A clean sweep needs an idle port 8080: `strata tune run --engine <engine> --backend cuda --model
qwen4-35b-a3b-gsq-rco-iq2_s --context 262144 --repeats 3`, which boots its own engine and drives the API.

### Sampling

The installed config carries the IQ3_S `sampling` block and loop guards (temperature 0.7 / top_p 0.8 / top_k 20 /
min_p 0, presence_penalty 1.5, repetition_penalty 1.1, penalty_last_n 256, repeat_stop_tokens 256,
reasoning_loop_recovery recover). It applied to the live 256K server at startup, from two independent reads:

- `~/.local/state/strata/runtime/launch-gsq-rco-iq2_s-256k.server.log`:
  `[strata] sampling defaults from the config: temperature=0.7, top_p=0.8, top_k=20, min_p=0.0, presence_penalty=1.5, repetition_penalty=1.1, penalty_last_n=256`.
- `GET /props` on the running server:
  `{"default_generation_settings": {"n_ctx": 262144, "params": {"temperature": 0.7, "top_p": 0.8, "top_k": 20, "min_p": 0.0, "presence_penalty": 1.5, "repeat_penalty": 1.1, "repeat_last_n": 256, "n_predict": -1}}}`.

The block is per model, so the 128K and 256K presets load the same one; started before 2026-12-11 22:26 it had
none, and requests naming no sampling fell through to the server's Qwen4 card defaults
(`serve/server_parts/http_api.py`, `MODEL_CARD_SAMPLING["qwen4exp_q4_lite"]`) — thinking
`temperature 1.0 / top_p 0.95 / top_k 20` with NO penalty, non-thinking `temperature 0.7 / top_p 0.8 / top_k 20 /
presence_penalty 1.5`. An explicit `temperature: 0` stays greedy. A restart of a launch preset picks the block up;
the 22:45 launch did. Both reads are the 2026-12-11 state: `penalty_last_n` is 2048 since 2026-12-12 (see
"The penalty window has to be longer than the loop" below).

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
  "presence_penalty": 1.5, "repetition_penalty": 1.1, "penalty_last_n": 2048
},
"repeat_stop_tokens": 256,
"reasoning_loop_recovery": "stop"
```

The engine also runs with `--suffix-draft 0` in `args` since 2026-12-12 (MTP is the only drafter; see the section
below).

`sampling` is the server's default for requests that name no sampling (request fields win; an explicit
`temperature: 0` stays greedy, but the penalty fields still merge in). `repeat_stop_tokens` ends a reply that
repeats one token 256 times in a row. `reasoning_loop_recovery` detects repeated passages in the thinking
(coverage ≥ 0.25 over the last 2,000 words) and resumes with the low-effort instruction instead of grinding.

The IQ2_S config in "Currently serving" ran long interactive sessions on the card defaults without looping, until
2026-12-11 it entered repetition mode in long agentic sessions (engine log: 29k–35k-token runaway generations from
fresh prompts and 18k–26k-token generations over 60k–120k reused contexts, MTP/suffix draft acceptance 80–93 %).
The block above was copied into the IQ2_S installed config, the live launch json and this repo's record on
2026-12-11 (`.bak-20261211-222649` backups beside each), and the 22:45 launch of the 256K preset loaded it — the
startup line and `/props` both report it (see "Currently serving" → "Sampling"). It is the same block at both IQ2_S
contexts because it lives on the model, not on the preset.

All three Qwen4-35B-A3B installs on this host now carry it, at every context each is launched with:
`qwen4-35b-a3b-gsq-rco-iq2_s`, `qwen4-35b-a3b-gsq-rco-iq3_s` and `qwen4-35b-a3b-gsq-rco-iq3_xxs` (the
131072 IQ3_XXS install, thinking high and MTP on, was the last one without a block — added the same evening,
`.bak-20261211-225619` beside it; it applies the next time that model is launched). A model install that has
`thinking: on` and no `sampling` block is exactly the repeating setup: it inherits the card defaults, which give
thinking mode no penalty at all.

### The penalty window has to be longer than the loop (2026-12-12)

A loop that a 256-token window cannot see: **an agent replaying one tool call**. Measured on this host,
`qwen4-35b-a3b-gsq-rco-iq2_s` at 262144, thinking on / effort high, MTP drafter on, `--suffix-draft` at its default:

- One Hermes turn (session `local-ee8b475a…`, the llgenie sweep) issued the same compound `git`/`grep`/`gh`
  command **54 times**, every reply exactly 833 tokens (≈180 thinking + the same tool-call JSON). The thinking text
  was byte-identical across turns; the prompt grew 115k → 147k tokens with 100 % prompt-cache reuse, 318 requests
  and every one of them logged `drafts accepted 758 of 759` (one 739/740).
- The repeated block is ~650 tokens, and `penalty_last_n` was **256**: no token inside the block ever fell inside
  the window, so `presence_penalty 1.5` and `repetition_penalty 1.1` had nothing to act on.
- `repeat_stop_tokens: 256` cannot cover it either (see `serve/server_parts/base.py`): it ends a reply that repeats
  **one token** 256 times in a row, not a multi-hundred-token passage.
- The engine's own prompt-lookup drafting worked against the model: `--suffix-draft` (default 3) drafts "from an
  earlier repeat of the last N+ tokens of context", and the log shows `suffix drafts: 69 windows, 758 of 759 drafts
  accepted` on **every** request — the drafter was proposing the earlier copy of the block and the target accepted it.

So all three Qwen4 run configs now carry `penalty_last_n: 2048` (a window comfortably longer than a tool-call block,
still well inside one model file) and `--suffix-draft 0` in `args` (MTP stays the drafter; the suffix windows are
gone). Verified on the restarted 256K server:

- `GET /props` → `"repeat_last_n": 2048` (was 256), the rest of the block unchanged.
- engine cmdline → `--suffix-draft 0 --spec 3 --spec-min-p 0.5 --max-context 262144`.
- engine log on a fresh 300-token request: `132 generated … 222.7 tok/s, drafts accepted 66 of 119` — MTP drafting
  still active, and no `suffix drafts:` line any more.

`penalty_last_n` is a sampling default the server applies per request, so it took effect with the restart of the
installed config, not with the client. The client side mattered too: the loop only ended when the turn died — the
tool-loop guard had already stubbed 50 of the 54 calls as byte-identical and the model kept re-issuing them, which
is a client-side limit, not something the engine can break.

## The 2026-12-11 loop, after the sampling block was in: `recover` is inert on Qwen4

The sampling block is not enough on its own, and the guard it was paired with does not work on this model family. The
same evening the block was loaded (server started 23:08, `/props` and the startup line both show it), an agent session
on this host produced a **19,346-token reply that never left thinking** — 73 s, the rate climbing 147 → 273.7 tok/s as
the MTP drafts kept being accepted (13,520 of 16,975), until the client disconnected and the server cancelled it.
Another reply that hour ran 9,510 tokens with 6,286 of 8,413 drafts accepted. The server log has **no**
`repeated reasoning detected` line: `reasoning_loop_recovery: "recover"` was loaded and did nothing.

Why: `recover` restarts the reply by swapping the first system message's high-effort sentence for the low one
(`focused_recovery_prompt`, `serve/server_parts/base.py`), and it looks for the long sentence
`EFFORT_TEXT["xhigh"]` — "Reasoning effort is set to xhigh. Please think carefully through the task, validate key
assumptions, consider plausible alternatives, and prioritize correctness, consistency, and clarity in the final
answer." Qwen4's template never writes that sentence: its whole effort header is the one line
`Reasoning effort is set to <word>.` (`tokenizer/chat_template.jinja`). The sentence is therefore never in a Qwen4
prompt, the function returns `None`, and the recovery branch silently continues generating — for every effort level.
`"stop"` is the mode that works here: it ends the reply from the same detection, with no prompt dependency.

What was applied, in all three Qwen4 install configs on this host and in this repo's copies:

```json
"repeat_stop_tokens": 256,
"reasoning_loop_recovery": "stop",
"reasoning_budget_tokens": 16384
```

`reasoning_budget_tokens` is the second line of defence: even a loop the passage detector cannot see is cut at 16,384
thinking tokens, the server writes its wrap-up line and `</think>`, and the model answers from there instead of
generating forever. Measured on the 23:53 relaunch: the detector *does* see this shape once `"stop"` is the mode —

```
[strata] the thinking repeated the same passages (coverage=0.587) at 3072 tokens: ended as "length"
        (reasoning_loop_recovery: "stop" in strata-<model>.json; remove it to turn this off)
[strata] done: 3072 tokens in 13 s (235.1 tok/s) (length, cancel=False)
```

— so the budget is the bound for what the detector misses, and the guard itself ends the reply when it fires (the
client then sees `length`, not a distinct reason; noted upstream). `0` turns the budget off; both keys apply from the
next launch of a preset — the engine reads its run config at startup — so the 23:08 instance kept `"recover"` until
the 23:53 relaunch picked them up.

The same block, `repeat_stop_tokens 256`, `"stop"` and the budget are written into every Qwen4 run config under
`~/.local/share/strata/install/` (and any saved Qwen4 launch config under `~/.local/state/strata/launch/`; the
`*.choices.json` files there are the launcher's choice records, not run configs, and are left alone). `apply.sh`
seals every Qwen4 config on disk and `strata-serve` seals the ones it writes, so a regenerated profile keeps the
fix. A verification pass re-reads every Qwen4 run config on the host and asserts the sampling block, the token
guard, `"stop"` and a positive budget: 18/18 PASS (2026-12-14).

Two checks reproduce this without starting an engine:

```sh
./scripts/verify-qwen4-loopfix.py                       # every Qwen4 run config carries the fix
python3 scripts/test-recover-inert-on-qwen4.py          # recover's search string is in no Qwen4 header
```

The second one imports the installed `serve` code (newest control component) and reads the pack's
`chat_template.jinja`; it asserts that `focused_recovery_prompt` returns `None` on a Qwen4-shaped prompt and
still finds the long sentence when one is present — the reproduction of why `"recover"` was a silent no-op.

The trade-off is documented by Strata itself (`docs/DETAILS.md`, "Config keys"): the passage detector can mistake
repeated useful code for a loop, and `"stop"` then ends that reply. Retries are cheaper than a 19k-token runaway;
raise the budget or switch to `"recover"` (inert on Qwen4 today) per taste. GitHub issue `#9302` in the Strata repo is
the user thread this came from — its maintainers suggest `recover` + a budget, and the `recover` half does not hold on
Qwen4.

### The client side of the same loop: window mismatch

Issue `#9302`'s leading hypothesis for agent loops is the **client** window, not the engine: a client whose model
entry claims less context than the server holds trims or summarizes old tool results first, the model no longer sees
what it read, and it reads the same file again in the same 200-line page. Hermes had exactly that drift on this host:
the profile's default model entry still claimed `context_window: 131072` in 13 of the 19 home profiles while the
server was serving 262144. The per-build alias that carried the stale window is gone; the window now comes from
`model.default` + the provider row, and `./scripts/apply.sh --hermes` re-derives both
from `/v1/models`. The fix it left behind is the compaction shape documented under "Compaction follows the model you
pick".

## Applying

```sh
./scripts/apply.sh --dry-run     # show what would change
./scripts/apply.sh               # presets + model configs + strata-serve (~/bin) + the download scripts (~/models)
./scripts/apply.sh --hermes      # also add the model aliases to the Hermes profiles listed
```

Manual equivalent:

```sh
cp strata/launch-presets/*.json       ~/.config/strata/launch-presets/
cp strata/model-configs/*.json        ~/.local/share/strata/install/
cp scripts/strata-serve               ~/bin/
strata launch --preset "qwen4-35b-a3b-gsq-rco-iq3_s 128K" --no-tui
strata launch --preset "qwen4-35b-a3b-gsq-rco-iq2_s 128K" --no-tui      # the IQ2_S + MTP setup at 131072
bin/strata-serve --context 262144 gsq-rco-iq2_s                      # 262144 instead: no preset needed
```

## Adding a model to the menu — the five steps

The chain that put Qwen3.8-Flash-Next UD-IQ1_M/UD-Q2_0 in the menu, in order. Any new build follows the same path;
nothing in the engine downloads a model by itself.

```sh
# 1. fetch the files into ~/models/<family>/<build>/ beside a shared/ folder
#    (layout and pinned revisions: models/DOWNLOAD-COMMANDS.md)
./models/fetch-flashnext.sh                    # or fetch-all.sh --only flashnext|qwen4|strata|inkling

# 2. write its run config AND its launch preset — this is `strata install`: it checks every
#    shard by SHA-256, cuts the pack, writes ~/.local/share/strata/install/strata-<family>-<model>.json
#    and ~/.config/strata/launch-presets/<family>-<model>-128k.json
strata-serve --setup-only ud-iq1_m
strata-serve --setup-only ud-iq1_m-256k        # the -256k suffix writes the 256K preset too

# 3. copy the presets into the repo — apply.sh installs from here, and apply.sh --hermes
#    derives the Hermes model ids from these files (family + "-" + model, lower-cased)
cp -p ~/.config/strata/launch-presets/unsloth-ud-iq1_m-*.json strata/launch-presets/

# 4. add one row per build to ENTRIES in scripts/strata-serve
#    "<family>|<model>|<gguf|strata>|<folder under ~/models>|<file that must exist>||<label> <size> GB"

# 5. push it everywhere, then check
./scripts/apply.sh --hermes                    # presets + wrapper + download scripts + both provider rows
strata-serve --list                            # the new rows: READY, cfg:yes
strata-serve --presets                         # its 128K/256K presets: ok
git add -A && git commit -m 'models: add <build> to the served set'
```

A row whose files are absent reads `ABSENT`; a row whose folder exists without the file reads `DOWNLOADING`; a
partial file reads `PARTIAL`. None of those states blocks `apply.sh` — the id simply appears in the menu once the
preset exists, so write the presets in the same breath as the run config.

## Serving any model in `~/models` from a menu

`~/bin/strata-serve` (kept here as `scripts/strata-serve`) is the non-TUI counterpart of `strata launch`: it lists
every build the download plan puts in `~/models`, and for the one you pick it writes that model's default run config
and starts it with `strata serve --profile`.

```sh
strata-serve                       # picker (fzf, then gum, then numbers) -> default run config -> strata serve
strata-serve --list                # STATE (ready / downloading / partial / absent), quant + size, config written?
strata-serve gsq-rco-iq2_s --port 8080
strata-serve -n balanced           # print the install + serve commands for one model, run neither
strata-serve --setup-only 06       # write that model's run config and stop
strata-serve --verify [model...]   # every downloaded model: start it, wait for /health, stop it, next
strata-serve --tune [model...]     # strata tune auto at 128K; keep/sync a new preset only on a decode speed-up
strata-serve --context 262144      # parameters live in the run config: --context --kv --vision --mtp rebuild it
```

What the wrapper holds to, on top of the launcher's defaults:

- **A 128K floor.** every install carries `--context`, 131072 (128K) by default, and a smaller ask is refused rather
  than written; a bigger one is accepted (`--context 262144` for the 256K runs).
- **Complete weights only.** a row is READY when the file the plan fetches is there, matches the size the plan prints
  (within 3%), and no `.incomplete` / `.part` is left under that folder. Otherwise it reads PARTIAL and the run is
  refused before setup sees it: a truncated copy is what turns into `unsupported or truncated tensor` after 27 GB of
  splitting, not at the moment the download stopped.
- **No pictures.** every model is installed with `--vision no`, and a run config that still has vision on is rewritten
  once instead of being served that way — which is also what lets `UD-Q6_K_XL` and `UD-Q8_K_XL` fit: with the vision
  encoder resident they ran out of prefill buffers on a 16 GB card.
- **Nothing to answer on start.** the serve is exec'd with stdin on `/dev/null`, so a question, if one is ever printed,
  gets EOF instead of a prompt.
- **`--verify`** is that check done for you: one model at a time, `/health` printed with model, context and images,
  the engine stopped — including the case where it outlives the wrapper and keeps holding the card — then the next.
  A model the card cannot hold is reported as such; only a real start failure counts as a failure.

The config it writes is exactly the one a first `strata launch --model-path <folder>` writes
(`strata-<family>-<model>.json` in `~/.local/share/strata/install`), produced by the same
`setup.py --yes --no-start --family … --model … --gguf-dir …`, so the defaults are the launcher's defaults. The one
difference is what the wrapper refuses to do: it never lets a serve start turn into a download. `--gguf-dir` makes
setup read the files in place (a companion that is missing is switched off, not fetched), and a model whose shard is
still downloading is refused with the `tail -f ~/models/fetch.log` that says when it will be there. Weights come only
from `models/fetch-*.sh`.

A trunk setup rejects is rebuilt rather than reported: the prepared files under
`~/models/models/<family>/prepared/<MODEL>` and the pack under `~/models/packs/<family>-<model>` are both derived from
the GGUF, so the wrapper drops them and runs the install once more when setup calls its own copy truncated.

The first serve of a model does cut that model's prepared files once — the trunk view and the pack under the data
folder (`~/models`), 27 GB for `UD-Q4_K_XL`, less for the GSQ quants — and every later serve of it only reads the run
config.

## Using it from Hermes

The alias only names the endpoint — Hermes has no config key for sampling on a custom provider, so the
sampling stays server-side: both Qwen4 run configs (IQ3_S and IQ2_S) carry the anti-repetition block above, and
only a server started from a config without one falls back to the Qwen4 card defaults.

```yaml
# the two providers: same model ids, one context each (scripts/apply.sh --hermes writes both)
providers:
  strata:                       # 128K
    name: strata
    base_url: http://127.0.0.1:8080/v1
    key_env: STRATA_API_KEY
    api_mode: chat_completions
    context_length: 131072
    discover_models: false
    models:                     # exactly the ids /v1/models reports
      qwen4-35b-a3b-gsq-rco-iq2_s: {context_length: 131072}
      qwen4-35b-a3b-gsq-rco-iq3_s: {context_length: 131072}
  strata-256k:                  # 256K, the SAME ids
    name: strata-256k
    base_url: http://localhost:8080/v1   # NOT 127.0.0.1 -- see below
    key_env: STRATA_API_KEY
    api_mode: chat_completions
    context_length: 262144
    discover_models: false
    models:
      qwen4-35b-a3b-gsq-rco-iq2_s: {context_length: 262144}
      qwen4-35b-a3b-gsq-rco-iq3_s: {context_length: 262144}

model:
  aliases:                       # two route aliases, not a per-build copy of the menu above
    strata:
      model: qwen4-35b-a3b-ukisai-gsq-rco-iq3_s   # whatever the server serves
      provider: custom
      base_url: http://127.0.0.1:8080/v1
      key_env: STRATA_API_KEY
      context_window: 131072    # the 128K preset

    strata-256k:
      model: qwen4-35b-a3b-ukisai-gsq-rco-iq3_s   # same id: no model id carries -256k
      provider: custom
      base_url: http://127.0.0.1:8080/v1
      key_env: STRATA_API_KEY
      context_window: 262144    # the 256K preset
```

The model menu is the two provider rows (25 ids each), and a pick there needs no alias at all: `model.provider:
custom:strata-256k` resolves from the `providers:` entry. The aliases are the two names worth typing —
`hermes -m strata` / `hermes -m strata-256k` — and both name the build the server is serving when `apply.sh` runs
(or the home's own `model.default` when `/v1/models` is unreachable), so an alias never points at an id that answers
404. Per-model aliases (`strata-ud-q6_k_xl`, `strata-<name>-256k`, …) are gone: 48 of them restated the provider
menu a third time, two were byte-identical duplicates of the pair left here, and the offer of 23 builds implied a
choice the server never has at one moment — it serves one model and answers
`404: … not loaded; currently serving 'qwen4-35b-a3b-ukisai-gsq-rco-iq3_s'` for every other id.

`context_window` must match the preset the server was started with (`/v1/models` → `max_model_len`): 131072 for
the 128K preset, 262144 for the 256K one. An alias claiming more than the running engine holds lets a conversation
run past the window, the oldest turns are dropped, and the model starts looping — one of the documented causes.
`./scripts/apply.sh --hermes` re-derives both from `/v1/models`, writes them into all 19 homes and then verifies that
every home's `model.default` is the id the server is serving.

Add it to a profile with:

```sh
hermes -p <profile> config set model.aliases.strata.model qwen4-35b-a3b-ukisai-gsq-rco-iq3_s --force
# ... provider, base_url, key_env, context_window
hermes -p <profile> -m strata
```

A model id must exist in the provider the alias points at: `providers.strata` / `providers.strata-256k` list exactly
the ids `/v1/models` reports. If a picker entry 404s with "currently serving '<id>'", the config carries an invented
id (the old `<id>-256k` shape) — `./scripts/apply.sh --hermes` rewrites both providers from the launch presets.

### Compaction follows the model you pick

Three settings decide where a conversation gets compacted. Left on their defaults they all point at one fixed model,
which is wrong on a server that serves one build at a time:

| key | the wrong shape | the shape `apply.sh` writes |
| --- | --- | --- |
| `compression.threshold_tokens` | an **absolute** cap, e.g. 98304 — compacts a 256K model at 37.5% of its window | unset; `threshold: 0.75` scales with the window the selected model resolves (98304 at 131072, 196608 at 262144) |
| `auxiliary.*` (compaction, titles, memory rewrite, …) | pinned to `strata` + `qwen4-35b-a3b-ud-iq3_xxs` — every side call 404s whenever another build is the one being served | `provider: auto`, no `model`: the side call runs on the model that is selected |
| `delegation.model` / `.provider` | pinned to a build id | empty: a child inherits the parent's route |

The window itself is resolved from the model, in this order: an alias's explicit `context_window`, then the provider
entry's `models.<id>.context_length`, then the entry-level `context_length`, then a probe. The provider-entry lookup
matches on **base URL**, and that is why the two rows spell the same socket differently: `strata` names it
`127.0.0.1`, `strata-256k` names it `localhost` (both hit the same loopback listener; `localhost`'s `::1` attempt is
refused and the connect falls back — measured `200` from `127.0.0.1`). With the spelling split doing that work, a
per-model `model_overrides` table is unnecessary: it said nothing the two provider entries did not already say, and
it was written four times over (four provider spellings × 23 ids = 92 stanzas per home). It has been removed, and
removing it was measured to leave every route's resolved window unchanged.

That spelling split is not cosmetic: `/model` is built from `providers:` rows grouped by
`(base_url, credential, api_mode, extra_headers)` and a group keeps only its FIRST row
(`hermes_cli/model_switch_providers.py:1020`). With both blocks on `http://127.0.0.1:8080/v1` the picker showed one
`strata` row of 25 ids at 131072 and `strata-256k` was missing entirely — the 262144 set was unreachable from the
picker, while `-m strata-256k` still worked through the alias. Setting the two `base_url` values equal brings the
bug back; `scripts/apply.sh --hermes` writes the split pair into every home.

That matters for what `/model` promises: picking `custom:strata-256k` + any model id gets 262144 through the
provider row's per-model `context_length`; picking the `-256k` alias gets it through the alias's own
`context_window`. Both paths are written by `./scripts/apply.sh --hermes`.

## Notes

- The run config's absolute paths point at this machine's model tree (`/home/asimov/models/...`). Adjust them if
  your files live elsewhere; `strata models explain` prints what the launcher looks for.
- Thinking is on, and `max_tokens` counts the thinking: below ~1024 tokens the reply is all reasoning and no
  answer (the server reserves answer room only from 1024 up).
- The tuning preset (`tuning-presets/`) is a record; `strata presets effective` may report "the amount of memory
  changed" and defer it. The launch preset is what actually supplies `--spec 3`.
- After a tuning run, store the exported record in the repo and sync it to the host store:
  `strata presets export "<preset name>" > strata/tuning-presets/<slug>.json`, then `./scripts/apply.sh`
  (writes `~/.config/strata/presets/<id>.json`) and commit the file. Launch presets are stored the same way:
  `strata presets export` output under `strata/launch-presets/` is copied by the same script.
  `strata-serve --tune [model...]` automates the 128K sweep per tunable Qwen4 row: it runs `strata tune auto`
  on each row's 131072-context run config, keeps the new tuning preset active only when the outcome is
  `improved` and decoding tok/s actually rose, exports it to `strata/tuning-presets/<family>-<model>-128k-tuned.json`
  in this repo, and discards the preset (restoring any prior active one) otherwise. Inkling rows and rows without a run config are
  skipped; `STRATA_TUNE_MODE`, `STRATA_TUNE_TIME`, `STRATA_TUNE_GOAL` and `STRATA_TUNE_EXTRA` tune the sweep.
- `--spec 3` changes draft behaviour, so answers can differ slightly from `--spec 8` (the tuner prints this as
  `placement`). That trade was accepted for the speed gain.
