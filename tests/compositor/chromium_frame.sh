#!/usr/bin/env bash
# L1 nested scenario (P9c, ADR-0015 amendment 2026-12-09): a Chromium browser window has one set of controls, top left, in
# both of its title bar modes. Omarchy 4.6 puts every Chromium-family profile on "Use system title bar and borders"
# (browser.custom_chrome_frame false), and the class rule that withheld the plugin's capsule left it with none.
#
# Usage: tests/compositor/chromium_frame.sh [--looks "dark light"] [--shots DIR]
#   --looks   the appearances to run in (the dev settings file's `appearance`, pushed by the shell to the plugin, as
#             chrome.sh does; restored at exit). Default: the session's own, not changed.
#   --shots   where the captures of the window's top band go (default .dev/chromium-frame).
# NESTED only, bare: needs scripts/dev/nested-up.sh with the plugin and its private bus. Chromium starts through
# scripts/dev/isolated.sh on the private bus and the nested socket, with a throwaway --user-data-dir under .dev/ whose
# Default/Preferences holds custom_chrome_frame (the key omarchy-install-chromium-system-title-bar writes), offline (a dead
# proxy, its background networking, component updater and sync off). hyprctl only through scripts/nestctl; captures with
# grim. Positions are logical and the captures device pixels: the output's scale is read and applied (run it again after
# `nested-up.sh --ref-scale 1.25`).
#
# Per appearance, per mode (custom_chrome_frame false, then true):
#   W  protocol  the browser's xdg-decoration request (WAYLAND_DEBUG=client): set_mode(2) on its system title bar,
#                set_mode(1) on its own frame. If this ever fails, the plugin's rule rests on a fact that changed.
#   K  SESSION   the window carries the mark grassfield-csd-chrome (rule gf-csd-chrome)
#   K0 order     the plugin's first decoration read (at window.open, its DEBUG line in the nested Hyprland's log) already saw
#                the mark: the rule runs before the plugin's first read, so no wrong bar is shown first
#   T  PLUGIN    grassfield-client-chrome: absent on the system title bar, present on its own frame
#   S  PLUGIN    the plugin's strip above the window: present on the system title bar, absent on its own frame
#   V  visual    a capture of the top band (<shots>/chromium-<mode>-<look>-<scale>.png). The script cannot judge a picture:
#                it prints "visual NOT verified" with the path.
# Picture in picture (P9c, core csdChrome: no app id, the browser's connection), in English in both modes and in French: W
# set_mode(1) for its own toplevel, K no app id and no rule's mark, its title localized in French, K0, T the client-chrome tag,
# S no plugin strip (its own close and back-to-tab buttons are its one set), V a capture.
# Not pinned here, measured once by hand (ADR-0015 amendment 2026-12-09): a window.open popup, detached DevTools and the Task
# Manager ask server_side in both modes and get the capsule, one set.
# Negative control (the checks can fail): a Chromium --app window (class chrome-<site>-<profile>) is not marked and keeps
# the strip (and the --app window is not given the client-chrome tag).
# Exit: 0 PASS (every automatic check; the captures still need a look), 1 FAIL, 2 usage or environment error.
set -uo pipefail

root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
dev=$root/.dev
out=${CF_OUTPUT:-GF-REF}
looks="" shots=""
while [[ $# -gt 0 ]]; do
  case $1 in
    --looks) looks=${2:?--looks needs a list}; shift ;;
    --shots) shots=${2:?--shots needs a directory}; shift ;;
    *) echo "chromium_frame: unknown option $1" >&2; exit 2 ;;
  esac
  shift
done

# shellcheck source=../../scripts/dev/pidfile.sh
. "$root/scripts/dev/pidfile.sh"
# shellcheck source=titlebar_geometry.sh
. "$root/tests/compositor/titlebar_geometry.sh" || exit 2
dev_nested_target "$dev" || exit 2
sock=$DEV_NESTED_SOCK sig=$DEV_NESTED_SIG hypr_pid=$DEV_NESTED_PID
main=$(cat "$dev/main.instance" 2>/dev/null || true)
if [[ -z $sock || -z $sig || -z $hypr_pid ]] || ! kill -0 "$hypr_pid" 2>/dev/null; then
  echo "chromium_frame: no nested instance (run scripts/dev/nested-up.sh)" >&2
  exit 2
