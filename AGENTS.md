# Dotfiles

macOS 머신 부트스트랩(`dot` CLI)과 AI 에이전트 자산(`.agents/`)을 함께 관리하는 레포.

## 이 레포는 이 머신에 연결되어 있다

홈 디렉터리의 설정 파일은 이 레포를 가리키는 symlink다. 레포 파일을 고치면 이 머신에 바로 반영된다.

- 에이전트 자산은 `.agents/` 원본을 고친다. `~/.agents`, `~/.claude`, `~/.codex`, `~/.gemini` 아래의 해당 파일은 링크로 이어진 같은 파일이다.
- `dot apply`와 `dot update`는 이 머신을 바꾼다. 검증은 `--dry-run`이나 임시 `HOME`에서 하고, 실제 적용은 사용자에게 맡긴다. `dot doctor`는 읽기만 한다.

## dot

step은 `dot list`, 옵션은 `dot help`로 확인한다. `DOT_BREW_OPTIONAL`은 넘기지 않은 패키지를 거절로 기록하므로 값은 사용자에게 고르게 한다.

설정(`dot.conf`, `links.conf`, `steps/`)에는 이 레포 고유 내용을 두고, 엔진(`dot/`)은 다른 dotfiles 레포에 복사해도 동작하게 범용으로 유지한다. 엔진을 고칠 때는 `dot/TECHSPEC.md`를 먼저 읽는다.

shellcheck와 bats는 전역에 설치하지 않는다. `uvx --from shellcheck-py shellcheck`와 `pnpm dlx bats`로 실행한다.

## 에이전트 자산

- 레포 지침은 이 파일에만 쓴다. 레포에 `CLAUDE.md`가 생기면 Claude Code가 이 파일을 읽지 않는다.
- 새 자산은 Claude Code·Codex 공용(`.agents/`의 `AGENTS.md`, `commands/`, `skills/`)과 Claude 전용(`.config/claude/`, `.agents/hooks/`) 중 한쪽에 둔다.
- skill을 설치·갱신·자작할 때는 `.agents/SKILLS.md`를 읽는다.
- `commands/`와 `hooks/` 파일에는 기존 파일과 같은 형식으로 `source`·`updateDate` 메타를 단다. `source`는 `native`, `<user>/<repo>`, `<출처>-derived` 중 하나다.
