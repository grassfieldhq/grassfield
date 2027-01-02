"""Fair-weather cumulus and a veil of cirrus, marched ray by ray through a field of noise.

    python clouds.py OUT.npz --phase day --width 1600 [--time SECONDS]

A plate SPAN times wider than the picture, so that it can drift across the sky. Writes, for every pixel, the sun's share and the sky's
share of the light the clouds send (premultiplied), what they let through, and how far they stand.
"""
import argparse
import math

import numpy as np
from numba import njit, prange

import terrain
from scene_light import SUNS

SPAN = 1.5
BASE, TOP = 1450.0, 3300.0        # metres above the eye
EARTH = 6.371e6


def worley(n, cells, rng):
    """Distance to the nearest of cells^3 scattered points, on a tile."""
    from scipy.spatial import cKDTree
    i = np.stack(np.meshgrid(*[np.arange(cells)] * 3, indexing="ij"), -1).reshape(-1, 3)
    p = (i + rng.random(i.shape)) / cells
    g = np.stack(np.meshgrid(*[(np.arange(n) + 0.5) / n] * 3, indexing="ij"), -1).reshape(-1, 3)
    d, _ = cKDTree(p % 1.0, boxsize=1.0).query(g, workers=-1)
    return np.clip(1 - d.reshape(n, n, n) * cells / 1.05, 0, 1).astype(np.float32)


def perlin(n, cells, rng):
    g = rng.normal(size=(cells, cells, cells, 3)).astype(np.float32)
    g /= np.linalg.norm(g, axis=-1, keepdims=True)
    t = np.arange(n) / n * cells
    i, f = t.astype(int), (t - t.astype(int)).astype(np.float32)
    s = f * f * f * (f * (f * 6 - 15) + 10)
    out = np.zeros((n, n, n), np.float32)
    for a in (0, 1):
        for b in (0, 1):
            for c in (0, 1):
                v = g[((i + a) % cells)[:, None, None], ((i + b) % cells)[None, :, None], ((i + c) % cells)[None, None, :]]
                dot = v[..., 0] * (f - a)[:, None, None] + v[..., 1] * (f - b)[None, :, None] + v[..., 2] * (f - c)[None, None, :]
                w = (s if a else 1 - s)[:, None, None] * (s if b else 1 - s)[None, :, None] * (s if c else 1 - s)[None, None, :]
                out += w * dot
    return out


def tiles(seed):
    rng = np.random.default_rng(seed)
    n = 128
    p = sum(0.5 ** k * perlin(n, 4 * 2 ** k, rng) for k in range(4))
    p = (p - p.min()) / (p.max() - p.min())
    w = worley(n, 5, rng) * 0.55 + worley(n, 11, rng) * 0.30 + worley(n, 23, rng) * 0.15
    w = (w - w.min()) / (w.max() - w.min())
    shape = np.clip((p - (w - 1) * 1.0) / 2.0, 0, 1)          # billows where Perlin alone is only smoke
    shape = (shape - shape.min()) / (shape.max() - shape.min())
    m = 64
    detail = worley(m, 5, rng) * 0.5 + worley(m, 11, rng) * 0.32 + worley(m, 21, rng) * 0.18
    detail = (detail - detail.min()) / (detail.max() - detail.min())
    q = sum(0.55 ** k * perlin(m, 4 * 2 ** k, rng) for k in range(3))
    q = (q - q.min()) / (q.max() - q.min())
    return shape.astype(np.float32), detail.astype(np.float32), q.astype(np.float32)


@njit(fastmath=True, inline="always")
def tap(v, x, y, z):
    n = v.shape[0]
    x, y, z = x * n, y * n, z * n
    i, j, k = math.floor(x), math.floor(y), math.floor(z)
    fx, fy, fz = x - i, y - j, z - k
    i, j, k = int(i) % n, int(j) % n, int(k) % n
    a, b, c = (i + 1) % n, (j + 1) % n, (k + 1) % n
    return (((v[i, j, k] * (1 - fz) + v[i, j, c] * fz) * (1 - fy) + (v[i, b, k] * (1 - fz) + v[i, b, c] * fz) * fy) * (1 - fx)
            + ((v[a, j, k] * (1 - fz) + v[a, j, c] * fz) * (1 - fy) + (v[a, b, k] * (1 - fz) + v[a, b, c] * fz) * fy) * fx)


