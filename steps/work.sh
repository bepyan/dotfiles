# shellcheck shell=bash
# 회사 개발 환경. local-dot.conf에 DOT_WORK=1을 두면 DOT_STEPS에 들어간다.

step_work_apply() {
  work__require_enabled
  dot::links_apply links.work.conf
  dot::run brew bundle install --no-upgrade -v --file=Brewfile.work
}

step_work_check() {
  work__require_enabled
  dot::links_check links.work.conf
  dot::check "Brewfile.work 항목이 모두 설치됨" \
    env HOMEBREW_NO_AUTO_UPDATE=1 brew bundle check --no-upgrade --file=Brewfile.work
}

# 켜지 않고 실행하면 brew step의 cleanup이 Brewfile.work 앱을 제거 대상으로 본다.
work__require_enabled() {
  if [ "$DOT_WORK" != 1 ]; then
    dot::warn "work가 꺼져 있다. local-dot.conf에 DOT_WORK=1을 넣고 다시 실행한다"
    return 1
  fi
}
