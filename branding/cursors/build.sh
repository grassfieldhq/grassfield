#!/usr/bin/env bash
# Build the Grassfield cursor theme (hyprcursor SVG theme + XCursor fallback) from branding/cursors/src.
#
#   build.sh [--out ICONS_DIR] [--name NAME] [--fill #RRGGBB] [--outline #RRGGBB] [--sizes "24 30 32 36 40 48 64 96"]
#   build.sh --remove [--out ICONS_DIR] [--name NAME]      delete the themes ICONS_DIR/NAME and NAME-still (the shell's "Reset Color")
#   build.sh --clean [--out ICONS_DIR] [--name NAME]       delete the work directories of builds that are no longer running
#
# Output: ICONS_DIR/NAME/{index.theme,manifest.hl,hyprcursors/*.hlc,cursors/*,colors}  (written atomically), and its twin
# ICONS_DIR/NAME-still for Reduce Motion: the same cursors, the animated ones (wait, progress) as their first frame alone
# (the busy arc resting at the top). The shell switches between the two (shell/platform/Pointer.qml).
# `colors` is the stamp of the theme: one line "#outline #fill" (lower case), the colours it was built for. The shell
# (shell/platform/PointerTheme.qml) decides from it whether the theme on disk is the one of the stored colours.
# Defaults: ICONS_DIR=<repo>/.dev/share/icons, NAME=grassfield-cursors; the colours (cursor.fill, cursor.outline), the rim, the
# arrow, the busy arc and the XCursor sizes come from the tokens (ui/tokens/tokens.json, the cursor group), generated into
# tokens.sh next to this script by ui/tools/gen-tokens.py.
# The package build uses --out "$pkgdir/usr/share/icons"; the shell (shell/platform/PointerTheme.qml) regenerates the
# theme for the pointer colours at runtime with
#   --name grassfield-cursors-custom --out "$XDG_DATA_HOME/icons" --fill ... --outline ...
# SIGTERM stops the build, its children (renderers, packers) and removes its work directory (the shell supersedes a
# build with a newer colour; it also signals the whole process group, the build is started under setsid). A build that
# was killed (SIGKILL) leaves a work directory named .NAME.build.PID.XXXXXX: the next --clean, --remove or build removes
# every one whose PID is not running any more, at once.
# Tools: hyprcursor-util (package hyprcursor), rsvg-convert (librsvg), python3: runtime dependencies of grassfield-desktop.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$here/../.." && pwd)
out=$root/.dev/share/icons
name=grassfield-cursors
# shellcheck source=branding/cursors/tokens.sh
. "$here/tokens.sh"
fill=$cursor_fill
outline=$cursor_outline
sizes=$cursor_sizes
verbose=0
remove=0
clean=0
stage() { ((verbose)) && printf 'cursors: %-12s t=%ss\n' "$1" "${EPOCHREALTIME:0:-3}" >&2 || true; }

while [[ $# -gt 0 ]]; do
  case $1 in
    --out) out=${2:?--out needs a directory}; shift ;;
    --name) name=${2:?--name needs a value}; shift ;;
    --fill) fill=${2:?--fill needs a colour}; shift ;;
    --outline) outline=${2:?--outline needs a colour}; shift ;;
    --sizes) sizes=${2:?--sizes needs a list}; shift ;;
    --remove) remove=1 ;;
    --clean) clean=1 ;;
    -v|--verbose) verbose=1 ;;
    -h|--help) sed -n '2,15p' "${BASH_SOURCE[0]}"; exit 0 ;;
    *) echo "cursors: unknown option $1" >&2; exit 2 ;;
  esac
  shift
done

