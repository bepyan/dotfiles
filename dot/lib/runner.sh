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
  list                                    show available steps
  help                                    show this help

options:
  --dry-run   print the plan without running it
  --prune     remove what is not declared (default: only report it)
  --no-input  never prompt (or DOT_NO_INPUT=1)

Without STEP, the steps in DOT_STEPS (dot.conf) run in order.

exit status:
  0  success
  1  a step or check failed
  2  usage or config error, nothing ran
EOF
}

dot::_valid_name() {
  case $1 in '' | *[!A-Za-z0-9_]*) return 1 ;; esac
  return 0
}

# Exits 2 unless step $1 has a file and an apply function.
dot::_require_step() {
  if ! dot::_valid_name "$1"; then dot::_fatal "invalid step name: $1"; fi
  if [ ! -f "$DOT_ROOT/steps/$1.sh" ]; then dot::_fatal "unknown step: $1 (no steps/$1.sh; see dot list)"; fi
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

dot::_worktree_blocked() {
  local line
  if [ ! -f "$DOT_ROOT/.git" ] || [ "${DOT_ALLOW_WORKTREE:-0}" = 1 ]; then return 1; fi
  line=$(grep '^gitdir:' "$DOT_ROOT/.git" || true)
  case $line in */worktrees/*) return 0 ;; esac
  return 1
}

dot::_worktree_guard() {
  if dot::_worktree_blocked; then
    dot::_fatal "$DOT_ROOT is a git worktree; links would break when it is removed (set DOT_ALLOW_WORKTREE=1 to override)"
  fi
}

dot::_in_default_steps() {
  local s
  for s in ${DOT_STEPS[@]+"${DOT_STEPS[@]}"}; do
    if [ "$s" = "$1" ]; then return 0; fi
  done
  return 1
}

dot::_list_step() {
  local name=$1 mode=$2 commands=apply desc=''
  if declare -F "step_${name}_update" >/dev/null; then commands=$commands,update; fi
  if declare -F "step_${name}_check" >/dev/null; then commands=$commands,doctor; fi
  if declare -F "step_${name}_desc" >/dev/null; then desc=$("step_${name}_desc"); fi
  printf '%-12s %-8s %-20s %s\n' "$name" "$mode" "$commands" "$desc"
}

dot::_list() {
  local name f
  printf '%s%-12s %-8s %-20s %s%s\n' "$DOT__DIM" STEP RUNS COMMANDS DESCRIPTION "$DOT__RESET"
  for name in ${DOT_STEPS[@]+"${DOT_STEPS[@]}"}; do dot::_list_step "$name" default; done
  for f in "$DOT_ROOT"/steps/*.sh; do
    name=${f##*/}
    name=${name%.sh}
    if ! dot::_valid_name "$name" || dot::_in_default_steps "$name"; then continue; fi
    if declare -F "step_${name}_apply" >/dev/null; then dot::_list_step "$name" named; fi
  done
}

