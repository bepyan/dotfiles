# shellcheck shell=bash
# Homebrew 패키지·앱·에디터 확장과 Xcode 초기 설정. 목록은 Brewfile, Brewfile.vscode, Brewfile.optional.

XCODE_DEVELOPER=/Applications/Xcode.app/Contents/Developer
# Brewfile.optional에서 이 머신이 고른 결과. 다시 고르려면 해당 줄을 지운다.
BREWFILE_LOCAL=local-Brewfile

step_brew_apply() {
  if ! dot::has brew; then
    if ! brew__admin "Homebrew 설치"; then return 0; fi
    # shellcheck disable=SC2016 # bash -c 안에서 펼친다. 0.11은 -o 뒤의 -c를 인식하지 못한다
    dot::run bash -o pipefail -c 'script=$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh) && NONINTERACTIVE=1 /bin/bash -c "$script"'
    dot_env
  fi

  dot::run brew analytics off
  dot::run brew bundle install --no-upgrade -v --file=Brewfile
  brew__choose_optional
  if [ -f "$BREWFILE_LOCAL" ]; then
    dot::run brew bundle install --no-upgrade -v --file="$BREWFILE_LOCAL"
  fi
  dot::run brew__cursor_extensions

  if [ "$DOT_PRUNE" = 1 ] && [ "$DOT_DRY_RUN" = 0 ] && [ -t 0 ]; then
    brew__prune
  else
    brew__report_cleanup
  fi

  brew__xcode
}

step_brew_update() {
  dot::run brew update
  dot::run brew upgrade
  dot::run brew cu --cleanup --yes
}

step_brew_check() {
  if ! dot::has brew; then
    dot::check "Homebrew 설치됨" false
    return 0
  fi
  dot::check "Brewfile 항목이 모두 설치됨" \
    env HOMEBREW_NO_AUTO_UPDATE=1 brew bundle check --no-upgrade --file=Brewfile
  if [ -f "$BREWFILE_LOCAL" ]; then
    dot::check "$BREWFILE_LOCAL 항목이 모두 설치됨" \
      env HOMEBREW_NO_AUTO_UPDATE=1 brew bundle check --no-upgrade --file="$BREWFILE_LOCAL"
  fi
  dot::check --warn "Brewfile에 없는 패키지 없음 (dot apply brew --prune으로 골라서 제거)" \
    brew__no_cleanup
}

# 관리자 권한을 확보한다. TTY도 캐시도 없으면 경고하고 1을 반환한다.
brew__admin() {
  if [ "$DOT_DRY_RUN" = 1 ] || sudo -n true 2>/dev/null; then return 0; fi
  if [ ! -t 0 ]; then
    dot::warn "TTY가 없어 관리자 권한이 필요한 $1을 건너뛴다"
    return 1
  fi
  dot::run sudo -v
}

# brew bundle은 PATH에서 code, codium, cursor 순으로 찾은 CLI에 확장을 설치한다.
# ~/.local/bin/cursor(Cursor Agent 중계 스크립트)는 brew 안에서 Cursor를 찾지 못하므로 Homebrew bin을 앞에 둔다.
brew__cursor_extensions() {
  PATH="$(brew --prefix)/bin:$PATH" brew bundle install --no-upgrade -v --file=Brewfile.vscode
}

