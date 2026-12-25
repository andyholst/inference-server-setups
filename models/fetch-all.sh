#!/usr/bin/env bash
# fetch-all.sh — download AND update the whole Strata-engine model set in one run.
#
#   Qwen4-35B-A3B    ~/models/qwen4/qwen4-35b-a3b/<quant>/            + shared/
#   Qwen4 Strata     ~/models/qwen4/qwen4-35b-a3b-strata/<tier>/      + shared/
#   Inkling-2-Mini   ~/models/inkling/inkling-2-mini/<build>/         + shared/
#   Qwen3.8-Flash-Next ~/models/flashnext/qwen3.8-flash-next-unsloth/<build>/ + shared/
#   Swift 1.5        ~/models/flashnext/swift-1.5/<build>/            + shared/
#   Ornith-1.5-35B-A3B ~/models/ornith/ornith-1.5-35b-a3b/<build>/    + shared/
#   NemoChonk-Nano-95B-A7B ~/models/nemochonk/nemochonk-nano-95b-a7b/<build>/ + shared/
#   DeepSeek-V4.1-Flash-1214 ~/models/deepseek41/  (flat family folder: 3 builds' shards + Engram IQ4 + dspark + mmproj)
#   Muse-Glimmer-1.5-30B ~/models/glimmer/          (flat: 23 build GGUFs + shared dflash + mmprojs)
#   Hy4-Flash ~/models/hy4-flash/                   (flat: SQ-64, SQ-96, SQ-128 + Engram-Q8 + Vision)
#   Ling-3.2-Air ~/models/ling-3.2-air/             (flat: SQ-96 + Vision + MTP)
#   MLX lane      ~/models/mlx/<preset>/            (omarchy-mlx / Apple GPU Vulkan packs — see
#                                                    mlx/model-presets.json + fetch-mlx.sh: Qwen4-35B-A3B,
#                                                    Qwen3.8, Qwen3.5, Gemma 4, GLM-4.7, MiniMax, Kimi,
#                                                    LFM2.5, Ministral 3, Inkling 2, Bonsai, Laya)
#
#   SCOPE: Qwen4-35B-A3B, Inkling-2-Mini, Unsloth's UD-IQ1_M + UD-Q2_0 (v3.1) of
#   Qwen3.8-Flash-Next, the Swift 1.5 fine-tune of the same model (IQ2_XS,
#   IQ3_XXS, IQ3_S — setup.py lists Q2_0 under qwen only), Ornith-1.5-35B-A3B
#   (Q4_K_M, Q5_K_M, Q6_K, Q8_0), Mistral 5 Nano NemoChonk-Nano-95B-A7B
#   (Ultra, Compact, Kujirachan CHiPS-Abliterated Ultra/Compact — the `.strata`
#   packs, the shared DMTP5 draft + Vision shards and tokenizer/ — and the five
#   ISTA-DASLab GSQ-RCO GGUFs IQ2_XXS..IQ3_S in per-build folders),
#   DeepSeek-V4.1-Flash-1214 GSQ-RCO (IQ1_S, IQ1_M, IQ2_XXS —
#   5 shards each + the shared Engram IQ4, dspark MXFP4 drafter and mmproj Q8_0),
#   Meta Muse-Glimmer 1.5 30B (23 builds: 4 GSQ-RCO, 7 Unsloth, INT4-Q4_K from
#   meta-models, 4 Kujirachan GSQ-RCO-CHiPS and 7 Kujirachan CHiPS-Abliterated GGUFs,
#   plus the shared dflash Q4_K drafter, the Q8_0/BF16/INT4 mmprojs),
#   Tencent Hy4-Flash (SQ-64/96/128 `.strata` packs + shared Engram-Q8 + Vision)
#   and inclusionAI Ling-3.2-Air (SQ-96 pack + Vision + MTP). setup.py's tables
#   list more families and sizes (FAMILIES / QWEN4_FAMILIES / INKLING_FAMILIES /
#   OWN_PATH_FAMILIES / NEMOCHONK_FAMILIES / DSV41_FAMILIES / GLIMMER_FAMILIES /
#   HY4_FAMILIES / LING32_FAMILIES) — none of the rest is fetched here.
#   FLASH_QUANTS narrows the two Unsloth builds; SWIFT_QUANTS / ORNITH_QUANTS /
#   NEMOCHONK_QUANTS / DSV41_QUANTS / GLIMMER_QUANTS / HY4_QUANTS / LING_QUANTS
#   narrow theirs.
#
#   Flash-Next: each build is 3 shards, and shard 3 is the n-gram (PLE) table —
#   the same file (same sha256) in both builds, so it lands once in shared/ and
#   each build folder links its own shard-3 name at it: 28.8 GB stored once.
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
#   ./fetch-all.sh --only flashnext only Qwen3.8-Flash-Next (UD-IQ1_M + UD-Q2_0)
#   ./fetch-all.sh --only swift     only Swift 1.5 (IQ2_XS, IQ3_XXS, IQ3_S)
#   ./fetch-all.sh --only ornith    only Ornith-1.5-35B-A3B (Q4_K_M..Q8_0)
#   ./fetch-all.sh --only nemochonk only NemoChonk-Nano-95B-A7B (Ultra, Compact,
#                       CHiPS-Ultra, CHiPS-Compact, GSQ-RCO-IQ2_XXS..IQ3_S)
#   ./fetch-all.sh --only dsv41     only DeepSeek-V4.1-Flash-1214 (IQ1_S, IQ1_M, IQ2_XXS)
#   ./fetch-all.sh --only glimmer   only Muse-Glimmer-1.5-30B (23 builds, Kujirachan CHiPS included)
#   ./fetch-all.sh --only hy4       only Tencent Hy4-Flash (SQ-64/96/128 + Engram-Q8 + Vision)
#   ./fetch-all.sh --only ling      only inclusionAI Ling-3.2-Air (SQ-96 + Vision + MTP)
#   ./fetch-all.sh --only mlx       only the MLX lane (fetch-mlx.sh — omarchy-mlx Apple-GPU packs:
#                       Qwen4-35B-A3B, Qwen3.8, Qwen3.5, Gemma 4, GLM-4.7, MiniMax, Kimi, LFM2.5,
#                       Ministral 3, Inkling 2, Bonsai, Laya, plus the uncensored|cyber Qwen4 packs;
#                       MLX_ONLY=qwen4|uncensored|cyber|small|huge|<id> narrows)
#   FLASH_QUANTS=UD-Q2_0 ./fetch-all.sh --only flashnext    just that size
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
    -h|--help)         sed -n '2,/^set -uo/p' "$0" | sed '$d'; exit 0 ;;
    *) echo "unknown option: $1 (try --help)" >&2; exit 2 ;;
  esac
  shift
