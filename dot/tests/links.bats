#!/usr/bin/env bats

load helper

# --- 상태별 동작: apply ---

@test "MISSING: creates parent directories and links" {
  link_conf
  src a
  manifest 'a -> ~/x/y/a'
  run "$DOT" apply
  [ "$status" -eq 0 ]
  [ "$(readlink "$HOME/x/y/a")" = "$DOT_ROOT/a" ]
}

@test "OK: leaves a correct link untouched" {
  link_conf
  src a
  manifest 'a -> ~/a'
  ln -s "$DOT_ROOT/a" "$HOME/a"
  before=$(snapshot)
  run "$DOT" apply
  [ "$status" -eq 0 ]
  [ "$(snapshot)" = "$before" ]
  has "1/1 links already in place"
}

@test "WRONG: replaces a link that points elsewhere" {
  link_conf
  src a
  manifest 'a -> ~/a'
  ln -s /nowhere "$HOME/a"
  run "$DOT" apply
  [ "$status" -eq 0 ]
  [ "$(readlink "$HOME/a")" = "$DOT_ROOT/a" ]
  has "was /nowhere"
}

@test "CONFLICT: backs up a real file and links" {
  link_conf
  src a
  manifest 'a -> ~/x/a'
  mkdir -p "$HOME/x"
  echo mine >"$HOME/x/a"
  run "$DOT" apply
  [ "$status" -eq 0 ]
  [ "$(readlink "$HOME/x/a")" = "$DOT_ROOT/a" ]
  backup=$(echo "$HOME"/.local/state/dot/backup/*/x/a)
  [ "$(cat "$backup")" = mine ]
}

@test "CONFLICT: backs up a real directory and honors XDG_STATE_HOME" {
  link_conf
  src d/f
  manifest 'd -> ~/d'
  mkdir -p "$HOME/d"
  echo mine >"$HOME/d/old"
  XDG_STATE_HOME=$T/state run "$DOT" apply
  [ "$status" -eq 0 ]
  [ "$(readlink "$HOME/d")" = "$DOT_ROOT/d" ]
  [ "$(cat "$T"/state/dot/backup/*/d/old)" = mine ]
}

@test "NO_SOURCE: fails the step but still processes other entries" {
  link_conf
  src b
  manifest 'missing -> ~/a' 'b -> ~/b'
  run "$DOT" apply
  [ "$status" -eq 1 ]
  has "source not found: missing"
  [ ! -e "$HOME/a" ]
  [ ! -L "$HOME/a" ]
  [ "$(readlink "$HOME/b")" = "$DOT_ROOT/b" ]
}

@test "TARGET whose parent resolves inside DOT_ROOT is skipped and fails" {
  link_conf
  src .agents/x b
  manifest '.agents -> ~/.agents' 'b -> ~/.agents/b'
  run "$DOT" apply
  [ "$status" -eq 1 ]
  has "resolves inside"
  [ ! -e "$DOT_ROOT/.agents/b" ]
  [ ! -L "$DOT_ROOT/.agents/b" ]
}

@test "home-relative SOURCE makes a two-level link" {
  link_conf
  src .agents/AGENTS.md
  manifest '.agents -> ~/.agents' '~/.agents/AGENTS.md -> ~/.claude/CLAUDE.md'
  run "$DOT" apply
  [ "$status" -eq 0 ]
  [ "$(readlink "$HOME/.claude/CLAUDE.md")" = "$HOME/.agents/AGENTS.md" ]
  [ "$(cat "$HOME/.claude/CLAUDE.md")" = .agents/AGENTS.md ]
}

# --- 재실행, dry-run ---

@test "second apply changes nothing" {
  link_conf
  src a b/c
  manifest 'a -> ~/a' 'b -> ~/.config/b'
  echo mine >"$HOME/a"
  run "$DOT" apply
  [ "$status" -eq 0 ]
  before=$(snapshot)
  run "$DOT" apply
  [ "$status" -eq 0 ]
  [ "$(snapshot)" = "$before" ]
  has "2/2 links already in place"
}

@test "--dry-run changes nothing in any state" {
  link_conf
  src a b c
  manifest 'a -> ~/x/a' 'b -> ~/b' 'c -> ~/c'
  ln -s /nowhere "$HOME/b"
  echo mine >"$HOME/c"
  ln -s "$DOT_ROOT/old" "$HOME/old"
  before=$(snapshot)
  run "$DOT" apply --dry-run --prune
  [ "$status" -eq 0 ]
  [ "$(snapshot)" = "$before" ]
  has "[dry-run] + ~/x/a"
  has "[dry-run] ~ ~/b"
  has "[dry-run] ! ~/c"
  has "[dry-run] - ~/old"
}

# --- 파싱 ---

@test "paths with spaces" {
  link_conf
  src 'my dir/set tings.json'
  manifest 'my dir/set tings.json -> ~/Library/Application Support/App/set tings.json'
  run "$DOT" apply
  [ "$status" -eq 0 ]
  [ "$(readlink "$HOME/Library/Application Support/App/set tings.json")" = "$DOT_ROOT/my dir/set tings.json" ]
}

@test "last line without a trailing newline" {
  link_conf
  src a b
  printf '# c\na -> ~/a\nb -> ~/b' >"$DOT_ROOT/links.conf"
  run "$DOT" apply
  [ "$status" -eq 0 ]
  [ -L "$HOME/a" ]
  [ -L "$HOME/b" ]
}

