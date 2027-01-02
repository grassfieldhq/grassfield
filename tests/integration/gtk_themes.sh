#!/usr/bin/env bash
# The generated GTK themes rendered (ADR-0035 D-8, ui/tools/gen-gtk-themes.py): tests/fixtures/gtk-specimen.py shows every
# place GTK's built-in theme draws its accent (a suggested button, a checked box and radio, a switch, a slider, progress and
# level bars, a focused field with selected text, a selected row, tabs, a link) in GTK 3 and GTK 4, on a scratch Xvfb
# display, once with each of GTK's own stylesheets (light, dark, high contrast, high contrast dark: the controls) and once
# with each of the 36 Grassfield themes (GTK_THEME, themes in a scratch XDG_DATA_DIRS). From each screenshot's colour
# histogram:
#  * each of GTK's own stylesheets shows its blue accent: the measure sees it;
#  * every Grassfield theme shows none of it, and shows its selection, accent and link colours, and its thin marks (progress and
#    level bars, slider, selected tab) in the horizon line's colour, accentLine;
#  * GTK reports no error in any stylesheet.
# Before the pictures, tests/integration/gtk_blue.py reads the installed GTK's sheets: no selector that draws GTK's blue is without the
# theme's own. The window shows some of them only (a list without the keyboard, no text view: visual audit of January 2027, VQ-041).
# Needs Xvfb, ImageMagick (magick or import + convert), python3 with PyGObject and GTK 3 / GTK 4 introspection data; each
# missing piece is a SKIP. The windows are drawn on four displays at once, the measures read the saved screenshots. xdotool, when present, gives the window the keyboard (focused-field and backdrop-free colours).
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/gtk-themes.XXXXXX")
stop_all() { kill $(jobs -p) 2>/dev/null; wait 2>/dev/null; rm -rf "$tmp"; }
trap stop_all EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
fail=0
check() { if "$@"; then echo "PASS: $desc"; else echo "FAIL: $desc"; fail=1; fi; }
wait_until() { local n=$(($1 * 10)); shift; while ((n-- > 0)); do "$@" && return 0; sleep 0.1; done; return 1; }

for tool in Xvfb python3; do
  command -v "$tool" >/dev/null || { echo "SKIP: gtk_themes needs $tool"; exit 0; }
done
if command -v magick >/dev/null; then shot() { magick import -window root "$1"; }; histogram() { magick "$1" -format %c histogram:info:-; }
elif command -v import >/dev/null && command -v convert >/dev/null; then shot() { import -window root "$1"; }; histogram() { convert "$1" -format %c histogram:info:-; }
else echo "SKIP: gtk_themes needs ImageMagick"; exit 0; fi
versions=()
for v in 3 4; do
  python3 -I -c "import gi; gi.require_version('Gtk', '$v.0'); from gi.repository import Gtk" 2>/dev/null && versions+=("$v") \
    || echo "SKIP: gtk_themes: no GTK $v introspection data (GTK $v not checked)"
