#!/usr/bin/env bash
# fetch-all.sh — download AND update the whole Strata-engine model set in one run.
#
#   Qwen4-35B-A3B    ~/models/qwen4/qwen4-35b-a3b/<quant>/            + shared/
#   Qwen4 Strata     ~/models/qwen4/qwen4-35b-a3b-strata/<tier>/      + shared/
#   Inkling-2-Mini   ~/models/inkling/inkling-2-mini/<build>/         + shared/
#
#   SCOPE: Qwen4-35B-A3B and Inkling-2-Mini only — every build the engine's own
#   table lists for those two families (QWEN4_FAMILIES / INKLING_FAMILIES in
#   setup.py of the engine's terminal component).  Strata's other families
#   (Qwen3.8-Flash-Next with its qwen/swift/coder/unsloth/gyro/nvfp4 entries,
#   Qwen3.6-35B-A3B, Ornith, Hy4-Flash, Ling-3.2-Air) are out of scope by choice.
#
# HOW "LATEST" IS GUARANTEED
#   Every run asks the HF API for the CURRENT revision of each repo and compares it
#   with the revision recorded from the previous run (~/models/.revisions). Nothing is
#   pinned: if upstream replaces a file in a new commit, the next run sees the new
#   revision and re-fetches only the files whose contents changed. A file that is
#   already local and unchanged is never re-downloaded.
#
#   Files are stored at their repo-relative path (e.g. shared/UD-Q6_K_XL/foo.gguf) so
#   hf can diff and resume them; the name the loaders expect (shared/foo.gguf) is a
#   symlink to it. Interrupted runs resume where they stopped. Nothing is deleted.
#
# USAGE
#   ./fetch-all.sh                 fetch everything missing/outdated (resumable)
#   ./fetch-all.sh --check          show what WOULD be downloaded, fetch nothing
#   ./fetch-all.sh --force          re-download every file even if unchanged
#   ./fetch-all.sh --only qwen4     only GGUF quants + shared files
#   ./fetch-all.sh --only strata    only the .strata engine builds
#   ./fetch-all.sh --only inkling   only Inkling-2-Mini
#
#   # keep a log of every run:
#   ./fetch-all.sh 2>&1 | tee -a ~/models/fetch.log
set -uo pipefail

MODE=fetch; FORCE=0; ONLY=
while [ $# -gt 0 ]; do
  case $1 in
    --check|--dry-run) MODE=check ;;
    --force)           FORCE=1 ;;
    --only)            shift; ONLY=${1:-} ;;
    --only=*)          ONLY=${1#*=} ;;
    -h|--help)         sed -n '2,30p' "$0"; exit 0 ;;
    *) echo "unknown option: $1 (try --help)" >&2; exit 2 ;;
  esac
  shift
done
case $ONLY in ''|qwen4|strata|inkling) ;; *) echo "--only must be qwen4, strata or inkling" >&2; exit 2 ;; esac

ROOT=${MODELS_DIR:-$HOME/models}
STATE=$ROOT/.revisions
Q4=$ROOT/qwen4/qwen4-35b-a3b
STRATA=$ROOT/qwen4/qwen4-35b-a3b-strata
INK=$ROOT/inkling/inkling-2-mini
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

