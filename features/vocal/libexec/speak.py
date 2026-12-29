#!/usr/bin/env python3
"""speak 워커: 텍스트를 문장 단위로 나눠 합성하고 스트리밍으로 재생한다.

설계 경계 (브라우저 확장 적응 지점):
    plan()      텍스트 -> 구간 목록. 순수 함수이며 JSON으로 직렬화된다.
    EdgeBackend 구간 -> 오디오 바이트. 다른 엔진으로 교체할 지점이다.
    재생/파일   구간 오디오를 스피커나 파일로 보내는 지점이다.
확장은 이 세 경계 중 셋째 지점만 바꾸면 된다. 예: 네이티브 메시징 호스트가
--output으로 받은 mp3를 브라우저 확장에 넘긴다.
"""

import argparse
import asyncio
import hashlib
import json
import os
import re
import subprocess
import sys
import time
from collections.abc import AsyncIterator
from dataclasses import dataclass, field
from pathlib import Path

VOICE_EN = "en-US-AriaNeural"
VOICE_EN_FALLBACK = "en-US-EmmaMultilingualNeural"
VOICE_KO = "ko-KR-SunHiNeural"
VOICE_KO_FALLBACK = "ko-KR-InJoonNeural"
SAMPLE_RATE = 24000
CACHE_DIR = Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache") / "speak" / "edge"

# 한국어 음성으로 읽을 때 한글 발음 표기로 바꾸는 약어 사전.
KO_ABBREV = {
    "API": "에이피아이",
    "AI": "에이아이",
    "CPU": "씨피유",
    "CSS": "씨에스에스",
    "CTO": "씨티오",
    "CEO": "씨이오",
    "GPU": "지피유",
    "HTML": "에이치티엠엘",
    "HTTP": "에이치티티피",
    "HTTPS": "에이치티티피에스",
    "ID": "아이디",
    "IT": "아이티",
    "JSON": "제이슨",
    "OK": "오케이",
    "OS": "오에스",
    "PDF": "피디에프",
    "RAM": "램",
    "SQL": "에스큐엘",
    "SSH": "에스이에이치",
    "USB": "유에스비",
    "URL": "유알엘",
    "YAML": "얌",
}
LETTER_KO = {
    "A": "에이", "B": "비", "C": "씨", "D": "디", "E": "이", "F": "에프",
    "G": "지", "H": "에이치", "I": "아이", "J": "제이", "K": "케이",
    "L": "엘", "M": "엠", "N": "엔", "O": "오", "P": "피", "Q": "큐",
    "R": "알", "S": "에스", "T": "티", "U": "유", "V": "브이",
    "W": "더블유", "X": "엑스", "Y": "와이", "Z": "제트",
}
ABBREV_PROTECT = [
    "e.g.", "i.e.", "U.S.A.", "U.S.", "U.K.", "Mr.", "Mrs.", "Ms.",
    "Dr.", "Prof.", "Sr.", "Jr.", "vs.", "etc.", "Fig.", "No.",
]
DOT = "\x00"


@dataclass
class Segment:
    text: str
    lang: str  # "ko" 또는 "en"
    voice: str
    paragraph: int
    pause_after_ms: int = 220
    sentence_end: bool = field(default=False, repr=False)
    paragraph_end: bool = field(default=False, repr=False)

    def to_dict(self) -> dict:
        return {
            "text": self.text,
            "lang": self.lang,
            "voice": self.voice,
            "paragraph": self.paragraph,
            "pause_after_ms": self.pause_after_ms,
        }


def log(msg: str, t0: float) -> None:
    print(f"speak: {time.monotonic() - t0:.2f}s {msg}", file=sys.stderr, flush=True)


def hangulize_abbrev(text: str) -> str:
    def repl(m: re.Match) -> str:
        token = m.group(0)
        if token in KO_ABBREV:
            return KO_ABBREV[token]
        if token.isalpha() and len(token) <= 6:
            return " ".join(LETTER_KO[ch] for ch in token)
        return token

    return re.sub(r"\b[A-Z][A-Z0-9]{1,7}\b", repl, text)