done
case $ONLY in ''|qwen4|strata|inkling|flashnext|swift|ornith|nemochonk|dsv41|glimmer|hy4|ling|mlx) ;; *) echo "--only must be qwen4, strata, inkling, flashnext, swift, ornith, nemochonk, dsv41, glimmer, hy4, ling or mlx" >&2; exit 2 ;; esac

ROOT=${MODELS_DIR:-$HOME/models}
STATE=$ROOT/.revisions
Q4=$ROOT/qwen4/qwen4-35b-a3b
STRATA=$ROOT/qwen4/qwen4-35b-a3b-strata
INK=$ROOT/inkling/inkling-2-mini
FN=$ROOT/flashnext/qwen3.8-flash-next
SWIFT=$ROOT/flashnext/swift-1.5
ORN=$ROOT/ornith/ornith-1.5-35b-a3b
NEM=$ROOT/nemochonk/nemochonk-nano-95b-a7b
DSV41=$ROOT/deepseek41
GLIM=$ROOT/glimmer
HY4=$ROOT/hy4-flash
LING=$ROOT/ling-3.2-air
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
FN_UNS=unsloth/Qwen3.8-Flash-Next-GGUF
SW_FN=ukisai/Swift-1.5-Qwen3.8-Flash-Next-GSQ-RCO-GGUF
ORN_REPO=ornith-ai/Ornith-1.5-35B-A3B-GGUF
NEM_REPO=strata-engine/NemoChonk-Nano-95B-A7B-Preview-Strata
NEM_CHIPS=Kujirachan/NemoChonk-Nano-95B-A7B-Preview-CHiPS-Abliterated-Strata
NEM_GSQ=ISTA-DASLab/NemoChonk-Nano-95B-A7B-Preview-GSQ-RCO-GGUF
ATOM_Q4=AtomicChat/Qwen4-35B-A3B-Uncensored-GGUF
ABIR_Q4=Abiray/Qwen4-35B-A3B-GSQ-RCO-Uncensored-abliterated-GGUF
DSV41_REPO=ISTA-DASLab/DeepSeek-V4.1-Flash-1214-GSQ-RCO-GGUF
GLIM_GSQ=ISTA-DASLab/Muse-Glimmer-1.5-30B-GSQ-RCO-GGUF
GLIM_UNS=unsloth/Muse-Glimmer-1.5-30B-GGUF
GLIM_META=meta-models/Muse-Glimmer-1.5-30B-GGUF
GLIM_KJ_GSQ=Kujirachan/Muse-Glimmer-1.5-30B-GSQ-RCO-CHiPS-Abliterated-GGUF
GLIM_KJ_UNS=Kujirachan/Muse-Glimmer-1.5-30B-CHiPS-Abliterated-GGUF
HY4_REPO=strata-engine/Hy4-Flash-Strata
LING_REPO=strata-engine/Ling-3.2-Air-Strata
REPOS=("$UNS_Q4" "$ISTA_Q4" "$ABL_Q4" "$UKIS_Q4" "$STR_Q4" "$STR_INK" "$DF_INK" "$ISTA_INK" "$UNS_INK" "$FN_UNS" "$SW_FN" "$ORN_REPO" "$NEM_REPO" "$NEM_CHIPS" "$NEM_GSQ" "$ATOM_Q4" "$ABIR_Q4" "$DSV41_REPO" "$GLIM_GSQ" "$GLIM_UNS" "$GLIM_META" "$GLIM_KJ_GSQ" "$GLIM_KJ_UNS" "$HY4_REPO" "$LING_REPO")
# last known good revision per repo — used only when the HF API cannot be reached
FALLBACK=(
  3260a77d6f04ad2a5b227b1915b6a1d148140fad
  38e9fe264223145a2c0b52e77d569da0a1161e9f
  6e9fe5b00021fe8b28d062e8467598b855819dc0
  e7d39139c8de44ba535ae9b10c56bfa34870f160
  7075570aadec5c33168c9295521d032bc2b83c48
  5623ceb47d7a01db827460ce1c23e7818a75661b
  04ecd36faef74e696f0a7b6b3c119264442a6234
  f0da1097633dd7c2f5733e4077cff861be122245
  8078d149286eec7193795413b9e0643da6d11fa1
  f5d175de2cf7f720d45d6064019a81fcf056e986
  99bb8f7f95c7aa7b24a36a7786a4f657b30f5d3d
  12393612fd4f730ff5aadc23e9b8f9648aa49ceb
  d3b310494081437ae27c6617e733d733ce43a098
  4df19563a6ffb0e1cb9b54263d86ecca28671766
  113bcf6123acaa456a3cba0e9427f029387358e4
  c2fc3f679f1b67e461fb304a25985f73804dfbf5
  8146eb9103ec713fe1b0d34d8d3e93a90283e2ff
  main
  50d3ef7c9a9df569ab7ada95cb9bd816bb9279e1
  3fd47b689ebdc2e160b537717cae869a85e1811a
  916bf4e6737f6e99751310a7d4c569f21da516aa
  9e3e604a7b647394e010210f46a21a3c8cc1be33
  aabba3b4719fd57174013a62edaf77c0accb6708
  main
  main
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
tsv_of() { # tsv_of <repo>  ->  name<TAB>size<TAB>oid
  local r=$1 f="$TMP/${1//\//_}"
  if [ ! -s "$f" ]; then
    curl -sfL --max-time 60 "https://huggingface.co/api/models/$r/revision/${SHA[$r]}?blobs=true" 2>/dev/null \
      | jq -r '.siblings[]? | [.rfilename, (.size // 0), (.lfs.oid // "")] | @tsv' > "$f" || true
  fi
  cat "$f"
}
oid_of() { tsv_of "$1" | awk -F'\t' -v p="$2" '$1==p{print $3; exit}'; }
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
  # The four K-quants at the end (Q3_K, Q3_K_XL, Q3_K_XXS, Q4_K_S) are the 2026-12-16 addition that
  # shipped with Strata 0.2.32; the revision fallback for this repo moved with them.
  for name in IQ2_S Q2_K_XL IQ3_XXS IQ3_S Q3_K Q3_K_XL Q3_K_XXS Q4_K_S; do
    q=$Q4/gsq-rco-$(echo "$name" | tr 'A-Z' 'a-z')
    [ "$MODE" = check ] || mkdir -p "$q"
    adopt "$q" "Qwen4-35B-A3B-GSQ-RCO-$name-00001-of-00002.gguf"
    dl "qwen4 gsq-rco-$(echo "$name" | tr 'A-Z' 'a-z')" "$q" "$ISTA_Q4" \
       "Qwen4-35B-A3B-GSQ-RCO-$name-00001-of-00002.gguf"
    link_q4 "$q" "$PLE_Q8"
  done
  # SC117's refusal-free (abliterated) GSQ-RCO builds: the engine's ABL_BUILDS are
  # exactly these two (IQ3_XXS, IQ2_S); the repo also publishes an IQ3_S re-quant but
  # setup.py has no build id for it, so it is not fetched (nothing could serve it)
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
  # AtomicChat's uncensored v6 builds (control 0.1.89 ATOMIC_BUILDS): all eight quants,
  # every file at the repo root; the Q8_0 shard name carries no "AD-", the other seven
  # do. PLE table follows the engine's own GGUF_QUANTS pins per quant family.
  for name in IQ2_XXS IQ2_XS IQ3_S IQ4_XS Q4_K_M Q5_K_M Q6_K Q8_0; do
    lc=$(echo "$name" | tr 'A-Z' 'a-z')
    q=$Q4/ad-uncensored-$lc
    if [ "$name" = Q8_0 ]; then
      f=Qwen4-35B-A3B-Uncensored-Q8_0-00001-of-00002.gguf; ple=$PLE_Q8
    else
      f="Qwen4-35B-A3B-Uncensored-AD-$name-00001-of-00002.gguf"
      case "$name" in
        IQ2_XXS | IQ2_XS | IQ3_S) ple=$PLE_IQ4NL ;;
        IQ4_XS | Q4_K_M | Q5_K_M) ple=$PLE_Q5 ;;
        *) ple=$PLE_Q8 ;;
      esac
    fi
    [ "$MODE" = check ] || mkdir -p "$q"
    has_file "$ATOM_Q4" "$f" || { warn "$ATOM_Q4 no longer ships $f"; continue; }
    adopt "$q" "$f"
    dl "qwen4 ad-uncensored-$lc" "$q" "$ATOM_Q4" "$f"
    link_q4 "$q" "$ple"
  done
  # Abiray's abliterated Q4_K_S (control 0.1.89 ABIRAY_BUILDS): ISTA's K-quant with
  # 78 middle-layer tensors abliterated, served as GSQ-RCO-Q4_K_S-abliterated; the
  # file name puts "Uncensored" first and the engine pins the Q8_0 PLE table.
  f=Qwen4-35B-A3B-Uncensored-GSQ-RCO-Q4_K_S-00001-of-00002.gguf
  q=$Q4/gsq-rco-q4_k_s-abliterated
  if has_file "$ABIR_Q4" "$f"; then
    [ "$MODE" = check ] || mkdir -p "$q"
    adopt "$q" "$f"
    dl "qwen4 gsq-rco-q4_k_s-abliterated" "$q" "$ABIR_Q4" "$f"
    link_q4 "$q" "$PLE_Q8"
  else
    warn "$ABIR_Q4 no longer ships $f"
  fi
  # llama.cpp MTP / dflash drafters, published under MTP/ in the unsloth repo (0.24-3.76 GB). They
  # are what the "llama.cpp + MTP" speedups in the 0.2.32 notes measure; the Strata engine carries
  # its own MTP.strata sidecar, so these are opt-in for the llama.cpp lane only.
  if [ "${WITH_MTP:-0}" = 1 ]; then
    for f in MTP/mtp-Qwen4-35B-A3B-Q8_0.gguf MTP/dflash-Qwen4-35B-A3B-Q8_0.gguf; do
      has_file "$UNS_Q4" "$f" || { warn "$UNS_Q4 no longer ships $f"; continue; }
      dl "qwen4 drafter $(basename "$f")" "$Q4/mtp" "$UNS_Q4" "$f"
    done
  fi
}

