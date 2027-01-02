#!/usr/bin/env bash
# The Qt widget style (ADR-0129, packaging/qt-platform-theme/style; docs/specs/system-dialogs.md AP6c), rendered by a real Qt Widgets application
# (tests/fixtures/qt-controls) under the session's platform theme, with a stand-in Settings portal on a private bus and a scratch Xvfb display each:
#   S  shapes: light, dark and both with Increase Contrast, at 1, 1.25 and 2: the sizes, radii, colours and positions of the buttons, check boxes, radio
#      buttons, fields, sliders, dials, progress bars, scroll bars, selections, tabs and menus are those of ui/tokens/tokens.json, and each side is on a
#      device pixel (tests/fixtures/qt-controls/measure.py). The control: Fusion, Qt's own style, fails the same measure. French at 1.25 draws the same
#      controls; right to left, the box of a check box, the lines, the thumbs, the scroll bars and the names are on their side, and each thumb where it
#      answers the pointer. A name on several lines is whole in its row. From the selection of a KDE colour scheme, each accent has its own line.
#   L  live: what the portal announces while the application runs gives the same picture as an application started with it: dark, another accent, Increase
#      Contrast, and back; Text Size makes the controls grow. With Reduce Motion a wait stands still, without it it moves.
#   R  the keyboard's ring: control.focusOutline thick, control.focusGap outside the control, for the Tab key and not for the mouse, but round a field of
#      text for both; whole at the edge of a window, nearer to the control; the same in a panel that closes by itself, and back where it was opened from; inside a control the application paints, and on the
#      current row of a tree. The access letters while Alt is held, in the window and its menu, as the screen shows them.
#   C  which style: the session's is ours; the one the user names (QT_STYLE_OVERRIDE, -style) stays; outside the session it is not loaded; where it is not
#      installed, or built for a later Qt, or not a plugin at all, the application has Fusion, ends well and says nothing about it.
#   K  a KDE application that asks KDE for its style (tests/fixtures/kde-style-probe): ours by the kdeglobals of the session's configuration directory
#      (packaging/xdg-config/kdeglobals), not without it; the user's own kdeglobals, the application's own setting, a style named in its code and
#      QT_STYLE_OVERRIDE win; nothing is written in the user's home.
# Needs Xvfb, cmake, ninja, g++, pkg-config with Qt 6 (Widgets and the private QtGui headers of the platform theme), dbus-run-session, python3 with PyGObject,
# and Qt's gtk3 and xdgdesktopportal platform themes: a SKIP without them. K is a SKIP without KDE Frameworks 6 (KConfigWidgets).
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
fail=0
pass() { echo "PASS: $1"; }
bad() { echo "FAIL: $1"; fail=1; }
check() { local desc=$1; shift; if "$@"; then pass "$desc"; else bad "$desc"; fi; }
for tool in Xvfb cmake ninja g++ pkg-config dbus-run-session python3; do
  command -v "$tool" >/dev/null || { echo "SKIP: qt_controls needs $tool"; exit 0; }
done
pkg-config --exists Qt6Widgets 2>/dev/null || { echo "SKIP: qt_controls needs Qt 6 Widgets and its headers"; exit 0; }
compgen -G "/usr/include/qt6/QtGui/$(pkg-config --modversion Qt6Gui)/QtGui/qpa" >/dev/null || { echo "SKIP: qt_controls needs Qt's private headers"; exit 0; }
plugins=$(pkg-config --variable=plugindir Qt6Core 2>/dev/null)
[[ -n $plugins ]] || plugins=/usr/lib/qt6/plugins
for theme in libqgtk3.so libqxdgdesktopportal.so; do
  [[ -e $plugins/platformthemes/$theme ]] || { echo "SKIP: qt_controls needs Qt's $theme"; exit 0; }
