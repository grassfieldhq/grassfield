#!/usr/bin/python3 -I
"""Reads a launcher of the desktop once, for the question asked before its first start (DesktopFiles.qml; docs/specs/desktop.md).

    read-launcher.py PATH

Prints one JSON object: {"text": the file, "downloaded": whether it came from the Internet, "site": from which site, "" when that cannot
be told}. The mark is the one the browsers write on a download (user.xdg.origin.url, user.xdg.referrer.url), which Files keeps on what
it takes out of an archive; the site is written as Files writes it (LaunchGuard::originHost): the name alone, in ASCII ("xn--...") when
one of its words mixes alphabets. Text and mark are read from one descriptor. Prints nothing and exits 1 for what is no launcher: a file
of more than 256 KiB, anything but a regular file. Never waits on a pipe or a device.
"""
import json
import os
import re
import stat
import sys
import unicodedata
from urllib.parse import urlsplit

SIZE = 256 * 1024
MARKS = ("user.xdg.origin.url", "user.xdg.referrer.url")
HOST = re.compile(r"(?:[^\W_]|[.:\[\]-]){1,253}")


def mark(fd, name):
    try:
        return os.getxattr(fd, name).decode("utf-8", "replace").strip()
    except OSError:
        return ""


def site(address):
    if any(ord(c) < 0x20 or ord(c) == 0x7F for c in address):
        return ""
    try:
        parts = urlsplit(address)
        # blob: and similar addresses carry the page's address after the scheme.
        host = parts.hostname or urlsplit(parts.path).hostname or ""
        if not HOST.fullmatch(host):
            return ""
        for word in host.split("."):
            alphabets = {unicodedata.name(c, "?").split(" ")[0] for c in word if c.isalpha()}
            if len(alphabets) > 1:
                return host.encode("idna").decode("ascii")
        return host
    except ValueError:
        return ""


def main(path):
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK | os.O_NOCTTY | os.O_CLOEXEC)
    except OSError:
        return 1
    with os.fdopen(fd, "rb") as file:
        if not stat.S_ISREG(os.fstat(fd).st_mode):
            return 1
        data = file.read(SIZE + 1)
        marks = [m for m in (mark(fd, name) for name in MARKS) if m != ""]
    if len(data) > SIZE:
        return 1
    print(json.dumps({"text": data.decode("utf-8", "replace"), "downloaded": bool(marks), "site": next(filter(None, map(site, marks)), "")}))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]) if len(sys.argv) == 2 else 2)
