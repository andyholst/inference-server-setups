# Anti-repetition sampling and loop guards

Why the run configs carry a `sampling` block, `repeat_stop_tokens`, `reasoning_loop_recovery: "stop"`, a
16384-token thinking budget and `--suffix-draft 0` — and the failures that put them there. The shipped values
are in `strata/model-configs/`; `./scripts/apply.sh` re-seals them into every Qwen4 config on the host.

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
from `/v1/models`. The fix it left behind is the compaction shape documented in the README under "Using it from Hermes".