done
python3 -I -c 'import gi; gi.require_version("Gio", "2.0"); from gi.repository import Gio' 2>/dev/null || { echo "SKIP: qt_controls needs PyGObject"; exit 0; }
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/qt-controls.XXXXXX") && [[ -d $tmp ]] || exit 1
trap 'kill $(jobs -p) 2>/dev/null; wait 2>/dev/null; rm -rf "$tmp"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# --- builds ------------------------------------------------------------------------------------------------------------------
build=$root/.dev/qt-controls-build
if ! { cmake -S "$root/packaging/qt-platform-theme" -B "$build" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr >"$tmp/cmake.log" 2>&1 \
  && cmake --build "$build" -j 3 >>"$tmp/cmake.log" 2>&1; }; then tail -n 20 "$tmp/cmake.log"; echo "FAIL: the platform theme and the style build"; exit 1; fi
pass "the platform theme and the style build"
"$root/tests/fixtures/build.sh" qt-controls >"$tmp/fixture.log" 2>&1 || { tail -n 20 "$tmp/fixture.log"; echo "FAIL: the application with the controls builds"; exit 1; }
app=$root/.dev/build/qt-controls
mkdir -p "$tmp/own/platformthemes" "$tmp/own/styles" "$tmp/bare/platformthemes" "$tmp/fonts"
cp "$build/libgrassfield-qt-theme.so" "$tmp/own/platformthemes/"
cp "$build/libgrassfield-qt-theme.so" "$tmp/bare/platformthemes/"
cp "$build/style/libgrassfield-qt-style.so" "$tmp/own/styles/"
printf '%s\n' '<?xml version="1.0"?><!DOCTYPE fontconfig SYSTEM "fonts.dtd">' \
  "<fontconfig><include ignore_missing=\"yes\">/etc/fonts/fonts.conf</include><dir>$root/ui/Grassfield/Ui/fonts</dir><cachedir>$tmp/fonts/cache</cachedir></fontconfig>" >"$tmp/fonts/fonts.conf"

# What every scene begins with: the portal, and the words its script uses. $dir, $app, $tmp, $root, $settings and $script come from scene().
cat >"$tmp/scene.sh" <<'SCENE'
mkfifo "$dir/portal" "$dir/actions"
exec 7<>"$dir/portal" 8<>"$dir/actions"
# shellcheck disable=SC2086  # words
python3 -I "$root/tests/fixtures/qt-controls/portal.py" $settings <"$dir/portal" >"$dir/portal.log" 2>&1 7>&- 8>&- &
portal=$!
wait_for() { local n; for n in $(seq 200); do grep -q "$1" "$2" 2>/dev/null && return 0; sleep 0.1; done; echo "no answer: $1"; return 1; }
# The portal says that something changed.
announce() { echo "$1" >&7; sleep 0.7; }
# The application with the controls, kept; what it is told to do, and the answer to wait for.
start() { "$app" "$dir" --stay "$@" <"$dir/actions" >"$dir/app.log" 2>"$dir/app.err" 7>&- 8>&- & running=$!; wait_for '^DONE' "$dir/app.log"; }
act() { echo "$1" >&8; [[ -z ${2:-} ]] || wait_for "$2" "$dir/app.log"; }
finish() { act quit; wait "$running"; }
wait_for ready "$dir/portal.log"
eval "$script"
kill "$portal" 2>/dev/null
SCENE
# scene <name> <settings of the portal> <script> [NAME=value...]: the script, in a session of its own; its output is $tmp/<name>/log.
scene() {
  local dir=$tmp/$1 settings=$2 script=$3 xvfb
  shift 3
  mkdir -p "$dir/home/.config/gtk-3.0" "$dir/run"
  chmod 700 "$dir/run"
  printf '[Settings]\ngtk-font-name=Grassfield Sans 10\n' >"$dir/home/.config/gtk-3.0/settings.ini"
  exec 5>"$dir/display"
  Xvfb -displayfd 5 -screen 0 1600x1200x24 -nolisten tcp >"$dir/xvfb.log" 2>&1 &
  xvfb=$!
  for _ in $(seq 100); do [[ -s $dir/display ]] && break; sleep 0.1; done
  env -i PATH="$PATH" HOME="$dir/home" XDG_CONFIG_HOME="$dir/home/.config" XDG_RUNTIME_DIR="$dir/run" XDG_DATA_DIRS=/usr/share XDG_CONFIG_DIRS=/etc/xdg \
    DISPLAY=":$(head -n 1 "$dir/display")" GDK_BACKEND=x11 NO_AT_BRIDGE=1 LC_ALL=C.UTF-8 FONTCONFIG_FILE="$tmp/fonts/fonts.conf" QT_QPA_PLATFORM=xcb \
    QT_QPA_PLATFORMTHEME=xdgdesktopportal QT_FORCE_STDERR_LOGGING=1 XDG_CURRENT_DESKTOP=Grassfield:Hyprland QT_PLUGIN_PATH="$tmp/own" \
    dir="$dir" app="$app" tmp="$tmp" root="$root" settings="$settings" script="$script" "$@" \
    timeout 60 dbus-run-session -- bash "$tmp/scene.sh" >"$dir/log" 2>"$dir/err" 5>&-
  kill "$xvfb" 2>/dev/null
  wait "$xvfb" 2>/dev/null
}
measure() { python3 -I "$root/tests/fixtures/qt-controls/measure.py" "$root/ui/tools/gen-gtk-themes.py" "$@"; }
# No more than three scenes at once.
started=0
slot() { ((started++ < 3)) || wait -n; }