# ── repos ─────────────────────────────────────────────────────────────────────
UNS_Q4=unsloth/Qwen4-35B-A3B-GGUF
ISTA_Q4=ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF
ABL_Q4=SC117/Qwen4-35B-A3B-abliterated-GSQ-RCO-GGUF
UKIS_Q4=ukisai/Swift-Qwen4-35B-A3B-GSQ-RCO-GGUF
STR_Q4=strata-engine/Qwen4-35B-A3B-Strata
STR_INK=strata-engine/Inkling-2-Mini-Strata
DF_INK=strata-engine/Inkling-2-Mini-DFlash2
ISTA_INK=ISTA-DASLab/Inkling-2-Mini-GSQ-RCO-GGUF
UNS_INK=unsloth/Inkling-2-Mini-GGUF
REPOS=("$UNS_Q4" "$ISTA_Q4" "$ABL_Q4" "$UKIS_Q4" "$STR_Q4" "$STR_INK" "$DF_INK" "$ISTA_INK" "$UNS_INK")
# last known good revision per repo — used only when the HF API cannot be reached
FALLBACK=(
  85a51187d937d87d799be9a10fa30732ee31432c
  5ad37d0645bfce69cab202c1077fad1243e25bed
  2f4456647037c838b232c4a935f0eb73d7739bc2
  e7d39139c8de44ba535ae9b10c56bfa34870f160
  7075570aadec5c33168c9295521d032bc2b83c48
  5623ceb47d7a01db827460ce1c23e7818a75661b
  04ecd36faef74e696f0a7b6b3c119264442a6234
  f0da1097633dd7c2f5733e4077cff861be122245
  8078d149286eec7193795413b9e0643da6d11fa1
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
  if [ -z "$old" ]; then       st="new (first run)"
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
size_of() { tsv_of "$1" | awk -F'\t' -v p="$2" '$1==p{print $2; exit}'; }
has_file() { names_of "$1" | grep -qxF -- "$2"; }
shards_of() { names_of "$1" | grep -E "^${2}/[^/]+\.gguf$" | sort; }
first_shard() { shards_of "$1" "$2" | head -1; }
last_shard()  { shards_of "$1" "$2" | tail -1; }

COMMON=()
[ "$FORCE" = 1 ] && COMMON+=(--force-download)
[ "$MODE" = check ] && COMMON+=(--dry-run)

declare -a EXPECT=()   # repo|remote-path|local-plain-file  (size-verified at the end)
exp() { EXPECT+=("$1|$2|$3"); }

adopt() { # move a legacy flattened copy into its repo-relative slot (saves a re-download)
  [ "$MODE" = check ] && return 0
  local dir=$1 p=$2
  local b=${p##*/}
  [ -f "$dir/$b" ] && [ ! -L "$dir/$b" ] && [ ! -e "$dir/$p" ] || return 0
  mkdir -p "$(dirname "$dir/$p")" && mv "$dir/$b" "$dir/$p"
}
alias_up() { # top-level name -> repo-relative path, for paths that live in a subdir
  [ "$MODE" = check ] && return 0
  local dir=$1; shift
  for p in "$@"; do
    case $p in */*.gguf) [ -e "$dir/$p" ] && ln -sfn "$p" "$dir/${p##*/}" ;; esac
  done
}
dl() { # dl <label> <local-dir> <repo> <path...>
  local label=$1 dir=$2 repo=$3; shift 3
  if [ $# -eq 0 ]; then warn "no file resolved for $label — skipped"; FAIL=$((FAIL+1)); FAILED+=("$label"); return 1; fi
  [ "$MODE" = check ] || mkdir -p "$dir"
  # a symlink in the destination makes hf stat its own metadata through the
  # link (ELOOP); a self-link never resolves at all — clear it before writing
  local f
  for f in "$@"; do
    [ -L "$dir/$f" ] && rm -f "$dir/$f"
  done
  note "== $label"
  if ! hf download "$repo" "$@" --revision "${SHA[$repo]}" --local-dir "$dir" ${COMMON[@]+"${COMMON[@]}"} < /dev/null; then
    FAIL=$((FAIL+1)); FAILED+=("$label"); return 1
  fi
  local p
  for p in "$@"; do exp "$repo" "$p" "$dir/$p"; done
  alias_up "$dir" "$@"
}

# ── Qwen4 shared: tokenizer, projector, the three PLE tables ─────────────────
PLE_IQ4NL=; PLE_Q5=; PLE_Q8=; PLE_Q4=
qwen4_shared() {
  local dir=$Q4/shared p
  [ "$MODE" = check ] || mkdir -p "$dir/tokenizer"
  mapfile -t tok < <(names_of "$STR_Q4" | grep '^tokenizer/')
  [ ${#tok[@]} -gt 0 ] && dl "qwen4 shared: tokenizer (${#tok[@]} files)" "$dir" "$STR_Q4" "${tok[@]}"
  dl "qwen4 shared: mmproj-BF16.gguf" "$dir" "$UNS_Q4" mmproj-BF16.gguf

  # PLE tables = last shard of each unsloth quant that carries one
  local q ple
  for q in UD-Q4_K_XL UD-Q5_K_XL UD-Q6_K_XL; do
    ple=$(last_shard "$UNS_Q4" "$q"); [ -n "$ple" ] || { warn "no shard found in $UNS_Q4/$q"; continue; }
    case $q in
      UD-Q4_K_XL) PLE_IQ4NL=$(basename "$ple") ;;
      UD-Q5_K_XL) PLE_Q5=$(basename "$ple") ;;
      UD-Q6_K_XL) PLE_Q8=$(basename "$ple") ;;
    esac
    adopt "$dir" "$ple"
    dl "qwen4 shared: PLE $q $(basename "$ple")" "$dir" "$UNS_Q4" "$ple"
  done

  # the engine also pins a second, smaller PLE table (PLE-Q4, 11.5 GB) for rows
  # that cannot afford the Q8_0 one; it is published whole in the strata repo
  if has_file "$STR_Q4" Qwen4-35B-A3B-PLE-Q4.gguf; then
    PLE_Q4=Qwen4-35B-A3B-PLE-Q4.gguf
    dl "qwen4 shared: PLE-Q4 (low-RAM table)" "$dir" "$STR_Q4" "$PLE_Q4"
  else
    warn "$STR_Q4 no longer ships Qwen4-35B-A3B-PLE-Q4.gguf — low-RAM PLE table skipped"
  fi
}

# ── Qwen4 quants: shard 1 per quant, symlinks to shared/ ─────────────────────
link_q4() { # <quant-dir> <ple-table-name>
  [ "$MODE" = check ] && return 0
  local q=$1 ple=$2
  ln -sfn ../shared/tokenizer "$q/tokenizer"
  ln -sf ../shared/mmproj-BF16.gguf "$q/"
  [ -n "$ple" ] && ln -sf "../shared/$ple" "$q/"
}
qwen4_quants() {
  local q name ple
  # unsloth UD quants (PLE table by quant family)
  while read -r name ple; do
    [ -n "$name" ] || continue
    case $name in
      UD-Q5_K_XL) ple=$PLE_Q5 ;;
      UD-Q6_K_XL|UD-Q8_K_XL) ple=$PLE_Q8 ;;
      *) ple=$PLE_IQ4NL ;;
    esac
    q=$Q4/$(echo "$name" | tr 'A-Z' 'a-z')
    [ "$MODE" = check ] || mkdir -p "$q"
    adopt "$q" "$(first_shard "$UNS_Q4" "$name")"
    dl "qwen4 $(echo "$name" | tr 'A-Z' 'a-z')" "$q" "$UNS_Q4" "$(first_shard "$UNS_Q4" "$name")"
    link_q4 "$q" "$ple"
  done <<EOF
