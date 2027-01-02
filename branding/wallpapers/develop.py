"""Develop a render of scene.py as a camera would: air and mist between the hills, lens, film response, grain.

    python develop.py IN.exr OUT.png --phase day [--set light|dark] [--time SECONDS]

The mist is computed from every pixel's place, so the same formula moves it in the shell's shader.
"""
import argparse

import numpy as np
import OpenEXR
from PIL import Image
from scipy.ndimage import gaussian_filter, zoom

from scene_light import look_for


def channels(path):
    with OpenEXR.File(path, separate_channels=True) as f:
        found = {}
        for part in f.parts:
            for name, ch in part.channels.items():
                found[name] = np.asarray(ch.pixels, np.float32)
    return found


def group(ch, suffix, parts="RGB"):
    keys = [next(k for k in ch if k.endswith("%s.%s" % (suffix, p))) for p in parts]
    return np.stack([ch[k] for k in keys], -1)


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def lattice():
    """256 x 256 random values: the one source of the mist's and the shadows' shapes, a texture in the shader."""
    return np.random.default_rng(1).integers(0, 256, (256, 256), np.uint8)


_LATTICE = lattice().astype(np.float32) / 255


def value_noise(x, y):
    i, j = np.floor(x).astype(np.int64), np.floor(y).astype(np.int64)
    fx, fy = x - i, y - j
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)

    def at(a, b):
        return _LATTICE[(j + b) & 255, (i + a) & 255]
    return (at(0, 0) * (1 - fx) + at(1, 0) * fx) * (1 - fy) + (at(0, 1) * (1 - fx) + at(1, 1) * fx) * fy


def fbm(x, y, octaves=5, seed=1):
    out, amp, total = 0.0, 1.0, 0.0
    for k in range(octaves):
        out = out + amp * value_noise(x * 2.03 ** k + 17.3 * k + 37.1 * seed, y * 2.03 ** k + 9.1 * k + 17.7 * seed)
        total += amp
        amp *= 0.5
    return out / total


def film(x):
    """A filmic response fitted per channel with a soft shoulder, then a little of the light's own hue kept in the highlights."""
    a, b, c, d, e = 2.51, 0.03, 2.43, 0.59, 0.14
    y = np.clip(x * (a * x + b) / (x * (c * x + d) + e), 0, 1)
    return y


def unfilm(y):
    """The light film() was given, from what it shows: the layers are mixed there, as they were before the camera."""
    a, b, c, d, e = 2.51, 0.03, 2.43, 0.59, 0.14
    q, r = a - c * y, b - d * y
    return (np.sqrt(r * r + 4 * q * e * y) - r) / (2 * q)


def encode(x):
    return np.where(x <= 0.0031308, 12.92 * x, 1.055 * np.maximum(x, 1e-9) ** (1 / 2.4) - 0.055)


def resize(a, h, w):
    return np.stack([zoom(a[..., i], (h / a.shape[0], w / a.shape[1]), order=1, grid_mode=True, mode="nearest") for i in range(a.shape[-1])], -1)


def develop(path, look, time=0.0, clouds=None):
    return compose(*load(path), look, time, clouds)


def despeckle(colour, limit=1.5):
    """Hold back a lone pixel far brighter than what is around it: a leaf that caught the sun in too few samples."""
    light = colour.max(axis=2)
    around = np.stack([np.roll(light, (y, x), (0, 1)) for y in (-1, 0, 1) for x in (-1, 0, 1) if x or y])
    most = np.partition(around, 5, axis=0)[5] * limit + 1e-4         # the third brightest of the eight neighbours
    return colour * np.minimum(1.0, most / np.maximum(light, 1e-6))[..., None]


def load(path):
    """(the sun's light, the sky's light, place, distance, coverage, the bare sky) of a render, free of its noise."""
    from denoise import denoise
    ch = channels(path)
    albedo, normal = group(ch, "Denoising Albedo"), group(ch, "Denoising Normal", "XYZ")
    sun, sky = (denoise(despeckle(despeckle(group(ch, "Combined_" + g))), albedo, normal) for g in ("sun", "sky"))
    cover = np.clip(ch["ViewLayer.Combined.A"], 0, 1)
    bare = group(channels(path.replace(".exr", "-sky.exr")), "ViewLayer.Combined")
    return sun, sky, group(ch, "Position", "XYZ"), ch["ViewLayer.Depth.Z"], cover, resize(bare, *cover.shape)


