#!/usr/bin/env bash
# A display on without a mode (the owner's rc6 report: external displays black after sleep until unplugged and plugged back;
# shell/platform/Displays.qml checkModeless and reapply, DisplaysFile.modeless and recoveryDelayMs, shell/lib/MonitorRecovery.js),
# offscreen against a fake Hyprland: its `monitors` answer lists GF-REF with a mode and DP-1 enabled at 0x0 (what Hyprland reports
# for a monitor that answered no video modes). As in Hyprland 0.56.2 (audit 2.2), a configuration reload changes nothing for
# DP-1 (it is recorded as configured: MonitorRuleManager.cpp skips it); only that monitor's rule applied again brings its mode:
# the compositor plugin's forced re-apply (FAKE_PLUGIN=1) or, without the plugin, a DPMS cycle of DP-1 alone (`disable`, then
# `enable`). Each recovery request the shell dispatches is run by a real Lua interpreter against a stub of Hyprland's `hl`
# that holds the fake's monitors (hl.get_monitor by exact name, hl.get_monitors, hl.dsp.dpms, hl.plugin.grassfield when the
# plugin is there), so the Lua itself is what is tested. DP-1 gets its mode after the second re-apply or the second complete
# cycle. The run is made twice, with and without the plugin; each checks that the shell sent no reload, touched no other
# monitor, never let a dpms request reach every monitor, and recovered DP-1. Nothing here can reach a real Hyprland:
# HYPRLAND_INSTANCE_SIGNATURE and XDG_RUNTIME_DIR point at the test's own directory. Needs `lua` (SKIP without it).
# Plain shell test: prints PASS/FAIL, exits non-zero on failure.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
cd "$root"
unset QT_QPA_PLATFORMTHEME
if ! command -v lua >/dev/null; then echo "SKIP: displays_modeless: no Lua interpreter"; exit 0; fi
fail=0
tmp=$(mktemp -d "$root/.dev/displays-modeless.XXXXXX" 2>/dev/null || { mkdir -p "$root/.dev" && mktemp -d "$root/.dev/displays-modeless.XXXXXX"; })
# The runtime folder (the fake's sockets) under a short base: a Unix socket path holds at most 107 bytes.
rt=$(mktemp -d "${TMPDIR:-/tmp}/gf-rt.XXXXXX")
fake=""
trap '[[ -n $fake ]] && kill "$fake" 2>/dev/null; rm -rf "$tmp" "$rt"' EXIT
sig=gf-displays-modeless
mkdir -p "$tmp/cache" "$tmp/state" "$tmp/config" "$tmp/cfg"
chmod 700 "$rt" "$tmp/cache"
# The test shell.qml next to links to every module of the real shell (qs.platform's qmldir names singletons of its siblings).
for entry in shell/*; do
  [[ $(basename "$entry") == shell.qml ]] || ln -s "$root/$entry" "$tmp/cfg/$(basename "$entry")"
done
cp tests/shell/displays_modeless.d/modeless.qml "$tmp/cfg/shell.qml"

# Hyprland's side of a Lua request: `return hl.dispatch(<request>)` (HyprCtl.cpp dispatchRequest under a Lua configuration),
# with what the request may use. Prints one line per effect.
cat >"$tmp/hl.lua" <<'LUA'
local plugin, monitors, request = arg[1] == "1", arg[2], arg[3]
local list = {}
for name, st in monitors:gmatch("([^:,]+):(%a+)") do list[#list + 1] = { name = name, dpms_status = st == "on" } end
local function find(sel)
  for _, m in ipairs(list) do if m.name == sel then return m end end
  return nil
end
hl = {
  get_monitor = function(sel) return find(sel) end,
  get_monitors = function() return list end,
  -- Hyprland 0.56.2 dsp_dpms: a selector that names no monitor gives none, and Actions::dpms then acts on EVERY monitor.
  dsp = { dpms = function(t) return function()
    local m = t.monitor ~= nil and find(t.monitor) or nil
    if m == nil then print("dpms-all " .. tostring(t.action)) else print("dpms " .. t.action .. " " .. m.name) end
  end end },
  dispatch = function(f) return f() end,
}
if plugin then
  hl.plugin = { grassfield = { monitors_reapply = function(n) if find(n) then print("reapply " .. n) return true end return false end } }
end
local chunk, err = load("return hl.dispatch(" .. request .. ")")
if not chunk then print("lua-error " .. tostring(err)) return end
local ok, perr = pcall(chunk)
if not ok then print("lua-error " .. tostring(perr)) end
LUA

# The fake Hyprland. Python's standard library only.
cat >"$tmp/fake.py" <<'PY'
import json, os, socket, subprocess, sys, threading
base, log, hl, plugin = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4] == "1"
lock = threading.Lock()
dpms = {"GF-REF": True, "DP-1": True}
reapplies, cycles = {"GF-REF": 0, "DP-1": 0}, {"GF-REF": 0, "DP-1": 0}
events = []
def fixed():
    return (reapplies["DP-1"] if plugin else cycles["DP-1"]) >= 2
def monitor(i, name, desc, w, h, x):
    return {"id": i, "name": name, "description": desc, "make": "GF", "model": desc, "serial": str(i + 1), "width": w,
            "height": h, "refreshRate": 60.0 if w else 0.0, "x": x, "y": 0, "activeWorkspace": {"id": i + 1, "name": str(i + 1)},
            "specialWorkspace": {"id": 0, "name": ""}, "reserved": [0, 0, 0, 0], "scale": 1.0, "transform": 0,
            "focused": i == 0, "dpmsStatus": dpms[name], "vrr": False, "disabled": False,
            "availableModes": ["%dx%d@60.00Hz" % (w, h)] if w else []}
def monitors():
    with lock:
        ready = fixed()
        return json.dumps([monitor(0, "GF-REF", "Reference", 1920, 1080, 0),
                           monitor(1, "DP-1", "Desk", 2560 if ready else 0, 1440 if ready else 0, 1920)])
def run_lua(request):
    with lock:
        state = ",".join("%s:%s" % (k, "on" if v else "off") for k, v in dpms.items())
    out = subprocess.run(["lua", hl, "1" if plugin else "0", state, request], capture_output=True, text=True, timeout=10).stdout
    with lock:
        with open(log, "a") as f:
            for line in out.splitlines():
                f.write("effect " + line + "\n")
                words = line.split()
                if words[:1] == ["reapply"] and words[1] in dpms:
                    reapplies[words[1]] += 1
                    dpms[words[1]] = True
                elif words[:2] == ["dpms", "disable"] and words[2] in dpms:
                    dpms[words[2]] = False
                elif words[:2] == ["dpms", "enable"] and words[2] in dpms:
                    if not dpms[words[2]]:
                        cycles[words[2]] += 1
                    dpms[words[2]] = True
def answer(c):
    data = c.recv(65536).decode(errors="replace")
    with lock:
        with open(log, "a") as f:
            f.write(data.replace("\n", "\\n") + "\n")
    if data == "reload":
        # Hyprland reads its configuration and answers; DP-1, recorded as configured, is not touched.
        c.sendall(b"ok")
        c.close()
        with lock:
            for e in list(events):
                try:
                    e.sendall(b"configreloaded>>\n")
                except OSError:
                    events.remove(e)
        return
    if data.startswith("dispatch "):
        run_lua(data[len("dispatch "):])
        c.sendall(b"ok")
    elif "monitors" in data:
        c.sendall(monitors().encode())
    elif data.startswith("j/status"):
        c.sendall(b'{"configProvider":"lua"}')
    else:
        c.sendall(b"[]" if data.startswith("j/") or "j/" in data[:8] else b"ok")
    c.close()
def serve_requests():
    s = socket.socket(socket.AF_UNIX)
    s.bind(os.path.join(base, ".socket.sock"))
    s.listen(16)
    # One request at a time, in the order they arrive, as Hyprland's event loop answers them.
    while True:
        c, _ = s.accept()
        answer(c)
def serve_events():
    s = socket.socket(socket.AF_UNIX)
    s.bind(os.path.join(base, ".socket2.sock"))
    s.listen(4)
    while True:
        c, _ = s.accept()
        with lock:
            events.append(c)
        # DP-1 arriving, as Hyprland announces it (the description holds the serial, which must not reach the journal).
        threading.Timer(0.5, lambda c=c: c.sendall(b"monitoraddedv2>>1,DP-1,GF Desk SERIAL-9\n")).start()
threading.Thread(target=serve_events, daemon=True).start()
serve_requests()
PY

run_case() { # <plugin 0|1> <label>
  local plugin=$1 label=$2 out res
  rm -rf "${rt:?}/hypr"
  mkdir -p "$rt/hypr/$sig"
  : >"$tmp/requests.log"
  python3 -I "$tmp/fake.py" "$rt/hypr/$sig" "$tmp/requests.log" "$tmp/hl.lua" "$plugin" &
  fake=$!
  for _ in $(seq 50); do [[ -S $rt/hypr/$sig/.socket.sock && -S $rt/hypr/$sig/.socket2.sock ]] && break; sleep 0.1; done
  out=$(env -u WAYLAND_DISPLAY -u GRASSFIELD_SESSION -u DBUS_SESSION_BUS_ADDRESS GRASSFIELD_DEV=1 GRASSFIELD_STATE_HOME="$tmp/state" \
    GRASSFIELD_CONFIG_HOME="$tmp/config" HYPRLAND_INSTANCE_SIGNATURE="$sig" XDG_RUNTIME_DIR="$rt" XDG_CACHE_HOME="$tmp/cache" \
    QT_QPA_PLATFORM=offscreen QML_IMPORT_PATH="$root/ui:$root/.dev/build/qml" timeout 60 qs -p "$tmp/cfg" --no-color 2>&1) || true
  kill "$fake" 2>/dev/null || true
  wait "$fake" 2>/dev/null || true
  fake=""
  res=$(grep -o 'displays-modeless: .*' <<<"$out" || true)
  echo "${res:-FAIL: displays-modeless: no result} ($label)"
  grep -q 'displays-modeless: PASS' <<<"$res" || { fail=1; echo "$out" | tail -20; }
  local log=$tmp/requests.log
  local first enable reloads
  first=$(grep -c '^dispatch function() local n = "DP-1"; local m = hl.get_monitor(n); if not m or m.name ~= n or not m.dpms_status then return end; local p = hl.plugin and hl.plugin.grassfield; if p and p.monitors_reapply then p.monitors_reapply(n) else' "$log" || true)
  enable=$(grep -c '^dispatch function() local n = "DP-1"; .*action = "enable", monitor = n' "$log" || true)
  reloads=$(grep -cx 'reload' "$log" || true)
  if [[ $reloads == 0 ]]; then echo "PASS: displays_modeless ($label) no configuration reload (it would not bring the mode back, and it flashes the session)"; else echo "FAIL: displays_modeless ($label) $reloads reloads sent"; fail=1; fi
  if [[ $first == 2 && $enable == 2 ]]; then
    echo "PASS: displays_modeless ($label) two attempts on DP-1, each a re-apply request (the DPMS cycle's disable without the plugin) and its enable, guarded"
  else
    echo "FAIL: displays_modeless ($label) attempts on DP-1: first requests $first, enables $enable (want 2 and 2)"; fail=1
  fi
  if [[ $plugin == 1 ]]; then
    if [[ $(grep -cx 'effect reapply DP-1' "$log") == 2 ]] && ! grep -q '^effect dpms' "$log"; then
      echo "PASS: displays_modeless ($label) the compositor plugin re-applied DP-1 twice, no DPMS request ran"
    else echo "FAIL: displays_modeless ($label) effects: $(grep '^effect' "$log" | tr '\n' ';')"; fail=1; fi
  else
    if [[ $(grep -cx 'effect dpms disable DP-1' "$log") == 2 && $(grep -cx 'effect dpms enable DP-1' "$log") == 2 ]] && ! grep -q '^effect reapply' "$log"; then
      echo "PASS: displays_modeless ($label) two DPMS cycles of DP-1 alone (disable, then enable)"
    else echo "FAIL: displays_modeless ($label) effects: $(grep '^effect' "$log" | tr '\n' ';')"; fail=1; fi
  fi
  if grep -qE '^effect (dpms-all|lua-error)' "$log" || grep -q 'GF-REF' <(grep -E '^(dispatch|effect)' "$log"); then
    echo "FAIL: displays_modeless ($label) a request reached every monitor, failed in Lua, or touched GF-REF: $(grep -E '^effect (dpms-all|lua-error)|GF-REF' "$log" | head -3)"; fail=1
  else
    echo "PASS: displays_modeless ($label) no request touched the other display or reached every monitor, and the Lua ran"
  fi
  if grep -qvE '^(j/.*|\[\[BATCH\]\].*|dispatch function\(\) local n = "DP-1"; .*|effect .*)$' "$log"; then
    echo "FAIL: displays_modeless ($label) an unexpected request: $(grep -vE '^(j/.*|\[\[BATCH\]\].*|dispatch function\(\) local n = "DP-1"; .*|effect .*)$' "$log" | head -3)"; fail=1
  else
    echo "PASS: displays_modeless ($label) only JSON queries and the recovery requests for DP-1 reached Hyprland"
  fi
  # The journal hears of each change of state once, never of each attempt (review of 70dea8b0: a display that stays without a
  # mode all night would otherwise log every minute).
  local blank again noisy
  blank=$(grep -c 'DP-1 is on without a mode (0x0)' <<<"$out" || true)
  again=$(grep -c 'DP-1 has a mode again (after 2 re-applies)' <<<"$out" || true)
  noisy=$(grep -cE 'session config read again|still has no mode' <<<"$out" || true)
  if [[ $blank == 1 && $again == 1 && $noisy == 0 ]]; then
    echo "PASS: displays_modeless ($label) the journal says once that a display has no mode and once that it has one again, nothing per attempt"
  else
    echo "FAIL: displays_modeless ($label) journal lines: 'on without a mode' $blank (want 1), 'has a mode again (after 2 re-applies)' $again (want 1), per-attempt lines $noisy (want 0)"; fail=1
  fi
  if grep -q 'grassfield-shell: displays: added DP-1$' <<<"$out" && ! grep -q 'SERIAL-9' <<<"$out"; then
    echo "PASS: displays_modeless ($label) a display arriving is in the journal by its connector, without its serial"
  else
    echo "FAIL: displays_modeless ($label) the arrival line is missing or carries the description"; fail=1
  fi
}

run_case 1 "compositor plugin"
run_case 0 "no plugin: DPMS cycle"
exit $fail
