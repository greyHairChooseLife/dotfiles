# firefox

Firefox 커스텀을 프로필이 아닌 시스템 레벨(AutoConfig)로 적용한다. 프로필을 지워도 이 설정들은 남고, 모든 프로필에 공통으로 적용된다.

-   `autoconfig/local-settings.js`: AutoConfig를 켜고 `mozilla.cfg` 위치를 알려줌
-   `autoconfig/features/00-loader.js`: 로더이자 dialog 기능 본체. 설치 시 `/usr/lib/firefox-developer-edition/mozilla.cfg` 이름으로 링크된다. 나머지 feature 파일들을 순서대로 읽어 실행하고, 크롬 CSS 주입과 dialog 감시자는 이 파일(AutoConfig 스코프)에서 등록한다. 감시자를 feature sandbox에서 등록하면 GUI 창에서 동작하지 않기 때문이다. checkout 경로를 옮기면 `BASE_URL`을 수정한다.
-   `autoconfig/features/10-prefs-privacy.js`: 텔레메트리/AI/광고 차단, 비밀번호·자동완성·알림 설정 (구 프로필 `user.js`)
-   `autoconfig/features/11-prefs-ui.js`: 애니메이션/스크롤/성능, i3 전체화면, 번역 끄기, 홈페이지, 테마 등 UI 설정 (구 `user.js` + `prefs.js`의 의도적 변경)
-   `autoconfig/features/20-chrome-square.js`: 사각 코너와 UI 애니메이션 끄기 CSS 데이터 (구 프로필 `userChrome.css`)
-   `autoconfig/features/21-chrome-hidden.js`: 주소창·메뉴바·새 탭 버튼·북마크 툴바 숨기기 CSS 데이터
-   `autoconfig/features/22-chrome-tabs.js`: 검은 탭 스트립, 최소 탭 높이, 구분선 CSS 데이터
-   dialog 기능(배경 동일화, 회색 테두리, `o`/`c` 단축키, O/C 보라색 밑줄)은 `mozilla.cfg` 안에 있다.
-   `install.sh`: `/usr/lib/firefox-developer-edition/` 아래에 두 파일로 가는 심볼릭 링크를 sudo로 생성 (멱등)
-   `uninstall.sh`: 링크 제거

설정은 전부 `pref()`로 적용한다. `user.js`와 같은 방식이라 세션 중에는 바꿀 수 있고 다음 시작 때 원래 값으로 돌아간다.

원본은 이 repo에 두고 설치 폴더에는 링크만 건다. 원본을 고치면 재설치 없이 다음 Firefox 시작 때 그대로 적용된다. Firefox 패키지 업데이트로 링크가 사라지면 `install.sh`를 다시 실행한다. 설치 후 Firefox 재시작이 필요하다.
