##############################################################
##### Settings

# better cask upgrading (see `cu`)
tap "buo/cask-upgrade", trusted: { command: "cu" }

##############################################################
##### Unix/CLI tools

brew "bash"        # esp. when you run scripts macOS is still on 3.2
brew "bat"         # replace cat
brew "fd"          # replace find
brew "duti"        # default app for file
brew "jq"          # for phrasing JSON
brew "ripgrep"     # replace grep
brew "tree"        # for visualize directory
brew "macos-trash" # replace rm (keg-only)

brew "zsh"
brew "zsh-autosuggestions"      # → activated in .config/zsh/init.zsh
brew "zsh-syntax-highlighting"  # → activated in .config/zsh/init.zsh

##############################################################
##### Mac apps

brew "mas"
mas "RunCat Neo", id: 6757801838
mas "Gifox 2", id: 1461845568
mas "한글오피스 Viewer", id: 416746898

brew "mole"              # macOS cleaner app

cask "ghostty"
cask "hyperkey"
cask "google-chrome"
cask "aside"  # CLI는 steps/toolchain.sh
cask "thaw"
cask "notion-calendar"
cask "notion"
cask "obsidian"
cask "raycast"
cask "rectangle"
cask "scroll-reverser"
cask "shottr"

cask "font-pretendard"
cask "font-d2coding"
cask "font-source-code-pro"

##############################################################
##### development

brew "gh"
brew "git-lfs"
brew "git"
brew "go"
brew "docker"
brew "mkcert"

# rosie: agent skills 관리 CLI (.agents/skills 복원 — steps/agents.sh)
brew "rosieskills/rosie/rosie", trusted: true

mas "Xcode", id: 497799835

cask "android-platform-tools"
cask "android-studio"
cask "grok-build-app"  # Cursor. cursor CLI도 설치한다

# cask "claude-code"    # → installed in steps/toolchain.sh
cask "codex"
cask "hamed-elfayome/claude-usage/claude-usage-tracker", trusted: true

##############################################################
##### Helpful commands

# https://gist.github.com/ChristopherA/a579274536aab36ea9966f301ff14f3f

# track transitive dependencies
# brew deps --tree --installed asdf

# see steps/brew.sh for how this file is applied