# dot::_summary CMD OPTIONS DONE FAILED PENDING
dot::_summary() {
  local cmd=$1 opts=$2 pending=$5 time="${SECONDS}s"
  local done_names=() failed_names=()
  read -r -a done_names <<<"$3"
  read -r -a failed_names <<<"$4"
  if [ ${#failed_names[@]} -eq 0 ]; then
    if [ "$DOT_DRY_RUN" = 1 ]; then time="$time, dry-run: nothing changed"; fi
    printf '%s✓%s %s: %s ok (%s)\n' "$DOT__GREEN" "$DOT__RESET" "$cmd" "${#done_names[@]}" "$time"
    return 0
  fi
  {
    printf '%s✗%s %s: %s ok, %s failed: %s (%s)\n' "$DOT__RED" "$DOT__RESET" "$cmd" \
      "${#done_names[@]}" "${#failed_names[@]}" "${failed_names[*]}" "$time"
    if [ "$cmd" = doctor ] && dot::_worktree_blocked; then
      printf '  note: this is a git worktree; run dot doctor from the main checkout\n'
    elif [ "$cmd" = doctor ]; then
      printf '  next: dot apply %s\n' "${failed_names[*]}"
    else
      if [ -n "$pending" ]; then printf '  not run: %s\n' "$pending"; fi
      printf '  retry: dot %s %s%s%s\n' "$cmd" "${failed_names[*]}" "${pending:+ $pending}" "$opts"
    fi
  } >&2
}

dot::_main() {
  local cmd=${1:-} phase name fn rc f i total
  local no_input=0 opts='' ok='' failed='' pending=''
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
    list) phase=list ;;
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
        if [ "$cmd" != apply ] && [ "$cmd" != update ]; then dot::_fatal "--dry-run is not valid for $cmd"; fi
        DOT_DRY_RUN=1
        opts="$opts --dry-run"
        ;;
      --prune)
        if [ "$cmd" != apply ]; then dot::_fatal "--prune is only valid for apply"; fi
        DOT_PRUNE=1
        opts="$opts --prune"
        ;;
      --no-input)
        no_input=1
        opts="$opts --no-input"
        ;;
      -h | --help)
        dot::_usage
        return 0
        ;;
      -*) dot::_fatal "unknown option: $1 (see dot help)" ;;
      *) names+=("$1") ;;
    esac
    shift
  done
  if [ "$cmd" = list ] && [ ${#names[@]} -gt 0 ]; then dot::_fatal "list takes no STEP"; fi

  if [ -n "${DOT_ROOT:-}" ]; then
    DOT_ROOT=$(cd -P "$DOT_ROOT" 2>/dev/null && pwd -P) || dot::_fatal "DOT_ROOT is not a directory"
  else
    DOT_ROOT=$(cd -P "$DOT__ENGINE/.." && pwd -P)
  fi
  export DOT_ROOT DOT_DRY_RUN DOT_PRUNE

  case $phase in apply | update) dot::_worktree_guard ;; esac

  if [ ! -f "$DOT_ROOT/dot.conf" ]; then dot::_fatal "dot.conf not found in $DOT_ROOT"; fi
  dot::_source "$DOT_ROOT/dot.conf"
  if ! declare -p DOT_STEPS >/dev/null 2>&1; then dot::_fatal "dot.conf: DOT_STEPS is not set"; fi
  for f in "$DOT_ROOT"/steps/*.sh; do
    if [ -f "$f" ]; then dot::_source "$f"; fi
  done

  for name in ${DOT_STEPS[@]+"${DOT_STEPS[@]}"}; do dot::_require_step "$name"; done
  for name in ${names[@]+"${names[@]}"}; do dot::_require_step "$name"; done
  if [ "$cmd" = list ]; then
    dot::_list
    return 0
  fi
  if [ ${#names[@]} -eq 0 ]; then
    names=(${DOT_STEPS[@]+"${DOT_STEPS[@]}"})
  fi

  if [ "$no_input" = 1 ]; then DOT_NO_INPUT=1; fi
  export DOT_NO_INPUT="${DOT_NO_INPUT:-0}"
  if [ "$DOT_NO_INPUT" = 1 ]; then exec </dev/null; fi

  DOT__BACKUP_DIR=${XDG_STATE_HOME:-$HOME/.local/state}/dot/backup/$(date +%Y%m%d-%H%M%S)
  if [ -e "$DOT__BACKUP_DIR" ]; then DOT__BACKUP_DIR=$DOT__BACKUP_DIR-$$; fi

  i=0
  total=${#names[@]}
  while [ "$i" -lt "$total" ]; do
    name=${names[i]}
    i=$((i + 1))
    fn=step_${name}_${phase}
    if ! declare -F "$fn" >/dev/null; then
      printf '%s==> %s: no %s, skipped%s\n' "$DOT__DIM" "$name" "$phase" "$DOT__RESET"
      continue
    fi
    dot::_env
    printf '%s==> %s%s\n' "$DOT__BOLD" "$name" "$DOT__RESET $DOT__DIM($i/$total)$DOT__RESET"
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
      failed="$failed $name"
      dot::_err "$name: $phase failed (exit $rc)"
      if [ "$phase" != check ]; then
        pending=${names[*]:i}
        break
      fi
    else
      ok="$ok $name"
    fi
  done
  dot::_summary "$cmd" "$opts" "$ok" "$failed" "$pending"
  # shellcheck disable=SC2034 # read by bin/dot
  if [ -n "$failed" ]; then DOT__EXIT=1; fi
}
