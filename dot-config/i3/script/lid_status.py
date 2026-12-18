#!/usr/bin/env python3
"""
i3bar segment: lid hold indicator.

Inserted at the left of the bar only while `lid-inhibit` holds the
handle-lid-switch inhibitor. Red background, so a closed lid that does not
suspend stays visible. Omitted when the hold is off.

Needs `general { interval = 1 }` in i3status.conf to tick every second.
"""

import json
import os
import subprocess
import sys

BIN = os.path.expanduser("~/.local/bin/lid-inhibit")
BLOCK = {
    "name": "lid",
    "full_text": " LID HOLD ",
    "color": "#000000",
    "background": "#ff0000",
}


def held():
    try:
        done = subprocess.run([BIN, "status"], capture_output=True, timeout=1)
    except (OSError, subprocess.TimeoutExpired):
        return False
    return done.returncode == 0


def patch_line(line):
    line = line.rstrip("\n")
    if not line.startswith("[") and not line.startswith(","):
        return line
    if not held():
        return line
    prefix = ""
    body = line
    if line.startswith(","):
        prefix, body = ",", line[1:]
    try:
        blocks = json.loads(body)
    except json.JSONDecodeError:
        return line
    blocks.insert(0, dict(BLOCK))
    return prefix + json.dumps(blocks, ensure_ascii=False)


def main():
    print(sys.stdin.readline(), end="")  # {"version":1}
    print(sys.stdin.readline(), end="")  # [
    for line in sys.stdin:
        print(patch_line(line))
        sys.stdout.flush()


if __name__ == "__main__":
    main()
