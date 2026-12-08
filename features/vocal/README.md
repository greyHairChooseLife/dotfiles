# vocal

음성을 녹음해 텍스트로 옮긴다. `vocal`로 녹음을 시작하고, 다시 실행하면 녹음을 마치고 전사한다.
`vocal cancel`은 진행 중인 녹음/전사를 취소한다.

-   `bin/vocal`: 진입점 (zsh). 녹음은 `parecord`(PulseAudio), 전사는 CrispASR(Cohere Transcribe 2 Nano GGUF)
-   `libexec/setup.sh`: 엔진 + 모델 다운로드 (최초 1회)

i3에서 `$mod+i`(시작/완료), `$mod+Shift+i`(취소)로 호출한다.

## 준비 (최초 1회)

```sh
# 엔진 + 모델 다운로드 (q8_0 약 504MB, 권장)
~/.local/libexec/vocal/setup.sh
# 더 작고 빠른 쪽을 원하면: ~/.local/libexec/vocal/setup.sh q4_k
```

## 상태

상태는 `$XDG_RUNTIME_DIR/vocal`(없으면 `/tmp/vocal`)에 파일로 남는다. 프로세스 이름으로 상태를 추측하지 않는다.

| 파일 | 내용 |
| --- | --- |
| `lock` | `flock` 잠금. 시작/종료 전환을 한 번에 하나만 한다 |
| `pid`, `wav` | 녹음 중인 `parecord`의 PID와 wav 경로 (`rec-XXXXXXXX.wav`) |
| `transcribing` | 전사 중인 wav 경로 |
| `notify` | 덮어쓸 dunst 알림 ID |
| `cancel` | `vocal cancel` 표시. 전사 인스턴스가 오류 알림을 내지 않게 한다 |
| `recorder.log`, `last.log` | 녹음기/전사기 stderr. 실패 알림에 마지막 줄이 나온다 |

세션마다 wav 이름이 다르므로, 전사 중에 새 녹음을 시작해도 이전 작업이 새 파일을 지우지 않는다.

## 설정

`bin/vocal` 상단의 `VOCAL_LANG="ko"`, `VOCAL_MODE="clean"`에서 바꾼다.
짧은 받아쓰기(4초 미만)는 자동 감지 오차가 크므로 언어를 명시하는 쪽이 낫다.
`clean`은 추임새를 지운 받아쓰기용, `verbatim`은 그대로 옮긴다.
`models/`에는 gguf를 하나만 둔다. quant를 바꾸려면 기존 파일을 지우고
`setup.sh <quant>`를 다시 실행한다.

## 의존

`parecord`(PulseAudio 또는 pipewire-pulse), `flock`(util-linux), `python3`, `notify-send`(dunst), `xclip`.

엔진은 C++ 바이너리라 Python venv가 필요 없다.

## 이전 엔진

faster-whisper 로컬 전사와 OpenAI API 모드는 Nano 전환 때 제거했다.
git history에서 복원할 수 있다 (`libexec/python/`, `MODE=`).

## 구조

| 경로 | 역할 |
| --- | --- |
| `bin/vocal` | 녹음/전사/취소 진입점 |
| `libexec/setup.sh` | 엔진/모델 다운로드 |
| `install.sh` | `bin/*` → `~/.local/bin`, `libexec/*` → `~/.local/libexec/vocal` |
| `uninstall.sh` | 링크 제거 (다운로드한 엔진/모델은 유지) |
