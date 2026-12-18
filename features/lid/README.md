# lid

덮개를 닫아 suspend 될 때 aven 활성 태스크와 timewarrior 구간을 멈추고, 그 결과를 `$CURRENT_TASKS`에 남긴다.
resume 후에는 화면이 준비되면 그 파일을 floating 창으로 띄운다.

-   보고서 대상 파일: `CURRENT_TASKS` (`dot-config/zsh.sub/etc_env.sh`)
-   창 크기/배치: `dot-config/i3/config`의 `for_window [class="org.dotfiles.lid-tasks"]`

## 구조

| 경로 | 역할 |
| --- | --- |
| `bin/lid-hook` | payload. `pre`는 태스크 중지 + timew 정지 + 보고서 prepend, `post`는 창 실행 |
| `bin/lid-inhibit` | 덮개 닫힘 무시 토글. `status`는 켜짐이면 exit 0 |
| `50-lid` | systemd sleep hook 템플릿. `@@USER@@` / `@@HOME@@`는 설치 시 치환된다 |
| `install.sh` | `bin/*`를 `~/.local/bin`으로 링크, `/usr/lib/systemd/system-sleep/50-lid` 설치 |
| `uninstall.sh` | 두 산출물 제거 |

## 설치

```bash
cd ~/Systems/dotfiles && ./features/lid/install.sh
```

sudo는 systemd hook 설치에만 사용된다. 끄려면 `./features/lid/uninstall.sh`.

suspend 시 `timew stop`을 부르므로 덮개를 닫은 시간은 집중 시간에 들어가지 않는다. resume 후 자동으로
다시 시작하지는 않는다.

보고서는 aven 상태만 보지 않고 돌고 있던 timew 구간도 함께 적는다. 구간이 있던 태스크는 `— timer`로
표시하고 시작 시각을 aven 변경 기록이 아니라 timew 구간 시작으로 쓴다. aven에서 active가 아닌 태스크에
타이머가 돌고 있었어도 목록에 남는다.

각 항목은 display ref와 task id를 함께 보여 주고, 마지막 줄에 `resume: tw-start <id>`를 붙인다. 그대로
붙여 넣으면 작업을 다시 시작한다.

hook은 `~/.local/bin/lid-hook` 심볼릭 링크를 호출하므로 `bin/lid-hook`만 고치면 재설치 없이 반영된다.

## lid hold

덮개를 닫아도 suspend 하지 않도록 잠시 유지한다. 자동 만료는 없다.

-   `lid-inhibit on|off|toggle|status`: user transient unit `lid-inhibit.service`가 `systemd-inhibit --what=handle-lid-switch --mode=block`을 유지한다.
    `status`는 켜짐이면 `on`을 출력하고 exit 0, 꺼짐이면 `off`를 출력하고 exit 1.
-   hold는 user 세션에 속하므로 로그아웃이나 재부팅 시 자동 해제된다.
-   켜짐 동안 i3bar 왼쪽 끝에 빨간 배경 `LID HOLD` block이 보인다 (`dot-config/i3/script/lid_status.py`, `i3status-wrapper.sh` 파이프라인).
-   `$mod+n` rofi-menu의 `lid hold: on|off` row로 토글하고, dunst 알림으로 결과를 확인한다.
-   꺼짐 상태에서 덮개를 닫으면 평소처럼 suspend 되고 위 `50-lid` hook이 실행된다.
