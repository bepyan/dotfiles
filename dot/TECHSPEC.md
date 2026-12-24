# dot 기술 명세

`dot`은 macOS의 dotfiles 설정을 적용하고, 갱신하고, 점검하는 Bash CLI다. 이 문서는 엔진을 수정하거나 step을 작성할 때 지켜야 할 계약을 정의한다. 설치와 실행 예시는 [README.md](README.md), 최소 설정은 [example/](example/)을 참고한다.

## 1. 목적과 범위

- `apply`는 선언된 상태를 맞춘다. 이미 맞는 상태에서 다시 실행해도 불필요한 변경을 만들지 않는다.
- 적용과 점검은 같은 step 목록과 링크 매니페스트를 사용한다.
- `dot/`을 다른 dotfiles 레포에 복사해도 엔진 수정 없이 사용할 수 있다.
- 엔진은 macOS 기본 `/bin/bash` 3.2와 기본 명령으로 실행된다. 개별 step에 필요한 도구는 설정 레포가 관리한다.

Linux, 머신별 프로필, secret 관리, 템플릿, 실행 lock, completion, 패키지 배포는 범위 밖이다. 실행 순서는 배열로 선언하고, 작업별 로직은 Bash 함수로 작성한다.

## 2. 구조와 책임

엔진은 실행과 공통 링크 처리를 담당한다. 설정 레포는 설치 대상, 실행 순서, 링크 목록을 결정한다.

```text
<dotfiles 레포>/
  dot/
    bin/dot          진입점: 엔진 경로 탐색, 라이브러리 로드
    lib/core.sh      출력, 명령 실행, 점검 헬퍼
    lib/runner.sh    인자 해석, 설정 로드, step 실행
    lib/links.sh     링크 파싱, 적용, 점검
    example/         최소 설정
    tests/          Bats 테스트
  dot.conf           기본 step 목록과 환경 초기화
  steps/<name>.sh    작업별 함수
  links.conf         링크 매니페스트 예시
```

러너가 직접 로드하는 설정은 `dot.conf`와 `steps/*.sh`다. 링크 매니페스트를 비롯한 나머지 파일은 step이 경로를 지정해 사용한다. 엔진에 특정 패키지 관리자나 설정 레포의 경로를 하드코딩하지 않는다.

### 용어와 이름 규칙

| 구분 | 의미와 표기 |
|---|---|
| 설정 루트 | `DOT_ROOT`. `dot.conf`와 `steps/`가 있는 디렉터리 |
| step | 부트스트랩 작업 하나. 이름은 영문자, 숫자, `_`로 구성 |
| phase | step의 실행 종류. `apply`, `update`, `check` |
| step 함수 | `step_<name>_<phase>`. 파일은 `steps/<name>.sh` |
| 공개 헬퍼 | 아래에 명시한 `dot::run`, `dot::check` 등의 함수 |
| 엔진 내부 | `dot::_*` 함수와 `DOT__*` 변수. step에서 직접 사용하지 않는다 |

## 3. 명령 계약

```text
dot apply  [STEP…] [--dry-run] [--prune] [--no-input]
dot update [STEP…] [--dry-run] [--no-input]
dot doctor [STEP…] [--no-input]
dot list
dot help
```

| 명령 | phase | 동작 | step 실패 시 |
|---|---|---|---|
| `apply` | `apply` | 선언된 상태로 맞춘다. 버전은 올리지 않는다 | 중단 |
| `update` | `update` | 버전을 올린다 | 중단 |
| `doctor` | `check` | 상태를 점검한다. 아무것도 바꾸지 않는다 | 다음 step 계속 실행 |
| `list` | 없음 | step 이름, 실행 방식(`default`/`named`), 지원 명령, 설명을 출력한다 | 해당 없음 |

STEP을 명시하면 입력 순서대로, 생략하면 `DOT_STEPS` 순서대로 실행한다. 선택 함수인 `update`나 `check`가 없으면 해당 step을 건너뛴다. 알 수 없는 명령, 옵션, step은 거부한다.

