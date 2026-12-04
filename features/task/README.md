# task

aven 태스크 보조 도구. 설치는 `install.sh` 한 번으로 끝나고, 백업 타이머까지 자동으로 등록된다.

## 도구

| 이름 | 역할 |
| --- | --- |
| `aven-task-detail` | Aven TUI에서 선택한 태스크를 읽기 전용 snapshot 탭, description 편집 탭, 새 노트 탭으로 연다 |
| `aven-backup` | 스냅샷 생성, 회전, 암호화, 원격 전송 |

## aven-task-detail

Aven TUI의 `z d` 키에 묶여 있다. Neovim 한 프로세스에 탭 세 개를 연다.

| 탭 | tabname | 내용 |
| --- | --- | --- |
| 1 | `Task` | 전체 태스크 snapshot. `readonly` + `nomodifiable` |
| 2 | `Description` | description 편집 버퍼. 저장하면 Aven에 반영 |
| 3 | `Note` | 새 노트 버퍼. 저장하면 append |

탭 1은 `aven context --json --full` 결과를 `~/.cache/aven/task-detail/<ref>.md`에 렌더링한다. 탭 2는 `aven text get`으로 description을 `~/.cache/aven/task-detail/<ref>.description.md`에 쓰고, 저장할 때마다 `aven text set --if-sha256`으로 반영한다. 저장에 성공하면 다음 저장을 위해 hash를 갱신하고, 다른 곳에서 먼저 수정했으면 hash가 맞지 않아 저장을 거부한다.

탭 3은 비어 있는 `<ref>.note.md`로 시작한다. 저장하면 `aven note --file`로 append하고, 버퍼를 비운 뒤 탭 1을 다시 렌더링한다. 빈 버퍼는 append하지 않는다. Aven 노트는 append 전용이라(`note`, `note-show`, `note-delete`) 기존 노트 본문은 탭 1에서 읽기 전용으로만 보인다.

탭 이름은 `tabname` 탭 변수로 지정한다. nvim 설정의 커스텀 tabline이 이 변수를 읽으므로 `Task`, `Description`, `Note`가 그대로 표시된다. 탭 전환은 `gt`와 `gT`.

-   tmux 안에서 실행하면 가로 split pane을 연다.
-   tmux 밖이면 Ghostty 새 창을 연다.
-   파일 이름이 `.md`라서 `filetype=markdown`이 적용된다.
-   저장은 `:w`. 이 nvim 설정은 `:`와 `;`를 바꿨으므로 `;w`를 쓴다.

바인딩은 `dot-config/aven/config.yaml`의 `tui.commands`에 있다.

```yaml
tui:
  commands:
  - name: task-detail
    description: Open the task with snapshot, description edit, and new note tabs
    program: ~/.local/bin/aven-task-detail
    keys: [z d]
    target: focused
    execution: wait
    on_success: stay
```

설정을 바꾸면 TUI를 다시 시작한다.

## aven-backup

로컬 스냅샷은 매일, 원격 사본은 매주. 둘 다 타이머가 자동으로 실행한다.

### 명령

| 명령 | 하는 일 |
| --- | --- |
| `aven-backup local` | `daily/`에 aven tar와 timew tar.gz를 같은 타임스탬프로 생성, 각각 최근 14개 유지 |
| `aven-backup offsite` | 최신 스냅샷을 `weekly/`로 복사(8주 유지), export JSON 생성, 전부 GPG 암호화, gdrive와 GitHub에 전송 |
| `aven-backup list` | aven·timew 스냅샷 개수와 최근 파일 표시 |
| `aven-backup restore <file>` | 스냅샷 복구. `.gpg`면 먼저 복호화한다 |

스냅샷은 두 종류가 한 쌍으로 만들어진다.

| 파일 | 내용 |
| --- | --- |
| `aven-<stamp>.tar` | `aven backup`이 만드는 아카이브(`manifest.json`, `database.sqlite`, 첨부 이미지) |
| `timew-<stamp>.tar.gz` | `~/.local/share/timewarrior`(데이터)와 `~/.config/timewarrior`(설정)를 `$HOME` 기준 상대 경로로 담는다 |

두 아카이브는 형식이 달라서 한 파일로 합치지 않는다. `aven backup restore`는 manifest와 엔트리 목록을
검증하므로 남의 파일을 넣으면 거절한다.