# --- S, and the pictures of L and R ----------------------------------------------------------------------------------------------
declare -A portal=([light]="color-scheme=2" [dark]="color-scheme=1" [contrast]="color-scheme=2 contrast=1" [contrast-dark]="color-scheme=1 contrast=1")
# shellcheck disable=SC2016  # the scenes' own variables, here and below
plain='"$app" "$dir" buttons fields ranges views groups menu'
# shellcheck disable=SC2016
mirrored='"$app" "$dir" --rtl buttons ranges views'
# shellcheck disable=SC2016
accents='"$app" "$dir" accents rows'
# shellcheck disable=SC2016
two='"$app" "$dir" buttons groups'
live='start buttons groups
  announce "color-scheme=1 accent=27723F"; act "grab dark" "GRABBED dark"
  announce accent=709FFD; act "grab blue" "GRABBED blue"
  announce contrast=1; act "grab contrast" "GRABBED contrast"
  announce "color-scheme=2 contrast=0 accent=27723F"; act "grab back" "GRABBED back"
  announce text-scale=1.3; act "grab large" "GRABBED large"; finish'
wait='start ranges; act "grab one" "GRABBED one"; sleep 0.3; act "grab two" "GRABBED two"; finish'
focus='start buttons fields edge
  act "tab push-on"; sleep 0.2; act "grab tab" "GRABBED tab"
  act "click push"; sleep 0.2; act "grab click" "GRABBED click"
  act "click edit-empty"; sleep 0.2; act "grab typed" "GRABBED typed"
  act "tab edit-edge"; sleep 0.2; act "grab edge" "GRABBED edge"; finish'
# The keys as the window system sends them, and what is then on the screen.
letters='start window; act "screen rest" "GRABBED rest"
  act "press Alt"; sleep 0.3; act "screen held" "GRABBED held"
  act "press Alt+F"; sleep 0.4; act "screen open" "GRABBED open"
  act "release Alt"; sleep 0.3; act "screen let" "GRABBED let"
  act "press Alt"; sleep 0.3; act "screen again" "GRABBED again"
  act "release Alt"; sleep 0.3; act "screen last" "GRABBED last"; finish'
