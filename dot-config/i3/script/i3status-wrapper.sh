#!/bin/sh
# Find first available battery device and patch i3status config before running

CONF="$HOME/.config/i3/i3status.conf"
TMP=$(mktemp /tmp/i3status.XXXXXX.conf)

# Device-scope entries (e.g. apple_mfi_fastcharge_*) report no capacity, so
# they must not be picked; fall back to any Battery if none qualify.
find_battery() {
    for dev in /sys/class/power_supply/*/; do
        [ "$(cat "${dev}type" 2>/dev/null)" = "Battery" ] || continue
        if [ "$1" = strict ]; then
            [ -r "${dev}capacity" ] || continue
            [ "$(cat "${dev}scope" 2>/dev/null)" = "Device" ] && continue
        fi
        echo "${dev}uevent"
        return
    done
}

BAT_PATH=$(find_battery strict)
[ -n "$BAT_PATH" ] || BAT_PATH=$(find_battery loose)

if [ -n "$BAT_PATH" ]; then
    sed "s|path = \".*\"|path = \"$BAT_PATH\"|" "$CONF" > "$TMP"
else
    cp "$CONF" "$TMP"
fi

exec i3status -c "$TMP" | python3 "$HOME/.config/i3/script/timew_status.py" | python3 "$HOME/.config/i3/script/cpu_status.py" | python3 "$HOME/.config/i3/script/mem_status.py" | python3 "$HOME/.config/i3/script/cpu_governor.py" | python3 "$HOME/.config/i3/script/lid_status.py"
