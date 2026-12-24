#!/usr/bin/env bats

load helper

# Steps a, b, c append their name to $HOME/log in each phase.
abc_conf() {
  conf 'DOT_STEPS=(a b c)'
  local n
  for n in a b c; do
    step "$n" \
      "step_${n}_apply() { echo $n >>\"\$HOME/log\"; }" \
      "step_${n}_check() { echo $n >>\"\$HOME/log\"; }"
  done
}

log() { tr '\n' ' ' <"$HOME/log"; }

# --- 명령과 옵션 ---

@test "help exits 0" {
  run "$DOT" help
  [ "$status" -eq 0 ]
  has "usage: dot"
}

@test "no command is a usage error" {
  run "$DOT"
  [ "$status" -eq 2 ]
}

@test "unknown command and options are rejected" {
  abc_conf
  run "$DOT" install
  [ "$status" -eq 2 ]
  run "$DOT" apply --force
  [ "$status" -eq 2 ]
  run "$DOT" doctor --dry-run
  [ "$status" -eq 2 ]
  run "$DOT" update --prune
  [ "$status" -eq 2 ]
  [ ! -e "$HOME/log" ]
}

# --- STEP 순서 ---

@test "runs DOT_STEPS in order without STEP" {
  abc_conf
  run "$DOT" apply
  [ "$status" -eq 0 ]
  [ "$(log)" = "a b c " ]
}

@test "runs STEP arguments in the given order" {
  abc_conf
  run "$DOT" apply c a
  [ "$status" -eq 0 ]
  [ "$(log)" = "c a " ]
}

@test "a step outside DOT_STEPS runs only when named" {
  abc_conf
  step extra 'step_extra_apply() { echo extra >>"$HOME/log"; }'
  run "$DOT" apply
  [ "$(log)" = "a b c " ]
  run "$DOT" apply extra
  [ "$status" -eq 0 ]
  [ "$(log)" = "a b c extra " ]
}

@test "unknown STEP is rejected before anything runs" {
  abc_conf
  run "$DOT" apply a nope
  [ "$status" -eq 2 ]
  has "unknown step: nope"
  [ ! -e "$HOME/log" ]
}

# --- phase ---

@test "a step without the phase function is skipped" {
  abc_conf
  step b 'step_b_apply() { :; }' 'step_b_update() { echo b >>"$HOME/log"; }'
  run "$DOT" update
  [ "$status" -eq 0 ]
  [ "$(log)" = "b " ]
  has "a: no update, skipped"
}

# --- 설정 오류 사전 감지 ---

@test "missing step file in DOT_STEPS fails before the first step" {
  abc_conf
  conf 'DOT_STEPS=(a ghost)'
  run "$DOT" apply
  [ "$status" -eq 2 ]
  [ ! -e "$HOME/log" ]
}

@test "missing apply function fails before the first step" {
  abc_conf
  step c 'step_c_check() { :; }'
  run "$DOT" doctor a
  [ "$status" -eq 2 ]
  has "step_c_apply is not defined"
  [ ! -e "$HOME/log" ]
}

@test "missing dot.conf or DOT_STEPS is a config error" {
  run "$DOT" apply
  [ "$status" -eq 2 ]
  conf 'X=1'
  run "$DOT" apply
  [ "$status" -eq 2 ]
}

# --- check ---

@test "doctor exits 1 on a failed check and keeps going" {
  conf 'DOT_STEPS=(a b)'
  step a 'step_a_apply() { :; }' \
    'step_a_check() { dot::check "fails" false; dot::check "passes" true; }'
  step b 'step_b_apply() { :; }' 'step_b_check() { dot::check "b runs" true; }'
  run "$DOT" doctor
  [ "$status" -eq 1 ]
  has "✗ fails"
  has "✓ passes"
  has "✓ b runs"
}

@test "dot::check --warn does not fail doctor" {
  conf 'DOT_STEPS=(a)'
  step a 'step_a_apply() { :; }' 'step_a_check() { dot::check --warn "soft" false; }'
  run "$DOT" doctor
  [ "$status" -eq 0 ]
  has "✗ soft (warning)"
}

