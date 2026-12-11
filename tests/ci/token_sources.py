#!/usr/bin/env python3
"""The token source lint (ui/tools/gen-tokens.py provenance_errors) on samples, and on the real tokens.json (audit GF-095).

  python3 -I tests/ci/token_sources.py

A source must point at something that exists: a cited docs/ or tests/ path, an ADR number, and every `§ section` of the F1
analysis must be made of real headings of docs/testing/f1-reference-gaps.md. A bare "estimate" is not a source.
"""
import importlib.util
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("gen_tokens", ROOT / "ui" / "tools" / "gen-tokens.py")
gen = importlib.util.module_from_spec(spec)
spec.loader.exec_module(gen)

HEADINGS = gen.f1_headings()
HAVE_MP = (ROOT / "docs" / "master-prompt.md").exists()


def problems(source):
    return gen.source_problems(source, HEADINGS)


def selftest():
    assert problems("estimate [ref: docs/testing/f1-reference-gaps.md § Menu bar; docs/specs/menubar.md]") == []
    assert problems("x (docs/testing/f1-reference-gaps.md § Window chrome, Dock and Menus and popovers)") == []
    assert problems("see docs/testing/f1-reference-gaps.md § Search (macOS Spotlight); docs/specs/search.md") == []
    assert problems("x (master-prompt \u00a7 5.5: Reduce Motion = crossfades)") == []
    if HAVE_MP:  # the headings of the private master prompt are needed to judge a section number
        assert problems("x (master-prompt \u00a7 5.5.9)"), "a section number with more parts than the heading"
        assert problems("x (master-prompt \u00a7 5.5x)"), "a section number with a suffix"
    assert problems("x [ref: docs/testing/f1-reference-gaps.md \u00a7 Menu bar, Dock]") == []
    assert problems("x [ref: docs/testing/f1-reference-gaps.md \u00a7 Menu barDock]"), "two names run together"
    assert problems("x master-prompt \u00a7 5.5: y [ref: docs/specs/ui.md \u00a7 Functional requirements]") == []
    assert problems("x master-prompt \u00a7 5.5: y [ref: docs/specs/ui.md \u00a7 Nope]"), "a pointer after a master prompt pointer is checked too"
    # A second, valid pointer does not excuse a malformed one beside it.
    good = "x [ref: docs/testing/f1-reference-gaps.md \u00a7 Menu bar; "
    assert problems(good + "master-prompt \u00a7 5.5]") == []
    assert problems(good + "master-prompt \u00a79.9]"), "no space after the sign"
    assert problems(good + "master-prompt section 9.9]"), "the master prompt cited as 'section'"
    assert problems(good + "ui.md \u00a7Nope]"), "a bare file name and no space"
    assert problems(good + "docs/specs/ui.md \u00a7\u00a0Nope]"), "a no-break space"
    assert problems(good + "docs/specs/ui.md  \u00a7 Nope]"), "two spaces before the sign"
    assert problems(good + "see \u00a7 Nope]"), "a sign with no file before it"
    assert problems(good + "foo/docs/specs/ui.md \u00a7 Functional requirements]"), "a prefixed path"
    assert problems(good + "docs/specs/ui.md \u00a7  Functional requirements]"), "two spaces after the sign"
    assert problems("see foo/docs/specs/ui.md"), "a prefixed path is not a pointer either"
    assert problems("ADR-0016 section 5: video") == []
    assert problems("tests/visual/test_contrast_tokens.py: A2") == []
    assert problems("estimate"), "a bare estimate is not a source"
    assert problems("estimate: pressed"), "an estimate with no reason is not a source"
    assert problems("estimate: a pressed light darkens by this much") == [], "a declared estimate with its reason is accepted"
    assert problems(""), "an empty source is not a source"
    assert problems("[ref: docs/testing/f1-reference-gaps.md § Motion and easing; docs/specs/ui.md]"), "a section that is not a heading"
    assert problems("[ref: docs/testing/f1-reference-gaps.md § Menu bar and Nonsense]"), "a part that is not a heading"
    assert problems("docs/specs/does-not-exist.md: x"), "a missing file"
    assert problems("ADR-9999 says"), "a missing ADR"
    # Every pointer kind: a good one passes, a renamed one fails.
    assert problems("x [ref: docs/specs/ui.md \u00a7 Material blur follows transparency]") == []
    assert problems("x [ref: docs/specs/ui.md \u00a7 Material blurred]"), "a renamed spec section"
    assert problems("x [ref: docs/specs/ui.md \u00a7 Material blur]"), "a prefix of a heading is not the section"
    assert problems("x [ref: docs/specs/ui.md \u00a7 M]"), "one letter is not a section"
    assert problems("x [ref: docs/testing/f1-reference-gaps.md \u00a7 M]"), "one letter is not an F1 section"
    assert problems("estimate (see f1-reference-gaps)"), "a bare mention of the F1 file is not a pointer"
    assert problems("see master-prompt 99.9"), "a master prompt mention without a section is not a pointer"
    assert problems("estimate:pressed light darkens by this much"), "the declared form needs 'estimate: ' exactly"
    assert problems("Estimate: a pressed light darkens by this much"), "and lower case"
    assert problems("x [ref: docs/specs/ui.md \u00a7 Material shadow]"), "a section that is not in the spec"
    assert problems("x (master-prompt \u00a7 5.5)") == []
    if HAVE_MP:
        assert problems("x (master-prompt \u00a7 5.55)"), "a master prompt section that does not exist"
    assert problems("ADR-0016 section 5: video") == []
    assert problems("ADR-0016 section 55: video"), "an ADR section that does not exist"
    assert problems("x [ref: docs/testing/f1-reference-gaps.md \u00a7 Menu bar]") == []
    assert problems("x [ref: docs/testing/f1-reference-gaps.md \u00a7 Menu barr]"), "a renamed F1 section"
    assert problems("tests/visual/test_contrast_tokens.py: A2") == []
    assert problems("tests/visual/test_contrast_token.py: A2"), "a renamed test path"
    print("PASS: token_sources selftest")


