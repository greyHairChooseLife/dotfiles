# task

aven 태스크 보조 도구. 설치는 `install.sh` 한 번으로 끝나고, 백업 타이머까지 자동으로 등록된다.

## 도구

| 이름 | 역할 |
| --- | --- |
| `task-timespent <ref>` | `active` 세션 기록으로 일별·총 소요 시간을 계산해 markdown 표로 출력 |
| `aven-backup` | 스냅샷 생성, 회전, 암호화, 원격 전송 |

## task-timespent

`aven.sqlite`의 `changes` 테이블에서 `status -> active` 전환을 재구성한다. 자정을 넘긴 세션은 날짜별로 나누고, 이관된 Taskwarrior `timespent` 메타데이터도 합산한다.

```sh
task-timespent HMB-YMT9
```

## aven-backup

로컬 스냅샷은 매일, 원격 사본은 매주. 둘 다 타이머가 자동으로 실행한다.

### 명령

| 명령 | 하는 일 |
| --- | --- |
| `aven-backup local` | `~/.local/share/aven-backups/daily/`에 tar 스냅샷 생성 후 최근 14개 유지 |
| `aven-backup offsite` | 최신 스냅샷을 `weekly/`로 복사(8주 유지), export JSON 생성, 둘 다 GPG 암호화, gdrive와 GitHub에 전송 |
| `aven-backup list` | 남아 있는 스냅샷 개수와 최근 파일 표시 |
| `aven-backup restore <file>` | 스냅샷 복구. `.gpg`면 먼저 복호화한다 |

`.tar`에는 `manifest.json`, `database.sqlite`, 첨부 이미지가 들어 있다. export JSON에는 첨부 바이트가 없다.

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
| `bin/task-timespent` | 소요 시간 표 |
| `bin/aven-backup` | 백업 스냅샷, 회전, 암호화, 전송 |
| `backup.conf` | GPG 수신자, rclone 경로, 보관 개수 |
| `systemd/` | 타이머와 서비스 유닛 |
| `install.sh`, `uninstall.sh` | 설치와 제거 |

## 주의

-   gdrive는 rclone의 공용 Google client_id를 쓰고 있어 2026년 중 폐기된다. 계속 쓰려면 `rclone config`에서 전용 client_id를 만들어야 한다.
-   `dotfiles` 저장소는 공개이므로 암호문이라도 태스크 백업을 여기에 두지 않는다. export는 비공개 저장소로만 보낸다.
-   `aven-backup offsite`는 gdrive 전송에 1분 안팎이 걸린다. 유닛 타임아웃은 15분이다.
