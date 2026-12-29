# timew

Timewarrior로 집중 시간을 기록하고, aven ref 태그로 오늘 · 주 · 달 · 전체 리포트를 만든다.

## 왜

Make Time System(MTS)의 저녁 10분 돌아보기는 오늘의 한 줄 평, 만족도 점수, Good · Problem · Try를
남긴다. 그중 집중 시간은 블록 크기를 고치는 데 쓰는 숫자다. 계획한 블록이 지켜졌는지, 어디서 하루가
샜는지를 그날 안에 확인하려고 시간을 남긴다.

## 워크플로

| 명령 | aven TUI 키 | 하는 일 |
| --- | --- | --- |
| `tw-start` | `z s` | 선택한 태스크의 집중 시간을 시작한다. 같은 태스크가 이미 돌고 있으면 멈춘다(토글) |
| `tw-stop` | `z S` | 돌고 있는 구간을 멈춘다. 돌고 있는 게 없으면 아무것도 하지 않는다 |
| `tw-report-open` | `z R` | 전체 리포트를 markdown 버퍼로 연다 (`tw-report` + 새 창) |
| `tw-open` | `z n` | 돌고 있는 태스크를 연다. 없으면 후보 화면을 연다 |
| `tw-open --grid` | `z r` | 후보 화면(active · todo · period)을 항상 연다 |
| `tw-fix` | | 선택한 태스크의 기록 시간을 최신 구간부터 되돌린다 (ref·id 둘 다 받는다) |
| `tw-fix-prompt` | `z F` | 구간을 보여 주고 한 줄로 조정값을 받는다 |

`tw-start`는 태스크 상태를 `active`로 바꾼 뒤 타이머를 시작한다. `tw-stop`은 상태를 건드리지 않는다.

태스크를 바꿔서 시작할 때 `timew stop`을 먼저 부를 필요가 없다. Timewarrior가 열린 구간을 새 시작
시각에 닫는다(`timew-start(1)`). 빈틈도 겹침도 생기지 않는다.

## 태그 규칙

첫 번째 태그는 **aven task id**다. 16자이고 절대 바뀌지 않는다. display ref(`TIME-YHBF`)는 프로젝트
prefix에서 파생되므로 프로젝트 이름을 바꾸거나 태스크를 옮기면 달라진다. 그래서 ledger에는 id를 둔다.

```sh
timew start YHBFTAEYYWE2KTVY
timew start YHBFTAEYYWE2KTVY reviewing-spec   # 두 번째 태그는 리포트에 쓰지 않는다
timew stop
```

`legacy`는 마이그레이션 데이터 표식이다. 옛 ref 태그가 남아 있어도 읽을 때 id 앞부분과 맞춰 찾으므로
(retag 이전 기록, 손으로 넣은 ref) 그대로 해석된다.

## tw-report

`timew export`를 한 번 읽고, 구간을 첫 태그별로 네 창에 나눠 합산한다. 한 문서에 세 구획이 들어간다.

| 구획 | 내용 |
| --- | --- |
| `Per project` | 프로젝트별 합계 |
| `Per workspace` | 워크스페이스별 합계 |
| `Everything` | 기록이 있는 모든 태스크 |

열은 Today · Week · Month(주는 월~일) · Total이다. 제목은 80칸에서 자르고 `…`를 붙인다. 시간 열은
오른쪽 정렬이다. 값이 0인 칸은 비워 둔다. `Per project`와 `Per workspace`에는 `Days` 열이 하나 더
붙는다. Total을 12시간으로 나눈 몫이고 나머지는 버린다(하루 12시간 일했다고 가정한 환산).

ref는 aven DB에서 조회하므로 워크스페이스 전체가 한 문서에 들어오고, 끝난 태스크의 제목도 나온다.
진행 중인 구간은 `(running)`으로 표시한다.

```sh
tw-report
```

```text
## Per project

| Workspace | Project | Today | Week | Month |    Total | Days |
|-----------|---------|------:|-----:|------:|---------:|-----:|
| systems   | qol     |       |      |       | 844h 00m |   70 |

## Per workspace

| Workspace | Today | Week | Month |    Total | Days |
|-----------|------:|-----:|------:|---------:|-----:|
| systems   |       |      |       | 926h 51m |   77 |

## Everything

| Workspace | Project  | Title           | Today | Week | Month |   Total |
|-----------|----------|-----------------|------:|-----:|------:|--------:|
| study     | 42school | get_next_line … |       |      |       | 44h 24m |
```