@test "syntax error changes nothing and fails" {
  link_conf
  src a
  for bad in 'a ~/b' 'a -> ~/b/' 'a -> /abs' '/abs -> ~/b' 'a -> ~/b -> ~/c'; do
    manifest 'a -> ~/a' "$bad"
    run "$DOT" apply
    [ "$status" -eq 1 ]
    has "nothing changed"
    [ ! -L "$HOME/a" ]
  done
}

@test "duplicate TARGET is a syntax error" {
  link_conf
  src a b
  manifest 'a -> ~/a' 'b -> ~/a'
  run "$DOT" apply
  [ "$status" -eq 1 ]
  has "duplicate TARGET"
  [ ! -L "$HOME/a" ]
}

# --- 백업 ---

@test "two files with the same name are backed up side by side" {
  link_conf
  src s.json
  manifest 's.json -> ~/a/settings.json' 's.json -> ~/b/settings.json'
  mkdir -p "$HOME/a" "$HOME/b"
  echo A >"$HOME/a/settings.json"
  echo B >"$HOME/b/settings.json"
  run "$DOT" apply
  [ "$status" -eq 0 ]
  dirs=("$HOME"/.local/state/dot/backup/*)
  [ "${#dirs[@]}" -eq 1 ]
  [ "$(cat "${dirs[0]}/a/settings.json")" = A ]
  [ "$(cat "${dirs[0]}/b/settings.json")" = B ]
}

# --- 고아 ---

orphan_fixture() {
  link_conf
  src a
  manifest 'a -> ~/x/a'
  mkdir -p "$HOME/x" "$HOME/y"
  ln -s "$DOT_ROOT/a" "$HOME/x/a"
  ln -s "$DOT_ROOT/gone" "$HOME/x/old"   # points into DOT_ROOT
  ln -s "$HOME/x/a/sub" "$HOME/x/chain"  # points below a manifest target
  ln -s /elsewhere "$HOME/x/keep"        # unrelated
  ln -s "$DOT_ROOT/gone" "$HOME/y/other" # directory without targets
}

@test "orphans are reported but kept without --prune" {
  orphan_fixture
  run "$DOT" apply
  [ "$status" -eq 0 ]
  has "orphan link: ~/x/old"
  has "orphan link: ~/x/chain"
  lacks "keep"
  lacks "other"
  [ -L "$HOME/x/old" ]
  [ -L "$HOME/x/chain" ]
}

@test "--prune removes only orphans" {
  orphan_fixture
  run "$DOT" apply --prune
  [ "$status" -eq 0 ]
  [ ! -L "$HOME/x/old" ]
  [ ! -L "$HOME/x/chain" ]
  [ -L "$HOME/x/a" ]
  [ -L "$HOME/x/keep" ]
  [ -L "$HOME/y/other" ]
}

@test "doctor warns about orphans without failing" {
  orphan_fixture
  run "$DOT" doctor
  [ "$status" -eq 0 ]
  has "orphan link: ~/x/old"
}

# --- 상태별 동작: check ---

@test "check: OK passes" {
  link_conf
  src a
  manifest 'a -> ~/a'
  ln -s "$DOT_ROOT/a" "$HOME/a"
  run "$DOT" doctor
  [ "$status" -eq 0 ]
  has "✓ links.conf: 1 links"
}

@test "check: every non-OK state fails" {
  link_conf
  src a b c
  mkdir -p "$DOT_ROOT/in"
  manifest 'missing -> ~/n' 'a -> ~/a' 'b -> ~/b' 'c -> ~/c' 'in -> ~/in' 'a -> ~/in/a'
  ln -s /nowhere "$HOME/b"
  echo mine >"$HOME/c"
  ln -s "$DOT_ROOT/in" "$HOME/in"
  before=$(snapshot)
  run "$DOT" doctor
  [ "$status" -eq 1 ]
  has "✗ ~/n: source not found"
  has "✗ ~/a: missing"
  has "✗ ~/b: points to /nowhere"
  has "✗ ~/c: not a symlink"
  has "✗ ~/in/a: parent directory resolves inside"
  [ "$(snapshot)" = "$before" ]
}

@test "check: a correct link whose target is missing fails" {
  link_conf
  manifest '~/.agents/AGENTS.md -> ~/.claude/CLAUDE.md'
  mkdir -p "$HOME/.claude"
  ln -s "$HOME/.agents/AGENTS.md" "$HOME/.claude/CLAUDE.md"
  run "$DOT" doctor
  [ "$status" -eq 1 ]
  has "✗ ~/.claude/CLAUDE.md: dangling link"
}

@test "check: invalid manifest fails" {
  link_conf
  manifest 'nonsense'
  run "$DOT" doctor
  [ "$status" -eq 1 ]
  has "invalid manifest"
}

@test "--prune leaves links inside DOT_ROOT alone" {
  link_conf
  src in/x
  ln -s "$DOT_ROOT/in/x" "$DOT_ROOT/in/keep"
  manifest 'in -> ~/in' 'in/x -> ~/in/a'
  run "$DOT" apply --prune
  [ "$status" -eq 1 ]
  [ -L "$DOT_ROOT/in/keep" ]
  lacks "orphan"
}
