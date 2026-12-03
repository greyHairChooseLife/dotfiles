#!/usr/bin/env python3
"""
i3bar segment: the running Timewarrior interval and its time today.

Sits at the left of the bar. While an interval runs it shows the aven title in
double quotes plus the time that task recorded today, clipped at local
midnight, and `No running task` when nothing runs. Title lookups are cached
per tag, so the per-second tick costs one `timew export` call.

Needs `general { interval = 1 }` in i3status.conf to tick every second.
"""

import calendar
import datetime as dt
import json
import os
import sqlite3
import subprocess
import sys
import time

DB = os.path.expanduser("~/.local/state/aven/db.sqlite")
IDLE = {"name": "focus", "full_text": "No running task ", "color": "#777777"}
TITLE_LIMIT = 40

_titles = {}


def timew(*args):
    try:
        done = subprocess.run(
            ["timew", *args], capture_output=True, text=True, timeout=1
        )
    except (OSError, subprocess.TimeoutExpired):
        return ""
    return done.stdout.strip()


def epoch(stamp):
    """Seconds since the epoch for a timew stamp, local or trailing Z (UTC)."""
    compact = stamp.replace("-", "").replace(":", "")
    utc = compact.endswith("Z")
    core = compact[:-1] if utc else compact
    parsed = time.strptime(core, "%Y%m%dT%H%M%S")
    return calendar.timegm(parsed) if utc else time.mktime(parsed)


def title(tag):
    if tag in _titles:
        return _titles[tag]
    name = tag
    suffix = tag.rsplit("-", 1)[-1]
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
    _titles[tag] = name
    return name


def running_state():
    """Seconds the running task recorded today, and its tag.

    Other tasks do not count. An interval that crosses local midnight counts
    only the part after midnight.
    """
    try:
        intervals = json.loads(timew("export", ":day") or "[]")
    except ValueError:
        intervals = []
    now = time.time()
    running = next(
        (iv["tags"][0] for iv in intervals if not iv.get("end") and iv.get("tags")),
        None,
    )
    if running is None:
        return 0.0, None
    day_start = dt.datetime.combine(dt.date.fromtimestamp(now), dt.time()).timestamp()
    total = 0.0
    for iv in intervals:
        if not iv.get("tags") or iv["tags"][0] != running:
            continue
        start = max(epoch(iv["start"]), day_start)
        end = epoch(iv["end"]) if iv.get("end") else now
        if end > start:
            total += end - start
    return total, running


def segment():
    total, running = running_state()
    if running is None:
        return dict(IDLE)
    hours, rest = divmod(int(total), 3600)
    minutes, seconds = divmod(rest, 60)
    return {
        "name": "focus",
        "full_text": f'"{title(running)[:TITLE_LIMIT]}" {hours}:{minutes:02d}:{seconds:02d}',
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