def strip_markdown(text: str) -> str:
    text = re.sub(r"```.*?```|~~~.*?~~~", " ", text, flags=re.S)
    text = re.sub(r"!\[(.*?)\]\([^)]*\)", r"\1", text)
    text = re.sub(r"\[(.*?)\]\([^)]*\)", r"\1", text)
    text = re.sub(r"https?://\S+", " ", text)
    text = re.sub(r"<[^>]+>", " ", text)
    lines = []
    for line in text.splitlines():
        line = re.sub(r"^\s{0,3}#{1,6}\s+", "", line)
        line = re.sub(r"^\s*>\s?", "", line)
        line = re.sub(r"^\s*(?:[-*+]|\d+[.)])\s+", "", line)
        lines.append(line)
    text = "\n".join(lines)
    text = re.sub(r"(\*\*|__)(.*?)\1", r"\2", text, flags=re.S)
    text = re.sub(r"`([^`]*)`", r"\1", text)
    return text.replace("**", "").replace("__", "")


def protect_dots(text: str) -> str:
    for abbrev in ABBREV_PROTECT:
        text = text.replace(abbrev, abbrev.replace(".", DOT))
    text = re.sub(r"(\d)\.(\d)", rf"\1{DOT}\2", text)
    text = re.sub(r"\b([A-Z])\.", rf"\1{DOT}", text)
    return text


def split_sentences(paragraph: str) -> list[str]:
    text = protect_dots(paragraph.strip())
    parts: list[str] = []
    start = 0
    i = 0
    while i < len(text):
        if text[i] in ".!?":
            j = i + 1
            while j < len(text) and text[j] in ".!?":
                j += 1
            k = j
            while k < len(text) and text[k] in "\"'’”)]":
                k += 1
            if k >= len(text) or text[k].isspace():
                parts.append(text[start:k])
                start = k
                i = k
                continue
            i = j
            continue
        i += 1
    tail = text[start:]
    if tail.strip():
        parts.append(tail)
    return [p.replace(DOT, ".").strip() for p in parts if p.strip()]


EN_TOKEN = re.compile(r"^[(\[]?[A-Za-z][A-Za-z'’\-]*[.,!?;:)\]]*$")


def route_sentence(sentence: str) -> list[tuple[str, str]]:
    """문장을 언어 구간으로 나눈다. 긴 영어 구간만 분리하고 나머지는 문장 언어를 따른다."""
    hangul = len(re.findall(r"[\uac00-\ud7a3]", sentence))
    tokens = sentence.split()
    if hangul == 0:
        return [(sentence, "en")] if re.search(r"[A-Za-z]", sentence) else []
    is_en = [bool(EN_TOKEN.match(tok)) for tok in tokens]
    runs: list[tuple[int, int]] = []
    i = 0
    while i < len(tokens):
        if is_en[i]:
            j = i
            while j < len(tokens) and is_en[j]:
                j += 1
            if j - i >= 4:
                runs.append((i, j))
            i = j
        else:
            i += 1
    if not runs:
        return [(hangulize_abbrev(sentence), "ko")]
    out: list[tuple[str, str]] = []
    pos = 0
    for a, b in runs:
        if a > pos:
            out.append((hangulize_abbrev(" ".join(tokens[pos:a])), "ko"))
        out.append((" ".join(tokens[a:b]), "en"))
        pos = b
    if pos < len(tokens):
        out.append((hangulize_abbrev(" ".join(tokens[pos:])), "ko"))
    return [(text, lang) for text, lang in out if text.strip()]


