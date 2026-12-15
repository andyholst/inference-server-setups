#!/usr/bin/env bash
# fetch-flashnext.sh — Qwen3.8-Flash-Next, Unsloth's UD-IQ1_M + UD-Q2_0 only (v3.1), latest HF CLI through uv.
#
# Layout (what `strata install --gguf-dir` reads; one folder per build):
#   ~/models/flashnext/qwen3.8-flash-next-unsloth/ud-iq1_m/
#   ~/models/flashnext/qwen3.8-flash-next-unsloth/ud-q2_0/
#   ~/models/flashnext/qwen3.8-flash-next-unsloth/shared/    mmproj + the one n-gram table
#
#   Each size is three shards: 1 the header, 2 the weights, 3 the n-gram (PLE) table
#   the engine reads beside them. Shard 3 is the SAME file (same sha256, 05716382...)
#   in both sizes, so it is fetched ONCE into shared/ and each build folder links its
#   own shard-3 name at it: 28.8 GB stored once, not once per build.
#
# USAGE
#   ./fetch-flashnext.sh                       both sizes (the only ones in scope)
#   FLASH_QUANTS=UD-Q2_0 ./fetch-flashnext.sh  just that size
#   ./fetch-flashnext.sh --check               show what WOULD be downloaded, fetch nothing
set -uo pipefail

MODELS_DIR=${MODELS_DIR:-$HOME/models}
DIR=$MODELS_DIR/flashnext/qwen3.8-flash-next-unsloth
SHARED=$DIR/shared
REPO=unsloth/Qwen3.8-Flash-Next-GGUF
MMPROJ=mmproj-BF16.gguf
QUANTS=${FLASH_QUANTS:-UD-IQ1_M UD-Q2_0}
INDEX=$SHARED/.table-oids
MODE=fetch

while [ $# -gt 0 ]; do
  case $1 in
    --check|--dry-run) MODE=check ;;
    -h|--help) sed -n '2,/^set -uo/p' "$0" | sed '$d'; exit 0 ;;
    *) echo "unknown option: $1 (try --help)" >&2; exit 2 ;;
  esac
  shift
done

if [ -z "${HF_TOKEN:-}" ]; then
  HF_TOKEN=$(grep -m1 '^export HF_TOKEN=' "$HOME/.bashrc" 2>/dev/null \
             | sed 's/^export HF_TOKEN="\{0,1\}\([^"]*\)"\{0,1\}$/\1/') || HF_TOKEN=
  [ -n "$HF_TOKEN" ] && export HF_TOKEN
fi

hf() { if command -v uvx >/dev/null 2>&1; then uvx --from huggingface-hub hf "$@"; else command hf "$@"; fi; }
note() { printf '%s\n' "$*"; }
warn() { printf 'WARN: %s\n' "$*" >&2; }
FAIL=0

TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT

tree() { # "<path><TAB><size><TAB><sha256>", cached per run
  local f=$TMP/tree out
  if [ ! -s "$f" ]; then
    out=$(curl -sfL --max-time 90 "https://huggingface.co/api/models/$REPO/tree/main?recursive=true") \
      || { warn "cannot list $REPO (HF API unreachable)"; return 1; }
    printf '%s' "$out" | jq -r '.[]? | select(.type=="file") | [.path, (.size // 0), (.lfs.oid // "")] | @tsv' > "$f"
  fi
  cat "$f"
}
oid_of() { tree 2>/dev/null | awk -F'\t' -v p="$1" '$1==p{print $3; exit}'; }
has()    { [ -n "$(tree 2>/dev/null | awk -F'\t' -v p="$1" '$1==p{print 1; exit}')" ]; }
shards() { tree 2>/dev/null | awk -F'\t' -v re="^$1/Qwen3[.]8-Flash-Next-$1-[0-9]+-of-[0-9]+[.]gguf\$" '$1 ~ re {print $1}' | sort; }

