#!/usr/bin/env python3
"""One component per role: the popover and the text field are never drawn by hand again (UI audit of 2026-12-12, K5 and K6;
docs/design-system.md sections 12.8, 12.10 and 16.1, "Components").

  python3 -I tests/ci/components.py             check shell/, apps/, ui/Grassfield/ and packaging/greetd/ui/, exit 1 on any problem
  python3 -I tests/ci/components.py --selftest  the scanner on fixed samples, with negative controls

Two forms came back one surface at a time until the audit found seven popovers and nine text fields made by hand:

- A popover's tail is Grassfield.Ui's Popover (`tailEdge`, `tailAt`): a `Shape` whose body speaks of a tail (a tail token such
  as Tokens.popoverTailWidth, an id or property named tail) anywhere else is a popover redrawn by hand. It fails here.
- A text entry is Grassfield.Ui's TextField, TextArea, SearchField, PasswordField or SpinBox, which bring the one fill
  (FieldFrame), the field height and the focus ring: an `Accessible.EditableText` role anywhere else is a field redrawn by hand. A read-only text
  that can be selected and copied (a log, a detail) is no field: its block says `Accessible.readOnly: true` and passes.

Exempt files (ALLOWED), each for its reason; the security process and the login screen change only with the security review
(R12).
"""
import os
import re
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
ROOTS = ("shell", "apps", "ui/Grassfield", "packaging/greetd/ui")
# The components that own the two forms.
TAIL_OWNERS = ("ui/Grassfield/Ui/Popover.qml",)
FIELD_OWNERS = ("ui/Grassfield/Ui/TextField.qml", "ui/Grassfield/Ui/TextArea.qml", "ui/Grassfield/Ui/SearchField.qml",
                "ui/Grassfield/Ui/PasswordField.qml", "ui/Grassfield/Ui/SpinBox.qml")
ALLOWED_TAILS = {
    "shell/overlay/DockMenu.qml": "a menu of the menu class (section 12.6), not a popover: its tail is the Dock menu's, the "
                                  "drawing Popover's tail took its size from (tst_popover pins the two widths together)",
    "ui/Grassfield/Ui/Tooltip.qml": "a tooltip's pointer under the Dock's label, not a popover",
    "shell/overlay/StackPopup.qml": "the Dock stack is a Mist panel of the panel class with a panel's elevation (R-4.2.3), not a "
                                    "popover: on Popover it would take the menu's elevation and shadow; to be judged in session "
                                    "(docs/design-system.md section 16.3, Dock)",
}
ALLOWED_FIELDS = {
    "apps/screenshot/qml/AnnotationLayer.qml": "the text typed on the picture is the annotation itself, drawn in the "
                                               "annotation's colour and size over the image, not a field",
}
ALLOWED_PATHS = {
    "shell/security/": "R12: the security process changes only with the security review",
    "packaging/greetd/": "R12: the login screen changes only with the security review",
}
OPEN = re.compile(r"^\s*([A-Z][A-Za-z0-9_.]*)\s*\{\s*$")
TAIL = re.compile(r"\btail|[a-z]Tail|\bTail")
EDITABLE = re.compile(r"\bAccessible\.role\s*:\s*[^\n]*\bAccessible\.EditableText\b")
READ_ONLY = re.compile(r"\bAccessible\.readOnly\s*:\s*true\b")


def code_lines(src):
    """The source's lines without their // comments (a URL's // inside a string is rare in QML and harmless here)."""
    return [line.split("//", 1)[0] for line in src.splitlines()]


def blocks(lines):
    """(type, start, end) of every object block "Type {" ... its matching "}" (brace depth)."""
    stack, out = [], []
    for i, line in enumerate(lines):
        m = OPEN.match(line)
        if m:
            stack.append((m.group(1), i))
            continue
        for ch in line:
            if ch == "{":
                stack.append((None, i))
            elif ch == "}" and stack:
                kind, start = stack.pop()
                if kind is not None:
                    out.append((kind, start, i))
    return out


def own_body(lines, spans, start, end):
    """The block's own lines: the bodies of the objects nested in it do not count."""
    nested = [(a, b) for (_, a, b) in spans if start < a and b <= end]
    return "\n".join(lines[k] for k in range(start, end + 1) if not any(a <= k <= b for (a, b) in nested))


def tail_problems(src, rel):
    lines = code_lines(src)
    out = []
    for kind, start, end in blocks(lines):
        if kind != "Shape":
            continue
        body = "\n".join(lines[start:end + 1])
        if TAIL.search(body):
            out.append(f"{rel}:{start + 1}: a Shape that draws a tail: a popover drawn by hand; use Grassfield.Ui's Popover "
                       f"(tailEdge, tailAt)")
    return out


