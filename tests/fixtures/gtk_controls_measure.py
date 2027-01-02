#!/usr/bin/env python3
"""Measure the controls of tests/fixtures/gtk-controls.py in a screenshot, for tests/integration/gtk_controls.sh.

    gtk_controls_measure.py GENERATOR 3|4|adw light|dark|contrast|together|forced SHOT.ppm LOG     PASS/FAIL lines; exit 1 on a FAIL

`contrast` is the light appearance with Increase Contrast. `together` and `forced` have the theme and the libadwaita sheet at once, as in the
session: the light ones, and the dark theme in an application that asks for the light appearance, where the theme's colours win.

Every size comes from ui/tokens/tokens.json. A shape is the box round the pixels it covers by more than half: those that are further from
the window's ground than half of its own colour is (a round end is never whole in its last column)."""
import importlib.util
import re
import sys

generator, toolkit, scheme, shot, log = sys.argv[1:]
spec = importlib.util.spec_from_file_location("gen", generator)
gen = importlib.util.module_from_spec(spec)
spec.loader.exec_module(gen)
tokens = gen.load()
control = {name: gen.value(token) for name, token in tokens["control"].items()}
more, dark = scheme == "contrast", scheme in ("dark", "forced")
palette = gen.palette(tokens, "multicolor", dark)
fill, line, ground, knob = (bytes.fromhex(palette[k].lstrip("#")) for k in ("selection", "accentLine", "groundWindow", "knob"))
thin = gen.value(tokens["horizon"]["thickness"])

with open(shot, "rb") as f:
    magic, size, _ = f.readline(), f.readline().split(), f.readline()
    assert magic == b"P6\n", magic
    width, height = map(int, size)
    data = f.read()
places = {words[1]: tuple(map(int, words[2:])) for words in (text.split() for text in open(log)) if words and words[0] == "AT"}


def box(name, wanted, slack=6):
    """(width, height) of the box round the pixels `wanted` accepts, in the place of a control and `slack` px around it."""
    x, y, w, h = places[name]
    found = [(col, row) for row in range(max(0, y - slack), min(height, y + h + slack)) for col in range(max(0, x - slack), min(width, x + w + slack))
             if wanted(data[3 * (row * width + col):3 * (row * width + col) + 3])]
    if not found:
        return 0, 0
    cols, rows = zip(*found)
    return max(cols) - min(cols) + 1, max(rows) - min(rows) + 1


def covered(colour):
    """The pixels more than half covered by a colour on the window's ground."""
    half = max(abs(a - b) for a, b in zip(colour, ground)) / 2
    return lambda px: max(abs(a - b) for a, b in zip(px, ground)) > half


def tint(ink, amount):
    """An ink of this opacity on the window's ground."""
    return bytes(round(a * (1 - amount) + b * amount) for a, b in zip(ground, ink))


def like(colour, reach):
    return lambda px: all(abs(a - b) <= reach for a, b in zip(px, colour))


failed = False


def check(name, got, want):
    global failed
    failed |= got != want
    print(f"{'PASS' if got == want else 'FAIL'}: {toolkit} {scheme}: {name} [{got[0]} x {got[1]}, tokens {want[0]} x {want[1]}]")


ink = bytes.fromhex(palette["ink"].lstrip("#"))
edge = tint(ink, tokens["control"]["offEdgeOpacity"]["increaseContrast"] if more else control["offEdgeOpacity"])
thumb = tint(ink, control["scrollbarPressedOpacity" if more else "scrollbarThumbOpacity"])
track = control["toggleWidth"], control["toggleHeight"]
check("a switch that is on", box("switch-on", covered(fill)), track)
check("a switch that is off, its edge", box("switch-off", covered(edge)), track)
square = control["checkBoxSize"], control["checkBoxSize"]
check("a check box that is on", box("check-on", covered(fill)), square)
check("a check box that is off, its edge", box("check-off", covered(edge)), square)
check("a radio button that is on", box("radio-on", covered(fill)), square)
if dark:  # white stands out of the ground there, and only there
    check("a switch's knob", box("switch-off", like(knob, 30)), (control["toggleKnobWidth"], control["toggleKnobHeight"]))
    check("a slider's knob", box("slider", like(knob, 60)), (control["sliderKnobWidth"], control["sliderKnob"]))
for name, what in (("slider", "a slider's line"), ("progress", "a progress bar's line")):
    check(what + ", its thickness", (1, box(name, like(line, 3))[1]), (1, thin))
if more:  # the line's track is stronger, and what is on has an edge darker than its fill
    track_ink = tint(line, tokens["horizon"]["trackOpacity"]["increaseContrast"])
    check("the rest of a slider's line, its thickness", (1, box("slider", like(track_ink, 3))[1]), (1, thin))
    edge_on = bytes(round(a * (1 - part) + b * part) for part in [tokens["material"]["borderOpacity"]["increaseContrast"]]
                    for a, b in zip(fill, bytes(3)))
    check("the edge of a check box that is on", box("check-on", like(edge_on, 24)), square)
if toolkit != "3":
    check("a button in a header bar, its height", (1, places["bar-button"][3]), (1, gen.value(tokens["toolbar"]["groupButton"])))
    check("the capsule in a header bar, its height", (1, places["capsule"][3]), (1, palette["capsuleHeight"]))
check("a scroll bar's thickness", (box("scroll", covered(thumb))[0], 1), (control["scrollbarWidth"], 1))


# The other widgets: the same place has the same colour in the three toolkits, the one surface_colours gives over the ground.
surface = gen.surface_colours(tokens, gen.palette(tokens, "multicolor", dark, more), more)


def laid(*names):
    """The colour of surfaces laid one over the other on the window's ground."""
    seen = ground
    for name in names:
        value = surface[name]
        if value.startswith("rgba"):
            r, g, b, a = (float(n) for n in re.findall(r"[\d.]+", value))
            seen = bytes(round(below * (1 - a) + above * a) for below, above in zip(seen, (r, g, b)))
        elif value != "transparent":
            seen = bytes.fromhex(value.lstrip("#"))
    return seen


def inside(name, dx):
    """The pixel `dx` px inside the left side of a place, at half its height (outside it when negative)."""
    x, y, _, h = places[name]
    at = 3 * ((y + h // 2) * width + x + dx)
    return data[at:at + 3]


for what, name, dx, names in (
        ("a button", "button", 6, ("fill",)), ("a button that destroys", "button-loss", 6, ("fill",)), ("a field", "field", 30, ("field",)),
        ("a selected row", "row", 3, ("on",)), ("the track of the tabs", "tab-other", -3, ("track",)), ("the current tab", "tab-current", -3, ("track", "tab")),
        ("the track of a choice", "segment-other", 8, ("fill",)), ("the chosen segment", "segment-chosen", 8, ("fill", "pill")),
        ("a choice in a header bar", "bar-other", 8, ("bar", "capsule")), ("what is chosen in a header bar", "bar-chosen", 8, ("bar", "capsule", "pressed"))):
    got, want = inside(name, dx), laid(*names)
    same = all(abs(a - b) <= 3 for a, b in zip(got, want))
    failed |= not same
    print(f"{'PASS' if same else 'FAIL'}: {toolkit} {scheme}: {what} has the tokens' colour [#{got.hex()}, {' over '.join(reversed(names))} #{want.hex()}]")
sys.exit(failed)