`legacy` 구간은 Total 열에만 들어간다. 최근 세 열이 지어낸 기록으로 오염되지 않게 하려는 것이다.
따라서 태스크에 따라 Today · Week · Month가 비고 Total만 채워질 수 있다.

## tw-fix

한 태스크의 기록 시간만 조정한다. 다른 태스크의 구간은 건드리지 않고, 지어낸 `legacy` 구간도 무시한다.
숫자는 분 단위이고 접미사를 쓰지 않는다.

```sh
tw-fix TIME-YHBF -80   # 이 태스크의 기록에서 80분을 덜어낸다
tw-fix TIME-YHBF +15   # 마지막 구간의 시작을 15분 앞으로 당긴다
```

`-N`은 그 태스크의 최신 구간부터 N분을 덜어낸다. 창 안에 통째로 들어오는 구간은 삭제하고, 경계에 걸친
구간은 N분이 정확히 사라지도록 끝을 줄인다. 실행 중인 구간은 지금까지로 계산하고, 그 구간이 줄어들
대상이면 그 시점에 멈춘다.

`+N`은 최신 구간의 시작을 N분 앞으로 당긴다. 끝은 그대로라 미래 시간은 생기지 않으며, 실행 중인 구간에도
적용된다. 기록이 전혀 없는 태스크에서는 `[지금-N분, 지금]` 구간을 새로 만든다. 당기거나 만든 구간이 기존
구간과 겹치면 아무것도 바꾸지 않고 중단한다. 겹침 판정은 `legacy` 구간도 포함한다.

태스크의 최신 구간이 25m · 45m · 1h일 때 `-80`:

```text
remove 1h 20m from 윤우 생일 (12월 3일) — 차표 끊고 보영씨한테 전달
  delete   11:15 -> 11:40  25m
  delete   10:20 -> 11:05  45m
  shorten  09:00 -> 10:00  1h 00m -> 50m
apply? [y/N]
```

| 규칙 | 내용 |
| --- | --- |
| 대상 | 인자로 준 ref의 구간만. 사이에 낀 다른 태스크의 구간은 그대로 둔다 |
| 확인 | 구간을 지울 수 있으므로 적용 전에 `apply? [y/N]`을 묻는다. 넘치는 값도 같다 |
| `--yes` | 확인을 건너뛴다. stdin이 터미널이 아니면 이 플래그가 필수다 |
| `+N` | 마지막 구간의 시작을 N분 앞으로 당긴다. 끝은 그대로 두고, 실행 중인 구간도 된다 |
| `+N` 기록 없음 | `[지금-N분, 지금]` 구간을 새로 만든다 |
| 겹침 | `+N`이 기존 구간과 겹치면 적용 전에 중단한다. 부분 적용은 없다 |
| 기록보다 큰 `-N` | 그 태스크의 기록을 전부 지운다. 계획에 `all recorded time; -N asked`로 표시하고 확인을 받는다 |

## tw-open

| 명령 | 키 | 하는 일 |
| --- | --- | --- |
| `tw-open` | `z n` | 돌고 있는 태스크를 aven으로. 없으면 후보 화면 |
| `tw-open --grid` | `z r` | 돌고 있는 구간과 상관없이 항상 후보 화면 |
| `tw-open <ref>` | | 지정한 태스크를 바로. ref · suffix · task id 모두 된다 |
| `tw-open --inline` | | 셸 함수용. 새 pane 대신 지금 터미널에서 aven을 실행한다 |

태스크를 열 때는 `z d`와 같은 방식이라 tmux 안이면 가로 split pane, 밖이면 Ghostty 새 창이다.
워크스페이스를 바꾸지 않고 그 태스크를 보거나 조작할 수 있다.

후보 화면은 전체 폭 tmux 새 창에 이렇게 열린다.

```text
+------------------------+---------------------------+
| active + urgent        |                           |
+------------------------+  period (today + week)    |
| todo                   |                           |
+------------------------+---------------------------+
```

