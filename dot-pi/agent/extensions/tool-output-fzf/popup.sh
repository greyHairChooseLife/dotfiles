#!/usr/bin/env bash
# Browse tool calls of one pi session in a tmux popup:
# fzf filter + bat preview, Enter opens the pair in nvim.
# Usage: popup.sh <session.jsonl> [leaf-id]
set -u

SESSION_FILE=${1:-}
LEAF_ID=${2:-}
EXT_DIR=$(cd "$(dirname "$0")" && pwd)

if [ -z "$SESSION_FILE" ]; then
  echo "usage: popup.sh <session.jsonl> [leaf-id]" >&2
  exit 1
fi

LEAF_DIR=$(python3 "$EXT_DIR/extract.py" --session "$SESSION_FILE" --leaf "$LEAF_ID") || {
  echo "extract.py failed (see above)" >&2
  read -r -n 1 -p "Press any key to close..."
  exit 1
}

INDEX="$LEAF_DIR/index.tsv"
if [ ! -s "$INDEX" ]; then
  echo "no tool calls in this session branch" >&2
  read -r -n 1 -p "Press any key to close..."
  exit 1
fi

exec fzf \
  --ansi \
  --height=100% \
  --prompt='tool> ' \
  --header='Enter: nvim | Ctrl-F: peek | Ctrl-E: errors | Alt-P: preview' \
  --delimiter=$'\t' \
  --preview "$EXT_DIR/preview.sh $LEAF_DIR {1}" \
  --preview-window='top:70%:wrap:border-horizontal' \
  --bind "enter:become($EXT_DIR/open-nvim.sh $LEAF_DIR {1})" \
  --bind "ctrl-f:execute($EXT_DIR/open-nvim.sh $LEAF_DIR {1})" \
  --bind "ctrl-e:transform($EXT_DIR/toggle-errors.sh $LEAF_DIR)" \
  --bind "alt-p:toggle-preview" \
  < <(tac "$INDEX")