fi
if [[ $sig == "$main" || $sig == "${HYPRLAND_INSTANCE_SIGNATURE:-}" || $sock == "${WAYLAND_DISPLAY:-}" ]]; then
  echo "chromium_frame: refusing: recorded nested instance is the main session" >&2
  exit 2
fi
bus=$(cat "$dev/bus.address" 2>/dev/null || true)
case $bus in
  unix:path=/tmp/dbus-*) ;;
  *) echo "chromium_frame: no private bus (.dev/bus.address; nested-up.sh starts it)" >&2; exit 2 ;;
esac
command -v chromium >/dev/null || { echo "chromium_frame: chromium is not installed" >&2; exit 2; }

work=$dev/chromium-frame
shots=${shots:-$work}
rm -rf "$work" "$dev/isolated/cf-chromium"
mkdir -p "$work" "$shots"
dead_proxy=127.0.0.1:9
log=$work/run-$(date +%Y%m%d-%H%M%S).log
say() { printf '%s %s\n' "$(date '+%H:%M:%S')" "$*" | tee -a "$log"; }
ctl() { timeout 10 "$root/scripts/nestctl" "$@"; }
# A client on the nested socket and the private bus, isolated: <name> <client log> <command...>
client_run() {
  local name=$1 clog=$2 p=http://$dead_proxy; shift 2
  http_proxy=$p https_proxy=$p all_proxy=$p HTTP_PROXY=$p HTTPS_PROXY=$p ALL_PROXY=$p no_proxy='' NO_PROXY='' \
    WAYLAND_DEBUG=client WAYLAND_DISPLAY=$sock DBUS_SESSION_BUS_ADDRESS=$bus \
    setsid "$root/scripts/dev/isolated.sh" --name "cf-$name" -- "$@" >"$clog" 2>&1 </dev/null &
  echo $!
}

read -r mon_x mon_y mon_w mon_h mon_scale < <(ctl monitors -j | jq -r --arg o "$out" \
  '.[] | select(.name == $o) | "\(.x) \(.y) \((.width / .scale) | floor) \((.height / .scale) | floor) \(.scale)"')
[[ -n ${mon_w:-} ]] || { echo "chromium_frame: output $out not found" >&2; exit 2; }
ctl -j plugin list | jq -e '[.[]? | select(.name == "grassfield-compositor")] | length > 0' >/dev/null \
  || { echo "chromium_frame: the plugin is not loaded" >&2; exit 2; }

settings_file=$dev/config/grassfield.json
settings_backup=$work/settings.backup
had_settings=0
[[ -f $settings_file ]] && { cp "$settings_file" "$settings_backup"; had_settings=1; }
pids=()
cleanup() {
  local p
  for p in "${pids[@]}"; do pkill -P "$p" 2>/dev/null; kill "$p" 2>/dev/null; done
  pkill -f -- "--user-data-dir=$work/profile-" 2>/dev/null
  if [[ -n $looks ]]; then
    if ((had_settings)); then cp "$settings_backup" "$settings_file"; else rm -f "$settings_file"; fi
  fi
}
trap cleanup EXIT

fail=0 visual=()
check() { if [[ $2 == 0 ]]; then say "  $1: OK   (${3:-})"; else say "  $1: FAIL (${3:-})"; fail=1; fi; }
client() { ctl clients -j | jq -r --arg c "$1" ".[] | select(.class | test(\$c)) | $2" | head -1; }
geom() {
  ctl clients -j | jq -r --arg c "$1" --argjson mx "$mon_x" --argjson my "$mon_y" \
    '.[] | select(.class | test($c)) | "\(.at[0] - $mx) \(.at[1] - $my) \(.size[0]) \(.size[1])"' | head -1
}
# The window's tags without the '*' of a rule's tag: <class regex> <name> -> exit 0 when it holds that exact name.
has_tag() { ctl clients -j | jq -e --arg c "$1" --arg t "$2" '[.[] | select(.class | test($c)) | .tags[] | sub("\\*$"; "")] | index($t) != null' >/dev/null; }
wait_mapped() { local i; for i in $(seq 1 "${2:-60}"); do [[ -n $(client "$1" .address) ]] && return 0; sleep 0.25; done; return 1; }
wait_gone() { local i; for i in $(seq 1 40); do [[ -z $(client "$1" .address) ]] && return 0; sleep 0.25; done; return 1; }
stop_app() { pkill -P "$1" 2>/dev/null; kill "$1" 2>/dev/null; wait_gone "$2" || say "  ($2 still mapped after the stop)"; }
place() {
  ctl dispatch "hl.dsp.window.move({ x = $((mon_x + $2)), y = $((mon_y + $3)), window = 'address:$(client "$1" .address)' })" >>"$log" 2>&1
  sleep 0.8
}
# The plugin strip above a window (as third_party_chrome.sh, in device pixels): 1 when two rows of the strip have the strip's
# colour at four points across the window, 0 otherwise. The rows are 8 px above the surface (clear of the bottom band, which
# reads transparent at 1.25 on the headless output) and 4 px below the strip's top; the points skip the centred title.
# <png> <x> <y> <w> (logical px from the output's corner).
strip_above() {
  python3 -I - "$1" "$2" "$3" "$4" "$GF_TB_HEIGHT" "$mon_scale" \
    "$(jq -r '.titlebar.backgroundDark.value' "$root/ui/tokens/tokens.json")" \
    "$(jq -r '.titlebar.backgroundLight.value' "$root/ui/tokens/tokens.json")" <<'PY'
import subprocess, sys
png, x, y, w, tb, scale = sys.argv[1], float(sys.argv[2]), float(sys.argv[3]), float(sys.argv[4]), float(sys.argv[5]), float(sys.argv[6])
def rgb(h):
    h = h.strip().lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) if len(h) >= 6 else None
