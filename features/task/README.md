# task

aven 태스크 보조 도구.

-   `task-timespent <ref>`: `aven.sqlite`의 `changes` 테이블에서 `active` 세션 기록(및 이관된 `timespent` 메타데이터)을 재구성해 일별·총 소요 시간을 markdown 표로 출력

## 구조

| 경로 | 역할 |
| --- | --- |
| `bin/task-timespent` | 세션별/일별 소요 시간 표 |
| `install.sh` | `bin/*`를 `~/.local/bin`으로 링크 |
| `uninstall.sh` | 링크 제거 |