# ── Qwen4 Strata engine builds ───────────────────────────────────────────────
# setup.py 0.1.80 pins the tiers as the v3 QAT bytes under the plain Compact and
# Balanced names, while the repo still publishes them under a "-v3" remote name
# that REMOTE_NAMES maps onto the plain one, and keeps the earlier 11.5/22.6 GB
# generation in FILES_V2 as a still-runnable install it offers to update in place
# (old -> *.v2-old, new -> *.v3-update, then the plain name). So: fetch the -v3
# remote, land it under the plain local name, and archive whatever earlier
# generation was there under v2/<tier>/ -- NOT *.v2-old beside the pack, because
# the engine's recovery reads that as a crashed update and puts the old file
# back on the next serve (silently reverting v3 to v2).
tier_remote() { case $1 in Compact|Balanced) printf 'Qwen4-35B-A3B-%s-v3.strata\n' "$1" ;; *) printf 'Qwen4-35B-A3B-%s.strata\n' "$1" ;; esac; }
tier_bytes() { case $1 in Compact) echo 15262613504 ;; Balanced) echo 24869666816 ;; *) echo 28078309376 ;; esac; }
tier_bytes_v2() { case $1 in Compact) echo 11489329152 ;; Balanced) echo 22636199936 ;; *) echo 0 ;; esac; }
# The engine's update recovery (qwen4_update._undo_unfinished) treats a
# <plain>.v2-old file beside the pack as an update that crashed half way: on the
# next serve/launch it moves the current pack back to .v3-update and restores
# the .v2-old over the plain name, silently serving the old generation. So the
# earlier generation is archived OUTSIDE the tier folder, under v2/<tier>/.
tier_v2_dir() { printf '%s/v2/%s\n' "$STRATA" "$(printf '%s' "$1" | tr 'A-Z' 'a-z')"; }
archive_old() { # <dir> <file> <tier>: move an earlier generation to the v2 archive
  local p=$1 f=$2 t=$3 a
  [ -f "$p/$f" ] || return 0
  a=$(tier_v2_dir "$t"); mkdir -p "$a"
  mv -f "$p/$f" "$a/$f"
}
adopt_tier() { # <dir> <plain-name> <tier>: archive an earlier generation, never overwrite
  local p=$1 f=$2 t=$3 cur
  cur=$(stat -c %s "$p/$f" 2>/dev/null || echo 0)
  [ "$cur" = "$(tier_bytes "$t")" ] || archive_old "$p" "$f" "$t"
}
link_v3() { # <strata-folder>: the shared sidecars a tier folder loads beside its pack
  [ "$MODE" = check ] && return 0
  local d=$1 g
  ln -sfn ../../qwen4-35b-a3b/shared/tokenizer "$d/tokenizer"
  # the pin-named standalone table wins; the UD-Q6_K_XL shard is only the fallback
  if [ -n "${PLE_Q8_STD:-}" ] && [ -e "$ROOT/qwen4/qwen4-35b-a3b/shared/$PLE_Q8_STD" ]; then
    ln -sfn "../../qwen4-35b-a3b/shared/$PLE_Q8_STD" "$d/Qwen4-35B-A3B-PLE-Q8_0.gguf"
  elif [ -n "$PLE_Q8" ] && [ -e "$ROOT/qwen4/qwen4-35b-a3b/shared/$PLE_Q8" ]; then
    ln -sfn "../../qwen4-35b-a3b/shared/$PLE_Q8" "$d/Qwen4-35B-A3B-PLE-Q8_0.gguf"
  fi
  [ -n "$PLE_Q4" ] && ln -sfn "../../qwen4-35b-a3b/shared/$PLE_Q4" "$d/Qwen4-35B-A3B-PLE-Q4.gguf"
  for g in Qwen4-35B-A3B-MTP.strata Qwen4-35B-A3B-Vision.strata Qwen4-35B-A3B-Loop.safetensors; do
    ln -sfn "../shared/$g" "$d/$g"
  done
}
qwen4_strata() {
  local dir=$STRATA/shared t f remote mtp= p
  [ -z "$PLE_Q8" ] && PLE_Q8=$(basename "$(last_shard "$UNS_Q4" UD-Q6_K_XL)")
  [ -z "$PLE_Q8" ] && warn "could not resolve the Q8_0 PLE table name - strata tiers left without it"
  [ -z "$PLE_Q4" ] && has_file "$STR_Q4" Qwen4-35B-A3B-PLE-Q4.gguf && PLE_Q4=Qwen4-35B-A3B-PLE-Q4.gguf
  [ "$MODE" = check ] || mkdir -p "$STRATA"/compact "$STRATA"/balanced "$STRATA"/ultra "$dir"
  for t in Compact Balanced Ultra; do
    f=Qwen4-35B-A3B-$t.strata; remote=$(tier_remote "$t"); p="$STRATA/$(echo "$t" | tr 'A-Z' 'a-z')"
    has_file "$STR_Q4" "$remote" || { warn "$STR_Q4 does not ship $remote"; continue; }
    if [ "$MODE" != check ]; then
      # clear the engine's crash-left .v2-old marker: archive the old generation,
      # never leave it beside the pack (see tier_v2_dir above)
      if [ -f "$p/$f.v2-old" ]; then
        mkdir -p "$(tier_v2_dir "$t")"
        [ -f "$p/$f" ] || mv -f "$p/$f.v2-old" "$p/$f"    # old-only state: restore then archive below
        if [ "$(stat -c %s "$p/$f" 2>/dev/null || echo 0)" != "$(tier_bytes "$t")" ]; then
          archive_old "$p" "$f" "$t"
        fi
        [ -f "$p/$f.v2-old" ] && rm -f "$p/$f.v2-old"
      fi
      # a complete engine .v3-update staging file is already the pinned pack:
      # archive whatever older file is in place, then move the staged file in
      if [ "$(stat -c %s "$p/$f" 2>/dev/null || echo 0)" != "$(tier_bytes "$t")" ] \
        && [ "$(stat -c %s "$p/.v3-update/$f" 2>/dev/null || echo 0)" = "$(tier_bytes "$t")" ]; then
        adopt_tier "$p" "$f" "$t"
        mv -f "$p/.v3-update/$f" "$p/$f"
      fi
      # a leftover staging dir beside the current pack is dead weight
      if [ "$(stat -c %s "$p/$f" 2>/dev/null || echo 0)" = "$(tier_bytes "$t")" ] && [ -d "$p/.v3-update" ]; then
        rm -rf "$p/.v3-update"
      fi
    fi
    # a tier already at the pinned size is done: fetching the -v3 remote name again
    # would pull the same 15-25 GB over a complete file
    # a pure stat, so --check reports tiers honestly too (otherwise a dry run claims
    # it would pull 15-25 GB that is already on disk)
    if [ "$(stat -c %s "$p/$f" 2>/dev/null || echo 0)" = "$(tier_bytes "$t")" ]; then
      # a complete pinned pack makes any hf .incomplete copy in the tier's cache
      # stale; left behind it keeps strata-serve reading the row as DOWNLOADING
      [ "$MODE" != check ] && find "$p/.cache/huggingface/download" -maxdepth 1 -name '*.incomplete' -delete 2>/dev/null
      note "strata $t: already current"; continue
    fi
    # the earlier generation under the plain name is archived, never overwritten
    [ "$MODE" != check ] && adopt_tier "$p" "$f" "$t"
    dl "strata $t" "$p" "$STR_Q4" "$remote"
    if [ "$MODE" != check ] && [ "$remote" != "$f" ]; then
      mv -f "$p/$remote" "$p/$f"
      # the size check has to look at the name the tiers use, not the remote one
      for i in "${!EXPECT[@]}"; do
        case ${EXPECT[$i]} in "$STR_Q4|$remote|"*) EXPECT[$i]="$STR_Q4|$remote|$p/$f" ;; esac
      done
    fi
  done
  # WITH_V2=1 keeps the earlier generation in v2/<tier>/ (outside the tier folder,
  # where the engine's update recovery cannot mistake it for a crashed swap). The
  # engine's own FILES_V2 names which tiers ever had one: Compact and Balanced, not Ultra.
  if [ "$MODE" != check ] && [ "${WITH_V2:-0}" = 1 ]; then
    for t in Compact Balanced; do
      a=$(tier_v2_dir "$t"); p="$STRATA/$(echo "$t" | tr 'A-Z' 'a-z')"
      if [ -f "$a/Qwen4-35B-A3B-$t.strata" ]; then
        note "strata $t: earlier generation already archived in ${a#$ROOT/}"
        continue
      fi
      if [ -f "$p/Qwen4-35B-A3B-$t.strata.v2-old" ]; then
        mkdir -p "$a"
        mv -f "$p/Qwen4-35B-A3B-$t.strata.v2-old" "$a/Qwen4-35B-A3B-$t.strata"
        note "strata $t: archived existing .v2-old copy"
        continue
      fi
      # the earlier generation is published under the same plain name the current pack
      # uses, so it downloads into a side directory, never over the current pack, and
      # is fetched directly rather than through dl(): the archive is not a file the
      # verify pass is supposed to see under its remote name
      v2tmp="$STRATA/.v2-stage"; mkdir -p "$v2tmp"
      note "== strata $t: earlier generation (v2)"
      if hf download "$STR_Q4" "Qwen4-35B-A3B-$t.strata" --revision "${SHA[$STR_Q4]}" --local-dir "$v2tmp" < /dev/null; then
        mkdir -p "$a"
        mv -f "$v2tmp/Qwen4-35B-A3B-$t.strata" "$a/Qwen4-35B-A3B-$t.strata"
      else
        warn "could not fetch the earlier $t generation"
      fi
      rm -rf "$v2tmp"
    done
  fi
  # A tier that is not at its pin after the loop is a silent wrong-generation install:
  # the plain remote name still publishes the earlier 11.5/22.6 GB bytes, so one stray
  # download of it can land on top of the current file. Say so instead of moving on.
  if [ "$MODE" != check ]; then
    for t in Compact Balanced Ultra; do
      p="$STRATA/$(echo "$t" | tr 'A-Z' 'a-z')"
      cur=$(stat -c %s "$p/Qwen4-35B-A3B-$t.strata" 2>/dev/null || echo 0)
      [ "$cur" = "$(tier_bytes "$t")" ] || warn "strata $t is $cur B, pin is $(tier_bytes "$t") B - re-fetch it"
    done
  fi
  # auxiliary files: the MTP file is published with the base-model revision in its
  # name and is what setup.py pins; the plain Qwen4-35B-A3B-MTP.strata is the earlier
  # co-trained sidecar that setup refetches by itself, so it must not win here
  mtp=$(names_of "$STR_Q4" | grep -E '^Qwen4-35B-A3B-MTP-.*\.strata$' | head -1)
  [ -z "$mtp" ] && mtp=Qwen4-35B-A3B-MTP.strata
  # The loader reads the stable name, but the repo ships the MTP file under a
  # revision-named one. Keep the repo-named file and point the stable name at it:
  # renaming the download left hf blind to it, so every run re-pulled 375 MB.
  mtp_stable=$dir/Qwen4-35B-A3B-MTP.strata
  mtp_ready=0
  if [ "$mtp" != Qwen4-35B-A3B-MTP.strata ] && [ -f "$mtp_stable" ] && [ ! -L "$mtp_stable" ] && [ ! -e "$dir/$mtp" ]; then
    if [ "$MODE" = check ]; then
      mtp_ready=1
    else
      mv -f "$mtp_stable" "$dir/$mtp"
    fi
  fi
  for f in Qwen4-35B-A3B-Vision.strata Qwen4-35B-A3B-Loop.safetensors; do
    has_file "$STR_Q4" "$f" || { warn "$STR_Q4 no longer ships $f"; continue; }
    dl "strata shared: $f" "$dir" "$STR_Q4" "$f"
  done
  if [ -n "$mtp" ] && [ "$mtp_ready" = 0 ]; then
    dl "strata shared: $mtp" "$dir" "$STR_Q4" "$mtp"
  fi
  if [ "$MODE" != check ] && [ -n "$mtp" ] && [ "$mtp" != Qwen4-35B-A3B-MTP.strata ]; then
    ln -sfn "$mtp" "$mtp_stable"   # stable name the loader uses
  elif [ "$MODE" != check ] && [ "$(readlink "$mtp_stable" 2>/dev/null)" = Qwen4-35B-A3B-MTP.strata ]; then
    rm -f "$mtp_stable"            # self-link left by older runs
    warn "removed a self-referential Qwen4-35B-A3B-MTP.strata in ${dir#$ROOT/}"
  fi
  [ "$MODE" = check ] && return 0
  # the tiers read the PLE table from their own folder, under this exact name:
  # setup asks for Qwen4-35B-A3B-PLE-Q8_0.gguf, and the engine publishes that table
  # as a file of its own (pinned by size and sha256). The UD-Q6_K_XL last shard
  # carries the same table inside a GGUF container 63,824 B larger, so it is only
  # the fallback for a tree that never fetched the standalone file.
  if [ -z "$(has_file "$STR_Q4" Qwen4-35B-A3B-PLE-Q8_0.gguf && echo y)" ]; then
    :
  else
    dl "strata shared: PLE Q8_0 (as published)" "$ROOT/qwen4/qwen4-35b-a3b/shared" "$STR_Q4" Qwen4-35B-A3B-PLE-Q8_0.gguf
    PLE_Q8_STD=Qwen4-35B-A3B-PLE-Q8_0.gguf
  fi
  for t in compact balanced ultra; do link_v3 "$STRATA/$t"; done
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

