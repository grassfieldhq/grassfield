#!/usr/bin/env bash
# Build test for branding/cursors (ADR-0014): every required name exists in the hyprcursor and the XCursor theme,
# hotspots lie inside the images, aliases resolve, the custom path honours the colours and sizes. Since the UI audit of
# 2026-12-10 (section 10.3): the sizes, frames and colours come from the tokens (tokens.sh), every shape has the one rim, nothing
# is clipped by the 32 grid, the busy pair is the horizon arc, and each build also writes the still twin for Reduce Motion.
# Builds only under a temporary directory; never touches ~/.local/share/icons or ~/.icons.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/cursors.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fail=0
check() { if "$@"; then echo "PASS: $desc"; else echo "FAIL: $desc"; fail=1; fi; }

for tool in hyprcursor-util rsvg-convert python3; do
  command -v "$tool" >/dev/null || { echo "SKIP: cursors build test ($tool not installed)"; exit 0; }
done

# CSS names required by the brief plus the legacy aliases (names only; see branding/cursors/cursors.tsv).
required="default pointer text vertical-text wait progress help crosshair cell copy alias context-menu grab grabbing
no-drop not-allowed all-scroll col-resize row-resize n-resize ne-resize e-resize se-resize s-resize sw-resize w-resize
nw-resize ew-resize ns-resize nesw-resize nwse-resize zoom-in zoom-out
left_ptr arrow hand1 hand2 xterm watch left_ptr_watch fleur sb_h_double_arrow sb_v_double_arrow crossed_circle question_arrow
up_arrow center_ptr right_ptr pencil color-picker draft_large draft_small target dotbox circle pirate clock sb_up_arrow
sb_down_arrow sb_left_arrow sb_right_arrow"
# shellcheck source=branding/cursors/tokens.sh
. "$root/branding/cursors/tokens.sh"

# Every name Hyprland itself can ask for (CursorShapes.hpp of the installed headers; "invalid" is not a shape) plus
# the names toolkits and X11 clients use that Hyprland falls back to.
shapes_h=/usr/include/hyprland/src/helpers/CursorShapes.hpp
if [[ -f $shapes_h ]]; then
  required+=" $(grep -o '"[A-Za-z_-]*"' "$shapes_h" | tr -d '"' | grep -vx invalid | tr '\n' ' ')"
else
  echo "NOTE: $shapes_h not found: Hyprland's own shape list not checked"
fi
required+=" all-resize X_cursor move size_all"

# Default theme into a throwaway icons dir, custom theme under a temporary XDG_DATA_HOME.
export XDG_DATA_HOME=$tmp/xdg
mkdir -p "$XDG_DATA_HOME/icons"
"$root/branding/cursors/build.sh" --out "$tmp/icons" >/dev/null
"$root/branding/cursors/build.sh" --out "$XDG_DATA_HOME/icons" --name grassfield-cursors-custom \
  --fill '#ff0000' --outline '#00ff00' --sizes '32 48' >/dev/null
theme=$tmp/icons/grassfield-cursors
custom=$XDG_DATA_HOME/icons/grassfield-cursors-custom
still=$tmp/icons/grassfield-cursors-still

desc="the sources: every shape's outline is the one rim ({{RIM}}), no colour is written in a source, every arrow is {{ARROW}} or {{ARROW_BADGE}}"
check python3 -I - "$root/branding/cursors/src" <<'PY'
import os, re, sys
src = sys.argv[1]
bad = []
for f in sorted(os.listdir(src)):
    t = open(os.path.join(src, f)).read()
    for use in re.findall(r"<use [^>]*stroke=\"\{\{OUTLINE\}\}\"[^>]*>", t):
        if 'stroke-width="{{RIM}}"' not in use:
            bad.append(f + ": an outline that is not the rim: " + use)
    if re.search(r"#[0-9A-Fa-f]{3,8}\b", t):
        bad.append(f + ": a colour written in the source")
    if re.search(r"M5 3 L", t):
        bad.append(f + ": an arrow drawn again instead of {{ARROW}} / {{ARROW_BADGE}}")
    if "{{RIM}}" not in t:
        bad.append(f + ": no rim")
if bad:
    print("\n".join("  " + b for b in bad))