@test "dot::check shows the output of a failed command" {
  conf 'DOT_STEPS=(a)'
  step a 'step_a_apply() { :; }' 'step_a_check() { dot::check "x" sh -c "echo why; exit 1"; }'
  run "$DOT" doctor
  [ "$status" -eq 1 ]
  has "      why"
}

@test "errexit is off inside a function passed to dot::check" {
  conf 'DOT_STEPS=(a)'
  step a 'step_a_apply() { :; }' \
    'probe() { false; touch "$HOME/reached"; }' \
    'step_a_check() { dot::check "probe" probe; }'
  run "$DOT" doctor
  [ "$status" -eq 0 ]
  [ -e "$HOME/reached" ]
}

# --- 헬퍼와 환경 ---

@test "dot::run prints instead of running under --dry-run" {
  conf 'DOT_STEPS=(a)'
  step a 'step_a_apply() { dot::run touch "$HOME/made it"; }'
  run "$DOT" apply --dry-run
  [ "$status" -eq 0 ]
  has "[dry-run] touch '$HOME/made it'"
  [ ! -e "$HOME/made it" ]
  run "$DOT" apply
  [ -e "$HOME/made it" ]
}

@test "steps run in DOT_ROOT with DOT_* variables set" {
  conf 'DOT_STEPS=(a)'
  step a 'step_a_apply() { echo "$PWD $DOT_ROOT $DOT_DRY_RUN $DOT_PRUNE" >"$HOME/log"; }'
  cd "$HOME"
  run "$DOT" apply --prune
  [ "$status" -eq 0 ]
  [ "$(cat "$HOME/log")" = "$DOT_ROOT $DOT_ROOT 0 1" ]
}

@test "dot_env runs in the main shell before each step" {
  conf 'DOT_STEPS=(a b)' 'dot_env() { DOT_TEST_N=$(( ${DOT_TEST_N:-0} + 1 )); export DOT_TEST_N; }'
  step a 'step_a_apply() { echo "a $DOT_TEST_N" >>"$HOME/log"; DOT_TEST_N=99; }'
  step b 'step_b_apply() { echo "b $DOT_TEST_N" >>"$HOME/log"; }'
  run "$DOT" apply
  [ "$status" -eq 0 ]
  [ "$(log)" = "a 1 b 2 " ]
}

@test "steps get stdin" {
  conf 'DOT_STEPS=(a)'
  step a 'step_a_apply() { read -r line; echo "$line" >"$HOME/log"; }'
  run bash -c "echo hi | '$DOT' apply"
  [ "$status" -eq 0 ]
  [ "$(cat "$HOME/log")" = hi ]
}

@test "DOT_ROOT defaults to the parent of dot/ through symlinks" {
  mkdir -p "$DOT_ROOT/dot"
  cp -R "$BATS_TEST_DIRNAME/../bin" "$BATS_TEST_DIRNAME/../lib" "$DOT_ROOT/dot/"
  conf 'DOT_STEPS=(a)'
  step a 'step_a_apply() { :; }' 'step_a_check() { echo "$DOT_ROOT" >"$HOME/log"; }'
  mkdir -p "$HOME/.local/bin"
  ln -s "$DOT_ROOT/dot/bin/dot" "$HOME/.local/bin/dot"
  root=$DOT_ROOT
  unset DOT_ROOT
  cd "$HOME"
  run "$HOME/.local/bin/dot" doctor
  [ "$status" -eq 0 ]
  [ "$(cat "$HOME/log")" = "$root" ]
}

# --- errexit ---

@test "errexit: a failing command stops the step, later steps, and exits 1" {
  conf 'DOT_STEPS=(a b)'
  step a 'step_a_apply() { echo before >>"$HOME/log"; false; echo after >>"$HOME/log"; }'
  step b 'step_b_apply() { echo b >>"$HOME/log"; }'
  run "$DOT" apply
  [ "$status" -eq 1 ]
  [ "$(log)" = "before " ]
  has "a: apply failed"
}

