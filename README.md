# dotfiles

Inspired by [kaushikgopal's dotfiles](https://github.com/kaushikgopal/dotfiles).

## one-time setup

```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/bepyan/dotfiles/main/.setup.sh)"
```

Xcode Command Line Tools를 설치하고 레포를 `~/vscode/dotfiles`에 받은 뒤 `dot apply`를 실행한다.

## dot

```bash
dot apply              # link, brew, toolchain, agents step을 순서대로 적용
dot apply --dry-run    # 바꾸지 않고 계획만 출력
dot apply brew --prune # Brewfile에 없는 패키지 제거
dot update brew        # Homebrew 패키지 업그레이드
dot doctor             # 점검만 한다
dot apply macos        # macOS 시스템 설정. 기본 실행에는 없다
```

step은 `steps/`, 링크 목록은 `links.conf`에 있다. 엔진은 [dot/](dot/README.md).
