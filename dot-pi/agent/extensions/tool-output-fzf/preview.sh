#!/usr/bin/env bash
# fzf preview command: bat-show the input JSON and result text for one pair.
# Usage: preview.sh <leaf-dir> <seq>
set -u

LEAF_DIR=${1:-}
SEQ=${2:-}
if [ -z "$LEAF_DIR" ] || [ -z "$SEQ" ]; then
  exit 0
fi

shopt -s nullglob
ins=("$LEAF_DIR"/"${SEQ}"_*_in.*)
outs=("$LEAF_DIR"/"${SEQ}"_*_out.*)

show_file() {
  local file=$1 lines=${2:-1000}
  if command -v bat >/dev/null 2>&1; then
    bat --paging=never --color=always --style=plain --line-range=":${lines}" "$file" 2>/dev/null | sed 's/^/  /'
  else
    head -n "$lines" "$file" | sed 's/^/  /'
  fi
}

printf '\n'
if [ "${#ins[@]}" -gt 0 ]; then
  printf '  \033[1mINPUT\033[0m \033[2m%s\033[0m\n' "$(basename "${ins[0]}")"
  show_file "${ins[0]}" 2000
fi
if [ "${#outs[@]}" -gt 0 ]; then
  printf '\n  \033[1mOUTPUT\033[0m \033[2m%s\033[0m\n' "$(basename "${outs[0]}")"
  show_file "${outs[0]}" 1000
fi
printf '\n'
