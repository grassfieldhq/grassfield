#!/usr/bin/env python3
"""The release notes read at a glance (docs/specs/updates.md U40).

  python3 -I tests/ci/release_notes.py             check packaging/release-notes
  python3 -I tests/ci/release_notes.py --selftest  the check on planted notes

What's New shows the first three lines of the notes in a small window right after an update. From 1.0.0-rc16 on (the notes before are
published and signed as they are), for each version VERSION.en.txt and VERSION.fr.txt:
  - both exist and have as many lines that say something: the French is the same news;
  - each of the first three is at most 80 characters (code points);
  - the French names the app as its window does: Store, not « la Boutique » (docs/design-system.md section 13).
"""
import re
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MAX = 80
SHOWN = 3
LAST_FREE = (1, 0, 0, 15)  # 1.0.0-rc15
NAME = re.compile(r"^(\d+)\.(\d+)\.(\d+)(?:-rc(\d+))?\.(en|fr)\.txt$")
MARK = re.compile(r"^(?:[-*•–—]|[0-9]{1,2}[.)])\s+")


def lines(path):
    found = (MARK.sub("", " ".join(line.split())) for line in path.read_text(encoding="utf-8").splitlines())
    return [line for line in found if line]


def check(folder):
    problems, versions = [], {}
    for path in sorted(folder.glob("*.txt")):
        m = NAME.match(path.name)
        if not m:
            problems.append("%s: not VERSION.en.txt or VERSION.fr.txt" % path.name)
            continue
        key = tuple(int(x) for x in m.group(1, 2, 3)) + (int(m.group(4)) if m.group(4) else 10 ** 6,)
        if key > LAST_FREE:
            versions.setdefault(path.name.rsplit(".", 2)[0], {})[m.group(5)] = path
    for version, files in versions.items():
        if set(files) != {"en", "fr"}:
            problems.append("%s: the %s notes are missing" % (version, "French" if "en" in files else "English"))
            continue
        texts = {lang: lines(path) for lang, path in files.items()}
        if not texts["en"] or len(texts["en"]) != len(texts["fr"]):
            problems.append("%s: %d lines in English, %d in French" % (version, len(texts["en"]), len(texts["fr"])))
        for lang, text in texts.items():
            for n, line in enumerate(text[:SHOWN], 1):
                if len(line) > MAX:
                    problems.append("%s.%s.txt, line %d: %d characters, at most %d (What's New shows it): %s" % (version, lang, n, len(line), MAX, line))
        for n, line in enumerate(texts["fr"], 1):
            if re.search(r"\bBoutique\b", line):
                problems.append("%s.fr.txt, line %d: the app is called Store: %s" % (version, n, line))
    return problems


def selftest():
    good = {"1.0.0-rc15.en.txt": "x" * 200, "1.0.0-rc16.en.txt": "- One.\n\nTwo.\n", "1.0.0-rc16.fr.txt": "- Un.\nDeux.\n"}
    cases = [("good notes", {}, 0), ("a long line", {"1.0.0-rc16.en.txt": "a" * 81 + "\nTwo."}, 1),
             ("a long fourth line is free", {"1.0.0-rc16.en.txt": "a\nb\nc\n" + "d" * 200, "1.0.0-rc16.fr.txt": "a\nb\nc\n" + "d" * 200}, 0),
             ("no French", {"1.0.0-rc16.fr.txt": None}, 1), ("a line missing in French", {"1.0.0-rc16.fr.txt": "Un."}, 1),
             ("la Boutique", {"1.0.0-rc16.fr.txt": "Un.\nLa Boutique."}, 1), ("the final 1.0.0 counts", {"1.0.0.en.txt": "b" * 90, "1.0.0.fr.txt": "b"}, 1),
             ("a stray file", {"notes.txt": "x"}, 1)]
    bad = 0
    for name, change, want in cases:
        with tempfile.TemporaryDirectory() as tmp:
            for file, text in {**good, **change}.items():
                if text is not None:
                    (Path(tmp) / file).write_text(text, encoding="utf-8")
            got = len(check(Path(tmp)))
        if got != want:
            print("release_notes selftest: %s: %d problem(s), expected %d" % (name, got, want))
            bad += 1
    print("release_notes selftest: %s" % ("%d case(s) wrong" % bad if bad else "%d cases" % len(cases)))
    return bad


def main():
    if "--selftest" in sys.argv[1:]:
        return 1 if selftest() else 0
    if selftest():
        return 1
    problems = check(ROOT / "packaging" / "release-notes")
    for p in problems:
        print("release_notes: " + p)
    print("release_notes: %s" % ("%d problem(s)" % len(problems) if problems else "every new release's notes read at a glance"))
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
