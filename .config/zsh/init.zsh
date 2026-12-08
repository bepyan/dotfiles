source $HOME/.config/zsh/style.zsh

## alias
alias pn=pnpm
alias cursor='cursor --classic'
alias rm=/opt/homebrew/opt/macos-trash/bin/trash

## PATH
export BUN_INSTALL="$HOME/.bun"
export PATH="$BUN_INSTALL/bin:$PATH"
export PATH="$HOME/.local/bin:$PATH"

## plugins
source /opt/homebrew/share/zsh-autosuggestions/zsh-autosuggestions.zsh
source /opt/homebrew/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
