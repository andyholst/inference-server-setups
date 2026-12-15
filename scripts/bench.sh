#!/usr/bin/env bash
# bench.sh — measure the model a RUNNING strata server serves: decode tok/s, prefill tok/s.
# It never starts or stops the engine. Greedy (temperature 0), one fixed prompt, N repeats, plus a
# long-prompt prefill probe — the shape of the numbers in docs/benchmarks.md.
#   ./scripts/bench.sh [--url U] [--reps N] [--tokens N] [--long TOKENS] [--json FILE] [--row]
set -euo pipefail
URL=${STRATA_BENCH_URL:-http://127.0.0.1:8080}; REPS=3; TOKENS=128; LONG=8000; JSONF=; ROW=0
while [ $# -gt 0 ]; do case $1 in
  --url) URL=$2; shift;; --reps) REPS=$2; shift;; --tokens) TOKENS=$2; shift;;
  --long) LONG=$2; shift;; --json) JSONF=$2; shift;; --row) ROW=1;;
  -h|--help) sed -n '2,6p' "$0"; exit 0;; *) echo "unknown option: $1" >&2; exit 2;; esac; shift; done
command -v jq >/dev/null || { echo "jq required" >&2; exit 2; }
curl -sf -m 5 "$URL/health" >/dev/null || { echo "no server at $URL — start one: strata-serve <model>" >&2; exit 1; }
MODEL=$(curl -sf "$URL/v1/models" | jq -r '.data[0].id'); CTX=$(curl -sf "$URL/v1/models" | jq -r '.data[0].max_model_len')
PROMPT='Explain, step by step, how TCP congestion control works, including slow start and fast recovery.'
TMPD=$(mktemp -d); trap 'rm -rf "$TMPD"' EXIT
probe() { # probe <prompt-file> <max_tokens> -> "total completion prompt"
  jq -nc --rawfile p "$1" --arg m "$MODEL" --argjson n "$2" \
    '{model:$m,messages:[{role:"user",content:$p}],temperature:0,max_tokens:$n,stream:false}' > "$TMPD/b.json"
  t=$(curl -s -X POST "$URL/v1/chat/completions" -H 'Content-Type: application/json' \
        -H 'Authorization: Bearer none' -d @"$TMPD/b.json" -o "$TMPD/r.json" -w '%{time_total}')
  jq -r --arg t "$t" '"\($t)\t\(.usage.completion_tokens // 0)\t\(.usage.prompt_tokens // 0)"' "$TMPD/r.json"
}
printf '%s' "$PROMPT" > "$TMPD/short.txt"
echo "== $MODEL  ctx $CTX  ${REPS} x ${TOKENS} greedy"
rates=(); i=0
while [ $i -lt "$REPS" ]; do
  i=$((i+1))
  out=$(probe "$TMPD/short.txt" "$TOKENS")
  total=${out%%$'\t'*}; rest=${out#*$'\t'}; ct=${rest%%$'\t'*}
  r=$(awk -v n="$ct" -v t="$total" 'BEGIN{if(t<=0||n<2) print "0.0"; else printf "%.1f",(n-1)/t}')
  rates+=("$r"); printf '  run %d: %s tok/s  (%.2fs, %s tokens)\n' "$i" "$r" "$total" "$ct"
done
med=$(printf '%s\n' "${rates[@]}" | sort -n | awk '{a[NR]=$1} END{print (NR%2)?a[(NR+1)/2]:(a[NR/2]+a[NR/2+1])/2}')
awk -v n="$LONG" 'BEGIN{for(i=0;i<n;i++) printf "pack my box with five dozen liquor jugs. "; print ""}' > "$TMPD/long.txt"
out=$(probe "$TMPD/long.txt" 1); ltot=${out%%$'\t'*}; rest=${out#*$'\t'}; lct=${rest%%$'\t'*}; lpt=${rest#*$'\t'}
pre=$(awk -v n="$lpt" -v t="$ltot" 'BEGIN{if(t<=0) print "0"; else printf "%.0f", n/t}')
printf '\nDECODE  median %s tok/s  (%s)   PREFILL  %s tok/s on %s tokens (%.1fs)   CTX %s\n' \
  "$med" "${rates[*]}" "$pre" "$lpt" "$ltot" "$CTX"
[ "$ROW" = 1 ] && printf '| `%s` | %s | %sx%s greedy | %s tok/s (%s) | %s tok/s @ %s | %s |\n' \
  "$MODEL" "$CTX" "$REPS" "$TOKENS" "$med" "${rates[*]}" "$pre" "$lpt" "$(date +%F)"
[ -n "$JSONF" ] && jq -n --arg m "$MODEL" --argjson ctx "$CTX" --argjson reps "$REPS" --argjson tok "$TOKENS" \
  --argjson med "${med:-0}" --argjson pre "${pre:-0}" --argjson pt "${lpt:-0}" --arg taken "$(date -Is)" \
  --argjson rates "$(printf '%s\n' "${rates[@]}" | jq -R . | jq -s .)" \
  '{model:$m,context:$ctx,reps:$reps,max_tokens:$tok,decode_median_tok_s:$med,runs:$rates,prefill_tok_s:$pre,prefill_prompt_tokens:$pt,taken:$argdate}' >"$JSONF" 2>/dev/null && echo "wrote $JSONF"
