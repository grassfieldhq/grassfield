#!/usr/bin/env python3
"""Measure the controls of tests/fixtures/qt-controls in the pictures it takes of itself, for tests/integration/qt_controls.sh.

    measure.py GENERATOR light|dark|contrast|contrast-dark DIR LOG [MODE]     PASS/FAIL lines; exit 1 on a FAIL

MODE: all, the default; ring CONTROL yes|no|whole, the keyboard's ring outside a control (whole: at the
edge of its window), inside CONTROL yes|no, one in it, row CONTROL yes|no|chosen, one in a
row of a view; mirrored, the pages of a right-to-left application; rows, the heights of wrapped rows; accents, the page of that name; changed CONTROL
PAGE yes|no, whether a control is another picture there than in the log's first page.

GENERATOR is ui/tools/gen-gtk-themes.py: the colours are those of the GTK themes, the sizes those of ui/tokens/tokens.json. A control's plate is where
its sides are: the pixel inside each is the plate's colour and the one outside the ground's, so a side between two pixels (a blur at 1.25) fails
too. The radius of a corner is the one whose drawing is the nearest to the picture."""
import importlib.util
import math
import sys

generator, scheme, directory, log, *mode = sys.argv[1:]
spec = importlib.util.spec_from_file_location("gen", generator)
gen = importlib.util.module_from_spec(spec)
spec.loader.exec_module(gen)
tokens = gen.load()
dark, more = scheme.endswith("dark"), scheme.startswith("contrast")
value = gen.value
control = {name: value(token) for name, token in tokens["control"].items()}
material, appearance = tokens["material"], tokens["color"]["dark" if dark else "light"]
radius = {name: value(token) for name, token in tokens["radius"].items()}
palette = gen.palette(tokens, "multicolor", dark)
failed = False


def rgb(text):
    return tuple(bytes.fromhex(text.lstrip("#")))


def over(ground, ink, amount):
    """An ink at an opacity on a ground."""
    return tuple(a * (1 - amount) + b * amount for a, b in zip(ground, ink))


def level(token):
    return token["increaseContrast"] if more and "increaseContrast" in token else value(token)


ground, ink, selection, selected, line = (rgb(palette[k]) for k in ("groundWindow", "ink", "selection", "selectionText", "accentLine"))
card, accent, white = rgb(value(appearance["groupFill"])), rgb(palette["focus"]), (255, 255, 255)
part = value(material["fillOpacity" if dark else "fillOpacityLight"])
fill = over(ground, rgb(value(appearance["fill"])), part)
border = rgb(value(appearance["materialBorder"]))
thin, hair = control["borderWidth"], level(material["borderOpacity"])


class Picture:
    def __init__(self, path):
        with open(path, "rb") as f:
            assert f.readline() == b"P6\n", path
            self.width, self.height = map(int, f.readline().split())
            assert f.readline() == b"255\n"
            self.data = f.read()

    def at(self, x, y):
        if not (0 <= x < self.width and 0 <= y < self.height):
            return None
        i = 3 * (y * self.width + x)
        return tuple(self.data[i:i + 3])


def far(a, b):
    return max(abs(x - y) for x, y in zip(a, b))


scales, places, parts, wraps, pictures = {}, {}, {}, [], {}
for words in (text.split() for text in open(log)):
    if words[:1] == ["PAGE"]:
        scales[words[1]] = float(words[2])
    elif words[:1] == ["AT"]:
        places[words[1], words[2]] = tuple(map(int, words[3:]))
    elif words[:1] == ["PART"]:
        parts[words[1], words[2]] = tuple(map(int, words[3:]))
    elif words[:1] == ["WRAP"]:
        wraps.append((words[2], int(words[3]), float(words[4]), int(words[5])))


def picture(page):
    if page not in pictures:
        pictures[page] = Picture(f"{directory}/{page}.ppm")
    return pictures[page]


def whole(v):
    return math.floor(v + 0.5)


def check(name, good, detail):
    global failed
    failed |= not good
    print(f"{'PASS' if good else 'FAIL'}: {scheme} {scales[next(iter(scales))]:g}x: {name} [{detail}]")


def sides(page, name):
    x, y, w, h = places[page, name]
    s = scales[page]
    return whole(x * s), whole(y * s), whole((x + w) * s), whole((y + h) * s)


