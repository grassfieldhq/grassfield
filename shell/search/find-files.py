#!/usr/bin/python3 -I
"""The files Search offers for a query (docs/specs/search.md, S5): names from the nightly index (plocate), names and contents from
localsearch where it is installed, and what neither knows yet, found by a short walk of the home folder.

usage: find-files.py [--whole] [--db PLOCATE_DB] [--dir DIR]... HOME QUERY

A name answers when it holds every word of the query, in any order, accents and case aside ("resume", "budget rapport"). The walk
starts with the --dir folders (Desktop, Documents, Downloads...), then the rest of the home folder, the folders changed last first,
and stops after WALK_SECONDS or WALK_ENTRIES names. Hidden files and folders are left out; a result that is no longer there too.

--whole completes that answer (ADR-0027, amendment 1; R-6.13.4: what exists is found): the home folder alone, read to its end, the folders
a program fills by itself last, for WHOLE_SECONDS at a low priority. It prints "whole" last when it reached the end.

Prints one line per result: "d" (a folder) or "f", a tab, the time of its last change in seconds, a tab, the path. Each answer is given as
soon as it is there (ADR-0027, amendment 1), in parts that an empty line ends: what the index names and the walk found in FIRST_SECONDS,
then what the walk found to its end, then the source that took longer. A result is in one part only. Search runs it under
`timeout`, which ends its children with it: nothing is left when the query changes. Nothing is written; no name goes to the journal.
"""
import heapq
import itertools
import math
import os
import re
import stat
import subprocess
import sys
import threading
import time
import unicodedata
from urllib.parse import unquote

WALK_SECONDS = 0.25
WALK_ENTRIES = 30000
WALK_DEPTH = 7
# The first part waits this long for the walk, which starts with the person's own folders: a file saved a moment ago is among the first ones,
# and in a small home folder everything is.
FIRST_SECONDS = 0.04
SOURCE_SECONDS = 1.5  # the most plocate and localsearch are waited for; what the others found is given all the same
WHOLE_SECONDS = 2.0
WHOLE_DEPTH = 32
WHOLE_KEEP = 1500
KEEP = 60  # results kept of each source; the ranking (Ranking.js) chooses among them
INDEX_LINES = 20000
# Folders a program fills by itself: walked by no one (the ranking puts them last when the index names them).
GENERATED = {"node_modules", "__pycache__", "site-packages", "venv", "target", "bower_components"}
# What would break the lines this prints, or is no text.
UNPRINTABLE = re.compile("[\n\r\t\ud800-\udfff]")
# The letters a plain letter stands for in a file's name (plocate compares letters as they are).
VARIANTS = {"a": "aàâäáãåā", "c": "cçćč", "e": "eéèêëēėę", "i": "iîïíìī", "n": "nñń", "o": "oôöóòõøō", "s": "sśš", "u": "uùûüúū", "y": "yÿý",
            "z": "zžźż"}


def fold(text):
    """Lower case, without accents; a ligature is its two letters."""
    if text.isascii():  # most names: there is nothing else to do
        return text.lower()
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
    return not UNPRINTABLE.search(path)


def visible(path, home):
    """The canonical path when it lies under the home folder with no hidden part, else ""."""
    path = os.path.normpath(path) if path.startswith("/") else ""
    if not path.startswith(home + "/") or not printable(path):
        return ""
    return "" if any(part.startswith(".") for part in path[len(home) + 1:].split("/")) else path


def names_from_index(text, words, home):
    hits = []
    under = home + "/"
    for line in text.split("\n"):
        if not line.startswith(under):
            continue
        # Nearly every line: a path as it should be, with nothing hidden.
        plain = line.find("/.", len(home)) < 0 and line.find("//", len(home)) < 0 and printable(line)
        path = line if plain else visible(line, home)
        if path == "":
            continue
        name = fold(path[path.rindex("/") + 1:])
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


def walk(home, dirs, words, clock=time.monotonic, meanwhile=None):
    """The newest names of the home folder that answer, [(time, path)], within the bounds above. `meanwhile` is called as the walk goes on,
    with the time and the names found so far, and says when to call it again."""
    return read(home, dirs, words, clock, WALK_SECONDS, WALK_ENTRIES, WALK_DEPTH, KEEP, False, meanwhile)[0]


def walk_whole(home, dirs, words, clock=time.monotonic):
    """The same, the whole folder, and whether its end was reached."""
    return read(home, dirs, words, clock, WHOLE_SECONDS, sys.maxsize, WHOLE_DEPTH, WHOLE_KEEP, True)


