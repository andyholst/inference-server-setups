#!/usr/bin/env bash
# fetch-selfforge.sh — joshuaswarren/SelfForge-35B (gen-3.2, a Qwen4-35B-A3B fine-tune) into ~/models.
#
#   ~/models/selfforge/selfforge-35b/shared/         tokenizer + chat template + the rank-64 LoRA adapter
#   ~/models/selfforge/selfforge-35b/iq2_xs/         SelfForge-35B-gen3.2-IQ2_XS.gguf   23.1 GB
#   ~/models/selfforge/selfforge-35b/iq2_s/          SelfForge-35B-gen3.2-IQ2_S.gguf    23.3 GB
#   ~/models/selfforge/selfforge-35b/q4_k_m/         SelfForge-35B-gen3.2-Q4_K_M.gguf   36.1 GB
#   ~/models/selfforge/selfforge-35b-mlx-3bit/       the MLX 3-bit pack (5 shards)       24.7 GB
#   ~/models/selfforge/selfforge-35b-mlx-4bit/       the MLX 4-bit pack (7 shards)       31.8 GB
#
# Same contract as fetch-all.sh / fetch-qwen4.sh: one folder per build, every file the build reads at that
# folder's top level (a link when it is shared), files stored at their REPO-relative name so hf can diff and
# resume them, nothing renamed, nothing deleted, interrupted runs continue where they stopped.
#
# The three repos are not pinned to a stale tag: every run asks the HF API for the CURRENT revision (the same
# heads a `main` pull would land) and compares it with the revision recorded by the previous run in
# ~/models/.revisions-selfforge. A file already local and unchanged is never re-downloaded; when upstream
# republishes a quant in place, the new revision re-fetches just that file.
#
# which lane is which
#   GGUF  — llama.cpp (LLM_ARCH_QWEN4EXP since b/v1.1.1), ollama, any OpenAI-compatible runner.
#           IQ2_XS/IQ2_S are the 24-32 GB picks; Q4_K_M needs ~40 GB resident.
#   MLX   — mlx-lm from git MAIN only (PyPI's mlx-lm has no qwen4_exp), oMLX, mlx-serve.
#           3-bit is the 32 GB pick, 4-bit the 48 GB+ pick. Both carry the vision tower.
#
# USAGE
#   ./fetch-selfforge.sh                fetch everything missing/outdated (resumable, revision-diffed)
#   ./fetch-selfforge.sh --check        show what WOULD be downloaded, fetch nothing
#   ./fetch-selfforge.sh --force        re-download every file even if unchanged
#   ./fetch-selfforge.sh --only gguf    the three GGUF quants + shared files only
#   ./fetch-selfforge.sh --only mlx     the two MLX packs only
#   ./fetch-selfforge.sh --only iq2_s   one build (iq2_xs|iq2_s|q4_k_m|mlx-3bit|mlx-4bit)
#   FETCH_JOBS=1 ./fetch-selfforge.sh   one download at a time (default 4 in flight)
#
#   # keep a log of every run:
#   ./fetch-selfforge.sh 2>&1 | tee -a ~/models/fetch-selfforge.log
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
case $ONLY in all|gguf|mlx|iq2_xs|iq2_s|q4_k_m|mlx-3bit|mlx-4bit) ;;
  *) echo "--only must be all|gguf|mlx|iq2_xs|iq2_s|q4_k_m|mlx-3bit|mlx-4bit" >&2; exit 2 ;;
esac
case $JOBS in ''|*[!0-9]*) echo "FETCH_JOBS must be a number" >&2; exit 2 ;; esac

ROOT=${MODELS_DIR:-$HOME/models}
FAM=$ROOT/selfforge
SFG=$FAM/selfforge-35b
SF3=$FAM/selfforge-35b-mlx-3bit
SF4=$FAM/selfforge-35b-mlx-4bit
STATE=$ROOT/.revisions-selfforge
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT

note() { printf '%s\n' "$*"; }
warn() { printf 'WARN: %s\n' "$*" >&2; }
FAIL=0; BAD=0; declare -a FAILED=()

if [ -z "${HF_TOKEN:-}" ]; then
  HF_TOKEN=$(grep -m1 '^export HF_TOKEN=' "$HOME/.bashrc" 2>/dev/null \
             | sed 's/^export HF_TOKEN="\{0,1\}\([^"]*\)"\{0,1\}$/\1/') || HF_TOKEN=
  [ -n "$HF_TOKEN" ] && export HF_TOKEN
