# Skills

`.agents/skills/` 본체는 git에 추적하지 않는다. 추적 대상은 레포 루트의 `skills-lock.json`이다. 관리 도구는 [skills CLI](https://github.com/vercel-labs/skills)다.

모든 명령은 레포 루트에서 실행한다. `<버전>`은 `steps/agents.sh`의 `SKILLS_CLI`를 따른다. CLI 버전에 따라 lock 형식과 복원 동작이 달라지므로, 버전을 올릴 때는 임시 디렉터리에서 lock의 커밋으로 복원되는지 확인한다.

## 설치

```bash
DISABLE_TELEMETRY=1 pnpm dlx skills@<버전> add <owner/repo>[#<태그>] -s <skill> -a gemini-cli -y
```

`-a gemini-cli`의 skills 타깃이 `.agents/skills`이므로 실체가 거기에만 생긴다.

릴리스 태그가 있는 레포는 `#<태그>`를 붙인다. 생략하면 기본 브랜치를 따라간다.

fresh 머신에서는 `dot apply agents`가 lock에 적힌 커밋으로 전체를 복원한다.

## 갱신

```bash
DISABLE_TELEMETRY=1 pnpm dlx skills@<버전> update -p -y [skill]
```

lock에 태그 `ref`가 있는 스킬은 `update`로 새 릴리스를 받지 않는다. 새 태그로 `add`를 다시 실행한다.

lock 스킬에 로컬 수정을 가하지 않는다. 갱신할 때 upstream으로 덮어써진다. 커스터마이즈는 로컬 자작으로 분리한다.

## 로컬 자작

upstream 없는 스킬은 git·lock 어디에도 들어가지 않는다. 이 머신 디스크에만 있으므로 `git clean`·fresh clone 시 사라진다. 공유가 필요하면 별도 레포를 만들어 설치한다. 로컬 전용 이름은 `my-*`.