sys.exit(1 if bad else 0)
PY

desc="theme layout (index.theme, manifest.hl, hyprcursors/, cursors/)"
check test -f "$theme/index.theme" -a -f "$theme/manifest.hl" -a -d "$theme/hyprcursors" -a -d "$theme/cursors"

missing=""
for n in $required; do [[ -e $theme/cursors/$n ]] || missing+=" xcursor:$n"; done
desc="all required names resolve in the XCursor theme (missing:${missing:- none})"
check test -z "$missing"

desc="hyprcursor theme: every required name is a cursor or an override in an .hlc archive"
check python3 -I - "$theme" $required <<'PY'
import re, sys, zipfile, os
theme, required = sys.argv[1], set(sys.argv[2:])
names = set()
for f in os.listdir(os.path.join(theme, "hyprcursors")):
    z = zipfile.ZipFile(os.path.join(theme, "hyprcursors", f))
    meta = z.read("meta.hl").decode()
    names.add(f[:-4])
    names.update(re.findall(r"^define_override\s*=\s*(\S+)", meta, re.M))
    for svg in re.findall(r"^define_size\s*=\s*\d+,\s*(\S+?)\s*(?:,|$)", meta, re.M):
        if svg not in z.namelist():
            sys.exit(f.replace(".hlc", "") + ": " + svg + " missing in archive")
    for key in ("hotspot_x", "hotspot_y"):
        m = re.search(key + r"\s*=\s*([0-9.]+)", meta)
        if not m or not 0.0 <= float(m.group(1)) < 1.0:
            sys.exit(f + ": " + key + " outside 0..1")
missing = sorted(required - names)
sys.exit("missing: " + " ".join(missing) if missing else 0)
PY

desc="hotspots inside the images, sizes, animation frames, colours, aliases (python)"
check python3 -I - "$theme" "$custom" "$root/branding/cursors/cursors.tsv" "$cursor_sizes" "$cursor_busy_frames" "$cursor_busy_turn_ms" <<'PY'
import os, re, struct, sys
theme, custom, table = sys.argv[1:4]
want_sizes = sorted(int(v) for v in sys.argv[4].split())
busy_frames, turn_ms = int(sys.argv[5]), int(sys.argv[6])
ok = True
def bad(msg):
    global ok
    ok = False
    print("  " + msg)

def read(path):
    d = open(path, "rb").read()
    magic, hdr, ver, n = struct.unpack("<4s3I", d[:16])
    if magic != b"Xcur":
        raise SystemExit(path + ": bad magic")
    imgs = []
    for i in range(n):
        typ, sub, pos = struct.unpack("<3I", d[16 + 12 * i:28 + 12 * i])
        _, t2, nominal, _, w, h, xh, yh, delay = struct.unpack("<9I", d[pos:pos + 36])
        px = d[pos + 36:pos + 36 + w * h * 4]
        imgs.append((nominal, w, h, xh, yh, delay, px))
    return imgs

rows = [l.split() for l in open(table) if l.strip() and not l.startswith("#")]
for source, hx, hy, frames, names in rows:
    names = names.split(",")
    frames = busy_frames if frames == "busy" else int(frames)
    imgs = read(os.path.join(theme, "cursors", names[0]))
    sizes = sorted({i[0] for i in imgs})
    if sizes != want_sizes:
        bad(f"{names[0]}: sizes {sizes}, the tokens say {want_sizes}")
    if len(imgs) != frames * len(want_sizes):
        bad(f"{names[0]}: {len(imgs)} images, expected {frames * len(want_sizes)}")
    for nominal, w, h, xh, yh, delay, px in imgs:
        if (w, h) != (nominal, nominal) or not (0 <= xh < w and 0 <= yh < h):
            bad(f"{names[0]}: hotspot ({xh},{yh}) outside {w}x{h}")
        if frames > 1 and delay != round(turn_ms / frames):
            bad(f"{names[0]}: animated frame of {delay} ms, one turn of the busy arc is {turn_ms} ms over {frames} frames")
        if not any(px[3::4]):
            bad(f"{names[0]}: empty image")
        # Nothing drawn on the outermost pixels at the largest size: no shape (a badge, its rim) is clipped by the grid.
        if nominal == max(want_sizes):
            edge = [px[(y * w + x) * 4 + 3] for y in range(h) for x in (0, w - 1)] + [px[(y * w + x) * 4 + 3] for y in (0, h - 1) for x in range(w)]
            if any(edge):
                bad(f"{names[0]}: drawn up to the edge of the grid at {nominal} px (clipped)")
    for alias in names[1:]:
        p = os.path.join(theme, "cursors", alias)
        if not os.path.islink(p) or not os.path.exists(p) or os.path.realpath(p) != os.path.realpath(os.path.join(theme, "cursors", names[0])):
            bad(f"alias {alias} does not resolve to {names[0]}")