- `--dry-run`: 변경 헬퍼가 실제 명령 대신 계획을 출력한다. 설정 로드와 step 함수 실행 자체는 진행된다.
- `--prune`: 링크 헬퍼가 고아 링크를 제거한다. 생략하면 경고만 출력한다. `--dry-run`과 함께 쓰면 제거 계획만 출력한다.
- `--no-input`: 묻지 않고 실행한다. `DOT_NO_INPUT=1`과 같으며 step의 stdin을 `/dev/null`로 바꾼다. `sudo`처럼 `/dev/tty`를 직접 여는 명령은 step이 먼저 막는다.

실행이 끝나면 결과를 한 줄로 요약한다. 실패하면 실행하지 못한 step과 다음 명령을 stderr로 출력한다.

종료 코드는 성공 `0`, step 실행 또는 점검 실패 `1`, 러너가 감지한 사용법·설정 오류 `2`다. 링크 매니페스트 오류는 해당 step의 실패로 처리한다.

### worktree 보호

`$DOT_ROOT/.git`이 파일이고 `gitdir:` 값에 `/worktrees/`가 있으면 `apply`와 `update`를 종료 코드 `2`로 거부한다. dry-run도 같은 제한을 받는다. worktree에 연결한 링크는 worktree 삭제 시 끊어지기 때문이다. `doctor`는 허용하며, `DOT_ALLOW_WORKTREE=1`로 보호를 해제할 수 있다.

## 4. 설정 작성 계약

### 설정 루트와 로드

설정 루트는 `DOT_ROOT` 환경 변수로 지정한다. 생략하면 진입점의 symlink를 끝까지 따라가 찾은 `dot/`의 부모 디렉터리를 사용한다. 경로는 `pwd -P`로 정규화하며, 기본 루트 탐색에 현재 디렉터리를 사용하지 않는다.

러너는 `dot.conf`, 모든 `steps/*.sh`를 메인 셸에서 `source`한다. 파일 최상위에는 변수와 함수 정의만 둔다. 실행 대상으로 선택하지 않은 step 파일도 로드되므로 최상위에서 작업을 실행하지 않는다.

### dot.conf

- `DOT_STEPS`는 기본 실행 순서를 담는 Bash 배열이다.
- `dot_env`는 선택 함수다. 실행할 phase가 있는 각 step 직전에 메인 셸에서 호출하며, 앞 step이 설치한 도구를 `PATH`에 반영하는 데 사용한다. 반복 호출해도 같은 환경을 만들고 `0`을 반환해야 한다. 실패하면 러너는 종료 코드 `2`로 중단한다.
- `DOT_NO_INPUT`의 기본값을 정할 수 있다. 환경 변수를 덮지 않게 `: "${DOT_NO_INPUT:=1}"`로 쓴다.

### step

모든 step은 `step_<name>_apply`를 정의한다. `step_<name>_update`와 `step_<name>_check`는 선택이다. `step_<name>_desc`도 선택이며 `dot list`에 표시할 설명 한 줄을 출력한다. 첫 step 실행 전에 `DOT_STEPS`와 명시한 STEP 모두의 이름, 파일, `_apply` 함수 존재 여부를 검사한다.

`steps/`에 있지만 `DOT_STEPS`에 없는 step은 이름을 명시할 때만 실행한다. 각 step은 `DOT_ROOT`를 작업 디렉터리로 사용하고 stdin을 그대로 받는다.

step은 다음 규칙을 따른다.

- `apply`의 멱등성과 `check`의 읽기 전용 동작은 step이 보장한다.
- 상태를 바꾸는 명령은 `dot::run`이나 `dot::links_apply`를 거친다.
- 사용자에게 묻기 전에 `dot::interactive`를 확인한다. 물을 수 없으면 건너뛴 내용과 대신 지정하는 방법을 출력한다.
- dry-run에서는 앞선 변경이 실행되지 않는다. 그 결과에 의존하는 조회는 대상이 없으면 건너뛴다.
- step 안에서 도구를 설치한 직후 환경 갱신이 필요하면 `dot_env`를 직접 다시 호출할 수 있다.

### 공개 헬퍼와 변수

