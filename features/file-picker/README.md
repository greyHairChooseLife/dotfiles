# file-picker

XDG Desktop Portal을 쓰는 앱(브라우저 등)의 파일 선택창을 yazi로 연다.
`xdg-desktop-portal-termfilechooser` 백엔드를 `FileChooser` 인터페이스에 연결한다.

-   `portals.conf`: `~/.config/xdg-desktop-portal/portals.conf`로 링크.
    `FileChooser`만 `termfilechooser`로 보내고 나머지 인터페이스는 `gtk` 기본값을 유지한다.
-   `termfilechooser.conf`: `~/.config/xdg-desktop-portal-termfilechooser/config`로 링크.
    패키지에 포함된 `yazi-wrapper.sh`를 `ghostty --gtk-single-instance=false --class=org.dotfiles.yazi-picker -e`로 실행한다.
    i3에서는 `dot-config/i3/config`의 `org.dotfiles.yazi-picker` 규칙으로 floating 창(1200x900, 중앙)이 된다.
-   `install.sh`: 패키지 확인 후 링크하고 `xdg-desktop-portal.service`를 재시작한다.
-   `uninstall.sh`: 링크 제거 후 portal을 재시작한다.

의존: AUR `xdg-desktop-portal-termfilechooser` (`setup.d/install_pkgs.sh`), `yazi`,
`ghostty`, `xdg-desktop-portal`, `xdg-desktop-portal-gtk`.

## 브라우저 설정

-   Firefox: `about:config`에서 `widget.use-xdg-desktop-portal.file-picker` = `1`
-   Brave/Chromium: 포털의 `FileChooser`를 자동으로 사용한다. 브라우저를 재시작한다.

yazi에서 Enter(열기)로 선택을 확정하고 `Q`로 취소한다. 저장 다이얼로그와 디렉토리
선택도 같은 창을 쓴다. 파일 필터(`accept`)와 다중 선택은 제한적으로만 지원된다.
