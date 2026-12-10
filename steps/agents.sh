# shellcheck shell=bash
# 에이전트 skill 복원과 harness 자산 점검. 링크는 link step이 건다.

MY_AGENTS_LINK=$HOME/vscode/my-agents/scripts/link-skills.sh
CLAUDE_SETTINGS=.config/claude/settings.json

step_agents_apply() {
  # -a gemini-cli는 대상을 .agents/skills로 고정해 다른 agent 디렉터리로 퍼지지 않게 한다.
  # rosie는 이미 있는 skill을 건너뛴다.
  if dot::has rosie; then
    dot::run rosie install -a gemini-cli -y --no-audit
  else
    dot::warn "skill 관리 CLI가 없어 복원을 건너뛴다. 패키지 설치 뒤 다시 실행한다"
  fi

  # upstream 없는 자작 skill. rosie 복원 뒤에 걸어야 rosie가 덮어쓰지 않는다.
  if [ -x "$MY_AGENTS_LINK" ]; then
    dot::run "$MY_AGENTS_LINK"
  else
    dot::info "my-agents 없음. 자작 skill 링크를 건너뛴다"
  fi
}

step_agents_check() {
  local name cmd path f
  while read -r name; do
    dot::check "skill $name" test -f ".agents/skills/$name/SKILL.md"
  done < <(awk '!/^#/ && NF { print $1 }' .agents/rosie.lock)

  if ! dot::has jq; then
    dot::check --warn "jq 없음. hook·statusLine 점검 생략" false
  else
    while IFS= read -r cmd; do
      dot::check "hook 실행 가능: $cmd" test -x "${cmd//\$HOME/$HOME}"
    done < <(agents__settings | jq -r '.hooks // {} | to_entries[] | .value[]?.hooks[]?.command')

    # statusLine은 `bash <script>`로 실행되므로 파일 존재만 본다.
    path=$(agents__settings | jq -r '.statusLine.command // empty' |
      awk '{ for (i = 1; i <= NF; i++) if ($i ~ /\.(sh|py|bash)$/) { print $i; exit } }')
    if [ -n "$path" ]; then
      dot::check "statusLine: $path" test -f "${path//\$HOME/$HOME}"
    fi
  fi

  for f in .agents/commands/*.md; do
    dot::check "$f: description, meta.source, meta.updateDate" agents__command_meta "$f"
  done
  for f in .agents/hooks/*.sh; do
    dot::check "$f: # meta: source=… updateDate=…" agents__hook_meta "$f"
  done
}

# jq는 엄격한 JSON만 받으므로 `//` 줄 주석을 지운다.
agents__settings() {
  sed -E 's:^[[:space:]]*//.*$::' "$CLAUDE_SETTINGS"
}

agents__command_meta() {
  local fm
  fm=$(awk 'NR == 1 { if ($0 != "---") exit; next } $0 == "---" { exit } { print }' "$1")
  grep -q '^description:' <<<"$fm" &&
    grep -q '^meta:' <<<"$fm" &&
    grep -qE '^  source: *[^ ]' <<<"$fm" &&
    grep -qE '^  updateDate: *[0-9]{4}-[0-9]{2}-[0-9]{2}$' <<<"$fm"
}

agents__hook_meta() {
  head -n 5 "$1" | grep -qE '^# *meta: *source=[^ ]+ +updateDate=[0-9]{4}-[0-9]{2}-[0-9]{2}'
}