| 함수 | 계약 |
|---|---|
| `dot::info MSG` | stdout으로 메시지를 출력한다 |
| `dot::warn MSG` | stderr로 경고를 출력한다 |
| `dot::has CMD` | 명령이 있으면 `0`, 없으면 `1`을 반환한다 |
| `dot::interactive` | 사용자에게 물을 수 있으면 `0`을 반환한다. stdin과 stderr가 터미널이고 `--no-input`이 아니어야 한다 |
| `dot::run CMD…` | 명령을 출력하고 실행한다. dry-run이면 출력만 하고 `0`을 반환한다 |
| `dot::links_apply FILE` | 링크 매니페스트를 적용한다. 실패 항목이 있으면 `1`을 반환한다 |
| `dot::links_check FILE` | 링크 매니페스트를 점검하고 실패를 기록한다. 반환값은 항상 `0`이다 |
| `dot::check [--warn] LABEL CMD…` | 명령 성공 여부를 `✓`/`✗ LABEL`로 출력하고 실패를 기록한다. `--warn`은 종료 코드에 영향을 주지 않는다. 반환값은 항상 `0`이다 |

링크 헬퍼의 FILE은 `DOT_ROOT` 기준 상대 경로다. step은 `DOT_ROOT`, `DOT_DRY_RUN`, `DOT_PRUNE`, `DOT_NO_INPUT`을 읽을 수 있다. 뒤의 셋은 러너가 옵션에 따라 `0` 또는 `1`로 설정한다.

점검 실패 기록은 현재 셸의 변수에 남는다. `dot::check`와 `dot::links_check`를 파이프의 별도 셸이나 `$( )` 안에서 호출하면 기록이 사라진다. 순회가 필요하면 `while … done < <(cmd)`를 사용한다.

`dot::check`에 넘긴 함수 안에서는 Bash의 errexit가 적용되지 않는다. 여러 조건이 모두 성공해야 한다면 `&&`로 연결한다.

## 5. 링크 처리 계약

### 매니페스트 형식

```text
# 주석
SOURCE -> TARGET
```

- 빈 줄과 `#`으로 시작하는 주석 줄을 무시한다. 구분자는 ` -> `이며 경로 안의 공백은 허용한다.
- SOURCE는 설정 루트 상대 경로이거나 `~/`로 시작한다. `~/`는 다른 홈 링크를 거치는 2단 링크에 사용한다.
- TARGET은 `~/`로 시작하고 `/`로 끝나지 않는다. 같은 TARGET을 중복 선언하면 오류다.
- 기대 링크 값은 `$DOT_ROOT/SOURCE` 또는 `$HOME/…`다. 실제 경로의 동등성이 아닌 `readlink` 문자열로 비교한다.

매니페스트 전체를 먼저 파싱한다. 문법 오류가 있으면 그 매니페스트의 링크는 변경하지 않는다. 항목은 선언 순서대로 처리한다.

### 상태 판정과 적용

아래 순서로 판정하며, 먼저 일치한 상태를 사용한다.

| 상태 | 판정 | `apply` 동작 |
|---|---|---|
| `NO_SOURCE` | 루트 상대 SOURCE가 존재하지 않는다 | 건너뛰고 실패 기록 |
| `IN_ROOT` | TARGET 부모의 실제 경로가 `DOT_ROOT` 안이다 | 건너뛰고 실패 기록 |
| `OK` | symlink 값이 기대값과 같다 | 변경 없음 |
| `WRONG` | symlink 값이 기대값과 다르다 | 기존 링크를 지우고 다시 생성 |
| `CONFLICT` | symlink가 아닌 파일·디렉터리가 있다 | 백업으로 옮긴 뒤 링크 생성 |
| `MISSING` | TARGET이 없다 | 부모 디렉터리와 링크 생성 |

`IN_ROOT` 검사는 레포 원본이 자신을 가리키는 링크로 바뀌는 것을 막는다. 부모가 없으면 가장 가까운 기존 상위 디렉터리의 실제 경로를 확인한다.

한 항목의 실패는 나머지 항목 처리를 막지 않는다. 이미 적용한 항목을 되돌리지는 않는다. 직접 삭제하는 대상은 symlink뿐이며, 기존 파일·디렉터리는 `${XDG_STATE_HOME:-~/.local/state}/dot/backup/<시각>/` 아래로 옮긴다. 백업은 홈 기준 상대 경로를 유지하고 실행당 하나의 디렉터리를 사용한다. 같은 시각의 디렉터리가 이미 있으면 PID를 붙인다.

