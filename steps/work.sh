# shellcheck shell=bash
# 회사 개발 환경. local-dot.conf에 DOT_WORK=1을 두면 DOT_STEPS에 들어간다. 회사 앱은 Brewfile의 선택 구역에서 고른다.

step_work_desc() { echo '회사 환경 symlink (links.work.conf)'; }

step_work_apply() {
  dot::links_apply links.work.conf
}

step_work_check() {
  dot::links_check links.work.conf
}
