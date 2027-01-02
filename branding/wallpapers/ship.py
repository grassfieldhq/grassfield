"""What the desktop ships of the hills: the stills, the layers that move, and what the shell has to know of their light.

    python ship.py STILLS PAGE OUT_DIR SEEN.js

  STILLS/<phase>-<set>.png and PAGE/<phase>/ come from plates.py (--still); OUT_DIR is ui/Grassfield/Ui/hills, SEEN.js
  ui/Grassfield/Ui/HillsSeen.js. The menu bar's text and the Mist over the picture are chosen from its luminance: it is measured here
  once, the way apps/wallpaper-tool measures a photograph, and for the clouds at every place of their lap.
"""
import json
import os
import shutil
import sys

import numpy as np
from PIL import Image

import develop as D
from plates import LAP
from scene_light import DARK

PHASES, SETS = ("dawn", "day", "evening", "night"), ("light", "dark")
COLS, ROWS, SAMPLES = 32, 18, 4          # square cells of a 16:9 picture, each of SAMPLES x SAMPLES means of its pixels
STRIPS = 90                              # the rows the menu bar's strip is made of, over the sky
LAPS = 48


def linear(rgb):
    c = np.asarray(rgb, np.float32) / 255
    c = np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
    return c @ np.array([0.2126, 0.7152, 0.0722], np.float32)


def code(lum, up):
    """A luminance as the two digits of the grey that has it, rounded outwards: no range is told narrower than it is."""
    grey = D.encode(np.clip(lum, 0, 1)) * 255
    return "%02x" % int(np.clip(np.ceil(grey) if up else np.floor(grey), 0, 255))


def cells(im):
    lum = linear(im.resize((COLS * SAMPLES, ROWS * SAMPLES), Image.BOX)).reshape(ROWS, SAMPLES, COLS, SAMPLES)
    return lum.min((1, 3)), lum.max((1, 3))


def strips(pictures):
    """For each row of the upper half: the 5th and the 95th percentile and the mean, the worst over the pictures."""
    out = []
    lums = [linear(p) for p in pictures]
    h = lums[0].shape[0]
    for r in range(STRIPS // 2):
        rows = [lum[round(r * h / STRIPS):max(round((r + 1) * h / STRIPS), round(r * h / STRIPS) + 1)] for lum in lums]
        low, high = min(np.percentile(a, 5) for a in rows), max(np.percentile(a, 95) for a in rows)
        out.append(code(low, False) + code(high, True) + code(np.mean([a.mean() for a in rows]), False))
    return "".join(out)


def laps(folder, which, dark):
    """The sky of scene.frag with its clouds at LAPS places of their way round."""
    light = lambda im: D.unfilm((np.asarray(im, np.float32) / 255) ** 2.2)
    w, h = 640, 360
    sky = light(Image.open(os.path.join(folder, "sky.webp")).convert("RGB").resize((w, h), Image.BOX))
    band = Image.open(os.path.join(folder, "clouds.webp")).convert("RGBA")
    band = band.resize((round(w * LAP), round(h * 0.70)), Image.BOX)
    a = np.asarray(band, np.float32)[..., 3:] / 255
    c = light(band.convert("RGB"))
    n = a.shape[0]
    out = []
    for k in range(LAPS):
        at = (np.floor(((np.arange(w) + 0.5) / w - 0.5) / LAP * a.shape[1] + (0.61 - k / LAPS) * a.shape[1]).astype(int)) % a.shape[1]
        p = sky.copy()
        p[:n] = sky[:n] * (1 - a[:, at]) + c[:, at] * a[:, at]
        y = D.film(p * (dark[0] if which == "dark" else 1))
        if which == "dark":
            grey = (y @ np.array([0.2126, 0.7152, 0.0722]))[..., None]
            y = grey + (y - grey) * dark[1]
        out.append(Image.fromarray((np.clip(y, 0, 1) ** (1 / 2.2) * 255).astype(np.uint8)))
    return out


def main(stills, page, out, seen):
    os.makedirs(out, exist_ok=True)
    told = {}
    left = np.asarray(Image.open(os.path.join(page, "day", "depth.png")).convert("RGB"))[..., 2]
    shade = float(np.percentile(left[left > 0], 1)) / 255          # what the darkest shadow of a cloud leaves of a hill's light
    for phase in PHASES:
        for name in ("land.webp", "sky.webp", "clouds.webp", "mist.webp"):
            shutil.copy(os.path.join(page, phase, name), os.path.join(out, "%s-%s" % (phase, name)))
        with open(os.path.join(page, phase, "look.json")) as f:
            look = json.load(f)
        for s in SETS:
            im = Image.open(stills.replace("{phase}", phase).replace("{set}", s)).convert("RGB")
            im.save(os.path.join(out, "%s-%s.webp" % (phase, s)), quality=86, method=6)
            im.resize((640, 360), Image.LANCZOS).save(os.path.join(out, "%s-%s-small.webp" % (phase, s)), quality=84, method=6)
            low, high = cells(im)
            round_ = laps(os.path.join(page, phase), s, look["dark"])
            sky_low = np.min([cells(p)[0].min(1) for p in round_], 0)
            sky_high = np.max([cells(p)[1].max(1) for p in round_], 0)
            told["%s.%s" % (phase, s)] = {
                "cells": "".join(code(a, False) + code(b, True) for a, b in zip(low.ravel(), high.ravel())),
                "strips": strips([im]),
                "lapCells": "".join(code(a, False) + code(b, True) for a, b in zip(sky_low, sky_high)),
                "lapStrips": strips(round_[::4]),
                "fog": [look["mist_density"], look["mist_top"], look["mist_relief"], look["mist_lid"]],
                "shadows": look["shadows"],
                "shade": round(1 - look["shadows"] * (1 - shade), 2),
                "dark": look["dark"] if s == "dark" else [1, 1],
            }
    shutil.copy(os.path.join(page, "day", "depth.png"), os.path.join(out, "depth.png"))
    Image.fromarray(D.lattice()).save(os.path.join(out, "noise.png"), optimize=True)
    with open(seen, "w") as f:
        f.write(".pragma library\n\n// Written by branding/wallpapers/ship.py from the pictures of hills/: not by hand.\n"
                "// Each luminance is the two hexadecimal digits of the grey that has it. `cells`: %d x %d cells, lowest and highest;\n"
                "// `strips`: the 5th and 95th percentile and the mean of each of the first %d of %d rows; `lapCells` and `lapStrips`: the same of\n"
                "// the sky with the clouds anywhere on their way round (one cell a row). `shade`:\n// what a cloud's shadow leaves of the land's light. `fog`, `shadows`, `dark`: for shaders/hills.frag.\n" % (COLS, ROWS, STRIPS // 2, STRIPS))
        f.write("const COLS = %d, ROWS = %d, STRIPS = %d, LAP = %s;\n" % (COLS, ROWS, STRIPS, round(LAP, 4)))
        f.write("const SEEN = %s;\n" % json.dumps(told, indent=4))


if __name__ == "__main__":
    main(*sys.argv[1:])
