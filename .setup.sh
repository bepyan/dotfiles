#!/usr/bin/env bash
# 새 머신 부트스트랩: Xcode Command Line Tools를 설치하고 dotfiles를 받은 뒤 dot apply를 실행한다.
# 끝으로 my-agents를 설치한다. GitHub 로그인은 dot apply가 처리한다.

set -euo pipefail

DOTFILES_REPO="https://github.com/bepyan/dotfiles.git"
DOTFILES_DIR="$HOME/vscode/dotfiles"

if ! xcode-select -p &>/dev/null; then
    echo "---- Installing Xcode Command Line Tools"
    xcode-select --install
    until xcode-select -p &>/dev/null; do
        sleep 5
    done
fi

if [ -d "$DOTFILES_DIR" ]; then
    git -C "$DOTFILES_DIR" pull
else
    git clone "$DOTFILES_REPO" "$DOTFILES_DIR"
fi

"$DOTFILES_DIR/dot/bin/dot" apply

# dot apply가 잡은 PATH는 이 셸에 남지 않는다.
eval "$(/opt/homebrew/bin/brew shellenv)"

# 한 줄로 쓰면 gh api가 실패해도 빈 스크립트가 성공으로 끝나므로 나눠 받는다.
my_agents_setup=$(gh api repos/bepyan/my-agents/contents/scripts/setup.sh -H 'Accept: application/vnd.github.raw')
bash -c "$my_agents_setup"