@njit(fastmath=True, inline="always")
def density(x, y, alt, shape, detail, wisp, cover, t, fine):
    h = (alt - BASE) / (TOP - BASE)
    if h <= 0 or h >= 1:
        return 0.0
    x = x - 9.0 * t
    # Where the clouds stand: broad patches, and single heaps in them.
    patch = tap(shape, x / 31000 + 0.37, y / 31000 + 0.11, 0.21) * 0.45 + tap(shape, x / 9300, y / 9300, 0.63) * 0.55
    c = patch * 1.55 - 1.0 + cover
    if c <= 0:
        return 0.0
    c = min(c, 1.0)
    tall = 0.25 + 0.75 * min(1.0, c * 1.7)                    # thin patches stay low, thick ones tower
    k = h / tall
    if k >= 1:
        return 0.0
    profile = min(1.0, h / 0.055) * (1 - k * k) ** 0.75
    s = tap(shape, x / 5200, y / 5200, alt / 5200 + t * 2e-5)
    v = s * profile - (1 - c * 0.92)
    if v <= 0:
        return 0.0
    v = v / (c * 0.92 + 1e-3)
    if fine > 0:
        # Billows high up, torn threads below.
        ax, ay, az = x / 980, y / 980, alt / 980 + t * 1.2e-4
        q = tap(wisp, ax * 0.7, ay * 0.7, az * 0.7) - 0.5
        d = tap(detail, ax + q * 0.20, ay + q * 0.20, az - q * 0.15)
        d2 = tap(detail, x / 271 + q * 0.3, y / 271, alt / 271)
        d3 = tap(detail, x / 97 + d2 * 0.2, y / 97, alt / 97)
        e = d * 0.52 + d2 * 0.32 * fine + d3 * 0.16 * fine
        up = min(1.0, k * 4)
        e = (1 - e) * up + e * (1 - up)
        v = v - e * 0.74 * (1 - v) ** 1.3
    return min(1.0, max(0.0, v) * 5.5)


@njit(fastmath=True, inline="always")
def hg(mu, g):
    return (1 - g * g) / (1 + g * g - 2 * g * mu) ** 1.5 * 0.0795775


