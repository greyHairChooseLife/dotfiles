#!/usr/bin/env bash
# pane_mem.sh <pane_pid> — sum RSS of pane leader + all descendants.
#
# Used from pane-border-format:
#   #(bash $TMUX_CONFIG_DIR/utils/pane_mem.sh #{pane_pid})
# tmux re-runs #() every `status-interval` (1s here), so the value is
# effectively realtime (a point-in-time snapshot, no averaging needed).
#
# Single `ps` call keeps it cheap (~10ms) even with one fork per pane per second.

set -u

pid=${1:-}
[[ $pid =~ ^[0-9]+$ ]] || { echo "--"; exit 0; }
self=$$  # this script's own bash; excluded below when nested in the tree

# One ps snapshot; awk walks the ppid tree from root and sums RSS (KB).
out=$(ps -eo pid=,ppid=,rss= 2>/dev/null | awk -v root="$pid" -v self="$self" '
    { pid[$1]=$2; rss[$1]=$3 }
    END {
        # NOTE: plain reads like a[x] CREATE the key in awk — only
        # `in` tests membership without creating. Using value tests
        # here would phantom-mark every ppid in the system.
        if (!(root in pid)) { print "?"; exit }
        isdesc[root]=1
        changed=1
        while (changed) {
            changed=0
            for (p in pid) {
                if (!(p in isdesc) && (pid[p] in isdesc)) { isdesc[p]=1; changed=1 }
            }
        }
        if ((self in pid) && (self != root)) {
            # Measuring tools (this bash + ps) land in the snapshot when
            # invoked via $() from inside the measured tree. Subtract the
            # self subtree so manual tests read true. (Under tmux #() the
            # helper is a child of the server, outside the pane tree, so
            # this is a no-op in production.)
            ndesc[self]=1
            nchanged=1
            while (nchanged) {
                nchanged=0
                for (p in pid) {
                    if (!(p in ndesc) && (pid[p] in ndesc)) { ndesc[p]=1; nchanged=1 }
                }
            }
            for (p in ndesc) delete isdesc[p]
        }
        sum=0
        for (p in pid) { if (p in isdesc) sum+=rss[p]+0 }
        kb=sum+0
        if (kb>=1048576) printf "%.1fG", kb/1048576
        else if (kb>=1024) printf "%.0fM", kb/1024
        else printf "%dK", kb
    }')
[[ -n $out ]] || out="?"
printf '%s' "$out"
