# secretary-agent

말하면 전용 에이전트 세션에 묻고 답을 음성으로 바로 듣는다. 녹음과 전사는 `vocal`과 같은 방식을 쓰고, 응답 재생은 `speak` 파이프라인을 재사용한다.

-   `bin/secretary-agent`: 진입점 (zsh). 시작과 완료 신호와 끼어들기와 취소를 맡고, `tui attach|new`로 화면 세션을 연다
-   `libexec/bridge.py`: 녹음과 전사와 pi RPC 세션과 동적 재생을 조율한다
-   `libexec/system-prompt.md`: 전용 세션 지시문

i3에서 `$mod+u`(시작/완료/끼어들기), `$mod+Shift+u`(전부 중단)로 호출한다.

## 동작

1.  `$mod+u`를 누르면 녹음을 시작한다.
2.  다시 누르면 녹음을 멈추고 전사한다. 전사 언어는 자동 감지이다.
3.  전사한 글을 전용 에이전트 세션에 질문으로 보낸다. 세션은 고정 식별자를 쓰고 RPC로 붙는다.
4.  응답이 생성되는 동안 문장이 완성되는 대로 합성해서 재생한다.
5.  응답 중 `$mod+u`를 누르면 재생과 생성을 멈추고 새 녹음을 시작한다.
6.  `$mod+Shift+u`는 녹음과 전사와 생성과 재생을 전부 멈춘다.

브리지와 에이전트 프로세스는 턴이 끝나도 산다. 대기 상태에서는 에이전트 세션을 메모리에 유지한 채 다음 시작 신호를 기다리고, 30분 동안 신호가 없으면 함께 종료한다. 그래서 매 턴마다 프로세스를 새로 켜는 비용이 없다.

에이전트 바이너리는 환경변수 `SECRETARY_AGENT_BIN`으로 지정한다. 지정하지 않으면 PATH에서 `pi-bolt`를 먼저 찾고, 없으면 `pi`를 쓴다. 둘 다 없으면 오류를 낸다. 음성 세션과 화면 세션은 같은 규칙으로 고른다.

기본 모델 `opencode-go/muse-ember-1.1:xhigh`와 자동 승인은 pi-bolt와 pi 모두에 같은 플래그(`--model`, `--auto-approve`)로 넘긴다. 모델은 환경변수 `SECRETARY_AGENT_MODEL`로 바꿀 수 있다. 이 모델 지정은 새 세션을 만들 때만 쓴다. 기존 세션을 다시 열 때는 `--model`을 넘기지 않으므로 세션에 저장된 모델과 thinking level이 그대로 복원된다. 화면으로 열 때도 같은 규칙을 쓴다. 기존 이름 `SECRETARY_PI_BIN`과 `SECRETARY_PI_MODEL`은 더 이상 읽지 않는다.

## 화면으로 열기

셸 함수는 없고 rofi에서만 연다. rofi 비서 하위 메뉴의 `attach`는 현재 전용 세션을 에이전트 화면으로 열고, `new`는 새 세션 식별자를 만들어 현재 세션으로 지정하고 화면으로 연다. 둘 다 ghostty에서 `secretary-agent tui attach|new`를 실행한다. 음성 쪽도 새 세션을 쓴다. 이전 세션 파일은 삭제하지 않고 남는다.

현재 세션 식별자는 `~/.local/state/secretary-agent/current-session` 파일에 적힌다. 파일이 없으면 기본값 `secretary-agent`를 쓴다.

둘 다 열기 전에 상주 중인 음성 프로세스를 멈춘다. 같은 세션 파일을 두 프로세스가 동시에 쓰는 일을 막기 위해서이다. 기존 세션을 열 때는 세션 파일이 이미 있으므로 모델을 넘기지 않아 마지막 thinking level이 유지되고, 처음 만들 때만 기본 모델(`:xhigh` 포함)을 넘긴다.

화면 세션이 열려 있는 동안에는 음성 입력을 거부하고 알림을 띄운다. 화면 프로세스는 열린 뒤 파일에 덧붙은 내용을 다시 읽지 않으므로, 겹쳐서 쓰면 화면에 내용이 나타나지 않고 기록이 어긋날 수 있다. 화면을 닫은 뒤 음성을 쓴다.

## 도구와 알림

-   전용 에이전트는 도구를 전부 쓸 수 있다. 한 번의 호출은 약 10초 이내로 끊어 쓰라고 지시문에 적혀 있다.
-   도구 알림은 소요시간에 따라 셋으로 나뉜다.
    -   예상 4초 미만: "도구 호출로 확인 중입니다"처럼 짧게 알린다.
    -   예상 4초 이상: 예상 소요시간을 함께 말한다.
    -   연속 호출이 1분 이상 이어지면 남은 예상시간을 말하고 끝까지 진행할지 묻는다. 답은 음성으로 녹음해 판단한다.
-   연속 호출에서는 첫 알림만 재생한다. 이후 도구 알림 문장은 브리지가 버린다.
-   긴 설명이 필요하면 음성으로 길게 읽지 않는다. 핵심만 짧게 답하고 필요하면 문서로 만들어 줄지 묻는다. 문서 요청을 받으면 HTML 또는 마크다운 파일을 만든다.

## 상태

상태는 `$XDG_RUNTIME_DIR/secretary-agent`(없으면 `/tmp/secretary-agent`)에 파일로 남는다.

| 파일 | 내용 |
| --- | --- |
| `lock` | `flock` 잠금. 시작/완료/취소 전환을 한 번에 하나만 한다 |
| `pid` | 브리지 PID |
| `pi.pid` | RPC로 떠 있는 pi 프로세스 PID |
| `phase` | 현재 단계: recording, transcribing, thinking, speaking, answer-recording, idle |
| `start-recording` | 대기 중 시작 신호 표시. 브리지가 폴링으로 확인한다 |
| `stop-recording` | 완료 신호 표시. 브리지가 폴링으로 확인한다 |
| `notify` | 덮어쓸 dunst 알림 ID |
| `last.log` | 브리지 stderr |

세션 파일은 `~/.local/state/secretary-agent/sessions`에 고정 식별자로 저장된다.

## 의존

`parecord`, CrispASR 바이너리와 모델(`vocal`의 `libexec/setup.sh`로 준비), `pi-bolt` (없으면 `pi`로 대체 가능), `python-edge-tts`, `ffmpeg`, `paplay`, `xclip`, `flock`, `notify-send` (dunst).

전용 세션 지시문은 `libexec/system-prompt.md`에서 바꾼다.

## 구조

| 경로 | 역할 |
| --- | --- |
| `bin/secretary-agent` | 시작/완료/끼어들기/취소와 `tui attach|new` 진입점 |
| `libexec/bridge.py` | 녹음/전사/RPC/동적 재생 조율 |
| `libexec/system-prompt.md` | 전용 세션 지시문 |
| `install.sh` | `bin/*` → `~/.local/bin`, `libexec/*` → `~/.local/libexec/secretary-agent` |
| `uninstall.sh` | 링크 제거 (세션 파일은 유지) |
