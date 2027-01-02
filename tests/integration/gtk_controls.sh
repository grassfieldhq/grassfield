#!/usr/bin/env bash
# The shapes of the controls, rendered (docs/design-system.md sections 12.7 and 12.22; ui/tools/gen-gtk-themes.py controls_css):
# tests/fixtures/gtk-controls.py in GTK 3 and GTK 4 with a Grassfield theme, and in libadwaita with the sheet as the user's
# gtk-4.0/gtk.css, light, dark and with Increase Contrast, on a scratch Xvfb display each.
#  * the switch, its knob, the check box, the radio button, the slider's knob, the horizon line of the slider and of the progress bar and
#    the scroll bar have the sizes of ui/tokens/tokens.json, to the pixel;
#  * with Increase Contrast the same shapes have the stronger edges and track (control.offEdgeOpacity, horizon.trackOpacity);
#  * in a header bar of GTK 4 and of libadwaita a button is as high as a toolbar's (toolbar.groupButton) and the capsule keeps its own
#    height (window.capsuleHeight);
#  * a button, a field, a selected row, the tabs and a choice among a few have the same colours in the three toolkits;
#  * where two rules meet (a button deep in a header bar or on a selected row, a stepper at its limit, a line between panes, what lies over a
#    picture, a header bar in selection mode) the text holds 4.5:1 on its ground and the state still shows;
#  * an application of GTK 4 that asks for the light appearance under the dark theme keeps the theme's colours throughout;
#  * a switch answers a click in the room around its track (density.minHit, R-5.4.3), not outside it;
#  * the toolkit reports no error in the stylesheet.
# The control: without Grassfield's rules, GTK's own switch has another size.
# Needs Xvfb, ImageMagick (magick) and python3 with PyGObject; a toolkit without introspection data is a SKIP, and so are the clicks
# without xdotool.
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
for tool in Xvfb magick python3; do
  command -v "$tool" >/dev/null || { echo "SKIP: gtk_controls needs $tool"; exit 0; }