def field_problems(src, rel):
    lines = code_lines(src)
    spans = blocks(lines)
    out = []
    for i, line in enumerate(lines):
        if not EDITABLE.search(line):
            continue
        inner = [(a, b) for (_, a, b) in spans if a < i <= b]
        start, end = max(inner) if inner else (0, len(lines) - 1)
        if READ_ONLY.search(own_body(lines, spans, start, end)):
            continue
        out.append(f"{rel}:{i + 1}: an EditableText role: a text field drawn by hand; use Grassfield.Ui's TextField, "
                   f"SearchField or PasswordField (a selectable read-only text says Accessible.readOnly: true)")
    return out


def exempt(rel):
    return any(rel.startswith(k) for k in ALLOWED_PATHS)


def scan():
    errors = []
    for root in ROOTS:
        for d, _, files in os.walk(REPO / root):
            for f in files:
                if not f.endswith(".qml") or f == "Tokens.qml":
                    continue
                path = Path(d) / f
                rel = path.relative_to(REPO).as_posix()
                if exempt(rel):
                    continue
                src = path.read_text(encoding="utf-8")
                if rel not in TAIL_OWNERS and rel not in ALLOWED_TAILS:
                    errors += tail_problems(src, rel)
                if rel not in FIELD_OWNERS and rel not in ALLOWED_FIELDS:
                    errors += field_problems(src, rel)
    for table in (ALLOWED_TAILS, ALLOWED_FIELDS):
        for rel in table:
            if not (REPO / rel).exists():
                errors.append(f"an exemption names {rel}, which does not exist: remove it")
    for rel in TAIL_OWNERS + FIELD_OWNERS:
        if not (REPO / rel).exists():
            errors.append(f"the component {rel} does not exist")
    return errors


def selftest():
    ok = True
    tails = [
        ("Item {\n    Shape {\n        width: Tokens.popoverTailWidth\n        ShapePath {}\n    }\n}\n", 1),
        ("Item {\n    Shape {\n        id: tail\n    }\n}\n", 1),
        ("Item {\n    Shape {\n        width: Tokens.dockMenuTailWidth // a menu's\n    }\n}\n", 1),
        ("Item {\n    Shape {\n        width: Tokens.iconSize // a tail in a comment only\n    }\n}\n", 0),
        ("Item {\n    Shape {\n        ShapePath {\n            PathArc {}\n        }\n    }\n}\n", 0),  # a shape that is no tail
        ("Popover {\n    tailEdge: \"top\"\n    tailAt: 40\n}\n", 0),  # the component used, not drawn
    ]
    for src, want in tails:
        got = len(tail_problems(src, "x.qml"))
        good = got == want
        ok &= good
        print(("PASS" if good else "FAIL") + f": tail {src.splitlines()[1].strip()!r}... -> {got} (want {want})")
    fields = [
        ("Item {\n    TextInput {\n        Accessible.role: Accessible.EditableText\n    }\n}\n", 1),
        ("Item {\n    TextEdit {\n        readOnly: true\n        Accessible.role: Accessible.EditableText\n        Accessible.readOnly: true\n    }\n}\n", 0),
        ("Item {\n    TextInput {\n        Accessible.role: Accessible.EditableText\n        Item {\n            Accessible.readOnly: true\n        }\n    }\n}\n", 1),  # a nested object's readOnly does not count
        ("Item {\n    TextInput {\n        // Accessible.role: Accessible.EditableText\n    }\n}\n", 0),  # a comment
        ("Item {\n    TextField {\n        accessibleName: \"Name\"\n    }\n}\n", 0),
        ("Item {\n    Text {\n        Accessible.role: root.editing ? Accessible.EditableText : Accessible.StaticText\n    }\n}\n", 1),
    ]
    for src, want in fields:
        got = len(field_problems(src, "x.qml"))
        good = got == want
        ok &= good
        print(("PASS" if good else "FAIL") + f": field {src.splitlines()[1].strip()!r}... -> {got} (want {want})")
    for rel, want in (("shell/security/polkit/AuthDialog.qml", True), ("packaging/greetd/ui/GreeterScreen.qml", True),
                      ("shell/overlay/EmojiPanel.qml", False), ("apps/files/qml/RenameField.qml", False)):
        good = exempt(rel) == want
        ok &= good
        print(("PASS" if good else "FAIL") + f": exempt({rel}) -> {exempt(rel)} (want {want})")
    return 0 if ok else 1


def main():
    if "--selftest" in sys.argv[1:]:
        return selftest()
    errors = scan()
    if errors:
        print("components: forms drawn by hand (docs/design-system.md sections 12.8, 12.10, 16.1):\n  " + "\n  ".join(errors))
        return 1
    print(f"components: ok (Popover draws the tails, {len(FIELD_OWNERS)} shared fields the text entries; "
          f"{len(ALLOWED_TAILS) + len(ALLOWED_FIELDS)} motivated exemptions, {len(ALLOWED_PATHS)} exempt paths)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
