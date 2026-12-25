#!/usr/bin/env bash
# fetch-mlx.sh — the curated MLX packs for the omarchy-mlx engine into ~/models/mlx/.
#
# The list is mlx/model-presets.json (installed beside this script as ~/models/mlx-presets.json by
# apply.sh): 81 curated MLX packs whose model_type the installed omarchy-mlx engine serves
# over the Apple GPU (Vulkan Borealis/Aurora). Families:
#
#   qwen4        Qwen4-35B-A3B — oQ4e/oQ3e/oQ5e/oQ6e/oQ8e+MTP and plain 3/4/6/8-bit (24–62 GB)
#   uncensored   the 19 abliterated / uncensored / Heretic / Cyber Qwen4-35B-A3B packs (27–62 GB);
#                group cyber = the 9 security fine-tunes (sergiogmn, CreeJee, Birdlex)
#   qwen3.8      Qwen3.8-27B 4/8-bit, bf16, mxfp4, nvfp4, mxfp8; 35B-A3B Distill bf16 + oQ8 (15–72 GB)
#   qwen3.5      Qwen3.5-9B/4B/2B/0.8B, 3.5-27B, 35B-A3B 4/8-bit, 122B-A10B 4-bit (0.7–70 GB)
#   qwen3        Qwen3-4B-Instruct-2507 4-bit
#   gemma4       Gemma 4 E2B/E4B/26B-A4B/31B 4-bit
#   glm4.7       GLM-4.7 Flash 4/8-bit/bf16/mxfp4, REAP-50 mixed + mxfp4, GLM-4.7 4-bit (huge)
#   minimax      MiniMax-M2.7 4/6-bit, M2.1 4-bit, M2.5 3-bit (huge)
#   kimi         Kimi-K2.5, Kimi-K2.7-Code 4-bit + DQ3_K_M (huge)
#   lfm2.5       LFM2.5-24B-A2B OptiQ/Preview, 8B-A1B, 2.6B, 1.2B-Instruct
#   ministral3   Ministral 3 14B-Instruct/Reasoning, 8B, 3B (2512)
#   inkling2     Inkling-2-Mini oQ4e/oQ3e/oQ2.5e+MTP, Inkling-2-Small oQ4e (huge)
#   bonsai2      Ternary-Bonsai-2-27B 2-bit (mlx-omarchy-serve module backend)
#   laya         Laya decisions model (mlx-omarchy-serve module backend, 512 ctx)
#
# These are MLX (safetensors) packs for the omarchy-mlx / Apple-GPU-Vulkan lane. Strata and
# llama.cpp cannot load them; the GGUF builds of the same families stay in their own fetch scripts
# (fetch-qwen4.sh, fetch-inkling.sh, …). No model is deleted, nothing is renamed: files keep their
# repo-relative names, HF resumes interrupted runs, and the revision each repo resolved to is kept
# in ~/models/.revisions-mlx so an upstream republish re-fetches only that build.
#
# USAGE
#   ./fetch-mlx.sh                     fetch every non-huge preset (resumable, revision-diffed)
#   ./fetch-mlx.sh --check             print the plan + total size, fetch nothing
#   ./fetch-mlx.sh --force             re-download every file even if unchanged
#   ./fetch-mlx.sh --only qwen4        one group (qwen4 | uncensored | cyber | qwen3.8 | qwen3.5 |
#                                      gemma4 | glm4.7 | minimax | kimi | lfm2.5 | ministral3 |
#                                      inkling2 | small | recent | popular | huge)
#   ./fetch-mlx.sh --only qwen4,qwen3.5-9b-4bit   comma-separated groups/ids
#   ./fetch-mlx.sh --only huge         the >100 GB packs (also: --only all,huge for everything)
#   FETCH_JOBS=1 ./fetch-mlx.sh        downloads in flight (default 4)
#   MLX_PRESETS=/path/to/model-presets.json ./fetch-mlx.sh   explicit preset list
#   MODELS_DIR=... ./fetch-mlx.sh       move the root off ~/models
set -uo pipefail

