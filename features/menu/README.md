# menu

rofi 모드 메뉴. 키바인드 하나(`$mod+n`)로 열고, row를 고르면 **같은 rofi 인스턴스가**
`\0switch-mode`로 해당 모드로 바뀐다. rofi를 새로 띄우지 않으므로 깜빡임이 없다.

-   `windows`: rofi window 모드
-   `notifications`: `rofi-notif` (dunst 히스토리)
-   세션 식별자 행: 비서 하위 메뉴. 표시 이름은 식별자만 보여주고 내부 키는 숨긴다. `attach`는 현재 세션을 화면으로 열고, `new`는 새 세션을 만들어 화면으로 연다. 둘 다 ghostty에서 `secretary-agent tui attach|new`를 실행한다
-   매칭되는 row가 없는 문자열을 입력하고 Enter: 웹 검색. 접두사로 엔진을 고른다.
    -   `dunst rofi`: Google
    -   `w dunst rofi`: 영문 Wikipedia
    -   `g dunst rofi`: Google (접두사 없을 때와 같음)
    -   접두사는 공백까지 포함해서 `w `, `g ` 형태여야 한다. `w` 한 글자는 그냥 검색어다

    이미 떠 있는 브라우저 탭을 덮어쓰지 않도록 `--new-window`로 새 창을 연다. 브라우저는
    `$BROWSER`(기본 `firefox-developer-edition`), 그게 없으면 `xdg-open`

`rofi-notif`는 `ROFI_MENU=1`을 물려받았을 때만 마지막 row에 `← back`을 붙인다. 그래서
`rofi-notif`를 직접 실행하면 back row가 없다. builtin `window` 모드에는 row를 넣을 수
없으므로 거기서는 `Shift+Left`(`kb-mode-previous`)로 돌아온다.

키바인드는 `$mod+n` 하나다(`$mod+Shift+n` drun은 그대로). `morc_menu`는 없어졌고 `$mod+z`도
걸지 않았다. 의존: `features/notif`, `rofi`, 브라우저(`firefox-developer-edition` 또는 `$BROWSER`), `xdg-open`,
비서 항목은 `features/secretary-agent`와 `ghostty`가 추가로 필요하다.

## 구조

| 경로 | 역할 |
| --- | --- |
| `bin/rofi-menu` | 키바인드 실행 시 rofi를 띄우고, rofi가 부르면 script mode로 동작 |
| `install.sh` | `features/notif` 확인 + `bin/*` → `~/.local/bin` |
| `uninstall.sh` | 링크 제거 |
