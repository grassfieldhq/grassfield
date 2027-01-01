#!/usr/bin/env python3
"""The symbols look the same size, sit in the middle and keep their whites open.

  python3 branding/glyphs/check.py [NAME...]    every symbol, or those named; exit 1 when one is out of the limits

- size: the root of the area of the convex hull, 14.6 to 19.8 units (a drawing 18.4 units wide or tall may be smaller), at most 22.3 long;
- place: its middle at most .8 from the middle of the box, no ink on the edge;
- whites: no gap between two inks and no counter thinner than .85 units (.55 in the bold weight): the ink grows by half of that, and
  what then joins or closes was too thin.
Signs that stand in a line of text or carry a direction (an arrow, a check mark) have the size of a sign, not of an object.
"""
import sys
from multiprocessing import Pool

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage
from scipy.spatial import ConvexHull

from draw import bz, layers, un
from sym import load

SIGNS = set("""chevron-right chevron-left chevron-down chevron-up chevron-up-down chevrons-right chevrons-left plus minus close checkmark
ellipsis ellipsis-vertical menu arrow-right arrow-left arrow-up arrow-down arrow-up-right arrow-down-right arrow-down-left arrow-up-left
arrow-double filter drag line text""".split())
SCALES = {"volume-1", "volume-2", "volume-mute", "wifi-1", "wifi-2"}  # they keep the frame of the fullest member
TOUCH = {"pixelate"}  # a checkerboard: its squares meet on purpose when the ink grows
WHITES = ((400, .85), (600, .55))
R = 14  # pixels per unit
S = load()
SMALL = {n: s for n, s in load(16).items() if s["src"] != S[n]["src"]}  # those with a drawing of their own for 16 px


def flat(contour):
    cur, out = None, []
    for op, a in contour.segments:
        if op in ("moveTo", "lineTo"):
            cur = a[0]
            out.append(cur)
        elif op == "curveTo":
            out += map(tuple, bz([cur, *a], np.linspace(0, 1, 11)[1:]))
            cur = a[-1]
        elif op == "qCurveTo":
            a, start = [np.array(q) for q in a], np.array(cur)
            for i in range(len(a) - 1):
                end = a[i + 1] if i == len(a) - 2 else (a[i] + a[i + 1]) / 2
                out += [tuple((1 - t) ** 2 * start + 2 * (1 - t) * t * a[i] + t * t * end) for t in np.linspace(0, 1, 7)[1:]]
                start = end
            cur = tuple(start)
    return out


def count(ink, small):
    a, n = ndimage.label(ink, np.ones((3, 3)))
    b, k = ndimage.label(~ink)
    return sum(v > small for v in ndimage.sum(ink, a, range(1, n + 1))) if n else 0, sum(v > small for v in ndimage.sum(~ink, b, range(1, k + 1)))


def narrow(contours, limit):
    side = 28 * R
    image = Image.new("1", (side, side))
    pen = ImageDraw.Draw(image)
    contours = sorted(contours, key=lambda c: -abs(c.area))
    for c in contours:
        q = flat(c)
        if len(q) > 2:
            pen.polygon([((x + 2) * R, (y + 2) * R) for x, y in q], fill=int(c.clockwise == contours[0].clockwise))
    ink = np.array(image)
    grown = ndimage.distance_transform_edt(~ink) <= limit / 2 * R
    return count(ink, .1 * R * R) != count(grown, .02 * R * R)


def check(job):
    name, s, out = *job, []
    outline = lambda weight, form: list(un([p for _, p in layers(s, weight, form)]).contours)
    if name not in SIGNS and not s.get("mod"):  # a symbol with a slash or a badge keeps the place of the one it marks
        p = np.array([q for c in outline(400, "line") for q in flat(c)])
        low, high = p.min(0), p.max(0)
        size = ConvexHull(p + np.random.default_rng(0).normal(0, 1e-6, p.shape)).volume ** .5
        middle, long = np.abs((low + high) / 2 - 12).max(), (high - low).max()
        if name not in SCALES:
            out += [f"its middle is {middle:.1f} off"] * bool(middle > .8)
            out += [f"{long:.1f} units long"] * bool(long > 22.3)
            out += [f"small ({size:.1f})"] * bool(size < 14.6 and long < 18.4)
            out += [f"large ({size:.1f})"] * bool(size > 19.8)
        out += ["ink on the edge"] * bool(low.min() < .3 or high.max() > 23.7)
    if name not in TOUCH:
        out += [f"a white under {limit} at {weight}, {form} form" for weight, limit in WHITES for form in ("line", "fill") if narrow(outline(weight, form), limit)]
    return [f"{name}: {o}" for o in out]


if __name__ == "__main__":
    asked = sys.argv[1:] or list(S)
    jobs = [(n, S[n]) for n in asked] + [(n, SMALL[n]) for n in asked if n in SMALL]
    with Pool() as pool:
        found = [line for lines in pool.imap(check, jobs, chunksize=8) for line in lines]
    print("\n".join(found) or f"glyphs: {len(asked)} symbols, all within the limits")
    sys.exit(1 if found else 0)
