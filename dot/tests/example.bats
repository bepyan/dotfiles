#!/usr/bin/env bats

load helper

@test "example config applies cleanly and passes doctor" {
  export DOT_ROOT
  DOT_ROOT=$(cd -P "$BATS_TEST_DIRNAME/../example" && pwd -P)
  run "$DOT" apply
  [ "$status" -eq 0 ]
  [ "$(cat "$HOME/.config/dot-example/hello.txt")" = "hello from dot" ]
  run "$DOT" doctor
  [ "$status" -eq 0 ]
  run "$DOT" apply
  [ "$status" -eq 0 ]
  has "1/1 links already in place"
}
