#!/usr/bin/env python3
"""Window edge and shadow measurements for tests/compositor/window_edge.sh (ADR-0024 C-3 and C-4, note 2026-11-03).

  edge_measure.py profile <capture.ppm> <scale> <x> <y> <w> <h> <background #rrggbb>
      x y w h: the window's logical box on the output. Prints one JSON object: per side (left, right, top, bottom) the
      device pixels across it from 8 inside the window's edge to 160 outside it ("rgb"), the first pixel outside the edge
      ("edge", rounded from the logical box) and the darkening of each outside pixel against the flat background ("alpha":
      1 - pixel / background, the mean of the three channels). Across the side's middle, or the nearest place within a quarter of
      the side where the window is one colour under its rim ("at", device pixels from the middle): a picture of the window's own
      page that meets the edge at the middle is no rim. Nowhere flat (a light drawn further in all along): the middle.
  edge_measure.py background <capture.ppm> <x> <y> <#rrggbb>
      Exit 0 when the device pixel x, y is that colour within 3 levels per channel (the wallpaper's crossfade is done).
  edge_measure.py report <out.txt> <out.svg> <plugin|hyprland> <range> <power> <alpha> <offset> <profile.json>...
      Compares each profile with Hyprland 0.56.2's shadow model at the given values (shadow.glsl: alpha * (1 - d / range)
      ^ power outside the window box moved down by the offset, alpha inside it; "plugin": <range> is the elevation's blur and
      the box, the falloff and the share are the plugin's soft edge, compositor/src/core/WindowShadow.hpp) and, for the record,
      with the box shadow of docs/design-system.md section 7 (below). Writes key=value lines (out.txt) and a plot (out.svg).
  edge_measure.py corners <capture.ppm> <scale> <x> <y> <w> <h> <rounding> <power> [<corner>]
      The inner rim on the four corner arcs (the plugin's dark rim, ADR-0024 note 2026-11-03). x y w h: the window's frame
      (logical; with the plugin's titlebar on a third-party window), placed on device pixels as Hyprland places it
      (hyprutils' CBox::round); the corner radius int(rounding * power / 2 * scale) (Hyprland's own window rounding,
      CWindow::rounding()) and the rim's width roundf(scale) device pixels, as the plugin draws them (rounding and power:
      decoration.rounding and rounding_power). Per corner and per 15-degree sector of its arc (0 degrees: where the arc
      meets the left or right side; 90: the top or the bottom), at the rounding power's distance from the corner's centre:
      "rim", the brightest pixel of the rim's band (pixel centres from width - 0.15 to 0.45 device pixels inside the arc:
      the rim's middle, where the window's own surface is opaque, clear of the contact pixel's anti-aliasing) and "base",
      the median of the window 2.5 to 4.5 device pixels further in (levels, the mean of the three channels). <corner>: the one
      where a control lies that close to the arc (the capsule of the plugin's titlebar, top-left); its "base" is then the
      opposite corner's, on the same bar. Prints one JSON object.
  edge_measure.py column <capture.ppm> <x> <y> <n>
      The levels (mean of the three channels) of n device pixels from (x, y) down, as a JSON list: the rows round the
      titlebar's hairline and the client's top row.

Section 7's box shadow (cahier des charges R-4.5.2; docs/design-system.md section 7, "0 24 60 at 28 %": offset, blur,
opacity): the window's box moved down by the offset and blurred by a Gaussian of sigma = blur / 2, at that opacity. The plugin
follows it within 5 % of the opacity; Hyprland alone draws its own falloff (config/hypr/grassfield/looknfeel.lua: as much shadow
outside the window), so this reference is plotted and reported, never judged.
"""
import json
import math
import sys

INSIDE, OUTSIDE = 8, 160


def section7(side, d, blur, alpha, offset):
    """Section 7's box shadow at d pt outside the window's edge (the straight part of a side): the box moved down by the
    offset, under a Gaussian of sigma = blur / 2, at that opacity."""
    if side == "bottom":
        d -= offset
    elif side == "top":
        d += offset
    return alpha * 0.5 * math.erfc(d / (blur / 2 * math.sqrt(2)))


def soft(blur, alpha):
    """The plugin's soft edge (compositor/src/core/WindowShadow.hpp kInset, kRange, kShare): inset, range and opacity."""
    return blur * 16 / 60, blur * 84 / 60, alpha * 0.75


