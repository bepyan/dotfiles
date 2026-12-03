#!/usr/bin/env bats

load helper

worktree_conf() {
  conf 'DOT_STEPS=(a)'
  step a 'step_a_apply() { touch "$HOME/applied"; }' 'step_a_check() { :; }'
  echo 'gitdir: /repo/.git/worktrees/feature' >"$DOT_ROOT/.git"
}

@test "apply, update and dry-run are refused in a worktree" {
  worktree_conf
  run "$DOT" apply
  [ "$status" -eq 2 ]
  has "worktree"
  run "$DOT" apply --dry-run
  [ "$status" -eq 2 ]
  run "$DOT" update
  [ "$status" -eq 2 ]
  [ ! -e "$HOME/applied" ]
}

@test "doctor runs in a worktree" {
  worktree_conf
  run "$DOT" doctor
  [ "$status" -eq 0 ]
}

@test "DOT_ALLOW_WORKTREE=1 lifts the guard" {
  worktree_conf
  DOT_ALLOW_WORKTREE=1 run "$DOT" apply
  [ "$status" -eq 0 ]
  [ -e "$HOME/applied" ]
}

@test "a .git file that is not a worktree is allowed" {
  worktree_conf
  echo 'gitdir: ../.git/modules/dotfiles' >"$DOT_ROOT/.git"
  run "$DOT" apply
  [ "$status" -eq 0 ]
}
