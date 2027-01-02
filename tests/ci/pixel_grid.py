#!/usr/bin/env python3
"""One device pixel grid: every hairline, seam, stroke and snapped position comes from Grassfield.Ui's PixelGrid (ADR-0073;
UI audit of 2026-12-12, C2, P and K10).

  python3 -I tests/ci/pixel_grid.py             check the QML and JS of ui/Grassfield, shell/ and apps/, exit 1 on any problem
  python3 -I tests/ci/pixel_grid.py --selftest  the scanner on fixed samples, with negative controls

On Wayland a screen's ratio (`Screen.devicePixelRatio`, a ShellScreen's or a QScreen's `devicePixelRatio`) is wl_output's
integer scale, 2 on a 1.25 output, while a window that uses fractional scaling is drawn at 1.25. A hairline computed from the
screen's ratio is then 0.625 device px and every snapped position lands on a half-pixel grid that is not the device's. The
audit counted 58 such reads and 27 to 29 local `hairline` or `seam` formulas. This check fails on:

- a read of a screen's ratio (`Screen.devicePixelRatio`, `modelData.devicePixelRatio`, `screen.devicePixelRatio`,
  `screenInfo.devicePixelRatio`) anywhere but as the fallback argument of `PixelGrid.ratio(…)` on the same line;
- a local hairline, stroke or snap formula: `1 / Math.max(1, …)`, `Math.max(1, Math.round(w * …PixelRatio))`, or
  `Math.round(… * …PixelRatio) / …PixelRatio` and their `dpr` spellings, which PixelGrid.hairline, stroke and snap replace;
- the room of the focus ring added up from its two tokens: at 1.25 the ring takes 5.6 px and not 5, `PixelGrid.ringRoom` (VQ-075).

A line that must keep a screen's ratio (a picture decoded for the whole output, the capture of an output at its own scale) says
why on the line: `// pixel-ok: <reason>`. PixelGrid.js itself is the one place the formulas live.
"""
import re
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
ROOTS = ("ui/Grassfield", "shell", "apps")
OWNER = "ui/Grassfield/Ui/PixelGrid.js"
SCREEN_RATIO = re.compile(r"\b(Screen|modelData|screen|screenInfo|ShellScreen)\.devicePixelRatio\b")
RATIO_CALL = re.compile(r"PixelGrid\.ratio\(")
LOCAL_HAIRLINE = re.compile(r"\b1\s*/\s*Math\.max\(\s*1\s*,")
LOCAL_STROKE = re.compile(r"Math\.max\(\s*1\s*,\s*Math\.round\([^;]*\*\s*[\w.]*(?:[Pp]ixelRatio|dpr)\b")
LOCAL_SNAP = re.compile(r"Math\.(round|ceil|floor)\([^;]*\*\s*[\w.]*(?:[Pp]ixelRatio|dpr)\b\s*\)\s*/\s*[\w.]*(?:[Pp]ixelRatio|dpr)\b")
RING_ROOM = re.compile(r"\bcontrolFocus(Outline|Gap)\s*\+\s*Tokens\.controlFocus(Outline|Gap)\b")
OK = re.compile(r"//\s*pixel-ok:\s*\S.{8,}")


def strip_comment(line):
    """The code of a line, without a trailing // comment (a // inside a string is rare in these files and kept)."""
    in_str = None
    for i, c in enumerate(line):
        if in_str:
            if c == in_str and line[i - 1] != "\\":
                in_str = None
        elif c in "\"'`":
            in_str = c
        elif c == "/" and line[i + 1 : i + 2] == "/":
            return line[:i]
    return line


def scan(text):
    """Problems of one file's text: [(line number, message)]."""
    problems = []
    for n, raw in enumerate(text.splitlines(), 1):
        if OK.search(raw):
            continue
        code = strip_comment(raw)
        if not code.strip():
            continue
        for m in SCREEN_RATIO.finditer(code):
            call = RATIO_CALL.search(code)
            if not (call and call.start() < m.start()):
                problems.append((n, "reads a screen's ratio (%s): use PixelGrid.ratio(Window.window, Screen.devicePixelRatio)" % m.group(0)))
        if LOCAL_HAIRLINE.search(code):
            problems.append((n, "a local hairline formula (1 / Math.max(1, …)): use PixelGrid.hairline(pixelRatio)"))
        if LOCAL_STROKE.search(code):
            problems.append((n, "a local stroke formula (Math.max(1, Math.round(w * ratio))): use PixelGrid.stroke(w, pixelRatio)"))
        if LOCAL_SNAP.search(code):
            problems.append((n, "a local snap formula (Math.round(v * ratio) / ratio): use PixelGrid.snap, snapUp or stroke"))
        if RING_ROOM.search(code):
            problems.append((n, "the room of the focus ring from its two tokens: use PixelGrid.ringRoom(line, gap, pixelRatio)"))
    return problems


def files(root):
    for top in ROOTS:
        base = root / top
        if not base.exists():
            continue
        for p in sorted(base.rglob("*")):
            if p.suffix in (".qml", ".js") and p.is_file():
                rel = p.relative_to(root).as_posix()
                if rel != OWNER:
                    yield rel, p


def run(root):
    bad = 0
    for rel, p in files(root):
        for n, msg in scan(p.read_text(encoding="utf-8", errors="replace")):
            print("%s:%d: %s" % (rel, n, msg))
            bad += 1
    return bad


def selftest():
    cases = [
        ("readonly property real hairline: 1 / Math.max(1, Screen.devicePixelRatio)", 2),
        ("property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)", 0),
        ("width: Math.max(1, Math.round(Tokens.appsBorderWidth * Screen.devicePixelRatio)) / Math.max(1, Screen.devicePixelRatio)", 3),
        ("x: Math.round((root.width - w) / 2 * root.pixelRatio) / root.pixelRatio", 1),
        ("x: PixelGrid.snap((root.width - w) / 2, root.pixelRatio)", 0),
        ("sourceSize: Qt.size(w * Screen.devicePixelRatio, h) // pixel-ok: the wallpaper is decoded for the whole output", 0),
        ("// a comment about Screen.devicePixelRatio and 1 / Math.max(1, x)", 0),
        ("readonly property real hairline: 1 / Math.max(1, modelData ? modelData.devicePixelRatio : 1)", 2),
        ("const d = v * root.dpr;", 0),
        ("return (odd ? Math.floor(d) + 0.5 : Math.round(d * k)) / k;", 0),
        ("y: Math.round(v * dpr) / dpr", 1),
        ("anchors.margins: -(Tokens.controlFocusOutline + Tokens.controlFocusGap)", 1),
        ("anchors.margins: PixelGrid.ringRoom(Tokens.controlFocusOutline, Tokens.controlFocusGap, root.pixelRatio)", 0),
        ("readonly property int deviceStroke: Math.max(1, Math.round(root.stroke * root.dpr))", 1),
    ]
    failed = 0
    for text, want in cases:
        got = len(scan(text))
        ok = got == want
        failed += not ok
        print("%s: %d problem(s), want %d: %s" % ("PASS" if ok else "FAIL", got, want, text[:90]))
    if failed:
        print("pixel_grid selftest: %d case(s) failed" % failed)
        return 1
    print("pixel_grid selftest: ok (%d cases)" % len(cases))
    return 0


def main(argv):
    if "--selftest" in argv:
        return selftest()
    bad = run(REPO)
    if bad:
        print("pixel_grid: %d problem(s): one device pixel grid, PixelGrid (ADR-0073)" % bad)
        return 1
    print("pixel_grid: ok (every hairline and snap through PixelGrid; the ratio is the window's)")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