# Custom theme: only the requested sizes, and the requested colours reach the pixels (BGRA premultiplied).
imgs = read(os.path.join(custom, "cursors", "default"))
if sorted({i[0] for i in imgs}) != [32, 48]:
    bad("custom sizes differ from --sizes")
px = imgs[0][6]
pixels = {tuple(px[i:i + 4]) for i in range(0, len(px), 4)}
if not any(r > 200 and g < 40 and b < 40 and a == 255 for b, g, r, a in pixels):
    bad("custom fill #ff0000 not found")
if not any(g > 200 and r < 40 and b < 40 and a == 255 for b, g, r, a in pixels):
    bad("custom outline #00ff00 not found")
if not os.path.isfile(os.path.join(custom, "manifest.hl")) or "grassfield-cursors-custom" not in open(os.path.join(custom, "index.theme")).read():
    bad("custom theme metadata")
sys.exit(0 if ok else 1)
PY

desc="the still twin (Reduce Motion): same names, the busy pair one frame each (the first: the arc at the top), the rest NAME's files, the same stamp"
check python3 -I - "$theme" "$still" "$root/branding/cursors/cursors.tsv" <<'PY'
import filecmp, os, struct, sys
theme, still, table = sys.argv[1:4]
ok = True
def bad(msg):
    global ok
    ok = False
    print("  " + msg)
def images(path):
    d = open(path, "rb").read()
    n = struct.unpack("<I", d[12:16])[0]
    out = []
    for i in range(n):
        pos = struct.unpack("<3I", d[16 + 12 * i:28 + 12 * i])[2]
        _, _, nominal, _, w, h, xh, yh, delay = struct.unpack("<9I", d[pos:pos + 36])
        out.append((nominal, delay, d[pos + 36:pos + 36 + w * h * 4]))
    return out
if sorted(os.listdir(os.path.join(theme, "cursors"))) != sorted(os.listdir(os.path.join(still, "cursors"))):
    bad("the still theme does not have the same names")
if "name = grassfield-cursors-still" not in open(os.path.join(still, "manifest.hl")).read():
    bad("the still theme's manifest does not name it")
if "Name=grassfield-cursors-still" not in open(os.path.join(still, "index.theme")).read():
    bad("the still theme's index.theme does not name it")
if open(os.path.join(still, "colors")).read() != open(os.path.join(theme, "colors")).read():
    bad("the still theme's stamp differs")
for row in (l.split() for l in open(table) if l.strip() and not l.startswith("#")):
    canon = row[4].split(",")[0]
    a, b = os.path.join(theme, "cursors", canon), os.path.join(still, "cursors", canon)
    if row[3] == "busy":
        moving, resting = images(a), images(b)
        sizes = sorted({i[0] for i in moving})
        if [i[0] for i in resting] != sizes or any(i[1] for i in resting):
            bad(canon + ": the still form is not one frame per size without delay")
        first = {}
        for i in moving:
            first.setdefault(i[0], i[2])
        if any(first[n] != px for n, _, px in resting):
            bad(canon + ": the still form is not the first frame")
    elif not filecmp.cmp(a, b, shallow=False):
        bad(canon + ": differs from the moving theme")
sys.exit(0 if ok else 1)
PY