fi
command -v uvx >/dev/null 2>&1 || warn "uvx not found — falling back to the system hf CLI"

hf() { # always the newest huggingface_hub CLI
  if command -v uvx >/dev/null 2>&1; then uvx --from huggingface-hub hf "$@"
  else command hf "$@"; fi
}

# The Xet transfer backend is measured at 5.8 MB/s on this host while the plain HTTP path does 44.9 MB/s
# for the same file, so plain HTTP is the default here. HF_HUB_XET=1 opts back in.
[ "${HF_HUB_XET:-0}" = 1 ] || export HF_HUB_DISABLE_XET=1

# ── repos ─────────────────────────────────────────────────────────────────────
SF=joshuaswarren/SelfForge-35B
MLX3=joshuaswarren/SelfForge-35B-MLX-3bit
MLX4=joshuaswarren/SelfForge-35B-MLX-4bit
REPOS=("$SF" "$MLX3" "$MLX4")
# last known good revision per repo — used only when the HF API cannot be reached
FALLBACK=(
  8750440995eb135f75e7185921cbee1c2cab52e4
  038d76ad03226bee7ef1c300e18460daa49e02d0
  ef8a1cb4a4e62fa99662841da0b6fa9703ba8184
)

declare -A SHA
for i in "${!REPOS[@]}"; do
  repo=${REPOS[$i]}
  sha=$(curl -sfL --max-time 30 "https://huggingface.co/api/models/$repo" 2>/dev/null | jq -r '.sha // empty' 2>/dev/null)
  if [ -z "${sha:-}" ]; then
    sha=${FALLBACK[$i]}; warn "HF API unreachable for $repo — using last known revision $sha"
  fi
  SHA[$repo]=$sha
done

# ── revision report (what changed since the last run) ────────────────────────
declare -A PREV
[ -f "$STATE" ] && while read -r r s; do [ -n "${r:-}" ] && PREV[$r]=${s:-}; done < "$STATE"
note "=== revisions"
CHANGED=0
: > "$TMP/revisions"
for repo in "${REPOS[@]}"; do
  cur=${SHA[$repo]}; old=${PREV[$repo]:-}
  if [ -z "$old" ]; then         st="new (first run)"
  elif [ "$old" = "$cur" ]; then st="unchanged"
  else st="UPDATED (was ${old:0:12})"; CHANGED=$((CHANGED+1))
  fi
  printf '  %-42s %s  %s\n' "$repo" "${cur:0:12}" "$st"
  printf '%s %s\n' "$repo" "$cur" >> "$TMP/revisions"
done
[ "$MODE" = check ] && note "  (--check: nothing will be downloaded)"
[ "$FORCE" = 1 ] && note "  (--force: every file will be re-downloaded)"

# ── file lists / sizes at the resolved revision (cached per run) ─────────────
tsv_of() { # tsv_of <repo>  ->  name<TAB>size
  local r=$1 f="$TMP/${1//\//_}"
  if [ ! -s "$f" ]; then
    curl -sfL --max-time 60 "https://huggingface.co/api/models/$r/revision/${SHA[$r]}?blobs=true" 2>/dev/null \
      | jq -r '.siblings[]? | [.rfilename, (.size // 0)] | @tsv' > "$f" || true
  fi
  cat "$f"
}
names_of() { tsv_of "$1" | cut -f1; }
size_of()  { tsv_of "$1" | awk -F'\t' -v p="$2" '$1==p{print $2; exit}'; }
has_file() { names_of "$1" | grep -qxF -- "$2"; }

# ── what each build is made of ───────────────────────────────────────────────
GGUF_META=(tokenizer.json tokenizer_config.json chat_template.jinja adapter_config.json adapter_model.safetensors)
mlx_meta() { # the small files a self-contained MLX model directory needs
  names_of "$1" | grep -Ex 'config\.json|generation_config\.json|tokenizer\.json|tokenizer_config\.json|chat_template\.jinja'
}
mlx_shards() { names_of "$1" | grep -E '^model-[0-9]+-of-[0-9]+\.safetensors$' | sort; }