def model(side, d, rng, power, alpha, offset, inset=0.0):
    """The shadow's darkening at d pt outside the window's edge (the straight part of a side)."""
    if side == "bottom":
        d -= offset
    elif side == "top":
        d += offset
    d += inset
    if d <= 0:
        return alpha
    if d >= rng:
        return 0.0
    return alpha * (1 - d / rng) ** power


def read_ppm(path):
    with open(path, "rb") as f:
        data = f.read()
    fields, pos = [], 0
    while len(fields) < 4:
        while data[pos:pos + 1].isspace():
            pos += 1
        if data[pos:pos + 1] == b"#":
            pos = data.index(b"\n", pos) + 1
            continue
        end = pos
        while not data[end:end + 1].isspace():
            end += 1
        fields.append(data[pos:end])
        pos = end
    pos += 1
    if fields[0] != b"P6" or int(fields[3]) != 255:
        raise SystemExit("edge_measure: not an 8-bit P6 PPM: " + path)
    return int(fields[1]), int(fields[2]), data[pos:]


def profile(args):
    path, scale = args[0], float(args[1])
    x, y, w, h = (float(v) for v in args[2:6])
    bg = tuple(int(args[6].lstrip("#")[i:i + 2], 16) for i in (0, 2, 4))
    width, height, px = read_ppm(path)

    def rgb(ix, iy):
        if not (0 <= ix < width and 0 <= iy < height):
            return None
        i = (iy * width + ix) * 3
        return list(px[i:i + 3])

    left, top = c_round(x * scale), c_round(y * scale)  # as Hyprland places the window (C rounding)
    right, bottom = c_round((x + w) * scale), c_round((y + h) * scale)  # first device pixel past the box
    mx, my = (left + right) // 2, (top + bottom) // 2
    sides = {  # (first outside pixel at the middle, step outwards, the side's length)
        "left": ((left - 1, my), (-1, 0), bottom - top), "right": ((right, my), (1, 0), bottom - top),
        "top": ((mx, top - 1), (0, -1), right - left), "bottom": ((mx, bottom), (0, 1), right - left),
    }
    rim = c_round(scale)

    def flat(ex, ey, dx, dy):
        under = [rgb(ex + dy * n - dx * k, ey + dx * n - dy * k) for n in (-1, 0, 1) for k in range(rim + 1, INSIDE + 1)]
        return None not in under and all(max(p[c] for p in under) - min(p[c] for p in under) <= 2 for c in range(3))
    out = {"scale": scale, "box": [x, y, w, h], "background": "#%02X%02X%02X" % bg, "sides": {}}
    for name, ((ex, ey), (dx, dy), length) in sides.items():
        places = [0] + [s * n for n in range(8, length // 4, 8) for s in (1, -1)]
        at = next((n for n in places if flat(ex + abs(dy) * n, ey + abs(dx) * n, dx, dy)), 0)
        ex, ey = ex + abs(dy) * at, ey + abs(dx) * at
        pixels = [rgb(ex + dx * k, ey + dy * k) for k in range(-INSIDE, OUTSIDE)]
        alpha = []
        for p in pixels[INSIDE:]:
            alpha.append(None if p is None else round(sum(1 - p[c] / bg[c] for c in range(3)) / 3, 4))
        out["sides"][name] = {"rgb": pixels, "edge": INSIDE, "alpha": alpha, "at": at}
    json.dump(out, sys.stdout)
    print()


def c_round(v):
    """C's round(): half away from zero (Python's round() is to even)."""
    return math.floor(v + 0.5) if v >= 0 else -math.floor(-v + 0.5)


def corners(args):
    path, scale = args[0], float(args[1])
    x, y, w, h = (float(v) for v in args[2:6])
    rounding, power = float(args[6]), float(args[7])
    width, height, px = read_ppm(path)

    def level(ix, iy):
        if not (0 <= ix < width and 0 <= iy < height):
            return None
        i = (iy * width + ix) * 3
        return sum(px[i:i + 3]) / 3

    # hyprutils CBox::scale(s).round(): x, y rounded; then the width and height to the rounded right and bottom edges.
    fx, fy = c_round(x * scale), c_round(y * scale)
    fw, fh = c_round(x * scale + w * scale - fx), c_round(y * scale + h * scale - fy)
    # Hyprland 0.56.2 CWindow::rounding() is decoration.rounding x rounding_power / 2 ("perceived roundness", read from
    # the binary): 26 pt for 20 at 2.6; the shaders take it times the scale as an int (32 px at 1.25).
    radius = int(rounding * power / 2 * scale)
    t = c_round(scale)  # roundf(1 pt * scale)
    out = {"scale": scale, "frame_px": [fx, fy, fw, fh], "radius_px": radius, "width_px": t, "corners": {}}
    centres = {"top-left": (fx + radius, fy + radius, -1, -1), "top-right": (fx + fw - radius, fy + radius, 1, -1),
               "bottom-left": (fx + radius, fy + fh - radius, -1, 1), "bottom-right": (fx + fw - radius, fy + fh - radius, 1, 1)}
    for name, (cx, cy, sx, sy) in centres.items():
        rim, base = [None] * 6, [[] for _ in range(6)]
        for oy in range(radius + 1):
            for ox in range(radius + 1):
                ix = cx + ox if sx > 0 else cx - 1 - ox
                iy = cy + oy if sy > 0 else cy - 1 - oy
                dx, dy = abs(ix + 0.5 - cx), abs(iy + 0.5 - cy)
                d = (dx ** power + dy ** power) ** (1 / power)
                k = min(5, int(math.degrees(math.atan2(dy, dx)) // 15))
                v = level(ix, iy)
                if v is None:
                    continue
                if radius - t + 0.15 <= d <= radius - 0.45:  # the rim's middle, where the surface is opaque
                    rim[k] = v if rim[k] is None else max(rim[k], v)
                elif radius - t - 3.5 <= d <= radius - t - 1.5:
                    base[k].append(v)
        sectors = []
        for k in range(6):
            b = sorted(base[k])
            sectors.append({"deg": [15 * k, 15 * k + 15], "rim": None if rim[k] is None else round(rim[k], 1),
                            "base": round(b[len(b) // 2], 1) if b else None})
        out["corners"][name] = sectors
    for name in args[8:9]:
        other = name.replace("left", "right") if "left" in name else name.replace("right", "left")
        for sector, same in zip(out["corners"][name], out["corners"][other]):
            sector["base"] = same["base"]
    json.dump(out, sys.stdout)
    print()


def column(args):
    width, height, px = read_ppm(args[0])
    x, y, n = int(args[1]), int(args[2]), int(args[3])
    levels = []
    for iy in range(y, y + n):
        i = (iy * width + x) * 3
        levels.append(round(sum(px[i:i + 3]) / 3, 1) if 0 <= x < width and 0 <= iy < height else None)
    json.dump(levels, sys.stdout)
    print()


def background(args):
    width, height, px = read_ppm(args[0])
    x, y = int(args[1]), int(args[2])
    want = tuple(int(args[3].lstrip("#")[i:i + 2], 16) for i in (0, 2, 4))
    if not (0 <= x < width and 0 <= y < height):
        raise SystemExit("edge_measure: %d,%d is outside the %dx%d capture" % (x, y, width, height))
    i = (y * width + x) * 3
    got = tuple(px[i:i + 3])
    if any(abs(g - w) > 3 for g, w in zip(got, want)):
        print("background at %d,%d: #%02X%02X%02X, not #%02X%02X%02X" % ((x, y) + got + want), file=sys.stderr)
        raise SystemExit(1)


def report(args):
    out_txt, out_svg = args[0], args[1]
    blur, power, opacity, offset = (float(v) for v in args[3:7])
    inset, rng, alpha = soft(blur, opacity) if args[2] == "plugin" else (0.0, blur, opacity)
    if args[2] != "plugin":
        blur = 60.0  # section 7's, for the record
    params = (rng, power, alpha, offset, inset)
    lines, curves = [], []
    for path in args[7:]:
        with open(path) as f:
            prof = json.load(f)
        tag = path.rsplit("/", 1)[-1].removesuffix(".json")
        scale = prof["scale"]
        for side in ("left", "right", "top", "bottom"):
            a = prof["sides"][side]["alpha"]
            pts = [((k + 0.5) / scale, v) for k, v in enumerate(a) if v is not None]
            # past the contact pixel: the shadow alone (ours: from the second device pixel, 0.8 pt at 1.25)
            shadow = [(d, v) for d, v in pts[1:] if d <= 60]
            dm = max(abs(v - model(side, d, *params)) for d, v in shadow)
            ds7 = max(abs(v - section7(side, d, blur, opacity, offset)) for d, v in shadow)
            lines.append(f"{tag}.{side}.contact={pts[0][1]:.3f}")
            lines.append(f"{tag}.{side}.model_max_dev={dm:.3f}")
            lines.append(f"{tag}.{side}.section7_max_dev={ds7:.3f}")
            for want in (1, 2, 4, 8, 10, 12, 16, 20, 24, 32, 40, 48):
                d, v = min(shadow, key=lambda t: abs(t[0] - want))
                lines.append(f"{tag}.{side}.at{want}pt={v:.3f} model={model(side, d, *params):.3f} "
                             f"section7={section7(side, d, blur, opacity, offset):.3f}")
            curves.append((tag + " " + side, side, pts))
    with open(out_txt, "w") as f:
        f.write("\n".join(lines) + "\n")
    write_svg(out_svg, curves, params, (blur, opacity, offset))


def write_svg(path, curves, params, reference):
    """One panel per side: measured curves, the model at the given values and section 7's box shadow at the same values."""
    W, H, M = 420, 300, 40
    panels = [("side", ("left", "right")), ("top", ("top",)), ("bottom", ("bottom",))]
    colours = ["#1f77b4", "#ff7f0e", "#2ca02c", "#d62728", "#9467bd", "#8c564b", "#e377c2", "#7f7f7f", "#bcbd22", "#17becf"]
    svg = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{3 * W}" height="{H + 120}" font-family="sans-serif" '
           f'font-size="11"><rect width="100%" height="100%" fill="white"/>']

    def xy(px0, d, a):
        return px0 + M + d / 60 * (W - 2 * M), M + (1 - a / 0.5) * (H - 2 * M)

    legend = []
    for i, (title, sides) in enumerate(panels):
        x0 = i * W
        svg.append(f'<text x="{x0 + M}" y="20" font-weight="bold">{title} (darkening vs pt from the edge)</text>')
        svg.append(f'<rect x="{x0 + M}" y="{M}" width="{W - 2 * M}" height="{H - 2 * M}" fill="none" stroke="#999"/>')
        for t in (0.1, 0.2, 0.3, 0.4):
            _, gy = xy(x0, 0, t)
            svg.append(f'<line x1="{x0 + M}" x2="{x0 + W - M}" y1="{gy}" y2="{gy}" stroke="#eee"/>'
                       f'<text x="{x0 + 6}" y="{gy + 4}">{t}</text>')
        for d in (0, 8, 16, 24, 32, 40, 48, 56):
            gx, _ = xy(x0, d, 0)
            svg.append(f'<text x="{gx - 6}" y="{H - M + 14}">{d}</text>')
        ref = " ".join("%.1f,%.1f" % xy(x0, d / 4, section7(title, d / 4, *reference)) for d in range(0, 241))
        svg.append(f'<polyline points="{ref}" fill="none" stroke="black" stroke-width="2.5"/>')
        mod = " ".join("%.1f,%.1f" % xy(x0, d / 4, model(title if title != "side" else "left", d / 4, *params))
                       for d in range(1, 241))
        svg.append(f'<polyline points="{mod}" fill="none" stroke="#888" stroke-width="1.5" stroke-dasharray="5,3"/>')
        n = 0
        for label, side, pts in curves:
            if side not in sides:
                continue
            c = colours[n % len(colours)]
            n += 1
            poly = " ".join("%.1f,%.1f" % xy(x0, d, max(0.0, min(0.5, v))) for d, v in pts if d <= 60)
            svg.append(f'<polyline points="{poly}" fill="none" stroke="{c}" stroke-width="1.2"/>')
            if i == 0 or side != "left":
                legend.append((label, c))
    y = H + 10
    svg.append(f'<text x="{M}" y="{y}">black: section 7 box shadow (Gaussian, sigma = range / 2); grey dashed: Hyprland '
               f'model at range {params[0]:g}, power {params[1]:g}, alpha {params[2]:g}, offset {params[3]:g}</text>')
    for j, (label, c) in enumerate(legend[:24]):
        lx, ly = M + (j % 4) * 290, y + 16 + (j // 4) * 14
        svg.append(f'<rect x="{lx}" y="{ly - 9}" width="10" height="10" fill="{c}"/><text x="{lx + 14}" y="{ly}">{label}</text>')
    svg.append("</svg>")
    with open(path, "w") as f:
        f.write("\n".join(svg))


if __name__ == "__main__":
    if len(sys.argv) >= 9 and sys.argv[1] == "profile":
        profile(sys.argv[2:])
    elif len(sys.argv) == 6 and sys.argv[1] == "background":
        background(sys.argv[2:])
    elif len(sys.argv) >= 9 and sys.argv[1] == "report":
        report(sys.argv[2:])
    elif len(sys.argv) in (10, 11) and sys.argv[1] == "corners" and sys.argv[10:] in ([], ["top-left"], ["top-right"]):
        corners(sys.argv[2:])
    elif len(sys.argv) == 6 and sys.argv[1] == "column":
        column(sys.argv[2:])
    else:
        raise SystemExit(__doc__)
