#!/usr/bin/env bash
# Window title events cost no request to Hyprland (stability audit 2026-11-30, 4.4): terminals and web apps change their titles
# all the time, and each `windowtitlev2` made the shell read Hyprland's whole client list again (`j/clients`) and re-evaluate the
# window lists (1.4 % of a core at 10 events a second with no window open, measured by the audit). The event carries the title
# and Quickshell sets it on the window's HyprlandToplevel itself; the shell's lists follow at most four times a second.
# The real Compositor singleton runs offscreen against a fake Hyprland (title_events.d/fakehypr.py): one window, then 20 title
# events 50 ms apart. PASS when the window list shows the last title ("Title 20") and the fake saw no `clients` request from
# the first title event to one second after the last (it saw about one per event before this change).
# Plain shell test (headless): PASS/FAIL lines, exit non-zero on failure. SKIP without Quickshell.
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
cd "$root"
unset QT_QPA_PLATFORMTHEME
command -v qs >/dev/null || { echo "SKIP: title_events: Quickshell (qs) is not installed"; exit 0; }
fail=0
mkdir -p "$root/.dev"
tmp=$(mktemp -d "$root/.dev/title-events.XXXXXX")
# The runtime folder (the fake Hyprland's sockets) under a short base: a Unix socket path holds at most 107 bytes.
rt=$(mktemp -d "${TMPDIR:-/tmp}/gf-rt.XXXXXX")
fake=""
trap '[[ -n $fake ]] && kill "$fake" 2>/dev/null; rm -rf "$tmp" "$rt"' EXIT
sig=gf-title-events
mkdir -p "$rt/hypr/$sig" "$tmp/cache" "$tmp/state" "$tmp/config" "$tmp/cfg"
chmod 700 "$rt" "$tmp/cache"
for entry in shell/*; do
  [[ $(basename "$entry") == shell.qml ]] || ln -s "$root/$entry" "$tmp/cfg/$(basename "$entry")"
done
cp tests/shell/title_events.d/probe.qml "$tmp/cfg/shell.qml"
ui/i18n/build-direct.sh >/dev/null

python3 -I tests/shell/title_events.d/fakehypr.py "$rt/hypr/$sig" "$tmp/hypr.log" 20 &
fake=$!
for _ in $(seq 50); do [[ -S $rt/hypr/$sig/.socket2.sock && -S $rt/hypr/$sig/.socket.sock ]] && break; sleep 0.1; done

out=$(env -u WAYLAND_DISPLAY -u GRASSFIELD_SESSION -u DBUS_SESSION_BUS_ADDRESS GRASSFIELD_DEV=1 GRASSFIELD_STATE_HOME="$tmp/state" \
  GRASSFIELD_CONFIG_HOME="$tmp/config" HYPRLAND_INSTANCE_SIGNATURE="$sig" XDG_RUNTIME_DIR="$rt" XDG_CACHE_HOME="$tmp/cache" \
  QT_QPA_PLATFORM=offscreen QML_IMPORT_PATH="$root/ui:$root/.dev/build/qml" GRASSFIELD_LANG=en timeout 60 qs -p "$tmp/cfg" --no-color 2>&1)
res=$(grep -o 'title-events: \(PASS\|FAIL\).*' <<<"$out" || true)
if [[ $res == "title-events: PASS"* ]]; then echo "PASS: title_events the window list shows the last title (${res#title-events: PASS })"
else echo "FAIL: title_events ${res:-no result}"; echo "$out" | tail -15; fail=1; fi
# The `clients` requests from the storm's first event to one second after its last.
during=$(awk '/^storm$/{on=1; next} /^end$/{on=0} on && $2 == "clients"' "$tmp/hypr.log" | wc -l)
if ! grep -qx storm "$tmp/hypr.log"; then echo "FAIL: title_events the fake never sent its title events"; fail=1
elif ((during == 0)); then echo "PASS: title_events no client list read for 20 title events"
else echo "FAIL: title_events $during client list reads for 20 title events (none expected)"; fail=1; fi
exit $fail
