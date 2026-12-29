#!/usr/bin/env python3
"""secretary-agent 브리지: 녹음 -> 전사 -> 전용 pi 세션 -> 동적 음성 재생.

pi는 RPC 모드로 프로세스를 오래 살린 채 JSON 명령과 이벤트를 주고받는다.
응답 조각(text_delta)을 문장 단위로 모아 speak 재생 큐에 넘긴다.
"""

import argparse
import asyncio
import importlib.util
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from pathlib import Path

SECRETARY_DIR = Path(__file__).resolve().parents[1]
FEATURES_DIR = Path(__file__).resolve().parents[2]
VOCAL_LIBEXEC = FEATURES_DIR / "vocal" / "libexec"
CRISPASR = Path(os.environ.get("SECRETARY_CRISPASR") or Path.home() / ".local/libexec/vocal/crispasr")
MODEL_GLOB = Path(os.environ.get("SECRETARY_MODEL_DIR") or Path.home() / ".local/libexec/vocal/models")
STATE_DIR = Path(os.environ.get("XDG_RUNTIME_DIR") or "/tmp") / "secretary-agent"
STATE_HOME_DIR = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state") / "secretary-agent"
SESSION_DIR = STATE_HOME_DIR / "sessions"
SESSION_ID_FILE = STATE_HOME_DIR / "current-session"
SYSTEM_PROMPT_FILE = Path(__file__).resolve().parent / "system-prompt.md"
AGENT_MODEL = os.environ.get("SECRETARY_AGENT_MODEL") or "opencode-go/muse-ember-1.1:xhigh"