`restore`는 파일 이름으로 대상을 고른다. `timew-*`는 timewarrior만 복구하고, `aven-*`은 aven을 복구한
뒤 같은 타임스탬프의 `timew-*` 쌍이 옆에 있으면 함께 복구한다. timew를 덮어쓰기 전에 현재 데이터를
`~/.local/share/timewarrior.bak-<stamp>`로 복사해 둔다.

export JSON에는 첨부 바이트가 없다.

### 자동 실행

`install.sh`가 systemd 사용자 유닛을 `~/.config/systemd/user`에 링크하고 타이머를 `enable --now`까지 한다. cron 등록이나 수동 실행은 필요 없다.

| 타이머 | 시각 | 실행 |
| --- | --- | --- |
| `aven-backup-local.timer` | 매일 09:00 ±10분 | `aven-backup local` |
| `aven-backup-offsite.timer` | 일요일 10:00 ±30분 | `aven-backup offsite` |

`Persistent=true`라서 노트북이 꺼져 있었으면 다음 부팅 때 한 번 실행된다.

```sh
systemctl --user list-timers aven-backup-local.timer aven-backup-offsite.timer
journalctl --user -u aven-backup-offsite.service -n 20
systemctl --user start aven-backup-local.service      # 지금 한 번 실행
```

### 보관

| 위치 | 개수 | 비고 |
| --- | --- | --- |
| `daily/` | 14 | 평문 |
| `weekly/` | 8 | 평문 |
| `exports/` | 매주 누적 | 평문, 현재 주 파일만 유지 |

로컬 사본은 실시간 DB와 같은 디스크에 있고 같은 노출 수준이므로 평문으로 둔다. 기기를 떠나는 사본만 암호화한다.

### 암호화

-   수신자: `backup.conf`의 `GPG_RECIPIENT` (공개키이므로 이 저장소에 있어도 된다)
-   암호화 서브키: `F9B78173D644F817`
-   암호화는 공개키만 쓰므로 타이머가 passphrase 없이 돈다. 복호화에는 `~/.gnupg`의 비밀키와 passphrase가 필요하다

```sh
gpg -d ~/.local/share/aven-backups/weekly/aven-YYYY-Www.tar.gpg > /tmp/w.tar
tar -tf /tmp/w.tar
```

### 복구

```sh
# 로컬 스냅샷
aven-backup restore ~/.local/share/aven-backups/daily/aven-YYYY-MM-DD-HHMMSS.tar

# 기기 전체를 잃은 경우
rclone copy gdrive:aven-backups/tarballs/aven-YYYY-Www.tar.gpg .
aven-backup restore aven-YYYY-Www.tar.gpg
```

`aven backup restore`는 로컬 데이터를 교체하므로 `--yes` 확인을 거친다.

### 원격 대상

| 대상 | 내용 |
| --- | --- |
| `gdrive:aven-backups/tarballs/` | 주간 tar `.gpg` (첨부 이미지 포함) |
| `gdrive:aven-backups/exports/` | 주간 export `.gpg` |
| `github.com/greyHairChooseLife/aven-backups` | `exports/latest.json.gpg`, 비공개 저장소 |

암호화했으므로 git 히스토리는 diff가 아니라 버전 보관용이다.

## 설치

```sh
./install.sh            # bin 링크 + 유닛 설치 + 타이머 활성화
./install.sh --status   # 링크·유닛·타이머가 모두 준비됐는지 확인
./uninstall.sh          # 타이머 중지 및 링크 제거
```

## 구조

| 경로 | 역할 |
| --- | --- |
| `bin/aven-task-detail` | 태스크 snapshot + description 편집 |
| `bin/aven-backup` | 백업 스냅샷, 회전, 암호화, 전송 |
| `backup.conf` | GPG 수신자, rclone 경로, 보관 개수 |
| `systemd/` | 타이머와 서비스 유닛 |
| `install.sh`, `uninstall.sh` | 설치와 제거 |

## 주의

-   gdrive는 rclone의 공용 Google client_id를 쓰고 있어 2026년 중 폐기된다. 계속 쓰려면 `rclone config`에서 전용 client_id를 만들어야 한다.
-   `dotfiles` 저장소는 공개이므로 암호문이라도 태스크 백업을 여기에 두지 않는다. export는 비공개 저장소로만 보낸다.
-   `aven-backup offsite`는 gdrive 전송에 1분 안팎이 걸린다. 유닛 타임아웃은 15분이다.