UD-Q4_K_XL -
UD-Q4_K_M -
UD-IQ4_XS -
UD-IQ3_XXS -
UD-Q5_K_XL -
UD-Q6_K_XL -
UD-Q8_K_XL -
EOF
  # ISTA-DASLab GSQ-RCO quants (single-shard names at repo root, PLE = Q8_0 table)
  for name in IQ2_S Q2_K_XL IQ3_XXS IQ3_S; do
    q=$Q4/gsq-rco-$(echo "$name" | tr 'A-Z' 'a-z')
    [ "$MODE" = check ] || mkdir -p "$q"
    adopt "$q" "Qwen4-35B-A3B-GSQ-RCO-$name-00001-of-00002.gguf"
    dl "qwen4 gsq-rco-$(echo "$name" | tr 'A-Z' 'a-z')" "$q" "$ISTA_Q4" \
       "Qwen4-35B-A3B-GSQ-RCO-$name-00001-of-00002.gguf"
    link_q4 "$q" "$PLE_Q8"
  done
  # SC117's refusal-free (abliterated) GSQ-RCO builds the engine lists
  for name in IQ3_XXS IQ2_S; do
    lc=$(echo "$name" | tr 'A-Z' 'a-z')
    q=$Q4/gsq-rco-$lc-abliterated
    f="Qwen4-35B-A3B-GSQ-RCO-$name-abliterated-00001-of-00002.gguf"
    [ "$MODE" = check ] || mkdir -p "$q"
    has_file "$ABL_Q4" "$f" || { warn "$ABL_Q4 no longer ships $f"; continue; }
    adopt "$q" "$f"
    dl "qwen4 gsq-rco-$lc-abliterated" "$q" "$ABL_Q4" "$f"
    link_q4 "$q" "$PLE_Q8"
  done
  # UkisAI's Swift fine-tune of the same GSQ-RCO builds
  for name in IQ2_S Q2_K_XL IQ3_XXS IQ3_S; do
    lc=$(echo "$name" | tr 'A-Z' 'a-z')
    q=$Q4/ukisai-gsq-rco-$lc
    f="Swift-Qwen4-35B-A3B-GSQ-RCO-$name-00001-of-00002.gguf"
    [ "$MODE" = check ] || mkdir -p "$q"
    has_file "$UKIS_Q4" "$f" || { warn "$UKIS_Q4 no longer ships $f"; continue; }
    adopt "$q" "$f"
    dl "qwen4 ukisai-gsq-rco-$lc" "$q" "$UKIS_Q4" "$f"
    link_q4 "$q" "$PLE_Q8"
  done
}

