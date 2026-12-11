# audio

PipeWire 오디오 스택의 user 유닛을 켠다. 패키지(`pipewire`, `pipewire-pulse`,
`pipewire-alsa`, `wireplumber`, `wiremix`)는 `setup.d/install_pkgs.sh`가 설치한다.

-   `install.sh`: `pipewire.socket`, `pipewire-pulse.socket`, `wireplumber.service`를
    `enable --now`. TUI 믹서는 `wiremix`, 한 줄 실행은 `volume` 별칭.
-   `uninstall.sh`: 파괴적 동작 없음. 오디오 스택을 끄면 소리가 사망하므로 링크와
    유닛을 건드리지 않는다. 패키지 제거는 수동으로 한다.