def plan(text: str, voice_en: str = VOICE_EN, voice_ko: str = VOICE_KO) -> list[Segment]:
    """텍스트를 재생 구간 목록으로 바꾼다. 순수 함수이며 확장이 재사용할 경계이다."""
    voices = {"en": voice_en, "ko": voice_ko}
    text = re.sub(r"[ \t]+", " ", strip_markdown(text))
    segments: list[Segment] = []
    paragraphs = [p.strip() for p in re.split(r"\n\s*\n", text) if p.strip()]
    for p_idx, paragraph in enumerate(paragraphs):
        paragraph = re.sub(r"\s+", " ", paragraph).strip()
        sentences = split_sentences(paragraph)
        for s_idx, sentence in enumerate(sentences):
            routed = route_sentence(sentence)
            for r_idx, (seg_text, lang) in enumerate(routed):
                seg = Segment(seg_text, lang, voices[lang], p_idx)
                seg.sentence_end = r_idx == len(routed) - 1
                seg.paragraph_end = seg.sentence_end and s_idx == len(sentences) - 1
                if seg.paragraph_end:
                    seg.pause_after_ms = 650
                elif seg.sentence_end:
                    seg.pause_after_ms = 220
                else:
                    seg.pause_after_ms = 60
                segments.append(seg)
    return segments


class EdgeBackend:
    """구간 하나를 mp3 바이트로 합성한다. 엔진 교체 지점이다."""

    def __init__(self, rate_en_percent: int, rate_ko_percent: int, voice_en: str, voice_ko: str):
        import edge_tts  # 지연 임포트: --plan은 라이브러리 없이도 동작한다

        self._edge_tts = edge_tts
        self.rates = {
            "en": f"+{rate_en_percent}%" if rate_en_percent >= 0 else f"{rate_en_percent}%",
            "ko": f"+{rate_ko_percent}%" if rate_ko_percent >= 0 else f"{rate_ko_percent}%",
        }
        self.voices = {
            "en": list(dict.fromkeys([voice_en, VOICE_EN, VOICE_EN_FALLBACK])),
            "ko": list(dict.fromkeys([voice_ko, VOICE_KO, VOICE_KO_FALLBACK])),
        }

    def rate_for(self, seg: Segment) -> str:
        return self.rates[seg.lang]

    async def synthesize(self, seg: Segment) -> tuple[bytes, str]:
        last_error: Exception | None = None
        for voice in self.voices[seg.lang]:
            try:
                comm = self._edge_tts.Communicate(seg.text, voice, rate=self.rate_for(seg))
                data = bytearray()
                async for chunk in comm.stream():
                    if chunk["type"] == "audio":
                        data.extend(chunk["data"])
                if data:
                    return bytes(data), voice
                last_error = RuntimeError("빈 오디오")
            except Exception as exc:  # 음성 실패 시 다음 후보로 교체한다
                last_error = exc
        raise RuntimeError(f"합성 실패 ({seg.lang}): {last_error}")


def cache_path(seg: Segment, rate: str) -> Path:
    digest = hashlib.sha256(f"{seg.voice}|{rate}|{seg.text}".encode()).hexdigest()
    return CACHE_DIR / f"{digest}.mp3"


async def segment_audio(seg: Segment, backend: EdgeBackend, use_cache: bool, t0: float, idx: int, total: int | None) -> bytes:
    total_str = str(total) if total else "?"
    rate = backend.rate_for(seg)
    if use_cache:
        path = cache_path(seg, rate)
        if path.is_file() and path.stat().st_size > 0:
            log(f"구간 {idx}/{total_str} 캐시 사용 lang={seg.lang} rate={rate}", t0)
            return path.read_bytes()
    started = time.monotonic()
    data, voice = await backend.synthesize(seg)
    if voice != seg.voice:
        seg.voice = voice
    log(f"구간 {idx}/{total_str} 합성 완료 lang={seg.lang} voice={voice} rate={rate} {time.monotonic() - started:.2f}s", t0)
    if use_cache:
        path = cache_path(seg, rate)
        path.parent.mkdir(parents=True, exist_ok=True)
        tmp = path.with_suffix(".tmp")
        tmp.write_bytes(data)
        tmp.replace(path)
    return data


