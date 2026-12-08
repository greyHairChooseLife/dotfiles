#!/bin/bash
# vocal 엔진 설치: CrispASR 바이너리 + Cohere Nano GGUF 모델을 내려받는다.
#   setup.sh [quant]
#   quant: q8_0(기본, 권장) | q4_k(최소/최고속) | q6_k | q5_k | f16
#
# 저장 위치: ~/.local/libexec/vocal/{crispasr,models/}
# 저장소에는 큰 파일을 두지 않는다. quant를 바꾸려면 models/ 안의
# 기존 gguf를 지우고 다시 실행한다.
set -euo pipefail

QUANT="${1:-q8_0}"
DEST="$HOME/.local/libexec/vocal"
MODEL_DIR="$DEST/models"

case "$QUANT" in
    q8_0) FILE="cohere-transcribe-2-nano-q8_0.gguf" ;; # 504MB, 권장
    q4_k) FILE="cohere-transcribe-2-nano-q4_k.gguf" ;; # 284MB, 최소
    q6_k) FILE="cohere-transcribe-2-nano-q6_k.gguf" ;; # 398MB
    q5_k) FILE="cohere-transcribe-2-nano-q5_k.gguf" ;; # 339MB
    f16)  FILE="cohere-transcribe-2-nano-f16.gguf" ;;  # 919MB, 참조용
    *) echo "unknown quant: $QUANT (q8_0|q4_k|q6_k|q5_k|f16)" >&2; exit 1 ;;
esac

command -v curl >/dev/null || { echo "curl not found" >&2; exit 1; }
grep -q avx2 /proc/cpuinfo || { echo "CPU lacks AVX2, CrispASR prebuilt will not run" >&2; exit 1; }

mkdir -p "$MODEL_DIR"

# 1. CrispASR 바이너리 (이미 있으면 건너뛴다)
if [ -x "$DEST/crispasr" ]; then
    echo "[ok] crispasr already present"
else
    echo "[dl] CrispASR (linux x86_64)..."
    TMP="$(mktemp -d)"
    trap 'rm -rf "$TMP"' EXIT
    curl -fL -o "$TMP/crispasr.tar.gz" \
        "https://github.com/CrispStrobe/CrispASR/releases/latest/download/crispasr-linux-x86_64.tar.gz"
    tar xzf "$TMP/crispasr.tar.gz" -C "$TMP"
    BIN="$(find "$TMP" -name crispasr -type f | head -1)"
    [ -n "$BIN" ] || { echo "crispasr binary not found in tarball" >&2; exit 1; }
    install -m755 "$BIN" "$DEST/crispasr"
    # 바이너리 옆 동봉 .so(libc2pa, openblas 등)도 함께 둔다. 없으면 실행 시 로드 에러
    BINDIR="$(dirname "$BIN")"
    for so in "$BINDIR"/*.so*; do
        [ -f "$so" ] || continue
        install -m755 "$so" "$DEST/"
    done
    rm -rf "$TMP"
    trap - EXIT
    "$DEST/crispasr" --version
fi

# 2. Nano GGUF 모델 (이미 있으면 건너뛴다)
if [ -f "$MODEL_DIR/$FILE" ]; then
    echo "[ok] $FILE already present"
else
    echo "[dl] $FILE (~500MB or less)..."
    curl -fL -o "$MODEL_DIR/$FILE" \
        "https://huggingface.co/cstr/cohere-transcribe-2.0-nano-GGUF/resolve/main/$FILE?download=true"
fi

echo "[ok] vocal ready"