def load_speak():
    path = VOCAL_LIBEXEC / "speak.py"
    spec = importlib.util.spec_from_file_location("speakmod", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


sys.dont_write_bytecode = True  # 공용 폴더에 캐시가 생기면 설치 상태 검사가 깨진다
speak = load_speak()


def agent_bin() -> str:
    """에이전트 바이너리. 환경변수가 우선하고, 없으면 pi-bolt를 pi보다 먼저 찾는다."""
    configured = os.environ.get("SECRETARY_AGENT_BIN")
    if configured:
        return configured
    found = shutil.which("pi-bolt") or shutil.which("pi")
    if not found:
        raise RuntimeError("pi-bolt나 pi가 PATH에 없습니다")
    return found


def current_session_id() -> str:
    try:
        sid = SESSION_ID_FILE.read_text(encoding="utf-8").strip()
    except OSError:
        return "secretary-agent"
    return sid if re.fullmatch(r"[A-Za-z0-9._-]+", sid) else "secretary-agent"


def session_exists(session_id: str) -> bool:
    return any(SESSION_DIR.glob(f"*_{session_id}.jsonl"))


def log(msg: str) -> None:
    print(f"secretary-agent: {msg}", file=sys.stderr, flush=True)


def notify(notify_id: str | None, message: str, timeout_ms: int = 0, *, highlight: bool = False) -> None:
    if not notify_id:
        return
    argv = ["notify-send", "-r", notify_id, "-t", str(timeout_ms)]
    if highlight:
        argv += ["-h", "string:bgcolor:#ffcc00", "-h", "string:fgcolor:#333342"]
    argv += ["Secretary", message]
    try:
        subprocess.run(argv, check=False, timeout=5)
    except Exception:
        pass


def write_phase(phase: str) -> None:
    STATE_DIR.mkdir(parents=True, exist_ok=True)
    tmp = STATE_DIR / "phase.tmp"
    tmp.write_text(phase)
    tmp.replace(STATE_DIR / "phase")


def pop_complete_sentences(buffer: str) -> tuple[list[str], str]:
    """문장부호 뒤 공백이나 줄바꿈이 확인된 문장만 꺼낸다."""
    protected = speak.protect_dots(buffer)
    out: list[str] = []
    start = 0
    i = 0
    n = len(protected)
    while i < n:
        ch = protected[i]
        if ch in ".!?":
            j = i + 1
            while j < n and protected[j] in ".!?":
                j += 1
            k = j
            while k < n and protected[k] in "\"'’”)]":
                k += 1
            if k < n and protected[k].isspace():
                sentence = protected[start:k].strip()
                if sentence:
                    out.append(sentence.replace(speak.DOT, "."))
                start = k
                i = k
                continue
            i = j
            continue
        if ch == "\n":
            sentence = protected[start:i].strip()
            if sentence:
                out.append(sentence.replace(speak.DOT, "."))
            start = i + 1
        i += 1
    return out, buffer[start:]


class SentenceGate:
    """응답 조각을 완성된 문장 단위로 꺼낸다. 도구 시작 시점에는 남은 조각을 내보낸다."""

    def __init__(self) -> None:
        self.reset()

    def reset(self) -> None:
        self.buf = ""

    def feed(self, delta: str) -> list[str]:
        self.buf += delta
        sentences, remainder = pop_complete_sentences(self.buf)
        self.buf = remainder
        return sentences

    def flush(self) -> list[str]:
        text = self.buf
        self.buf = ""
        return speak.split_sentences(text) if text.strip() else []


class Bridge:
    def __init__(self, notify_id: str | None, ask_after_sec: float):
        self.notify_id = notify_id
        self.ask_after_sec = ask_after_sec
        self.backend = speak.EdgeBackend(10, 20, speak.VOICE_EN, speak.VOICE_KO)
        self.seg_queue: asyncio.Queue = asyncio.Queue()
        self.gate = SentenceGate()
        self.pi_proc: asyncio.subprocess.Process | None = None
        self.pi_stdin_lock = asyncio.Lock()
        self.pending: dict[str, asyncio.Future] = {}
        self.request_seq = 0
        self.settled = asyncio.Event()
        self.reader_error: Exception | None = None
        self.active_tools: dict[str, float] = {}
        self.first_tool_at: float | None = None
        self.asked = False
        self.stop_requested = False
        self.emitted_any = False
        self.tool_notice_spoken = False
        self.suppress_expected_next = False
        self.progress_texts: list[str] = []
        self.reader_task: asyncio.Task | None = None

    # --- 녹음과 전사 ---
    async def record_and_transcribe(self, kind: str) -> str:
        if kind == "prompt" and os.environ.get("SECRETARY_PROMPT_TEXT"):
            write_phase("recording")
            await asyncio.sleep(0.2)
            return os.environ["SECRETARY_PROMPT_TEXT"]
        if kind == "answer" and os.environ.get("SECRETARY_ANSWER_TEXT"):
            write_phase("answer-recording")
            await asyncio.sleep(0.2)
            return os.environ["SECRETARY_ANSWER_TEXT"]
        write_phase("recording" if kind == "prompt" else "answer-recording")
        notify(self.notify_id, "Listening...", highlight=True)
        STATE_DIR.mkdir(parents=True, exist_ok=True)
        stop_flag = STATE_DIR / "stop-recording"
        stop_flag.unlink(missing_ok=True)
        fd, wav_name = tempfile.mkstemp(prefix=f"rec-{kind}-", suffix=".wav", dir=STATE_DIR)
        os.close(fd)
        recorder = await asyncio.create_subprocess_exec(
            "parecord", "--channels=1", "--rate=16000", "--file-format=wav", wav_name,
            stdout=asyncio.subprocess.DEVNULL, stderr=asyncio.subprocess.DEVNULL,
        )
        log(f"녹음 시작 ({kind})")
        while recorder.returncode is None:
            if stop_flag.exists():
                stop_flag.unlink(missing_ok=True)
                recorder.terminate()
                break
            await asyncio.sleep(0.1)
        try:
            await asyncio.wait_for(recorder.wait(), timeout=5)
        except Exception:
            recorder.kill()
        write_phase("transcribing")
        notify(self.notify_id, "Transcribing...")
        try:
            text = await self.transcribe(wav_name)
        finally:
            Path(wav_name).unlink(missing_ok=True)
        log(f"전사 완료: {text[:80]}")
        return text

    async def transcribe(self, wav_name: str) -> str:
        models = sorted(MODEL_GLOB.glob("cohere-transcribe-2-nano-*.gguf"))
        if not models:
            raise RuntimeError("전사 모델이 없습니다. vocal setup을 먼저 실행하세요")
        proc = await asyncio.create_subprocess_exec(
            str(CRISPASR), "-m", str(models[0]), "-f", wav_name, "-l", "auto",
            "--transcript-mode", "clean",
            stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.DEVNULL,
        )
        out, _ = await asyncio.wait_for(proc.communicate(), timeout=180)
        lines = [ln.strip() for ln in out.decode("utf-8", errors="replace").splitlines()
                 if ln.strip() and not ln.startswith("crispasr:")]
        return " ".join(lines).strip()

    # --- pi RPC ---
    def tui_open(self) -> bool:
        try:
            pid = int((STATE_HOME_DIR / "tui.pid").read_text().strip())
            os.kill(pid, 0)
        except (OSError, ValueError):
            return False
        return True

    async def start_pi(self) -> None:
        if self.tui_open():
            raise RuntimeError("세션을 화면으로 열고 있습니다. 닫은 뒤 사용하세요")
        SESSION_DIR.mkdir(parents=True, exist_ok=True)
        system_prompt = SYSTEM_PROMPT_FILE.read_text(encoding="utf-8")
        pi_bin = agent_bin()
        session_id = current_session_id()
        cmd = [
            pi_bin, "--mode", "rpc",
            "--session-id", session_id,
            "--session-dir", str(SESSION_DIR),
            "--system-prompt", system_prompt,
        ]
        # 모델(:xhigh 포함)은 새 세션을 만들 때만 넘긴다. 재개할 때 넘기면
        # 세션 파일에 저장된 모델과 thinking level을 덮어 버린다.
        if not session_exists(session_id):
            cmd += ["--model", AGENT_MODEL]
        cmd += ["--auto-approve"]
        self.pi_proc = await asyncio.create_subprocess_exec(
            *cmd,
            stdin=asyncio.subprocess.PIPE, stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.DEVNULL,
            cwd=str(Path.home()), start_new_session=True,
        )
        (STATE_DIR / "pi.pid").write_text(str(self.pi_proc.pid))
        log(f"에이전트 시작 ({pi_bin}) pid={self.pi_proc.pid}")

    async def pi_send(self, obj: dict, wait: bool = True):
        self.request_seq += 1
        req_id = obj.get("id") or f"req-{self.request_seq}"
        obj["id"] = req_id
        future: asyncio.Future = asyncio.get_running_loop().create_future()
        self.pending[req_id] = future
        async with self.pi_stdin_lock:
            self.pi_proc.stdin.write((json.dumps(obj, ensure_ascii=False) + "\n").encode())
            await self.pi_proc.stdin.drain()
        if wait:
            return await future
        return None

    async def pi_close(self) -> None:
        if self.pi_proc is None:
            return
        try:
            if self.pi_proc.stdin is not None:
                self.pi_proc.stdin.close()
            await asyncio.wait_for(self.pi_proc.wait(), timeout=5)
        except Exception:
            try:
                os.killpg(self.pi_proc.pid, signal.SIGTERM)
                await asyncio.wait_for(self.pi_proc.wait(), timeout=3)
            except Exception:
                pass
        (STATE_DIR / "pi.pid").unlink(missing_ok=True)

    # --- 음성 큐 ---
    @staticmethod
    def _is_tool_notice(sentence: str) -> bool:
        return re.fullmatch(r"도구 호출로 확인 중입니다\.?", sentence.strip()) is not None

    @staticmethod
    def _is_expected_notice(sentence: str) -> bool:
        return re.fullmatch(r"예상 소요시간 \d+초입니다\.?", sentence.strip()) is not None

    async def emit(self, sentences: list[str], progress: bool = False) -> None:
        # 연속 도구 호출에서는 첫 알림만 재생한다. 이후 알림 문장과 예상시간 문장은 버린다.
        for sentence in sentences:
            if not sentence.strip():
                continue
            if progress:
                if self.tool_notice_spoken:
                    continue
            elif self._is_tool_notice(sentence):
                if self.tool_notice_spoken:
                    self.suppress_expected_next = True
                    continue
                self.tool_notice_spoken = True
            elif self.suppress_expected_next:
                self.suppress_expected_next = False
                if self._is_expected_notice(sentence):
                    continue
            self.emitted_any = True
            self.progress_texts.append(sentence)
            segments = speak.plan(sentence)
            if segments:
                segments[-1].pause_after_ms = 220
            for seg in segments:
                await self.seg_queue.put(seg)
        if progress and sentences:
            self.tool_notice_spoken = True

    async def seg_source(self):
        while True:
            seg = await self.seg_queue.get()
            if seg is None:
                break
            yield seg

    # --- 이벤트 처리 ---
    async def handle_event(self, rec: dict) -> None:
        rtype = rec.get("type")
        if rtype == "message_start":
            if (rec.get("message") or {}).get("role") == "assistant":
                self.gate.reset()
        elif rtype == "message_update":
            event = rec.get("assistantMessageEvent") or {}
            if event.get("type") == "text_delta":
                await self.emit(self.gate.feed(event.get("delta", "")))
        elif rtype == "tool_execution_start":
            await self.on_tool_start(rec)
        elif rtype == "tool_execution_end":
            self.active_tools.pop(rec.get("toolCallId"), None)
        elif rtype == "message_end":
            await self.emit(self.gate.flush())
        elif rtype == "agent_settled":
            await self.emit(self.gate.flush())
            self.settled.set()

    async def on_tool_start(self, rec: dict) -> None:
        tool_id = rec.get("toolCallId") or f"tool-{len(self.active_tools)}"
        self.active_tools[tool_id] = time.monotonic()
        if self.first_tool_at is None:
            self.first_tool_at = time.monotonic()
        sentences = self.gate.flush()
        if sentences:
            await self.emit(sentences, progress=True)
        elif not self.emitted_any and not self.tool_notice_spoken:
            await self.emit(["도구 호출로 확인 중입니다."])
        self.gate.reset()
        log(f"도구 시작 {rec.get('toolName')}")

    async def reader_loop(self) -> None:
        assert self.pi_proc is not None and self.pi_proc.stdout is not None
        try:
            while True:
                line = await self.pi_proc.stdout.readline()
                if not line:
                    break
                text = line.decode("utf-8", errors="replace").strip()
                if not text:
                    continue
                try:
                    rec = json.loads(text)
                except json.JSONDecodeError:
                    continue
                if rec.get("type") == "response":
                    future = self.pending.pop(rec.get("id"), None)
                    if future is not None and not future.done():
                        future.set_result(rec)
                    continue
                await self.handle_event(rec)
        except Exception as exc:
            self.reader_error = exc
        finally:
            self.settled.set()

    # --- 긴 도구 작업 확인 ---
    def expected_seconds(self) -> int | None:
        found = re.findall(r"(\d+)\s*초", " ".join(self.progress_texts))
        return int(found[-1]) if found else None

    async def ask_flow(self, elapsed: float) -> None:
        assert self.pi_proc is not None
        expected = self.expected_seconds()
        if expected is not None:
            remaining = max(expected - int(elapsed), 1)
            question = f"남은 예상시간 {remaining}초, 끝까지 진행할까요?"
        else:
            question = "아직 끝나지 않았습니다. 끝까지 진행할까요?"
        log(f"긴 작업 확인: {question}")
        try:
            os.killpg(self.pi_proc.pid, signal.SIGSTOP)
        except ProcessLookupError:
            return
        try:
            await self.emit([question])
            await asyncio.sleep(min(10.0, len(question) / 6 + 2.0))
            answer = await self.record_and_transcribe("answer")
            log(f"확인 응답: {answer}")
            if classify_stop(answer):
                self.stop_requested = True
                os.killpg(self.pi_proc.pid, signal.SIGCONT)
                await self.pi_send({"type": "clear_queue"})
                await self.pi_send({"type": "abort"})
                await self.emit(["중단했습니다."])
            else:
                os.killpg(self.pi_proc.pid, signal.SIGCONT)
        except Exception as exc:
            log(f"확인 흐름 오류, 계속 진행: {exc}")
            try:
                os.killpg(self.pi_proc.pid, signal.SIGCONT)
            except ProcessLookupError:
                pass

    async def watchdog(self) -> None:
        while not self.settled.is_set():
            await asyncio.sleep(0.5)
            if self.asked or self.first_tool_at is None:
                continue
            elapsed = time.monotonic() - self.first_tool_at
            if elapsed >= self.ask_after_sec:
                self.asked = True
                await self.ask_flow(elapsed)

    # --- 한 턴 실행. pi 프로세스는 턴이 끝나도 살려 둔다 ---
    async def run_turn(self, prompt_text: str) -> int:
        self.settled.clear()
        self.gate.reset()
        self.active_tools.clear()
        self.first_tool_at = None
        self.asked = False
        self.stop_requested = False
        self.emitted_any = False
        self.tool_notice_spoken = False
        self.suppress_expected_next = False
        self.progress_texts = []
        self.reader_error = None
        write_phase("thinking")
        notify(self.notify_id, "Thinking...", highlight=True)
        player_task = asyncio.create_task(
            speak.play_segments(self.seg_source(), self.backend, use_cache=True)
        )
        if self.pi_proc is None or self.pi_proc.returncode is not None:
            self.pi_proc = None
            await self.start_pi()
            self.reader_task = asyncio.create_task(self.reader_loop())
        watchdog_task = asyncio.create_task(self.watchdog())
        try:
            await self.pi_send({"type": "prompt", "message": prompt_text})
            write_phase("speaking")
            await self.settled.wait()
            await self.emit(self.gate.flush())
        finally:
            watchdog_task.cancel()
            await self.seg_queue.put(None)
            try:
                await player_task
            except Exception as exc:
                log(f"재생 오류: {exc}")
                self.reader_error = self.reader_error or exc
        if self.reader_error is not None:
            raise self.reader_error
        return 0

    async def wait_for_start(self, timeout_sec: float) -> bool:
        flag = STATE_DIR / "start-recording"
        flag.unlink(missing_ok=True)
        deadline = time.monotonic() + timeout_sec if timeout_sec > 0 else None
        while deadline is None or time.monotonic() < deadline:
            if flag.exists():
                flag.unlink(missing_ok=True)
                return True
            await asyncio.sleep(0.25)
        return False


def classify_stop(answer: str) -> bool:
    text = answer.lower()
    stop_phrases = ["하지 마", "하지마", "그만", "중지", "멈춰", "멈추어", "멈춰줘", "취소", "아니오", "안 돼", "안돼", "잠깐", "stop", "cancel"]
    if any(phrase in text for phrase in stop_phrases):
        return True
    continue_words = ["계속", "진행", "응", "네", "그래", "좋아", "yes", "continue", "go ahead", "keep going"]
    return not any(word in text for word in continue_words)


def cleanup_state() -> None:
    pid_file = STATE_DIR / "pid"
    try:
        if pid_file.read_text().strip() != str(os.getpid()):
            return
    except OSError:
        return
    for name in ("pid", "phase", "pi.pid", "notify", "stop-recording", "start-recording"):
        (STATE_DIR / name).unlink(missing_ok=True)


async def amain(args) -> int:
    STATE_DIR.mkdir(parents=True, exist_ok=True)
    (STATE_DIR / "pid").write_text(str(os.getpid()))
    bridge = Bridge(args.notify_id, args.ask_after_sec)
    try:
        first = True
        while True:
            if args.text is not None and first:
                prompt_text = args.text
            elif first:
                prompt_text = await bridge.record_and_transcribe("prompt")
            else:
                write_phase("idle")
                if not await bridge.wait_for_start(args.idle_timeout_sec):
                    log("유휴 시간 초과로 종료한다")
                    return 0
                prompt_text = await bridge.record_and_transcribe("prompt")
            first = False
            if not prompt_text.strip():
                notify(args.notify_id, "Error: no speech recognized", 3000)
                if args.once:
                    return 2
                continue
            try:
                # xclip은 클립보드 소유자로 남는 자식을 fork한다. 출력 파이프를 물려주면 부모가 끝나도 파이프가 열린다.
                subprocess.run(
                    ["xclip", "-selection", "clipboard"], input=prompt_text.encode(),
                    stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                    check=False, timeout=5,
                )
            except Exception:
                pass
            await bridge.run_turn(prompt_text)
            notify(args.notify_id, "Done", 1500)
            if args.once:
                return 0
    except Exception as exc:
        log(f"실패: {exc}")
        notify(args.notify_id, f"Error: {exc}"[:220], 5000)
        return 1
    finally:
        await bridge.pi_close()
        if bridge.reader_task is not None:
            bridge.reader_task.cancel()
        cleanup_state()


def main() -> int:
    parser = argparse.ArgumentParser(description="녹음부터 응답 재생까지 조율한다")
    parser.add_argument("--text", help="녹음 대신 이 텍스트를 질문으로 쓴다 (시험용)")
    parser.add_argument("--notify-id")
    parser.add_argument("--setsid", action="store_true")
    parser.add_argument("--ask-after-sec", type=float,
                        default=float(os.environ.get("SECRETARY_ASK_AFTER_SEC", "60")))
    parser.add_argument("--idle-timeout-sec", type=float,
                        default=float(os.environ.get("SECRETARY_IDLE_TIMEOUT_SEC", "1800")),
                        help="대기 상태에서 이 시간 동안 시작 신호가 없으면 종료한다. 0은 무제한")
    parser.add_argument("--once", action="store_true", help="한 턴만 하고 종료한다")
    args = parser.parse_args()
    if args.setsid:
        try:
            os.setsid()
        except OSError:
            pass
    try:
        code = asyncio.run(amain(args))
    except KeyboardInterrupt:
        return 130
    return code


if __name__ == "__main__":
    sys.exit(main())