async def decode_pcm(mp3: bytes, children: set) -> bytes:
    proc = await asyncio.create_subprocess_exec(
        "ffmpeg", "-v", "error", "-i", "pipe:0",
        "-f", "s16le", "-ac", "1", "-ar", str(SAMPLE_RATE), "pipe:1",
        stdin=asyncio.subprocess.PIPE, stdout=asyncio.subprocess.PIPE,
        stderr=asyncio.subprocess.DEVNULL,
    )
    children.add(proc)
    try:
        out, _ = await proc.communicate(mp3)
        return out
    finally:
        children.discard(proc)


async def iterate_segments(segments: list[Segment]) -> AsyncIterator[Segment]:
    for seg in segments:
        yield seg


async def play_segments(segments: AsyncIterator[Segment], backend: EdgeBackend, use_cache: bool) -> None:
    t0 = time.monotonic()
    children: set = set()
    player = await asyncio.create_subprocess_exec(
        "paplay", "--raw", "--format=s16le", f"--rate={SAMPLE_RATE}", "--channels=1",
        stdin=asyncio.subprocess.PIPE, stdout=asyncio.subprocess.DEVNULL,
        stderr=asyncio.subprocess.DEVNULL,
    )
    children.add(player)
    queue: asyncio.Queue = asyncio.Queue(maxsize=2)
    errors: list[Exception] = []

    async def producer() -> None:
        idx = 0
        try:
            async for seg in segments:
                idx += 1
                data = await segment_audio(seg, backend, use_cache, t0, idx, None)
                await queue.put((seg, data))
        except Exception as exc:
            errors.append(exc)
            log(f"합성 중단: {exc}", t0)
        finally:
            await queue.put(None)

    async def consumer() -> None:
        first = True
        while True:
            item = await queue.get()
            if item is None:
                break
            seg, data = item
            pcm = await decode_pcm(data, children)
            if not pcm:
                continue
            player.stdin.write(pcm)
            await player.stdin.drain()
            if first:
                first = False
                log("첫 소리 재생 시작", t0)
            if seg.pause_after_ms > 0:
                silence = b"\x00\x00" * int(SAMPLE_RATE * seg.pause_after_ms / 1000)
                player.stdin.write(silence)
                await player.stdin.drain()

    prod = asyncio.create_task(producer())
    cons = asyncio.create_task(consumer())
    cancelled = False
    try:
        await asyncio.gather(prod, cons)
    except asyncio.CancelledError:
        cancelled = True
        prod.cancel()
        cons.cancel()
        raise
    finally:
        if cancelled:
            for proc in list(children):
                try:
                    proc.terminate()
                except ProcessLookupError:
                    pass
        else:
            # 정상 종료에서는 닫고 기다린다. 바로 죽이면 서버 버퍼에 남은 마지막 말이 잘린다.
            try:
                if player.stdin is not None:
                    player.stdin.close()
            except Exception:
                pass
            try:
                await asyncio.wait_for(player.wait(), timeout=15)
            except Exception:
                try:
                    player.terminate()
                except ProcessLookupError:
                    pass
                try:
                    await asyncio.wait_for(player.wait(), timeout=3)
                except Exception:
                    pass
            log("재생 완료", t0)
    if errors:
        raise errors[0]


async def save_segments(segments: list[Segment], backend: EdgeBackend, use_cache: bool, out) -> None:
    t0 = time.monotonic()
    chunks: list[bytes] = []
    for idx, seg in enumerate(segments, 1):
        chunks.append(await segment_audio(seg, backend, use_cache, t0, idx, len(segments)))
    data = b"".join(chunks)
    if out == "-":
        sys.stdout.buffer.write(data)
        sys.stdout.buffer.flush()
    else:
        Path(out).write_bytes(data)
    log(f"파일 저장 완료 {len(data)}바이트", t0)


