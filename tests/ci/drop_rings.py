#!/usr/bin/env python3
"""Every drop target shows the one drop ring (docs/design-system.md section 12.19; the finish plan of 2026-12-12, J5).

  python3 -I tests/ci/drop_rings.py             check shell/, apps/ and ui/Grassfield/, exit 1 on any problem
  python3 -I tests/ci/drop_rings.py --selftest  the scanner on fixed samples, with negative controls

A QML file that declares a DropArea declares a DropRing too (Grassfield.Ui: the selection ring outside the target's shape, in the
horizon line's colour, fading on motion.fast; its refused form with the no-entry mark). A DropArea that is not a target the ring
can wear says why on the line just above it, `// drop-ring-exempt: <reason>` (an insertion point whose open slot is the sign, a
whole window, the bare desktop whose folders wear the ring). A file whose every DropArea is exempt needs no DropRing; one with an
unexempt DropArea and no DropRing fails. What a drop area declares is not named as an id of its file: written alone, the name is
the id (a tile's `windows` was the Dock's, so its refusal mark never showed). Exempt paths (ALLOWED), each for its reason: the security process and the login screens
(R12: they change only with the security review).
"""
import os
import re
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
ROOTS = ("shell", "apps", "ui/Grassfield")
ALLOWED = {
    "shell/security/": "R12: the security process changes only with the security review",
    "ui/Grassfield/Ui/DropRing.qml": "the component itself",
}
DROP_AREA = re.compile(r"^\s*DropArea\s*\{", re.M)
DROP_RING = re.compile(r"\bDropRing\s*\{")
PROPERTY = re.compile(r"^\s*(?:readonly\s+|required\s+|default\s+)*property\s+[\w.<>]+\s+(\w+)", re.M)
ID = re.compile(r"^\s*(?:[\w.]+\s*\{\s*)?id:\s*(\w+)", re.M)
EXEMPT = re.compile(r"//\s*drop-ring-exempt:\s*(?P<reason>\S.{9,})")


def block_end(src, start):
    """Past the brace that closes the one at or after `start` (comments and strings are not told apart: an area holds none with a lone brace)."""
    depth = 0
    for i in range(src.index("{", start), len(src)):
        depth += {"{": 1, "}": -1}.get(src[i], 0)
        if depth == 0:
            return i + 1
    return len(src)


def shadowed(src, rel):
    ids = set(ID.findall(src))
    out = []
    for m in DROP_AREA.finditer(src):
        for p in PROPERTY.finditer(src, m.start(), block_end(src, m.start())):
            if p.group(1) in ids:
                line = src.count("\n", 0, p.start(1)) + 1
                out.append(f"{rel}:{line}: a DropArea's property `{p.group(1)}` has the name of an id of its file, which wins: give it another name")
    return out


def problems_in(src, rel):
    return ring_problems(src, rel) + shadowed(src, rel)


def ring_problems(src, rel):
    lines = src.splitlines()
    unexempt = []
    for m in DROP_AREA.finditer(src):
        line = src.count("\n", 0, m.start())
        above = lines[line - 1] if line > 0 else ""
        if not EXEMPT.search(above):
            unexempt.append(line + 1)
    if unexempt and not DROP_RING.search(src):
        return [f"{rel}:{n}: a DropArea without the drop ring (DropRing) in its file, and no `// drop-ring-exempt: <reason>` above it"
                for n in unexempt]
    out = []
    for i, text in enumerate(lines):
        if "drop-ring-exempt" in text and not EXEMPT.search(text):
            out.append(f"{rel}:{i + 1}: a drop-ring exemption without its reason (at least ten characters)")
    return out


def scan():
    out = []
    for root in ROOTS:
        for dirpath, _dirs, files in os.walk(REPO / root):
            for name in sorted(files):
                if not name.endswith(".qml"):
                    continue
                path = Path(dirpath) / name
                rel = path.relative_to(REPO).as_posix()
                if any(rel.startswith(a) for a in ALLOWED):
                    continue
                out += problems_in(path.read_text(encoding="utf-8", errors="replace"), rel)
    return out


SAMPLES = {
    "a target with its ring": ("Item {\n    DropArea { id: d }\n    DropRing { active: d.containsDrag }\n}\n", 0),
    "a target without a ring": ("Item {\n    DropArea { id: d }\n}\n", 1),
    "two targets, no ring": ("Item {\n    DropArea {}\n    DropArea {}\n}\n", 2),
    "an exempt insertion": ("Item {\n    // drop-ring-exempt: an insertion point, the open slot is the sign\n    DropArea {}\n}\n", 0),
    "an exemption without a reason": ("Item {\n    // drop-ring-exempt: slot\n    DropArea {}\n}\n", 1),
    "an exemption two lines up": ("Item {\n    // drop-ring-exempt: an insertion point, the open slot is the sign\n    // another comment\n    DropArea {}\n}\n", 1),
    "one exempt, one target with the ring": ("Item {\n    // drop-ring-exempt: the whole window is the target here\n    DropArea {}\n"
                                             "    DropArea { id: t\n        DropRing { active: t.containsDrag }\n    }\n}\n", 0),
    "a property with the name of an id": ("Item {\n    Variants { id: windows }\n    DropArea {\n        id: t\n        readonly property var windows: []\n"
                                         "        DropRing { refused: windows.length === 0 }\n    }\n}\n", 1),
    "the same name outside the area": ("Item {\n    property var paths: []\n    DropArea {\n        id: t\n        property var files: []\n"
                                       "        DropRing {}\n    }\n    Item { id: paths }\n}\n", 0),
    "a DropArea in a comment": ("Item {\n    // a DropArea { would go here\n}\n", 0),
}


def selftest():
    fails = []
    for name, (src, want) in SAMPLES.items():
        got = len(problems_in(src, "sample.qml"))
        if got != want:
            fails.append(f"{name}: {got} problems, want {want}")
    if fails:
        print("drop_rings selftest: FAIL\n  " + "\n  ".join(fails))
        return 1
    print(f"drop_rings selftest: ok ({len(SAMPLES)} samples)")
    return 0


def main():
    if "--selftest" in sys.argv[1:]:
        return selftest()
    out = scan()
    if out:
        print("drop rings: every drop target shows DropRing (docs/design-system.md 12.19):\n  " + "\n  ".join(out))
        return 1
    print("drop rings: ok (every DropArea has the ring in its file or a written exemption)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