keys='start keys; act "click opener"; sleep 0.2; act "grab mouse" "GRABBED mouse"
  act "key Tab"; sleep 0.2; act "grab own" "GRABBED own"
  act "key Tab"; sleep 0.2; act "key Ctrl+Down"; sleep 0.2; act "grab down" "GRABBED down"
  act "key Shift+Down"; sleep 0.2; act "grab chosen" "GRABBED chosen"
  act "key Shift+Tab"; act "key Shift+Tab"; sleep 0.2; act "grab opener" "GRABBED opener"
  act "click own"; sleep 0.2; act "grab clicked" "GRABBED clicked"; act "key Shift+Tab"
  act "key Space"; sleep 0.4; act "key Tab"; sleep 0.2; act "grab push" "GRABBED push"
  act "key Tab"; sleep 0.2; act "grab check" "GRABBED check"
  act "key Tab"; act "key Space"; sleep 0.4; act "grab list" "GRABBED list"
  act "key Escape"; sleep 0.4; act "grab back" "GRABBED back"
  act "key Tab"; sleep 0.2; act "grab last" "GRABBED last"
  act "key Escape"; sleep 0.4; act "grab closed" "GRABBED closed"
  act "key Space"; sleep 0.4; act "key Tab"; sleep 0.2; act "click panel-check"; sleep 0.2; act "key Escape"; sleep 0.4; act "grab again" "GRABBED again"; finish'
# What a KDE colour scheme gives an application, for each accent in both appearances.
python3 -I - "$root/ui/tools/gen-gtk-themes.py" >"$tmp/palettes" <<'PYTHON'
import importlib.util
import sys
spec = importlib.util.spec_from_file_location("gen", sys.argv[1])
gen = importlib.util.module_from_spec(spec)
spec.loader.exec_module(gen)
tokens = gen.load()
for name in gen.accent_names(tokens):
    for dark in (False, True):
        p = gen.palette(tokens, name, dark)
        print(f"{name}-{'dark' if dark else 'light'}", p["groundWindow"], p["ink"], p["selection"], p["selectionText"], p["selection"])
PYTHON
for scheme in light dark contrast contrast-dark; do
  for scale in 1 1.25 2; do slot; scene "S-$scheme-$scale" "${portal[$scheme]}" "$plain" QT_SCALE_FACTOR=$scale & done
done
slot; scene S-fusion "${portal[light]}" "$plain" QT_STYLE_OVERRIDE=Fusion &
slot; scene S-french "${portal[light]}" "$plain --french" QT_SCALE_FACTOR=1.25 &
slot; scene S-mirrored "${portal[light]}" "$mirrored" &
slot; scene S-accents "${portal[light]}" "$accents" QT_CONTROLS_PALETTES="$tmp/palettes" &
slot; scene L-blue "color-scheme=1 accent=709FFD" "$two" &
slot; scene L-blue-contrast "color-scheme=1 accent=709FFD contrast=1" "$two" &
slot; scene L "${portal[light]}" "$live" &
slot; scene L-moving "${portal[light]}" "$wait" &
slot; scene L-still "${portal[light]} reduced-motion=1" "$wait" &
for scale in 1 1.25 2; do slot; scene "R-$scale" "${portal[light]}" "$focus" QT_SCALE_FACTOR=$scale & done
for scale in 1 1.25 2; do slot; scene "R-keys-$scale" "${portal[dark]}" "$keys" QT_SCALE_FACTOR=$scale & done
slot; scene R-letters "${portal[light]}" "$letters" &
wait
for scheme in light dark contrast contrast-dark; do
  for scale in 1 1.25 2; do
    d=$tmp/S-$scheme-$scale
    if grep -q '^DONE' "$d/log"; then measure "$scheme" "$d" "$d/log" || fail=1; else bad "$scheme $scale: the controls are drawn [$(tail -n 1 "$d/err")]"; fi
  done