# Brewfile.optional을 빈 줄로 나눈 묶음 단위로 고른다. 묶음의 첫 주석 줄이 제목이다.
# local-Brewfile에 아직 없는 줄이 있는 묶음만 고른다. DOT_BREW_OPTIONAL(쉼표로 구분한 제목, 빈 값은 모두 거절)이 있으면 묻지 않는다.
brew__choose_optional() {
  local line title='' entries='' chosen i prefix verdict
  local all='' titles=() groups=()
  while IFS= read -r line <&3; do
    case $line in
      '')
        brew__add_group
        title='' entries=''
        ;;
      '#'*) if [ -z "$title" ]; then title=${line#\# }; fi ;;
      *) entries="$entries$line"$'\n' ;;
    esac
  done 3<Brewfile.optional
  brew__add_group
  if [ ${#titles[@]} -eq 0 ]; then return 0; fi

  if [ -n "${DOT_BREW_OPTIONAL+x}" ]; then
    chosen=$(printf '%s\n' "$DOT_BREW_OPTIONAL" | tr ',' '\n' | sed 's/^ *//; s/ *$//; /^$/d')
    while IFS= read -r line; do
      if [ -n "$line" ] && ! grep -qxF -e "$line" <<<"$all"; then
        dot::warn "DOT_BREW_OPTIONAL: Brewfile.optional에 없는 묶음: $line"
        return 1
      fi
    done <<<"$chosen"
  elif [ "$DOT_DRY_RUN" = 1 ] || [ ! -t 0 ]; then
    dot::warn "고르지 않은 선택 패키지: $(brew__join "${titles[@]}") (터미널에서 dot apply brew로 고르거나 DOT_BREW_OPTIONAL로 넘긴다)"
    return 0
  else
    for i in "${!titles[@]}"; do
      dot::info "${titles[$i]}"
      printf '%s' "${groups[$i]}" | sed 's/^/      /'
    done
    chosen=$(gum choose --no-limit --header "설치할 선택 패키지 (x: 선택, enter: 확정)" "${titles[@]}")
  fi

  for i in "${!titles[@]}"; do
    prefix='# ' verdict=거절
    if grep -qxF -e "${titles[$i]}" <<<"$chosen"; then prefix='' verdict=설치; fi
    if [ "$DOT_DRY_RUN" = 1 ]; then
      dot::info "[dry-run] $verdict: ${titles[$i]}"
    else
      brew__record_group "${groups[$i]}" "$prefix"
    fi
  done
}

brew__join() {
  local IFS=,
  printf '%s' "$*"
}

# brew__choose_optional의 title, entries를 읽어 아직 고르지 않은 묶음이면 titles, groups에 넣는다.
brew__add_group() {
  local line
  all="$all$title"$'\n'
  while IFS= read -r line; do
    if [ -n "$line" ] && ! grep -qxF -e "$line" -e "# $line" "$BREWFILE_LOCAL" 2>/dev/null; then
      titles+=("$title")
      groups+=("$entries")
      return 0
    fi
  done <<<"$entries"
}

# 묶음의 기록을 바꾼다. 거절한 줄은 주석으로 남겨 다시 묻지 않는다.
brew__record_group() {
  local entries=$1 prefix=$2
  if [ -f "$BREWFILE_LOCAL" ]; then
    { printf '%s' "$entries" | sed 's/^/# /'; printf '%s' "$entries"; } >"$BREWFILE_LOCAL.tmp"
    grep -vxF -f "$BREWFILE_LOCAL.tmp" "$BREWFILE_LOCAL" >"$BREWFILE_LOCAL.new" || true
    mv "$BREWFILE_LOCAL.new" "$BREWFILE_LOCAL"
    rm "$BREWFILE_LOCAL.tmp"
  fi
  printf '%s' "$entries" | sed "s/^/$prefix/" >>"$BREWFILE_LOCAL"
}

brew__prune() {
  local out line name candidates chosen
  local taps='' packages='' choices='' keep='' keep_taps=''
  if out=$(brew__no_cleanup 2>&1); then return 0; fi
  if ! grep -q '^Would ' <<<"$out"; then
    printf '%s\n' "$out" | sed 's/^/    /'
    dot::warn "cleanup 대상을 조회하지 못했다"
    return 1
  fi

  candidates=$(brew__candidates "$out")
  while IFS= read -r line; do
    case $line in
      '') ;;
      'tap '*) taps="$taps$line"$'\n' ;;
      *) packages="$packages$line"$'\n' ;;
    esac
  done <<<"$candidates"

  choices=$packages
  while IFS= read -r line; do
    name=$(cut -d'"' -f2 <<<"$line")
    if [ -n "$line" ] && ! grep -qF -e "\"$name/" <<<"$packages"; then choices="$choices$line"$'\n'; fi
  done <<<"$taps"

  if [ -n "$choices" ]; then
    if ! chosen=$(printf '%s' "$choices" | gum choose --no-limit --height 20 \
      --header "제거할 항목 (x: 선택, enter: 확정, esc: 취소). 고르지 않으면 ${BREWFILE_LOCAL}에 남긴다"); then
      dot::info "제거를 취소했다"
      return 0
    fi
    while IFS= read -r line; do
      if [ -n "$line" ] && ! grep -qxF -e "$line" <<<"$chosen"; then keep="$keep$line"$'\n'; fi
    done <<<"$choices"
    while IFS= read -r line; do
      name=$(cut -d'"' -f2 <<<"$line")
      if [ -n "$line" ] && grep -qF -e "\"$name/" <<<"$keep"; then keep_taps="$keep_taps$line"$'\n'; fi
    done <<<"$taps"
    keep=$keep_taps$keep
  fi

  if out=$(brew__no_cleanup "$keep" 2>&1); then
    printf '%s' "$keep" >>"$BREWFILE_LOCAL"
    return 0
  fi
  if ! grep -q '^Would ' <<<"$out"; then
    printf '%s\n' "$out" | sed 's/^/    /'
    dot::warn "cleanup 대상을 조회하지 못했다"
    return 1
  fi
  brew__removals "$out" | sed 's/^/    /'
  if ! gum confirm --default=false "위 항목을 제거할까?"; then
    dot::info "제거를 취소했다"
    return 0
  fi
  printf '%s' "$keep" >>"$BREWFILE_LOCAL"
  brew__cat | dot::run brew bundle cleanup --force --formula --cask --tap --mas --file=-
}

