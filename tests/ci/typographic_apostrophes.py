#!/usr/bin/env python3
"""A visible string never carries a straight apostrophe or straight quotes: they are the typographic ’ “ ”. And a percentage is
written as English does, "80%": the space of other languages is in their catalogue (audit of 2026-12-26, A7-34).

  python3 -I tests/ci/typographic_apostrophes.py            check the sources, the catalogue and the polkit messages, exit 1 on a hit
  python3 -I tests/ci/typographic_apostrophes.py --selftest the scanner on fixed samples
  python3 -I tests/ci/typographic_apostrophes.py --fix      rewrite the apostrophes of the QML in place (never in an allowlisted file)

Grassfield's words are part of its design (cahier des charges R-4.8.5; docs/design-system.md sections 13 and 16.1, Words):
"can’t", "Don’t Save", "Omarchy’s". The UI audit of 2026-12-09 (section 10.6) counted 128 straight apostrophes in visible
strings next to the typographic ones, so the same app said "can't" in one sheet and "can’t" in the next. A string is
visible when it is the source text of qsTr("…") or tr("…"), or the text (second argument) of qsTranslate("context", "…") and its C++ and NOOP
forms, in the QML, the JavaScript and the C++ of shell/, ui/, apps/, bridges/ and packaging/. The catalogue (translations/*.ts) is read whole,
both languages, and so are the messages of the polkit policies (audit of 2026-12-26, A7-33: thirty French strings and fifty English ones had
stayed straight). Comments, identifiers and strings that are not translated are not read.
"""
import html
import re
import sys
from pathlib import Path

ROOTS = ("shell", "ui", "apps", "bridges", "packaging")
# Files whose strings this lint may not rewrite, each with its reason. A file leaves the list when its owner fixes it; a file
# listed here that has no straight apostrophe left fails (the list only shrinks).
ALLOW = {
    "apps/files/qml/AccessAlert.qml": "being rewritten in another branch (audit of 2026-12-26, lot files)",
    "apps/files/src/folderviews.cpp": "being rewritten in another branch (audit of 2026-12-26, lot files)",
}
# The same strings, in the catalogue.
LATER = ("Don't Allow", "the view settings lock file can't be created", "the view settings file can't be read, so it is left as it is")
# A double-quoted QML string literal, escapes included.
LITERAL = r'"((?:[^"\\\n]|\\.)*)"'
# "80 %", "%1 % done"; not "%1 %2".
SPACED_PERCENT = re.compile(r"[0-9]\s%(?![0-9Ln])")
CALL = re.compile(r"\b(?:qsTr|tr|QT_TR_NOOP)\s*\(\s*" + LITERAL
                  + r"|\b(?:qsTranslate|translate|QT_TRANSLATE_NOOP3?)\s*\(\s*" + LITERAL + r"\s*,\s*" + LITERAL)
STRAIGHT = re.compile(r"'|\\\"")
CATALOGUE = re.compile(r"<(?:source|translation|numerusform)[^>]*>([^<]*)</")
POLICY = re.compile(r"<(?:description|message)[^>]*>([^<]*)</")


def strip_comments(text):
    """The text with // and /* */ comments blanked (same length, so offsets keep their lines); strings are kept."""
    out, i, n = [], 0, len(text)
    while i < n:
        c = text[i]
        if c in "\"'`":
            j = i + 1
            while j < n and text[j] != c and text[j] != "\n":
                j += 2 if text[j] == "\\" else 1
            out.append(text[i:j + 1])
            i = j + 1
        elif text.startswith("//", i):
            j = text.find("\n", i)
            j = n if j < 0 else j
            out.append(" " * (j - i))
            i = j
        elif text.startswith("/*", i):
            j = text.find("*/", i + 2)
            j = n if j < 0 else j + 2
            out.append(re.sub(r"[^\n]", " ", text[i:j]))
            i = j
        else:
            out.append(c)
            i += 1
    return "".join(out)


def visible_strings(text):
    """[(line, string)] of the translatable source texts in a QML file."""
    clean = strip_comments(text)
    found = []
    for m in CALL.finditer(clean):
        s = m.group(1) if m.group(1) is not None else m.group(3)
        start = m.start(1) if m.group(1) is not None else m.start(3)
        found.append((clean.count("\n", 0, start) + 1, s, start))
    return found


def hits(text):
    """[(line, string)] of the visible strings with a straight apostrophe."""
    return [(line, s) for line, s, _ in visible_strings(text) if STRAIGHT.search(s)]