def read(home, dirs, words, clock, seconds, entries_max, depth_max, keep, generated, meanwhile=None):
    end = clock() + seconds
    call = -math.inf if meanwhile else math.inf
    order = itertools.count()
    queue = []
    device = None
    try:
        device = os.stat(home).st_dev
    except OSError:
        return [], False
    for d in dirs:
        heapq.heappush(queue, (0, 0, next(order), d, 1))
    heapq.heappush(queue, (1, 0, next(order), home, 1))
    named = set(dirs)
    seen = 0
    ended = True
    hits = []
    while queue:
        if seen >= entries_max or clock() >= end:
            ended = False
            break
        rank, _, _, folder, depth = heapq.heappop(queue)
        try:
            entries = os.scandir(folder)
        except OSError:
            continue
        with entries:
            for e in entries:
                seen += 1
                now = clock()
                if seen >= entries_max or now >= end:
                    ended = False
                    break
                if now >= call:
                    call = meanwhile(now, hits)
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
                if folder_here and depth < depth_max and e.path not in named and (generated or e.name not in GENERATED) and info.st_dev == device:
                    heapq.heappush(queue, (2 if e.name in GENERATED else rank, -info.st_mtime, next(order), e.path, depth + 1))
    return heapq.nlargest(keep, hits), ended


class Source:
    """A program asked beside the walk: its answer is read on a thread of its own, so that it never waits for its reader."""

    def __init__(self, argv, end, answered):
        self.text = ""
        self.done = threading.Event()
        self.taken = False
        self.end = end
        self.answered = answered
        try:
            self.child = subprocess.Popen(argv, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        except OSError:
            self.done.set()
            return
        threading.Thread(target=self.listen, daemon=True).start()

    def listen(self):
        try:
            out = self.child.communicate(timeout=max(0.05, self.end - time.monotonic()))[0]
            self.text = out.decode("utf-8", "surrogateescape")
        except subprocess.TimeoutExpired:
            self.child.kill()
        finally:
            self.done.set()
            self.answered.set()


class Answer:
    """What is printed: each path once."""

    def __init__(self):
        self.seen = set()

    def show(self, paths):
        """Prints these results; whether there was one."""
        any_new = False
        for path in paths:
            if path in self.seen:
                continue
            self.seen.add(path)
            try:
                info = os.stat(path)
            except OSError:
                continue
            print("d" if stat.S_ISDIR(info.st_mode) else "f", int(info.st_mtime), path, sep="\t")
            any_new = True
        return any_new

    def part(self, paths):
        if self.show(paths):
            print(flush=True)


def main(argv):
    db, dirs, whole = "", [], False
    while argv and argv[0] in ("--whole", "--db", "--dir"):
        if argv[0] == "--whole":
            whole = True
            argv = argv[1:]
            continue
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
    dirs = [d for d in dirs if visible(d, home)]
    if whole:
        os.nice(10)
        hits, ended = walk_whole(home, dirs, words)
        Answer().show(path for _, path in hits)
        if ended:
            print("whole")
        return 0
    began = time.monotonic()
    answered = threading.Event()
    # Never -f: since localsearch 3.12 it answers by the names only.
    contents = Source(["localsearch", "search", "-l", str(KEEP), "--", query.strip()], began + SOURCE_SECONDS, answered)
    index = Source(["plocate", "-i", "-b", "-l", str(INDEX_LINES)] + (["-d", db] if db else []) + ["--"] + [pattern(w) for w in words],
                   began + SOURCE_SECONDS, answered)
    answer = Answer()
    found = []

    def take():
        """Reads the sources that answered since the last time."""
        for source, names in ((contents, lambda text: names_from_localsearch(text, home)), (index, lambda text: names_from_index(text, words, home))):
            if source.done.is_set() and not source.taken:
                source.taken = True
                found.extend(names(source.text))

    def tell(fresh):
        """Gives what was found and not said yet."""
        take()
        answer.part([path for _, path in fresh] + found)
        found.clear()

    def meanwhile(now, hits):
        if not index.taken:
            take()
            return now + 0.002
        if now < began + FIRST_SECONDS:
            return began + FIRST_SECONDS
        tell(heapq.nlargest(KEEP, hits))
        return math.inf

    fresh = walk(home, dirs, words, meanwhile=meanwhile)
    # The walk ended before the first part was given: what comes within its time is given with it.
    for source in (index, contents):
        source.done.wait(max(0, began + FIRST_SECONDS - time.monotonic()))
    tell(fresh)
    while not (contents.taken and index.taken):
        answered.wait()
        answered.clear()
        tell([])
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    sys.exit(main(sys.argv[1:]))
