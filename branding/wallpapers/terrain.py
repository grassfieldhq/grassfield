"""The land of the Grassfield hills: a height field carved by water, whose crests follow the artwork's four hill lines.

The composition is the artwork's own (ui/Grassfield/Ui/Artwork.js: HILL_X, HILL_KNOTS, HILLS); the relief between the crests comes
from a stream-power erosion with hillslope creep, so gullies, spurs and valley floors join up as they do on real land.

Units are metres. The camera stands at the origin and looks along +y; z = 0 is the eye.
"""
import numpy as np
from numba import njit
from scipy.interpolate import CubicSpline
from scipy.ndimage import gaussian_filter, map_coordinates

# The camera: focal length in picture heights, and where the horizon crosses the picture (fraction of the height from the top).
FOCAL = 1.728
HORIZON = 0.70
ASPECT = 16 / 9

HILL_X = [0, 0.14, 0.36, 0.6, 0.84, 1]
HILL_KNOTS = [[0, 0.72, 0.25, 1.08, -0.15, -0.76], [0.96, 1.08, -0.11, 0.51, -0.21, -0.83],
              [0.52, 0.89, -0.42, 0.07, 0.1, 0.31], [-0.76, 0.4, -0.2, 0.46, 0.33, 0.99]]
HILLS = [(0.62, 0.10), (0.72, 0.09), (0.82, 0.08), (0.92, 0.06)]
# How far each crest stands from the eye, and how broad its hill is along the view.
CREST_AT = [4600.0, 1500.0, 380.0]
CREST_WIDTH = [1500.0, 520.0, 170.0]

CELL = 6.0
NX, NY = 2400, 2200          # 14.4 km wide, 13.2 km deep
X0, Y0 = -NX * CELL / 2, -300.0
# The water works on a coarse grid first (the valleys), then on finer ones (the gullies): (cell, steps).
LEVELS = [(24.0, 60), (12.0, 22), (6.0, 7)]


def hill_line(i, u):
    """The height on the picture (fraction from the top) of hill i at the fraction u of the width."""
    base, amp = HILLS[i]
    spline = CubicSpline(HILL_X, [base - amp * k for k in HILL_KNOTS[i]], bc_type="natural")
    # Past the edges the line eases to a level instead of running away.
    m = 0.62
    return spline(0.5 + m * np.tanh((u - 0.5) / m))


def crest_height(i, x, d):
    u = 0.5 + x / np.maximum(d, 1.0) * FOCAL / ASPECT
    return d * (HORIZON - hill_line(i, u)) / FOCAL


def noise2(shape, cell, wavelength, seed, octaves=5, gain=0.5):
    """Fractal noise of unit variance, a function of the place alone: every grid of `cell` metres sees the same land."""
    out = np.zeros(shape, np.float32)
    amp, total = 1.0, 0.0
    for k in range(octaves):
        if wavelength < cell * 2:
            break
        n = [int(s * cell / wavelength) + 5 for s in (NY * CELL / cell, NX * CELL / cell)]
        lattice = np.random.default_rng([seed, k]).standard_normal(n).astype(np.float32)
        yy = np.arange(shape[0], dtype=np.float32) * cell / wavelength + 1
        xx = np.arange(shape[1], dtype=np.float32) * cell / wavelength + 1
        gy, gx = np.meshgrid(yy, xx, indexing="ij")
        out += amp * map_coordinates(lattice, [gy, gx], order=2, mode="nearest").astype(np.float32)
        total += amp * amp
        amp *= gain
        wavelength *= 0.5
    return out / np.sqrt(max(total, 1e-9))


def macro(cell, seed):
    ny, nx = int(NY * CELL / cell), int(NX * CELL / cell)
    x = X0 + np.arange(nx) * cell
    y = Y0 + np.arange(ny) * cell
    gy, gx = np.meshgrid(y, x, indexing="ij")
    shape = (ny, nx)
    # The valley floors fall away from the eye, then hold.
    floor = -95 - 165 * (1 - np.exp(-np.maximum(gy, 0) / 900.0))
    h = floor.copy()
    for i in range(3):
        meander = noise2(shape, cell, CREST_AT[i] * 0.55, seed + 10 + i, 3) * CREST_WIDTH[i] * 0.34
        d = gy - CREST_AT[i] - meander
        top = crest_height(i, gx, np.maximum(CREST_AT[i] + meander, CREST_AT[i] * 0.6))
        side = np.where(d > 0, 1.25, 1.0) * CREST_WIDTH[i]
        bump = floor + (top - floor) * np.exp(-np.abs(d / side) ** 1.7)
        k = (22.0, 14.0, 7.0)[i]
        h = k * np.logaddexp(h / k, bump / k)
    # A last range, far behind, that only shows through the haze between the far hill's summits.
    far = 9800 + noise2(shape, cell, 5000, seed + 20, 2) * 500
    peak = 560 + 230 * noise2(shape, cell, 3200, seed + 21, 4)
    bump = floor + (peak - floor) * np.exp(-np.abs((gy - far) / 1700) ** 1.8)
    h = 24 * np.logaddexp(h / 24, bump / 24)
    return h.astype(np.float64), gx, gy


