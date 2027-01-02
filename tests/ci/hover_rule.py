#!/usr/bin/env python3
"""One hover everywhere (docs/design-system.md section 8, Hover; owner decision Q-46; VQ-096).

  python3 -I tests/ci/hover_rule.py            scan the tree, exit 1 on any hit
  python3 -I tests/ci/hover_rule.py --selftest the scanner on fixed samples

What the pointer shows is there in the frame it arrives and fades out in motion.fast when it goes. So a `visible`, an `opacity` or a
`color` that reads the pointer (containsMouse, a HoverHandler's or a control's `hovered`) belongs to an object that carries that time:
`HoverInk` (it reads `hovered`, not one of those three), `HoverFade on opacity {}`, or a Behavior whose duration is 0 towards the lit
value (`targetValue`). ALLOWED names the few that are right without it, each with its reason.
"""
import re
import subprocess
import sys
from pathlib import Path

ALLOWED = {
    "apps/preview/qml/Thumbnails.qml": "the page number takes the colour its plate asks for, at once: it must read on the plate it is on",
    "shell/capture/CaptureToolbar.qml": "the window a click would take, a choice that goes from window to window, not a hover",
    "shell/capture/FrozenView.qml": "the same window, on the frozen picture",
}

PROPERTY = re.compile(r"^\s*(?:readonly property \w+ )?([\w.]+)\s*:\s*(.*)$")
POINTER = re.compile(r"\bcontainsMouse\b|\b\w*[hH]overed\b")


def code(text):
    """The text with its comments and its strings blanked, line breaks kept."""
    out = re.sub(r'"(?:[^"\\\n]|\\.)*"', lambda m: '"' + " " * (len(m.group(0)) - 2) + '"', text)
    out = re.sub(r"/\*.*?\*/", lambda m: re.sub(r"[^\n]", " ", m.group(0)), out, flags=re.S)
    return re.sub(r"//[^\n]*", "", out)


def enclosing(text, at):
    """The body of the object that holds the offset `at`."""
    depth, i = 0, at
    while i > 0:
        i -= 1
        if text[i] == "}":
            depth += 1
        elif text[i] == "{":
            if depth == 0:
                break
            depth -= 1
    start, depth = i, 0
    for j in range(start, len(text)):
        if text[j] == "{":
            depth += 1
        elif text[j] == "}":
            depth -= 1
            if depth == 0:
                return text[start:j]
    return text[start:]


def faults(text):
    """The line numbers of the hovers without the time of a hover."""
    text = code(text)
    hits, offset, prop, prop_at = [], 0, "", 0
    for number, line in enumerate(text.split("\n"), 1):
        m = PROPERTY.match(line)
        if m:
            prop, prop_at = m.group(1), offset
        elif not re.match(r"^\s*[:?&|]", line):
            prop = ""
        if prop in ("visible", "opacity", "color") and POINTER.search(line):
            body = enclosing(text, prop_at)
            if "targetValue" not in body and "HoverFade on " not in body:
                hits.append(number)
        offset += len(line) + 1
    return hits


def selftest():
    bad = [
        "Item {\n    visible: area.containsMouse\n}",
        "Rectangle {\n    color: root.hovered ? a : b\n}",
        "Rectangle {\n    opacity: closeHover.hovered ? 1 : 0\n    Behavior on opacity {\n        NumberAnimation { duration: 120 }\n    }\n}",
        "Rectangle {\n    color: root.on ? a\n        : area.containsMouse ? b : c\n}",
    ]
    good = [
        "HoverInk {\n    hovered: area.containsMouse\n}",
        "Item {\n    opacity: root.hovered ? 1 : 0\n    HoverFade on opacity {}\n}",
        "Rectangle {\n    color: root.hovered ? a : b\n    Behavior on color {\n        id: f\n        ColorAnimation { duration: f.targetValue.a > 0 ? 0 : 120 }\n    }\n}",
        "Item {\n    // visible: area.containsMouse\n    visible: root.shown\n    property bool lit: area.containsMouse\n}",
        "Item {\n    visible: root.open\n    onEntered: root.hovered\n}",
    ]
    wrong = [s for s in bad if not faults(s)] + [s for s in good if faults(s)]
    for s in wrong:
        print("hover_rule: selftest:\n" + s, file=sys.stderr)
    return 1 if wrong else 0


def main():
    if "--selftest" in sys.argv[1:]:
        return selftest()
    root = Path(__file__).resolve().parents[2]
    names = subprocess.run(["git", "-C", str(root), "ls-files", "--cached", "--others", "--exclude-standard", "*.qml"], capture_output=True, text=True, check=True).stdout.split("\n")
    failed = 0
    for name in sorted(n for n in names if n and not n.startswith("tests/")):
        path = root / name
        if not path.is_file():
            continue
        hits = faults(path.read_text(encoding="utf-8"))
        if name in ALLOWED:
            if not hits:
                print(f"{name}: no longer needs its exception in tests/ci/hover_rule.py", file=sys.stderr)
                failed += 1
            continue
        for number in hits:
            print(f"{name}:{number}: a hover without its time: use HoverInk, or HoverFade on opacity (docs/design-system.md section 8)", file=sys.stderr)
            failed += 1
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
