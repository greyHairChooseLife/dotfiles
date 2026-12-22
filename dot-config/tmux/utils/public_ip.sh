#!/usr/bin/env bash
# Public IP for status-right, cached with a TTL.
#
# status-right #() runs every status-interval (1s here) and a curl to
# ifconfig.me takes ~0.3s, so uncached it fires a request every second.
# Cache in $XDG_RUNTIME_DIR (tmpfs, cleared on reboot) and refresh at most
# hourly. A stale value is served while a refresh is running or failing.

set -u

ttl=3600
cache="${XDG_RUNTIME_DIR:-/tmp}/tmux-public-ip.cache"

read_cache() {
    [ -f "$cache" ] && cat "$cache" 2>/dev/null
}

fresh() {
    local mtime now
    [ -f "$cache" ] || return 1
    mtime=$(stat -c %Y "$cache" 2>/dev/null) || return 1
    now=$(date +%s)
    [ $((now - mtime)) -lt $ttl ]
}

if fresh; then
    read_cache
    exit 0
fi

# Another refresh may already be fetching; serve the stale value meanwhile.
exec 9>"$cache.lock" 2>/dev/null || { read_cache; exit 0; }
flock -n 9 || { read_cache; exit 0; }

ip=$(curl -s --max-time 5 https://ifconfig.me 2>/dev/null)
if [ -n "$ip" ]; then
    printf '%s' "$ip" >"$cache.tmp.$$" && mv "$cache.tmp.$$" "$cache"
    printf '%s' "$ip"
else
    read_cache
fi