# Letters, digits, - and _ only: the name becomes a directory name, the manifest name and an index.theme value
# ("..", "." and names with dots or slashes are refused).
[[ $name =~ ^[A-Za-z0-9_-]+$ ]] || { echo "cursors: invalid theme name (letters, digits, - and _ only)" >&2; exit 2; }
# Work directories of builds that are no longer running (their PID is in the name; a name without one is stale too).
clean_stale() {
  local d base pid
  for d in "$out"/."$name".build.*; do
    [[ -d $d ]] || continue
    base=${d##*/}
    pid=${base#".$name.build."}
    pid=${pid%%.*}
    if [[ $pid =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null; then continue; fi
    rm -rf -- "$d"
  done
  return 0
}
if ((clean)); then
  clean_stale
  exit 0
fi
if ((remove)); then
  # Only a directory that is a cursor theme of ours (it holds manifest.hl) is deleted, nothing else under ICONS_DIR: the
  # theme and its still twin.
  for t in "$name" "$name-still"; do
    if [[ -f $out/$t/manifest.hl ]]; then rm -rf -- "${out:?}/${t:?}"; fi
    rm -rf -- "${out:?}/${t:?}.old"
  done
  clean_stale
  exit 0
fi

hex_re='^#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$'
[[ $fill =~ $hex_re && $outline =~ $hex_re ]] || { echo "cursors: --fill/--outline must be #RRGGBB or #RRGGBBAA" >&2; exit 2; }
[[ $sizes =~ ^[0-9]+( [0-9]+)*$ ]] || { echo "cursors: --sizes must be a space separated list of integers" >&2; exit 2; }
for tool in hyprcursor-util rsvg-convert python3; do
  command -v "$tool" >/dev/null || { echo "cursors: $tool not found" >&2; exit 1; }
done

mkdir -p "$out"
# Work directories left by a build that was killed (SIGKILL): removed now, not after an hour.
clean_stale
work=$(mktemp -d "$out/.${name}.build.$$.XXXXXX")
# Every process below this one (a renderer, a packer, the subshell around it): children first.
descendants() {
  local c
  for c in $(pgrep -P "$1" 2>/dev/null || true); do
    # The command substitution that runs this listing is itself a child of the build: never list it.
    [[ $c == "$BASHPID" ]] && continue
    descendants "$c"
    echo "$c"
  done
}
# Other members of this process group (when it is one): not this shell, not the command substitution listing them.
group_others() {
  local p
  for p in $(pgrep -g "$$" 2>/dev/null || true); do
    [[ $p == "$$" || $p == "$BASHPID" ]] || echo "$p"
  done
}
# Stop the children, wait for them, then remove the work directory (retried: a child that is still exiting may be
# writing into it). Runs on every way out, so no process outlives the build and no directory is left behind.
cleanup() {
  local i p procs again
  trap - EXIT
  # Nothing may interrupt the cleanup half way (a second SIGTERM between the freeze and the resume below would leave
  # stopped processes behind).
  trap '' TERM INT
  if [[ $(ps -o pgid= -p "$$" 2>/dev/null | tr -d ' ') == "$$" ]]; then
    # Started with setsid (the shell, the tests): every renderer, packer and subshell is in this process group, also
    # one started a moment ago or orphaned by its subshell, so one signal to the group reaches them all (this shell
    # ignores it now).
    kill -TERM -- "-$$" 2>/dev/null || true
  else
    # Started from a terminal: freeze the whole tree before signalling it, so a render subshell cannot start its retry
    # between the listing and its own signal; stopped processes start nothing, so the list is complete once two
    # listings agree. SIGTERM is then acted on first when they resume.
    procs=$(descendants "$$")
    for i in 1 2 3 4 5; do
      for p in $procs; do kill -STOP "$p" 2>/dev/null || true; done
      again=$(descendants "$$")
      [[ $again == "$procs" ]] && break
      procs=$again
    done
    for p in $procs; do kill -TERM "$p" 2>/dev/null || true; done
    for p in $procs; do kill -CONT "$p" 2>/dev/null || true; done
  fi
  wait 2>/dev/null || true
  # Children of a subshell are not this shell's to wait for: wait until no process of the build is left (bounded).
  for i in $(seq 1 30); do
    [[ -z $(descendants "$$") && -z $(group_others) ]] && break
    sleep 0.1
  done
  for i in 1 2 3 4 5 6 7 8 9 10; do
    rm -rf -- "$work" 2>/dev/null || true
    [[ -e $work ]] || return 0
    sleep 0.2
  done
  return 0
}
trap cleanup EXIT
# SIGTERM (the shell superseding this build with a newer colour): the EXIT trap stops the children and cleans up.
trap 'trap "" TERM INT; exit 143' TERM INT
svgdir=$work/svg pngdir=$work/png hc=$work/hc hcs=$work/hcs theme=$work/theme still=$work/still
mkdir -p "$svgdir" "$pngdir" "$hc/hyprcursors" "$hcs/hyprcursors" "$theme/cursors" "$still/cursors"

# expand SRC_DIR OUT_DIR SOURCE:FRAMES...: writes OUT_DIR/<source>-<frame>.svg from SRC_DIR/<source>.svg.in, in one process.
# {{FILL}}, {{OUTLINE}}: the colours; {{RIM}}: the one outline weight; {{TRACK}}: the busy track's opacity; {{ARROW}}: the one
# arrow; {{ARROW_BADGE}}: the same arrow scaled about its first point (the hotspot) for the cursors with a badge, the path
# scaled and not the stroke, so its rim keeps {{RIM}}; {{ARC:R}}: the dash array of the busy arc (cursor_busy_sweep degrees) on
# a circle of radius R, one dash and a gap of the whole circumference; {{ANGLE}}: the frame's turn in degrees (frame f of n:
# f * 360 / n). Values from tokens.sh; an unknown placeholder is an error.
expand() {
  python3 -I - "$fill" "$outline" "$cursor_rim" "$cursor_busy_track" "$cursor_arrow_path" "$cursor_badge_arrow_scale" \
    "$cursor_busy_sweep" "$@" <<'PY'
import math
import re
import sys

fill, outline, rim, track, arrow, scale, sweep, src_dir, out_dir = sys.argv[1:10]


def num(v):
    return ("%.3f" % v).rstrip("0").rstrip(".")


def scaled(path, s):
    parts = re.findall(r"[A-Za-z]|-?[0-9]*\.?[0-9]+", path)
    if any(p.isalpha() and p not in "MLZ" for p in parts):
        raise SystemExit("cursors: cursor.arrowPath may only use M, L and Z (absolute)")
    coords = [float(p) for p in parts if not p.isalpha()]
    x0, y0 = coords[0], coords[1]
    out, i = [], 0
    for p in parts:
        if p.isalpha():
            out.append(p)
            continue
        out.append(num(x0 + (float(p) - x0) * s) if i % 2 == 0 else num(y0 + (float(p) - y0) * s))
        i += 1
    return re.sub(r"([A-Z]) (?=-?[0-9.])", r"\1", " ".join(out))


def arc(match):
    circle = 2 * math.pi * float(match.group(1))
    return num(circle * float(sweep) / 360) + " " + num(circle)


values = (("FILL", fill), ("OUTLINE", outline), ("RIM", rim), ("TRACK", track), ("ARROW_BADGE", scaled(arrow, float(scale))),
          ("ARROW", arrow))
for job in sys.argv[10:]:
    source, frames = job.rsplit(":", 1)
    text = open(src_dir + "/" + source + ".svg.in").read()
    text = re.sub(r"\{\{ARC:([0-9.]+)\}\}", arc, text)
    for key, value in values:
        text = text.replace("{{" + key + "}}", value)
    left = re.findall(r"\{\{(?!ANGLE\}\})[^}]*\}\}", text)
    if left:
        raise SystemExit("cursors: " + source + ".svg.in: unknown placeholder " + left[0])
    for f in range(int(frames)):
        with open(out_dir + "/" + source + "-" + str(f) + ".svg", "w") as svg:
            svg.write(text.replace("{{ANGLE}}", num(f * 360 / int(frames))))
PY
}

# 1. Render the templates: svg/<source>-<frame>.svg. The frames column is a count, or "busy" for the busy arc
# (cursor_busy_frames, one turn in cursor_busy_turn_ms).
declare -a table=() jobs_svg=()
while read -r source hx hy frames names; do
  [[ -z $source || $source == \#* ]] && continue
  [[ $frames == busy ]] && frames=$cursor_busy_frames
  [[ $frames =~ ^[1-9][0-9]*$ ]] || { echo "cursors: cursors.tsv: $source: frames must be a count or busy" >&2; exit 1; }
  table+=("$source $hx $hy $frames $names")
  jobs_svg+=("$source:$frames")
done < "$here/cursors.tsv"
expand "$here/src" "$svgdir" "${jobs_svg[@]}"
# The delay of an animated frame: one turn of the busy arc over its frames, in whole milliseconds (XCursor and hyprcursor).
busy_delay=$(awk -v t="$cursor_busy_turn_ms" -v n="$cursor_busy_frames" 'BEGIN { printf "%d", t / n + 0.5 }')

# 2. hyprcursor source trees (SVG, size independent): one folder per source, canonical name = first name. Two themes: NAME,
# and NAME-still for Reduce Motion, where an animated cursor is its first frame alone (the busy arc resting at the top).
manifest() {
  echo "name = $1"
  echo "description = Grassfield cursors (original, CC-BY-SA-4.0)"
  echo "version = 1.0"
  echo "cursors_directory = hyprcursors"
}
manifest "$name" > "$hc/manifest.hl"
manifest "$name-still" > "$hcs/manifest.hl"
# meta SOURCE HX HY FRAMES NAMES: the meta.hl of one cursor (FRAMES 1 for a still one).
meta() {
  local source=$1 hx=$2 hy=$3 frames=$4 names=$5 alias f
  echo "resize_algorithm = none"
  # Seven decimals keep the 1/64 steps of the table exact: libhyprcursor rounds the product with the size, and a
  # shorter number (%.5f) turns 12.5/32 into 0.39062 and a hotspot of 12 where the XCursor file has 13.
  awk -v x="$hx" -v y="$hy" -v g="$cursor_grid" 'BEGIN { printf "hotspot_x = %.7f\nhotspot_y = %.7f\n", x / g, y / g }'
  echo "nominal_size = 1.0"
  IFS=, read -ra all <<<"$names"
  for alias in "${all[@]:1}"; do echo "define_override = $alias"; done
  for ((f = 0; f < frames; f++)); do
    if ((frames > 1)); then echo "define_size = 0, $source-$f.svg, $busy_delay"; else echo "define_size = 0, $source-$f.svg"; fi
  done
}
# 3. PNG render jobs and the XCursor packer commands, one line each. The still theme renders nothing of its own: its
# animated cursors are packed from the first frame's pictures, the others are copies of NAME's files.
: > "$work/png-jobs"
: > "$work/pack-jobs"
for row in "${table[@]}"; do
  read -r source hx hy frames names <<<"$row"
  canon=${names%%,*}
  mkdir -p "$hc/hyprcursors/$canon" "$hcs/hyprcursors/$canon"
  cp "$svgdir/$source"-*.svg "$hc/hyprcursors/$canon/"
  cp "$svgdir/$source-0.svg" "$hcs/hyprcursors/$canon/"
  meta "$source" "$hx" "$hy" "$frames" "$names" > "$hc/hyprcursors/$canon/meta.hl"
  meta "$source" "$hx" "$hy" 1 "$names" > "$hcs/hyprcursors/$canon/meta.hl"

  args=()
  first=()
  for size in $sizes; do
    for ((f = 0; f < frames; f++)); do
      printf '%s\t%s\t%s\n' "$size" "$pngdir/$source-$f-$size.png" "$svgdir/$source-$f.svg" >> "$work/png-jobs"
      args+=("$size:$pngdir/$source-$f-$size.png")
    done
    first+=("$size:$pngdir/$source-0-$size.png")
  done
  delay=0; ((frames > 1)) && delay=$busy_delay
  # Tab separated: paths may contain spaces.
  { printf '%s\t%s\t%s\t%s' "$theme/cursors/$canon" "$hx" "$hy" "$delay"; printf '\t%s' "${args[@]}"; echo; } >> "$work/pack-jobs"
  if ((frames > 1)); then
    { printf '%s\t%s\t%s\t%s' "$still/cursors/$canon" "$hx" "$hy" 0; printf '\t%s' "${first[@]}"; echo; } >> "$work/pack-jobs"
  fi
done

stage render-svg
# Bounded parallelism (GRASSFIELD_CURSOR_JOBS, default min(nproc, 4)): a machine under load (other builds, a memory
# limited cgroup) kills renders with SIGKILL when eight run at once.
par=$(nproc 2>/dev/null || echo 4)
jobs_max=${GRASSFIELD_CURSOR_JOBS:-4}
[[ $jobs_max =~ ^[1-9][0-9]*$ ]] || jobs_max=4
((par > jobs_max)) && par=$jobs_max
export GRASSFIELD_CURSOR_JOBS=$par
# render SIZE PNG SVG: one retry after a failure (a killed or crashed renderer), then a clear error.
render() {
  rsvg-convert -w "$1" -h "$1" -o "$2" "$3" 2>/dev/null && return 0
  sleep 1
  rsvg-convert -w "$1" -h "$1" -o "$2" "$3" && return 0
  echo "cursors: rendering $3 at $1 px failed twice (rsvg-convert; out of memory or killed?)" >&2
  return 1
}
stage png
while IFS=$'\t' read -r size png svg; do
  render "$size" "$png" "$svg" &
  while (($(jobs -rp | wc -l) >= par)); do wait -n || exit 1; done
done < "$work/png-jobs"
wait || { echo "cursors: rendering failed" >&2; exit 1; }
stage xcursor
while IFS=$'\t' read -r -a job; do
  { python3 -I "$here/xcursor-pack.py" "${job[0]}" --hotspot "${job[1]}" "${job[2]}" --delay "${job[3]}" --grid "$cursor_grid" "${job[@]:4}" \
    || { sleep 1; python3 -I "$here/xcursor-pack.py" "${job[0]}" --hotspot "${job[1]}" "${job[2]}" --delay "${job[3]}" --grid "$cursor_grid" "${job[@]:4}"; }; } &
  while (($(jobs -rp | wc -l) >= par)); do wait -n || exit 1; done
done < "$work/pack-jobs"
wait || { echo "cursors: xcursor-pack failed" >&2; exit 1; }

stage aliases
# 4. The still theme's other cursors are NAME's files; then the aliases: relative symlinks to the canonical file, in both.
for row in "${table[@]}"; do
  read -r source hx hy frames names <<<"$row"
  IFS=, read -ra all <<<"$names"
  [[ -e $still/cursors/${all[0]} ]] || cp "$theme/cursors/${all[0]}" "$still/cursors/${all[0]}"
  for alias in "${all[@]:1}"; do
    ln -sf "${all[0]}" "$theme/cursors/$alias"
    ln -sf "${all[0]}" "$still/cursors/$alias"
  done
done

# 5. hyprcursor themes (.hlc archives) next to the XCursor folders.
stage hyprcursor
# hyprcursor_theme SOURCE_TREE OUT_DIR DEST: hyprcursor-util --create, its theme copied into DEST.
hyprcursor_theme() {
  mkdir -p "$2"
  hyprcursor-util --create "$1" -o "$2" >"$2.log" 2>&1 \
    || { cat "$2.log" >&2; echo "cursors: hyprcursor-util --create failed" >&2; exit 1; }
  local built
  built=$(find "$2" -mindepth 1 -maxdepth 1 -type d | head -n 1)
  [[ -n $built && -f $built/manifest.hl ]] || { cat "$2.log" >&2; echo "cursors: no hyprcursor theme produced" >&2; exit 1; }
  cp -a "$built/." "$3/"
}
hyprcursor_theme "$hc" "$work/hcout" "$theme"
hyprcursor_theme "$hcs" "$work/hcsout" "$still"
# The stamp: the colours these themes were built for (the shell compares it with the stored colours).
for t in "$theme:$name" "$still:$name-still"; do
  printf '%s %s\n' "${outline,,}" "${fill,,}" > "${t%%:*}/colors"
  cat > "${t%%:*}/index.theme" <<EOF
[Icon Theme]
Name=${t#*:}
Comment=Grassfield cursors (original artwork, CC-BY-SA-4.0)
EOF
done

stage install
# 6. Install atomically, each theme by a rename; the still theme first, so that NAME on disk (the one whose stamp the shell
# reads) always has its still twin.
install_theme() {
  rm -rf "$out/$2.old"
  [[ -e $out/$2 ]] && mv "$out/$2" "$out/$2.old"
  mv "$1" "$out/$2"
  rm -rf "$out/$2.old"
}
install_theme "$still" "$name-still"
install_theme "$theme" "$name"
echo "$out/$name"