`check`는 `OK`가 아닌 항목을 실패로 기록한다. `OK`여도 `[ -e TARGET ]`이 거짓이면 끊어진 링크로 보고 실패한다. `~/` SOURCE는 적용 전에 존재 여부를 검사하지 않으므로 이 점검이 필요하다.

### 고아 링크와 제거 범위

다음 조건을 모두 만족하는 링크를 고아 링크로 본다.

- 현재 매니페스트 TARGET의 부모 디렉터리 바로 아래에 있는 symlink다.
- 현재 매니페스트에 선언되어 있지 않다.
- `readlink` 값이 `$DOT_ROOT/` 또는 `<매니페스트 TARGET>/`으로 시작한다.

적용과 점검 모두 고아 링크를 경고한다. 고아 링크만으로 점검을 실패시키지는 않는다. `apply --prune`은 이 링크를 제거한다.

검사 범위는 현재 매니페스트로 한정한다. 한 디렉터리의 TARGET을 모두 삭제하면 그 디렉터리는 더 이상 검사하지 않는다. 실제 경로가 `DOT_ROOT` 안인 디렉터리도 검사하지 않는다. 손으로 만든 링크도 조건에 맞으면 제거 대상이므로 유지하려면 매니페스트에 선언한다.

## 6. 엔진 구현 규칙

### 실행 격리와 실패 처리

러너는 메인 셸에서 `dot_env`를 호출한 뒤 각 phase 함수를 별도 subshell에서 실행한다. step 내부의 변수나 작업 디렉터리 변경은 다음 step에 전달되지 않는다.

```bash
set +e
( set -euo pipefail; "step_${name}_${phase}" )
rc=$?
set -e
```

Bash는 `if`, `&&`, `||`, `!` 문맥에서 호출한 함수의 errexit를 무시한다. 위 실행 코드와 그 호출 체인을 이런 문맥에 넣지 않는다. 러너는 결과를 전역 변수로 전달하고 함수 자체는 `0`을 반환한다.

점검 subshell은 시작할 때 실패 기록을 초기화한다. 함수가 정상 반환하면 기록된 점검 실패 여부를 종료 코드로 사용한다. step 함수 자체의 명령 실패도 러너가 step 실패로 처리한다.

### Bash 호환성

- 진입점은 `#!/bin/bash`로 고정해 macOS 기본 Bash 3.2로 실행한다.
- 연관 배열, `mapfile`, `${var,,}`를 사용하지 않는다.
- `set -u`에서 빈 배열은 `${a[@]+"${a[@]}"}`로 펼친다.

Graphviz의 `dot`과 명령 이름이 겹친다. 이 CLI를 `dot`으로 실행하려면 링크한 디렉터리를 `PATH`에서 Homebrew보다 앞에 둔다.

## 7. 검증 기준

Bats 테스트는 임시 `HOME`과 임시 설정 루트(`DOT_ROOT`)에서 실행한다. `dot/example/`은 기본 적용과 점검을 확인하는 smoke 테스트에 사용한다.

| 영역 | 확인할 계약 |
|---|---|
| 링크 | 상태별 처리, `IN_ROOT` 보호, 재적용 시 변경 없음, dry-run 무변경, 공백 경로, 마지막 개행 생략, 동명 파일 백업, 고아 탐지와 `--prune`, 레포 원본 보호 |
| 러너 | STEP 순서, 알 수 없는 이름 거부, 선택 phase 생략, 설정 오류 사전 감지, 환경 갱신, 작업 디렉터리와 stdin, 점검 종료 코드, `list`, 요약, 비대화형 실행 |
| 실패 처리 | 실패 명령 뒤의 명령과 다음 변경 step이 실행되지 않음, 종료 코드 `1`, `doctor`의 다음 step 계속 실행 |
| worktree | 변경 명령과 dry-run 거부, `doctor` 허용, `DOT_ALLOW_WORKTREE=1` 해제 |

엔진 변경 시 `bats dot/tests`를 통과하고 `shellcheck dot/bin/dot dot/lib/*.sh`의 지적 사항이 없어야 한다. 실제 머신에 `apply`나 `update`를 실행해 검증하지 않는다.