done
has() { python3 -I -c "import gi; gi.require_version('$1', '$2'); from gi.repository import $1" 2>/dev/null; }
toolkits=()
has Gtk 3.0 && toolkits+=(3) || echo "SKIP: gtk_controls: no GTK 3 introspection data"
has Gtk 4.0 && toolkits+=(4) || echo "SKIP: gtk_controls: no GTK 4 introspection data"
has Adw 1 && toolkits+=(adw) || echo "SKIP: gtk_controls: no libadwaita introspection data"
((${#toolkits[@]})) || exit 0
command -v xdotool >/dev/null || echo "SKIP: gtk_controls: no xdotool, the clicks on a switch"
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/gtk-controls.XXXXXX")
trap 'kill $(jobs -p) 2>/dev/null; wait 2>/dev/null; rm -rf "$tmp"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
wait_until() { local n=$(($1 * 10)); shift; while ((n-- > 0)); do "$@" && return 0; sleep 0.1; done; return 1; }
mkdir -p "$tmp/share/themes"
python3 -I "$root/ui/tools/gen-gtk-themes.py" "$tmp/share/themes" >/dev/null || { echo "FAIL: the themes are generated"; exit 1; }

run() { # run <toolkit> <light|dark|contrast|together|forced> <own|stock>: PASS and FAIL lines
  local tk=$1 scheme=$2 dir=$tmp/$1-$2-$3 theme=Grassfield-multicolor app xvfb display env
  mkdir -p "$dir/config/gtk-4.0" "$dir/run"
  chmod 700 "$dir/run"
  exec 5>"$dir/display"
  # The pointer starts at the centre of the screen: under the window, not on a widget.
  Xvfb -displayfd 5 -screen 0 1160x1400x24 -nolisten tcp >"$dir/xvfb.log" 2>&1 &
  xvfb=$!
  wait_until 20 test -s "$dir/display" || { echo "FAIL: $tk $scheme: Xvfb starts [$(head -n 1 "$dir/xvfb.log")]"; return; }
  display=:$(head -n 1 "$dir/display")
  env=(PATH="$PATH" HOME="$dir" XDG_CONFIG_HOME="$dir/config" XDG_RUNTIME_DIR="$dir/run" XDG_DATA_DIRS="$tmp/share:/usr/share" DISPLAY="$display"
    GDK_BACKEND=x11 GSK_RENDERER=cairo GTK_A11Y=none NO_AT_BRIDGE=1 GSETTINGS_BACKEND=memory DBUS_SESSION_BUS_ADDRESS=unix:path=/nonexistent)
  [[ $scheme == dark ]] && { theme+=-dark; env+=(GF_SPECIMEN_DARK=1); }
  [[ $scheme == contrast ]] && { theme+=-hc; env+=(GF_SPECIMEN_CONTRAST=1 ADW_DEBUG_HIGH_CONTRAST=1); }
  [[ $scheme == forced ]] && theme+=-dark
  [[ $3 == stock ]] && theme=Default
  [[ $tk$3 == adwown || $scheme == together || $scheme == forced ]] && cp "$tmp/share/themes/Grassfield-multicolor/gtk-4.0/libadwaita.css" "$dir/config/gtk-4.0/gtk.css"
  case $tk in
    3) [[ $3 == own ]] && env+=(GTK_THEME="$theme") ;;
    4) env+=(GF_SPECIMEN_THEME="$theme") ;;
  esac
  env -i "${env[@]}" python3 -I "$root/tests/fixtures/gtk-controls.py" "$tk" 30 >"$dir/log" 2>&1 &
  app=$!
  if wait_until 20 grep -q READY "$dir/log"; then
    sleep 0.6 # the toolkits' own fades
    DISPLAY=$display magick import -window root -depth 8 "$dir/shot.ppm"
    python3 -I "$root/tests/fixtures/gtk_controls_measure.py" "$root/ui/tools/gen-gtk-themes.py" "$tk" "$scheme" "$dir/shot.ppm" "$dir/log" 2>"$dir/measure.err"
    [[ -s $dir/measure.err ]] && echo "FAIL: $tk $scheme: every control is measured [$(tail -n 1 "$dir/measure.err")]"
    [[ $3 == own ]] && command -v xdotool >/dev/null && clicks "$tk $scheme" "$dir/log" "$display"
  else
    echo "FAIL: $tk $scheme: the window is drawn [$(tail -n 1 "$dir/log")]"
  fi
  if grep -qiE 'theme pars|css.*(error|warning)|reported min' "$dir/log"; then
    echo "FAIL: $tk $scheme: no error in the stylesheet [$(grep -iE 'theme pars|css|reported min' "$dir/log" | head -n 1)]"
  else
    echo "PASS: $tk $scheme: no error in the stylesheet"
  fi
  kill "$app" "$xvfb" 2>/dev/null
  wait "$app" "$xvfb" 2>/dev/null
}
clicks() { # clicks <name> <log> <display>: the first switch answers at both ends of density.minHit, to a pixel, and not past them
  local x y h hit rows row before got=() want
  read -r x y _ h < <(awk '$1 == "AT" && $2 == "switch-on" { print $3, $4, $5, $6 }' "$2")
  hit=$(python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))["density"]["minHit"]["value"])' "$root/ui/tokens/tokens.json")
  rows=($((y - 2)) $((y + 1)) $((y + hit - 1)) $((y + hit + 1)))
  for row in "${rows[@]}"; do
    before=$(grep -c SWITCHED "$2")
    DISPLAY=$3 xdotool mousemove $((x + 18)) "$row" click 1
    sleep 0.4
    [[ $(grep -c SWITCHED "$2") == "$before" ]] && got+=(no) || got+=(yes)
  done
  want="no yes yes no"
  if [[ ${got[*]} == "$want" && $h == "$hit" ]]; then echo "PASS: $1: a switch answers on the $hit px of density.minHit, not outside"
  else echo "FAIL: $1: a switch answers on the $hit px of density.minHit, not outside [$h px high; above, first, last and under: ${got[*]}]"; fi
}

for tk in "${toolkits[@]}"; do
  for scheme in light dark contrast; do run "$tk" "$scheme" own >"$tmp/$tk-$scheme.out" 2>/dev/null & done
done
# In the session an application of GTK 4 has the theme and the sheet at once: together in the light appearance, and where the two differ.
if [[ " ${toolkits[*]} " == *" 4 "* ]]; then
  for scheme in together forced; do run 4 "$scheme" own >"$tmp/4-$scheme.out" 2>/dev/null & done
fi
run "${toolkits[0]}" light stock >"$tmp/stock.out" 2>/dev/null &
wait
cat "$tmp"/?*-*.out
if grep -q 'FAIL: .*a switch that is off' "$tmp/stock.out"; then echo "PASS: the measure tells GTK's own switch from Grassfield's"
else echo "FAIL: the measure tells GTK's own switch from Grassfield's [$(grep 'switch that is off' "$tmp/stock.out")]"; fi
! grep -q '^FAIL' "$tmp"/?*-*.out && grep -q 'FAIL: .*a switch that is off' "$tmp/stock.out"
