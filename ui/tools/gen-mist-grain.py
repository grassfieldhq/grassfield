#!/usr/bin/env python3
"""The grain tile of Highland Mist (cahier des charges § 5.2, docs/design-system.md section 4): fractal noise, frequency 0.9,
2 octaves, one tile of `mist.grainTile` (140) pixels that repeats without a seam. Written as an 8-bit grey PNG; the shader
(ui/Grassfield/Ui/shaders/grain.frag) mixes the grain colour at `mist.grainStrength*` by its value, fixed to the screen.

  python3 ui/tools/gen-mist-grain.py           write ui/Grassfield/Ui/textures/mist-grain.png
  python3 ui/tools/gen-mist-grain.py --check   exit 1 if the committed file is not what this script writes

Stdlib only, deterministic (a fixed seed): the committed PNG is what the script gives on any machine.
"""
import json
import math
import pathlib
import random
import struct
import sys
import zlib

ROOT = pathlib.Path(__file__).resolve().parents[2]
TOKENS = ROOT / "ui" / "tokens" / "tokens.json"
OUT = ROOT / "ui" / "Grassfield" / "Ui" / "textures" / "mist-grain.png"
SEED = 2026_12_01


def lattice(period, rng):
    """A periodic grid of random values in [-1, 1], `period` cells on each side."""
    return [rng.uniform(-1, 1) for _ in range(period * period)]


def value_noise(x, y, period, values):
    """Value noise at (x, y) in cell units, periodic in `period` cells: the lattice values blended with a quintic fade. Unlike
    gradient noise it is not zero on the lattice, so a lattice of about one cell per pixel draws no grid."""
    x0, y0 = math.floor(x), math.floor(y)
    fade = lambda t: t * t * t * (t * (t * 6 - 15) + 10)
    u, v = fade(x - x0), fade(y - y0)
    at = lambda ix, iy: values[(iy % period) * period + (ix % period)]
    top = at(x0, y0) * (1 - u) + at(x0 + 1, y0) * u
    bottom = at(x0, y0 + 1) * (1 - u) + at(x0 + 1, y0 + 1) * u
    return top * (1 - v) + bottom * v


def tile(size, frequency, octaves):
    """size x size values in 0..255: fractal noise (feTurbulence's fractalNoise type), the sum of `octaves` octaves, each with
    twice the cells and half the weight of the one before, sampled at the pixel centres and normalised to the full range. The
    number of cells of an octave is a whole number, so the tile repeats."""
    rng = random.Random(SEED)
    layers = []
    for o in range(octaves):
        cells = max(1, round(size * frequency * (2 ** o)))
        layers.append((cells, lattice(cells, rng), 0.5 ** o, rng.random(), rng.random()))
    raw = []
    for y in range(size):
        for x in range(size):
            v = 0.0
            for cells, values, weight, ox, oy in layers:
                v += weight * value_noise((x + 0.5) * cells / size + ox, (y + 0.5) * cells / size + oy, cells, values)
            raw.append(v)
    lo, hi = min(raw), max(raw)
    return [round(255 * (v - lo) / (hi - lo)) for v in raw]


def png(size, values):
    rows = b"".join(b"\x00" + bytes(values[y * size:(y + 1) * size]) for y in range(size))

    def chunk(kind, data):
        body = kind + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)

    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 0, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(rows, 9)) + chunk(b"IEND", b""))


def build():
    mist = json.loads(TOKENS.read_text(encoding="utf-8"))["mist"]
    size, frequency, octaves = mist["grainTile"]["value"], mist["grainFrequency"]["value"], mist["grainOctaves"]["value"]
    values = tile(size, frequency, octaves)
    # The tile repeats: its first and last columns and rows are neighbours, as close as any two neighbours inside it.
    inner = sum(abs(values[y * size + x] - values[y * size + x + 1]) for y in range(size) for x in range(size - 1)) / (size * (size - 1))
    seam = sum(abs(values[y * size + size - 1] - values[y * size]) for y in range(size)) / size
    assert seam < 2.5 * inner, "the tile has a seam (%.1f against %.1f inside)" % (seam, inner)
    return png(size, values)


def pixels(data):
    """A PNG's header and its decompressed image data: what it shows, whatever zlib build compressed it (zlib and zlib-ng
    write different deflate streams for the same rows)."""
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        return None
    at, header, idat = 8, b"", b""
    while at + 8 <= len(data):
        length = struct.unpack(">I", data[at:at + 4])[0]
        kind, body = data[at + 4:at + 8], data[at + 8:at + 8 + length]
        if kind == b"IHDR":
            header = body
        elif kind == b"IDAT":
            idat += body
        at += 12 + length
    try:
        return header, zlib.decompress(idat)
    except zlib.error:
        return None


def main(argv):
    data = build()
    if argv[:1] == ["--check"]:
        if not OUT.exists() or pixels(OUT.read_bytes()) != pixels(data):
            print("gen-mist-grain: %s is stale (run python3 ui/tools/gen-mist-grain.py)" % OUT.relative_to(ROOT))
            return 1
        print("gen-mist-grain: up to date")
        return 0
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_bytes(data)
    print("gen-mist-grain: wrote %s (%d bytes)" % (OUT.relative_to(ROOT), len(data)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
