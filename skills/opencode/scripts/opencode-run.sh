#!/usr/bin/env bash
# Run `opencode run` for delegated, non-interactive work with tiered model routing.
# Usage: opencode-run.sh [--tier fast|mid|heavy|heavy-alt|free] [--dir <path>] [--no-archive] [opencode run args...]
# Env:
#   OPENCODE_HARD_TIMEOUT     Hard timeout in seconds (default: 600, integer > 10)
#   OPENCODE_MODEL_FAST       Default: opencode-go/deepseek-v4.1-flash
#   OPENCODE_MODEL_MID        Default: opencode-go/kimi-k3
#   OPENCODE_MODEL_HEAVY      Default: opencode-go/gpt-6-luna
#   OPENCODE_MODEL_HEAVY_ALT  Default: opencode-go/kimi-k3.1-pro
#   OPENCODE_MODEL_FREE       Default: opencode/deepseek-v4.1-flash-free
set -uo pipefail

hard="${OPENCODE_HARD_TIMEOUT:-600}"
model_fast="${OPENCODE_MODEL_FAST:-opencode-go/deepseek-v4.1-flash}"
model_mid="${OPENCODE_MODEL_MID:-opencode-go/kimi-k3}"
model_heavy="${OPENCODE_MODEL_HEAVY:-opencode-go/gpt-6-luna}"
model_heavy_alt="${OPENCODE_MODEL_HEAVY_ALT:-opencode-go/kimi-k3.1-pro}"
model_free="${OPENCODE_MODEL_FREE:-opencode/deepseek-v4.1-flash-free}"

die() { echo "opencode-run: $1" >&2; exit "$2"; }

command -v opencode >/dev/null 2>&1 || die "opencode not found on PATH." 127
command -v timeout >/dev/null 2>&1 || die "timeout (coreutils) not found on PATH." 127
[[ "$hard" =~ ^[0-9]{1,5}$ ]] && (( 10#$hard > 10 && 10#$hard <= 86400 )) || die "OPENCODE_HARD_TIMEOUT must be an integer between 11 and 86400." 64
hard=$((10#$hard))

tier=""
tier_set=0
workdir=""
no_archive=0
has_model=0
has_session=0
has_archived=0
pass_args=()

while (( $# )); do
  case "$1" in
    --tier)
      (( $# >= 2 )) || die "--tier requires a value (fast|mid|heavy|heavy-alt|free)." 64
      tier="$2"; tier_set=1; shift 2 ;;
    --tier=*)
      tier="${1#--tier=}"; tier_set=1; shift ;;
    --dir)
      (( $# >= 2 )) || die "--dir requires a directory path." 64
      workdir="$2"; shift 2 ;;
    --dir=*)
      workdir="${1#--dir=}"; shift ;;
    --no-archive)
      no_archive=1; shift ;;
    -m|--model)
      (( $# >= 2 )) || die "$1 requires a provider/model value." 64
      has_model=1; pass_args+=("$1" "$2"); shift 2 ;;
    --model=*)
      has_model=1; pass_args+=("$1"); shift ;;
    -c|--continue)
      has_session=1; pass_args+=("$1"); shift ;;
    -s|--session)
      (( $# >= 2 )) || die "$1 requires a session ID." 64
      has_session=1; pass_args+=("$1" "$2"); shift 2 ;;
    --session=*)
      has_session=1; pass_args+=("$1"); shift ;;
    --archived)
      has_archived=1; pass_args+=("$1"); shift ;;
    --)
      shift; pass_args+=("$@"); break ;;
    *)
      pass_args+=("$1"); shift ;;
  esac
done

if (( has_model && tier_set )); then
  die "cannot combine --tier with -m/--model; pass one or the other." 64
fi

if (( tier_set )) && [[ -z "$tier" ]]; then
  die "--tier cannot be empty; expected one of: fast, mid, heavy, heavy-alt, free." 64
fi

if [[ -n "$workdir" && ! -d "$workdir" ]]; then
  die "directory does not exist: $workdir" 64
fi

resolved_model=""
if (( ! has_model )); then
  case "${tier:-fast}" in
    fast)      resolved_model="$model_fast" ;;
    mid)       resolved_model="$model_mid" ;;
    heavy)     resolved_model="$model_heavy" ;;
    heavy-alt) resolved_model="$model_heavy_alt" ;;
    free)      resolved_model="$model_free" ;;
    *)         die "unknown tier '${tier}'; expected one of: fast, mid, heavy, heavy-alt, free." 64 ;;
  esac
fi

cmd_args=(run)
if (( ! no_archive && ! has_archived && ! has_session )); then
  cmd_args+=(--archived)
fi
if [[ -n "$resolved_model" ]]; then
  cmd_args+=(-m "$resolved_model")
fi
cmd_args+=("${pass_args[@]}")

out_file="$(mktemp)"
err_file="$(mktemp)"
trap 'rm -f "$out_file" "$err_file"' EXIT

if [[ -n "$workdir" ]]; then
  (cd "$workdir" && timeout --kill-after=10 "$hard" opencode "${cmd_args[@]}" </dev/null) >"$out_file" 2>"$err_file"
  rc=$?
else
  timeout --kill-after=10 "$hard" opencode "${cmd_args[@]}" </dev/null >"$out_file" 2>"$err_file"
  rc=$?
fi

cat "$out_file"
cat "$err_file" >&2

case "$rc" in
  0) ;;
  124|137)
    echo "opencode-run: opencode did not finish within ${hard}s." >&2 ;;
  *)
    if grep -qiF "not available in your country" "$out_file" "$err_file"; then
      echo "opencode-run: model is geo-restricted in your region. Use --tier free (${model_free}) or pass another verified model from 'opencode models'." >&2
      rc=66
    else
      echo "opencode-run: opencode exited with code $rc." >&2
    fi
    ;;
esac

exit "$rc"