done
measure light "$tmp/S-fusion" "$tmp/S-fusion/log" >"$tmp/fusion.out"
check "the measure tells Qt's own style from Grassfield's [$(grep -c '^FAIL' "$tmp/fusion.out") differences]" test "$(grep -c '^FAIL' "$tmp/fusion.out")" -gt 15
out=$(measure light "$tmp/S-french" "$tmp/S-french/log"); rc=$?
check "in French at 1.25 the controls keep their shapes [$(grep -m 1 '^FAIL' <<<"$out")]" test "$rc" = 0
measure light "$tmp/S-mirrored" "$tmp/S-mirrored/log" mirrored || fail=1
measure light "$tmp/S-accents" "$tmp/S-accents/log" accents || fail=1
measure light "$tmp/S-accents" "$tmp/S-accents/log" rows || fail=1
# The text of a control is whole while the control is no smaller than it asks to be.
cat >"$tmp/small.py" <<'PYTHON'
import sys
for log in sys.argv[1:]:
    hint, at = {}, {}
    for w in (line.split() for line in open(log)):
        if w[:1] == ["HINT"]:
            hint[w[1], w[2]] = int(w[3]), int(w[4])
        elif w[:1] == ["AT"]:
            at[w[1], w[2]] = int(w[5]), int(w[6])
    for name, (w, h) in hint.items():
        if name[0] in ("buttons", "fields") and name[1] != "text" and (at[name][0] < w or at[name][1] < h):
            print(name[1], end=" ")
PYTHON
small=$(python3 -I "$tmp/small.py" "$tmp/S-french/log" "$tmp/S-light-1/log")
check "no control of the pages is smaller than it asks to be [$small]" test -z "$small"

# --- L -------------------------------------------------------------------------------------------------------------------------
same() { [[ -s $1 && -s $2 ]] && cmp -s "$1" "$2"; }
differ() { [[ -s $1 && -s $2 ]] && ! cmp -s "$1" "$2"; }
for page in buttons groups; do
  check "live, $page: dark is what a start in dark draws" same "$tmp/L/$page-dark.ppm" "$tmp/S-dark-1/$page.ppm"
  check "live, $page: so is another accent" same "$tmp/L/$page-blue.ppm" "$tmp/L-blue/$page.ppm"
  check "live, $page: so is Increase Contrast" same "$tmp/L/$page-contrast.ppm" "$tmp/L-blue-contrast/$page.ppm"
  check "live, $page: and back to the first picture" same "$tmp/L/$page-back.ppm" "$tmp/L/$page.ppm"
done
hint() { sed -n "s/^HINT $1 $2 \([0-9]*\) .*/\1/p" "$tmp/L/app.log"; }
for control in "buttons push" "buttons check-on" "groups tabs-documents"; do
  read -r page name <<<"$control"
  before=$(hint "$page" "$name") after=$(hint "$page-large" "$name")
  check "live: at 130 % $name grows with its text [$before to $after px]" test "${after:-0}" -gt "${before:-0}"
done
check "a wait moves" differ "$tmp/L-moving/ranges-one.ppm" "$tmp/L-moving/ranges-two.ppm"
printf '#include <QtCore/qnamespace.h>\nint main() { return int(Qt::MotionPreference::ReducedMotion); }\n' >"$tmp/motion.cpp"
# shellcheck disable=SC2046  # pkg-config's flags are words
if g++ -std=c++20 -fPIC -fsyntax-only $(pkg-config --cflags Qt6Core) "$tmp/motion.cpp" 2>/dev/null; then
  check "with Reduce Motion it stands still" same "$tmp/L-still/ranges-one.ppm" "$tmp/L-still/ranges-two.ppm"
else
  echo "SKIP: qt_controls: Reduce Motion, which Qt tells an application from Qt 6.12 on"
fi

# --- R -------------------------------------------------------------------------------------------------------------------------
for scale in 1 1.25 2; do
  d=$tmp/R-$scale
  for case in "buttons-tab push-on yes" "buttons-click push no" "buttons-click push-on no" "fields-typed edit-empty yes" "edge-edge edit-edge whole"; do
    read -r page control shown <<<"$case"
    grep -E "^(PAGE|AT) $page " "$d/app.log" >"$d/$page.log"
    measure light "$d" "$d/$page.log" ring "$control" "$shown" || fail=1
  done