왼쪽 열이 55%다. window 세 개이고, 오른쪽 period 창은 세 표와 Deleted 목록을 한 버퍼에 담는다.
세 버퍼 모두 수정할 수 있다. 다만 active · todo는 열 때마다 다시 만들어지므로 거기 적은 글은 다음에 사라진다.

두 window의 높이는 글 내용으로 정한다. active 창은 문서(active 표 + urgent 표)가 차지하는 화면 줄
수만큼 커지고, 남는 높이를 todo가 쓴다. todo에도 최소 8줄은 남긴다. 감싸진 줄과
RenderMarkdown이 그리는 표 경계 줄까지 세므로, 표가 창보다 넓어도 잘리지 않는다.

period 창은 필기용이라 다르게 동작한다. 생성 당시 내용의 sha256을 옆에 두고, 파일이 그대로면 다시
생성하고, 손대서 내용이 달라졌으면 그날은 그대로 둔다. 강제로 새로 만들려면:

```sh
tw-open --refresh
```

## tw-candidates

후보 화면의 문서를 모드별로 하나씩 낸다. `z r`이 항상, 그리고 구간이 돌지 않을 때 `z n`과 `twn`이 이것들을 렌더링해
레이아웃을 연다. 단독으로도 쓸 수 있다.

```sh
tw-candidates active   # 지금 하는 일
tw-candidates todo     # 할 일
tw-candidates period   # 오늘 기록과 주·월 합계, 삭제한 태스크
```

| 모드 | 내용 |
| --- | --- |
| `active` | 표 세 개. Active는 active 상태, Urgent는 우선순위 urgent이면서 Active에 없는 태스크, Epics는 active 상태의 epic이다. Active·Urgent는 Id · Workspace · Project · Title · Today · Week · Month · Total이고, Urgent에만 Status가 붙는다. Epics에는 시간 열이 없고 Title은 60칸이다 |
| `todo` | 워크스페이스마다 `##`. Id · Project · Title · Due · Total. blocked와 urgent 태스크는 뺀다 |
| `period` | 맨 위 인용 안에 `> Week : n/N`, 오늘 날짜, 이번 달 달력(오늘 행은 이전·다음 달 날짜까지 포함하고 굵게). Today 표는 Workspace · Project · Title · Status · Today · Week · Month · Total이고 Week · Month · Total은 오늘 이전 누적. WS & Proj는 워크스페이스 합계 행(Project 비움, 시간 굵게) 아래 프로젝트 행, 워크스페이스 사이에 `.` 구분 행, Week · Month · Last month, 지난달 기록이 없으면 `(new)`. epic은 표에 나오지 않고 이 합계에만 들어간다. Deleted는 Workspace · Project · Title · Week |

`Urgent` 표는 우선순위가 `urgent`인 태스크를 모으되 Active 표에 이미 나온 태스크는 뺀다. 끝난
태스크(`done`, `canceled`)도 빼고, 그래서 Status 열이 하나 더 붙는다. 정렬은 워크스페이스 →
프로젝트 → 마감일 → 제목이다. Active 표는 그대로 두고, Todo 표에서도 urgent 태스크를 뺀다. 같은
줄을 두 번 읽지 않게 하려는 것이다.

`**Epics**` 표는 active 상태의 epic만 모아 Id · Workspace · Project · Title로 보여 준다. 시간 열이
없고 Title은 다른 표의 두 배인 60칸이다.

`Todo` 표는 blocked 태스크와 urgent 태스크를 빼고 보여 준다. blocked는 `aven list --blocked`와 같은
규칙이다. 의존 대상이 `done`이나 `canceled`가 되거나 삭제되면 그때부터 다시 나온다. Active와 Urgent
표는 이 필터를 쓰지 않는다. 이미 하는 일과 급한 일은 무엇을 기다리는지와 상관없이 보여야 하기 때문이다.