want() { # want <selector> -> is this build in scope for this run
  case $1 in
    gguf) [ "$ONLY" = all ] || [ "$ONLY" = gguf ] ;;
    mlx)  [ "$ONLY" = all ] || [ "$ONLY" = mlx ] ;;
    *)    [ "$ONLY" = all ] || [ "$ONLY" = "$1" ] ;;
  esac
}

# ── queue: label <TAB> local-dir <TAB> repo <TAB> files… ────────────────────
declare -a EXPECT=()   # repo|remote-path|local-plain-file  (size-verified at the end)
exp() { EXPECT+=("$1|$2|$3"); }
emit() { printf '%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "${*:4}"; }

Q=$TMP/queue; : > "$Q"

# GGUF lane: one folder per quant, metadata once in shared/
if want gguf; then
  for f in "${GGUF_META[@]}"; do
    has_file "$SF" "$f" || { warn "$SF no longer ships $f"; continue; }
    emit "shared: $f" "$SFG/shared" "$SF" "$f" >> "$Q"
    exp "$SF" "$f" "$SFG/shared/$f"
  done
  while read -r q; do
    { want gguf || want "$q"; } || continue
    case $q in iq2_xs) QN=IQ2_XS ;; iq2_s) QN=IQ2_S ;; q4_k_m) QN=Q4_K_M ;; esac
    f="SelfForge-35B-gen3.2-$QN.gguf"
    if has_file "$SF" "$f"; then
      emit "gguf $q ($f)" "$SFG/$q" "$SF" "$f" >> "$Q"
      exp "$SF" "$f" "$SFG/$q/$f"
    else
      warn "$SF does not ship $f"
    fi
  done <<EOF
iq2_xs
iq2_s
q4_k_m
EOF
fi

