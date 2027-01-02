#!/usr/bin/env bash
# Did the displays come back? (audit 2.1 to 2.3; shell/security/idle/DisplayCheck.qml, IdleModel.wakeCheckStep,
# shell/lib/MonitorRecovery.js): the real DisplayCheck, offscreen, against a fake Hyprland. Each recovery request the check
# dispatches is run by a real Lua interpreter against a stub of Hyprland's `hl` that holds the fake's monitors (hl.get_monitor
# by exact name, hl.get_monitors, hl.dsp.dpms, whose unknown monitor means EVERY monitor as in Hyprland 0.56.2, and
# hl.plugin.grassfield when the plugin is there), so the Lua itself is tested. Five runs (display_check.d/check.qml), then one of the
# real Idle (display_check.d/early.qml):
#  wake    (compositor plugin) nothing is checked or sent while the displays are meant off; then DP-2 is off in Hyprland's
#          answer: one forced re-apply of DP-2 alone brings it back;
#  black   (plugin with monitor-presented) DP-2 is listed on, at its size, but its output presented no frame since its DPMS on
#          (a commit that failed, audit 2.1): one forced re-apply of DP-2 alone brings it back; DP-5, which the plugin's
#          answer does not name, and GF-REF are never touched; MonitorRecovery.presentedOf and failing on fixed answers;
#  blind   (plugin without monitor-presented: "unknown request") the same black DP-2 is not seen and nothing is sent, as
#          before the feature;
#  resume  (no plugin) a resume: its first check finds DP-2 off and brings it back by a DPMS cycle of DP-2 alone, its last one
#          sends nothing; the display that came back (GF-REF) is never re-applied (a re-apply is a visible blink);
#  never   (no plugin) DP-2 never gets a mode, and DP-9 is listed off but gone from the compositor: three recoveries, the DPMS
#          requests for DP-9 find no monitor and do nothing (never every monitor), then the check gives up;
#  early   (VQ-061) Idle sends "off" and "on" at its start, before Hyprland has said which syntax it takes: both reach it as Lua.
# Display only: no lock is involved. Nothing here can reach a real Hyprland: HYPRLAND_INSTANCE_SIGNATURE and XDG_RUNTIME_DIR
# point at the test's own directory. Needs `lua` (SKIP without it). Plain shell test: prints PASS/FAIL, exits non-zero on failure.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
cd "$root"
unset QT_QPA_PLATFORMTHEME
if ! command -v lua >/dev/null; then echo "SKIP: display_check: no Lua interpreter"; exit 0; fi
fail=0
tmp=$(mktemp -d "$root/.dev/display-check.XXXXXX" 2>/dev/null || { mkdir -p "$root/.dev" && mktemp -d "$root/.dev/display-check.XXXXXX"; })
# The runtime folder (the fake's sockets) under a short base: a Unix socket path holds at most 107 bytes.
rt=$(mktemp -d "${TMPDIR:-/tmp}/gf-rt.XXXXXX")
fake=""
trap '[[ -n $fake ]] && kill "$fake" 2>/dev/null; rm -rf "$tmp" "$rt"' EXIT
sig=gf-display-check
mkdir -p "$tmp/cache" "$tmp/state" "$tmp/config" "$tmp/cfg"
chmod 700 "$rt" "$tmp/cache"
for entry in shell/*; do
  [[ $(basename "$entry") == shell.qml ]] || ln -s "$root/$entry" "$tmp/cfg/$(basename "$entry")"
done
cp -a "$tmp/cfg" "$tmp/cfg-early"
cp tests/security/display_check.d/check.qml "$tmp/cfg/shell.qml"
cp tests/security/display_check.d/early.qml "$tmp/cfg-early/shell.qml"

# Hyprland's side of a Lua request: `return hl.dispatch(<request>)` (HyprCtl.cpp dispatchRequest under a Lua configuration).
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

# The fake Hyprland (Python's standard library only), one request at a time as Hyprland's event loop answers them.
cat >"$tmp/fake.py" <<'PY'
import json, os, socket, subprocess, sys, threading
base, log, hl, scenario = sys.argv[1:5]
plugin = scenario in ("wake", "black", "blind")
lock = threading.Lock()
# What Hyprland's `monitors` answer lists: name -> [dpms on, width, height]. `gone`: listed, but no longer in the compositor.
mons = {"GF-REF": [True, 1920, 1080], "DP-2": [False, 2560, 1440]}
gone = set()
# The plugin's `grassfield-presented` answer (feature monitor-presented): name -> presented since its last change. None: a
# plugin without the feature (Hyprland answers "unknown request").
presented = None
if scenario == "never":
    mons = {"GF-REF": [True, 1920, 1080], "DP-2": [True, 0, 0], "DP-9": [False, 1920, 1080]}
    gone = {"DP-9"}
if scenario in ("black", "blind"):
    # DP-2's DPMS-on commit failed: listed on, at its size, black (audit 2.1). DP-5 came back, but the plugin saw it neither
    # change nor present (there before the plugin was loaded, idle): its answer does not name it.
    mons = {"GF-REF": [True, 1920, 1080], "DP-2": [True, 2560, 1440], "DP-5": [True, 1920, 1080]}
if scenario == "black":
    presented = {"GF-REF": True, "DP-2": False}
def monitors():
    out = []
    for i, (name, (on, w, h)) in enumerate(mons.items()):
        out.append({"id": i, "name": name, "description": name, "make": "GF", "model": name, "serial": "", "width": w,
                    "height": h, "refreshRate": 60.0 if w else 0.0, "x": 2000 * i, "y": 0,
                    "activeWorkspace": {"id": i + 1, "name": str(i + 1)}, "specialWorkspace": {"id": 0, "name": ""},
                    "reserved": [0, 0, 0, 0], "scale": 1.0, "transform": 0, "focused": i == 0, "dpmsStatus": on,
                    "vrr": False, "disabled": False, "availableModes": ["%dx%d@60.00Hz" % (w, h)] if w else []})
    return json.dumps(out)
def run_lua(request):
    state = ",".join("%s:%s" % (n, "on" if v[0] else "off") for n, v in mons.items() if n not in gone)
    out = subprocess.run(["lua", hl, "1" if plugin else "0", state, request], capture_output=True, text=True, timeout=10).stdout
    with open(log, "a") as f:
        for line in out.splitlines():
            f.write("effect " + line + "\n")
            w = line.split()
            if w[:1] == ["reapply"] and w[1] in mons:
                mons[w[1]][0] = True
                if presented is not None:
                    presented[w[1]] = True # the forced DPMS on and the modeset worked: its first frames are presented
            elif w[:1] == ["dpms"] and len(w) == 3 and w[2] in mons:
                mons[w[2]][0] = w[1] == "enable"
def answer(c):
    data = c.recv(65536).decode(errors="replace")
    with open(log, "a") as f:
        f.write(data.replace("\n", "\\n") + "\n")
    if data.startswith("dispatch "):
        run_lua(data[len("dispatch "):])
        c.sendall(b"ok")
    elif data in ("grassfield-presented", "j/grassfield-presented"):
        if presented is None:
            c.sendall(b"unknown request")
        else:
            c.sendall(json.dumps({"v": "gfc/1", "type": "presented", "monitors": presented}, separators=(",", ":")).encode())
    elif "monitors" in data:
        c.sendall(monitors().encode())
    elif data.startswith("j/status"):
        c.sendall(b'{"configProvider":"lua"}')
    else:
        c.sendall(b"[]" if data.startswith("j/") else b"ok")
    c.close()
def serve_events():
    s = socket.socket(socket.AF_UNIX)
    s.bind(os.path.join(base, ".socket2.sock"))
    s.listen(4)
    held = []
    while True:
        c, _ = s.accept()
        held.append(c)
threading.Thread(target=serve_events, daemon=True).start()
s = socket.socket(socket.AF_UNIX)
s.bind(os.path.join(base, ".socket.sock"))
s.listen(16)
while True:
    c, _ = s.accept()
    answer(c)
PY

out=""
run_scenario() { # <scenario> [configuration]
  local scenario=$1 cfg=${2:-$tmp/cfg} res
  rm -rf "${rt:?}/hypr"
  mkdir -p "$rt/hypr/$sig"
  : >"$tmp/requests.log"
  python3 -I "$tmp/fake.py" "$rt/hypr/$sig" "$tmp/requests.log" "$tmp/hl.lua" "$scenario" &
  fake=$!
  for _ in $(seq 50); do [[ -S $rt/hypr/$sig/.socket.sock && -S $rt/hypr/$sig/.socket2.sock ]] && break; sleep 0.1; done
  out=$(env -u WAYLAND_DISPLAY -u GRASSFIELD_SESSION -u DBUS_SESSION_BUS_ADDRESS GRASSFIELD_DEV=1 GRASSFIELD_STATE_HOME="$tmp/state" \
    GRASSFIELD_CONFIG_HOME="$tmp/config" HYPRLAND_INSTANCE_SIGNATURE="$sig" XDG_RUNTIME_DIR="$rt" XDG_CACHE_HOME="$tmp/cache" \
    DISPLAY_CHECK_SCENARIO="$scenario" QT_QPA_PLATFORM=offscreen QML_IMPORT_PATH="$root/ui:$root/.dev/build/qml" \
    timeout 60 qs -p "$cfg" --no-color 2>&1) || true
  kill "$fake" 2>/dev/null || true
  wait "$fake" 2>/dev/null || true
  fake=""
  res=$(grep -o 'display-check: .*' <<<"$out" || true)
  echo "${res:-FAIL: display-check: no result ($scenario)}"
  grep -q 'display-check: PASS' <<<"$res" || { fail=1; echo "$out" | tail -20; }
}
count() { grep -cxF -- "$1" "$tmp/requests.log" || true; }
first() { count "dispatch function() local n = \"$1\"; local m = hl.get_monitor(n); if not m or m.name ~= n then return end; local p = hl.plugin and hl.plugin.grassfield; if p and p.monitors_reapply then p.monitors_reapply(n) else hl.dispatch(hl.dsp.dpms({ action = \"disable\", monitor = n })) end end"; }
enable() { count "dispatch function() local n = \"$1\"; local m = hl.get_monitor(n); if not m or m.name ~= n or m.dpms_status then return end; hl.dispatch(hl.dsp.dpms({ action = \"enable\", monitor = n })) end"; }
pass() { echo "PASS: display_check $1"; }
bad() { echo "FAIL: display_check $1"; fail=1; }
common() { # <scenario>: never every monitor, the Lua ran, only queries and recovery requests
  if grep -qE '^effect (dpms-all|lua-error)' "$tmp/requests.log"; then bad "($1) a request reached every monitor or failed in Lua: $(grep -E '^effect (dpms-all|lua-error)' "$tmp/requests.log" | head -2)"
  else pass "($1) no request reached every monitor, and every request ran in Lua"; fi
  if grep -qvE '^(j/.*|\[\[BATCH\]\].*|dispatch function\(\) local n = "[A-Za-z0-9-]+"; .*|effect .*)$' "$tmp/requests.log"; then
    bad "($1) an unexpected request: $(grep -vE '^(j/.*|\[\[BATCH\]\].*|dispatch function\(\) local n = "[A-Za-z0-9-]+"; .*|effect .*)$' "$tmp/requests.log" | head -2)"
  else pass "($1) only monitor queries and recovery requests reached Hyprland"; fi
}

run_scenario wake
common wake
if [[ $(first DP-2) == 1 && $(enable DP-2) == 1 && $(count "effect reapply DP-2") == 1 ]] && ! grep -q 'GF-REF' <(grep -E '^(dispatch|effect)' "$tmp/requests.log"); then
  pass "(wake) DP-2 alone: one forced re-apply through the compositor plugin, the other display untouched"
else bad "(wake) requests: $(grep -E '^(dispatch|effect)' "$tmp/requests.log" | cut -c1-80 | tr '\n' ';')"; fi
if grep -q 'grassfield-idle: displays: DP-2 (off) did not come back after the test wake; applying its rule again (attempt 1 of 3)' <<<"$out" \
  && grep -q 'grassfield-idle: displays: every display came back after the test wake (1 re-apply attempts)' <<<"$out"; then
  pass "(wake) the journal names the display that did not come back and says when it is back"
else bad "(wake) journal lines missing"; fi

run_scenario black
common black
if [[ $(first DP-2) == 1 && $(enable DP-2) == 1 && $(count "effect reapply DP-2") == 1 ]] && ! grep -qE 'GF-REF|DP-5' <(grep -E '^(dispatch|effect)' "$tmp/requests.log"); then
  pass "(black) DP-2, listed on but without a presented frame: one forced re-apply of it alone; GF-REF and DP-5 untouched"
else bad "(black) requests: $(grep -E '^(dispatch|effect)' "$tmp/requests.log" | cut -c1-80 | tr '\n' ';')"; fi
if [[ $(count "j/grassfield-presented") -ge 2 ]]; then
  pass "(black) each check asked the plugin which outputs presented a frame"
else bad "(black) the plugin was asked $(count "j/grassfield-presented") time(s)"; fi
if grep -q 'grassfield-idle: displays: DP-2 (no frame) did not come back after the test wake; applying its rule again (attempt 1 of 3)' <<<"$out" \
  && grep -q 'grassfield-idle: displays: every display came back after the test wake (1 re-apply attempts)' <<<"$out"; then
  pass "(black) the journal says DP-2 presented no frame, and when it is back"
else bad "(black) journal lines missing: $(grep 'grassfield-idle: displays' <<<"$out" | head -3 | tr '\n' ';')"; fi

run_scenario blind
common blind
if ! grep -qE '^(dispatch|effect)' "$tmp/requests.log" && [[ $(count "j/grassfield-presented") -ge 1 ]]; then
  pass "(blind) without the feature (\"unknown request\") the list alone is judged: nothing sent"
else bad "(blind) requests: $(grep -E '^(dispatch|effect|j/grassfield)' "$tmp/requests.log" | cut -c1-80 | tr '\n' ';')"; fi

run_scenario resume
common resume
if [[ $(first DP-2) == 1 && $(enable DP-2) == 1 && $(count "effect dpms disable DP-2") == 1 && $(count "effect dpms enable DP-2") == 1 ]] \
  && ! grep -q 'GF-REF' <(grep -E '^(dispatch|effect)' "$tmp/requests.log"); then
  pass "(resume) without the plugin one DPMS cycle of DP-2 alone; GF-REF, which came back, never re-applied"
else bad "(resume) requests: DP-2 $(first DP-2)/$(enable DP-2), GF-REF $(first GF-REF)/$(enable GF-REF); effects: $(grep '^effect' "$tmp/requests.log" | tr '\n' ';')"; fi
if grep -q 'grassfield-idle: displays: DP-2 (off) did not come back after the resume; applying its rule again (attempt 1 of 3)' <<<"$out" \
  && grep -q 'grassfield-idle: displays: every display came back after the resume (1 re-apply attempts)' <<<"$out"; then
  pass "(resume) the journal names the display the resume's check brought back"
else bad "(resume) the resume lines are missing"; fi

run_scenario never
common never
if [[ $(first DP-2) == 3 && $(first DP-9) == 3 && $(enable DP-9) == 3 && $(count "effect dpms disable DP-2") == 3 ]] && ! grep -qE '^effect .*DP-9' "$tmp/requests.log" && ! grep -q 'GF-REF' <(grep -E '^(dispatch|effect)' "$tmp/requests.log"); then
  pass "(never) three recoveries of DP-2 and DP-9; the requests for DP-9, gone from the compositor, do nothing (no monitor of that name)"
else bad "(never) requests: DP-2 $(first DP-2), DP-9 $(first DP-9)/$(enable DP-9); effects: $(grep '^effect' "$tmp/requests.log" | tr '\n' ';')"; fi
if [[ $(grep -c 'still not back after 3 attempts' <<<"$out") == 1 ]] && grep -q 'DP-2 (no mode), DP-9 (off) still not back after 3 attempts (the test wake)' <<<"$out"; then
  pass "(never) the check gives up once, and says which displays and why"
else bad "(never) the give-up line: $(grep 'still not back' <<<"$out" | head -2)"; fi

run_scenario early "$tmp/cfg-early"
if [[ $(grep '^effect' "$tmp/requests.log" | head -2 | tr '\n' ';') == "effect dpms-all disable;effect dpms-all enable;" ]]; then
  pass "(early) the displays go off and on at the first request, before Hyprland's syntax is known"
else bad "(early) requests: $(grep -E '^(dispatch|effect)' "$tmp/requests.log" | cut -c1-120 | head -4 | tr '\n' ';')"; fi
exit $fail