def cleanup_state() -> None:
    # 새 재생이 이미 시작됐으면 그 상태를 지우지 않는다.
    state_dir = Path(os.environ.get("XDG_RUNTIME_DIR") or "/tmp") / "speak"
    for name in ("pid", "notify"):
        path = state_dir / name
        try:
            if name == "pid" and path.read_text().strip() != str(os.getpid()):
                continue
            path.unlink(missing_ok=True)
        except OSError:
            pass


def notify(notify_id: str | None, message: str, timeout_ms: int = 2000) -> None:
    if not notify_id:
        return
    try:
        subprocess.run(
            ["notify-send", "-r", notify_id, "-t", str(timeout_ms), "Speak", message],
            check=False, timeout=5,
        )
    except Exception:
        pass


def main() -> int:
    parser = argparse.ArgumentParser(description="텍스트를 문장 단위로 합성해 재생한다")
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--text")
    group.add_argument("--file")
    group.add_argument("--stdin", action="store_true")
    parser.add_argument("--plan", action="store_true", help="구간 계획 JSON만 출력한다")
    parser.add_argument("--output", help="재생 대신 mp3 파일로 저장한다. -는 표준 출력이다")
    parser.add_argument("--rate", type=int, default=None, help="두 언어 속도 증감 퍼센트 (언어별 옵션이 우선)")
    parser.add_argument("--rate-en", type=int, default=None, help="영어 속도 증감 퍼센트 (기본 +10)")
    parser.add_argument("--rate-ko", type=int, default=None, help="한국어 속도 증감 퍼센트 (기본 +20)")
    parser.add_argument("--voice-en", default=VOICE_EN)
    parser.add_argument("--voice-ko", default=VOICE_KO)
    parser.add_argument("--no-cache", action="store_true")
    parser.add_argument("--delete-input", action="store_true", help="입력 파일을 읽은 뒤 지운다")
    parser.add_argument("--notify-id")
    parser.add_argument("--setsid", action="store_true", help="자기 프로세스 그룹으로 분리한다 (래퍼용)")
    args = parser.parse_args()

    if args.setsid:
        try:
            os.setsid()
        except OSError:
            pass

    if args.text is not None:
        text = args.text
    elif args.file:
        text = Path(args.file).read_text(encoding="utf-8", errors="replace")
        if args.delete_input:
            Path(args.file).unlink(missing_ok=True)
    else:
        text = sys.stdin.buffer.read().decode("utf-8", errors="replace")

    segments = plan(text, args.voice_en, args.voice_ko)
    if args.plan:
        print(json.dumps({"backend": "edge", "segments": [s.to_dict() for s in segments]},
                           ensure_ascii=False, indent=2))
        return 0
    if not segments:
        print("speak: 읽을 텍스트가 없습니다", file=sys.stderr)
        notify(args.notify_id, "Error: no text to speak", 3000)
        return 2

    rate_en = args.rate_en if args.rate_en is not None else (args.rate if args.rate is not None else 10)
    rate_ko = args.rate_ko if args.rate_ko is not None else (args.rate if args.rate is not None else 20)
    try:
        backend = EdgeBackend(rate_en, rate_ko, args.voice_en, args.voice_ko)
    except ImportError:
        print("speak: edge_tts 라이브러리가 없습니다. python-edge-tts 패키지를 설치하세요", file=sys.stderr)
        notify(args.notify_id, "Error: edge_tts missing", 5000)
        return 1

    try:
        if args.output:
            asyncio.run(save_segments(segments, backend, not args.no_cache, args.output))
        else:
            asyncio.run(play_segments(iterate_segments(segments), backend, not args.no_cache))
    except KeyboardInterrupt:
        return 130
    except Exception as exc:
        print(f"speak: 실패: {exc}", file=sys.stderr)
        if not args.output:
            cleanup_state()
        notify(args.notify_id, f"Error: {exc}"[:220], 5000)
        return 1
    if not args.output:
        cleanup_state()
    notify(args.notify_id, "Done", 1500)
    return 0


if __name__ == "__main__":
    sys.exit(main())
