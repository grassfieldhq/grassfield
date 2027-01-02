"""The layers the shell's shader puts together and moves, for one hour: land, sky, clouds, mist, and the distance of every pixel.

    python plates.py RENDER.exr CLOUDS.npz OUT_DIR --phase evening --width 2560

  land.webp    the land through the lens and the film, without its mist; its alpha is its coverage of the sky
  sky.webp     the sky without clouds (the sun, the moon and the stars in it)
  clouds.webp  the clouds, LAP times wider than the picture, from its top to the horizon; its right edge continues at its left
  mist.webp    the colour the mist has in each direction (small)
  depth.png    red and green: the distance, log2(metres) / 14 in 16 bits; blue: what is left of the light in a cloud's shadow
"""
import argparse
import json
import os

import numpy as np
from PIL import Image

import clouds
import develop as D
from scene_light import DARK, look_for


OVERLAP = 0.18
LAP = clouds.SPAN * (1 - OVERLAP)


def ring(plate):
    """The band of clouds closed on itself: its last OVERLAP melts into its first. Colours are premultiplied, so the sum is light."""
    w = plate.shape[1]
    v = round(w * OVERLAP)
    out = plate[:, :w - v].copy()
    t = D.smooth(0, 1, (np.arange(v) + 0.5) / v)[None, :, None].astype(np.float32)
    out[:, :v] = plate[:, :v] * t + plate[:, w - v:] * (1 - t)
    return out


def still(path, plate, phase, appearance, out, time=0.0):
    look = look_for(phase, appearance)
    D.save(D.finish(D.compose(*D.load(path), look, time, plate), look), out)


