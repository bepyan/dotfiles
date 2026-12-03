#!/usr/bin/env bash
# 새 머신 부트스트랩: Xcode Command Line Tools를 설치하고 dotfiles를 받은 뒤 dot apply를 실행한다.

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

exec "$DOTFILES_DIR/dot/bin/dot" apply