@test "errexit: applies inside helper functions and pipelines" {
  conf 'DOT_STEPS=(a)'
  step a 'inner() { false | cat; echo after >>"$HOME/log"; }' \
    'step_a_apply() { inner; echo after2 >>"$HOME/log"; }'
  run "$DOT" apply
  [ "$status" -eq 1 ]
  [ ! -e "$HOME/log" ]
}

@test "errexit: a failing dot::run stops the step" {
  conf 'DOT_STEPS=(a)'
  step a 'step_a_apply() { dot::run false; echo after >>"$HOME/log"; }'
  run "$DOT" apply
  [ "$status" -eq 1 ]
  [ ! -e "$HOME/log" ]
}

@test "errexit: a failing check function exits 1" {
  conf 'DOT_STEPS=(a)'
  step a 'step_a_apply() { :; }' 'step_a_check() { false; dot::check "never" true; }'
  run "$DOT" doctor
  [ "$status" -eq 1 ]
  lacks "never"
}

# --- 도움말과 목록 ---

@test "--help after a command prints usage and runs nothing" {
  abc_conf
  run "$DOT" apply --help
  [ "$status" -eq 0 ]
  has "usage: dot"
  [ ! -e "$HOME/log" ]
}

@test "list shows default and named steps without running them" {
  abc_conf
  step extra 'step_extra_desc() { echo "extra things"; }' \
    'step_extra_apply() { echo extra >>"$HOME/log"; }' 'step_extra_update() { :; }'
  run "$DOT" list
  [ "$status" -eq 0 ]
  printf '%s\n' "$output" | grep -Eq '^a +default +apply,doctor *$'
  printf '%s\n' "$output" | grep -Eq '^extra +named +apply,update +extra things$'
  [ ! -e "$HOME/log" ]
  run "$DOT" list a
  [ "$status" -eq 2 ]
  run "$DOT" list --dry-run
  [ "$status" -eq 2 ]
}

# --- 요약 ---

@test "summary reports success and dry-run" {
  abc_conf
  run "$DOT" apply
  has "✓ apply: 3 ok"
  run "$DOT" apply --dry-run
  has "dry-run: nothing changed"
}

@test "summary after a failed apply shows what is left and how to retry" {
  abc_conf
  step b 'step_b_apply() { false; }'
  run "$DOT" apply --prune --no-input
  [ "$status" -eq 1 ]
  has "✗ apply: 1 ok, 1 failed: b"
  has "not run: c"
  has "retry: dot apply b c --prune --no-input"
}

@test "summary after a failed doctor names every failed step" {
  abc_conf
  step a 'step_a_apply() { :; }' 'step_a_check() { dot::check x false; }'
  step c 'step_c_apply() { :; }' 'step_c_check() { dot::check x false; }'
  run "$DOT" doctor
  [ "$status" -eq 1 ]
  has "✗ doctor: 1 ok, 2 failed: a c"
  has "next: dot apply a c"
}

# --- 비대화형 실행 ---

# Runs a command in a pseudo-terminal.
in_tty() { script -q /dev/null "$@" </dev/null; }

interactive_conf() {
  conf 'DOT_STEPS=(a)' "$@"
  step a 'step_a_apply() {' \
    'if dot::interactive; then echo prompt; else echo no-prompt; fi' \
    'if [ -t 0 ]; then echo stdin-tty; else echo stdin-closed; fi' '}'
}

@test "dot::interactive is true in a terminal and false without one" {
  interactive_conf
  run in_tty "$DOT" apply
  has "stdin-tty"
  lacks "no-prompt"
  run "$DOT" apply </dev/null
  has "no-prompt"
}

@test "--no-input, DOT_NO_INPUT and dot.conf disable prompts in a terminal" {
  interactive_conf
  run in_tty "$DOT" apply --no-input
  has "no-prompt"
  has "stdin-closed"
  run in_tty env DOT_NO_INPUT=1 "$DOT" apply
  has "no-prompt"
  interactive_conf ': "${DOT_NO_INPUT:=1}"'
  run in_tty "$DOT" apply
  has "no-prompt"
  run in_tty env DOT_NO_INPUT=0 "$DOT" apply
  lacks "no-prompt"
}