desc="the hyprcursor still twin: the busy pair has one frame, the others keep their archive"
check python3 -I - "$theme" "$still" <<'PY'
import os, re, sys, zipfile
theme, still = sys.argv[1:3]
problems = []
for name in ("wait", "progress"):
    meta = zipfile.ZipFile(os.path.join(still, "hyprcursors", name + ".hlc")).read("meta.hl").decode()
    if len(re.findall(r"^define_size", meta, re.M)) != 1:
        problems.append(name + ": more than one frame in the still theme")
    moving = zipfile.ZipFile(os.path.join(theme, "hyprcursors", name + ".hlc")).read("meta.hl").decode()
    if len(re.findall(r"^define_size", moving, re.M)) < 2:
        problems.append(name + ": the moving theme does not move")
if sorted(os.listdir(os.path.join(theme, "hyprcursors"))) != sorted(os.listdir(os.path.join(still, "hyprcursors"))):
    problems.append("the still theme does not have the same archives")
if problems:
    print("\n".join("  " + p for p in problems))
sys.exit(1 if problems else 0)
PY

desc="build.sh --remove deletes the theme and its still twin"
"$root/branding/cursors/build.sh" --out "$tmp/rm" --name gone --sizes 24 >/dev/null
"$root/branding/cursors/build.sh" --remove --out "$tmp/rm" --name gone
check test -d "$tmp/rm" -a ! -e "$tmp/rm/gone" -a ! -e "$tmp/rm/gone-still"

# libhyprcursor (the library Hyprland uses) against the XCursor files: same hotspot for every name at every size.
desc="hyprcursor and XCursor agree on every hotspot at every size, and hyprcursor lacks no name (probe)"
if command -v gcc >/dev/null && pkg-config --exists cairo hyprcursor 2>/dev/null; then
  probe=$tmp/cursors_probe
  # shellcheck disable=SC2046
  gcc -o "$probe" "$root/tests/shell/cursors_probe.c" $(pkg-config --cflags cairo hyprcursor) -lhyprcursor
  mkdir -p "$tmp/data"
  ln -s "$tmp/icons" "$tmp/data/icons"
  # shellcheck disable=SC2086
  XDG_DATA_DIRS=$tmp/data XDG_DATA_HOME=$tmp/none "$probe" grassfield-cursors "$cursor_sizes" $required > "$tmp/probe.out" || true
  check python3 -I - "$theme" "$tmp/probe.out" <<'PY'
import os, struct, sys
theme, probe = sys.argv[1:3]
ok = True
def xcursor_hotspots(name):
    d = open(os.path.join(theme, "cursors", name), "rb").read()
    n = struct.unpack("<I", d[12:16])[0]
    out = {}
    for i in range(n):
        pos = struct.unpack("<3I", d[16 + 12 * i:28 + 12 * i])[2]
        _, _, nominal, _, w, h, xh, yh, delay = struct.unpack("<9I", d[pos:pos + 36])
        out.setdefault(nominal, (xh, yh))
    return out
seen = 0
for line in open(probe):
    f = line.split()
    seen += 1
    if f[2] == "MISSING":
        print("  hyprcursor: " + f[0] + " " + f[1] + " MISSING"); ok = False; continue
    want = xcursor_hotspots(f[0])[int(f[1])]
    got = (int(f[2]), int(f[3]))
    if want != got:
        print(f"  {f[0]} at {f[1]}: xcursor {want}, hyprcursor {got}"); ok = False
if seen == 0:
    print("  probe produced no output"); ok = False
sys.exit(0 if ok else 1)
PY
else
  echo "SKIP: hotspot agreement (gcc, cairo or hyprcursor development files missing)"
fi

# Argument validation and paths with spaces.
desc="build.sh refuses theme names that are not letters, digits, - and _ (.., ., a/b, a b, empty, a.b)"
bad=0
for n in .. . a/b "a b" "" a.b; do
  "$root/branding/cursors/build.sh" --out "$tmp/names" --name "$n" >/dev/null 2>&1 && bad=1
done
check test "$bad" = 0 -a ! -e "$tmp/names"
desc="build.sh works when --out contains a space"
check bash -c '"$0" --out "$1" --name spaced --sizes 32 >/dev/null' "$root/branding/cursors/build.sh" "$tmp/out with space"
desc="the build in a directory with a space is complete (hyprcursor + XCursor)"
check test -f "$tmp/out with space/spaced/manifest.hl" -a -f "$tmp/out with space/spaced/cursors/default" -a -f "$tmp/out with space/spaced/hyprcursors/default.hlc"

exit "$fail"