tokens = [rgb(t) for t in sys.argv[7:9]]
points = []
for r in (8, tb - 4):
    for i in (20, 35, 65, 80):
        px, py = round((x + w * i / 100) * scale), round((y - r) * scale)
        out = subprocess.run(["magick", png, "-format", f"%[hex:p{{{px},{py}}}]", "info:"], capture_output=True, text=True)
        points.append(rgb(out.stdout[:6]))
def near(a, b):
    return a is not None and b is not None and max(abs(p - q) for p, q in zip(a, b)) <= 8
print(1 if points and all(any(near(p, t) for t in tokens) for p in points) else 0)
PY
}
capture() { # <png name> <x> <y> <w>: the window's top band, device pixels
  local full=$work/full.png s=$mon_scale
  WAYLAND_DISPLAY=$sock timeout 10 grim -o "$out" "$full" 2>>"$log"
  local cx cy cw ch
  read -r cx cy cw ch < <(awk -v x="$2" -v y="$3" -v w="$4" -v t="$GF_TB_HEIGHT" -v s="$s" \
    'BEGIN { printf "%d %d %d %d\n", (x - 12) * s, (y - t - 12) * s, (w + 24) * s, (t + 96) * s }')
  magick "$full" -crop "${cw}x${ch}+${cx}+${cy}" +repage "$shots/$1" 2>>"$log"
  cp "$full" "$work/last-full.png"; cp "$full" "$work/full-$1"
}
set_appearance() { # <dark|light>: rewrite the dev settings file, wait for the shell's push to the plugin
  local base=$root/config/defaults/grassfield.json n i
  ((had_settings)) && base=$settings_backup
  mkdir -p "$dev/config"
  n=$(grep -c "compositor setting appearance = $1" "$dev/shell.log" 2>/dev/null)
  jq --arg a "$1" '.appearance = $a' "$base" >"$settings_file.tmp" && mv "$settings_file.tmp" "$settings_file"
  for i in $(seq 1 30); do
    (($(grep -c "compositor setting appearance = $1" "$dev/shell.log" 2>/dev/null) > ${n:-0})) && break
    sleep 0.1
  done
  sleep 0.5
}
cargs=(--no-first-run --no-default-browser-check --password-store=basic --disable-background-networking
  --disable-component-update --disable-sync --proxy-server="$dead_proxy" --ozone-platform=wayland --window-size=900,520)
