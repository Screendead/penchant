#!/usr/bin/env python3
"""Cuts a tools/theme-tour.sh recording per theme.

  tools/theme-tour-split.py <tour.mov> <log> <out dir>

For each "TOUR <id> <start-ms> <end-ms>" line in the log: <out>/<id>.mp4,
frames at 8 fps in <out>/<id>/frames/, a contact sheet of about 40 frames in
<out>/<id>/sheet.png, and one sheet per moment (TOUR-STEP lines) in
<out>/<id>/sheet-<step>.png.
"""

import math
import re
import shutil
import subprocess
import sys
from pathlib import Path


def duration(path):
    out = subprocess.run(
        ["ffprobe", "-v", "error", "-show_entries", "format=duration",
         "-of", "csv=p=0", str(path)],
        capture_output=True, text=True, check=True).stdout
    return float(out.strip())


def tile(frames, out, columns=8, width=240):
    if not frames:
        return
    rows = math.ceil(len(frames) / columns)
    pattern = out.parent / "_sheet"
    shutil.rmtree(pattern, ignore_errors=True)
    pattern.mkdir()
    for i, f in enumerate(frames):
        (pattern / f"{i:04d}.png").symlink_to(f.resolve())
    subprocess.run(
        ["ffmpeg", "-v", "error", "-y", "-framerate", "1",
         "-i", str(pattern / "%04d.png"),
         "-vf", f"scale={width}:-1,tile={columns}x{rows}:padding=4:margin=4",
         "-frames:v", "1", str(out)], check=True)
    shutil.rmtree(pattern)


def main():
    mov, log, out = Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3])
    times = dict(line.split() for line in Path(f"{log}.times").read_text().splitlines())
    rec_start, rec_stop = int(times["REC-START"]), int(times["REC-STOP"])
    length = duration(mov)
    # recordVideo can leave out leading static time; anchor on the end then.
    origin = rec_stop - length * 1000
    if abs(origin - rec_start) > 1500:
        print(f"recording starts {origin - rec_start:.0f} ms after REC-START; anchoring on the end")
    else:
        origin = rec_start
    text = log.read_text(errors="replace")
    tours = re.findall(r"\bTOUR (\w+) (\d+) (\d+)", text)
    steps = re.findall(r"TOUR-STEP (\w+) (\w+) (\d+)", text)
    for theme, start, end in tours:
        a = (int(start) - origin) / 1000
        b = (int(end) - origin) / 1000
        d = out / theme
        frames = d / "frames"
        shutil.rmtree(frames, ignore_errors=True)
        frames.mkdir(parents=True)
        clip = out / f"{theme}.mp4"
        subprocess.run(
            ["ffmpeg", "-v", "error", "-y", "-ss", f"{a:.3f}", "-i", str(mov),
             "-t", f"{b - a:.3f}", "-c:v", "libx264", "-pix_fmt", "yuv420p",
             "-crf", "20", "-r", "30", str(clip)], check=True)
        subprocess.run(
            ["ffmpeg", "-v", "error", "-y", "-i", str(clip),
             "-vf", "fps=8", str(frames / "%04d.png")], check=True)
        all_frames = sorted(frames.glob("*.png"))
        step = max(1, len(all_frames) // 40)
        tile(all_frames[::step][:40], d / "sheet.png")
        mine = [(name, (int(t) - int(start)) / 1000) for th, name, t in steps if th == theme]
        for i, (name, t0) in enumerate(mine):
            t1 = mine[i + 1][1] if i + 1 < len(mine) else (int(end) - int(start)) / 1000
            picked = all_frames[int(t0 * 8):int(t1 * 8)]
            s = max(1, len(picked) // 32)
            tile(picked[::s][:32], d / f"sheet-{name}.png")
        print(f"{theme}: {b - a:.1f} s at {a:.1f} s, {len(all_frames)} frames")


main()
