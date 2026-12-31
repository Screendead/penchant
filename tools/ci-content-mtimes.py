#!/usr/bin/env python3
"""Sets each tracked file's and folder's mtime from its git hash. CI only: it rewrites mtimes in the working tree.

Xcode's build database takes a file or folder whose time has changed as edited, and a fresh checkout stamps everything
with the clone time, so a restored build would be compiled all over again. Same content, same time.
"""
import os
import subprocess

START = 946684800  # 2000-01-01, before any real edit, so tools comparing to now never see a future file.
SPAN = 20 * 365 * 86400


def git(*args):
    return subprocess.run(['git', *args, '-z'], check=True, capture_output=True).stdout.split(b'\0')[:-1]


# "<mode> <hash> <stage>\t<path>" for files, "<mode> tree <hash>\t<path>" for folders. Not symlinks and submodules.
entries = [(m.split()[1], p) for m, p in (e.split(b'\t', 1) for e in git('ls-files', '-s')) if m[:3] == b'100']
entries += [(m.split()[2], p) for m, p in (e.split(b'\t', 1) for e in git('ls-tree', '-r', '-d', 'HEAD')) if b' tree ' in m]
for sha, path in entries:
    t = START + int(sha[:12], 16) % SPAN
    os.utime(path, (t, t))