```text
# Active — 2026-12-03

| Id               | Workspace | Project  | Title                          | Today | Week | Month |   Total |
|------------------|-----------|----------|--------------------------------|------:|-----:|------:|--------:|
| 7R0RH2HW684QZ680 | study     | 42school | get_next_line: read subject, … |       |      |       | 44h 24m |

**Urgent**

| Id               | Workspace | Project         | Title                | Status | Today | Week | Month | Total |
|------------------|-----------|-----------------|----------------------|--------|------:|-----:|------:|------:|
| S5551ND4KQGAD5BX | systems   | task            | Triage current tasks | todo   |       |      |       |       |

**Epics**

| Id               | Workspace | Project         | Title                      |
|------------------|-----------|-----------------|----------------------------|
| M9KVPTWK8NWWT9MS | business  | reservation-app | 계약 성사를 위한 초기 작업 |
```

`period`는 상태를 가리지 않는다. 맨 위 인용 안에 ISO 주차, 오늘 날짜, 이번 달 달력을 보여 주고
달력에서 오늘이 있는 행의 날짜를 굵게 표시한다. 그 행은 이전·다음 달 날짜도 함께 보여 주어 한 주가
모두 보인다. Today 표의 Today는 오늘 기록, Week · Month · Total은 오늘을 빼고 그 이전까지 누적된
시간이다. epic은 Today 표에 나오지 않고 `## WS & Proj` 합계에만 들어간다. `## WS & Proj`는
워크스페이스마다 Project를 비운 굵은 합계 행을 두고 그 아래에 프로젝트 행을 두며, 워크스페이스 사이에는
`.` 구분 행을 둔다. Week · Month · Last month를 보여 주고, Last month는 지난달 기록이며 기록이 없으면
`(new)`다. 워크스페이스와 프로젝트 모두 주 시간 → 월 시간 내림차순이다. 주(월~일)가 월 경계를 걸치면
Week가 Month보다 클 수 있다. 삭제한 태스크는 합계에서 빼고 `## Deleted`에 하나씩 나열한다.

```text
# Period

> Week : 49/53
> Today: 2026-12-05 (Sat)
>
>     December 2026
> Su Mo Tu We Th Fr Sa
> **29 30  1  2  3  4  5**
>  6  7  8  9 10 11 12
> 13 14 15 16 17 18 19
> 20 21 22 23 24 25 26
> 27 28 29 30 31

## Today's running tasks

| Workspace | Project | Title                  | Status | Today | Week | Month | Total |
|-----------|---------|------------------------|--------|------:|-----:|------:|------:|
| personal  | misc    | clear all my browser … | done   |    5m |      |       |       |

## WS & Proj

| Workspace | Project       |       Week |  Month | Last month |
|-----------|---------------|-----------:|-------:|-----------:|
| systems   |               | **2h 00m** |        | **2h 00m** |
|           | task          |     2h 00m |        |     2h 00m |
| .         |               |            |        |            |
| personal  |               |     **5m** | **5m** |  **(new)** |
|           | misc          |         5m |     5m |      (new) |
| .         |               |            |        |            |
| study     |               |     **5m** | **5m** |  **(new)** |
|           | backjoon-algo |         5m |     5m |      (new) |

## Deleted

| Workspace     | Project   | Title                 | Week |
|---------------|-----------|-----------------------|-----:|
| side-projects | hackathon | KR opensource contest |  15m |
```

| 항목 | 내용 |
| --- | --- |
| Id | aven task id. Id 열이 있는 표는 맨 왼쪽에 둔다 (active · urgent · todo) |
| 정렬 | 워크스페이스 → 프로젝트 → (urgent는 마감일, todo는 마감일 → 우선순위), period Today는 워크스페이스 → 프로젝트 → 오늘 시간, WS & Proj는 주 시간 → 월 시간 내림차순 |
| Title | active·urgent 30칸, active epic 60칸, todo 44칸, period 22칸 |
| `legacy` | 오늘·주·월 합계에서 빠진다. Total 열에만 들어간다 |

열 너비와 제목 자르기는 글자 수가 아니라 터미널 칸으로 센다. 한글·한자 글리프는 두 칸을 차지하므로,
`len()`으로 맞추면 표가 구분선보다 넓어진다. 리포트(80칸)와 후보 화면(30·44·22칸)이 같은 규칙을 쓴다.

## tw-fix-prompt

