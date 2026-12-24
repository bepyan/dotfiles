# shellcheck shell=bash
# 언어 런타임과 CLI. Homebrew 밖에서 설치하는 것들이다.

# shellcheck disable=SC2016 # ~/.zshrc에 그대로 쓰는 줄이다
ZSHRC_LINE='source "$HOME/.config/zsh/init.zsh"'

step_toolchain_desc() { echo '언어 런타임과 CLI, GitHub 로그인'; }

step_toolchain_apply() {
  if ! grep -qF "$ZSHRC_LINE" "$HOME/.zshrc" 2>/dev/null; then
    dot::run bash -c 'printf "%s\n" "$1" >>"$HOME/.zshrc"' _ "$ZSHRC_LINE"
  fi

  if [ ! -d "$HOME/.nvm" ]; then
    dot::run bash -o pipefail -c 'curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.4/install.sh | bash'
  fi
  if ! toolchain__nvm 'nvm version 24 | grep -q "^v"'; then
    dot::run bash -c '. "$HOME/.nvm/nvm.sh" && nvm install 24'
  fi
  if ! toolchain__nvm 'nvm use 24 && command -v pnpm'; then
    dot::run bash -c '. "$HOME/.nvm/nvm.sh" && nvm use 24 && corepack enable pnpm'
  fi

  if [ ! -d "$HOME/.bun" ]; then
    dot::run bash -o pipefail -c 'curl -fsSL https://bun.com/install | bash'
  fi
  # nvm이 Node를 관리하므로 Vite+의 node-manager 질문을 건너뛴다.
  if [ ! -d "$HOME/.vite-plus" ]; then
    dot::run bash -o pipefail -c 'curl -fsSL https://vite.plus | VP_NODE_MANAGER=no bash'
  fi
  if [ ! -d "$HOME/.rustup" ]; then
    dot::run bash -o pipefail -c 'curl --proto "=https" --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y'
  fi
  if ! dot::has uv; then
    dot::run bash -o pipefail -c 'curl -LsSf https://astral.sh/uv/install.sh | sh'
    dot_env
  fi
  if ! toolchain__has_python; then
    dot::run uv python install 3.13
  fi
  if ! dot::has claude; then
    dot::run bash -o pipefail -c 'curl -fsSL https://claude.ai/install.sh | bash'
  fi
  if ! dot::has aside; then
    dot::run bash -o pipefail -c 'curl -fsSL https://releases.aside.com/install.sh | bash'
  fi

  if toolchain__gh_logged_in; then
    :
  elif [ "$DOT_DRY_RUN" = 1 ] || [ -t 0 ]; then
    dot::run gh auth login
  else
    dot::warn "TTY가 없어 GitHub 로그인을 건너뛴다. 터미널에서 gh auth login을 실행한다"
  fi
}

step_toolchain_check() {
  local cmd
  dot::check ".zshrc가 init.zsh를 source함" grep -qF "$ZSHRC_LINE" "$HOME/.zshrc"
  dot::check "nvm" test -s "$HOME/.nvm/nvm.sh"
  dot::check "Node 24 (nvm 기본값)" toolchain__nvm 'node -v | grep -q "^v24\."'
  dot::check "pnpm" toolchain__nvm 'command -v pnpm'
  for cmd in bun vp rustup cargo uv claude aside gh; do
    dot::check "$cmd" dot::has "$cmd"
  done
  dot::check "cargo가 rustup 것임" toolchain__cargo_from_rustup
  dot::check "Python 3.13 (uv)" toolchain__has_python
  dot::check --warn "GitHub 로그인" toolchain__gh_logged_in
}

# 아래 조회 함수는 읽기 전용이다.

# nvm은 셸 함수라 nvm.sh를 source해야 보인다. 대상이 없으면 1을 반환한다.
toolchain__nvm() {
  bash -c '[ -s "$HOME/.nvm/nvm.sh" ] && . "$HOME/.nvm/nvm.sh" >/dev/null 2>&1 && '"$1" >/dev/null 2>&1
}

toolchain__cargo_from_rustup() {
  [ "$(command -v cargo)" = "$HOME/.cargo/bin/cargo" ]
}

toolchain__has_python() {
  dot::has uv && uv python find --managed-python 3.13 >/dev/null 2>&1
}

toolchain__gh_logged_in() {
  dot::has gh && gh auth status >/dev/null 2>&1
}
