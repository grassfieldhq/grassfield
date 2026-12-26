#!/usr/bin/python3 -I
"""The files Search offers for a query (docs/specs/search.md, S5): names from the nightly index (plocate), names and contents from
localsearch where it is installed, and what neither knows yet, found by a short walk of the home folder.

usage: find-files.py [--db PLOCATE_DB] [--dir DIR]... HOME QUERY

A name answers when it holds every word of the query, in any order, accents and case aside ("resume", "budget rapport"). The walk
starts with the --dir folders (Desktop, Documents, Downloads...), then the rest of the home folder, the folders changed last first,
and stops after WALK_SECONDS or WALK_ENTRIES names. Hidden files and folders are left out; a result that is no longer there too.

Prints one line per result: "d" (a folder) or "f", a tab, the time of its last change in seconds, a tab, the path. Search runs it under
`timeout`, which ends its children with it: nothing is left when the query changes. Nothing is written; no name goes to the journal.
"""
import heapq
import itertools
import os
import re
import stat
import subprocess
import sys
import time
import unicodedata
from urllib.parse import unquote

WALK_SECONDS = 0.25
WALK_ENTRIES = 30000
WALK_DEPTH = 7
SOURCE_SECONDS = 1.5  # the most plocate and localsearch are waited for; what the others found is given all the same
KEEP = 60  # results kept of each source; the ranking (Ranking.js) chooses among them
INDEX_LINES = 20000
# Folders a program fills by itself: walked by no one (the ranking puts them last when the index names them).
GENERATED = {"node_modules", "__pycache__", "site-packages", "venv", "target", "bower_components"}
# The letters a plain letter stands for in a file's name (plocate compares letters as they are).
VARIANTS = {"a": "aàâäáãåā", "c": "cçćč", "e": "eéèêëēėę", "i": "iîïíìī", "n": "nñń", "o": "oôöóòõøō", "s": "sśš", "u": "uùûüúū", "y": "yÿý",
            "z": "zžźż"}


def fold(text):
    """Lower case, without accents; a ligature is its two letters."""
    text = unicodedata.normalize("NFD", text.lower())
    text = "".join(c for c in text if not unicodedata.combining(c))
    return text.replace("œ", "oe").replace("æ", "ae").replace("’", "'")


def words_of(query):
    return fold(query).split()


def pattern(word):
    """The plocate pattern of a folded word: any accent of each letter; a sign that means something in a pattern is any character, a
    ligature one letter or two (names_from_index then reads the names themselves)."""
    out = ""
    for part in re.split("(oe|ae)", word):
        if part in ("oe", "ae"):
            out += "[" + VARIANTS[part[0]] + {"oe": "œ", "ae": "æ"}[part] + "]*"
        else:
            out += "".join("[" + VARIANTS[c] + "]" if c in VARIANTS else "?" if c in "*?[]\\'" else c for c in part)
    return "*" + out + "*"


def printable(path):
    return not any(c in path for c in "\n\r\t") and not re.search("[\ud800-\udfff]", path)


def visible(path, home):
    """The canonical path when it lies under the home folder with no hidden part, else ""."""
    path = os.path.normpath(path) if path.startswith("/") else ""
    if not path.startswith(home + "/") or not printable(path):
        return ""
    return "" if any(part.startswith(".") for part in path[len(home) + 1:].split("/")) else path


def names_from_index(text, words, home):
    hits = []
    for line in text.split("\n"):
        path = visible(line, home)
        if path == "":
            continue
        name = fold(os.path.basename(path))
        if all(w in name for w in words):
            hits.append((0 if name.startswith(words[0]) else 1, len(path), path))
    return [h[2] for h in heapq.nsmallest(2 * KEEP, hits)]


def names_from_localsearch(text, home):
    out = []
    for line in re.sub(r"\x1b\[[0-9;]*m", "", text).split("\n"):
        m = re.search(r"file://(/\S+)", line)
        path = visible(unquote(m.group(1), errors="surrogateescape"), home) if m else ""
        if path != "":
            out.append(path)
    return out[:KEEP]


def walk(home, dirs, words, clock=time.monotonic):
    """The newest names of the home folder that answer, [(time, path)], within the bounds above."""
    end = clock() + WALK_SECONDS
    order = itertools.count()
    queue = []
    device = None
    try:
        device = os.stat(home).st_dev
    except OSError:
        return []
    for d in dirs:
        heapq.heappush(queue, (0, 0, next(order), d, 1))
    heapq.heappush(queue, (1, 0, next(order), home, 1))
    named = set(dirs)
    seen = 0
    hits = []
    while queue and seen < WALK_ENTRIES and clock() < end:
        rank, _, _, folder, depth = heapq.heappop(queue)
        try:
            entries = os.scandir(folder)
        except OSError:
            continue
        with entries:
            for e in entries:
                seen += 1
                if seen >= WALK_ENTRIES or clock() >= end:
                    break
                if e.name.startswith(".") or not printable(e.name):
                    continue
                try:
                    folder_here = e.is_dir(follow_symlinks=False)
                    name = fold(e.name)
                    hit = all(w in name for w in words)
                    if not hit and not folder_here:
                        continue
                    info = e.stat(follow_symlinks=False)
                except OSError:
                    continue
                if hit:
                    hits.append((info.st_mtime, e.path))
                # Another disk under the home folder (a server's folder) can be slow: only its own Search asks it.
                if folder_here and depth < WALK_DEPTH and e.path not in named and e.name not in GENERATED and info.st_dev == device:
                    heapq.heappush(queue, (rank, -info.st_mtime, next(order), e.path, depth + 1))
    return heapq.nlargest(KEEP, hits)


def started(argv):
    try:
        return subprocess.Popen(argv, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    except OSError:
        return None


def answer(child, end):
    if not child:
        return ""
    try:
        out = child.communicate(timeout=max(0.05, end - time.monotonic()))[0]
    except subprocess.TimeoutExpired:
        child.kill()
        return ""
    return out.decode("utf-8", "surrogateescape")


def main(argv):
    db, dirs = "", []
    while argv and argv[0] in ("--db", "--dir"):
        if argv[0] == "--db":
            db = argv[1]
        else:
            dirs.append(os.path.normpath(argv[1]))
        argv = argv[2:]
    if len(argv) != 2:
        return 2
    home, query = os.path.normpath(argv[0]), argv[1]
    words = words_of(query)
    if not words or not home.startswith("/"):
        return 2
    end = time.monotonic() + SOURCE_SECONDS
    contents = started(["localsearch", "search", "-f", "-l", str(KEEP), "--", query.strip()])
    index = started(["plocate", "-i", "-b", "-l", str(INDEX_LINES)] + (["-d", db] if db else []) + ["--"] + [pattern(w) for w in words])
    fresh = [path for _, path in walk(home, [d for d in dirs if visible(d, home)], words)]
    seen = set()
    known = names_from_index(answer(index, end), words, home)
    for path in fresh + names_from_localsearch(answer(contents, end), home) + known:
        if path in seen:
            continue
        seen.add(path)
        try:
            info = os.stat(path)
        except OSError:
            continue
        print("d" if stat.S_ISDIR(info.st_mode) else "f", int(info.st_mtime), path, sep="\t")
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    sys.exit(main(sys.argv[1:]))
