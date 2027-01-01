#!/usr/bin/env python3
"""Every interface animation moves on one of Grassfield's curves (docs/design-system.md section 8; cahier des charges R-7.1).

  python3 -I tests/ci/motion_curves.py             check shell/, apps/ and ui/Grassfield/, exit 1 on any problem
  python3 -I tests/ci/motion_curves.py --selftest  the scanner on fixed samples, with negative controls

A NumberAnimation, ColorAnimation or PropertyAnimation declares `easing.type: Easing.BezierSpline` and an
`easing.bezierCurve` taken from the motion tokens (Appearance.curve, curveEnter, curveExit, curvePanel, or Tokens.motionCurve*).
Without one it falls back to Qt's linear curve, and a named Qt curve (InOutQuad, OutCubic…) is a second vocabulary: the UI audit
of 2026-12-09 (T5) counted 61 of 135 animations on the linear fallback and five named curves.

Exempt, each for its reason (ALLOWED): the security process and the login screens (R12: their motion moves only with the
security review), the ambient motions (a picture crossfade, the saver's drift, a video's settle: a constant blend, not an
interface gesture), the Overview's progress, linear by design (each element eases on its own), the drop of the "In progress"
capsule on its way out (OngoingCapsule, ADR-0126: its height and its width each ease on their own curve of the motion tokens, in
DropPath), and the horizon line's wait (HorizonProgress `waiting`, owner decision Q-53): its length is the time left before a
spring-loaded target opens, so it fills at the clock's pace. The hills of José's microphone go round without an end, and a curve
would stop them at each turn.
"""
import os
import re
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
ROOTS = ("shell", "apps", "ui/Grassfield")
ALLOWED = {
    "shell/security/": "R12: the security process moves only with the security review",
    "ui/Grassfield/Ui/ShakeCue.qml": "R12: the lock's wrong-password cue, drawn by the security process",
    "shell/desktop/WallpaperVideo.qml": "ambient: a video's playback rate settles",
    "shell/desktop/WallpaperFader.qml": "ambient: two wallpapers crossfade at a constant blend",
    "shell/saver/SaverView.qml": "ambient: the saver's drift and its pictures' crossfade",
    "shell/saver/Saver.qml": "ambient: the saver fades in over the idle desktop",
}
LINEAR_OK = ("shell/overview/OverviewWindow.qml", "shell/menubar/OngoingCapsule.qml", "ui/Grassfield/Ui/HorizonProgress.qml", "shell/jose/Hills.qml")
ANIM = re.compile(r"\b(NumberAnimation|ColorAnimation|PropertyAnimation)\s*\{")
CURVE = re.compile(r"easing\.bezierCurve:\s*(Appearance\.curve(Enter|Exit|Panel)?|Tokens\.motionCurve[A-Z]\w*|[^\n]*\?\s*Tokens\.motionCurve\w+\s*:\s*Tokens\.motionCurve\w+)")


def blocks(src):
    for m in ANIM.finditer(src):
        i, depth = m.end(), 1
        while depth and i < len(src):
            if src[i] == "{":
                depth += 1
            elif src[i] == "}":
                depth -= 1
            i += 1
        yield src.count("\n", 0, m.start()) + 1, src[m.start():i]


def problems_in(src, rel):
    out = []
    for line, block in blocks(src):
        if "\n" not in block:
            continue  # one-line placeholders (a function's argument) are not animations
        if "Easing.Linear" in block and rel in LINEAR_OK:
            continue
        named = re.search(r"easing\.type:\s*Easing\.(\w+)", block)
        if named and named.group(1) != "BezierSpline":
            out.append(f"{rel}:{line}: Qt's named curve Easing.{named.group(1)}, not a motion token")
        elif not named or not CURVE.search(block):
            out.append(f"{rel}:{line}: no curve from the motion tokens (Qt's linear fallback)")
    return out


def allowed(rel):
    return any(rel == k or (k.endswith("/") and rel.startswith(k)) for k in ALLOWED)


def scan():
    errors = []
    count = 0
    for root in ROOTS:
        for d, _, files in os.walk(REPO / root):
            for f in files:
                if not f.endswith(".qml") or f == "Tokens.qml":
                    continue
                path = Path(d) / f
                rel = path.relative_to(REPO).as_posix()
                if allowed(rel):
                    continue
                src = path.read_text(encoding="utf-8")
                count += sum(1 for _ in blocks(src))
                errors += problems_in(src, rel)
    return count, errors


def selftest():
    good = "NumberAnimation {\n    duration: Appearance.duration(Tokens.motionFast)\n    easing.type: Easing.BezierSpline\n    easing.bezierCurve: Appearance.curve\n}\n"
    enter = good.replace("Appearance.curve\n", "Appearance.curveEnter\n")
    token = good.replace("Appearance.curve\n", "Tokens.motionCurveExit\n")
    choice = good.replace("Appearance.curve\n", "root.shown ? Tokens.motionCurveEnter : Tokens.motionCurveExit\n")
    bare = "ColorAnimation {\n    duration: Appearance.duration(Tokens.motionFast)\n}\n"
    named = "NumberAnimation {\n    duration: 120\n    easing.type: Easing.OutCubic\n}\n"
    spline_no_curve = "NumberAnimation {\n    easing.type: Easing.BezierSpline\n}\n"
    literal_curve = good.replace("Appearance.curve\n", "[0.4, 0, 0.2, 1, 1, 1]\n")
    one_line = "function f(a: NumberAnimation {}) {}\n"
    cases = [(good, 0), (enter, 0), (token, 0), (choice, 0), (bare, 1), (named, 1), (spline_no_curve, 1), (literal_curve, 1), (one_line, 0)]
    ok = True
    for src, want in cases:
        got = len(problems_in(src, "x.qml"))
        print(("PASS" if got == want else "FAIL") + f": {src.splitlines()[0]!r}... -> {got} (want {want})")
        ok &= got == want
    if not allowed("shell/security/lock/LockView.qml") or allowed("shell/dock/Dock.qml"):
        print("FAIL: the allow list")
        ok = False
    return 0 if ok else 1


def main():
    if "--selftest" in sys.argv[1:]:
        return selftest()
    count, errors = scan()
    if errors:
        print("motion_curves: animations off Grassfield's curves (docs/design-system.md section 8):\n  " + "\n  ".join(errors))
        return 1
    print(f"motion_curves: ok ({count} animations on the motion tokens' curves; {len(ALLOWED)} exempt paths)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