fetch_one() { # <label> <repo-path> <dir>
  local label=$1 rp=$2 d=$3
  note "== $label"
  if [ "$MODE" = check ]; then
    note "   would fetch $REPO:$rp -> ${d#$MODELS_DIR/}/${rp##*/}"; return 0
  fi
  mkdir -p "$d"
  hf download "$REPO" "$rp" --local-dir "$d" < /dev/null || { warn "$label failed"; FAIL=$((FAIL+1)); return 1; }
  rm -rf "$d/.cache"
  # the repo keeps a size's shards in <QUANT>/: the engine reads the folder, so the
  # top-level name it expects is a symlink at the repo-relative file
  case $rp in */*) ln -sfn "$rp" "$d/${rp##*/}" ;; esac
}

# ── pass 1: which sizes, which shards, which table two of them share ─────────
declare -a WANT=()
declare -A LAST
canon=; canon_oid=; canon_tn=
for q in $QUANTS; do
  mapfile -t sh < <(shards "$q")
  if [ ${#sh[@]} -eq 0 ]; then warn "$REPO has no $q shards - skipped"; continue; fi
  WANT+=("$q"); LAST[$q]=${sh[${#sh[@]}-1]}
  t=${LAST[$q]}; o=$(oid_of "$t")
  if [ -z "$canon" ]; then
    # a table already fetched (recorded in .table-oids) is reused by both sizes
    c=$(grep -m1 "^$o " "$INDEX" 2>/dev/null | cut -d' ' -f2)
    [ -z "$c" ] && [ -f "$SHARED/${t##*/}" ] && c=${t##*/}
    [ -z "$c" ] && c=${t##*/}
    canon=$c; canon_oid=$o; canon_tn=${t##*/}
  elif [ "$o" != "${canon_oid:-}" ]; then
    warn "$q carries a different n-gram table - it is fetched beside the weights"
  fi
done
[ ${#WANT[@]} -gt 0 ] || { warn "no size resolved - nothing to fetch"; exit 1; }
note "flashnext: ${WANT[*]} ($REPO)"

# ── pass 2: fetch ────────────────────────────────────────────────────────────
if has "$MMPROJ"; then
  fetch_one "shared: $MMPROJ" "$MMPROJ" "$SHARED"
else
  warn "$REPO no longer ships $MMPROJ - vision left out"
fi
if [ -e "$SHARED/$canon" ] && [ "$MODE" != check ]; then
  note "shared: the n-gram table is already there as $canon"
else
  fetch_one "shared: n-gram table ($canon_tn)" "${LAST[${WANT[0]}]}" "$SHARED" \
    && [ "$MODE" != check ] && printf '%s %s\n' "$canon_oid" "$canon_tn" >> "$INDEX"
  [ "$MODE" != check ] && canon=$canon_tn
fi

for q in "${WANT[@]}"; do
  lc=$(printf '%s' "$q" | tr '[:upper:]' '[:lower:]')
  qd=$DIR/$lc
  mapfile -t sh < <(shards "$q")
  last=${LAST[$q]}; tn=${last##*/}
  same=0; [ "$(oid_of "$last")" = "${canon_oid:-}" ] && same=1
  i=0
  for p in "${sh[@]}"; do
    i=$((i+1))
    { [ "$p" = "$last" ] && [ "$same" = 1 ]; } && continue      # linked to shared/ below
    fetch_one "$lc (shard $i/${#sh[@]})" "$p" "$qd"
  done
  [ "$MODE" = check ] && continue
  mkdir -p "$qd"
  ln -sfn "$(realpath --relative-to "$qd" "$SHARED/$MMPROJ")" "$qd/$MMPROJ"
  [ "$same" = 1 ] && ln -sfn "$(realpath --relative-to "$qd" "$SHARED/$canon")" "$qd/$tn"
done

[ "$MODE" = check ] && { note ""; note "=== check only, nothing downloaded"; exit 0; }
note ""
if [ "$FAIL" -gt 0 ]; then
  note "=== INCOMPLETE: $FAIL download failure(s) — re-run to resume"; exit 1
fi
note "=== done"
du -sh "$DIR" 2>/dev/null