done
# One page of a scene with --stay, as a log of its own.
only() { grep -hE "^(PAGE|AT) ($2) " "$1/app.log"; }
for scale in 1 1.25 2; do
  d=$tmp/R-keys-$scale
  while read -r page mode control shown; do
    only "$d" "$page" >"$d/one.log"
    measure dark "$d" "$d/one.log" "$mode" "$control" "$shown" | sed "s/: dark /: $page, dark /" || fail=1
  done <<'CASES'
keys-mouse ring opener no
keys-mouse inside own no
keys-own inside own yes
keys-down inside own no
keys-down row columns:0 no
keys-down row columns:1 yes
keys-chosen row columns:1 no
keys-chosen row columns:2 chosen
keys-opener ring opener yes
keys-clicked inside own no
panel-push ring panel-push yes
panel-check ring panel-push no
panel-check ring panel-check yes
panel-list ring panel-combo yes
panel-back ring panel-check no
panel-back ring panel-combo yes
panel-last ring panel-combo no
panel-last inside panel-own yes
keys-closed ring opener yes
keys-again ring opener yes
CASES
done
# Alt shows the letters of the window and of its menu, and takes them back from both; with a menu open it closes it, as Qt has it.
d=$tmp/R-letters
while read -r from to control other; do
  only "$d" "screen-$from|screen-$to" >"$d/one.log"
  measure light "$d" "$d/one.log" changed "$control" "screen-$to" "$other" || fail=1
done <<'CASES'
rest held menubar yes
open let menubar yes
open let file yes
let again menubar yes
rest last menubar no
CASES

# --- C -------------------------------------------------------------------------------------------------------------------------
# Plugins that cannot be used: one marked as built for the next minor release of Qt, and a file that is no plugin.
mkdir -p "$tmp/later/platformthemes" "$tmp/later/styles" "$tmp/broken/platformthemes" "$tmp/broken/styles"
cp "$tmp/bare/platformthemes/"* "$tmp/later/platformthemes/"
cp "$tmp/bare/platformthemes/"* "$tmp/broken/platformthemes/"
cat >"$tmp/later.py" <<'PYTHON'
# Qt's note in a plugin (qplugin.h, QPluginMetaData::ElfNoteHeader): its name, its own version, Qt's major and minor version, the kind of build.
import sys
data = bytearray(open(sys.argv[1], "rb").read())
at = data.find(b"qt-project!\0")
if at < 0 or data[at + 13] != 6:
    sys.exit("no note of Qt in the plugin")
data[at + 14] += 1
open(sys.argv[2], "wb").write(data)
PYTHON
python3 -I "$tmp/later.py" "$tmp/own/styles/libgrassfield-qt-style.so" "$tmp/later/styles/libgrassfield-qt-style.so" || bad "a plugin of a later Qt is made"
head -c 6000 /dev/urandom >"$tmp/broken/styles/libgrassfield-qt-style.so"
count=0
style() { # style <what> <wanted> <script> [NAME=value...]: one start of the application
  local what=$1 want=$2 script=$3 d got end said
  shift 3
  d=$tmp/C-$((++count))
  scene "C-$count" "${portal[light]}" "$script; echo ENDED \$?" "$@"
  got=$(sed -n 's/^STYLE //p' "$d/log") end=$(grep ENDED "$d/log") said=$(grep -vE '^dbus-daemon|^grassfield\.platformtheme' "$d/err" | grep -ciE 'style|plugin|grassfield')
  check "$what: $want [$got, $end, $said lines about it]" test "$got:$end:$said" = "$want:ENDED 0:0"
}
# shellcheck disable=SC2016
run='"$app" "$dir" menu'
style "the session's style" grassfield "$run"
style "QT_STYLE_OVERRIDE stays the user's" fusion "$run" QT_STYLE_OVERRIDE=Fusion
style "so does -style" fusion "$run -style fusion"
style "another platform theme does not load it" fusion "$run" QT_QPA_PLATFORMTHEME=gtk3
style "another desktop does not either" fusion "$run" XDG_CURRENT_DESKTOP=GNOME
style "not installed" fusion "$run" QT_PLUGIN_PATH="$tmp/bare"
style "built for a later Qt" fusion "$run" QT_PLUGIN_PATH="$tmp/later"
style "no plugin at all" fusion "$run" QT_PLUGIN_PATH="$tmp/broken"