# ── Qwen4 Strata engine builds ───────────────────────────────────────────────
link_v3() { # <strata-folder>: the shared sidecars a tier folder loads beside its pack
  [ "$MODE" = check ] && return 0
  local d=$1 g
  ln -sfn ../../qwen4-35b-a3b/shared/tokenizer "$d/tokenizer"
  [ -n "$PLE_Q8" ] && ln -sfn "../../qwen4-35b-a3b/shared/$PLE_Q8" "$d/Qwen4-35B-A3B-PLE-Q8_0.gguf"
  [ -n "$PLE_Q4" ] && ln -sfn "../../qwen4-35b-a3b/shared/$PLE_Q4" "$d/Qwen4-35B-A3B-PLE-Q4.gguf"
  for g in Qwen4-35B-A3B-MTP.strata Qwen4-35B-A3B-Vision.strata Qwen4-35B-A3B-Loop.safetensors; do
    ln -sfn "../shared/$g" "$d/$g"
  done
}
qwen4_strata() {
  local dir=$STRATA/shared t f mtp= p
  [ -z "$PLE_Q8" ] && PLE_Q8=$(basename "$(last_shard "$UNS_Q4" UD-Q6_K_XL)")
  [ -z "$PLE_Q8" ] && warn "could not resolve the Q8_0 PLE table name — strata tiers left without it"
  [ -z "$PLE_Q4" ] && has_file "$STR_Q4" Qwen4-35B-A3B-PLE-Q4.gguf && PLE_Q4=Qwen4-35B-A3B-PLE-Q4.gguf
  [ "$MODE" = check ] || mkdir -p "$STRATA"/compact "$STRATA"/balanced "$STRATA"/ultra "$dir"
  for t in Compact Balanced Ultra; do
    f=Qwen4-35B-A3B-$t.strata
    has_file "$STR_Q4" "$f" || { warn "$STR_Q4 no longer ships $f"; continue; }
    dl "strata $t" "$STRATA/$(echo "$t" | tr 'A-Z' 'a-z')" "$STR_Q4" "$f"
  done
  # auxiliary files: prefer the plain MTP.strata when the repo publishes it
  if has_file "$STR_Q4" Qwen4-35B-A3B-MTP.strata; then mtp=Qwen4-35B-A3B-MTP.strata
  else mtp=$(names_of "$STR_Q4" | grep -E '^Qwen4-35B-A3B-MTP-.*\.strata$' | head -1)
  fi
  for f in Qwen4-35B-A3B-Vision.strata Qwen4-35B-A3B-Loop.safetensors; do
    has_file "$STR_Q4" "$f" || { warn "$STR_Q4 no longer ships $f"; continue; }
    dl "strata shared: $f" "$dir" "$STR_Q4" "$f"
  done
  [ -n "$mtp" ] && dl "strata shared: $mtp" "$dir" "$STR_Q4" "$mtp"
  if [ "$MODE" != check ] && [ -n "$mtp" ] && [ "$mtp" != Qwen4-35B-A3B-MTP.strata ]; then
    ln -sfn "$mtp" "$dir/Qwen4-35B-A3B-MTP.strata"     # stable name the loader uses
  elif [ "$MODE" != check ] && [ "$(readlink "$dir/Qwen4-35B-A3B-MTP.strata" 2>/dev/null)" = Qwen4-35B-A3B-MTP.strata ]; then
    rm -f "$dir/Qwen4-35B-A3B-MTP.strata"              # self-link left by older runs
    warn "removed a self-referential Qwen4-35B-A3B-MTP.strata in ${dir#$ROOT/}"
  fi
  # v3 builds (".strata v3, QAT", published 2026-12 for Compact and Balanced): the
  # same tier re-trained, so it gets its own folder and a row can start either the
  # v2 or the v3 artifact.  The file keeps the remote -v3 name on purpose: this
  # repo's strata-serve rows name it explicitly (--model <dir>/Qwen4-35B-A3B-<T>-v3
  # .strata) and the v3 config is derived from the folder tag.  setup's own update
  # path is the other way round — it fetches that -v3 remote name and writes it
  # over the tier's local name in place — so a folder holding both artifacts has to
  # stay off setup's auto-discovery, which the -v3 name does.
  for t in compact balanced; do
    case $t in compact) C=Compact ;; balanced) C=Balanced ;; esac
    d="$STRATA/$t-v3"; f="Qwen4-35B-A3B-$C-v3.strata"
    [ "$MODE" = check ] || mkdir -p "$d"
    if has_file "$STR_Q4" "$f"; then
      dl "qwen4 strata $t-v3" "$d" "$STR_Q4" "$f"
    else
      warn "$f is not published - skipped"
    fi
    link_v3 "$d"
  done
  [ "$MODE" = check ] && return 0
  # the tiers read the PLE table from their own folder, under this exact name:
  # setup asks for Qwen4-35B-A3B-PLE-Q8_0.gguf, while the table is published as
  # the last shard of the UD-Q6_K_XL GGUF, so the shard is linked under both names.
  # The low-RAM PLE-Q4 table (published whole in the strata repo) is linked too.
  for t in compact balanced ultra; do
    link_v3 "$STRATA/$t"
  done
}

