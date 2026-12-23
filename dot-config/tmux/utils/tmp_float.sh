#!/usr/bin/env bash
# tmp_float.sh - attach the persistent TMP_FLOAT popup session to this client.
#
# Bind in tmux (prefix + Enter):
#   bind-key -N "Toggle persistent popup shell" Enter if-shell -F \
#     '#{==:#{session_name},TMP_FLOAT}' \
#     { detach-client } \
#     { popup -E -w90% -h90% -S "fg=red bg=#000000" \
#         "bash $TMUX_CONFIG_DIR/utils/tmp_float.sh" }
#
# The session starts in /tmp. The global detach-on-destroy stays off for normal
# sessions, so TMP_FLOAT alone gets detach-on-destroy on: when its last window
# closes and the session is destroyed, the popup client detaches and the popup
# closes instead of switching to another session. Toggling the popup off runs
# detach-client, which keeps the session alive.
set -euo pipefail

session=TMP_FLOAT

if ! tmux has-session -t "$session" 2>/dev/null; then
    tmux new-session -d -s "$session" -c /tmp
fi

tmux set-option -t "$session" detach-on-destroy on

exec tmux attach -t "$session"