def overcast(colour, plate, look, forward, time=0.0, disc=0.0, span=1.5):
    """The clouds over the sky: the plate covers the picture from its top to the horizon, and slides with the wind."""
    from scipy.ndimage import map_coordinates
    h, w, _ = colour.shape
    ph, pw, _ = plate.shape
    rows = int(h * 0.70)
    v, u = np.mgrid[0:rows, 0:w].astype(np.float32)
    px = (((u + 0.5) / w - 0.5) / span + 0.5) * pw - 0.5 - time * look.get("wind", 0.0) * pw
    py = (v + 0.5) / rows * ph - 0.5
    lit, sky, through, far = (map_coordinates(plate[..., i], [py, px], order=1, mode="nearest") for i in range(4))
    c = lit[..., None] * np.array(look["cloud_sun"]) + sky[..., None] * np.array(look["cloud_sky"])
    veil = 1 - np.exp(-far[..., None] * np.array([0.80, 1.0, 1.25]) * look["cloud_haze"])
    c = c * (1 - veil) + colour[:rows] * veil * (1 - through[..., None])
    out = colour.copy()
    out[:rows] = c + colour[:rows] * through[..., None] + disc[:rows] * smooth(0.55, 0.98, through)[..., None]
    return out


def shadows(place, time):
    """The shadows of the fair-weather clouds, gliding over the land: 0 in the sun, 1 under a cloud."""
    x, y = place[..., 0] - 9.0 * time, place[..., 1]
    n = 0.62 * fbm(x / 1500, y / 2100, 4, 23) + 0.38 * fbm(x / 520 + 5, y / 760, 4, 29)
    return smooth(0.50, 0.60, n) * smooth(60, 260, place[..., 1])


def compose(sun, sky, place, z, cover, bare, look, time=0.0, clouds=None, parts=False):
    h, w, _ = sun.shape
    # Where a pixel is mostly sky its distance is the sky's: the land's share takes its nearest land's.
    land = z < 50000
    d = np.where(land, z, 12000.0)
    lit = sun * look["sun_gain"]
    if look.get("shadows"):
        lit = lit * (1 - look["shadows"] * shadows(place, time))[..., None]
    ground = lit + sky * look["sky_gain"]
    colour = bare * look["sky_gain"]

    # The view ray, to know how near the sun each pixel looks.
    v, u = np.mgrid[0:h, 0:w].astype(np.float32)
    rx = ((u + 0.5) / w - 0.5) * (16 / 9) / 1.728
    rz = (0.70 - (v + 0.5) / h) / 1.728
    n = np.sqrt(rx * rx + 1 + rz * rz)
    e, b = np.radians(look["elevation"]), np.radians(look["bearing"])
    toward = (rx * np.sin(b) * np.cos(e) + np.cos(b) * np.cos(e) + rz * np.sin(e)) / n

    # The air: a thin blue haze everywhere, thicker and warmer towards the sun.
    g = 0.72
    forward = (1 - g * g) / (1 + g * g - 2 * g * toward) ** 1.5 / 6.5
    haze = np.array(look["haze"]) + forward[..., None] * np.array(look["haze_sun"])
    ext = np.array([0.72, 1.0, 1.55]) * look["haze_density"]
    through = np.exp(-d[..., None] * ext)
    # The filter before the lens: deep at the top of the sky, warm along the horizon, in the colours of the artwork's hour.
    fall = smooth(0.0, 0.66, (v + 0.5) / h)[..., None]
    colour = colour * (np.array(look["sky_top"]) * (1 - fall) + np.array(look["sky_low"]) * fall)
    if look.get("stars"):
        colour = colour + stars(h, w, look)
    if look.get("moon"):
        colour = moon(colour, rx, rz, look)
    edge = np.degrees(np.arccos(np.clip(toward, -1, 1)))
    if look["disc"]:
        # The light around the sun; its disc comes after the clouds, which hide it as they thicken.
        colour = colour + (0.55 * np.exp(-edge / 1.1) + 0.16 * np.exp(-edge / 4.5))[..., None] * np.array([1.0, 0.72, 0.42])
    clear = colour
    disc = (smooth(0.36, 0.24, edge) * look["disc"])[..., None] * np.array([1.0, 0.80, 0.52])
    clear = clear + disc
    if clouds is not None:
        colour = overcast(colour, clouds, look, forward, time, disc)
    else:
        colour = clear
    share = cover[..., None]
    ground = ground * through + haze * (1 - through) * share          # premultiplied by the coverage, as the render is

    length, wisps = mist_of(rx, rz, n, d, place, look, time)
    opacity = (1 - np.exp(-length * look["mist_density"] * wisps)) * smooth(120, 800, d)
    mist = np.array(look["mist"]) + forward[..., None] * np.array(look["mist_sun"])
    misty = ground * (1 - opacity[..., None]) + mist * opacity[..., None] * share
    full = misty + colour * (1 - share)
    beams = 0.0
    if look["rays"]:
        beams = rays(full, cover > 0.5, look)[..., None] * np.array(look["haze_sun"]) * look["rays"]
    if parts:
        return dict(full=full + beams, ground=ground, clear=clear, mist=mist, beams=beams, share=share, haze=haze, distance=d, lit=lit, all=sun * look["sun_gain"] + sky * look["sky_gain"])
    return full + beams