MODE=fetch; FORCE=0; ONLY=all; JOBS=${FETCH_JOBS:-4}
while [ $# -gt 0 ]; do
  case $1 in
    --check|--dry-run) MODE=check ;;
    --force)           FORCE=1 ;;
    --only)            shift; ONLY=${1:-} ;;
    --only=*)          ONLY=${1#*=} ;;
    -h|--help)         sed -n '2,/^set -uo/p' "$0" | sed '$d'; exit 0 ;;
    *) echo "unknown option: $1 (try --help)" >&2; exit 2 ;;
  esac
  shift
done
case $JOBS in ''|*[!0-9]*) echo "FETCH_JOBS must be a number" >&2; exit 2 ;; esac

ROOT=${MODELS_DIR:-$HOME/models}
DEST=$ROOT/mlx
STATE=$ROOT/.revisions-mlx
HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT

note() { printf '%s\n' "$*"; }
warn() { printf 'WARN: %s\n' "$*" >&2; }
FAIL=0; BAD=0; declare -a FAILED=()

# ── presets: MLX_PRESETS, then the installed copy, then the repo tree ────────
PRESETS=
for c in "${MLX_PRESETS:-}" "$ROOT/mlx-presets.json" "$HERE/../mlx/model-presets.json" \
         "$HERE/model-presets.json" "$HOME/.local/share/mlx-server/model-presets.json"; do
  [ -n "$c" ] && [ -f "$c" ] && { PRESETS=$c; break; }
done
[ -n "$PRESETS" ] || { echo "ERROR: mlx/model-presets.json not found — run scripts/apply.sh first, or set MLX_PRESETS" >&2; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "ERROR: python3 is required to read $PRESETS" >&2; exit 2; }
note "=== presets: $PRESETS"

if [ -z "${HF_TOKEN:-}" ]; then
  HF_TOKEN=$(grep -m1 '^export HF_TOKEN=' "$HOME/.bashrc" 2>/dev/null \
             | sed 's/^export HF_TOKEN="\{0,1\}\([^"]*\)"\{0,1\}$/\1/') || HF_TOKEN=
  [ -n "$HF_TOKEN" ] && export HF_TOKEN
fi
command -v uvx >/dev/null 2>&1 || warn "uvx not found — falling back to the system hf CLI"
hf() {
  if command -v uvx >/dev/null 2>&1; then uvx --from huggingface-hub hf "$@"
  else command hf "$@"; fi
}
[ "${HF_HUB_XET:-0}" = 1 ] || export HF_HUB_DISABLE_XET=1

# ── select presets (id<TAB>repo<TAB>revision<TAB>group) ─────────────────────
ONLY="$ONLY" PRESETS="$PRESETS" python3 - <<'PY' > "$TMP/selected"
import json, os
doc = json.load(open(os.environ["PRESETS"]))
only = [s.strip().lower() for s in os.environ.get("ONLY", "all").split(",") if s.strip()]
for m in doc.get("models") or []:
    mid = m["id"].lower()
    groups = [g.lower() for g in (m.get("groups") or [])] + [str(m.get("family", "")).lower()]
    huge = "huge" in groups
    hit = mid in only or any(g in only for g in groups)
    if hit or ("all" in only and not huge):
        print("\t".join([m["id"], m["repo"], m.get("revision", ""), m.get("family", "")]))
PY
[ -s "$TMP/selected" ] || { echo "ERROR: --only $ONLY matched no preset in $PRESETS" >&2; exit 2; }

