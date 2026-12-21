#!/usr/bin/env python3
"""Medians of tools/latency.sh's output, per theme and step of UITests/LatencyTests.swift's walk.

    tools/latency-summary.py <latency.sh output>
"""
import re
import statistics
import sys

STEPS = ["Today > Settings", "Settings > What you track", "Back", "Settings > Reminders", "Back",
         "Settings > Appearance", "Back", "Back to Today", "Log (flow)", "Close flow", "Bar: History", "Bar: Today"]

def med(xs):
    xs = [x for x in xs if x is not None]
    return f"{statistics.median(xs):.0f}" if xs else "-"

theme, taps, out = None, [], {}
for line in open(sys.argv[1]):
    if line.startswith("== "):
        theme = line[3:].strip()
        out[theme] = []
    elif line.startswith("tap ") and theme:
        f = dict(re.findall(r"(\w+)=(-?\w+)", line))
        ms = next((int(v) for k, v in f.items() if k in ("push_ms", "pop_ms", "present_ms", "dismiss_ms")), None)
        out[theme].append((int(f["frame_ms"]), ms, int(f.get("long_frames", 0)), int(f.get("worst_ms", 0)),
                           None if f.get("pressed_ms", "none") == "none" else int(f["pressed_ms"])))

for theme, rows in out.items():
    print(f"\n{theme}: median ms over {len(rows) // len(STEPS)} rounds (first round apart: cold)")
    print(f"  {'step':28} {'frame':>6} {'screen':>7} {'long':>5} {'worst':>6} {'press':>6} {'cold':>6}")
    for i, step in enumerate(STEPS):
        warm = [r for j, r in enumerate(rows) if j % len(STEPS) == i and j >= len(STEPS)]
        cold = rows[i] if i < len(rows) else None
        print(f"  {step:28} {med([r[0] for r in warm]):>6} {med([r[1] for r in warm]):>7} "
              f"{med([r[2] for r in warm]):>5} {med([r[3] for r in warm]):>6} {med([r[4] for r in warm]):>6} "
              f"{(cold[1] if cold and cold[1] is not None else cold[0] if cold else '-'):>6}")