done
((${#versions[@]})) || exit 0

mkdir -p "$tmp/share/themes" "$tmp/run" "$tmp/shots"
chmod 700 "$tmp/run"
python3 -I "$root/ui/tools/gen-gtk-themes.py" "$tmp/share/themes" >/dev/null || { echo "FAIL: the themes are generated"; exit 1; }
mapfile -t themes < <(python3 -I "$root/ui/tools/gen-gtk-themes.py" --list)
# The controls: GTK's own stylesheets as themes of their own (the light one is GTK's default, no theme set).
control() { # control <name> <GTK 3 resource> <GTK 4 resource>
  mkdir -p "$tmp/share/themes/$1/gtk-3.0" "$tmp/share/themes/$1/gtk-4.0"
  printf '@import url("resource:///org/gtk/libgtk/theme/%s");\n' "$2" >"$tmp/share/themes/$1/gtk-3.0/gtk.css"
  printf '@import url("resource:///org/gtk/libgtk/theme/%s");\n' "$3" >"$tmp/share/themes/$1/gtk-4.0/gtk.css"
}
control GtkOwn-dark Adwaita/gtk-contained-dark.css Default/Default-dark.css
control GtkOwn-hc HighContrast/gtk-contained.css Default/Default-hc.css
control GtkOwn-hc-dark HighContrast/gtk-contained-inverse.css Default/Default-hc-dark.css

render() { # render <gtk version> <theme or stock> <png>: the specimen, focused when xdotool can, then the screen
  local log theme=()
  log=$tmp/shots/$(basename "$3" .png).log
  [[ $2 != stock ]] && theme=(GTK_THEME="$2")
  env -i PATH="$PATH" HOME="$tmp" DISPLAY="$display" GDK_BACKEND=x11 GSK_RENDERER=cairo LIBGL_ALWAYS_SOFTWARE=1 NO_AT_BRIDGE=1 \
    XDG_DATA_DIRS="$tmp/share:/usr/share" XDG_RUNTIME_DIR="$tmp/run" "${theme[@]}" \
    python3 -I "$root/tests/fixtures/gtk-specimen.py" "$1" 6 >"$log" 2>&1 &
  local app=$!
  wait_until 5 grep -q READY "$log"
  if command -v xdotool >/dev/null; then
    local wid
    wid=$(DISPLAY=$display xdotool search --name gtk-specimen 2>/dev/null | head -n 1)
    [[ -n $wid ]] && DISPLAY=$display xdotool windowfocus "$wid" 2>/dev/null
  fi
  sleep 1.2
  DISPLAY=$display shot "$3"
  histogram "$3" >"$3.histogram"
  kill "$app" 2>/dev/null; wait "$app" 2>/dev/null
}
# count <png> <#rrggbb>... : pixels within a small distance of any of the colours
count() {
  local png=$1
  shift
  cat "$png.histogram" | python3 -I -c '
import re, sys
targets = [tuple(int(h[i:i + 2], 16) for i in (1, 3, 5)) for h in sys.argv[1:]]
total = 0
for line in sys.stdin:
    m = re.match(r"\s*(\d+):\s*\(\s*([\d.]+)\s*,\s*([\d.]+)\s*,\s*([\d.]+)", line)
    if not m:
        continue
    n = int(m.group(1))
    c = tuple(float(m.group(i)) for i in (2, 3, 4))
    if any(sum((a - b) ** 2 for a, b in zip(c, t)) ** 0.5 <= 4 for t in targets):
        total += n
print(total)' "$@"
}
# "selection accent link accentLine" of the generator, by theme
declare -A palettes
while read -r theme colours; do palettes[$theme]=$colours; done < <(python3 -I -c '
import importlib.util, sys
spec = importlib.util.spec_from_file_location("g", sys.argv[1]); g = importlib.util.module_from_spec(spec); spec.loader.exec_module(g)
tokens = g.load()
for theme in sys.argv[2:]:
    name = theme[len("Grassfield-"):]
    p = g.palette(tokens, name.removesuffix("-dark").removesuffix("-hc"), name.endswith("-dark"))
    print(theme, p["selection"], p["accent"], p["link"], p["accentLine"])' "$root/ui/tools/gen-gtk-themes.py" "${themes[@]}")
palette() { echo "${palettes[$1]:-}"; }
# GTK's own accent family: GTK 3's Adwaita and HighContrast, GTK 4's Default and Default-hc (the fills, their borders,
# gradients and shades).
gtk_blue=("#3584e4" "#1b6acb" "#15539e" "#2c7fe3" "#4b92e7" "#185fb4" "#1c71d8" "#62a0ea" "#0f3b71" "#194b87" "#1a66c2")

render_variant() { # render_variant <theme> <scheme> <contrast> <png>
  local log=$tmp/shots/$(basename "$4" .png).log
  env -i PATH="$PATH" HOME="$tmp" DISPLAY="$display" GDK_BACKEND=x11 GSK_RENDERER=cairo LIBGL_ALWAYS_SOFTWARE=1 NO_AT_BRIDGE=1 \
    XDG_DATA_DIRS="$tmp/share:/usr/share" XDG_RUNTIME_DIR="$tmp/run" GF_SPECIMEN_THEME="$1" GF_SPECIMEN_SCHEME="$2" \
    GF_SPECIMEN_CONTRAST="$3" python3 -I "$root/tests/fixtures/gtk-specimen.py" 4 6 >"$log" 2>&1 &
  local app=$!
  wait_until 5 grep -q READY "$log"
  sleep 1.2
  DISPLAY=$display shot "$4"
  histogram "$4" >"$4.histogram"
  kill "$app" 2>/dev/null; wait "$app" 2>/dev/null
}
variants=("Grassfield-blue-dark dark none" "Grassfield-multicolor-dark dark none" "Grassfield-orange-hc light more"
  "Grassfield-graphite-hc-dark dark more" "Grassfield-graphite-hc-dark light more" "Grassfield-purple light none")
mkdir -p "$tmp/share/themes/NoVariant-dark/gtk-4.0"
cp "$tmp/share/themes/Grassfield-blue-dark/gtk-4.0/gtk.css" "$tmp/share/themes/NoVariant-dark/gtk-4.0/gtk.css"

# Every window, on four displays at once
windows=()
for v in "${versions[@]}"; do
  for theme in stock GtkOwn-dark GtkOwn-hc GtkOwn-hc-dark "${themes[@]}"; do windows+=("render $v $theme $tmp/shots/gtk$v-$theme.png"); done
done
if [[ " ${versions[*]} " == *" 4 "* ]]; then
  windows+=("render_variant NoVariant-dark dark none $tmp/shots/variant-control.png")
  for c in "${variants[@]}"; do windows+=("render_variant $c $tmp/shots/variant-${c// /-}.png"); done
fi
painter() { # painter <n>: every fourth window from the nth, on a display of its own
  local display i
  exec 5>"$tmp/display-$1"
  Xvfb -displayfd 5 -screen 0 480x780x24 -nolisten tcp >"$tmp/xvfb-$1.log" 2>&1 &
  trap 'kill $(jobs -p) 2>/dev/null; wait 2>/dev/null' EXIT
  wait_until 20 test -s "$tmp/display-$1" || { echo "Xvfb does not start [$(head -n 1 "$tmp/xvfb-$1.log")]" >&2; return 1; }
  display=:$(head -n 1 "$tmp/display-$1")
  for ((i = $1; i < ${#windows[@]}; i += 4)); do ${windows[i]}; done
  return 0
}
painters=()
for n in 0 1 2 3; do (painter "$n") & painters+=($!); done
for n in "${painters[@]}"; do wait "$n" || { echo "FAIL: every window is drawn"; exit 1; }; done

for v in "${versions[@]}"; do
  python3 -I "$root/tests/integration/gtk_blue.py" "$v" "$tmp/share/themes" 2>/dev/null || fail=1
  for own in stock GtkOwn-dark GtkOwn-hc GtkOwn-hc-dark; do
    own_blue=$(count "$tmp/shots/gtk$v-$own.png" "${gtk_blue[@]}")
    desc="GTK $v, GTK's own stylesheet $own (control): the measure sees its blue accent [$own_blue px]"
    check test "$own_blue" -gt 500
  done
  leftovers=() missing=() errors=()
  for theme in "${themes[@]}"; do
    png=$tmp/shots/gtk$v-$theme.png
    grep -qiE "parsing error|parser error" "$tmp/shots/gtk$v-$theme.log" && errors+=("$theme")
    read -r selection accent link line < <(palette "$theme")
    blue=$(count "$png" "${gtk_blue[@]}")
    ((blue > 20)) && leftovers+=("$theme:$blue")
    sel=$(count "$png" "$selection")
    acc=$(count "$png" "$accent")
    lnk=$(count "$png" "$link")
    mrk=$(count "$png" "$line")
    ((sel < 300 || acc < 100 || lnk < 15 || mrk < 400)) && missing+=("$theme:sel=$sel,accent=$acc,link=$lnk,line=$mrk")
  done
  desc="GTK $v: no Grassfield theme shows GTK's blue accent [${leftovers[*]:-none}]"
  check test ${#leftovers[@]} -eq 0
  desc="GTK $v: every Grassfield theme shows its selection, accent, link and line colours [${missing[*]:-all}]"
  check test ${#missing[@]} -eq 0
  desc="GTK $v: no stylesheet error [${errors[*]:-none}]"
  check test ${#errors[@]} -eq 0
done

# GTK 4 through its variant lookup, as the session runs it (no GTK_THEME): the theme named in GtkSettings after the interface's
# colour scheme and contrast, as the Settings portal sets them; GTK 4.24 then loads gtk-dark.css, gtk-hc.css or gtk-hc-dark.css
# and falls back to its own Default stylesheet when the file is missing (the blocking finding of the UI audit of 2026-12-09,
# section 9). A dark theme with more contrast stays dark when GTK asks for gtk-hc.css, as GTK 4.20 to 4.22 do (ADR-0130). The control: the same theme copied without its variant files shows GTK's blue.
if [[ " ${versions[*]} " == *" 4 "* ]]; then
  control_blue=$(count "$tmp/shots/variant-control.png" "${gtk_blue[@]}")
  desc="GTK 4 variants (control): a theme without gtk-dark.css falls back to GTK's own stylesheet in the dark scheme [$control_blue px of GTK's blue]"
  check test "$control_blue" -gt 500
  bad=()
  for c in "${variants[@]}"; do
    read -r theme scheme contrast <<<"$c"
    png=$tmp/shots/variant-$theme-$scheme-$contrast.png
    read -r selection accent link line < <(palette "$theme")
    blue=$(count "$png" "${gtk_blue[@]}") sel=$(count "$png" "$selection") acc=$(count "$png" "$accent")
    ((blue > 20 || sel < 300 || acc < 100)) && bad+=("$theme/$scheme/$contrast:blue=$blue,sel=$sel,accent=$acc")
  done
  desc="GTK 4 variants: in the dark scheme and with more contrast, every theme keeps its colours, never GTK's blue [${bad[*]:-all}]"
  check test ${#bad[@]} -eq 0
fi
[[ -n ${GTK_THEMES_KEEP:-} ]] && cp -r "$tmp/shots" "$GTK_THEMES_KEEP"
exit "$fail"