# ── Inkling-2-Mini ───────────────────────────────────────────────────────────
ink_links() { # <build-dir>
  [ "$MODE" = check ] && return 0
  local q=$1
  ln -sfn ../shared/tokenizer.json ../shared/tokenizer_config.json ../shared/chat_template.jinja \
           ../shared/config.json ../shared/special_tokens_map.json "$q/"
  ln -sfn ../shared/dflash2.safetensors "$q/"
}
inkling() {
  local dir=$INK/shared p q f
  [ "$MODE" = check ] || mkdir -p "$dir"
  mapfile -t tok < <(names_of "$STR_INK" | grep -Ex 'tokenizer\.json|tokenizer_config\.json|chat_template\.jinja|config\.json|special_tokens_map\.json')
  [ ${#tok[@]} -gt 0 ] && dl "inkling shared: tokenizer + config" "$dir" "$STR_INK" "${tok[@]}"
  f=Inkling-2-Mini-DFlash2-mix.safetensors
  # older runs kept the drafter only under the loader name — move it back so hf sees
  # the repo-named file and skips the 552 MB download instead of fetching it again
  if [ ! -e "$dir/$f" ] && [ -f "$dir/dflash2.safetensors" ] && [ ! -L "$dir/dflash2.safetensors" ]; then
    [ "$MODE" = check ] || mv -f "$dir/dflash2.safetensors" "$dir/$f"
  fi
  adopt "$dir" "$f"
  if [ "$MODE" = check ] && [ -e "$dir/$f" -o -e "$dir/dflash2.safetensors" ]; then
    note "inkling shared: dflash2 drafter present"
  else
    dl "inkling shared: dflash2 drafter" "$dir" "$DF_INK" "$f"
  fi
  [ "$MODE" != check ] && ln -sfn "$f" "$dir/dflash2.safetensors"

  while IFS='|' read -r out repo files; do
    q=$INK/$out; [ "$MODE" = check ] || mkdir -p "$q"
    read -r -a fl <<< "$files"
    dl "inkling $out" "$q" "$repo" "${fl[@]}"
    ink_links "$q"
  done <<EOF
sq-20|$STR_INK|Inkling-2-Mini-SQv2-20.strata Inkling-2-Mini-Vision-v2.strata
sq-15|$STR_INK|Inkling-2-Mini-SQ-15.strata Inkling-2-Mini-Vision-v2.strata
sq-10|$STR_INK|Inkling-2-Mini-SQ-10.strata Inkling-2-Mini-Vision-v2.strata
gsq-rco-iq3_s|$ISTA_INK|Inkling-2-Mini-GSQ-RCO-IQ3_S.gguf
ud-q4_k_xl|$UNS_INK|Inkling-2-Mini-UD-Q4_K_XL.gguf
EOF
}

# ── run ──────────────────────────────────────────────────────────────────────
run_qwen4()  { qwen4_shared; qwen4_quants; }
run_strata() { qwen4_strata; }
run_ink()    { inkling; }

note ""
case $ONLY in
  qwen4)   run_qwen4 ;;
  strata)  run_strata ;;
  inkling) run_ink ;;
  *)       run_qwen4; note ""; run_strata; note ""; run_ink ;;
