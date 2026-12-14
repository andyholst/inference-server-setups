#!/usr/bin/env python3
"""Assert every Qwen4 run config on this host carries the loop fix.

Scans the installed model run configs (~/.local/share/strata/install) and every saved launch
config (~/.local/state/strata/launch, skipping *.choices.json -- those are launcher choice
records, not run configs), selects the Qwen4 family by arch, and asserts:

  sampling            temperature 0.7, top_p 0.8, top_k 20, min_p 0.0,
                      presence_penalty 1.5, repetition_penalty 1.1, penalty_last_n 2048
  repeat_stop_tokens  256
  reasoning_loop_recovery  "stop"      (see test-recover-inert-on-qwen4.py for why not "recover")
  reasoning_budget_tokens  an integer > 0 (16384 in this record)

Exit 0: every Qwen4 run config carries the fix. Exit 1: at least one does not (listed).
Dirs can be overridden with STRATA_INSTALL_DIR / STRATA_LAUNCH_DIR.
"""
import glob
import json
import os
import sys

EXPECT_SAMPLING = {"temperature": 0.7, "top_p": 0.8, "top_k": 20, "min_p": 0.0,
                   "presence_penalty": 1.5, "repetition_penalty": 1.1, "penalty_last_n": 2048}
DIRS = (os.environ.get("STRATA_INSTALL_DIR") or os.path.expanduser("~/.local/share/strata/install"),
        os.environ.get("STRATA_LAUNCH_DIR") or os.path.expanduser("~/.local/state/strata/launch"))

fail = checked = 0
for folder in DIRS:
    for path in sorted(glob.glob(f"{folder}/*.json")):
        if path.endswith(".choices.json"):
            continue
        try:
            with open(path) as f:
                cfg = json.load(f)
        except Exception as exc:  # noqa: BLE001
            print(f"FAIL invalid json: {path}: {exc}")
            fail += 1
            continue
        if not str(cfg.get("arch") or "").startswith("qwen4"):
            continue
        checked += 1
        problems = []
        if cfg.get("sampling") != EXPECT_SAMPLING:
            problems.append(f"sampling={cfg.get('sampling')}")
        if cfg.get("repeat_stop_tokens") != 256:
            problems.append(f"repeat_stop_tokens={cfg.get('repeat_stop_tokens')!r}")
        if cfg.get("reasoning_loop_recovery") != "stop":
            problems.append(f"recovery={cfg.get('reasoning_loop_recovery')!r}")
        budget = cfg.get("reasoning_budget_tokens")
        if not (isinstance(budget, int) and budget > 0):
            problems.append(f"budget={budget!r}")
        name = path.rsplit("/", 1)[-1]
        if problems:
            fail += 1
            print(f"FAIL {name}: " + "; ".join(problems))
        else:
            print(f"PASS {name}")

print(f"\n{checked} Qwen4 run configs checked, {fail} failing")
sys.exit(1 if fail else 0)
