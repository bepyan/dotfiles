# Shared setup: every test gets a temporary HOME and DOT_ROOT.

setup() {
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  export HOME=$T/home
  export DOT_ROOT=$T/root
  export NO_COLOR=1
  unset XDG_STATE_HOME DOT_ALLOW_WORKTREE DOT_NO_INPUT
  mkdir -p "$HOME" "$DOT_ROOT/steps"
  DOT=$BATS_TEST_DIRNAME/../bin/dot
}

# conf LINE... writes dot.conf
conf() { printf '%s\n' "$@" >"$DOT_ROOT/dot.conf"; }

# step NAME LINE... writes steps/NAME.sh
step() {
  local name=$1
  shift
  printf '%s\n' "$@" >"$DOT_ROOT/steps/$name.sh"
}

# manifest LINE... writes links.conf
manifest() { printf '%s\n' "$@" >"$DOT_ROOT/links.conf"; }

# src PATH... creates files under DOT_ROOT
src() {
  local p
  for p in "$@"; do
    mkdir -p "$(dirname "$DOT_ROOT/$p")"
    echo "$p" >"$DOT_ROOT/$p"
  done
}

# Config with a single `link` step that reads links.conf.
link_conf() {
  conf 'DOT_STEPS=(link)'
  step link \
    'step_link_apply() { dot::links_apply links.conf; }' \
    'step_link_check() { dot::links_check links.conf; }'
}

# Prints a listing of HOME that changes if any entry is replaced.
snapshot() {
  find "$HOME" -exec stat -f '%i %m %HT %N %Y' {} + | sort
}

# has TEXT / lacks TEXT: assert on $output. Plain functions so that a failure
# fails the test on bash 3.2, where `[[ ]]` mid-test does not.
has() {
  case $output in *"$1"*) return 0 ;; esac
  printf 'expected output to contain: %s\n--- output\n%s\n' "$1" "$output" >&2
  return 1
}

lacks() {
  case $output in *"$1"*)
    printf 'expected output not to contain: %s\n--- output\n%s\n' "$1" "$output" >&2
    return 1
    ;;
  esac
}
