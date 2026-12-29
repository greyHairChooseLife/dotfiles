# vocal

음성을 녹음해 텍스트로 옮긴다. `vocal`로 녹음을 시작하고, 다시 실행하면 녹음을 마치고 전사한다.
`vocal cancel`은 진행 중인 녹음/전사를 취소한다.

-   `bin/vocal`: 진입점 (zsh). 녹음은 `parecord`(PulseAudio), 전사는 CrispASR(Cohere Transcribe 2 Nano GGUF)
-   `libexec/setup.sh`: 엔진 + 모델 다운로드 (최초 1회)

i3에서 `$mod+i`(시작/완료), `$mod+Shift+i`(취소)로 호출한다.

## speak (텍스트 → 음성)

읽으면서 듣기 위한 전역 합성 명령이다. 문장 단위로 합성하고 합성이 끝나기 전에 재생을 시작하며, 다음 문장을 미리 합성해 둔다.

```sh
speak                  # 클립보드 읽어 주기
echo '문장입니다.' | speak -   # 표준 입력
speak --file note.txt  # 파일
speak cancel           # 즉시 중단
i3: $mod+o / $mod+Shift+o
```

-   `bin/speak`: 진입점 (zsh). 클립보드/인자/표준 입력을 받아 워커를 띄우고 상태와 취소와 알림을 맡는다
-   `libexec/speak.py`: 문장 분할과 언어 라우팅과 Edge 합성과 재생 파이프라인
-   합성은 `python-edge-tts`를 쓰고 재생은 `paplay` 원시 PCM을 쓴다. 합성한 문장은 캐시(`~/.cache/speak/edge`)에 두고 다시 재생할 때 재사용한다
-   합성이 실패하면 같은 언어의 대체 음성으로 한 번 더 시도한다
-   `--plan`은 소리 없이 구간 계획 JSON만 출력한다. `--output F`는 재생 대신 mp3 파일로 저장한다
-   속도는 영어가 기본 +10%, 한국어가 기본 +20%(1.2배)이다. `--rate N`은 두 언어 공통값이고 `--rate-en`, `--rate-ko`가 우선한다. 음성 교체는 `--voice-en`, `--voice-ko`로 한다

### 확장 적응 경계

브라우저 확장이 같은 파이프라인을 재사용할 때 바꾸는 지점은 셋뿐이다.

-   `plan(text)`: 텍스트를 구간 목록으로 바꾸는 순수 함수. 확장은 이 규칙을 자바스크립트로 옮기거나 `--plan` JSON을 읽는다
-   `EdgeBackend.synthesize(segment)`: 구간을 오디오 바이트로 바꾸는 지점. Azure나 BreezeBlue나 로컬 엔진으로 교체한다
-   재생/저장 지점: 지금은 `paplay` 재생과 mp3 파일 저장이다. 확장은 네이티브 메시징 호스트가 `--output`으로 받은 mp3를 확장으로 넘기는 방식으로 붙는다

구간 JSON 형식은 `text`, `lang`, `voice`, `paragraph`, `pause_after_ms`이다.

상태는 `$XDG_RUNTIME_DIR/speak`에 `lock`, `pid`, `notify`, `last.log`를 남긴다. 취소하면 합성과 재생 프로세스 그룹을 함께 종료한다.

의존은 재생 경로만 추가된다: `paplay`, `ffmpeg`, `python-edge-tts`.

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
`speak`는 여기에 `paplay`, `ffmpeg`, `python-edge-tts`가 추가로 필요하다.

엔진은 C++ 바이너리라 Python venv가 필요 없다.

## 이전 엔진

faster-whisper 로컬 전사와 OpenAI API 모드는 Nano 전환 때 제거했다.
git history에서 복원할 수 있다 (`libexec/python/`, `MODE=`).

## 구조

| 경로 | 역할 |
| --- | --- |
| `bin/vocal` | 녹음/전사/취소 진입점 |
| `bin/speak` | 합성/재생/취소 진입점 |
| `libexec/setup.sh` | 엔진/모델 다운로드 |
| `libexec/speak.py` | 문장 분할/언어 라우팅/Edge 합성/재생 워커 |
| `install.sh` | `bin/*` → `~/.local/bin`, `libexec/*` → `~/.local/libexec/vocal` |
| `uninstall.sh` | 링크 제거 (다운로드한 엔진/모델은 유지) |