def real():
    data = json.loads((ROOT / "ui" / "tokens" / "tokens.json").read_text())
    errors = gen.provenance_errors(data)
    for e in errors:
        print("FAIL:", e)
    # Mutation: renaming one real pointer of each kind makes the lint fail on the real file. No token cites the F1 analysis
    # any more (cahier R-5.1.2: every source cites a Grassfield decision), so its compound sections are proven on the samples
    # of selftest(); the design-system section pointer that replaced them is mutated here, with letters added after a real
    # heading (a heading is matched whole, never as a prefix).
    text = (ROOT / "ui" / "tokens" / "tokens.json").read_text()
    for needle, renamed in (("docs/specs/ui.md \u00a7 Material blur follows transparency", "docs/specs/ui.md \u00a7 Material blur follows"),
                            *((("master-prompt \u00a7 5.5", "master-prompt \u00a7 5.99"),) if HAVE_MP else ()),
                            ("ADR-0016 section 5", "ADR-0016 section 99"),
                            ("docs/design-system.md \u00a7 12.4 Dock", "docs/design-system.md \u00a7 12.4 DockX"),
                            ("docs/specs/dock.md", "docs/specs/dockX.md")):
        if needle not in text:
            print("FAIL: mutation needle not in tokens.json:", needle)
            return 1
        if not gen.provenance_errors(json.loads(text.replace(needle, renamed, 1))):
            print("FAIL: renaming '%s' went unnoticed" % needle)
            return 1
    if not errors:
        print("PASS: every token source is a followable pointer (and a renamed pointer of each kind fails)")
    return 1 if errors else 0


def marks():
    """The generator refuses a size mark it would drop: density or textScale on a colour role (the color group is written as
    plain values), and density on a group the compositor plugin reads as constants (cahier des charges R-5.4.2)."""
    import copy
    data = json.loads((ROOT / "ui" / "tokens" / "tokens.json").read_text())
    gen.generate(data)  # the real file passes
    cases = [(("color", "light", "accent"), "density"), (("color", "dark", "accent"), "textScale"),
             (("window", "capsuleHeight"), "density"), (("tiling", "margin"), "density")]
    for path, mark in cases:
        d = copy.deepcopy(data)
        node = d
        for key in path:
            node = node[key]
        node[mark] = True
        try:
            gen.generate(d)
        except SystemExit:
            continue
        print("FAIL: a %s mark on %s was accepted" % (mark, ".".join(path)))
        return 1
    print("PASS: a density or textScale mark the generator would drop is refused (%d cases)" % len(cases))
    return 0


def refs():
    """References to a scale (docs/design-system.md section 3): a reference follows its primitive's marks, "fixed" keeps the
    step's number without them, and every misuse is refused."""
    import copy
    base = json.loads((ROOT / "ui" / "tokens" / "tokens.json").read_text())

    def run(edit):
        d = copy.deepcopy(base)
        edit(d)
        gen.resolve_refs(d)
        return gen.generate(d)

    def put(group, name, **leaf):
        def edit(d):
            d[group][name] = dict(leaf, source="s")
        return edit

    refused = [
        ("a fixed reference to a primitive that scales with nothing", put("menu", "x", value=6, ref="radius.control", fixed=True)),
        ("a fixed reference with minus", put("menu", "x", value=4, ref="spacing.sm", minus=4, fixed=True)),
        ("fixed that is not true", put("menu", "x", value=8, ref="spacing.sm", fixed="yes")),
        ("a density mark on a reference", put("menu", "x", value=8, ref="spacing.sm", density=True)),
        ("a textScale mark on a reference", put("menu", "x", value=13, ref="typography.bodySize", textScale=True)),
        ("a plugin group's reference to a density step", put("window", "x", value=8, ref="spacing.sm")),
        ("a value the reference does not give", put("menu", "x", value=9, ref="spacing.sm", fixed=True)),
    ]
    for label, edit in refused:
        try:
            run(edit)
        except SystemExit:
            continue
        print("FAIL: accepted %s" % label)
        return 1
    qml = run(lambda d: d["menu"].update(
        x={"value": 8, "ref": "spacing.sm", "source": "s"}, y={"value": 8, "ref": "spacing.sm", "fixed": True, "source": "s"},
        z={"value": 0.5, "ref": "opacity.o50", "increaseContrast": 1, "source": "s"},
        w={"value": 8, "ref": "spacing.sm", "fixed": True, "source": "s"}))
    want = ("property int menuX: spacingSm\n", "property int menuY: 8\n",
            "property real menuZ: Appearance.increaseContrast ? 1 : opacityO50\n")
    for line in want:
        if line not in qml:
            print("FAIL: Tokens.qml lacks %r" % line.strip())
            return 1
    run(put("window", "x", value=8, ref="spacing.sm", fixed=True))  # a fixed reference is a constant: the plugin may read it
    print("PASS: scale references: marks followed, fixed numbers, misuses refused (%d cases)" % (len(refused) + len(want) + 1))
    return 0


if __name__ == "__main__":
    selftest()
    sys.exit(real() or marks() or refs())