esac

# ── verify: sizes vs the resolved revision + every symlink resolves ──────────
note ""
note "=== verify"
# An interrupted download leaves hf resume markers in .cache/huggingface/download.
# Once the real file beside them is complete and newer they are stale, and they
# make the state look like a live download (strata-serve --list showed SQ-10 as
# DOWNLOADING for a finished 10.5 GB build), so they are pruned here.
if [ "$MODE" != check ]; then
  while IFS= read -r md; do
    d=$(dirname "$(dirname "$(dirname "$md")")")
    while IFS= read -r -d '' f; do
      find "$d" -maxdepth 1 -type f -newer "$f" -print -quit 2>/dev/null | grep -q . && rm -f "$f"
    done < <(find "$md" -name '*.incomplete' -print0 2>/dev/null)
  done < <(find "$Q4" "$STRATA" "$INK" -type d -path '*/.cache/huggingface/download' 2>/dev/null)
fi
for e in "${EXPECT[@]}"; do
  IFS='|' read -r repo rp lp <<< "$e"
  want=$(size_of "$repo" "$rp")
  if [ ! -e "$lp" ]; then
    [ "$MODE" = check ] || { warn "missing: $lp"; BAD=$((BAD+1)); }
    continue
  fi
  [ "$MODE" = check ] && continue
  got=$(stat -Lc %s "$lp" 2>/dev/null || echo -1)
  if [ -n "$want" ] && [ "$want" != "0" ] && [ "$want" != "$got" ]; then
    warn "size mismatch (stale/truncated): $lp  local=$got remote=$want"; BAD=$((BAD+1))
  fi
done
if [ "$MODE" != check ]; then
  while IFS= read -r l; do
    [ -e "$l" ] && continue
    t=$(readlink "$l" 2>/dev/null)
    if [ "$t" = "$(basename "$l")" ]; then
      warn "symlink loop (points at itself): ${l#$ROOT/} -> $t"; BAD=$((BAD+1))
    else
      warn "broken symlink: ${l#$ROOT/} -> ${t:-?}"; BAD=$((BAD+1))
    fi
  done < <(find "$Q4" "$STRATA" "$INK" -type l 2>/dev/null)
fi

[ "$MODE" = fetch ] && cp "$TMP/revisions" "$STATE"

note ""
if [ "$MODE" = check ]; then
  note "=== check only — nothing downloaded ($CHANGED repo(s) updated upstream since last run)"
  exit 0
fi
if [ "$FAIL" -gt 0 ] || [ "$BAD" -gt 0 ]; then
  note "=== INCOMPLETE: $FAIL download failure(s), $BAD verify problem(s) — re-run to resume"
  for l in ${FAILED[@]+"${FAILED[@]}"}; do note "  failed: $l"; done
  exit 1
fi
note "=== done — all files present, current, and verified against the resolved revisions"
du -sh "$Q4" "$STRATA" "$INK" 2>/dev/null