# shellcheck shell=bash
# Output and helpers available to step files.
# DOT__* globals here are also read by links.sh and runner.sh.
# shellcheck disable=SC2034

if [ -t 1 ] && [ -t 2 ] && [ -z "${NO_COLOR:-}" ] && [ "${TERM:-}" != dumb ]; then
  DOT__RED=$'\033[31m' DOT__GREEN=$'\033[32m' DOT__YELLOW=$'\033[33m'
  DOT__BOLD=$'\033[1m' DOT__DIM=$'\033[2m' DOT__RESET=$'\033[0m'
else
  DOT__RED='' DOT__GREEN='' DOT__YELLOW='' DOT__BOLD='' DOT__DIM='' DOT__RESET=''
fi

DOT__CHECK_FAILED=0

dot::info() { printf '  %s\n' "$*"; }

dot::warn() { printf '  %s!%s %s\n' "$DOT__YELLOW" "$DOT__RESET" "$*" >&2; }

dot::has() { command -v "$1" >/dev/null 2>&1; }

# Prompts draw on stderr.
dot::interactive() { [ "${DOT_NO_INPUT:-0}" != 1 ] && [ -t 0 ] && [ -t 2 ]; }

dot::run() {
  if [ "${DOT_DRY_RUN:-0}" = 1 ]; then
    printf '  %s[dry-run]%s %s\n' "$DOT__DIM" "$DOT__RESET" "$(dot::_quote "$@")"
    return 0
  fi
  printf '  %s$%s %s\n' "$DOT__DIM" "$DOT__RESET" "$(dot::_quote "$@")"
  "$@"
}

# Always returns 0. A failure is recorded in DOT__CHECK_FAILED, which the
# runner turns into the check phase's exit status.
dot::check() {
  local warn=0 label out rc=0
  if [ "${1:-}" = --warn ]; then
    warn=1
    shift
  fi
  label=$1
  shift
  out=$("$@" 2>&1) || rc=$?
  if [ "$rc" -eq 0 ]; then
    dot::_mark ok "$label"
    return 0
  fi
  if [ "$warn" = 1 ]; then
    dot::_mark warn "$label"
  else
    dot::_mark fail "$label"
  fi
  if [ -n "$out" ]; then
    printf '%s\n' "$out" | sed 's/^/      /'
  fi
  return 0
}

# dot::_mark ok|warn|fail LABEL
dot::_mark() {
  case $1 in
    ok) printf '  %s✓%s %s\n' "$DOT__GREEN" "$DOT__RESET" "$2" ;;
    warn) printf '  %s✗%s %s %s(warning)%s\n' "$DOT__YELLOW" "$DOT__RESET" "$2" "$DOT__DIM" "$DOT__RESET" ;;
    fail)
      printf '  %s✗%s %s\n' "$DOT__RED" "$DOT__RESET" "$2"
      DOT__CHECK_FAILED=1
      ;;
  esac
}

dot::_err() { printf '%serror:%s %s\n' "$DOT__RED" "$DOT__RESET" "$*" >&2; }

dot::_fatal() {
  dot::_err "$*"
  exit 2
}

# Joins arguments into a shell-quoted string for display.
dot::_quote() {
  local out='' a q="'\\''"
  for a in "$@"; do
    case $a in
      '') a="''" ;;
      *[!A-Za-z0-9_./:=@%+,~-]*) a="'${a//\'/$q}'" ;;
    esac
    out="$out${out:+ }$a"
  done
  printf '%s' "$out"
}
