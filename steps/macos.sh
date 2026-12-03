# shellcheck shell=bash
# macOS 시스템 설정. DOT_STEPS에 없으므로 `dot apply macos`로만 실행한다.
#
# macOS Setup Script
#
# Sources:
# - https://macos-defaults.com
# - https://github.com/mathiasbynens/dotfiles
# - https://github.com/driesvints/dotfiles
# - https://grishy.dev/en/posts/macOS-setup-2025
#

step_macos_apply() {
  if [ "$DOT_DRY_RUN" = 1 ]; then
    dot::info "dry-run: macos step은 계획을 출력하지 않는다. 바뀌는 내용은 steps/macos.sh에 있다"
    return 0
  fi

  YELLOW='\033[1;33m' # switching section
  GRAY='\033[1;30m'   # info
  PURPLE='\033[1;35m' # making change
  NC='\033[0m'        # No Color

  log() { echo -e "${GRAY}---- $1${NC}"; }

  echo -e "\n${YELLOW}---- MacOS related changes${NC}"

  OS_VERSION=$(sw_vers -productVersion)
  log "Detected macOS version: $OS_VERSION"

  log "Close System Settings"
  osascript -e 'tell application "System Settings" to quit'

  log "Request administrator password"
  # TTY가 없으면 캐시된 권한만 쓰고, 없으면 관리자 권한이 필요한 항목을 건너뛴다.
  local admin=1 auth_flags=(-v)
  if [ ! -t 0 ]; then auth_flags=(-n -v); fi
  if sudo "${auth_flags[@]}" 2>/dev/null; then
    # Keep-alive: update existing `sudo` time stamp until `macos` has finished
    while true; do
      sudo -n true
      sleep 60
      kill -0 "$$" || exit
    done 2>/dev/null &
  else
    admin=0
    dot::warn "관리자 권한이 없어 로그인 화면 24시간제와 전원 설정을 건너뛴다"
  fi

  ###############################################################################
  # Finder                                                                      #
  ###############################################################################

  echo -e "${PURPLE}---- Configuring Finder settings...${NC}"

  log "Quit Finder via ⌘Q"
  defaults write com.apple.finder QuitMenuItem -bool true

  log "Show all filename extensions"
  defaults write NSGlobalDomain AppleShowAllExtensions -bool true
  log "Show hidden files"
  defaults write com.apple.finder AppleShowAllFiles -bool true
  log "Show status bar"
  defaults write com.apple.finder ShowStatusBar -bool true
  log "Show path bar"
  defaults write com.apple.finder ShowPathbar -bool true
  log "POSIX path in Finder title"
  defaults write com.apple.finder _FXShowPosixPathInTitle -bool true

  log "Keep folders on top"
  defaults write com.apple.finder _FXSortFoldersFirstOnDesktop -bool true
  defaults write com.apple.finder _FXSortFoldersFirst -bool true
  log "Preferred view: List"
  defaults write com.apple.finder FXPreferredViewStyle -string Nlsv
  log "Search current folder by default"
  defaults write com.apple.finder FXDefaultSearchScope -string "SCcf"

  log "Disable Finder animations"
  defaults write com.apple.finder DisableAllAnimations -bool true

  log "Spring-loading for directories"
  defaults write NSGlobalDomain com.apple.springing.enabled -bool true
  log "Spring-loading delay: 0"
  defaults write NSGlobalDomain com.apple.springing.delay -float 0

  log "No .DS_Store on network/USB volumes"
  defaults write com.apple.desktopservices DSDontWriteNetworkStores -bool true
  defaults write com.apple.desktopservices DSDontWriteUSBStores -bool true

  ###############################################################################
  # Dock
  ###############################################################################

  echo -e "${PURPLE}---- Configuring Dock settings...${NC}"

  log "Dock autohide delay: 0"
  defaults write com.apple.dock autohide-delay -float 0
  log "Dock autohide animation: 0"
  defaults write com.apple.dock autohide-time-modifier -float 0
  log "Autohide Dock"
  defaults write com.apple.dock autohide -bool true

  ###############################################################################
  # Date & Time
  ###############################################################################

  echo -e "${PURPLE}---- Configuring Date & Time settings...${NC}"

  log "24-hour time (user)"
  defaults write NSGlobalDomain AppleICUForce24HourTime -bool true
  log "24-hour time (login screen / FileVault)"
  if [ "$admin" = 1 ]; then
    sudo defaults write /Library/Preferences/.GlobalPreferences AppleICUForce24HourTime -bool true
  fi

  ###############################################################################
  # Trackpad
  ###############################################################################

  echo -e "${PURPLE}---- Configuring Trackpad settings...${NC}"

  log "Three-finger drag"
  defaults write com.apple.AppleMultitouchTrackpad TrackpadThreeFingerDrag -bool true

  ###############################################################################
  # Keyboard
  ###############################################################################

  echo -e "${PURPLE}---- Configuring Keyboard settings...${NC}"

  log "Caps Lock → No Action"
  defaults -currentHost write -g com.apple.keyboard.modifiermapping.0-0-0 -array \
    '<dict><key>HIDKeyboardModifierMappingSrc</key><integer>30064771129</integer><key>HIDKeyboardModifierMappingDst</key><integer>30064771072</integer></dict>'

  log "Hangul ₩ → backtick (⌥₩ still types ₩)"
  mkdir -p "$HOME/Library/KeyBindings"
  cat <<'EOF' > "$HOME/Library/KeyBindings/DefaultKeyBinding.dict"
{
  "₩" = ("insertText:", "`");
  "~₩" = ("insertText:", "₩");
}
EOF

  log "Spotlight ⌘Space off"
  defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add 64 \
    '<dict><key>enabled</key><false/><key>value</key><dict><key>parameters</key><array><integer>65535</integer><integer>49</integer><integer>1048576</integer></array><key>type</key><string>standard</string></dict></dict>'
  log "Finder search ⌘⌥Space off"
  defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add 65 \
    '<dict><key>enabled</key><false/><key>value</key><dict><key>parameters</key><array><integer>65535</integer><integer>49</integer><integer>1572864</integer></array><key>type</key><string>standard</string></dict></dict>'
  log "Previous input source → ⌘Space"
  defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add 60 \
    '<dict><key>enabled</key><true/><key>value</key><dict><key>parameters</key><array><integer>32</integer><integer>49</integer><integer>1048576</integer></array><key>type</key><string>standard</string></dict></dict>'
  log "Reload keyboard shortcuts"
  /System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u

  ###############################################################################
  # Power
  ###############################################################################

  echo -e "${PURPLE}---- Configuring Power settings...${NC}"

  log "No system sleep on AC (display may still sleep)"
  if [ "$admin" = 1 ]; then
    sudo pmset -c sleep 0
  fi

  ###############################################################################
  # Activity Monitor
  ###############################################################################

  echo -e "${PURPLE}---- Configuring Activity Monitor settings...${NC}"

  log "Show all processes"
  defaults write com.apple.ActivityMonitor ShowCategory -int 0
  log "Sort by CPU usage"
  defaults write com.apple.ActivityMonitor SortColumn -string "CPUUsage"
  defaults write com.apple.ActivityMonitor SortDirection -int 0
  log "Update every 2 seconds"
  defaults write com.apple.ActivityMonitor UpdatePeriod -int 2

  ###############################################################################
  # Default apps
  ###############################################################################

  echo -e "${PURPLE}---- Configuring default apps...${NC}"

  # extension → app path (add entries here)
  DEFAULT_APP="/Applications/Cursor.app"
  DEFAULT_EXTENSIONS=(json jsonc)
  DEFAULT_UTIS=(public.json)

  if [ -d "$DEFAULT_APP" ] && command -v duti &>/dev/null; then
    bundle_id=$(defaults read "$DEFAULT_APP/Contents/Info" CFBundleIdentifier 2>/dev/null || true)
    if [ -n "$bundle_id" ]; then
      log "Default app: $DEFAULT_APP"
      /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f -R "$DEFAULT_APP"
      for ext in "${DEFAULT_EXTENSIONS[@]}"; do
        duti -s "$bundle_id" ".$ext" all || true
        log "  .$ext"
      done
      for uti in "${DEFAULT_UTIS[@]}"; do
        duti -s "$bundle_id" "$uti" all || true
        log "  $uti"
      done
    else
      log "Skip default apps (could not read bundle ID from $DEFAULT_APP)"
    fi
  else
    log "Skip default apps ($DEFAULT_APP or duti missing)"
  fi

  ###############################################################################
  # PRIVACY & SECURITY
  ###############################################################################

  echo -e "${PURPLE}---- Configuring Privacy & Security settings...${NC}"

  log "Disable Spotlight web search"
  defaults write com.apple.lookup.shared LookupSuggestionsDisabled -bool true
  log "Disable crash reporter dialog"
  defaults write com.apple.CrashReporter DialogType -string "none"

  ###############################################################################

  echo -e "\n${GRAY}---- macOS related changes done. Note that some of these changes require a logout/restart to take effect.${NC}\n"
}
