#!/usr/bin/env python3
"""
i3bar segment: the running Timewarrior interval, counting up.

Sits at the left of the bar. Shows the aven title (25 characters) and elapsed
time, or `idle` when nothing is running. Title lookups are cached per ref, so
the per-second tick costs one `timew get` call.

Needs `general { interval = 1 }` in i3status.conf to tick every second.
"""

import json
import os
import sqlite3
import subprocess
import sys
import time

DB = os.path.expanduser("~/.local/state/aven/db.sqlite")
IDLE = {"name": "focus", "full_text": "idle", "color": "#777777"}
TITLE_LIMIT = 25

_titles = {}


def timew(*args):
    try:
        done = subprocess.run(
            ["timew", *args], capture_output=True, text=True, timeout=1
        )
    except (OSError, subprocess.TimeoutExpired):
        return ""
    return done.stdout.strip()


def title(ref):
    if ref in _titles:
        return _titles[ref]
    name = ref
    suffix = ref.rsplit("-", 1)[-1]
    if 4 <= len(suffix) <= 16 and suffix.isalnum() and os.path.exists(DB):
        try:
            conn = sqlite3.connect(f"file:{DB}?mode=ro", uri=True)
            row = conn.execute(
                "select title from tasks where id like ? limit 1", (suffix + "%",)
            ).fetchone()
            conn.close()
            if row and row[0]:
                name = row[0]
        except sqlite3.Error:
            pass
    _titles[ref] = name
    return name


def elapsed_since(stamp):
    try:
        return max(0, int(time.time() - time.mktime(time.strptime(stamp, "%Y-%m-%dT%H:%M:%S"))))
    except ValueError:
        return 0


def segment():
    if timew("get", "dom.active") != "1":
        return dict(IDLE)
    ref = timew("get", "dom.active.tags.1")
    start = timew("get", "dom.active.start")
    if not ref or not start:
        return dict(IDLE)
    elapsed = elapsed_since(start)
    hours, rest = divmod(elapsed, 3600)
    minutes, seconds = divmod(rest, 60)
    name = title(ref)[:TITLE_LIMIT]
    return {
        "name": "focus",
        "full_text": f"{name} {hours}:{minutes:02d}:{seconds:02d}",
        "color": "#00ff00",
    }


def patch_line(line):
    line = line.rstrip("\n")
    if not line.startswith("[") and not line.startswith(","):
        return line
    prefix = ""
    body = line
    if line.startswith(","):
        prefix, body = ",", line[1:]
    try:
        blocks = json.loads(body)
    except json.JSONDecodeError:
        return line
    blocks.insert(0, segment())
    return prefix + json.dumps(blocks, ensure_ascii=False)


def main():
    print(sys.stdin.readline(), end="")  # {"version":1}
    print(sys.stdin.readline(), end="")  # [
    for line in sys.stdin:
        print(patch_line(line))
        sys.stdout.flush()


if __name__ == "__main__":
    main()
