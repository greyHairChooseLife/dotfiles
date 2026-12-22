# keyboard

내장 키보드와 블루투스 키보드를 전환한다. `xinput`, `setxkbmap`, `xkbcomp`을 사용하며,
지원 호스트에서만 동작한다.

-   `btkb on`: 블루투스 키보드 사용. 내장 키보드 비활성, 키맵 remap 해제
-   `btkb off`: 내장 키보드 사용. 내장 활성, 키맵 remap 적용
    (`LCTL` -> Alt, `LALT` -> Alt, `CAPS` -> Ctrl; Caps Lock 키 없음).
    적용 후 켜진 Caps Lock 잠금이 있으면 XTEST로 끄므로 재발하지 않는다.
    XTEST 장치에도 같은 매핑을 적용하므로 가짜 modifier 이벤트가 stock
    키심볼(66번 `Caps_Lock`)로 해석되지 않는다. 잠금을 끄는 동안만 XTEST를
    잠시 stock으로 되돌린다
-   `btkb toggle`: 내장 키보드 상태를 보고 전환, dunst로 결과 알림

호출부는 `dot-config`가 소유한다. 로그인 시 `.xinitrc`가 `btkb off`, 잠금 시
`dot-config/i3/script/lock.sh`가 화면 잠금 전후로 `off` / `on`을 호출한다.

## 구조

| 경로 | 역할 |
| --- | --- |
| `bin/btkb` | 실행 명령 (`on` / `off` / `toggle`) |
| `xkb/symbols/btkb` | 내장 키보드에 적용할 XKB 키맵 |
| `install.sh` | `bin/*`를 `~/.local/bin`으로 링크 |
| `uninstall.sh` | 링크 제거 |

## 지원 호스트

`sy-Lenovo-ideapad`, `cbpm-laptop`, `sy-x390`. 그 외 호스트에서는 에러를 출력하고 종료한다.
