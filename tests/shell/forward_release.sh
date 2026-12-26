#!/usr/bin/env bash
# A forwarded key's release survives a config reload (audit 2026-11-30, G5): config/hypr/grassfield/forwarding.lua sends the
# chord's key-down at once and its key-up from a 50 ms hl.timer, and Hyprland 0.56.2 drops every timer of the old Lua state at
# a reload (CConfigManager::reinitLuaState, cleanTimers): a reload in between left the synthetic key pressed in the client.
# Each parse here is a fresh `lua` process (a fresh Lua state, as a reload makes) against a stub of Hyprland's `hl`; the
# timers a parse scheduled run only when the case says so (a reload drops them). Checked: the next parse sends the dropped
# release and removes the instance's record; a release that ran leaves nothing to send; a held repeating key keeps one
# record line; nothing is written or consumed in verify mode; a record line that is no forwarded chord is never sent.
# Layer logic. Needs `lua`.
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
if ! command -v lua >/dev/null; then echo "SKIP: forward_release: no Lua interpreter"; exit 0; fi
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/forward-release.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fail=0
expect() { if [[ $2 == "$3" ]]; then echo "PASS: forward_release: $1"; else echo "FAIL: forward_release: $1 (got '$2', want '$3')"; fail=1; fi; }

mkdir -p "$tmp/run"
sig=0123456789abcdef_1792717195_42
record=$tmp/run/grassfield-forward-held-$sig

# parse.lua <press...> [-- run-timers N] [verify]: one parse of forwarding.lua, then the presses (key chords of the binds,
# against a focused Firefox), then N of the timers they scheduled (the others are dropped by the "reload" that follows).
# Prints what was dispatched, one per line: <mods>,<key>,<state>.
cat >"$tmp/parse.lua" <<'LUA'
local repo = os.getenv("GF_ROOT")
package.path = repo .. "/config/hypr/?.lua;" .. package.path
if os.getenv("GF_VERIFYING") == "1" then
  package.loaded["grassfield.compositor"] = { verifying = function() return true end }
end
local binds, dispatched, timers = {}, {}, {}
local function proxy(path)
  return setmetatable({}, { __index = function(_, k) return proxy(path .. "." .. k) end,
                            __call = function(_, ...) return { dsp = path, args = { ... } } end })
end
hl = setmetatable({
  bind = function(keys, d) binds[keys] = d end,
  dispatch = function(d) dispatched[#dispatched + 1] = d end,
  timer = function(fn) timers[#timers + 1] = fn end,
  get_active_window = function() return { class = "firefox" } end,
  get_layers = function() return {} end,
}, { __index = function() return function() end end })
hl.dsp = proxy("dsp")
package.path = repo .. "/config/hypr/?.lua;" .. package.path
require("grassfield.forwarding")
local run_timers = 0
for i = 1, #arg do
  if arg[i] == "--" then run_timers = tonumber(arg[i + 1]); break end
  binds[arg[i]]()
end
for i = 1, run_timers do timers[i]() end
for _, d in ipairs(dispatched) do
  local a = d.args[1]
  print((a.mods or "") .. "," .. (a.key or "") .. "," .. (a.state or ""))
end
LUA
parse() { env -i PATH="$PATH" GF_ROOT="$root" GF_VERIFYING="${GF_VERIFYING:-}" XDG_RUNTIME_DIR="$tmp/run" HYPRLAND_INSTANCE_SIGNATURE="$sig" "$@"; }
p() { parse lua "$tmp/parse.lua" "$@" | tr '\n' ' ' | sed 's/ $//'; }

# 1. A reload right after the key-down: the record names the chord, the next parse sends its release and removes it.
expect "a first parse sends nothing" "$(p)" ""
expect "the key-down goes out, its key-up waits for the timer" "$(p "ALT + LEFT" -- 0)" "CTRL,Left,down"
expect "the record names the chord waiting for its release" "$(cat "$record" 2>/dev/null | tr '\t' '|')" "CTRL|Left"
expect "the reload's parse sends the dropped release" "$(p)" "CTRL,Left,up"
expect "and removes the record" "$([[ -e $record ]] && echo kept || echo removed)" "removed"
expect "the parse after it sends nothing more" "$(p)" ""

# 2. The timer ran: nothing is left to release.
expect "a release that ran" "$(p "SUPER + C" -- 1)" "CTRL,C,down CTRL,C,up"
expect "leaves no record" "$([[ -e $record ]] && echo kept || echo removed)" "removed"
expect "and nothing to send at the next parse" "$(p)" ""

# 3. A repeating key (two key-downs before the first key-up): one record line until the last key-up ran.
expect "a repeat before the first key-up, one key-up ran" "$(p "ALT + RIGHT" "ALT + RIGHT" -- 1)" "CTRL,Right,down CTRL,Right,down CTRL,Right,up"
expect "one record line for the chord still waiting" "$(tr '\t' '|' <"$record" 2>/dev/null)" "CTRL|Right"
expect "the reload releases it once" "$(p)" "CTRL,Right,up"

# 4. Two chords dropped together (Command+Backspace's first chord and a word key): both released, in a stable order.
p "SUPER + BACKSPACE" "ALT + LEFT" -- 0 >/dev/null
expect "two dropped releases, both sent" "$(p)" "CTRL,Left,up SHIFT,Home,up"

# 5. A record line that is no forwarded chord is never sent (only the chords this file binds are released).
printf 'CTRL\tLeft\nCTRL ALT\tDelete\n\tF4\n' >"$record"
expect "a foreign record line is ignored" "$(p)" "CTRL,Left,up"

# 6. Verify mode (Hyprland --verify-config parses the config with a running instance's signature): nothing written, nothing
# consumed.
printf 'CTRL\tLeft\n' >"$record"
expect "verify mode sends no release" "$(GF_VERIFYING=1 p)" ""
expect "verify mode leaves the running instance's record" "$(tr '\t' '|' <"$record" 2>/dev/null)" "CTRL|Left"
rm -f "$record"
expect "verify mode: a key-down is still dispatched" "$(GF_VERIFYING=1 p "ALT + LEFT" -- 0)" "CTRL,Left,down"
expect "verify mode writes no record" "$([[ -e $record ]] && echo written || echo none)" "none"

# 7. No signature or no runtime directory: nothing recorded, the forwarding itself unchanged.
rm -f "$tmp/run/"*
expect "no signature: the chord still goes out" \
  "$(env -i PATH="$PATH" GF_ROOT="$root" XDG_RUNTIME_DIR="$tmp/run" lua "$tmp/parse.lua" "ALT + LEFT" -- 0 | tr '\n' ' ' | sed 's/ $//')" "CTRL,Left,down"
expect "no signature: no record" "$(ls -A "$tmp/run")" ""
expect "no runtime directory: the chord still goes out" \
  "$(env -i PATH="$PATH" GF_ROOT="$root" HYPRLAND_INSTANCE_SIGNATURE="$sig" lua "$tmp/parse.lua" "ALT + LEFT" -- 0 | tr '\n' ' ' | sed 's/ $//')" "CTRL,Left,down"

((fail == 0)) && echo "PASS: forward_release"
exit "$fail"