# ── revisions: current HF head, preset revision as fallback ──────────────────
declare -A SHA PREV FALLBACK
[ -f "$STATE" ] && while read -r id s; do [ -n "${id:-}" ] && PREV[$id]=${s:-}; done < "$STATE"
note "=== revisions"
CHANGED=0
: > "$TMP/revisions"
while IFS=$'\t' read -r id repo rev _grp; do
  FALLBACK[$id]=$rev
  sha=$(curl -sfL --max-time 30 "https://huggingface.co/api/models/$repo" 2>/dev/null | jq -r '.sha // empty' 2>/dev/null)
  if [ -z "${sha:-}" ]; then
    sha=$rev
    [ -n "$sha" ] && warn "HF API unreachable for $repo — using preset revision ${sha:0:12}"
  fi
  [ -n "$sha" ] || { warn "no revision for $repo (offline and unpinned) — skipped"; FAIL=$((FAIL+1)); FAILED+=("$id"); continue; }
  SHA[$repo]=$sha
  old=${PREV[$id]:-}
  if [ -z "$old" ]; then st="new (first run)"
  elif [ "$old" = "$sha" ]; then st="unchanged"
  else st="UPDATED (was ${old:0:12})"; CHANGED=$((CHANGED+1)); fi
  printf '  %-30s %-44s %s  %s\n' "$id" "$repo" "${sha:0:12}" "$st"
  printf '%s %s\n' "$id" "$sha" >> "$TMP/revisions"
done < "$TMP/selected"
[ "$MODE" = check ] && note "  (--check: nothing will be downloaded)"

# ── file lists / sizes at the resolved revision ──────────────────────────────
tsv_of() { # tsv_of <repo>
  local r=$1 f="$TMP/${1//\//_}"
  if [ ! -s "$f" ]; then
    curl -sfL --max-time 60 "https://huggingface.co/api/models/$r/revision/${SHA[$r]}?blobs=true" 2>/dev/null \
      | jq -r '.siblings[]? | [.rfilename, (.size // 0)] | @tsv' > "$f" || true
  fi
  cat "$f"
}
size_of() { tsv_of "$1" | awk -F'\t' -v p="$2" '$1==p{print $2; exit}'; }
# every repo file a model directory needs: skip git attrs, READMEs and the docs' assets/ images
model_files() {
  tsv_of "$1" | cut -f1 | grep -Ev '^(\.gitattributes|README\.md|assets/)' \
    | grep -Ev '\.(png|jpg|jpeg|gif|svg|webp|md)$'
}

