# dotfiles

저의 macOS 개발 환경 구성입니다.

## one-time setup

```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/bepyan/dotfiles/main/.setup.sh)"
```

## dot cli

내부적으로 환경 설정을 돕는 CLI 입니다.

```bash
dot apply              # dot.conf의 DOT_STEPS를 순서대로 적용한다.
dot apply --dry-run    # 바꾸지 않고 계획만 출력한다.
dot apply brew         # Brewfile의 필수 패키지를 설치하고, 선택 패키지는 골라서 설치한다.
dot apply brew --prune # Brewfile에 없는 패키지를 골라서 제거한다. 남긴 것은 local-Brewfile에 기록한다.
dot update brew        # Homebrew 패키지를 업그레이드한다.
dot doctor             # 점검만 한다.
dot list               # step 목록과 설명을 출력한다.
dot apply --no-input   # 묻지 않고 실행한다. AI 에이전트에서는 기본값이다.
dot apply macos        # macOS 시스템 설정을 적용한다. 기본 실행에는 없다.
```

## architecture

```mermaid
flowchart TD
  subgraph setup[".setup.sh"]
    clt["Xcode CLT 설치"] --> clone["레포 clone<br/>~/vscode/dotfiles"] --> apply["dot apply"]
  end

  subgraph runner["dot 러너"]
    conf["dot.conf · local-dot.conf 로드<br/>DOT_STEPS 결정"] --> load["steps/*.sh 로드"]
    load --> env["dot_env<br/>PATH 갱신"]
    env --> run["subshell에서<br/>step_‹name›_‹phase› 실행"]
    run -->|다음 step| env
  end

  subgraph steps["DOT_STEPS"]
    link["link<br/>links.conf symlink"] --> brew["brew<br/>Brewfile · 선택 패키지 · Xcode"]
    brew --> toolchain["toolchain<br/>nvm · bun · rustup · uv · claude"]
    toolchain --> agents["agents<br/>skill 복원"]
    agents -.->|DOT_WORK=1| work["work<br/>links.work.conf"]
  end

  apply --> conf
  run --> steps
```
