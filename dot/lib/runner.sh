# shellcheck shell=bash
# Command parsing, config loading and step execution.

DOT__EXIT=0

dot::_usage() {
  cat <<'EOF'
usage: dot <command> [STEP...] [options]

commands:
  apply  [STEP...] [--dry-run] [--prune]  bring steps to the declared state
  update [STEP...] [--dry-run]            upgrade versions
  doctor [STEP...]                        check without changing anything
  help                                    show this help

options:
  --dry-run  print the plan without running it
  --prune    remove what is not declared (default: only report it)

Without STEP, the steps in DOT_STEPS (dot.conf) run in order.
EOF
}

dot::_valid_name() {
  case $1 in '' | *[!A-Za-z0-9_]*) return 1 ;; esac
  return 0
}

# Exits 2 unless step $1 has a file and an apply function.
dot::_require_step() {
  if ! dot::_valid_name "$1"; then dot::_fatal "invalid step name: $1"; fi
  if [ ! -f "$DOT_ROOT/steps/$1.sh" ]; then dot::_fatal "unknown step: $1 (no steps/$1.sh)"; fi
  if ! declare -F "step_$1_apply" >/dev/null; then dot::_fatal "steps/$1.sh: step_$1_apply is not defined"; fi
}

dot::_source() {
  local rc
  set +e
  # shellcheck source=/dev/null
  . "$1"
  rc=$?
  set -e
  if [ "$rc" -ne 0 ]; then dot::_fatal "$1: exited with $rc while loading"; fi
}

dot::_env() {
  local rc
  if ! declare -F dot_env >/dev/null; then return 0; fi
  set +e
  dot_env
  rc=$?
  set -e
  if [ "$rc" -ne 0 ]; then dot::_fatal "dot_env returned $rc"; fi
}

dot::_worktree_guard() {
  local line
  if [ ! -f "$DOT_ROOT/.git" ] || [ "${DOT_ALLOW_WORKTREE:-0}" = 1 ]; then return 0; fi
  line=$(grep '^gitdir:' "$DOT_ROOT/.git" || true)
  case $line in
    */worktrees/*)
      dot::_fatal "$DOT_ROOT is a git worktree; links would break when it is removed (set DOT_ALLOW_WORKTREE=1 to override)"
      ;;
  esac
}

dot::_main() {
  local cmd=${1:-} phase name fn rc failed=0 f
  local names=()
  if [ $# -gt 0 ]; then shift; fi
  case $cmd in
    help | -h | --help)
      dot::_usage
      return 0
      ;;
    apply) phase=apply ;;
    update) phase=update ;;
    doctor) phase=check ;;
    '')
      dot::_usage >&2
      exit 2
      ;;
    *) dot::_fatal "unknown command: $cmd (see dot help)" ;;
  esac

  DOT_DRY_RUN=0
  DOT_PRUNE=0
  while [ $# -gt 0 ]; do
    case $1 in
      --dry-run)
        if [ "$cmd" = doctor ]; then dot::_fatal "--dry-run is not valid for doctor"; fi
        DOT_DRY_RUN=1
        ;;
      --prune)
        if [ "$cmd" != apply ]; then dot::_fatal "--prune is only valid for apply"; fi
        DOT_PRUNE=1
        ;;
      -*) dot::_fatal "unknown option: $1" ;;
      *) names+=("$1") ;;
    esac
    shift
  done

  if [ -n "${DOT_ROOT:-}" ]; then
    DOT_ROOT=$(cd -P "$DOT_ROOT" 2>/dev/null && pwd -P) || dot::_fatal "DOT_ROOT is not a directory"
  else
    DOT_ROOT=$(cd -P "$DOT__ENGINE/.." && pwd -P)
  fi
  export DOT_ROOT DOT_DRY_RUN DOT_PRUNE

  if [ "$phase" != check ]; then dot::_worktree_guard; fi

  if [ ! -f "$DOT_ROOT/dot.conf" ]; then dot::_fatal "dot.conf not found in $DOT_ROOT"; fi
  dot::_source "$DOT_ROOT/dot.conf"
  if ! declare -p DOT_STEPS >/dev/null 2>&1; then dot::_fatal "dot.conf: DOT_STEPS is not set"; fi
  for f in "$DOT_ROOT"/steps/*.sh; do
    if [ -f "$f" ]; then dot::_source "$f"; fi
  done

  for name in ${DOT_STEPS[@]+"${DOT_STEPS[@]}"}; do dot::_require_step "$name"; done
  for name in ${names[@]+"${names[@]}"}; do dot::_require_step "$name"; done
  if [ ${#names[@]} -eq 0 ]; then
    names=(${DOT_STEPS[@]+"${DOT_STEPS[@]}"})
  fi

  DOT__BACKUP_DIR=${XDG_STATE_HOME:-$HOME/.local/state}/dot/backup/$(date +%Y%m%d-%H%M%S)
  if [ -e "$DOT__BACKUP_DIR" ]; then DOT__BACKUP_DIR=$DOT__BACKUP_DIR-$$; fi

  for name in ${names[@]+"${names[@]}"}; do
    fn=step_${name}_${phase}
    if ! declare -F "$fn" >/dev/null; then
      printf '%s==> %s: no %s, skipped%s\n' "$DOT__DIM" "$name" "$phase" "$DOT__RESET"
      continue
    fi
    dot::_env
    printf '%s==> %s%s\n' "$DOT__BOLD" "$name" "$DOT__RESET"
    set +e
    (
      set -euo pipefail
      cd "$DOT_ROOT"
      DOT__CHECK_FAILED=0
      "$fn"
      if [ "$phase" = check ]; then exit "$DOT__CHECK_FAILED"; fi
    )
    rc=$?
    set -e
    if [ "$rc" -ne 0 ]; then
      failed=1
      dot::_err "$name: $phase failed (exit $rc)"
      if [ "$phase" != check ]; then break; fi
    fi
  done
  # shellcheck disable=SC2034 # read by bin/dot
  DOT__EXIT=$failed
}
