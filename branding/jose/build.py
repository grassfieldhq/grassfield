#!/usr/bin/env python3
"""José's portrait (ADR-0126, docs/design-system.md section 12.30): one drawing on two grounds.

  python3 branding/jose/build.py            rewrite the two files of ui/Grassfield/Ui/jose/
  python3 branding/jose/build.py --check    exit 1 when a file is not what this drawing gives

An original drawing: a woman seen from the front, a pink headscarf with its knot on the side, gold hoops, a cowrie necklace, a yellow dress, the hills of Grassfield behind
her. It stands on the tile of the app icons (104 units, corner 23.4, section 10). Qt's SVG reader has no clip-path, so what the tile, the dress and the eyes cut is cut here,
exactly, and the files are filled outlines and nothing else. It needs skia-pathops, one of the
packages of branding/glyphs/requirements.txt.
"""
import math
import re
import sys
from pathlib import Path

import pathops

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "ui/Grassfield/Ui/jose"
SIDE, CORNER = 104, 23.4
# The figure is drawn on a grid of its own, larger than the tile.
SCALE, LEFT, TOP = .0835, 7.8, 4.6
# (ground, hill): sage in the light appearance, the green of the brand in the dark one.
GROUNDS = {"portrait": ("#DDE8DA", "#A9C7AC"), "portrait-dark": ("#27723F", "#1B4D2E")}

HAIR, SKIN, SHADE, WHITE = "#2A1512", "#B0683F", "#8F4E2E", "#FBF3EA"
SCARF, FOLD, CREASE = "#EC6C9E", "#F695BC", "#CF4A80"
DRESS, PATTERN, HEM = "#EFB02B", "#B93A22", "#1F6B6B"
GOLD, SHELL, SLIT = "#E2AE45", "#F7ECD9", "#C9A77C"
LIPS, LOWER, MOUTH = "#CC3A42", "#E0616A", "#7E1D24"

STEP = re.compile(r"([MLHVCAZz])([^MLHVCAZz]*)")
NUMBER = re.compile(r"-?(?:\d+\.?\d*|\.\d+)")


def shape(text, move=lambda x, y: (x, y)):
    """an SVG path, absolute commands M L H V C and Z, as an outline"""
    p = pathops.Path()
    pen, x, y, is_open = p.getPen(), 0., 0., False
    for op, rest in STEP.findall(text):
        v = [float(n) for n in NUMBER.findall(rest)]
        if op in "Zz":
            pen.closePath()
            is_open = False
            continue
        if op == "H":
            v = [c for h in v for c in (h, y)]
        elif op == "V":
            v = [c for w in v for c in (x, w)]
        points = list(zip(v[::2], v[1::2]))
        x, y = points[-1]
        points = [move(*q) for q in points]
        if op == "M":
            if is_open:
                pen.endPath()
            pen.moveTo(points[0])
            is_open, points = True, points[1:]
        for i in range(0, len(points), 3 if op == "C" else 1):
            pen.curveTo(*points[i:i + 3]) if op == "C" else pen.lineTo(points[i])
    if is_open:
        pen.endPath()
    return p


def line(text, width):
    """the ink of a line with round ends"""
    p = shape(text)
    p.stroke(width, pathops.LineCap.ROUND_CAP, pathops.LineJoin.ROUND_JOIN, 4)
    p.convertConicsToQuads()
    p.simplify(fix_winding=True, keep_starting_points=False)
    return p


def oval(x, y, rx, ry, turn=0.):
    k, c, s = .5523, math.cos(turn), math.sin(turn)
    at = lambda u, v: (x + u * rx * c - v * ry * s, y + u * rx * s + v * ry * c)
    return shape("M0 -1C{k} -1 1 -{k} 1 0C1 {k} {k} 1 0 1C-{k} 1 -1 {k} -1 0C-1 -{k} -{k} -1 0 -1Z".format(k=k), at)


def ring(x, y, r, width):
    return pathops.op(oval(x, y, r + width / 2, r + width / 2), oval(x, y, r - width / 2, r - width / 2), pathops.PathOp.DIFFERENCE)


def cut(a, b):
    return pathops.op(a, b, pathops.PathOp.INTERSECTION)


def joined(parts):
    p = pathops.Path()
    pen = p.getPen()
    for part in parts:
        part.draw(pen)
    p.simplify(fix_winding=True, keep_starting_points=False)
    return p


