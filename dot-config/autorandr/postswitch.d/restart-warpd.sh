#!/bin/bash
# warpd v1.3.5 caches Xinerama screens once at startup (init_xscreens).
# After display switch the cache is stale, cursor on new output falls
# outside known screens, x_mouse_get_position hits assert(0) -> SIGABRT.
# Restart warpd so it re-reads the current layout.
export DISPLAY=:0
if command -v warpd >/dev/null 2>&1; then
    pkill -x warpd 2>/dev/null || true
    sleep 0.5
    nohup warpd >/dev/null 2>&1 &
    notify-send -t 2000 "warpd" "restarted after display switch" 2>/dev/null || true
fi
