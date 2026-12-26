#!/usr/bin/env python3
"""What the arrows reach is said by a screen reader (cahier des charges R-8.2; the audit of 2026-12-24, A8-05).

  python3 -I tests/ci/spoken_selection.py             check shell/, apps/ and ui/, exit 1 on any problem
  python3 -I tests/ci/spoken_selection.py --selftest  the scanner on fixed samples, with negative controls

A list whose keyboard focus stays on the list itself (or in its search field) moves only a selection: `Accessible.selected` alone
is not announced, and the person hears nothing at each arrow. An element that says `Accessible.selected:` therefore either

  - reports itself as the focus: `Accessible.focused:` in the same element, or
  - is a row of a ListView or a GridView whose `currentIndex:` follows the selection (the current row holds the view's focus),

or its file is in ALLOWED, with the reason why no arrow moves a selection there.
"""
import re
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
ROOTS = ("shell", "apps", "ui/Grassfield")
ALLOWED = {
    "shell/desktop/DesktopIcon.qml": "its Accessible.focused is given by IconsView.qml, which knows the current icon",
    "shell/overlay/ForceQuitPanel.qml": "its list moves its own currentIndex (keyNavigationEnabled)",
    "apps/files/qml/ConnectWindow.qml": "a favourite is chosen with the pointer or its own button; no arrow moves a selection",
    "apps/files/qml/TabBar.qml": "each tab is a control of its own; no arrow moves a selection",
    "apps/settings/qml/LoginItemRow.qml": "each row is a Tab stop (SettingsRow.activatable)",
    "ui/Grassfield/Ui/HorizonPager.qml": "each page is a control of its own; no arrow moves a selection",
}
# Surfaces that draw their selection without `Accessible.selected`: how many of their elements say they are the one reached.
FOCUSED = {
    "shell/overview/OverviewWindow.qml": 4,  # a desktop, its name, a window, a minimized window
    "shell/switcher/SwitcherWindow.qml": 1,
    "shell/apps/AppsCell.qml": 1,
}
SELECTED = re.compile(r"^(\s*)Accessible\.selected:", re.M)
CURRENT = re.compile(r"^\s*currentIndex: ", re.M)


def without_comments(text):
    return "\n".join(re.sub(r"(^|\s)//.*$", "", line) for line in text.split("\n"))


def problems(name, text):
    text = without_comments(text)
    if name in ALLOWED or CURRENT.search(text):
        return []
    out = []
    for m in SELECTED.finditer(text):
        # The same element: the lines round it at its own indentation, up to a line less indented.
        lines, at, pad = text.split("\n"), text.count("\n", 0, m.start(1)), len(m.group(1))
        block = []
        for step in (-1, 1):
            i = at
            while 0 <= i < len(lines) and (not lines[i].strip() or len(lines[i]) - len(lines[i].lstrip()) >= pad):
                block.append(lines[i])
                i += step
        if not any(re.match(r"\s{%d}Accessible\.focused:" % pad, line) for line in block):
            out.append("%s:%d: a selection no screen reader says: add Accessible.focused, or bind the view's currentIndex" % (name, at + 1))
    return out


def selftest():
    row = "Item {\n    Repeater {\n        Item {\n            Accessible.role: Accessible.ListItem\n%s        }\n    }\n}\n"
    bad = [row % "            Accessible.selected: a\n", row % "            Accessible.selected: a\n            // Accessible.focused: a\n",
           "Item {\n    Accessible.focused: x\n    Item {\n        Accessible.selected: a\n    }\n}\n"]
    good = [row % "            Accessible.selected: a\n            Accessible.focused: a\n", row % "            Accessible.focused: a\n\n            width: 3\n            Accessible.selected: a\n",
            "ListView {\n    currentIndex: root.at\n    delegate: Item {\n        Accessible.selected: a\n    }\n}\n", row % ""]
    wrong = [s for s in bad if not problems("x.qml", s)] + [s for s in good if problems("x.qml", s)]
    for s in wrong:
        print("selftest: wrong answer for:\n" + s)
    return 1 if wrong else 0


def main():
    if sys.argv[1:] == ["--selftest"]:
        return selftest()
    found, seen = [], set()
    for root in ROOTS:
        for path in sorted((REPO / root).rglob("*.qml")):
            name, text = path.relative_to(REPO).as_posix(), path.read_text(encoding="utf-8")
            if SELECTED.search(without_comments(text)):
                seen.add(name)
                found += problems(name, text)
    found += ["%s: in ALLOWED, but it has no Accessible.selected any more" % n for n in ALLOWED if n not in seen]
    for name, count in FOCUSED.items():
        have = without_comments((REPO / name).read_text(encoding="utf-8")).count("Accessible.focused:")
        if have < count:
            found.append("%s: %d elements say Accessible.focused, %d are reached with the arrows" % (name, have, count))
    print("\n".join(found) if found else "spoken_selection: %d files, every selection the arrows move is said" % len(seen))
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())
