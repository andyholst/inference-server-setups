# Measured records — Qwen4-35B-A3B

The measurements behind the shipped setups: the `strata tune auto` sweep, the running 256K setup, the
KV-residency experiment and the sampling read-back. Records, not instructions — the README points here.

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
`docs/loop-guards.md`, "The penalty window has to be longer than the loop").