@njit(parallel=True, fastmath=True)
def march(w, h, span, aspect, focal, tall, sun, shape, detail, wisp, cover, t, extinction, cirrus):
    out = np.zeros((h, w, 4), np.float32)
    for j in prange(h):
        rz = (tall * (1 - (j + 0.5) / h)) / focal
        for i in range(w):
            rx = ((i + 0.5) / w - 0.5) * aspect * span / focal
            n = math.sqrt(rx * rx + 1 + rz * rz)
            dx, dy, dz = rx / n, 1 / n, rz / n
            b = dz * EARTH
            start = -b + math.sqrt(b * b + 2 * EARTH * BASE)
            stop = min(-b + math.sqrt(b * b + 2 * EARTH * TOP), 75000.0)
            out[j, i, 2] = 1.0
            if start > 70000:
                continue
            mu = dx * sun[0] + dy * sun[1] + dz * sun[2]
            through, lit, sky, reach, weight = 1.0, 0.0, 0.0, 0.0, 0.0
            s = start + ((i * 0.7548776662 + j * 0.5698402909) % 1.0) * max(60.0, start * 0.006)
            empty = 0
            while s < stop and through > 0.006:
                x, y = dx * s, dy * s
                alt = dz * s + s * s * (1 - dz * dz) / (2 * EARTH)
                small = max(14.0, s * 0.0015)
                high = rz * focal / tall                                   # the strip under the menu bar keeps a quiet sky
                c = cover * (1.0 - 0.60 * max(0.0, min(1.0, (high - 0.34) / 0.40)))
                fine = max(0.0, min(1.0, 1.6 - s / 30000))
                v = density(x, y, alt, shape, detail, wisp, c, t, 0.0 if empty > 3 else max(fine, 0.25))
                if v <= 0:
                    empty += 1
                    s += small * (4.0 if empty > 3 else 1.0)
                    continue
                if empty > 3:
                    s -= small * 3.0
                    empty = 0
                    continue
                empty = 0
                # The sun's way in.
                depth, step, r = 0.0, 45.0, 22.0
                for _ in range(7):
                    px, py, pz = x + sun[0] * r, y + sun[1] * r, alt + sun[2] * r
                    depth += density(px, py, pz, shape, detail, wisp, c, t, 0.5 if r < 300 else 0.0) * step
                    step *= 1.75
                    r += step * 0.8
                depth *= extinction
                # Light scattered once, twice, many times: each order goes further in and forgets the way it came (Wrenninge).
                a, e, g, light = 1.0, 1.0, 1.0, 0.0
                for _ in range(5):
                    phase = 0.72 * hg(mu, 0.80 * g) + 0.28 * hg(mu, -0.22 * g)
                    light += a * math.exp(-depth * e) * phase
                    a *= 0.62
                    e *= 0.36
                    g *= 0.52
                hh = min(1.0, max(0.0, (alt - BASE) / 1100))
                ambient = (0.30 + 0.70 * hh) * (0.35 + 0.65 * math.exp(-v * extinction * 260))
                tau = v * extinction * small
                absorb = 1 - math.exp(-tau)
                lit += through * absorb * light * 12.566
                sky += through * absorb * ambient
                reach += through * absorb * s
                weight += through * absorb
                through *= 1 - absorb
                s += small
            out[j, i, 0], out[j, i, 1], out[j, i, 2] = lit, sky, through
            out[j, i, 3] = reach / weight if weight > 0 else 0.0
            # Ice, far above: threads combed by the wind.
            far = -b + math.sqrt(b * b + 2 * EARTH * 9000.0)
            if cirrus > 0 and far < 260000:
                x, y = dx * far - 14 * t, dy * far
                bend = tap(wisp, x / 61000, y / 61000, 0.35) - 0.5
                along, across = (x * 0.86 + y * 0.5) / 1000 + bend * 26, (-x * 0.5 + y * 0.86) / 1000 + bend * 9
                f = tap(wisp, along / 70, across / 21, 0.1) * 0.5 + tap(wisp, along / 31, across / 7.3, 0.5) * 0.3 + tap(wisp, along / 15, across / 2.6, 0.8) * 0.2
                m = tap(wisp, x / 83000, y / 83000, 0.77)
                thin = max(0.0, f * 0.75 + m * 0.55 - 0.66) * 1.9 * cirrus
                a = 1 - math.exp(-thin * min(3.0, 1 / max(0.12, dz)) * 0.55)
                glow = 0.35 + 2.1 * hg(mu, 0.55) * 4
                out[j, i, 0] = lit + through * a * glow
                out[j, i, 1] = sky + through * a * 0.55
                if weight == 0:
                    out[j, i, 3] = min(far, 60000.0)
                out[j, i, 2] = through * (1 - a)
    return out


def direction(elevation, bearing):
    e, b = math.radians(elevation), math.radians(bearing)
    return np.array([math.sin(b) * math.cos(e), math.cos(b) * math.cos(e), math.sin(e)])


def plate(phase, width, time=0.0, seed=3, cover=0.60, extinction=0.050, span=SPAN, cirrus=1.0):
    tall = terrain.HORIZON
    height = round(width / span / terrain.ASPECT * tall)
    shape, detail, wisp = tiles(seed)
    sun = direction(SUNS[phase]["elevation"], SUNS[phase]["bearing"])
    return march(width, height, span, terrain.ASPECT, terrain.FOCAL, tall, sun, shape, detail, wisp, cover, time, extinction, cirrus)


if __name__ == "__main__":
    a = argparse.ArgumentParser()
    a.add_argument("out")
    a.add_argument("--phase", default="day", help="one or several, with commas; {phase} stands for it in OUT")
    a.add_argument("--width", type=int, default=1600)
    a.add_argument("--time", type=float, default=0.0)
    a.add_argument("--seed", type=int, default=3)
    a.add_argument("--cover", type=float, default=0.60)
    args = a.parse_args()
    for p in args.phase.split(","):
        np.savez(args.out.replace("{phase}", p), plate=plate(p, args.width, args.time, args.seed, args.cover))
