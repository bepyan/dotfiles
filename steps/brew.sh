# shellcheck shell=bash
# Homebrew 패키지·앱·에디터 확장과 Xcode 초기 설정. 목록은 Brewfile, Brewfile.vscode.

XCODE_DEVELOPER=/Applications/Xcode.app/Contents/Developer
# 이 머신의 선택. `# + 항목`은 설치, `# 항목`은 거절이고 지우면 다시 묻는다. 주석이 아닌 줄은 이 머신에만 두는 패키지다.
BREWFILE_LOCAL=local-Brewfile

step_brew_desc() { echo 'Homebrew 패키지, 앱, 에디터 확장, Xcode 초기 설정 (Brewfile)'; }

step_brew_apply() {
  if ! dot::has brew; then
    if ! brew__admin "Homebrew 설치"; then return 0; fi
    # shellcheck disable=SC2016 # bash -c 안에서 펼친다. 0.11은 -o 뒤의 -c를 인식하지 못한다
    dot::run bash -o pipefail -c 'script=$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh) && NONINTERACTIVE=1 /bin/bash -c "$script"'
    dot_env
  fi

  dot::run brew analytics off
  # 선택 화면에 필요한 gum이 필수 구역에 있다.
  dot::run brew__install brew__required
  brew__choose_optional
  dot::run brew__install brew__list
  if brew__list | grep -xF 'cask "grok-build-app"' >/dev/null; then
    dot::run brew__cursor_extensions
  fi

  if [ "$DOT_PRUNE" = 1 ] && [ "$DOT_DRY_RUN" = 0 ] && dot::interactive; then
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
  dot::check "필수 항목과 이 머신이 고른 항목이 모두 설치됨" brew__installed
  dot::check --warn "고르지 않은 선택 패키지 없음 (dot apply brew로 고름)" brew__all_decided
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

brew__install() {
  "$1" | brew bundle install --no-upgrade -v --file=-
}

# brew bundle은 PATH에서 code, codium, cursor 순으로 찾은 CLI에 확장을 설치한다.
# ~/.local/bin/cursor(Cursor Agent 중계 스크립트)는 brew 안에서 Cursor를 찾지 못하므로 Homebrew bin을 앞에 둔다.
brew__cursor_extensions() {
  PATH="$(brew --prefix)/bin:$PATH" brew bundle install --no-upgrade -v --file=Brewfile.vscode
}

# gum은 목록이 터미널보다 길면 헤더와 앞쪽 항목을 잘라낸다.
brew__pick() {
  local rows height=25
  rows=$(stty size </dev/tty 2>/dev/null | cut -d' ' -f1) || rows=''
  if [ "${rows:-0}" -gt 0 ] && [ "$height" -gt $((rows - 7)) ]; then height=$((rows - 7)); fi
  if [ "$height" -lt 3 ]; then height=3; fi
  gum choose --no-limit --height "$height" "$@"
}

# DOT_BREW_OPTIONAL(쉼표로 구분한 패키지 이름, 빈 값은 모두 거절)이 있으면 묻지 않는다.
brew__choose_optional() {
  local default entry note label name i installed prefix verdict rc=0
  local accepted=() rejected=() keys=()
  local entries=() labels=() names=() preselected='' chosen=''
  while IFS=$'\t' read -r default entry note; do
    name=$(cut -d'"' -f2 <<<"$entry")
    # gum --selected가 쉼표로 항목을 나누므로 라벨에서 쉼표를 뺀다.
    label=$(tr -d ',' <<<"${entry%% *} $name${note:+  ($note)}")
    entries+=("$entry") names+=("$name") labels+=("$label")
    if [ "$default" = 1 ]; then preselected="$preselected$label,"; fi
  done < <(brew__undecided)
  if [ ${#entries[@]} -eq 0 ]; then return 0; fi

  keys=("${names[@]}")
  if [ -n "${DOT_BREW_OPTIONAL+x}" ]; then
    chosen=$(printf '%s\n' "$DOT_BREW_OPTIONAL" | tr ',' '\n' | sed 's/^ *//; s/ *$//; /^$/d')
    while IFS= read -r name; do
      if [ -n "$name" ] && ! brew__optional | cut -d'"' -f2 | grep -xF -e "$name" >/dev/null; then
        dot::warn "DOT_BREW_OPTIONAL: Brewfile의 선택 구역에 없는 패키지: $name"
        return 1
      fi
    done <<<"$chosen"
  elif [ "$DOT_DRY_RUN" = 1 ] || ! dot::interactive; then
    dot::warn "고르지 않은 선택 패키지: $(brew__join "${names[@]}")"
    dot::info "터미널에서 dot apply brew로 고르거나 DOT_BREW_OPTIONAL='이름,이름'으로 넘긴다 (나머지는 거절로 기록)"
    return 0
  else
    installed=$(brew__dump | brew__key)
    for i in "${!entries[@]}"; do
      if grep -qxF -e "$(brew__key <<<"${entries[$i]}")" <<<"$installed"; then
        preselected="$preselected${labels[$i]},"
      fi
    done
    chosen=$(printf '%s\n' "${labels[@]}" | brew__pick --selected "${preselected%,}" \
      --header "이 머신에 둘 패키지 (x: 선택/해제, enter: 확정, esc: 나중에, ctrl+c: 중단)") || rc=$?
    if [ "$rc" -eq 1 ]; then
      dot::info "선택을 미뤘다"
      return 0
    elif [ "$rc" -ne 0 ]; then
      return "$rc"
    fi
    keys=("${labels[@]}")
  fi

  for i in "${!entries[@]}"; do
    prefix='# ' verdict=거절
    if grep -qxF -e "${keys[$i]}" <<<"$chosen"; then
      prefix='# + ' verdict=설치
      accepted+=("${names[$i]}")
    else
      rejected+=("${names[$i]}")
    fi
    if [ "$DOT_DRY_RUN" = 1 ]; then
      dot::info "[dry-run] $verdict: ${names[$i]}"
    else
      printf '%s%s\n' "$prefix" "${entries[$i]}" >>"$BREWFILE_LOCAL"
    fi
  done
  if [ "$DOT_DRY_RUN" = 1 ]; then return 0; fi
  if [ ${#accepted[@]} -gt 0 ]; then dot::info "설치: $(brew__join "${accepted[@]}")"; fi
  if [ ${#rejected[@]} -gt 0 ]; then dot::info "거절: $(brew__join "${rejected[@]}")"; fi
  dot::info "바꾸려면 ${BREWFILE_LOCAL}에서 해당 줄을 지우고 다시 실행한다"
}

brew__join() {
  local IFS=,
  printf '%s' "$*"
}

brew__prune() {
  local out line name candidates chosen rc=0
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
    chosen=$(printf '%s' "$choices" | brew__pick \
      --header "제거할 항목 (x: 선택, enter: 확정, esc: 취소). 고르지 않으면 ${BREWFILE_LOCAL}에 남긴다") || rc=$?
    if [ "$rc" -eq 1 ]; then
      dot::info "제거를 취소했다"
      return 0
    elif [ "$rc" -ne 0 ]; then
      return "$rc"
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
  gum confirm --default=false --affirmative "제거" --negative "취소" "위 항목을 제거할까?" || rc=$?
  if [ "$rc" -eq 1 ]; then
    dot::info "제거를 취소했다"
    return 0
  elif [ "$rc" -ne 0 ]; then
    return "$rc"
  fi
  printf '%s' "$keep" >>"$BREWFILE_LOCAL"
  brew__cat | dot::run brew bundle cleanup --force --formula --cask --tap --mas --file=-
}

# 아래 조회 함수는 읽기 전용이다.

brew__required() { awk '/^# === 선택/ { exit } { print }' Brewfile; }

# 선택 구역의 항목을 `기본 선택(1/0)<TAB>항목<TAB>설명`으로 출력한다.
brew__optional() {
  awk '
    /^# === 선택/ { optional = 1; default = !/제외/ }
    !optional || /^#/ || /^[[:space:]]*$/ { next }
    {
      note = ""
      if (match($0, /[[:space:]]+# */)) { note = substr($0, RSTART + RLENGTH); $0 = substr($0, 1, RSTART - 1) }
      print default "\t" $0 "\t" note
    }
  ' Brewfile
}

brew__undecided() {
  local default entry note
  while IFS=$'\t' read -r default entry note; do
    if ! grep -qxF -e "$entry" -e "# $entry" -e "# + $entry" "$BREWFILE_LOCAL" 2>/dev/null; then
      printf '%s\t%s\t%s\n' "$default" "$entry" "$note"
    fi
  done < <(brew__optional)
}

brew__all_decided() { [ -z "$(brew__undecided)" ]; }

# 이 머신에 있어야 할 항목. 고른 뒤에 Brewfile에서 사라진 항목은 빠진다.
brew__list() {
  local entry
  brew__required
  if [ ! -f "$BREWFILE_LOCAL" ]; then return 0; fi
  while IFS=$'\t' read -r _ entry _; do
    if grep -qxF -e "# + $entry" "$BREWFILE_LOCAL"; then printf '%s\n' "$entry"; fi
  done < <(brew__optional)
  cat "$BREWFILE_LOCAL"
}

brew__installed() {
  brew__list | HOMEBREW_NO_AUTO_UPDATE=1 brew bundle check --no-upgrade --file=-
}

# 아직 고르지 않은 항목은 제거 대상이 되지 않게 넣는다. Brewfile.vscode는 넣지 않는다.
brew__cat() {
  brew__list
  brew__undecided | cut -f2
}

brew__dump() {
  HOMEBREW_NO_AUTO_UPDATE=1 brew bundle dump --formula --cask --tap --mas --no-describe --no-restart --file=-
}

# Brewfile 줄을 비교용 키로 바꾼다. App Store 앱은 언어에 따라 이름이 달라 id로 비교한다.
brew__key() {
  sed -E 's/^mas .*id: ([0-9]+).*/mas \1/; s/^([a-z]+) "([^"]*)".*/\1 \2/'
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
  dump=$(brew__dump) || return 1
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