def data_hits(text, pattern):
    """[(line, string)] of the texts of a catalogue or of a polkit policy with a straight apostrophe or straight quotes."""
    found = []
    for m in pattern.finditer(text):
        s = html.unescape(m.group(1))
        if "'" in s or '"' in s:
            found.append((text.count("\n", 0, m.start()) + 1, s.strip()))
    return found


def percents(text):
    """[(line, string)] of the visible strings with a space before the percent sign."""
    return [(line, s) for line, s, _ in visible_strings(text) if SPACED_PERCENT.search(s)]


def fixed(text):
    """The text with the straight apostrophes of its visible strings made typographic."""
    spans = [(start, start + len(s)) for _, s, start in visible_strings(text) if "'" in s]
    out, last = [], 0
    for a, b in spans:
        out.append(text[last:a])
        out.append(text[a:b].replace("'", "’"))
        last = b
    out.append(text[last:])
    return "".join(out)


def scan(root, fix=False):
    problems = []
    for top in ROOTS:
        for path in sorted(p for ext in ("*.qml", "*.js", "*.cpp", "*.h") for p in (root / top).rglob(ext)):
            rel = path.relative_to(root).as_posix()
            text = path.read_text(encoding="utf-8")
            found = hits(text)
            for line, s in percents(text):
                problems.append(f"{rel}:{line}: a space before the percent sign, write \"%1%\" (the translation has its own): \"{s}\"")
            if rel in ALLOW:
                if not found:
                    problems.append(f"{rel}: listed in ALLOW but has no straight apostrophe left: remove it from the list")
                continue
            if found and fix and path.suffix in (".qml", ".js"):
                path.write_text(fixed(text), encoding="utf-8")
                continue
            for line, s in found:
                problems.append(f"{rel}:{line}: straight apostrophe or quotes in a visible string, write ’ or “ ”: \"{s}\"")
    for rel, pattern in [(p, CATALOGUE) for p in (root / "translations").glob("*.ts")] + [(p, POLICY) for p in (root / "packaging").rglob("*.policy")]:
        for line, s in data_hits(rel.read_text(encoding="utf-8"), pattern):
            if s not in LATER:
                problems.append(f"{rel.relative_to(root).as_posix()}:{line}: straight apostrophe or quotes, write ’ or “ ”: \"{s}\"")
    for rel in ALLOW:
        if not (root / rel).exists():
            problems.append(f"{rel}: listed in ALLOW but missing")
    return problems


def selftest():
    sample = (
        'Text { text: qsTr("Don\'t Save") }\n'
        '// qsTr("a comment can\'t count")\n'
        'Text { text: qsTr("Can’t open") }\n'
        'Text { text: qsTranslate("Weather", "Today\'s high") }\n'
        'Text { text: "plain \'not translated\'" }\n'
        'Text { text: qsTr("Say \\"hi\\" isn\'t it") }\n'
        '/* qsTr("block can\'t") */\n'
        'Text { text: qsTr("%1\'s files").arg(name) + qsTr("fine") }\n'
        'return QCoreApplication::translate("Fonts", "it isn\'t yours") + str("it\'s code");\n'
    )
    got = hits(sample)
    assert [line for line, _ in got] == [1, 4, 6, 8, 9], got
    assert got[2][1] == 'Say \\"hi\\" isn\'t it', got
    out = fixed(sample)
    assert 'qsTr("Don’t Save")' in out, out
    assert 'qsTranslate("Weather", "Today’s high")' in out, out
    assert "\"plain 'not translated'\"" in out, "an untranslated literal is left alone"
    assert "a comment can't count" in out, "a comment is left alone"
    assert [line for line, _ in hits(out)] == [6], "the straight quotes stay for a person to pair: %s" % hits(out)
    spaced = 'qsTr("Battery %1 %")\nqsTr("%1 % done", "x")\nqsTr("%1 %2 and %1%")\n// qsTr("%1 %")\n'
    assert [line for line, _ in percents(spaced)] == [1, 2], percents(spaced)
    assert [s for _, s in data_hits('<source>can&apos;t</source><translation>l’app</translation><translation>\n<numerusform>d&apos;un</numerusform>', CATALOGUE)] == ["can't", "d'un"]
    assert data_hits("<message>it's</message><!-- it's -->", POLICY) == [(1, "it's")]
    assert visible_strings('x: qsTr("a"); y: qsTranslate("C", "b")') != []
    print("typographic_apostrophes selftest: ok")


def main(argv):
    if "--selftest" in argv:
        selftest()
        return 0
    root = Path(__file__).resolve().parents[2]
    problems = scan(root, fix="--fix" in argv)
    for p in problems:
        print(p)
    if problems:
        print(f"typographic_apostrophes: {len(problems)} problem(s)")
        return 1
    print("typographic_apostrophes: ok")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