def mist_of(rx, rz, n, d, place, look, time):
    """How far the view runs under the mist's uneven top, and how torn the mist is there."""
    x, y, alt = place[..., 0], place[..., 1], place[..., 2]
    drift = time * 2.2
    billow = 0.62 * fbm((x - drift) / 560, y / 900, 5, 3) + 0.38 * fbm((x - drift * 1.4) / 150, y / 260, 4, 7)
    top = look["mist_top"] + look["mist_relief"] * (billow - 0.5) * 2
    lid = look["mist_lid"]
    under = np.logaddexp(0, -(alt - top) / lid) * lid
    drop = np.maximum(-alt, 1.0)
    length = d * np.clip(under / (drop + under + 30), 0, 1)
    wisps = 0.30 + 1.4 * fbm((x - drift * 1.7) / 210, y / 340 + alt / 60, 5, 11)
    return length, wisps


def rays(colour, land, look):
    """Shafts: the brightness of the open sky, drawn out from the sun's place in the picture."""
    from scipy.ndimage import map_coordinates
    h, w = land.shape
    e, b = np.radians(look["elevation"]), np.radians(look["bearing"])
    sx = (0.5 + np.tan(b) * 1.728 / (16 / 9)) * w
    sy = (0.70 - np.tan(e) / np.cos(b) * 1.728) * h
    q = 4
    small = np.where(land, 0, np.clip(colour.mean(-1), 0, 1.2))[::q, ::q].astype(np.float32)
    small = gaussian_filter(small, 1.5)
    v, u = np.mgrid[0:small.shape[0], 0:small.shape[1]].astype(np.float32)
    out = np.zeros_like(small)
    n = 48
    for k in range(n):
        t = k / n * 0.85
        out += (1 - k / n) ** 1.4 * map_coordinates(small, [v + (sy / q - v) * t, u + (sx / q - u) * t], order=1, mode="constant")
    out = gaussian_filter(out / n, 1.2)
    return np.clip(zoom(out, (h / out.shape[0], w / out.shape[1]), order=1), 0, 2)


def stars(h, w, look, seed=7):
    """A night sky: magnitudes as the real sky counts them (two and a half times more for each step), their colours, a band of milk."""
    rng = np.random.default_rng(seed)
    out = np.zeros((h, w, 3), np.float32)
    n = 4200
    x, y = rng.random(n), rng.random(n) * 0.72
    along = (x - 0.15) * 0.52 - (y - 0.02) * 0.85          # the band crosses from the top left down to the right
    keep = rng.random(n) < 0.34 + 0.66 * np.exp(-(along / 0.16) ** 2)
    x, y = x[keep], y[keep]
    flux = 10 ** (-0.4 * (6.3 - np.minimum(6.3, rng.exponential(0.82, len(x)))))
    flux = 0.016 * flux / flux.min()
    warm = rng.normal(0.0, 0.5, len(x))
    tint = np.stack([1 + 0.22 * warm, np.ones(len(x)), 1 - 0.28 * warm], 1)
    low = np.exp(-np.maximum(0, y - 0.25) * 3.4)           # the air takes them near the horizon
    px, py = x * w, y * h
    radius = 0.62 * max(1.0, w / 1920)
    for i in range(len(x)):
        a, b = int(px[i]), int(py[i])
        r = int(3 * radius) + 1
        ys, xs = np.mgrid[max(0, b - r):min(h, b + r + 1), max(0, a - r):min(w, a + r + 1)]
        g = np.exp(-((xs - px[i]) ** 2 + (ys - py[i]) ** 2) / (2 * radius * radius))
        out[ys, xs] += (g[..., None] * tint[i] * flux[i] * low[i]).astype(np.float32)
    v, u = np.mgrid[0:h, 0:w].astype(np.float32)
    u, v = u / w, v / h
    band = (u - 0.15) * 0.52 - (v - 0.02) * 0.85
    dust = fbm(u * 9, v * 9, 6, 31)
    lanes = smooth(0.42, 0.62, fbm(u * 14 + 3, v * 14, 6, 47)) * np.exp(-(band / 0.06) ** 2)
    milk = np.exp(-(band / 0.13) ** 2) * (0.35 + 1.1 * dust) * (1 - 0.72 * lanes) * np.exp(-np.maximum(0, v - 0.2) * 3.2)
    return out * 0.5 + milk[..., None] * np.array([0.0125, 0.0135, 0.0165])


