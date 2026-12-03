step_hello_apply() {
  if [ ! -d "$HOME/.cache/dot-example" ]; then
    dot::run mkdir -p "$HOME/.cache/dot-example"
  fi
}

step_hello_check() {
  dot::check "cache directory exists" test -d "$HOME/.cache/dot-example"
}