def roundness(p, left, top, corner, s, around, rim, colour, stroke):
    """The radius, to half a pixel, of the corner that is the nearest to the one in the picture."""
    size, marks = math.ceil(corner * s), [(k + 0.5) / 4 for k in range(4)]
    seen = {(i, j): p.at(left + i, top + j) for i in range(size) for j in range(size)}

    def unlike(r):
        total = 0
        for (i, j), got in seen.items():
            parts = [0, 0, 0]
            for a in marks:
                for b in marks:
                    x, y = i + a, j + b
                    away = math.hypot(max(0, r - x), max(0, r - y))
                    parts[0 if away > r else 1 if x < stroke or y < stroke or away > r - stroke else 2] += 1 / 16
            total += sum(abs(got[c] - parts[0] * around[c] - parts[1] * rim[c] - parts[2] * colour[c]) for c in range(3))
        return total
    return min((corner + step / 2 for step in range(-4, 5)), key=lambda r: unlike(r * s))


def plate(what, page, name, colour, corner, edge=None, height=None, around=None):
    """The control `name` is a plate of `colour`, corners of `corner` px round, in a line of `edge` if it has one, `height` px high."""
    p, s, around = picture(page), scales[page], around or ground
    left, top, right, bottom = sides(page, name)
    middle, stroke = (top + bottom) // 2, max(1, whole(thin * s)) if edge else 0
    rim = edge or colour
    # Beside the middle, where a name or a symbol is.
    across = left + whole(corner * s) + 2
    bad = []
    # The middle of a round end is not wholly covered.
    slack = 12 if 2 * corner >= places[page, name][3] else 3
    for side, outer, inner, deep in (("left", (left - 1, middle), (left, middle), (left + stroke, middle)), ("right", (right, middle), (right - 1, middle), (right - 1 - stroke, middle)),
                                     ("top", (across, top - 1), (across, top), (across, top + stroke)), ("bottom", (across, bottom), (across, bottom - 1), (across, bottom - 1 - stroke))):
        for where, want in ((outer, around), (inner, rim), (deep, colour)):
            if p.at(*where) is not None and far(p.at(*where), want) > (slack if side in ("left", "right") else 3):
                bad.append(f"{side} {where}: {p.at(*where)}, not {tuple(map(round, want))}")
    if far(rim, around) > 6:
        got = roundness(p, left, top, corner, s, around, rim, colour, stroke)
        if abs(got - corner) > 0.5:
            bad.append(f"a radius of {got:g}")
    if height is not None and places[page, name][3] != height:
        bad.append(f"{places[page, name][3]} px high")
    check(f"{what}: {height or places[page, name][3]} px high, a radius of {corner:g}", not bad, "; ".join(bad[:2]) or "each side on a pixel")


def found(page, name, colour, reach, slack=0, inside=None):
    """The box of the pixels near a colour in a control's place, in px: (x, y, w, h) from the control's corner."""
    p, s = picture(page), scales[page]
    left, top, right, bottom = sides(page, name)
    if inside:
        right = min(right, left + whole(inside * s))
    hits = [(x, y) for y in range(top - slack, bottom + slack) for x in range(left - slack, right + slack) if far(p.at(x, y), colour) <= reach]
    if not hits:
        return 0, 0, 0, 0
    xs, ys = zip(*hits)
    return tuple(v / s for v in (min(xs) - left, min(ys) - top, max(xs) - min(xs) + 1, max(ys) - min(ys) + 1))


def near(a, b, slack=0.0):
    """Two sizes, to a device pixel."""
    return abs(a - b) <= 1 / scales[next(iter(scales))] + slack


def shape(what, page, name, colour, want, reach=24, inside=None):
    _, _, w, h = found(page, name, colour, reach, inside=inside)
    check(f"{what}: {want[0] or 'any'} x {want[1] or 'any'}", all(not b or near(a, b) for a, b in ((w, want[0]), (h, want[1]))), f"{w:g} x {h:g}")


def button_edge(colour):
    return over(colour, border, hair) if more else None


