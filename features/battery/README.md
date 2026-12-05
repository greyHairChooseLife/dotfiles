# battery

배터리가 30%, 10%, 5%로 떨어지면 dunst 알림을 한 번씩 띄운다. 1분마다 타이머가 확인한다.

-   30%: 노랑 (`battery-low` 규칙). `Battery 30%` / `Charge soon.`
-   10%: 빨강 (`battery-critical` 규칙). `Battery 10%` / `Charge now.`
-   5%: 빨강. 문구는 같고 알림이 저절로 사라지지 않는다.
-   방전 한 번에 임계값마다 한 번만 알린다. 충전을 시작하면 상태를 지워서 다음 방전에 다시 알린다.
-   배터리 노드는 `/sys/class/power_supply/*`에서 `type=Battery`인 것을 찾으므로, 장치 이름이 달라도 된다.

색은 알림에 실을 수 없어서 dunst 규칙이 담당한다. `dot-config/dunst/dunstrc`의
`[battery-low]`, `[battery-critical]`가 없으면 기본 색으로 뜬다.

## 구조

| 경로 | 역할 |
| --- | --- |
| `bin/battery-notify` | 현재 capacity를 읽고 임계값을 넘었으면 `dunstify` 실행 |
| `systemd/battery-notify.service` | `battery-notify`를 한 번 실행하는 oneshot |
| `systemd/battery-notify.timer` | 1분마다 위 서비스 실행 (`OnBootSec=2min`) |
| `install.sh` | 링크 + `daemon-reload` + 타이머 enable |
| `uninstall.sh` | 타이머 disable + 링크 제거 |

상태 파일은 `${XDG_RUNTIME_DIR}/battery-notify.state`에 마지막으로 알린 임계값만 남긴다.
재부팅하면 지워지므로 배터리가 낮은 채로 다시 켜면 한 번 더 알린다.

## 설치

```sh
features/battery/install.sh
```

설치 후 `systemctl --user list-timers battery-notify.timer`로 다음 실행 시각을 확인한다.
`~/.config/dunst`는 `dot-config/dunst`로 향하는 심볼릭 링크라서 규칙 수정은 바로 반영된다.
적용은 `dunstctl reload`.