# K0, from the nested Hyprland's log as it is written (scripts/nestctl rollinglog -f, read only; the log file itself is
# flushed late, up to a minute after a line). Right after Hyprland's "Newly mapped window <address>" the plugin reads the
# window's decoration (window.open) and writes "client chrome: <address> negotiated ...", once per change of its answer. Each
# such line of the window, from its map on, must carry ", csd rule": the session rule's mark was there at the first read, so
# no wrong bar is shown first. An address can be reused by a later window: only lines after the window's last map count.
follow=$work/hyprland-follow.log
timeout 1800 stdbuf -oL "$root/scripts/nestctl" rollinglog -f >"$follow" 2>&1 &
sleep 1 # the follower attaches before the first launch
pids+=($!)
# The plugin's lines go through its log budget (20 at once, then one a second, Plugin.hpp logRequest), so a line can be held
# back: no line proves nothing (counted NOT VERIFIED, not a pass); any line of that window without the mark fails.
notver=()
order_check() { # <label> <hyprctl address 0x...>
  local lines first hex=${2#0x} padded i
  padded=$(printf '%016x' "$2")
  for i in $(seq 1 20); do grep -aq "Newly mapped window $padded" "$follow" && break; sleep 0.25; done
  lines=$(awk -v map="Newly mapped window $padded" -v me="client chrome: $hex negotiated" \
    'index($0, map) { n = 0; delete keep; next } index($0, me) { keep[++n] = $0 } END { for (i = 1; i <= n; i++) print keep[i] }' "$follow" |
    sed 's/.*client chrome: //')
  if [[ -z $lines ]]; then
    say "  $1: NOT VERIFIED (no plugin line for $hex since its map: held back by the plugin's log budget)"
    notver+=("$1")
    return
  fi
  first=$(head -1 <<<"$lines")
  ! grep -qv ", csd rule:" <<<"$lines"
  check "$1" $? "$first"
}

say "chromium_frame: nested pid $hypr_pid, output $out ${mon_w}x${mon_h} at scale $mon_scale, $(chromium --version 2>/dev/null)"
for look in ${looks:-session}; do
  [[ $look == session ]] || { set_appearance "$look"; say "appearance $look"; }
  for mode in false true; do
    prof=$work/profile-$mode-$look
    mkdir -p "$prof/Default"
    printf '{"browser":{"custom_chrome_frame":%s}}\n' "$mode" >"$prof/Default/Preferences"
    : >"$prof/First Run"
    clog=$work/chromium-$mode-$look.wayland.log
    say "Chromium, custom_chrome_frame $mode ($([[ $mode == true ]] && echo "its own frame" || echo "system title bar"))"
    p=$(client_run chromium "$clog" chromium --user-data-dir="$prof" "${cargs[@]}" about:blank); pids+=("$p")
    if ! wait_mapped '^chromium$' 80; then
      check "$mode: mapped as chromium" 1 "$(ctl clients -j | jq -c '[.[].class]')"
      stop_app "$p" '^chromium$'
      continue
    fi
    sleep 2
    place '^chromium$' 160 140
    sleep 1
    read -r x y w h < <(geom '^chromium$')
    # What each mode must show (computed first: a command substitution in check's arguments would reset $?).
    if [[ $mode == true ]]; then
      want=1 cc_word=present strip_want=0 strip_word=absent shot=chromium-own-frame-$look-$mon_scale.png
      judge="Chromium's own close, minimize, zoom, one set, no capsule"
    else
      want=2 cc_word=absent strip_want=1 strip_word=present shot=chromium-system-title-bar-$look-$mon_scale.png
      judge="Grassfield's capsule top left above the tab strip, no other controls"
    fi
    got=$(grep -ao 'zxdg_toplevel_decoration_v1#[0-9]*\.set_mode([0-9])' "$clog" | tail -1 | sed 's/.*set_mode(\([0-9]\))/\1/')
    [[ $got == "$want" ]]
    check "$mode: W its xdg-decoration request" $? "set_mode(${got:-none}), expected set_mode($want)"
    has_tag '^chromium$' grassfield-csd-chrome
    check "$mode: K marked grassfield-csd-chrome (SESSION)" $? "tags '$(client '^chromium$' '.tags | join(",")')'"
    order_check "$mode: K0 the mark was there at the plugin's first read (rule before window.open)" "$(client '^chromium$' .address)"
    if [[ $mode == true ]]; then has_tag '^chromium$' grassfield-client-chrome; else ! has_tag '^chromium$' grassfield-client-chrome; fi
    check "$mode: T grassfield-client-chrome $cc_word (PLUGIN)" $?
    capture "$shot" "$x" "$y" "$w"
    strip=$(strip_above "$work/last-full.png" "$x" "$y" "$w")
    [[ $strip == "$strip_want" ]]
    check "$mode: S the plugin's strip $strip_word (PLUGIN)" $? "strip above ${w}x${h} at ($x,$y): $strip"
    visual+=("custom_chrome_frame $mode, $look: $judge: $shots/$shot")
    stop_app "$p" '^chromium$'
    pkill -f -- "--user-data-dir=$prof" 2>/dev/null
    sleep 1
  done
done

# Picture in picture (P9c, core csdChrome): no app id (class ""), a localized title, client_side in both modes, its own close
# and back-to-tab buttons over the video. No rule names it: the plugin counts it as marked because the browser's window on the
# same Wayland connection carries the mark, so it tags it and draws no capsule on it (before, it had both). Run in English in
# both modes and in French (--lang=fr, LANGUAGE=fr: title "Mode PIP (Picture-in-Picture)"). A page with one button over the
# whole view plays a canvas stream; the click is the user gesture requestPictureInPicture needs.
cat >"$work/pip.html" <<'HTML'
<!doctype html><title>gf pip</title>
<style>html,body{margin:0;height:100%}button{width:100%;height:100%}video{position:fixed;left:0;top:0;width:96px;height:54px}</style>
<button id=b>picture in picture</button><video id=v muted playsinline></video>
<script>
const c = document.createElement('canvas'); c.width = 320; c.height = 180;
const g = c.getContext('2d'); let n = 0;
setInterval(() => { g.fillStyle = `hsl(${n++ % 360},60%,50%)`; g.fillRect(0, 0, 320, 180); }, 50);
const v = document.getElementById('v'); v.srcObject = c.captureStream(20); v.play();
document.getElementById('b').onclick = () => v.requestPictureInPicture().catch(e => { document.title = 'pip failed ' + e; });
</script>
HTML
# The window without an app id (the browser's own windows have "chromium").
pip_q='[.[] | select(.class == "")][0]'
for run in "false en-US" "true en-US" "false fr"; do
  read -r mode lang <<<"$run"
  prof=$work/profile-pip-$mode-$lang
  mkdir -p "$prof/Default"; printf '{"browser":{"custom_chrome_frame":%s}}\n' "$mode" >"$prof/Default/Preferences"; : >"$prof/First Run"
  clog=$work/pip-$mode-$lang.wayland.log
  say "Picture in picture, custom_chrome_frame $mode, $lang"
  p=$(client_run chromium "$clog" env LANGUAGE="$lang" chromium --lang="$lang" --user-data-dir="$prof" "${cargs[@]}" \
    --autoplay-policy=no-user-gesture-required "file://$work/pip.html"); pids+=("$p")
  mode="$mode $lang" # the label of this run's checks
  if ! wait_mapped '^chromium$' 80; then
    check "pip $mode: the browser mapped" 1 "$(ctl clients -j | jq -c '[.[].class]')"
    stop_app "$p" '^chromium$'; continue
  fi
  sleep 2
  place '^chromium$' 160 140
  read -r x y w h < <(geom '^chromium$')
  # A click after a fresh motion from the side of the output (a window moved under a resting pointer has no pointer focus,
  # and a click there is lost); once more if no Picture in picture window came.
  pa=""
  for _ in 1 2; do
    timeout 20 "$root/scripts/dev/pointer.sh" output "$out" abs $((mon_w - 40)) $((mon_h / 2)) sleep 150 >>"$log" 2>&1
    timeout 20 "$root/scripts/dev/pointer.sh" output "$out" abs $((x + w / 2 - 4)) $((y + h * 2 / 3 - 3)) sleep 120 >>"$log" 2>&1
    timeout 20 "$root/scripts/dev/pointer.sh" output "$out" abs $((x + w / 2)) $((y + h * 2 / 3)) sleep 300 click >>"$log" 2>&1
    for _ in $(seq 1 24); do pa=$(ctl clients -j | jq -r "$pip_q.address // empty"); [[ -n $pa ]] && break; sleep 0.25; done
    [[ -n $pa ]] && break
  done
  if [[ -z $pa ]]; then
    check "pip $mode: a Picture in picture window mapped" 1 "$(ctl clients -j | jq -c '[.[] | [.class, .title]]')"
    stop_app "$p" '^chromium$'; pkill -f -- "--user-data-dir=$prof" 2>/dev/null; continue
  fi
  sleep 1.5
  read -r px py pw ph pcls ptags < <(ctl clients -j | jq -r --argjson mx "$mon_x" --argjson my "$mon_y" \
    "$pip_q | \"\(.at[0] - \$mx) \(.at[1] - \$my) \(.size[0]) \(.size[1]) [\(.class)] \(.tags | map(sub(\"\\\\*$\"; \"\")) | join(\",\"))\"")
  ptitle=$(ctl clients -j | jq -r "$pip_q.title")
  say "  pip $mode: title \"$ptitle\""
  # Its toplevel on the wire: the one with that title, and the request of its decoration object.
  got=$(awk -v want="set_title(\"$ptitle\")" '
    index($0, want) && match($0, /xdg_toplevel#([0-9]+)\.set_title/, m) { pip = m[1] }
    match($0, /get_toplevel_decoration\(new id zxdg_toplevel_decoration_v1#([0-9]+), xdg_toplevel#([0-9]+)\)/, m) { deco[m[2]] = m[1] }
    match($0, /zxdg_toplevel_decoration_v1#([0-9]+)\.set_mode\(([0-9])\)/, m) { mode[m[1]] = m[2] }
    END { if (pip != "" && deco[pip] != "") print mode[deco[pip]] }' "$clog")
  [[ $got == 1 ]]
  check "pip $mode: W its xdg-decoration request" $? "set_mode(${got:-none}), expected set_mode(1)"
  [[ $pcls == "[]" && ,$ptags, != *,grassfield-csd-chrome,* ]]
  check "pip $mode: K no app id and no rule's mark (the plugin's sibling rule decides, not a title)" $? "class $pcls, tags '$ptags'"
  if [[ $lang == fr ]]; then
    [[ $ptitle != "Picture in picture" ]]
    check "pip $mode: its title is localized (no English title to match)" $? "\"$ptitle\""
  fi
  order_check "pip $mode: K0 the mark was there at the plugin's first read" "$pa"
  [[ ,$ptags, == *,grassfield-client-chrome,* ]]
  check "pip $mode: T grassfield-client-chrome present (PLUGIN)" $?
  pshot=pip-${run// /-}-$mon_scale.png
  capture "$pshot" "$px" "$py" "$pw"
  strip=$(strip_above "$work/last-full.png" "$px" "$py" "$pw")
  [[ $strip == 0 ]]
  check "pip $mode: S no plugin strip above it (one set: its own buttons)" $? "strip above ${pw}x${ph} at ($px,$py): $strip"
  visual+=("Picture in picture, custom_chrome_frame $mode: its own close and back-to-tab buttons only, no capsule: $shots/$pshot")
  stop_app "$p" '^chromium$'
  pkill -f -- "--user-data-dir=$prof" 2>/dev/null
  sleep 1
done

say "negative control: a Chromium --app window (not marked) keeps the strip"
printf '<title>gf web app</title><body>web app</body>\n' >"$work/app.html"
prof=$work/profile-app
mkdir -p "$prof/Default"; printf '{"browser":{"custom_chrome_frame":true}}\n' >"$prof/Default/Preferences"; : >"$prof/First Run"
p=$(client_run chromium "$work/webapp.wayland.log" chromium --user-data-dir="$prof" "${cargs[@]}" --app="file://$work/app.html"); pids+=("$p")
if wait_mapped '^chrome-' 80; then
  sleep 2
  place '^chrome-' 160 140
  read -r x y w h < <(geom '^chrome-')
  ! has_tag '^chrome-' grassfield-csd-chrome && ! has_tag '^chrome-' grassfield-client-chrome
  check "web app: neither the mark nor client chrome" $? "tags '$(client '^chrome-' '.tags | join(",")')'"
  # K0's negative control: the same reading of the log fails on a window the rule does not mark.
  nv=${#notver[@]} f0=$fail
  order_check "web app: K0 control (expected to fail)" "$(client '^chrome-' .address)" >/dev/null
  if ((${#notver[@]} > nv)); then
    say "  web app: K0 control NOT VERIFIED (no plugin line)"
  else
    ((fail != f0))
    rc=$?
    fail=$f0
    check "web app: K0 control: the order check fails on an unmarked window" $rc
  fi
  capture webapp.png "$x" "$y" "$w"
  strip=$(strip_above "$work/last-full.png" "$x" "$y" "$w")
  [[ $strip == 1 ]]
  check "web app: the plugin's strip" $? "strip: $strip"
else
  check "web app: mapped as chrome-*" 1 "$(ctl clients -j | jq -c '[.[].class]')"
fi
stop_app "$p" '^chrome-'
pkill -f -- "--user-data-dir=$prof" 2>/dev/null

say "captures (visual NOT verified by this script: judge each one)"
for v in "${visual[@]}"; do say "  visual NOT verified: $v"; done
for v in "${notver[@]}"; do say "  NOT VERIFIED: $v"; done
say "chromium_frame: $([[ $fail == 0 ]] && echo PASS || echo FAIL) (automatic checks; ${#notver[@]} order check(s) not verified)"
exit "$fail"
