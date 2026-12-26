#!/usr/bin/env bash
# Text Size (Accessibility > Display) reaches Qt applications from elsewhere (docs/specs/system-dialogs.md, A8-15): the session's Qt
# platform theme gives the base theme's fonts multiplied by the Settings portal's text-scaling-factor, at the start and live, menus
# included; a value that is no text size changes nothing. The real plugin in a real Qt Widgets application, offscreen, GTK (the base
# theme) on a Broadway display of its own, the portal a stand-in on a private bus. SKIPs without the tools.
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
for c in cmake g++ broadwayd dbus-run-session pkg-config; do command -v "$c" >/dev/null || { echo "SKIP: qt_text_size: $c is not installed"; exit 0; }; done
python3 -c 'import dbus, gi' 2>/dev/null || { echo "SKIP: qt_text_size: python-dbus or PyGObject is not installed"; exit 0; }
private=()
for m in QtGui QtCore; do for d in /usr/include/qt6/"$m"/[0-9]*; do [[ -d $d ]] && private+=(-I"$d" -I"$d/$m"); done; done
((${#private[@]})) || { echo "SKIP: qt_text_size: Qt's private headers are not installed"; exit 0; }
tmp=$(mktemp -d /tmp/gf-textsize.XXXXXX)
bway=""
cleanup() { [[ -n $bway ]] && kill "$bway" 2>/dev/null; rm -rf "$tmp"; }
trap cleanup EXIT
fails=0
pass() { echo "PASS: qt_text_size: $1"; }
fail() { echo "FAIL: qt_text_size: $1"; fails=1; }
cmake -S "$root/packaging/qt-platform-theme" -B "$tmp/b" >"$tmp/cmake.log" 2>&1 && cmake --build "$tmp/b" >>"$tmp/cmake.log" 2>&1 ||
  { tail -20 "$tmp/cmake.log"; fail "the plugin builds"; exit 1; }
plugin=$(find "$tmp/b" -name '*.so' | head -n 1)
# shellcheck disable=SC2046  # pkg-config's flags are words
g++ -std=c++20 -fPIC "$root/tests/fixtures/qt-text-size/probe.cpp" -o "$tmp/probe" $(pkg-config --cflags --libs Qt6Widgets) "${private[@]}" ||
  { fail "the probe builds"; exit 1; }
mkdir -m 700 "$tmp/rt" "$tmp/home"
export HOME=$tmp/home XDG_RUNTIME_DIR=$tmp/rt GDK_BACKEND=broadway BROADWAY_DISPLAY=:$((RANDOM % 80 + 10)) NO_AT_BRIDGE=1
unset DISPLAY WAYLAND_DISPLAY
broadwayd "$BROADWAY_DISPLAY" >"$tmp/broadway.log" 2>&1 &
bway=$!
sleep 1
sizes() { # <text size at the start> <text size announced later> <limit, ms>: the probe's lines
  rm -f "$tmp/go"
  # shellcheck disable=SC2016  # the inner shell's own variables
  dbus-run-session -- bash -c '
    python3 "$1/tests/fixtures/qt-text-size/portal.py" "$2" "$3" "$5/go" >"$5/portal" &
    p=$!
    for _ in $(seq 100); do grep -q ready "$5/portal" && break; sleep 0.1; done
    QT_QPA_PLATFORM=offscreen QT_QPA_PLATFORMTHEME=xdgdesktopportal timeout 40 "$5/probe" "$6" "$4" 2>/dev/null |
      while read -r line; do echo "$line"; : >"$5/go"; done
    kill "$p"' _ "$root" "$1" "$2" "$3" "$tmp" "$plugin" 2>/dev/null
}
field() { sed -n "s/^$2 .*$3=\([0-9.]*\).*/\1/p" <<<"$1"; }
out=$(sizes 1.0 1.3 20000)
plain=$(field "$out" start app)
[[ -n $plain ]] || { fail "the probe ran: $out"; exit 1; }
want=$(python3 -c 'import sys; print("%.2f" % (float(sys.argv[1]) * 1.3))' "$plain")
for part in app label button menu; do
  got=$(field "$out" after "$part")
  [[ $got == "$want" ]] && pass "130 % while the app runs: its $part text grows ($plain to $got)" || fail "130 % while the app runs: $part: $plain, then '$got', want $want"
done
(($(field "$out" after height) > $(field "$out" start height))) && pass "its buttons grow with it" || fail "its buttons did not grow: $out"
out=$(sizes 1.3 1.0 20000)
got="$(field "$out" start label) $(field "$out" after label)"
[[ $got == "$want $plain" ]] && pass "an app started at 130 %, then 100 %" || fail "an app started at 130 %, then 100 %: '$got', want '$want $plain'"
out=$(sizes 9 0.1 4000)
got="$(field "$out" start label) $(field "$out" end label)"
[[ $got == "$plain $plain" ]] && pass "a value that is no text size changes nothing" || fail "a value that is no text size: '$got'"
exit "$fails"
