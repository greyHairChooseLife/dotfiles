# lid

덮개를 닫아 suspend 될 때 aven 활성 태스크와 timewarrior 구간을 멈추고, 그 결과를 `$CURRENT_TASKS`에 남긴다.
resume 후에는 화면이 준비되면 그 파일을 floating 창으로 띄운다.

-   보고서 대상 파일: `CURRENT_TASKS` (`dot-config/zsh.sub/etc_env.sh`)
-   창 크기/배치: `dot-config/i3/config`의 `for_window [class="lid-tasks"]`

## 구조

| 경로 | 역할 |
| --- | --- |
| `bin/lid-hook` | payload. `pre`는 태스크 중지 + timew 정지 + 보고서 prepend, `post`는 창 실행 |
| `50-lid` | systemd sleep hook 템플릿. `@@USER@@` / `@@HOME@@`는 설치 시 치환된다 |
| `install.sh` | `bin/*`를 `~/.local/bin`으로 링크, `/usr/lib/systemd/system-sleep/50-lid` 설치 |
| `uninstall.sh` | 두 산출물 제거 |

## 설치

```bash
cd ~/Systems/dotfiles && ./features/lid/install.sh
```

sudo는 systemd hook 설치에만 사용된다. 끄려면 `./features/lid/uninstall.sh`.

suspend 시 `timew stop`을 부르므로 덮개를 닫은 시간은 집중 시간에 들어가지 않는다. resume 후 자동으로
다시 시작하지는 않는다. hook은 `~/.local/bin/lid-hook` 심볼릭 링크를 호출하므로 `bin/lid-hook`만
고치면 재설치 없이 반영된다.