`z F`. 지금 선택한 태스크를 aven 컨텍스트 파일(`AVEN_COMMAND_CONTEXT`)에서 읽고, 그 태스크의 최근
구간 3개를 최신순으로 날짜와 함께 보여 준 뒤 분 단위 조정값을 한 줄로 받는다. 기록이 없는 태스크는
목록 대신 안내를 보여 주고, `+N`으로 지금 끝나는 구간을 만들 수 있다. 입력이 비면 아무것도 바꾸지 않는다.
이어서 tw-fix가 계획과 확인을 보여 주고, Enter로 aven에 돌아온다.

```text
윤우 생일 (12월 3일) — 차표 끊고 보영씨한테 전달
newest first
  2026-12-03 09:00 -> 2026-12-03 10:05  1h 05m

minutes to remove (-80) or add (+15): -10
remove 10m from 윤우 생일 (12월 3일) — 차표 끊고 보영씨한테 전달
  shorten  09:00 -> 10:05  1h 05m -> 55m
apply? [y/N] y
```

## tw / twn / twr

```sh
tw EJBH           # ref suffix
tw MISC-EJBH      # display ref
tw EJBH3DANWF9X9KRZ   # full task id
twn               # the task being tracked right now
twr               # the id being tracked right now, or "no running task"
twr --context     # the same task with title, description, and notes
```

`tw`는 지정한 태스크를 aven으로 연다. 셸에서 부르는 것이라 새 pane이나 창을 만들지 않고 **지금 터미널**
에서 aven이 뜬다(`tw-open --inline`). `twn`도 같은 방식으로 돌고 있는 태스크를 연다. 둘 다
`dot-config/zsh.sub/timew.sh`에 있다.

`twr`은 열지 않고 돌고 있는 태스크 id만 출력한다. 구간이 없으면 `no running task`를 낸다.
`twr --context`는 워크스페이스 키를 aven DB에서 찾아 `aven context`로 제목 · 설명 · 노트를 낸다.
`bin/twr`이다.

`tw-start <ref|suffix|id>`는 키바인딩과 같은 일을 셸에서 한다. 태스크를 active로 바꾸고 그 id로 타이머를
시작하며, 같은 태스크가 돌고 있으면 멈춘다. suspend 보고서의 `resume:` 줄이 이 명령이다.

열 때는 ref가 아니라 **task id**를 aven에 넘긴다. ref는 프로젝트 prefix에서 파생되므로 이름이 바뀌면
문자열이 달라지지만, id는 그대로다. 입력은 id 앞부분과 맞춰 찾으므로 prefix가 바뀐 옛 ref로도 열린다.

## i3 상태줄

`dot-config/i3/script/timew_status.py`가 i3status 출력 맨 앞에 블록 하나를 붙인다.

```text
"윤우 생일 (12월 3일) — 차표 끊고 보영씨한테 전달" 3:12:45
```

제목은 큰따옴표로 감싸고 40자에서 자른다. 숫자는 지금 구간의 길이가 아니라 그 태스크가 오늘 기록한
시간의 합이다(`timew export :day`에서 돌고 있는 태그의 구간만 더한다). 하루 경계를 넘는 구간은 자정
이후만 센다. 1초마다 갱신하므로 `i3status.conf`의 `general { interval = 1 }`이 필요하다(다른 블록도
같이 1초가 된다). 돌고 있는 구간이 없으면 `No running task`를 흐린 색으로 보여 준다.

## 알림과 덮개

-   `tw-start` · `tw-stop`은 dunst로 시작과 정지 알림을 보낸다. 정지 알림에는 걸린 시간이 붙는다.
-   덮개를 닫으면 `features/lid`의 hook이 `timew stop`을 부른다. 덮개 닫힌 시간은 집중 시간이 아니다.

## tw-report-open

`z R`. `tw-report` 결과를 `~/.cache/aven/focus/<날짜>.md`에 쓰고 Neovim 읽기 전용(`nvim -R`)으로
연다. 리포트가 넓어서 후보 화면과 같은 방식으로 tmux 새 창을 쓰고, 밖이면 Ghostty 새 창, 둘 다 아니면
파일 경로만 출력한다.

## tw-legacy-import

Taskwarrior에서 넘어온 `time_spent` 누적치를 timewarrior 구간으로 지어내는 일회성 스크립트다.

