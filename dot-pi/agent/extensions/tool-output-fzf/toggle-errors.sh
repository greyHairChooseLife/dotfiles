#!/usr/bin/env bash
# fzf transform helper: toggles errors-only mode for the index list.
# Usage: toggle-errors.sh <leaf-dir>
set -u

LEAF_DIR=${1:-}
STATE="$LEAF_DIR/.errors-only"
INDEX="$LEAF_DIR/index.tsv"

if [ -f "$STATE" ]; then
  rm -f "$STATE"
  cat "$INDEX"
else
  touch "$STATE"
  awk -F'\t' '$2 ~ /ERR/' "$INDEX"
fi
