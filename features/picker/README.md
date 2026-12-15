# picker

fzf로 파일이나 검색 결과를 고른 뒤 tmux pane에 경로를 입력한다. pane이 `pi`면
파일은 `@path`, 검색은 `@file:line` 형식으로 보내고, 아니면 `path` / `file:line`으로 보낸다.

-   `agent_file_picker <pane>`: 파일 선택 → `@path`
-   `find_file_tmux <pane>`: 파일 선택 → path (`find_file` 사용)
-   `rg_picker <pane>`: ripgrep+fzf → `@file:line` 또는 `file:line`

`tmux.conf`의 `C-f`(파일), `C-w`(검색) 바인딩이 호출한다. 의존: `features/base`(`find_file`).

픽커 안에서 `Alt+.`은 현재 root의 부모 디렉터리로, `Alt+,`는 처음 열었을 때의 pane cwd로
root를 되돌린다. root가 바뀌면 `fd`/`rg` 결과와 preview, 최종 경로를 새 root 기준으로 갱신하고,
pane에 보내는 경로는 원래 pane cwd 기준 상대 경로로 변환한다.

`rg_picker`에서 `Alt+g`는 path regex 편집 모드로 들어간다. Enter로 적용하고 Esc로 취소한다.
패턴은 cwd 기준 상대 경로에 ripgrep 정규식으로 적용된다. `*.lua`가 아니라 `\.lua$`,
`^src/`, `(^|/)src/`, `node_modules/` 같은 식으로 쓴다. 검색어가 비어 있으면 path regex에
맞는 파일 목록을 보여준다. 픽커 상태는 인스턴스마다 만든 임시 디렉터리
(`RG_PICKER_STATE`)에 저장한다.

## 구조

| 경로 | 역할 |
| --- | --- |
| `bin/agent_file_picker` | 파일 선택 + `@path` 입력 |
| `bin/find_file_tmux` | 파일 선택 + path 입력 |
| `bin/rg_picker` | 검색 + `file:line` 입력 |
| `libexec/agent_reload` | `agent_file_picker`의 root/depth/hidden 상태 갱신 + fzf 액션 문자열 생성 |
| `libexec/rg_search` | 현재 query/hidden/path regex 상태로 rg 실행 |
| `libexec/rg_preview` | 결과 미리보기 (bat) |
| `libexec/rg_reload` | `rg_picker`의 root/hidden/path regex 상태 갱신 + fzf reload 액션 문자열 생성 |
| `install.sh` | `bin/*` → `~/.local/bin`, `libexec/*` → `~/.local/libexec/picker` |
| `uninstall.sh` | 역순 제거 |
