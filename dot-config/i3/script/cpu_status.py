#!/usr/bin/env python3
"""
i3status CPU output patcher.
Replaces C:%usage with btop-style calculation:
  total = sum(/proc/stat fields) - guest - guest_nice
  idle  = idle + iowait
  usage = (total - idle) / total

i3status 2.15 drops iowait/irq/softirq/steal from its denominator, which
inflates the number on IO-heavy machines. i3status also colors the block from
that inflated number, so the color is recomputed here from the patched value.
"""

import json
import sys

STAT_PATH = "/proc/stat"

# Must match color_degraded / color_bad in i3status.conf.
WARN_AT = 70
BAD_AT = 90
WARN_COLOR = "#ffff00"
BAD_COLOR = "#ff0000"

# user nice system idle iowait irq softirq steal guest guest_nice
prev = None


def read_cpu():
    with open(STAT_PATH) as f:
        for line in f:
            if line.startswith("cpu "):
                return [int(v) for v in line.split()[1:]]
    raise RuntimeError("no aggregate cpu line in /proc/stat")


def cpu_color(usage):
    if usage >= BAD_AT:
        return BAD_COLOR
    if usage >= WARN_AT:
        return WARN_COLOR
    return None


def get_cpu_usage():
    global prev
    curr = read_cpu()
    last, prev = prev, curr

    if last is None:
        return 0

    delta = [c - p for c, p in zip(curr, last)]
    total = sum(delta) - sum(delta[8:])  # guest, guest_nice counted in user/nice
    idle = delta[3] + delta[4]  # idle + iowait
    if total <= 0:
        usage = 0
    else:
        usage = round(100 * (total - idle) / total)
    return max(0, min(100, usage))


def patch_line(line):
    line = line.rstrip("\n")
    # i3status outputs JSON arrays (one per tick) after two header lines
    if not line.startswith("[") and not line.startswith(","):
        return line

    prefix = ""
    json_part = line
    if line.startswith(","):
        prefix = ","
        json_part = line[1:]

    try:
        blocks = json.loads(json_part)
    except json.JSONDecodeError:
        return line

    usage = get_cpu_usage()
    cpu_str = f"C:{usage:02d}%"
    for block in blocks:
        if block.get("name") == "cpu_usage":
            block["full_text"] = cpu_str + " "
            block["short_text"] = cpu_str
            color = cpu_color(usage)
            if color:
                block["color"] = color
            else:
                block.pop("color", None)
    return prefix + json.dumps(blocks, ensure_ascii=False)


def main():
    # Print the two header lines as-is
    print(sys.stdin.readline(), end="")  # {"version":1}
    print(sys.stdin.readline(), end="")  # [

    for line in sys.stdin:
        print(patch_line(line))
        sys.stdout.flush()


if __name__ == "__main__":
    main()
