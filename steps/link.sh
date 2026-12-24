# shellcheck shell=bash
# 홈 디렉터리 symlink. 목록은 links.conf.

step_link_desc() { echo '홈 디렉터리 symlink (links.conf)'; }

step_link_apply() {
  dot::links_apply links.conf
}

step_link_check() {
  dot::links_check links.conf
}