# ── queue: label <TAB> local-dir <TAB> repo <TAB> files… ────────────────────
declare -a EXPECT=()
exp() { EXPECT+=("$1|$2|$3"); }
Q=$TMP/queue; : > "$Q"
while IFS=$'\t' read -r id repo _rev _grp; do
  [ -n "${SHA[$repo]:-}" ] || continue
  mapfile -t fl < <(model_files "$repo")
  [ ${#fl[@]} -gt 0 ] || { warn "$repo resolved no files — skipped"; FAIL=$((FAIL+1)); FAILED+=("$id"); continue; }
  printf '%s\t%s\t%s\t%s\n' "$id" "$DEST/$id" "$repo" "${fl[*]}" >> "$Q"
  for f in "${fl[@]}"; do exp "$repo" "$f" "$DEST/$id/$f"; done
done < "$TMP/selected"

if [ "$MODE" = check ]; then
  note ""
  note "=== would fetch"
  tot=0
  while IFS=$'\t' read -r label dir repo files; do
    read -r -a fl <<< "$files"
    sz=0
    for f in "${fl[@]}"; do s=$(size_of "$repo" "$f"); [ -n "$s" ] && sz=$((sz + s)); done
    printf '  %-32s -> %-38s %5d files  %6.1f GB  %s\n' "$label" "${dir#$ROOT/}" "${#fl[@]}" \
      "$(echo "$sz" | awk '{print $1/1e9}')" "${SHA[$repo]:0:12}"
    tot=$((tot + sz))
  done < "$Q"
  note ""
  note "$(printf '  total %s builds, %s files, %.1f GB at the resolved revisions' "$(wc -l < "$Q")" "${#EXPECT[@]}" "$(echo "$tot" | awk '{print $1/1e9}')")"
  note "=== check only — nothing downloaded ($CHANGED repo(s) updated upstream since last run)"
  exit 0
fi

# ── download ─────────────────────────────────────────────────────────────────
COMMON=()
[ "$FORCE" = 1 ] && COMMON+=(--force-download)
run_one() { # run_one <label> <dir> <repo> <files…>
  local label=$1 dir=$2 repo=$3; shift 3
  local log="$TMP/log.$1.$RANDOM"
  mkdir -p "$dir"
  if hf download "$repo" "$@" --revision "${SHA[$repo]}" --local-dir "$dir" \
       ${COMMON[@]+"${COMMON[@]}"} < /dev/null > "$log" 2>&1; then
    printf 'ok   %s\n' "$label"; return 0
  fi
  printf 'FAIL %s\n' "$label"; sed 's/^/       /' "$log" | tail -5
  return 1
}
note ""
note "=== fetch ($JOBS in flight)"
i=0; declare -a QLABEL=()
while IFS=$'\t' read -r label dir repo files; do
  i=$((i + 1)); QLABEL+=("$label")
  read -r -a fl <<< "$files"
  if [ "$JOBS" -le 1 ]; then
    if run_one "$label" "$dir" "$repo" "${fl[@]}"; then echo 0 > "$TMP/rc.$i"
    else echo 1 > "$TMP/rc.$i"; fi
  else
    ( if run_one "$label" "$dir" "$repo" "${fl[@]}"; then echo 0 > "$TMP/rc.$i"
      else echo 1 > "$TMP/rc.$i"; fi ) &
    while [ "$(jobs -rp | wc -l)" -ge "$JOBS" ]; do wait -n; done
  fi
done < "$Q"
wait
for n in $(seq 1 "$i" 2>/dev/null); do
  rc=$(cat "$TMP/rc.$n" 2>/dev/null || echo 1)
  [ "$rc" = 0 ] || { FAIL=$((FAIL+1)); FAILED+=("${QLABEL[$((n - 1))]}"); }
done

# stale HF resume markers beside complete files
while IFS= read -r d; do
  [ -d "$DEST" ] || break
  find "$d/.cache/huggingface/download" -maxdepth 1 -name '*.incomplete' -delete 2>/dev/null
done < <(find "$DEST" -type d -path '*/.cache/huggingface/download' 2>/dev/null)

# ── verify: every expected file present at its remote size ───────────────────
note ""
note "=== verify"
for e in "${EXPECT[@]}"; do
  IFS='|' read -r repo rp lp <<< "$e"
  if [ ! -e "$lp" ]; then warn "missing: ${lp#$ROOT/}"; BAD=$((BAD + 1)); continue; fi
  want=$(size_of "$repo" "$rp"); got=$(stat -Lc %s "$lp" 2>/dev/null || echo -1)
  if [ -n "$want" ] && [ "$want" != 0 ] && [ "$want" != "$got" ]; then
    warn "size mismatch (stale/truncated): ${lp#$ROOT/}  local=$got remote=$want"; BAD=$((BAD + 1))
  fi
done
cp "$TMP/revisions" "$STATE"

note ""
if [ "$FAIL" -gt 0 ] || [ "$BAD" -gt 0 ]; then
  note "=== INCOMPLETE: $FAIL download failure(s), $BAD verify problem(s) — re-run to resume"
  for l in ${FAILED[@]+"${FAILED[@]}"}; do note "  failed: $l"; done
  exit 1
fi
note "=== done — every file present, current, and verified against the resolved revisions"
du -sh "$DEST" 2>/dev/null
note ""
note "next: mlx-server --presets            # preset list with READY/ABSENT per build"
note "      mlx-omarchy-serve serve $DEST/qwen4-35b-a3b-oq4e-mtp --port 8090"
note "      mlx-server qwen4-35b-a3b-oq4e-mtp   # or through the repo picker"
