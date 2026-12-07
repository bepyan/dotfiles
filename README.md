# dotfiles

macOS 머신 부트스트랩과 AI 에이전트 설정을 관리하는 dotfiles 레포다.

## one-time setup

```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/bepyan/dotfiles/main/.setup.sh)"
```

Xcode Command Line Tools를 설치하고 레포를 `~/vscode/dotfiles`에 받은 뒤 `dot apply`를 실행한다.

## dot

```bash
dot apply              # dot.conf의 DOT_STEPS를 순서대로 적용한다
dot apply --dry-run    # 바꾸지 않고 계획만 출력한다
dot apply brew --prune # Brewfile에 없는 패키지를 제거한다
dot update brew        # Homebrew 패키지를 업그레이드한다
dot doctor             # 점검만 한다
dot apply macos        # macOS 시스템 설정을 적용한다. 기본 실행에는 없다
```

## 머신별 선택

머신마다 다른 선택은 gitignore된 `local-*` 파일에 저장한다.

- 회사 설정: `echo DOT_WORK=1 > local-dot.conf` 후 `dot apply`를 실행한다. `work` step이 `links.work.conf`와 `Brewfile.work`를 적용한다.
- 선택 패키지: `dot apply brew`가 `Brewfile.optional`을 빈 줄로 나눈 묶음마다 설치 여부를 한 번 묻고 답을 `local-Brewfile`에 기록한다. 다시 고르려면 그 파일에서 해당 묶음의 줄을 지운다.

step은 `steps/`, 링크 목록은 `links.conf`에 있다. 엔진은 [dot/](dot/README.md)에 있다.