# 아래 조회 함수는 읽기 전용이다.

# cleanup은 Brewfile 하나만 받으므로 이 머신이 쓰는 목록을 합친다. Brewfile.vscode는 넣지 않는다.
brew__cat() {
  cat Brewfile
  if [ -f "$BREWFILE_LOCAL" ]; then cat "$BREWFILE_LOCAL"; fi
}

# 종류를 제한하지 않으면 cleanup이 에디터 확장이나 npm 패키지까지 대상으로 삼는다.
brew__no_cleanup() {
  { brew__cat; printf '%s' "${1:-}"; } |
    HOMEBREW_NO_AUTO_UPDATE=1 brew bundle cleanup --formula --cask --tap --mas --file=-
}

brew__removals() {
  awk '/^Would |^Run / { show = /^Would (uninstall|untap)/ } show' <<<"$1"
}

# cleanup 출력에는 의존성이 섞여 있다. dump는 직접 설치한 것만 출력하므로 둘의 교집합을 쓴다.
brew__candidates() {
  local dump
  dump=$(HOMEBREW_NO_AUTO_UPDATE=1 brew bundle dump --formula --cask --tap --mas --no-describe --no-restart --file=-) || return 1
  awk '
    !dumping && /^=== dump$/ { dumping = 1; next }
    !dumping && /^(Would|Run) / {
      kind = ""
      if (/^Would uninstall formulae:/) kind = "brew"
      if (/^Would uninstall casks:/) kind = "cask"
      if (/^Would untap:/) kind = "tap"
      if (/^Would uninstall Mac App Store apps:/) kind = "mas"
      if (/^Would untrust formulae:/) kind = "trust brew"
      if (/^Would untrust casks:/) kind = "trust cask"
      next
    }
    !dumping {
      if (kind == "mas") { sub(/\)$/, ""); sub(/.*\(/, "") }
      if (kind != "") target[kind, $0] = 1
      next
    }
    {
      split($0, quoted, "\"")
      key = name = base = quoted[2]
      sub(/.*\//, "", base)
      if ($1 == "tap") remote[name] = tolower(quoted[4])
      if ($1 == "cask") key = base
      if ($1 == "mas") { key = $0; sub(/.*id: /, "", key) }
      if (!(($1, key) in target)) next
      # URL로 추가한 tap의 패키지는 dump에 trusted가 빠진다. 이미 신뢰한 것만 이어 간다.
      tap = substr(name, 1, length(name) - length(base) - 1)
      if (!/trusted:/ && remote[tap] != "" && (("trust " $1), remote[tap] "/" base) in target) $0 = $0 ", trusted: true"
      print
    }
  ' <<<"$1"$'\n=== dump\n'"$dump"
}

# 제거 대상이 있어도, 조회가 실패해도 종료 코드는 1이다. 보고만 하고 실패시키지 않는다.
brew__report_cleanup() {
  local out
  if ! dot::has brew; then return 0; fi
  if out=$(brew__no_cleanup 2>&1); then return 0; fi
  if grep -q '^Would ' <<<"$out"; then
    brew__removals "$out" | sed 's/^/    /'
    dot::warn "Brewfile에 없는 항목이 있다. 터미널에서 dot apply brew --prune으로 골라서 제거한다"
  else
    printf '%s\n' "$out" | sed 's/^/    /'
    dot::warn "cleanup 대상을 조회하지 못했다"
  fi
}

brew__xcode_selected() { [ "$(xcode-select -p 2>/dev/null)" = "$XCODE_DEVELOPER" ]; }
brew__xcode_launched() { xcodebuild -checkFirstLaunchStatus >/dev/null 2>&1; }
brew__ios_runtime() { xcrun simctl list runtimes 2>/dev/null | grep -q '^iOS '; }

brew__xcode() {
  if [ ! -d /Applications/Xcode.app ]; then
    dot::info "Xcode.app 없음. App Store 로그인 후 다시 실행한다"
    return 0
  fi
  if ! brew__xcode_selected || ! brew__xcode_launched; then
    if ! brew__admin "Xcode 초기 설정"; then return 0; fi
    if ! brew__xcode_selected; then dot::run sudo xcode-select -s "$XCODE_DEVELOPER"; fi
    dot::run sudo xcodebuild -license accept
    dot::run sudo xcodebuild -runFirstLaunch
  fi
  if ! brew__ios_runtime; then
    dot::run xcodebuild -downloadPlatform iOS
  fi
}
