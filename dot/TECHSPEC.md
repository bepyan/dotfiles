# dot 테크스펙

`dot`은 dotfiles 레포의 부트스트랩을 step 단위로 적용, 갱신, 점검하는 bash CLI다. 무엇을 설치하고 어디에 링크할지는 설정이 정하고, `dot`은 실행 순서와 링크 처리를 맡는다.

## 목표

- 재실행하면 아무것도 바뀌지 않는다.
- 링크 목록과 step 목록은 한 파일에만 있고, 적용과 점검이 같은 파일을 읽는다.
- `dot/` 디렉터리를 복사하면 어떤 dotfiles 레포에서든 쓸 수 있다.
- macOS 기본 `/bin/bash` 3.2에서 추가 설치 없이 실행된다.

범위 밖: Linux, 머신별 프로필, secret, 템플릿, 실행 lock, completion, 패키지 배포.

## 엔진과 설정의 경계

| | 위치 | 내용 |
|---|---|---|
| 엔진 | `dot/` | step 실행, 링크 처리, 출력 |
| 설정 | dotfiles 레포 루트 | `dot.conf`, `steps/`, 링크 매니페스트 |

엔진이 읽는 설정은 `dot.conf`와 `steps/*.sh`뿐이다. 그 밖의 파일은 step이 헬퍼에 경로를 넘겨서 쓴다. 엔진 코드에 특정 패키지 관리자나 설정 레포의 경로가 나오면 경계 위반이다.

```text
<dotfiles 레포>/
  dot/
    bin/dot          진입점
    lib/*.sh         러너, 링크 엔진, 헬퍼
    example/         최소 설정
    tests/*.bats
  dot.conf
  steps/<name>.sh
```

## 설정 계약

### 루트

설정 루트는 `DOT_ROOT` 환경변수, 없으면 `dot/`의 부모 디렉터리다. 진입점의 symlink를 끝까지 따라가서 찾고 `pwd -P`로 정규화한다. 현재 디렉터리는 쓰지 않는다.

### dot.conf

엔진이 `source`하는 bash 파일이다.

- `DOT_STEPS`: STEP 인자가 없을 때 실행할 step 이름 배열. 순서대로 실행한다.
- `dot_env` 함수(선택): 각 step 직전에 메인 셸에서 호출된다. 앞 step이 설치한 도구를 `PATH`에 넣는 자리다. 반복 호출되므로 멱등해야 하고 0을 반환해야 한다. step이 도구를 설치한 직후 직접 다시 호출해도 된다.

### step

step은 부트스트랩 작업 하나다. 설정 레포가 `steps/<name>.sh`에 그 작업의 적용, 갱신, 점검을 함수로 적고, 엔진은 명령에 맞는 함수를 호출한다.

| 함수 | 필수 | 호출하는 명령 | 뜻 |
|---|---|---|---|
| `step_<name>_apply` | 필수 | `dot apply` | 선언된 상태로 맞춘다. 버전은 올리지 않는다 |
| `step_<name>_update` | 선택 | `dot update` | 버전을 올린다 |
| `step_<name>_check` | 선택 | `dot doctor` | 점검한다. 아무것도 바꾸지 않는다 |

```bash
# steps/packages.sh
step_packages_apply() {
  dot::run brew bundle install --no-upgrade --file="$DOT_ROOT/Brewfile"
}

step_packages_update() {
  dot::run brew upgrade
}

step_packages_check() {
  dot::check "Brewfile 항목이 모두 설치됨" \
    brew bundle check --no-upgrade --file="$DOT_ROOT/Brewfile"
}
```

- 파일 최상위에는 정의만 둔다. 모든 step 파일이 시작할 때 `source`된다.
- `steps/`에 있지만 `DOT_STEPS`에 없는 step은 이름을 명시해야 실행된다.
- step은 `DOT_ROOT`를 작업 디렉터리로 실행되고 stdin을 그대로 받는다.

### 헬퍼

| 함수 | 동작 |
|---|---|
| `dot::info MSG`, `dot::warn MSG` | 출력 |
| `dot::has CMD` | 명령 존재 여부 |
| `dot::run CMD…` | 실행. dry-run이면 출력만 한다 |
| `dot::links_apply FILE`, `dot::links_check FILE` | 링크 매니페스트 처리. FILE은 `DOT_ROOT` 기준이다 |
| `dot::check [--warn] LABEL CMD…` | CMD 성공 여부를 `✓`/`✗ LABEL`로 출력한다. `--warn`이면 실패해도 종료 코드에 반영하지 않는다 |

- `DOT_ROOT`, `DOT_DRY_RUN`, `DOT_PRUNE`을 읽을 수 있다. 뒤의 둘은 항상 `0` 또는 `1`이다.
- 상태를 바꾸는 명령은 `dot::run`이나 `dot::links_apply`를 거친다.
- dry-run에서는 앞 명령이 실행되지 않는다. 그 결과에 의존하는 조회는 대상이 없으면 건너뛴다.
- `dot::check`는 항상 0을 반환하고 실패를 셸 변수에 기록한다. 파이프의 오른쪽이나 `$( )` 안에서 호출하면 기록이 사라지므로 순회는 `while … done < <(cmd)`로 쓴다.
- `dot::check`에 넘긴 함수 안에서는 errexit가 꺼진다. 조건은 `&&`로 잇는다.

## 명령

```text
dot apply  [STEP…] [--dry-run] [--prune]
dot update [STEP…] [--dry-run]
dot doctor [STEP…]
dot help
```

- STEP은 준 순서대로 실행한다. 없으면 `DOT_STEPS`를 쓴다.
- 해당 phase 함수가 없는 step은 건너뛴다.
- `--dry-run`: 헬퍼가 실행하지 않고 계획을 출력한다.
- `--prune`: 선언에 없는 것을 제거한다. 없으면 제거 대상을 출력만 한다.
- 알 수 없는 step이나 옵션은 거부한다.