def buttons():
    page, high, corner = "buttons", control["buttonHeight"], radius["control"]
    hover, pressed = rgb(value(appearance["hover"])), control["pressedOpacity"]
    for what, name, colour in (("a button", "push", fill), ("a button under the pointer", "push-hover", over(fill, hover, value(material["hoverOpacity"]))),
                               ("a button that is pressed", "push-down", over(fill, hover, pressed)), ("the button of a dialog", "push-default", selection),
                               ("a button that is on", "push-on", selection), ("a button with a symbol alone", "tool-raised", fill)):
        plate(what, page, name, colour, corner, button_edge(colour), high)
    flat = picture(page).at(sides(page, "push-flat")[0] + 2, (sides(page, "push-flat")[1] + sides(page, "push-flat")[3]) // 2)
    check("a flat button has no plate", far(flat, ground) <= 1, flat)
    off = value(material["disabledOpacity"])
    faint = over(ground, fill, off)
    if not more:
        plate("a button that is disabled, dimmed", page, "push-off", faint, corner, None, high)
    size = control["checkBoxSize"]
    on = over(selection, border, hair) if more else selection
    for what, name in (("a check box that is on", "check-on"), ("one that is neither", "check-some"), ("a radio button that is on", "radio-on")):
        shape(what, page, name, on, (size, size), 40, inside=size)
    edge = over(fill, border, level(tokens["control"]["offEdgeOpacity"]))
    for what, name in (("a check box that is off, its edge", "check-off"), ("a radio button that is off, its edge", "radio-off")):
        shape(what, page, name, edge, (size, size), 30, inside=size)
    # The name of a button: its letters in the middle of its height. "Cancel" has none under the line.
    p, s = picture(page), scales[page]
    left, top, right, bottom = sides(page, "push")
    rows = [y for y in range(top + whole(2 * s), bottom - whole(2 * s)) if any(far(p.at(x, y), ink) < 60 for x in range(left + whole(8 * s), right - whole(8 * s)))]
    off_by = ((min(rows) + max(rows) + 1) / 2 - (top + bottom) / 2) / s if rows else 99
    check("a button's name stands in the middle", abs(off_by) <= 1, f"off by {off_by:+.1f} px")


def fields():
    page, high, corner = "fields", control["fieldHeight"], radius["control"]
    ground_of = fill if dark else ground
    edge = over(ground_of, border, hair) if more or not dark else None
    for what, name in (("a field", "edit-empty"), ("a field of numbers", "spin"), ("a field with a list", "combo-edit")):
        plate(what, page, name, ground_of, corner, edge, high)
    plate("a pop-up button", page, "combo", fill, corner, button_edge(fill), control["buttonHeight"])
    empty = found(page, "edit-empty", rgb(palette["ink"] if more else value(appearance["fieldPlaceholder"])), 30)
    check("what an empty field asks for is written in it", empty[2] > 20, f"{empty[2]:g} px of text")


def ranges():
    page, thick = "ranges", value(tokens["horizon"]["thickness"])
    for what, name in (("the line of a slider", "slider"), ("the line of a progress bar", "progress")):
        _, _, w, h = found(page, name, line, 8)
        long = places[page, name][2] * 0.4
        check(f"{what}: {thick} px thick, as far as its value", near(h, thick) and near(w, long, 12), f"{w:g} x {h:g} of {places[page, name][2]}")
    if scheme == "dark":  # white stands out of the ground there, and only there
        shape("the knob of a slider", page, "slider", white, (control["sliderKnobWidth"], control["sliderKnob"]), 60)
        shape("the knob of a dial", page, "dial", white, (control["sliderKnob"], control["sliderKnob"]), 60)
    thumb = over(ground, ink, control["scrollbarPressedOpacity" if more else "scrollbarThumbOpacity"])
    shape("the thumb of a scroll bar", page, "scroll", thumb, (control["scrollbarWidth"], 0), 12)
    shape("one that lies", page, "scroll-across", thumb, (0, control["scrollbarWidth"]), 12)
    answering()


def answering(mirrored=False):
    """What is drawn is where it answers the pointer: the thumb of a scroll bar, and the knob of a slider, where its line ends."""
    page, thumb = "ranges", over(ground, ink, control["scrollbarPressedOpacity" if more else "scrollbarThumbOpacity"])
    for name, axis in (("scroll", 1), ("scroll-across", 0)):
        drawn, part = found(page, name, thumb, 12), parts[page, name]
        check(f"the thumb of {name} is where it answers the pointer", near(drawn[axis], part[axis], 0.5) and near(drawn[axis + 2], part[axis + 2], 1),
              f"{drawn[axis]:g} to {drawn[axis] + drawn[axis + 2]:g}, answers from {part[axis]} to {part[axis] + part[axis + 2]}")
    x, _, w, _ = found(page, "slider", line, 8)
    end, part = x if mirrored else x + w, parts[page, "slider"]
    check("the line of a slider ends at its knob", part[0] - 2 <= end <= part[0] + part[2] + 2, f"at {end:g}, the knob from {part[0]} to {part[0] + part[2]}")


def views():
    page = "views"
    row = value(tokens["files"]["listRowHeight"])
    quiet = rgb(palette["inactiveSelection"])
    for name, what, colour in (("tree", "a tree that has the keyboard", selection), ("list", "a list that has not", quiet)):
        _, _, w, h = found(page, name, colour, 1)
        check(f"the selection of {what}: {row} px high", near(h, row), f"{w:g} x {h:g}")
    # The pill is round, and stands clear of the frame.
    x, y, _, _ = found(page, "list", quiet, 1)
    corner = picture(page).at(whole(places[page, "list"][0] * scales[page] + x * scales[page]), whole(places[page, "list"][1] * scales[page] + y * scales[page]))
    check("the selection of a list is a pill inside the frame", x >= 2 and far(corner, quiet) > 8, f"{x:g} px from the frame, its corner {corner}")
    frame = over(ground, border, hair)
    p = picture(page)
    left, top, right, bottom = sides(page, "list")
    middle = (top + bottom) // 2
    check("a list has one line round it", far(p.at(left, middle), frame) <= 3 and far(p.at(right - 1, middle), frame) <= 3, f"{p.at(left, middle)}, {p.at(right - 1, middle)}")


def groups():
    page = "groups"
    corner = value(tokens["files"]["tabHeight"]) / 2
    track = fill if dark else over(ground, rgb(value(appearance["fill"])), value(tokens["files"]["tabTrackOpacityLight"]))
    plate("the track of documents' tabs", page, "tabs-documents", track, corner, over(track, border, hair) if more else None, value(tokens["files"]["tabHeight"]))
    quieter = rgb(value(appearance["text" if more else "textSecondary"]))
    got = found(page, "tabs-documents", quieter, 12)
    check("a tab that is not the current one is in the text that holds on the track", got[0] + got[2] > places[page, "tabs-documents"][2] * 0.8, f"up to {got[0] + got[2]:g} px")
    # The track of a tab widget, and the plate of the current tab: one fill on the track in the dark appearance, the window's ground in the light one.
    p, s = picture(page), scales[page]
    left, top, _, _ = sides(page, "tabs")
    chosen = over(fill, rgb(value(appearance["fill"])), part) if dark else ground
    row = top + whole(control["buttonHeight"] * s / 2)
    seen = {p.at(x, row) for x in range(left, left + whole(places[page, "tabs"][2] * s))}
    check("the tabs of a page: the track and the plate of the current one", any(far(c, fill) <= 2 for c in seen) and any(far(c, chosen) <= 2 for c in seen), f"{tuple(map(round, chosen))} on {tuple(map(round, fill))}")


def menu():
    page, clear = "menu", (255, 0, 255)
    plate("a menu", page, "menu", card, radius["menu"], over(card, rgb(value(appearance["separator"])), hair if more else value(material["separatorOpacity" if dark else "separatorOpacityLight"])), None, clear)
    row = value(tokens["menu"]["itemHeight"])
    shape("the row of a menu", page, "menu", rgb(palette["accent"]), (places[page, "menu"][2] - 2 * value(tokens["menu"]["padding"]), row), 2)


def ring(name, shown):
    """The keyboard focus ring: control.focusOutline thick, control.focusGap outside the control."""
    page = next(iter(scales))
    page = next(p for p, n in places if n == name) if (page, name) not in places else page
    p, s = picture(page), scales[page]
    left, top, right, bottom = sides(page, name)
    middle = (top + bottom) // 2
    wide, gap = max(1, whole(control["focusOutline"] * s)), max(1, whole(control["focusGap"] * s))
    if shown == "whole":
        # Nearer to the control where there is no room for its gap, and not cut.
        ends = ["".join("#" if far(c, accent) <= 3 else "." for c in side) for side in ([p.at((left + right) // 2, i) for i in range(top + 2 * wide)], [p.at(i, middle) for i in range(left + 2 * wide)])]
        check(f"{name}: at the edge of a window, the ring is whole", all("#" * wide == side.strip(".") for side in ends), " ".join(ends))
        return
    row = [far(p.at(left - i, middle), accent) <= 3 for i in range(1, wide + gap + 2)]
    want = [shown == "yes" and gap < i <= gap + wide for i in range(1, wide + gap + 2)]
    check(f"{name}: {'the ring, ' + str(control['focusOutline']) + ' px thick and ' + str(control['focusGap']) + ' px away' if shown == 'yes' else 'no ring'}", row == want, "".join("#" if r else "." for r in row))


def along(page, name, inset=0):
    """The pixels from the left side of a control to its right side, in the middle of its height."""
    p, (left, top, right, bottom) = picture(page), sides(page, name)
    return [p.at(x, (top + bottom) // 2) for x in range(left + inset, right - inset)]


def inside(name, want):
    """A ring of control.focusOutline inside a control: one of the application's own, or a row of a view (the row chosen has the ring on its plate)."""
    page = next(p for p, n in places if n == name)
    wide = max(1, whole(control["focusOutline"] * scales[page]))
    row = along(page, name)
    colour = selected if want == "chosen" else accent
    ends = [[far(c, colour) <= 3 for c in side[:wide + 2]] for side in (row, row[::-1])]
    full = [True] * wide + [False] * 2
    good = (ends == [full, full]) == (want != "no")
    check(f"{name}: {'no ring inside' if want == 'no' else 'a ring inside, ' + str(control['focusOutline']) + ' px thick'}{' on its plate' if want == 'chosen' else ''}",
          good, " ".join("".join("#" if r else "." for r in side) for side in ends))


def changed(name, other, want):
    first = next(iter(scales))
    a, b, (left, top, right, bottom) = picture(first), picture(other), sides(other, name)
    count = sum(a.at(x, y) != b.at(x, y) for y in range(top, bottom) for x in range(left, right))
    check(f"{name}, from {first} to {other}: {'another picture' if want else 'the same picture'}", (count > 0) == want, f"{count} pixels")


def rows():
    for view in sorted({w[0] for w in wraps}):
        here = [w for w in wraps if w[0] == view]
        cut = [f"row {n} needs {need:g} px, has {have}" for _, n, need, have in here if need > have]
        tall = len({round(need) for _, _, need, _ in here})
        check(f"{view}: each of {len(here)} names on one line or more is whole", not cut and len(here) > 8 and tall > 1, "; ".join(cut[:3]) or f"{tall} heights")


def accents():
    """A KDE application has the selection for an accent: the horizon line with it is that of the accent, in its appearance."""
    for _, name in [key for key in places if key[1].endswith(("-light", "-dark"))]:
        accent_name, appearance_name = name.split("-")
        p = gen.palette(tokens, accent_name, appearance_name == "dark")
        want, under = rgb(p["accentLine"]), rgb(p["groundWindow"])
        # Across the line, where the bar is full.
        left, top, _, bottom = sides("accents", name)
        drawn = max((picture("accents").at(left + 40, y) for y in range(top, bottom)), key=lambda c: far(c, under))
        ratio = gen.contrast("#%02X%02X%02X" % drawn, p["groundWindow"])
        check(f"{name}, from its selection: its own line, at 3:1", far(drawn, want) <= 2 and ratio >= 3, f"{drawn}, not {want}: {ratio:.2f}" if far(drawn, want) > 2 else f"{ratio:.2f}")


def mirrored():
    size = control["checkBoxSize"]
    if ("buttons", "check-on") in places:
        w = places["buttons", "check-on"][2]
        x, _, got, _ = found("buttons", "check-on", selection, 20)
        check("right to left, the box of a check box is at the right", near(x + got, w) and near(got, size), f"{x:g} to {x + got:g} of {w}")
    if ("ranges", "slider") in places:
        for what, name in (("a slider", "slider"), ("a progress bar", "progress"), ("one with its number", "progress-text")):
            x, _, got, _ = found("ranges", name, line, 8)
            w = places["ranges", name][2]
            check(f"right to left, the line of {what} begins at the right", near(x + got, w, 1) and x > 8, f"{x:g} to {x + got:g} of {w}")
        answering(mirrored=True)
    if ("views", "list") in places:
        thumb = over(ground, ink, control["scrollbarThumbOpacity"])
        x, _, got, _ = found("views", "list", thumb, 12, inside=14)
        check("right to left, the scroll bar of a list is at the left", got > 2, f"{x:g} to {x + got:g}")
        for what, name in (("a list", "list"), ("a tree", "tree")):
            w = places["views", name][2]
            x, _, got, _ = found("views", name, ink, 40)
            # A tree has its branches before them, and a symbol.
            check(f"right to left, the names of {what} are at the right", x + got > w - (16 if name == "list" else 56), f"up to {x + got:g} of {w}")


if mode[:1] == ["ring"]:
    ring(mode[1], mode[2])
elif mode[:1] == ["inside"] or mode[:1] == ["row"]:
    inside(mode[1], mode[2])
elif mode[:1] == ["changed"]:
    changed(mode[1], mode[2], mode[3] == "yes")
elif mode[:1] in (["mirrored"], ["rows"], ["accents"]):
    {"mirrored": mirrored, "rows": rows, "accents": accents}[mode[0]]()
else:
    for page in (buttons, fields, ranges, views, groups, menu):
        page()
sys.exit(failed)