@njit(cache=True)
def _order(receiver, n):
    count = np.zeros(n + 1, np.int64)
    for i in range(n):
        count[receiver[i] + 1] += 1
    start = np.cumsum(count)
    fill = start[:-1].copy()
    donors = np.empty(n, np.int64)
    for i in range(n):
        donors[fill[receiver[i]]] = i
        fill[receiver[i]] += 1
    order = np.empty(n, np.int64)
    k = 0
    stack = np.empty(n, np.int64)
    for i in range(n):
        if receiver[i] != i:
            continue
        sp = 0
        stack[sp] = i
        sp += 1
        while sp > 0:
            sp -= 1
            c = stack[sp]
            order[k] = c
            k += 1
            for j in range(start[c], start[c + 1]):
                if donors[j] != c:
                    stack[sp] = donors[j]
                    sp += 1
    return order


@njit(cache=True)
def _erode(h, erodibility, cell, dt, m):
    ny, nx = h.shape
    n = ny * nx
    z = h.ravel()
    rec = np.arange(n)
    dist = np.ones(n)
    for j in range(1, ny - 1):
        for i in range(1, nx - 1):
            c = j * nx + i
            best = 0.0
            for dj in range(-1, 2):
                for di in range(-1, 2):
                    if dj == 0 and di == 0:
                        continue
                    d = cell * (1.4142135 if dj and di else 1.0)
                    o = (j + dj) * nx + i + di
                    # A little chance in the choice of the way down (Rho8): the streams do not follow the grid's axes.
                    s = (z[c] - z[o]) / d * (0.25 + np.random.random())
                    if s > best:
                        best = s
                        rec[c] = o
                        dist[c] = d
    order = _order(rec, n)
    area = np.full(n, cell * cell)
    for k in range(n - 1, -1, -1):
        c = order[k]
        if rec[c] != c:
            area[rec[c]] += area[c]
    kk = erodibility.ravel()
    for k in range(n):
        c = order[k]
        r = rec[c]
        if r != c:
            f = kk[c] * dt * area[c] ** m / dist[c]
            z[c] = (z[c] + f * z[r]) / (1 + f)
    return area.reshape(ny, nx)


@njit(cache=True)
def _fill_pits(h, rounds):
    """Raise closed hollows a little each round so that water finds a way out."""
    ny, nx = h.shape
    for _ in range(rounds):
        found = 0
        for j in range(1, ny - 1):
            for i in range(1, nx - 1):
                low = min(h[j - 1, i], h[j + 1, i], h[j, i - 1], h[j, i + 1], h[j - 1, i - 1], h[j - 1, i + 1], h[j + 1, i - 1], h[j + 1, i + 1])
                if h[j, i] <= low:
                    h[j, i] = low + 0.02
                    found += 1
        if found == 0:
            break


def build(seed=5, levels=LEVELS):
    """(height, drained area) on the regular grid, from coarse to fine."""
    h = None
    for n, (cell, steps) in enumerate(levels):
        start, _, gy = macro(cell, seed)
        shape = start.shape
        far = np.clip((gy - 60) / 1300, 0.03, 1.0)
        rough = noise2(shape, cell, 1500, seed + 1, 8, 0.52)
        # Ridged relief: spurs run down from the crests.
        spur = 1 - 2 * np.abs(noise2(shape, cell, 1900, seed + 2, 4, 0.5))
        target = start + far * (52 * rough + 78 * spur)
        if h is None:
            h = target.copy()
        else:
            zoom = [np.arange(s) * cell / levels[n - 1][0] for s in shape]
            up = map_coordinates(h, np.meshgrid(*zoom, indexing="ij"), order=3, mode="nearest")
            h = up + far * 1.6 * noise2(shape, cell, cell * 8, seed + 30 + n, 3)
        hard = np.exp(0.5 * noise2(shape, cell, 800, seed + 3, 4))
        rate = 0.021 * hard * (0.15 + 0.85 * far)
        keep = gaussian_filter(target, 160 / cell)
        for _ in range(steps):
            _fill_pits(h, 8)
            area = _erode(h, rate, cell, 1.0, 0.42)
            # Creep rounds the crests: these are grassed highlands, not alps.
            h = h + 0.40 * (gaussian_filter(h, 1.0) - h)
            # The crests stay where the composition wants them: lifted back as the water takes them down.
            h += 0.06 * (keep - gaussian_filter(h, 160 / cell))
    return h.astype(np.float32), area.astype(np.float32)


def sampler(grid, order=1):
    def at(x, y):
        return map_coordinates(grid, [(np.asarray(y) - Y0) / CELL, (np.asarray(x) - X0) / CELL], order=order, mode="nearest")
    return at


if __name__ == "__main__":
    import sys
    import time
    t = time.time()
    h, area = build(levels=LEVELS[:int(sys.argv[2])] if len(sys.argv) > 2 else LEVELS)
    CELL = NX * CELL / h.shape[1]
    np.savez_compressed(sys.argv[1], h=h, area=area)
    gy, gx = np.gradient(h, CELL)
    sun = np.array([0.6, 0.35, 0.55]) / np.linalg.norm([0.6, 0.35, 0.55])
    shade = np.clip((-gx * sun[0] - gy * sun[1] + sun[2]) / np.sqrt(1 + gx**2 + gy**2), 0, 1)
    from PIL import Image
    Image.fromarray((np.flipud(shade)[:: max(1, h.shape[0] // 1100), :: max(1, h.shape[0] // 1100)] * 255).astype(np.uint8)).save(sys.argv[1].replace(".npz", ".png"))
    print("terrain", h.min(), h.max(), round(time.time() - t, 1), "s")
