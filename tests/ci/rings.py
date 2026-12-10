#!/usr/bin/env python3
"""The three rings are components, never redrawn by hand (UI audit of 2026-12-09, T4 and section 7; docs/design-system.md
sections 11, 12.13 and 12.19).

  python3 -I tests/ci/rings.py             check shell/, apps/ and ui/Grassfield/, exit 1 on any problem
  python3 -I tests/ci/rings.py --selftest  the scanner on fixed samples, with negative controls

Grassfield.Ui draws the keyboard focus ring (FocusRing: control.focusOutline outside the shape, with its gap), the selection
ring (SelectionRing: selection.ringWidth in the horizon line's colour, outside or inside) and the drop ring (DropRing). A
`border.width` set from one of their widths, or from any token that refers to one (tokens.json "ref", followed to the end), is
a ring redrawn by hand: it drifts (the audit found the Overview's rings, the Switcher's, Search's and Settings' each written
again) and misses the fallback colour and the concentric corner. It fails here.

A border that is not a ring (a filled field's own edge, a dragged ghost) says so on its line: `// ring-ok: <reason>`.
Exempt paths (ALLOWED), each for its reason: the security process and the login screens (R12: they change only with the
security review) and the Settings app, whose rows another change rebuilds on the shared components (listed file by file, so
a new Settings file is checked).
"""
import json
import os
import re
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
ROOTS = ("shell", "apps", "ui/Grassfield")
COMPONENTS = ("ui/Grassfield/Ui/FocusRing.qml", "ui/Grassfield/Ui/SelectionRing.qml", "ui/Grassfield/Ui/DropRing.qml")
# The ring widths: these and every token whose reference chain ends at one.
ROOT_TOKENS = ("control.focusOutline", "control.focusRing", "selection.ringWidth", "drop.ringWidth")
ALLOWED = {
    "shell/security/": "R12: the security process changes only with the security review",
    "packaging/greetd/": "R12: the login screen changes only with the security review",
    # The Settings app's rows are rebuilt on the shared components by the Settings change of the UI audit's lot B (one row
    # anatomy); its hand-drawn rings go with it. File by file, so that no new file joins them.
    "apps/settings/qml/NetworkRow.qml": "Settings rows: rebuilt on the shared components by the Settings row change (UI audit 8.4)",
    "apps/settings/qml/BluetoothDeviceRow.qml": "Settings rows: rebuilt on the shared components by the Settings row change (UI audit 8.4)",
    "apps/settings/qml/WallpaperGrid.qml": "Settings rows: the chosen wallpaper's ring moves to SelectionRing with the Settings row change (UI audit 10.4)",
    "apps/settings/qml/AccentPicker.qml": "Settings rows: rebuilt on the shared components by the Settings row change (UI audit 8.4)",
    "apps/settings/qml/ChoicePicker.qml": "Settings rows: rebuilt on the shared components by the Settings row change (UI audit 8.4)",
    "apps/settings/qml/DisplayHeader.qml": "Settings rows: rebuilt on the shared components by the Settings row change (UI audit 8.4)",
}
BORDER = re.compile(r"\bborder\.width\s*:\s*(.*)$")
OK = re.compile(r"//\s*ring-ok:\s*\S.{8,}")


def camel(path):
    first, *rest = path.split(".")
    return first + "".join(p[:1].upper() + p[1:] for p in rest)


def ring_tokens(data):
    """QML names of the ring widths and of every token that refers to one."""
    leaves = {}

    def walk(node, path):
        if isinstance(node, dict) and "value" in node:
            leaves[".".join(path)] = node
            return
        if isinstance(node, dict):
            for key, child in node.items():
                if not key.startswith("_") and isinstance(child, dict):
                    walk(child, path + [key])

    walk(data, [])

    def ends_at_ring(path, seen=()):
        if path in ROOT_TOKENS:
            return True
        leaf = leaves.get(path)
        if not leaf or "ref" not in leaf or "minus" in leaf or "times" in leaf or path in seen:
            return False
        return ends_at_ring(leaf["ref"], seen + (path,))

    return {camel(p) for p in leaves if ends_at_ring(p)}


def problems_in(src, rel, names):
    out = []
    pattern = re.compile(r"\bTokens\.(" + "|".join(sorted(map(re.escape, names))) + r")\b")
    for n, line in enumerate(src.splitlines(), 1):
        m = BORDER.search(line)
        if not m:
            continue
        hit = pattern.search(m.group(1))
        if hit and not OK.search(line):
            out.append(f"{rel}:{n}: border.width from Tokens.{hit.group(1)}: a ring drawn by hand; use FocusRing, SelectionRing "
                       f"or DropRing (or say `// ring-ok: <reason>` on the line where the border is not a ring)")
    return out


