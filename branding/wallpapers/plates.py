"""The layers the shell's shader puts together and moves, for one hour: land, sky, clouds, mist, and the distance of every pixel.

    python plates.py RENDER.exr CLOUDS.npz OUT_DIR --phase evening --width 2560

  land.webp    the land through the lens and the film, without its mist; its alpha is its coverage of the sky
  sky.webp     the sky without clouds (the sun, the moon and the stars in it)
  clouds.webp  the clouds, SPAN times wider than the picture, from its top to the horizon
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
    put("sky.webp", D.expose(p["clear"] + p["beams"], gain, veil, look), None, size if look.get("stars") else (1280, 720), 90)
    put("mist.webp", D.expose(p["mist"] + p["beams"], gain, veil, look), None, (320, 180), 92)

    # The clouds move: they take each row's mean response, not the one of the place they started from.
    rows = int(h * 0.70)
    at = np.linspace(0, rows - 1, plate.shape[0])
    row = lambda a: np.stack([np.interp(at, np.arange(rows), a[:rows].mean(1)[:, i]) for i in range(3)], -1)[:, None]
    lit_c, sky_c, through, far = (plate[..., i:i + 1] for i in range(4))
    c = lit_c * np.array(look["cloud_sun"]) + sky_c * np.array(look["cloud_sky"])
    alpha = np.clip((1 - through - 0.035) / 0.965, 0, 1)          # the last breath of a cloud is no cloud: it would draw a ring
    hazed = 1 - np.exp(-far * np.array([0.80, 1.0, 1.25]) * look["cloud_haze"])
    c = c / np.maximum(1 - through, 2e-2) * (1 - hazed) + row(p["clear"]) * hazed
    put("clouds.webp", D.expose(c, row(gain), row(veil), look), alpha, (2304, round(2304 / clouds.SPAN / 16 * 9 * 0.70)), 86)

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