# --- K -------------------------------------------------------------------------------------------------------------------------
if [[ ! -e /usr/include/KF6/KConfigWidgets/KStyleManager ]]; then
  echo "SKIP: qt_controls: KDE's style, no KDE Frameworks 6 (KConfigWidgets)"
  exit "$fail"
fi
"$root/tests/fixtures/build.sh" kde-style-probe >"$tmp/kde.log" 2>&1 || { tail -n 20 "$tmp/kde.log"; bad "the KDE application builds"; exit 1; }
probe=$root/.dev/build/kde-style-probe
mkdir -p "$tmp/session"
cp "$root/packaging/xdg-config/kdeglobals" "$tmp/session/"
# What KDE applies when nothing names a style is Breeze. On a computer without it, the style Qt has found stays: ours, or Fusion where ours is missing.
unnamed=grassfield fallback=fusion
[[ -e $plugins/styles/breeze6.so ]] && unnamed=breeze fallback=breeze
# What a GTK or a Qt process keeps for itself whatever the style.
held() { grep -vE '/(dconf|fontconfig|QtProject|qtshadercache)' "$1"; }
kde() { # kde <what> <wanted> <script before it> [NAME=value...]
  local what=$1 want=$2 before=$3 d got
  shift 3
  d=$tmp/K-$((++count))
  # shellcheck disable=SC2016
  scene "K-$count" "${portal[light]}" "$before"'
    find "$dir/home" -type f -exec md5sum {} + | sort -k 2 >"$dir/before"
    "$probe" $words; echo ENDED $?
    find "$dir/home" -type f -exec md5sum {} + | sort -k 2 >"$dir/after"' probe="$probe" XDG_CONFIG_DIRS="$tmp/session:/etc/xdg" "$@"
  got=$(sed -n 's/^AFTER //p' "$d/log")
  check "a KDE application, $what: $want [$got]" test "$got:$(grep ENDED "$d/log")" = "$want:ENDED 0"
  check "a KDE application, $what: nothing is written in the user's home [$(diff <(held "$d/before") <(held "$d/after") | tr '\n' ' ')]" cmp -s <(held "$d/before") <(held "$d/after")
}
kde "the session's configuration names ours" grassfield :
said=$(grep -E '^(PAGES|SIDE|THIN)' "$tmp/K-$count/log" | tr '\n' ' ')
check "what KDE leaves to the style: the pages of its settings in the regular weight and whole in their list, a thin line for Dolphin's status text [$said]" \
  test "$said" = "PAGES regular SIDE 0 THIN 1 "
kde "without it KDE takes its own where it is installed, the reason of the file" "$unnamed" : XDG_CONFIG_DIRS=/etc/xdg
# shellcheck disable=SC2016
kde "the user's own kdeglobals wins" fusion 'printf "[KDE]\nwidgetStyle=Fusion\n" >"$dir/home/.config/kdeglobals"'
# shellcheck disable=SC2016
kde "and so does the choice made in the application" fusion 'printf "[KDE]\nwidgetStyle=Fusion\n" >"$dir/home/.config/kde-style-proberc"'
kde "and the style the application names in its code" fusion : words="--set fusion"
kde "and QT_STYLE_OVERRIDE" fusion : QT_STYLE_OVERRIDE=Fusion
kde "without the style it ends well" "$fallback" : QT_PLUGIN_PATH="$tmp/bare"
exit "$fail"
