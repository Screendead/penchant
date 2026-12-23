#!/usr/bin/env python3
"""The main thread's heaviest frames in a Time Profiler trace, for tools/latency.sh's LATENCY_TRACE runs.

    tools/trace-top.py <trace> [process-name] [count]

Counts each sample once per distinct frame on its stack (inclusive) and once for its top frame (self), main thread
only, and prints the top `count` (default 40) of each.
"""
import collections
import subprocess
import sys
import xml.etree.ElementTree as ET

trace = sys.argv[1]
process = sys.argv[2] if len(sys.argv) > 2 else "Penchant"
count = int(sys.argv[3]) if len(sys.argv) > 3 else 40

xml = subprocess.run(
    ["xcrun", "xctrace", "export", "--input", trace, "--xpath",
     '/trace-toc/run[@number="1"]/data/table[@schema="time-profile"]'],
    check=True, capture_output=True).stdout
root = ET.fromstring(xml)

# The export writes each value once with an id and refers to it after with ref=.
ids = {}
for el in root.iter():
    if "id" in el.attrib:
        ids[el.attrib["id"]] = el

def resolve(el):
    return ids.get(el.attrib["ref"], el) if el is not None and "ref" in el.attrib else el

inclusive, own = collections.Counter(), collections.Counter()
samples = 0
for row in root.iter("row"):
    thread = resolve(row.find("thread"))
    if thread is None:
        continue
    fmt = thread.attrib.get("fmt", "")
    if process not in fmt or "Main Thread" not in fmt:
        continue
    bt = resolve(row.find("backtrace"))
    if bt is None:
        continue
    frames = [resolve(f).attrib.get("name", "?") for f in bt.iter("frame")]
    if not frames:
        continue
    samples += 1
    own[frames[0]] += 1
    for name in set(frames):
        inclusive[name] += 1

print(f"{samples} main-thread samples in {process}")
print("\nself:")
for name, n in own.most_common(count):
    print(f"  {n:6} {100 * n / samples:5.1f}%  {name[:150]}")
print("\ninclusive:")
for name, n in inclusive.most_common(count):
    print(f"  {n:6} {100 * n / samples:5.1f}%  {name[:150]}")