def bezier(p, t):
    u = 1 - t
    return tuple(u ** 3 * a + 3 * u * u * t * b + 3 * u * t * t * c + t ** 3 * d for a, b, c, d in zip(*p))


def necklace():
    shells, slits = [], []
    for side in (1, -1):
        thread = [(552 + side * 92, 872), (552 + side * 112, 960), (552 + side * 66, 1075), (552 + side * 16, 1190)]
        for k in range(9):
            t = k / 8.4 + .02
            (x, y), (x2, y2) = bezier(thread, t), bezier(thread, min(1, t + .02))
            a = math.atan2(y2 - y, x2 - x) - math.pi / 2
            shells.append(oval(x, y, 12.5, 18.5, a))
            dx, dy = -math.sin(a) * 11, math.cos(a) * 11
            slits.append(line(f"M{x - dx:.2f} {y - dy:.2f}L{x + dx:.2f} {y + dy:.2f}", 3.6))
    return [(SHELL, joined(shells)), (SLIT, joined(slits))]


def eye(side):
    at = lambda x, y: (552 + side * (99 + x), 543 + y)
    lens = shape("M-46 4C-30 -22 16 -30 52 -7C28 20 -18 22 -46 4Z", at)
    x, y = at(1, -3)
    lash = shape("M-47 4C-31 -23 16 -31 60 -14", at)
    lash.stroke(9, pathops.LineCap.ROUND_CAP, pathops.LineJoin.ROUND_JOIN, 4)
    lash.convertConicsToQuads()
    # The light falls from one side: the two glints stand on the same side of their pupils.
    return [(SHADE, shape("M-48 2C-32 -34 18 -44 62 -16C40 -26 -14 -28 -48 2Z", at)), (WHITE, lens), (HAIR, cut(oval(x, y, 21, 21), lens)),
            (WHITE, oval(552 + side * 99 + 7, 533, 5, 5)), (HAIR, lash), (HAIR, shape("M-50 -62C-24 -84 28 -90 74 -54C30 -78 -14 -74 -46 -54C-51 -53 -54 -58 -50 -62Z", at))]


def figure():
    """[(colour, outline)], from the back to the front"""
    dress = shape("M336 930C230 960 130 1010 100 1300H1010C980 1010 880 960 770 930L758 1062C690 1082 416 1082 346 1062Z")
    lozenges = [shape(f"M{x} {y - 9}L{x + 9} {y}L{x} {y + 9}L{x - 9} {y}Z") for r in range(8) for k in range(22)
                for x, y in [(60 + k * 52 + (26 if r % 2 else 0), 940 + r * 40)]]
    return [
        (HAIR, shape("M372 540C350 720 372 860 318 985H786C732 860 754 720 732 540Z")),
        (SKIN, shape("M468 760C470 850 460 878 400 902C370 914 340 922 320 934L330 1100H776L786 934C764 922 734 914 704 902C644 878 634 850 636 760Z")),
        (SHADE, shape("M468 782C490 850 520 900 566 912C606 900 628 850 636 782Z")),
        (DRESS, dress), (PATTERN, cut(joined(lozenges), dress)), (HEM, line("M336 930L346 1062C416 1082 690 1082 758 1062L770 930", 13)),
        *necklace(),
        (GOLD, joined([ring(333, 728, 76, 13), ring(771, 728, 76, 13)])),
        (HAIR, shape("M350 602C322 430 420 330 552 330C684 330 782 430 760 588C740 600 380 610 350 602Z")),
        (SHADE, shape("M366 560C340 545 336 590 346 622C352 646 366 656 376 640ZM738 560C764 545 768 590 758 622C752 646 738 656 728 640Z")),
        (SKIN, shape("M356 520C352 640 370 716 422 778C462 826 508 854 552 854C596 854 642 826 682 778C734 716 752 640 748 520C746 390 680 300 552 300C424 300 358 390 356 520Z")),
        (HAIR, shape("M348 596C338 420 430 320 552 320C674 320 766 420 756 596C748 588 744 570 742 552C734 470 700 404 640 366C610 350 494 350 464 366C404 404 370 470 362 552C360 570 356 588 348 596Z")),
        *eye(1), *eye(-1),
        (SHADE, shape("M507 655C524 648 538 659 552 661C566 659 580 648 597 655C588 672 568 677 552 677C536 677 516 672 507 655Z")),
        (SHADE, joined([line("M502 622C490 638 493 655 509 658", 8), line("M602 622C614 638 611 655 595 658", 8)])),
        (LIPS, shape("M470 724C498 715 516 701 535 700C543 700 548 705 552 706C556 705 561 700 569 700C588 701 606 715 634 724C612 768 586 787 552 787C518 787 492 768 470 724Z")),
        (LOWER, shape("M508 760C534 774 570 774 596 760C584 778 570 783 552 783C534 783 520 778 508 760Z")),
        (MOUTH, line("M473 725C504 745 530 741 552 746C574 741 600 745 631 725", 6.5)),
        (SHADE, joined([line("M461 711C460 720 463 727 471 730", 6.5), line("M643 711C644 720 641 727 633 730", 6.5)])),
        # The headscarf: its turns round the head, the two ends on the side, the knot.
        (SCARF, shape("M346 604C286 430 322 200 552 190C782 200 822 410 764 590C770 470 694 356 552 350C410 356 338 470 346 604Z")),
        (FOLD, shape("M764 590C770 470 694 356 552 350C500 352 456 366 420 392C520 306 700 300 794 446C792 496 780 544 764 590Z")),
        (CREASE, joined([line("M470 268C600 240 712 284 776 384", 9), line("M520 226C600 214 670 232 726 286", 9)])),
        (SCARF, shape("M300 250H420V400H330Z")),
        (SCARF, shape("M352 300C270 200 160 190 70 236C76 330 92 400 112 474C200 440 290 390 352 300Z")),
        (FOLD, shape("M366 312C280 350 190 440 160 520C200 560 270 572 336 552C362 470 372 390 366 312Z")),
        (CREASE, joined([line("M330 292C250 270 180 280 118 310", 9), line("M344 340C300 400 260 450 232 510", 9)])),
        (FOLD, shape("M236 168C250 80 310 6 392 8C480 10 524 80 536 150C540 220 480 296 400 300C320 296 262 240 236 168Z")),
        (SCARF, shape("M392 8C480 10 524 80 560 128C610 150 640 180 634 214C560 214 490 260 440 300C500 200 480 80 392 8Z")),
        (CREASE, joined([line("M300 110C330 190 370 230 430 246", 9), line("M356 62C366 130 396 176 446 196", 9)])),
    ]


