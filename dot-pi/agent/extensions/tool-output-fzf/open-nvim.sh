#!/usr/bin/env bash
# Open one tool call pair (input left, output right) in nvim.
# Run by fzf's execute action, so nvim closing returns to the fzf list.
# Usage: open-nvim.sh <leaf-dir> <seq>
set -eu

LEAF_DIR=${1:-}
SEQ=${2:-}
EXT_DIR=$(cd "$(dirname "$0")" && pwd)

exec nvim -R \
  --cmd "let g:pi_tool_leaf_dir = '$LEAF_DIR'" \
  --cmd "let g:pi_tool_seq = '$SEQ'" \
  -c "luafile $EXT_DIR/nav.lua"