def moon(colour, rx, rz, look):
    e, b = np.radians(look["elevation"]), np.radians(look["bearing"])
    mx, mz = np.tan(b), np.tan(e) / np.cos(b)
    r = np.radians(0.34)
    x, y = (rx - mx) / r, (rz - mz) / r
    d = np.sqrt(x * x + y * y)
    seas = smooth(0.44, 0.62, fbm(x * 1.3 + 20, y * 1.3 + 7, 5, 71))
    rough = 0.90 + 0.22 * (fbm(x * 5 + 40, y * 5 + 3, 4, 83) - 0.5)
    face = (1 - 0.42 * seas) * rough * (0.86 + 0.14 * np.sqrt(np.clip(1 - d * d, 0, 1)))
    inside = smooth(1.03, 0.97, d)
    glow = 0.030 * np.exp(-np.maximum(d - 1, 0) / 5.0) + 0.012 * np.exp(-np.maximum(d - 1, 0) / 22.0)
    return colour * (1 - inside[..., None]) + (inside * face * 0.95)[..., None] * np.array([1.0, 0.97, 0.90]) + glow[..., None] * np.array([0.75, 0.88, 1.0])


def even_out(colour, amount):
    """The gain that holds the sky back and opens the land, as a graduated filter does: a guided filter on the light's logarithm,
    so no halo."""
    from scipy.ndimage import uniform_filter
    h, w, _ = colour.shape
    light = np.log(np.maximum((colour * [0.2126, 0.7152, 0.0722]).sum(-1), 1e-5)).astype(np.float32)
    q = max(1, h // 270)
    small = light[::q, ::q]
    r = small.shape[0] // 5
    mean = uniform_filter(small, r)
    var = uniform_filter(small * small, r) - mean * mean
    a = var / (var + 0.35)
    b = mean - a * mean
    grow = lambda m: zoom(uniform_filter(m, r), (h / m.shape[0], w / m.shape[1]), order=1)
    base = grow(a) * light + grow(b)
    middle = np.log(0.20)
    return np.exp(-amount * (base - middle))


def response(full, look):
    """What the lens and the film do to this picture: (gain of every pixel, veil of light added to it)."""
    h, w, _ = full.shape
    v, u = np.mgrid[0:h, 0:w]
    r2 = ((u / w - 0.5) ** 2 * 3.16 + (v / h - 0.5) ** 2)
    gain = even_out(full, look["even"])[..., None] * look["exposure"] * np.array(look["balance"])
    s = w / 1920
    bright = np.minimum(full * gain, 6.0)[::4, ::4]
    veil = np.stack([gaussian_filter(bright[..., i], 60 * s) * 0.045 + gaussian_filter(bright[..., i], 9 * s) * 0.055 for i in range(3)], -1)
    edge = (1 - 0.22 * r2)[..., None]
    return gain * 0.90 * edge, resize(veil, h, w) * edge


def expose(colour, gain, veil, look):
    y = film(np.maximum(colour * gain + veil, 0))
    lum = (y * [0.2126, 0.7152, 0.0722]).sum(-1, keepdims=True)
    return np.clip(encode(np.clip(lum + (y - lum) * look["saturation"], 0, 1)), 0, 1)


def finish(full, look, grain=0.006, seed=1):
    h, w, _ = full.shape
    out = expose(full, *response(full, look), look)
    noise = np.random.default_rng(seed).normal(0, 1, (h, w, 1)).astype(np.float32)
    noise = 0.6 * noise + 0.4 * gaussian_filter(noise, (0.7, 0.7, 0))
    return np.clip(out + noise * grain * (1 - 0.6 * out.mean(-1, keepdims=True)), 0, 1)


def save(out, path):
    dither = np.random.default_rng(9).random(out.shape) - 0.5
    Image.fromarray(np.clip(out * 255 + 0.5 + dither, 0, 255).astype(np.uint8)).save(path)


if __name__ == "__main__":
    a = argparse.ArgumentParser()
    a.add_argument("exr")
    a.add_argument("out")
    a.add_argument("--phase", default="day")
    a.add_argument("--set", default="light")
    a.add_argument("--clouds")
    a.add_argument("--part", help="left,top,right,bottom: the part of the picture the render holds")
    a.add_argument("--time", type=float, default=0)
    args = a.parse_args()
    look = look_for(args.phase, args.set)
    save(finish(develop(args.exr, look, args.time, np.load(args.clouds)["plate"] if args.clouds else None), look), args.out)
