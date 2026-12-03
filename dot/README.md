# dot

## 빠른 시작

`dot/` 디렉터리를 dotfiles 레포 루트에 복사하고 [example/](example/)처럼 설정을 둔다.

```text
<dotfiles 레포>/
  dot/
  dot.conf          DOT_STEPS=(link …)
  links.conf        SOURCE -> ~/TARGET
  steps/link.sh     step_link_apply() { dot::links_apply links.conf; }
```

```bash
dot/bin/dot apply --dry-run
dot/bin/dot apply
dot/bin/dot doctor
```

계약과 동작은 [TECHSPEC.md](TECHSPEC.md)에 있다.
