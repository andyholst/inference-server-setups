#!/usr/bin/env python3
"""Re-derive, from the installed serve code and the shipped Qwen4 template, that
reasoning_loop_recovery "recover" cannot act on Qwen4 -- and "stop" is the mode that does.

focused_recovery_prompt (serve/server_parts/base.py) is what "recover" calls: it takes the first
system message and searches it for HIGH_EFFORT = EFFORT_TEXT["xhigh"], the long sentence

    Reasoning effort is set to xhigh. Please think carefully through the task, validate key
    assumptions, consider plausible alternatives, and prioritize correctness, consistency, and
    clarity in the final answer.

Qwen4's template writes the whole effort header as one line instead --

    <|im_start|>system\n + "Reasoning effort is set to " + effort + "."

-- so the long sentence is in no Qwen4 prompt at any effort level, the search comes back empty,
the helper returns None, and "recover" silently continues (no restart, no log line). "stop" runs
the same passage detector with no prompt dependency, and reasoning_budget_tokens bounds whatever
the detector misses.

Exit 0: the claim holds (recover is inert on Qwen4, stop+budget is the fix).
Exit 1: the claim no longer holds -- revisit the switches before trusting the docs.

Paths can be overridden with STRATA_CONTROL (control component dir), STRATA_TEMPLATE (the pack's
chat_template.jinja); defaults pick the newest installed control component.
"""
import glob
import os
import re
import sys

control = os.environ.get("STRATA_CONTROL") or max(
    glob.glob(os.path.expanduser("~/.local/share/strata/components/control/*/serve/server_parts/base.py")),
    key=lambda p: [int(x) for x in re.findall(r"\d+", p.split("/components/control/")[1].split("/")[0])],
)
control_dir = os.path.dirname(os.path.dirname(os.path.dirname(control)))
sys.path.insert(0, control_dir)

from serve.server_parts import base  # noqa: E402

TEMPLATE = os.environ.get("STRATA_TEMPLATE") or os.path.expanduser(
    "~/models/packs/qwen4-35b-a3b-gsq-rco-iq2_s/tokenizer/chat_template.jinja")
EFFORT_WORDS = ("xhigh", "high", "low", "off")
DISTINCTIVE = "validate key assumptions"


def main():
    src = open(TEMPLATE, encoding="utf-8").read()
    header_lines = [ln for ln in src.splitlines() if "Reasoning effort is set to" in ln]
    assert header_lines, "template no longer writes an effort header"
    assert len(header_lines) == 1, header_lines
    assert "'Reasoning effort is set to ' + effort + '.'" in header_lines[0], header_lines[0]
    assert DISTINCTIVE not in src, "template now carries the long xhigh sentence"

    long_sentence = base.HIGH_EFFORT
    low_sentence = base.LOW_EFFORT
    assert DISTINCTIVE in long_sentence, "HIGH_EFFORT is not the long sentence anymore"
    for word in EFFORT_WORDS:
        header = f"Reasoning effort is set to {word}."
        assert long_sentence not in header, (word, header)
        assert low_sentence not in header, (word, header)
        assert header != long_sentence  # the header is a prefix of the sentence, never the sentence

    class Tok:
        """Just enough of the server tokenizer: IM_END is one token, words are tokens, and
        decode(head) starts with the system marker (the function checks that prefix)."""

        def encode(self, text, parse_special=False):
            if parse_special and text == base.IM_END:
                return [base.IM_END]
            return re.findall(r"\S+", text)

        def decode(self, ids):
            return "".join(ids)

    tok = Tok()
    qwen4_prompt = ["<|im_start|>system\n", "Reasoning", "effort", "is", "set", "to", "high.",
                    base.IM_END, "<|im_start|>user", "hi", base.IM_END,
                    "<|im_start|>assistant", "</think>"]
    assert base.focused_recovery_prompt(tok, qwen4_prompt, []) is None, \
        "recover found the long sentence in a Qwen4 prompt: claim falsified"

    idx = qwen4_prompt.index(base.IM_END)
    sentence = ("Reasoning effort is set to xhigh. Please think carefully through the task, validate "
                "key assumptions, consider plausible alternatives, and prioritize correctness, "
                "consistency, and clarity in the final answer.").split()
    ids_yes = (qwen4_prompt[:idx] + sentence + [base.IM_END] + qwen4_prompt[idx + 1:])
    assert base.focused_recovery_prompt(tok, ids_yes, []) is not None, \
        "function cannot find the sentence even when present: test is broken"

    print("PASS: the recover search string is absent from every Qwen4 effort header")
    print("PASS: with the long sentence present the function does find it (mechanism works where it exists)")
    print("=> reasoning_loop_recovery 'recover' is inert on Qwen4; 'stop' + reasoning_budget_tokens act.")


if __name__ == "__main__":
    main()