종료 코드는 성공 0, step 또는 check 실패 1, 사용법·설정 오류 2다. `DOT_STEPS`의 모든 step에 파일과 `_apply`가 있는지는 첫 step 전에 확인한다.

### 실행 모델

step마다 `dot_env`를 호출한 뒤 phase 함수를 subshell에서 실행한다.

```bash
set +e
( set -euo pipefail; "step_${name}_${phase}" )
rc=$?
set -e
```

- bash는 `if`, `&&`, `||`, `!` 문맥에서 errexit를 무시한다. 이 코드를 담은 함수와 그 호출 체인 전체를 이런 문맥에서 호출하지 않는다. 결과는 전역 변수로 넘기고 함수는 0을 반환한다.
- check phase는 subshell 끝에서 `dot::check`가 기록한 실패 여부로 `exit`한다.
- `apply`와 `update`는 첫 실패에서 멈춘다. `doctor`는 끝까지 실행한다.

### worktree 가드

`$DOT_ROOT/.git`이 파일이고 `gitdir:` 값에 `/worktrees/`가 있으면 `apply`와 `update`를 종료 코드 2로 거부한다. dry-run도 거부한다. `DOT_ALLOW_WORKTREE=1`로 해제한다. worktree에서 건 링크는 worktree를 지우면 전부 끊긴다.

## 링크 엔진

### 매니페스트

```text
# 주석
SOURCE -> TARGET
```

- 구분자는 ` -> `다. 경로에 공백이 있어도 된다.
- SOURCE는 루트 상대 경로이거나 `~/`로 시작한다. `~/` 형태는 다른 링크를 거치는 2단 링크에 쓴다.
- TARGET은 `~/`로 시작하고 `/`로 끝나지 않는다. 같은 TARGET이 두 번 나오면 오류다.
- 기대 링크 값은 `$DOT_ROOT/SOURCE` 또는 `$HOME/…`이고, `readlink` 문자열과 비교한다.
- 전체를 먼저 파싱한다. 문법 오류가 있으면 아무것도 바꾸지 않고 step을 실패시킨다.

### 상태별 동작

위에서부터 판정한다.

| 상태 | 판정 | apply |
|---|---|---|
| NO_SOURCE | 루트 상대 SOURCE가 없다 | 건너뛰고 step을 실패시킨다 |
| OK | symlink이고 값이 같다 | 변경 없음 |
| WRONG | symlink인데 값이 다르다 | 링크를 지우고 다시 건다 |
| MISSING | 아무것도 없다 | 부모를 만들고 링크한다 |
| CONFLICT | symlink가 아닌 파일·디렉터리다 | 백업으로 옮기고 링크한다 |

- TARGET 부모의 실제 경로가 `DOT_ROOT` 안이면 건너뛰고 step을 실패시킨다. 이 상태에서 링크하면 레포 파일이 자기 자신을 가리키는 링크로 바뀐다.
- 한 항목의 실패가 나머지 항목을 막지 않는다.
- check는 OK가 아닌 항목과, OK여도 `[ -e TARGET ]`이 거짓인 항목을 `✗`로 보고한다.
- 지우는 것은 symlink뿐이다. 실제 파일은 `${XDG_STATE_HOME:-~/.local/state}/dot/backup/<시각>/` 아래에 홈 기준 상대 경로를 유지해 옮긴다. `<시각>`은 실행당 하나다.

### 고아 링크

매니페스트에서 줄을 지우면 홈에 링크가 남는다. 다음을 모두 만족하면 고아다.

- 매니페스트 TARGET의 부모 디렉터리에 있는 symlink다.
- 매니페스트에 없다.
- `readlink` 문자열이 `$DOT_ROOT/` 또는 `<매니페스트 TARGET>/`으로 시작한다.

apply와 check는 고아를 경고한다. `--prune`이면 apply가 지운다.

- 손으로 만든 링크도 이 조건에 맞으면 `--prune` 대상이다. 남기려면 매니페스트에 선언한다.
- 한 디렉터리의 TARGET을 전부 지우면 그 디렉터리는 검사하지 않는다.

## 구현 제약

- 진입점은 `#!/bin/bash`다. 평소에도 3.2로 실행되어 step의 비호환이 바로 드러난다.
- 연관 배열, `mapfile`, `${var,,}`를 쓰지 않는다. `set -u`에서 빈 배열은 `${a[@]+"${a[@]}"}`로 편다.
- Graphviz의 `dot`과 이름이 겹친다. `dot`을 링크한 디렉터리를 `PATH`에서 Homebrew보다 앞에 둔다.

## 테스트

bats 테스트는 임시 `HOME`에서 실행하고, 임시 디렉터리에 만든 설정을 `DOT_ROOT`로 넘긴다. `dot/example/`은 smoke 한 건에 쓴다.

- 링크 엔진: 상태별 동작, 부모가 `DOT_ROOT` 안인 TARGET, 재실행 시 변경 없음, dry-run 무변경, 공백 포함 경로, 개행 없는 마지막 줄, 같은 이름 파일 두 개의 백업, 고아와 `--prune`
- 러너: STEP 순서, 알 수 없는 이름 거부, 없는 phase 건너뛰기, 설정 오류의 사전 감지, check 실패의 종료 코드
- errexit: step 안의 `false` 뒤 명령이 실행되지 않고, 다음 step이 실행되지 않고, 종료 코드가 1이다
- worktree 가드: `.git` 파일을 둔 설정에서 거부되고 `DOT_ALLOW_WORKTREE=1`로 해제된다

`shellcheck dot/bin/dot dot/lib/*.sh`는 0건이어야 한다.