def export(path, plate, phase, folder, width):
    os.makedirs(folder, exist_ok=True)
    look = look_for(phase)
    sun, sky, place, z, cover, bare = D.load(path)
    lit = dict(look, shadows=0)
    p = D.compose(sun, sky, place, z, cover, bare, lit, 0.0, plate, parts=True)
    gain, veil = D.response(p["full"], look)
    # The sky stays while the clouds move over it: it is exposed as if they were not there, or it would keep their print.
    empty = D.compose(sun, sky, place, z, cover, bare, lit, 0.0, None, parts=True)
    gain0, veil0 = D.response(empty["full"], look)
    h = gain.shape[0]
    share = p["share"]

    def put(name, rgb, alpha=None, size=None, quality=88):
        a = rgb if alpha is None else np.concatenate([rgb, alpha], -1)
        dither = np.random.default_rng(5).random(a.shape) - 0.5
        im = Image.fromarray(np.clip(a * 255 + 0.5 + dither * (1 if alpha is None else 0), 0, 255).astype(np.uint8))
        if size and im.size != size:
            im = im.resize(size, Image.LANCZOS)
        im.save(os.path.join(folder, name), quality=quality, method=6, exact=True)

    size = (width, round(width / 16 * 9))
    solid = p["ground"] / np.maximum(share, 1e-3)
    # Under the sky the land's colour goes on upwards, so that no edge turns grey when the picture is scaled.
    from scipy.ndimage import distance_transform_edt
    _, (iy, ix) = distance_transform_edt(share[..., 0] < 0.5, return_indices=True)
    solid = solid[iy, ix]
    land = D.expose(solid + p["beams"], gain, veil, look)
    put("land.webp", land, share, size, 86)
    open_sky = share[..., 0] < 0.5
    part = np.mean(p["beams"][open_sky]) / max(np.mean(empty["beams"][open_sky]), 1e-6) if look["rays"] else 0.0
    _, (sy, sx) = distance_transform_edt(~open_sky, return_indices=True)
    put("sky.webp", D.expose(empty["clear"] + empty["beams"] * part, gain0, veil0, look)[sy, sx], None, size if look.get("stars") else (1280, 720), 90)
    put("mist.webp", D.expose(p["mist"] + p["beams"], gain, veil, look), None, (320, 180), 92)

    # The clouds move: they take each row's mean response, not the one of the place they started from.
    rows = int(h * 0.70)
    at = np.linspace(0, rows - 1, plate.shape[0])
    held = open_sky[:rows].any(1)
    count = np.maximum(open_sky[:rows].sum(1), 1)[:, None]

    def row(a):
        mean = (a[:rows] * open_sky[:rows, :, None]).sum(1) / count
        return np.stack([np.interp(at, np.flatnonzero(held), mean[held, i]) for i in range(3)], -1)[:, None]

    plate = ring(plate)
    lit_c, sky_c, through, far = (plate[..., i:i + 1] for i in range(4))
    c = lit_c * np.array(look["cloud_sun"]) + sky_c * np.array(look["cloud_sky"])
    hazed = 1 - np.exp(-far * np.array([0.80, 1.0, 1.25]) * look["cloud_haze"])
    behind, g, f, g0, f0 = (row(a) for a in (p["clear"], gain, veil, gain0, veil0))
    c = c * (1 - hazed) + behind * hazed * (1 - through)
    # The light with the cloud and without it; then the colour and the cover that lead from the one to the other.
    # A thin veil the sun shines through covers more than it hides: its cover is what its brightness needs.
    light = lambda a, g, f: D.unfilm(D.expose(a, g, f, look) ** 2.2)
    seen = light(c + behind * through, g0 * through + g * (1 - through), f0 * through + f * (1 - through))
    bare_sky = light(behind, g0, f0)
    # No colour much brighter than what shows, the sky's own where there is nothing, and a cover rounded at random: a vivid colour
    # on a hair of cover would not survive the file's eight bits.
    more = seen - bare_sky
    alpha = np.clip(np.maximum(1 - through, (more / np.maximum(0.5, more * 1.05)).max(-1, keepdims=True)), 0, 1)
    c = np.where(alpha > 0.002, bare_sky + more / np.maximum(alpha, 0.002), bare_sky)
    c = np.clip(D.film(np.maximum(c, 0)), 0, 1) ** (1 / 2.2)
    put("clouds.webp", c, np.floor(alpha * 255 + np.random.default_rng(6).random(alpha.shape)) / 255, None, 88)

    y = np.where(z < 50000, place[..., 1], 12000.0)
    y = np.where(share[..., 0] < 0.5, y[iy, ix], y)
    near = y < 60
    y = np.where(near, D.gaussian_filter(np.minimum(y, 60), 6), y)
    dark = (p["all"] - p["lit"] * look.get("shadows", 0)) / np.maximum(p["all"], 1e-6)
    left = D.expose(solid * dark[iy, ix], gain, veil, look).mean(-1) / np.maximum(land.mean(-1), 1e-3)
    left = np.where(near, 1.0, np.clip(left, 0, 1))
    q = np.array(Image.fromarray(y.astype(np.float32)).resize((1920, 1080), Image.NEAREST))
    code = np.clip(np.log2(np.maximum(q, 1)) / 14 * 65535, 0, 65535).astype(np.int64)
    small = np.array(Image.fromarray(left.astype(np.float32)).resize((1920, 1080), Image.BILINEAR))
    Image.fromarray(np.stack([code >> 8, np.where(q < 60, 0, code & 0xF8), (small * 255).astype(np.int64) & 0xF8], -1).astype(np.uint8)).save(
        os.path.join(folder, "depth.png"), optimize=True)
    with open(os.path.join(folder, "look.json"), "w") as f:
        json.dump({k: look[k] for k in ("mist_density", "mist_top", "mist_relief", "mist_lid", "wind")} | {"shadows": look.get("shadows", 0), "dark": DARK[phase]}, f)


if __name__ == "__main__":
    a = argparse.ArgumentParser()
    a.add_argument("exr")
    a.add_argument("clouds")
    a.add_argument("folder")
    a.add_argument("--phase", required=True)
    a.add_argument("--width", type=int, default=2560)
    a.add_argument("--still", help="also write the whole picture here ({set} stands for light and dark)")
    args = a.parse_args()
    plate = np.load(args.clouds)["plate"]
    export(args.exr, plate, args.phase, args.folder, args.width)
    if args.still:
        for s in ("light", "dark"):
            still(args.exr, plate, args.phase, s, args.still.replace("{set}", s))