def tile():
    r, s = CORNER, SIDE
    k = r * (1 - .5523)
    return shape(f"M{r} 0H{s - r}C{s - k} 0 {s} {k} {s} {r}V{s - r}C{s} {s - k} {s - k} {s} {s - r} {s}H{r}C{k} {s} 0 {s - k} 0 {s - r}V{r}C0 {k} {k} 0 {r} 0Z")


def written(p):
    f = lambda q: " ".join(f"{v:.2f}".rstrip("0").rstrip(".") for v in q)
    out = []
    for op, a in p.segments:
        if op == "qCurveTo":
            for i in range(len(a) - 1):
                end = a[i + 1] if i == len(a) - 2 else tuple((u + v) / 2 for u, v in zip(a[i], a[i + 1]))
                out.append(f"Q{f(a[i])} {f(end)}")
        elif op in ("closePath", "endPath"):
            out.append("Z")
        else:
            out.append({"moveTo": "M", "lineTo": "L", "curveTo": "C"}[op] + " ".join(map(f, a)))
    return "".join(out).replace("-0 ", "0 ")


def drawn(ground, hill):
    frame = tile()
    layers = [(ground, frame), (hill, cut(shape("M0 80C22 74 34 58 54 58C76 58 84 74 104 77V104H0Z"), frame))]
    for colour, p in figure():
        layers.append((colour, cut(p.transform(SCALE, 0, 0, SCALE, LEFT, TOP), frame)))
    body = "".join(f'<path fill="{c}" d="{written(p)}"/>\n' for c, p in layers)
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {SIDE} {SIDE}">\n{body}</svg>\n'


def main(check):
    stale = []
    for name, grounds in GROUNDS.items():
        target, text = OUT / f"{name}.svg", drawn(*grounds)
        if target.is_file() and target.read_text(encoding="utf-8") == text:
            continue
        stale.append(str(target.relative_to(ROOT)))
        if not check:
            OUT.mkdir(exist_ok=True)
            target.write_text(text, encoding="utf-8")
    print(f"jose: {len(GROUNDS)} files, {len(stale)} {'stale' if check else 'written'}" + "".join(f"\n  {p}" for p in stale))
    return 1 if check and stale else 0


if __name__ == "__main__":
    sys.exit(main("--check" in sys.argv[1:]))
