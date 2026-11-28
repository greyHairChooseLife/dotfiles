# task

aven 태스크 보조 도구와 백업.

-   `task-timespent <ref>`: `aven.sqlite`의 `changes` 테이블에서 `active` 세션 기록(및 이관된 `timespent` 메타데이터)을 재구성해 일별·총 소요 시간을 markdown 표로 출력
-   `aven-backup`: 스냅샷 생성·회전·암호화·원격 전송

## 구조

| 경로 | 역할 |
| --- | --- |
| `bin/task-timespent` | 세션별/일별 소요 시간 표 |
| `bin/aven-backup` | 백업 스냅샷, 회전, 암호화, 원격 전송 |
| `backup.conf` | GPG 수신자, rclone 경로, 보관 개수 |
| `systemd/aven-backup-*.service`, `*.timer` | 일일 로컬, 주간 원격 백업 타이머 |
| `install.sh` | `bin/*` 링크 + 유닛 설치 + 타이머 활성화 |
| `uninstall.sh` | 링크와 유닛 제거 |

## 백업

두 단계로 나뉜다. 로컬 스냅샷은 매일, 원격 사본은 매주.

| 명령 | 하는 일 |
| --- | --- |
| `aven-backup local` | `~/.local/share/aven-backups/daily/`에 tar 스냅샷 생성 후 14개 유지 |
| `aven-backup offsite` | 최신 스냅샷을 `weekly/`로 복사(8주 유지), export JSON 생성, 둘 다 GPG 암호화, gdrive와 GitHub에 전송 |
| `aven-backup list` | 남아 있는 스냅샷 개수와 최근 파일 표시 |
| `aven-backup restore <file>` | 스냅샷 복구. `.gpg`면 먼저 복호화한다 |

`.tar` 스냅샷에는 `manifest.json`, `database.sqlite`, 그리고 첨부 이미지가 들어 있다. export JSON에는 첨부 바이트가 없다.

## 타이머

| 타이머 | 시각 | 동작 |
| --- | --- | --- |
| `aven-backup-local.timer` | 매일 09:00 (±10분) | `aven-backup local` |
| `aven-backup-offsite.timer` | 일요일 10:00 (±30분) | `aven-backup offsite` |

`Persistent=true`라서 노트북이 꺼져 있었으면 다음 부팅 때 한 번 실행된다.

```sh
systemctl --user list-timers aven-backup-local.timer aven-backup-offsite.timer
journalctl --user -u aven-backup-offsite.service -n 20
systemctl --user start aven-backup-local.service      # 즉시 한 번 실행
```

## 암호화

로컬 스냅샷은 평문이다. 실시간 DB와 같은 디스크에 있고 같은 노출 수준이기 때문이다. 기기를 떠나는 사본만 GPG로 암호화한다.

-   수신자: `backup.conf`의 `GPG_RECIPIENT` (공개키이므로 이 저장소에 있어도 안전하다)
-   암호화 서브키: `F9B78173D644F817`
-   복호화에는 `~/.gnupg`의 비밀키와 passphrase가 필요하다. 비밀키는 기존 pass/USB 백업 절차로 보관한다

복호화 확인:

```sh
gpg --decrypt ~/.local/share/aven-backups/weekly/aven-2026-W48.tar.gpg > /tmp/w48.tar
tar -tf /tmp/w48.tar
```

## 복구 절차

가장 최근 로컬 스냅샷:

```sh
aven-backup restore ~/.local/share/aven-backups/daily/aven-YYYY-MM-DD-HHMMSS.tar
```

기기 전체를 잃은 경우:

```sh
rclone copy gdrive:aven-backups/tarballs/aven-2026-W48.tar.gpg .
aven-backup restore aven-2026-W48.tar.gpg
```

`aven backup restore`는 로컬 데이터를 교체하므로 `--yes` 확인을 거친다.

## 원격 대상

| 대상 | 내용 | 비고 |
| --- | --- | --- |
| `gdrive:aven-backups/tarballs/` | 주간 tar `.gpg` | 첨부 이미지 포함 |
| `gdrive:aven-backups/exports/` | 주간 export `.gpg` | 텍스트 스냅샷 |
| `github.com/greyHairChooseLife/aven-backups` | `exports/latest.json.gpg` | 비공개 저장소, git 히스토리가 버전 보관 |

암호화했으므로 git 히스토리는 diff가 아니라 버전 보관용이다.

## 주의

-   gdrive는 rclone의 공용 Google client_id를 쓰고 있어 2026년 중 폐기된다. 계속 쓰려면 `rclone config`에서 전용 client_id를 만들어야 한다.
-   `dotfiles` 저장소는 공개이므로 암호문이라도 태스크 백업을 여기에 두지 않는다. export는 비공개 저장소로만 보낸다.
-   `aven-backup offsite`는 gdrive 전송에 1분 안팎이 걸린다. 유닛 타임아웃은 15분이다.