# ── Qwen3.8-Flash-Next: Unsloth UD-IQ1_M + UD-Q2_0 only ─────────────────────
# Each size is three shards: 1 the header, 2 the weights, 3 the n-gram (PLE) table
# the engine reads beside them. Shard 3 is the SAME file (same sha256, 05716382...)
# in both sizes, so it is fetched once into shared/ and each folder links its own
# shard-3 name at it: 28.8 GB stored once, not once per build.
FND=$ROOT/flashnext/qwen3.8-flash-next-unsloth
flashnext() {
  local dir=$FND/shared q lc qd p i last tn o tdir canon
  local index=$FND/shared/.table-oids
  local quants=${FLASH_QUANTS:-UD-IQ1_M UD-Q2_0}
  [ "$MODE" = check ] || mkdir -p "$dir"
  if has_file "$FN_UNS" mmproj-BF16.gguf; then
    dl "flashnext shared: mmproj-BF16.gguf" "$dir" "$FN_UNS" mmproj-BF16.gguf
  else
    warn "$FN_UNS no longer ships mmproj-BF16.gguf - vision left out"
  fi

  # the one n-gram table: the last shard of the first size this run fetches
  last=; o=
  for q in $quants; do
    mapfile -t p < <(names_of "$FN_UNS" | grep -E "^${q}/Qwen3[.]8-Flash-Next-${q}-[0-9]+-of-[0-9]+[.]gguf$" | sort)
    [ ${#p[@]} -gt 0 ] || continue
    last=${p[${#p[@]}-1]}; o=$(oid_of "$FN_UNS" "$last"); break
  done
  [ -n "$last" ] || { warn "no Flash-Next shards found in $FN_UNS - nothing to fetch"; return 1; }
  tn=${last##*/}
  canon=$(grep -m1 "^$o " "$index" 2>/dev/null | cut -d' ' -f2)
  [ -z "$canon" ] && [ -e "$dir/$tn" ] && canon=$tn
  if [ -z "$canon" ]; then
    canon=$tn
    adopt "$dir" "$last"
    dl "flashnext shared: n-gram table ($tn)" "$dir" "$FN_UNS" "$last" || return 1
    [ "$MODE" = check ] || printf '%s %s\n' "$o" "$tn" >> "$index"
  else
    note "flashnext: n-gram table already there as $canon"
  fi

  for q in $quants; do
    lc=$(printf '%s' "$q" | tr '[:upper:]' '[:lower:]')
    qd=$FND/$lc
    mapfile -t p < <(names_of "$FN_UNS" | grep -E "^${q}/Qwen3[.]8-Flash-Next-${q}-[0-9]+-of-[0-9]+[.]gguf$" | sort)
    if [ ${#p[@]} -eq 0 ]; then warn "$FN_UNS has no $q shards - skipped"; continue; fi
    last=${p[${#p[@]}-1]}; tn=${last##*/}
    tdir=$qd
    [ "$(oid_of "$FN_UNS" "$last")" = "$o" ] && tdir=$dir
    i=0
    for f in "${p[@]}"; do
      i=$((i+1))
      [ "$f" = "$last" ] && [ "$tdir" = "$dir" ] && continue      # linked below
      adopt "$qd" "$f"
      dl "flashnext $lc (shard $i/${#p[@]})" "$qd" "$FN_UNS" "$f"
    done
    [ "$MODE" = check ] && continue
    mkdir -p "$qd"
    ln -sfn "$(realpath --relative-to "$qd" "$dir/mmproj-BF16.gguf")" "$qd/mmproj-BF16.gguf"
    [ "$tdir" = "$qd" ] || { ln -sfn "$(realpath --relative-to "$qd" "$dir/$canon")" "$qd/$tn"
                             exp "$FN_UNS" "$last" "$qd/$tn"; }
  done
}

# ── Swift 1.5 (Qwen3.8-Flash-Next fine-tune): IQ2_XS, IQ3_XXS, IQ3_S ─────────
# setup.py FAMILIES["swift"]: two shards per size at the repo root, the same
# template as qwen (00001-of-00002 carries the header and n-gram table, and is
# the file the run config's --native and --ple-gguf both point at); one
# mmproj-Swift-Qwen3.8-Flash-Next-BF16.gguf shared by all three sizes. Q2_0 is
# not offered for swift (setup.py lists it under qwen only). The upstream repo's
# newer IQ3_S_G8 is not a build setup.py names, so it is not fetched.
swift() {
  local dir=$SWIFT/shared q lc qd p f mm i
  local quants=${SWIFT_QUANTS:-IQ2_XS IQ3_XXS IQ3_S}
  mm=mmproj-Swift-Qwen3.8-Flash-Next-BF16.gguf
  [ "$MODE" = check ] || mkdir -p "$dir"
  if has_file "$SW_FN" "$mm"; then
    dl "swift shared: $mm" "$dir" "$SW_FN" "$mm"
  else
    warn "$SW_FN no longer ships $mm - vision left out"
  fi
  for q in $quants; do
    lc=$(printf '%s' "$q" | tr '[:upper:]' '[:lower:]')
    qd=$SWIFT/$lc
    mapfile -t p < <(names_of "$SW_FN" | grep -E "^Swift-Qwen3[.]8-Flash-Next-GSQ-RCO-${q}-[0-9]+-of-[0-9]+[.]gguf$" | sort)
    if [ ${#p[@]} -eq 0 ]; then warn "$SW_FN has no $q shards - skipped"; continue; fi
    [ "$MODE" = check ] || mkdir -p "$qd"
    i=0
    for f in "${p[@]}"; do
      i=$((i+1))
      dl "swift $lc (shard $i/${#p[@]})" "$qd" "$SW_FN" "$f"
    done
    [ "$MODE" = check ] && continue
    [ -e "$dir/$mm" ] && ln -sfn "$(realpath --relative-to "$qd" "$dir/$mm")" "$qd/$mm"
  done
}

# ── Ornith-1.5-35B-A3B (own path, qwen35moe): Q4_K_M, Q5_K_M, Q6_K, Q8_0 ────
# setup.py OWN_PATH_FAMILIES["ornith"]: one GGUF per size, no pack; the first
# install cuts its tokenizer from the file. mmproj-Ornith-1.5-35B-BF16.gguf is
# the shared picture reader (vision is off in every served row).
ornith() {
  local dir=$ORN/shared q lc qd f mm
  local quants=${ORNITH_QUANTS:-Q4_K_M Q5_K_M Q6_K Q8_0}
  mm=mmproj-Ornith-1.5-35B-BF16.gguf
  [ "$MODE" = check ] || mkdir -p "$dir"
  if has_file "$ORN_REPO" "$mm"; then
    dl "ornith shared: $mm" "$dir" "$ORN_REPO" "$mm"
  else
    warn "$ORN_REPO no longer ships $mm - vision left out"
  fi
  for q in $quants; do
    lc=$(printf '%s' "$q" | tr '[:upper:]' '[:lower:]')
    qd=$ORN/$lc
    f=Ornith-1.5-35B-$q.gguf
    has_file "$ORN_REPO" "$f" || { warn "$ORN_REPO no longer ships $f"; continue; }
    [ "$MODE" = check ] || mkdir -p "$qd"
    dl "ornith $lc" "$qd" "$ORN_REPO" "$f"
    [ "$MODE" = check ] && continue
    [ -e "$dir/$mm" ] && ln -sfn "$(realpath --relative-to "$qd" "$dir/$mm")" "$qd/$mm"
  done
}

# ── NemoChonk-Nano-95B-A7B (Mistral 5 Nano; setup.py NEMOCHONK_FAMILIES) ────
# `.strata` packs only: Ultra (47.2 GiB) and Compact (35.5 GiB), plus the two
# companion shards the setup reads from the build's folder (DMTP5 1.0 GiB for
# drafting, Vision 1.6 GiB for pictures) and the tokenizer/ folder (tekken.json
# + the Python-side files). The companions and tokenizer/ live once in shared/
# and are linked into each build folder, the same layout as the other families.
nemochonk() {
  local dir=$NEM/shared q lc qd dmtp vis tok f repo flocal
  local quants=${NEMOCHONK_QUANTS:-Ultra Compact CHiPS-Ultra CHiPS-Compact GSQ-RCO-IQ2_XXS GSQ-RCO-IQ2_XS GSQ-RCO-IQ2_S GSQ-RCO-IQ3_XXS GSQ-RCO-IQ3_S}
  dmtp=NemoChonk-Nano-95B-A7B-DMTP5.strata
  vis=NemoChonk-Nano-95B-A7B-Vision.strata
  [ "$MODE" = check ] || mkdir -p "$dir/tokenizer"
  mapfile -t tok < <(names_of "$NEM_REPO" | grep '^tokenizer/')
  if [ ${#tok[@]} -gt 0 ]; then
    dl "nemochonk shared: tokenizer (${#tok[@]} files)" "$dir" "$NEM_REPO" "${tok[@]}"
  else
    warn "$NEM_REPO has no tokenizer/ files - tokenizer left out"
  fi
  for f in "$dmtp" "$vis"; do
    if has_file "$NEM_REPO" "$f"; then
      dl "nemochonk shared: $f" "$dir" "$NEM_REPO" "$f"
    else
      warn "$NEM_REPO no longer ships $f - left out"
    fi
  done
  for q in $quants; do
    lc=$(printf '%s' "$q" | tr '[:upper:]' '[:lower:]')
    qd=$NEM/$lc
    case $lc in
      ultra|compact)
        repo=$NEM_REPO; f=NemoChonk-Nano-95B-A7B-$q.strata ;;
      chips-ultra|chips-compact)
        # the CHiPS repo keeps the official file names (setup.py REMOTE_FILENAMES);
        # the engine reads the pack as NemoChonk-Nano-95B-A7B-CHiPS-Abliterated-<build>.strata
        n=$(printf '%s' "${lc#chips-}" | tr '[:lower:]' '[:upper:]')
        repo=$NEM_CHIPS; f=NemoChonk-Nano-95B-A7B-$n.strata
        flocal=NemoChonk-Nano-95B-A7B-CHiPS-Abliterated-$n.strata ;;
      gsq-rco-*)
        g=$(printf '%s' "${lc#gsq-rco-}" | tr '[:lower:]' '[:upper:]')
        repo=$NEM_GSQ; f=NemoChonk-Nano-95B-A7B-Preview-GSQ-RCO-$g.gguf ;;
      *) warn "nemochonk has no $q build - skipped"; continue ;;
    esac
    has_file "$repo" "$f" || { warn "$repo no longer ships $f"; continue; }
    [ "$MODE" = check ] || mkdir -p "$qd"
    dl "nemochonk $lc" "$qd" "$repo" "$f"
    if [ -n "$flocal" ]; then
      [ "$MODE" = check ] && flocal= && continue
      if [ -f "$qd/$f" ]; then
        mv -f "$qd/$f" "$qd/$flocal"
        EXPECT[-1]="$repo|$f|$qd/$flocal"   # the size check follows the renamed file
      fi
      flocal=
    fi
    [ "$MODE" = check ] && continue
    for f in "$dmtp" "$vis"; do
      [ -e "$dir/$f" ] && ln -sfn "$(realpath --relative-to "$qd" "$dir/$f")" "$qd/$f"
    done
    [ -d "$dir/tokenizer" ] && ln -sfn "$(realpath --relative-to "$qd" "$dir/tokenizer")" "$qd/tokenizer"
  done
}

# ── DeepSeek-V4.1-Flash-1214 GSQ-RCO (setup.py DSV41_FAMILIES, `strata-dsv41`) ─
# Flat family folder ~/models/deepseek41 (setup.py dsv41_folder): all three
# builds' shards, the shared Engram IQ4_NL table, the dspark MXFP4 drafter and
# the mmproj Q8_0 picture reader sit in it side by side — the setup reads the
# companions by filename from the build's folder, so no per-build subfolders.
dsv41() {
  local dir=$DSV41 f q n
  local quants=${DSV41_QUANTS:-IQ1_S IQ1_M IQ2_XXS}
  [ "$MODE" = check ] || mkdir -p "$dir"
  for f in DeepSeek-V4.1-Flash-1214-Engram-IQ4_NL.gguf dspark-DeepSeek-V4.1-Flash-1214-MXFP4.gguf mmproj-DeepSeek-V4.1-Flash-1214-Q8_0.gguf; do
    if has_file "$DSV41_REPO" "$f"; then
      dl "dsv41 shared: $f" "$dir" "$DSV41_REPO" "$f"
    else
      warn "$DSV41_REPO no longer ships $f — left out"
    fi
  done
  for q in $quants; do
    case $q in IQ1_S|IQ1_M|IQ2_XXS) ;; *) warn "dsv41 has no $q build — skipped"; continue ;; esac
    n=0
    for i in 1 2 3 4 5; do
      f=$(printf 'DeepSeek-V4.1-Flash-1214-GSQ-RCO-%s-0000%s-of-00005.gguf' "$q" "$i")
      has_file "$DSV41_REPO" "$f" || { warn "$DSV41_REPO has no $f — build $q incomplete"; break; }
      dl "dsv41 $q (shard $i/5)" "$dir" "$DSV41_REPO" "$f"
      n=$((n+1))
    done
    [ $n -eq 5 ] || FAIL=$((FAIL+1))
  done
}

# ── Meta Muse-Glimmer 1.5 30B (setup.py GLIMMER_FAMILIES, `strata-glimmer`) ───
# Flat family folder ~/models/glimmer (setup.py glimmer_folder): 12 build GGUFs
# (4 GSQ-RCO IQ2_XS..IQ3_S, 7 Unsloth NVFP4..BF16, Meta INT4-Q4_K) plus the
# companions every build reads from its folder: the shared dflash Q4_K drafter,
# the Q8_0 and BF16 mmprojs, and the INT4-Q4_K dflash + mmproj sidecars.
glimmer() {
  local dir=$GLIM f g
  local quants=${GLIMMER_QUANTS:-GSQ-RCO-IQ2_XS GSQ-RCO-IQ2_S GSQ-RCO-IQ3_XXS GSQ-RCO-IQ3_S NVFP4 UD-Q4_K_XL UD-IQ4_XS UD-Q5_K_XL UD-Q6_K_XL Q8_0 BF16 INT4-Q4_K GSQ-RCO-CHiPS-IQ2_XS GSQ-RCO-CHiPS-IQ2_S GSQ-RCO-CHiPS-IQ3_XXS GSQ-RCO-CHiPS-IQ3_S CHiPS-NVFP4 CHiPS-UD-Q4_K_XL CHiPS-UD-IQ4_XS CHiPS-UD-Q5_K_XL CHiPS-UD-Q6_K_XL CHiPS-Q8_0 CHiPS-BF16}
  [ "$MODE" = check ] || mkdir -p "$dir"
  for g in "$GLIM_GSQ:Muse-Glimmer-1.5-30B-GSQ-RCO-IQ2_XS.gguf" "$GLIM_GSQ:Muse-Glimmer-1.5-30B-GSQ-RCO-IQ2_S.gguf" \
           "$GLIM_GSQ:Muse-Glimmer-1.5-30B-GSQ-RCO-IQ3_XXS.gguf" "$GLIM_GSQ:Muse-Glimmer-1.5-30B-GSQ-RCO-IQ3_S.gguf" \
           "$GLIM_UNS:Muse-Glimmer-1.5-30B-NVFP4.gguf" "$GLIM_UNS:Muse-Glimmer-1.5-30B-UD-Q4_K_XL.gguf" \
           "$GLIM_UNS:Muse-Glimmer-1.5-30B-UD-IQ4_XS.gguf" "$GLIM_UNS:Muse-Glimmer-1.5-30B-UD-Q5_K_XL.gguf" \
           "$GLIM_UNS:Muse-Glimmer-1.5-30B-UD-Q6_K_XL.gguf" "$GLIM_UNS:Muse-Glimmer-1.5-30B-Q8_0.gguf" \
           "$GLIM_UNS:Muse-Glimmer-1.5-30B-BF16.gguf" "$GLIM_META:Muse-Glimmer-1.5-30B-INT4-Q4_K.gguf" \
           "$GLIM_KJ_GSQ:Muse-Glimmer-1.5-30B-GSQ-RCO-CHiPS-Abliterated-IQ2_XS.gguf" \
           "$GLIM_KJ_GSQ:Muse-Glimmer-1.5-30B-GSQ-RCO-CHiPS-Abliterated-IQ2_S.gguf" \
           "$GLIM_KJ_GSQ:Muse-Glimmer-1.5-30B-GSQ-RCO-CHiPS-Abliterated-IQ3_XXS.gguf" \
           "$GLIM_KJ_GSQ:Muse-Glimmer-1.5-30B-GSQ-RCO-CHiPS-Abliterated-IQ3_S.gguf" \
           "$GLIM_KJ_UNS:Muse-Glimmer-1.5-30B-CHiPS-Abliterated-NVFP4.gguf" \
           "$GLIM_KJ_UNS:Muse-Glimmer-1.5-30B-CHiPS-Abliterated-UD-Q4_K_XL.gguf" \
           "$GLIM_KJ_UNS:Muse-Glimmer-1.5-30B-CHiPS-Abliterated-UD-IQ4_XS.gguf" \
           "$GLIM_KJ_UNS:Muse-Glimmer-1.5-30B-CHiPS-Abliterated-UD-Q5_K_XL.gguf" \
           "$GLIM_KJ_UNS:Muse-Glimmer-1.5-30B-CHiPS-Abliterated-UD-Q6_K_XL.gguf" \
           "$GLIM_KJ_UNS:Muse-Glimmer-1.5-30B-CHiPS-Abliterated-Q8_0.gguf" \
           "$GLIM_KJ_UNS:Muse-Glimmer-1.5-30B-CHiPS-Abliterated-BF16.gguf"; do
    repo=${g%%:*}; f=${g#*:}
    b=${f#Muse-Glimmer-1.5-30B-}
    b=${b/-Abliterated/}   # the CHiPS repos name the file with "-Abliterated"; the build key is CHiPS-<quant>
    case " $quants " in *" $b "*) ;; *) continue ;; esac
    if has_file "$repo" "$f"; then
      dl "glimmer $f" "$dir" "$repo" "$f"
    else
      warn "$repo no longer ships $f — skipped"
    fi
  done
  for g in "$GLIM_META:dflash-Muse-Glimmer-1.5-30B-Q4_K.gguf" "$GLIM_META:mmproj-Muse-Glimmer-1.5-30B-Q8_0.gguf" \
           "$GLIM_META:mmproj-Muse-Glimmer-1.5-30B-BF16.gguf" "$GLIM_META:dflash-Muse-Glimmer-1.5-30B-INT4-Q4_K.gguf" \
           "$GLIM_META:mmproj-Muse-Glimmer-1.5-30B-INT4.gguf"; do
    repo=${g%%:*}; f=${g#*:}
    if has_file "$repo" "$f"; then
      dl "glimmer shared: $f" "$dir" "$repo" "$f"
    else
      warn "$repo no longer ships $f — left out"
    fi
  done
}

# ── Tencent Hy4-Flash (setup.py HY4_FAMILIES, `.strata` packs) ────────────────
# Flat family folder ~/models/hy4-flash (setup.py hy4_folder): the three SQ
# builds and the Engram-Q8 shard they share sit in it side by side, plus the
# Vision shard for pictures.
hy4() {
  local dir=$HY4 f
  local quants=${HY4_QUANTS:-SQ-64 SQ-96 SQ-128}
  [ "$MODE" = check ] || mkdir -p "$dir"
  for f in Hy4-Flash-Engram-Q8.strata Hy4-Flash-Vision.strata; do
    if has_file "$HY4_REPO" "$f"; then
      dl "hy4 shared: $f" "$dir" "$HY4_REPO" "$f"
    else
      warn "$HY4_REPO no longer ships $f — left out"
    fi
  done
  for q in $quants; do
    case $q in SQ-64|SQ-96|SQ-128) ;; *) warn "hy4 has no $q build — skipped"; continue ;; esac
    f=Hy4-Flash-$q.strata
    has_file "$HY4_REPO" "$f" || { warn "$HY4_REPO no longer ships $f — skipped"; continue; }
    dl "hy4 $q" "$dir" "$HY4_REPO" "$f"
  done
}

# ── inclusionAI Ling-3.2-Air (setup.py LING32_FAMILIES, `.strata` packs) ──────
# Flat family folder ~/models/ling-3.2-air (setup.py ling32_folder): the one SQ-96
# build, the Vision shard (pictures) and the MTP sidecar (990 MB, revision
# ff099487). The SQ-96 pack answers 404 at the published repo today — the file
# is fetched when upstream uploads it; the run reports it as missing.
ling32() {
  local dir=$LING f
  [ "$MODE" = check ] || mkdir -p "$dir"
  for f in Ling-3.2-Air-Vision.strata Ling-3.2-Air-MTP.strata Ling-3.2-Air-SQ-96.strata; do
    if has_file "$LING_REPO" "$f"; then
      dl "ling32 $f" "$dir" "$LING_REPO" "$f"
    else
      warn "$LING_REPO has no $f (not published yet) — skipped"
    fi
  done
}

# ── run ──────────────────────────────────────────────────────────────────────
run_qwen4()  { qwen4_shared; qwen4_quants; }
run_strata() { qwen4_strata; }
run_ink()    { inkling; }
run_fn()     { flashnext; }
run_swift()  { swift; }
run_ornith() { ornith; }
run_nemochonk() { nemochonk; }
run_dsv41()  { dsv41; }
run_glimmer() { glimmer; }
run_hy4()    { hy4; }
run_ling()   { ling32; }
run_mlx()    { # the omarchy-mlx (Apple GPU / Vulkan) lane: fetch-mlx.sh reads ~/models/mlx-presets.json
  local f=$ROOT/fetch-mlx.sh
  if [ ! -f "$f" ]; then warn "fetch-mlx.sh not in $ROOT — run scripts/apply.sh"; FAIL=$((FAIL+1)); FAILED+=("mlx"); return; fi
  local args=()
  [ "$MODE" = check ] && args+=(--check)
  [ "$FORCE" = 1 ] && args+=(--force)
  [ -n "${MLX_ONLY:-}" ] && args+=(--only "$MLX_ONLY")
  MODELS_DIR="$ROOT" sh "$f" ${args[@]+"${args[@]}"} || { FAIL=$((FAIL+1)); FAILED+=("mlx"); }
}

note ""
case $ONLY in
  qwen4)   run_qwen4 ;;
  strata)  run_strata ;;
  inkling) run_ink ;;
  flashnext) run_fn ;;
  swift)   run_swift ;;
  ornith)  run_ornith ;;
  nemochonk) run_nemochonk ;;
  dsv41)   run_dsv41 ;;
  glimmer) run_glimmer ;;
  hy4)     run_hy4 ;;
  ling)    run_ling ;;
  mlx)     run_mlx ;;
  *)       run_qwen4; note ""; run_strata; note ""; run_ink; note ""; run_fn; note ""; run_swift; note ""; run_ornith; note ""; run_nemochonk; note ""; run_dsv41; note ""; run_glimmer; note ""; run_hy4; note ""; run_ling; note ""; run_mlx ;;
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
  done < <(find "$Q4" "$STRATA" "$INK" "$ROOT/flashnext" "$ROOT/ornith" "$ROOT/nemochonk" "$DSV41" "$GLIM" "$HY4" "$LING" -type d -path '*/.cache/huggingface/download' 2>/dev/null)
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
  done < <(find "$Q4" "$STRATA" "$INK" "$ROOT/flashnext" "$ROOT/ornith" "$ROOT/nemochonk" "$DSV41" "$GLIM" "$HY4" "$LING" -type l 2>/dev/null)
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
du -sh "$Q4" "$STRATA" "$INK" "$ROOT/flashnext" "$ROOT/ornith" "$ROOT/nemochonk" "$DSV41" "$GLIM" "$HY4" "$LING" 2>/dev/null