def allowed(rel):
    return rel in COMPONENTS or any(rel == k or (k.endswith("/") and rel.startswith(k)) for k in ALLOWED)


def scan(names):
    errors, seen_allowed = [], set()
    for root in ROOTS:
        for d, _, files in os.walk(REPO / root):
            for f in files:
                if not f.endswith(".qml") or f == "Tokens.qml":
                    continue
                rel = (Path(d) / f).relative_to(REPO).as_posix()
                if allowed(rel):
                    seen_allowed.add(rel)
                    continue
                errors += problems_in((Path(d) / f).read_text(encoding="utf-8"), rel, names)
    for key in ALLOWED:
        if not key.endswith("/") and not (REPO / key).exists():
            errors.append(f"ALLOWED names {key}, which does not exist: remove it")
    return errors


def selftest():
    data = {"control": {"focusOutline": {"value": 3, "source": "s"}, "focusRing": {"value": 2, "source": "s"}},
            "selection": {"ringWidth": {"value": 3, "source": "s"}},
            "drop": {"ringWidth": {"value": 3, "ref": "selection.ringWidth", "source": "s"}},
            "switcher": {"ringWidth": {"value": 3, "ref": "drop.ringWidth", "source": "s"},
                         "halfRing": {"value": 1.5, "ref": "selection.ringWidth", "times": 0.5, "source": "s"},
                         "pad": {"value": 3, "source": "s"}}}
    names = ring_tokens(data)
    ok = names == {"controlFocusOutline", "controlFocusRing", "selectionRingWidth", "dropRingWidth", "switcherRingWidth"}
    print(("PASS" if ok else "FAIL") + f": the ring widths and their references, followed to the end -> {sorted(names)}")
    cases = [
        ("Rectangle {\n    border.width: Tokens.controlFocusOutline\n}\n", 1),
        ("Rectangle {\n    border.width: Tokens.selectionRingWidth\n}\n", 1),
        ("Rectangle {\n    border.width: Tokens.switcherRingWidth\n}\n", 1),  # an alias two references away
        ("Rectangle {\n    border.width: root.on ? Tokens.dropRingWidth : 0\n}\n", 1),  # a ternary's branch
        ("Rectangle {\n    border.width: Tokens.controlFocusOutline // ring-ok: a filled field's own edge\n}\n", 0),
        ("Rectangle {\n    border.width: Tokens.controlFocusOutline // ring-ok:\n}\n", 1),  # no reason
        ("Rectangle {\n    border.width: Tokens.switcherPad\n}\n", 0),  # equal to 3, no reference: not a ring width
        ("Rectangle {\n    border.width: Tokens.switcherHalfRing\n}\n", 0),  # derived with times: its own measure
        ("Rectangle {\n    border.width: win.hairline\n}\n", 0),
        ("SelectionRing {\n    shapeRadius: Tokens.radiusGroup\n}\n", 0),
        ("Item {\n    anchors.margins: -Tokens.controlFocusOutline\n}\n", 0),  # a width used for room, not drawn
    ]
    for src, want in cases:
        got = len(problems_in(src, "x.qml", names))
        good = got == want
        ok &= good
        print(("PASS" if good else "FAIL") + f": {src.splitlines()[1].strip()!r} -> {got} (want {want})")
    for rel, want in (("shell/security/lock/LockView.qml", True), ("ui/Grassfield/Ui/FocusRing.qml", True),
                      ("apps/settings/qml/NetworkRow.qml", True), ("apps/settings/qml/NewPane.qml", False),
                      ("shell/overview/OverviewWindow.qml", False)):
        good = allowed(rel) == want
        ok &= good
        print(("PASS" if good else "FAIL") + f": allowed({rel}) -> {allowed(rel)} (want {want})")
    return 0 if ok else 1


def main():
    if "--selftest" in sys.argv[1:]:
        return selftest()
    names = ring_tokens(json.loads((REPO / "ui" / "tokens" / "tokens.json").read_text(encoding="utf-8")))
    errors = scan(names)
    if errors:
        print("rings: rings drawn by hand (docs/design-system.md sections 11, 12.13, 12.19):\n  " + "\n  ".join(errors))
        return 1
    print(f"rings: ok ({len(names)} ring widths; FocusRing, SelectionRing and DropRing draw them; {len(ALLOWED)} exempt paths)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
