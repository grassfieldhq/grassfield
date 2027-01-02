#!/usr/bin/env python3
"""What takes the keyboard is in view (docs/design-system.md section 11; WCAG 2.2, 2.4.11; VQ-074).

  python3 -I tests/ci/focus_in_view.py             check shell/, apps/ and ui/Grassfield/, exit 1 on any problem
  python3 -I tests/ci/focus_in_view.py --selftest  the scanner on fixed samples, with negative controls

A Flickable does not follow the keyboard's focus: Tab goes on below its edge, and nothing shows where it is. So each one holds the
shared FocusInView, with itself as the `view`, or says on its first line why it needs none: `Flickable {  // focus-ok: <reason>` (one
text or one picture, a reveal of its own). A ListView or a GridView goes to its current item by itself, and owes the same only where its
rows hold a control that Tab stops at. What FocusInView does is in tests/unit/tst_focusinview.qml.
Exempt (ALLOWED): the password prompt, which changes only with the security review (R12) and goes to the chosen account by itself.
"""
import re
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
ROOTS = ("shell", "apps", "ui/Grassfield")
ALLOWED = ("shell/security/polkit/AuthDialog.qml",)
VIEW = re.compile(r"^([ \t]*)(Flickable|ListView|GridView)[ \t]*\{(.*)$", re.M)
# A control in a row: deeper than the view's own properties and children, unless it says it takes no focus.
STOP = r"^%s[ \t]{8,}(?:activeFocusOnTab: true|.*\b(?:Button|ToolButton|Toggle|TextField|ComboBox|Slider|LinkText|CheckBox)[ \t]*\{(?!(?:\n(?![ \t]*\}).*){0,8}?\n[ \t]*focusPolicy: Qt\.NoFocus))"
OK = re.compile(r"//\s*focus-ok:\s*\S.{8,}")


def problems(text):
    """(line, what) of every Flickable that neither follows the focus nor says why."""
    out = []
    for hit in VIEW.finditer(text):
        line = text.count("\n", 0, hit.start()) + 1
        if OK.search(hit[3]):
            continue
        end = text.find("\n" + hit[1] + "}", hit.end())
        block = text[hit.end():end if end >= 0 else len(text)]
        if hit[2] != "Flickable" and not re.search(STOP % hit[1], block, re.M):
            continue
        name = re.search(r"^\s*id:\s*(\w+)", block, re.M)
        follows = re.search(r"\bFocusInView \{\s*view: (\w+)\b", block)
        if follows is None:
            out.append((line, f"a {hit[2]} that does not follow the keyboard: FocusInView, or `// focus-ok: <reason>`"))
        elif name is None or follows[1] != name[1]:
            out.append((line, f"its FocusInView looks at `{follows[1]}`, not at this view"))
    return out


def selftest():
    view = "Item {\n    Flickable {%s\n        id: page\n%s        Column {\n        }\n    }\n}\n"
    follow = "        FocusInView {\n            view: %s\n        }\n"
    rows = "Item {\n    ListView {%s\n        id: page\n%s        delegate: Item {\n            Row {\n                %s {\n                }\n            }\n        }\n    }\n}\n"
    samples = ((view % ("", ""), 1), (view % ("", follow % "page"), 0), (view % ("", follow % "other"), 1),
               (view % ("  // focus-ok: one text, no control", ""), 0), (view % ("  // focus-ok: no", ""), 1),
               (view % ("", "") + view % ("", follow % "page"), 1), ("ListView {\n}\n", 0),
               (rows % ("", "", "Button"), 1), (rows % ("", follow % "page", "Button"), 0), (rows % ("  // focus-ok: reveal() below goes to the row", "", "Button"), 0),
               (rows % ("", "", "Icon"), 0), (rows % ("", "", "CheckBox {\n                    focusPolicy: Qt.NoFocus\n                }\n                Row"), 0),
               ("Flickable {\n    id: root\n\n    FocusInView {\n        view: root\n    }\n}\n", 0))
    wrong = [k for k, (text, want) in enumerate(samples) if len(problems(text)) != want]
    print("focus_in_view selftest:", "FAIL: samples %s" % wrong if wrong else "ok")
    return 1 if wrong else 0


def main():
    if "--selftest" in sys.argv[1:]:
        return selftest()
    bad = seen = 0
    for root in ROOTS:
        for path in sorted((REPO / root).rglob("*.qml")):
            rel = path.relative_to(REPO).as_posix()
            if rel in ALLOWED:
                continue
            text = path.read_text(encoding="utf-8")
            seen += len(VIEW.findall(text))
            for line, what in problems(text):
                bad += 1
                print(f"{rel}:{line}: {what}")
    if seen < 20:
        bad += 1
        print(f"only {seen} views found: the check no longer reads the tree")
    print("focus_in_view:", "FAIL" if bad else f"ok, {seen} views")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