# MLX lane: each pack is a self-contained model directory
for pair in "mlx-3bit|$MLX3|$SF3" "mlx-4bit|$MLX4|$SF4"; do
  IFS='|' read -r tag repo dir <<< "$pair"
  want "$tag" || continue
  mapfile -t fl < <( { mlx_meta "$repo"; mlx_shards "$repo"; } )
  [ ${#fl[@]} -gt 0 ] || { warn "$repo resolved no files — skipped"; FAIL=$((FAIL+1)); FAILED+=("$tag"); continue; }
  emit "mlx $tag (${#fl[@]} files)" "$dir" "$repo" "${fl[@]}" >> "$Q"
  for f in "${fl[@]}"; do exp "$repo" "$f" "$dir/$f"; done
done

[ "$MODE" = check ] && note ""
if [ "$MODE" = check ]; then
  note "=== would fetch"
  while IFS=$'\t' read -r label dir repo files; do
    printf '  %-46s -> %-52s %s\n' "$label" "${dir#$ROOT/}" "${SHA[$repo]:0:12}"
  done < "$Q"
  tot=0
  if [ ${#EXPECT[@]} -gt 0 ]; then
    while IFS='|' read -r repo rp lp; do
      s=$(size_of "$repo" "$rp"); [ -n "$s" ] && tot=$((tot + s))
    done <<< "$(printf '%s\n' "${EXPECT[@]}")"
  fi
  note "$(printf '  total %s files, %.1f GB at the resolved revisions' "$(wc -l < "$Q")" "$(echo "$tot" | awk '{print $1/1e9}')")"
  note ""
  note "=== check only — nothing downloaded ($CHANGED repo(s) updated upstream since last run)"
  exit 0
fi

# ── download (bounded parallelism; each build is its own hf invocation) ──────
COMMON=()
[ "$FORCE" = 1 ] && COMMON+=(--force-download)

run_one() { # run_one <label> <dir> <repo> <files…>
  local label=$1 dir=$2 repo=$3; shift 3
  local log="$TMP/log.$1.$RANDOM"
  mkdir -p "$dir"
  # a symlink in the destination makes hf stat its own metadata through the link
  # (ELOOP) and a self-link never resolves — clear it before writing
  local f
  for f in "$@"; do [ -L "$dir/$f" ] && rm -f "$dir/$f"; done
  if hf download "$repo" "$@" --revision "${SHA[$repo]}" --local-dir "$dir" ${COMMON[@]+"${COMMON[@]}"} < /dev/null > "$log" 2>&1; then
    printf 'ok   %s\n' "$label"; return 0
  fi
  printf 'FAIL %s\n' "$label"; sed 's/^/       /' "$log" | tail -5
  return 1
}

note ""
note "=== fetch ($JOBS in flight)"
i=0
declare -a QLABEL=()
while IFS=$'\t' read -r label dir repo files; do
  i=$((i+1)); QLABEL+=("$label")
  read -r -a fl <<< "$files"
  if [ "$JOBS" -le 1 ]; then
    if run_one "$label" "$dir" "$repo" "${fl[@]}"; then echo 0 > "$TMP/rc.$i"
    else echo 1 > "$TMP/rc.$i"; fi
  else
    # each job records its own exit status: `wait` does not report per-job status
    ( if run_one "$label" "$dir" "$repo" "${fl[@]}"; then echo 0 > "$TMP/rc.$i"; else echo 1 > "$TMP/rc.$i"; fi ) &
    while [ "$(jobs -rp | wc -l)" -ge "$JOBS" ]; do wait -n; done
  fi
done < "$Q"
wait
for n in $(seq 1 "$i" 2>/dev/null); do
  rc=$(cat "$TMP/rc.$n" 2>/dev/null || echo 1)
  [ "$rc" = 0 ] || { FAIL=$((FAIL+1)); FAILED+=("${QLABEL[$((n-1))]}"); }
done

# ── links: shared files into every GGUF build folder ────────────────────────
if want gguf; then
  for q in iq2_xs iq2_s q4_k_m; do
    d=$SFG/$q
    [ -d "$d" ] || continue
    for f in tokenizer.json tokenizer_config.json chat_template.jinja; do
      [ -f "$SFG/shared/$f" ] && ln -sfn "../shared/$f" "$d/$f"
    done
    # hf's resume markers are stale once the file beside them is complete
    find "$d/.cache/huggingface/download" -maxdepth 1 -name '*.incomplete' -delete 2>/dev/null
  done
  find "$SFG/shared/.cache/huggingface/download" -maxdepth 1 -name '*.incomplete' -delete 2>/dev/null
fi

# a finished MLX pack keeps hf's abandoned markers beside complete shards; clear them the same way
for d in "$SF3" "$SF4"; do
  [ -d "$d" ] || continue
  find "$d/.cache/huggingface/download" -maxdepth 1 -name '*.incomplete' -delete 2>/dev/null
done

# ── verify: sizes vs the resolved revision + every link resolves ─────────────
note ""
note "=== verify"
for e in "${EXPECT[@]}"; do
  IFS='|' read -r repo rp lp <<< "$e"
  if [ ! -e "$lp" ]; then warn "missing: ${lp#$ROOT/}"; BAD=$((BAD+1)); continue; fi
  want=$(size_of "$repo" "$rp")
  got=$(stat -Lc %s "$lp" 2>/dev/null || echo -1)
  if [ -n "$want" ] && [ "$want" != "0" ] && [ "$want" != "$got" ]; then
    warn "size mismatch (stale/truncated): ${lp#$ROOT/}  local=$got remote=$want"; BAD=$((BAD+1))
  fi
done
while IFS= read -r l; do
  [ -e "$l" ] && continue
  t=$(readlink "$l" 2>/dev/null)
  if [ "$t" = "$(basename "$l")" ]; then warn "symlink loop: ${l#$ROOT/} -> $t"
  else warn "broken symlink: ${l#$ROOT/} -> ${t:-?}"; fi
  BAD=$((BAD+1))
done < <(find "$FAM" -type l 2>/dev/null)

cp "$TMP/revisions" "$STATE"

note ""
if [ "$FAIL" -gt 0 ] || [ "$BAD" -gt 0 ]; then
  note "=== INCOMPLETE: $FAIL download failure(s), $BAD verify problem(s) — re-run to resume"
  for l in ${FAILED[@]+"${FAILED[@]}"}; do note "  failed: $l"; done
  exit 1
fi
note "=== done — every file present, current, and verified against the resolved revisions"
du -sh "$SFG" "$SF3" "$SF4" 2>/dev/null
note ""
note "next: serve one — llama.cpp  : llama-server -m $SFG/iq2_s/SelfForge-35B-gen3.2-IQ2_S.gguf --jinja -c 32768"
note "                        MLX  : mlx-server $SF3     (scripts/setup-mlx-server.sh installs it)"