```sh
tw-legacy-import            # 미리보기
tw-legacy-import --import   # 실제 기록
```

규칙:

| 항목 | 값 |
| --- | --- |
| 대상 | `time_spent` 메타데이터가 있는 aven 태스크 120개, 1783.9시간 |
| 구간 배치 | 생성일부터 `ended_at`(없으면 어제)까지 하루씩 균등 분배 |
| 하루 상한 | 8시간. 넘치면 시작일을 앞으로 늘린다 (4개 태스크가 해당) |
| 겹침 방지 | 하루 안에서 자정부터 빈틈없이 이어 붙인다. 하루 합이 24시간을 넘으면 앞 날로 옮긴다 |
| 태그 | `[<task id>, legacy]` |

원본 값은 누적 시간이라 구간이 아니다. 그래서 이 기록은 **지어낸 것**이고, `legacy` 태그로만 구분된다.
Today · Week · Month 열은 이 태그를 빼고 세므로 최근 뷰에는 나타나지 않는다.

```sh
timew summary :tag legacy:week    # legacy 구간 확인
timew delete :tag legacy          # 전부 제거
```

## 백업

`features/task`의 `aven-backup`이 aven 스냅샷과 같은 시각의 timewarrior 사본을 만든다. 별도 타이머는
없고 기존 일일·주간 타이머를 그대로 쓴다.

| 항목 | 내용 |
| --- | --- |
| 대상 | `~/.local/share/timewarrior`(데이터), `~/.config/timewarrior`(설정) |
| 파일 | `timew-<stamp>.tar.gz`, `$HOME` 기준 상대 경로 |
| 짝 | 같은 타임스탬프의 `aven-<stamp>.tar` |
| 보관 | daily 14쌍, weekly 8주 |
| 원격 | weekly 사본을 GPG 암호화해 gdrive로 |

```sh
aven-backup local      # aven + timew 쌍 생성
aven-backup list       # daily 2 aven, 2 timew
aven-backup restore ~/.local/share/aven-backups/daily/timew-<stamp>.tar.gz
```

`aven-*`을 복구하면 같은 타임스탬프의 `timew-*`도 함께 복구된다. 덮어쓰기 전 데이터는
`~/.local/share/timewarrior.bak-<stamp>`로 남는다.

로컬 사본은 평문(`.tar`, `.tar.gz`)이고, 기기를 떠나는 사본만 `.gpg`다. 그래서 `weekly/`와 `exports/`
에는 같은 이름의 평문과 `.gpg`가 나란히 있다. daily는 실행할 때마다 한 쌍씩 늘어나므로, 타이머 실행과
수동 실행이 겹치면 같은 날짜에 여러 쌍이 생긴다.

## 설치

```sh
./install.sh            # pacman으로 timew 설치 + bin 링크
./install.sh --status   # timew 응답과 링크 확인
./uninstall.sh          # 링크만 제거 (timew 데이터는 유지)
```

첫 실행 전에 `timew`를 한 번 직접 실행한다. 데이터베이스 생성 확인 프롬프트가 뜨기 때문이다.

## 구조

| 경로 | 역할 |
| --- | --- |
| `bin/tw-start` | 토글 시작, 태스크 상태 `active` |
| `bin/tw-stop` | 진행 중인 구간 정지 |
| `bin/tw-report` | 전체 리포트 (프로젝트 · 워크스페이스 · 태스크) |
| `bin/tw-fix` | 선택 태스크의 기록 시간 조정 |
| `bin/tw-open` | 돌고 있는 태스크 또는 후보 화면 |
| `bin/tw-candidates` | 후보 문서 (active · todo · period) |
| `bin/tw-fix-prompt` | 조정값을 묻는 tw-fix 앞단 |
| `bin/tw-title` | ref → 제목 조회 (알림에서 사용) |
| `bin/twr` | 돌고 있는 태스크 id, `--context`면 전체 태스크 |
| `bin/tw-report-open` | 리포트를 새 창의 markdown 버퍼로 열기 |
| `bin/tw-legacy-import` | 이관된 누적 시간을 구간으로 지어내기 |
| `install.sh`, `uninstall.sh` | 설치와 제거 |

키 바인딩은 `dot-config/aven/config.yaml`의 `tui.commands`에 있다.
