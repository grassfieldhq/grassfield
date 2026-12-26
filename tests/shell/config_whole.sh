#!/usr/bin/env bash
# A configuration that Hyprland stopped before its end is read again, twice at most per session (config/hypr/grassfield/whole.lua): run by a plain
# Lua interpreter against a stub of Hyprland's `hl`, with the modules present or not. Needs `lua`.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
if ! command -v lua >/dev/null; then echo "SKIP: no Lua interpreter"; exit 0; fi
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/config-whole.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fail=0
expect() { if [[ $2 == "$3" ]]; then echo "PASS: $1"; else echo "FAIL: $1: got [$2], want [$3]"; fail=1; fi; }
mkdir -p "$tmp/hypr/sig_1"
# One reading of the configuration: `lost` the modules that were not read. Prints how many times it asks to be read again.
read_config() {
  env XDG_RUNTIME_DIR="${2-$tmp}" HYPRLAND_INSTANCE_SIGNATURE="${3-sig_1}" lua - "$root" "$1" <<'LUA'
local asked, handler = 0, nil
hl = { on = function(name, fn) if name == "config.reloaded" then handler = fn end end, exec_cmd = function(c) if c:find("hyprctl reload", 1, true) then asked = asked + 1 end end }
print = function() end
local M = dofile(arg[1] .. "/config/hypr/grassfield/whole.lua")
-- A module that was stopped leaves an empty table (Hyprland 0.57's require), one never reached leaves nothing.
for _, name in ipairs(M.MODULES) do
  local lost = (" " .. arg[2] .. " "):find(" " .. name .. " ", 1, true)
  package.loaded["grassfield." .. name] = not lost and (name == "core" or { ok = true }) or (name == "bindings" and {} or nil)
end
handler()
io.write(asked, "\n")
LUA
}
expect "a configuration read to its end asks for nothing" "$(read_config "")" 0
expect "the bindings were left out: it is read again" "$(read_config "bindings forwarding")" 1
expect "still left out: once more" "$(read_config "bindings")" 1
expect "a module that always fails is not read for ever" "$(read_config "bindings")" 0
expect "a new session starts its own count" "$(mkdir -p "$tmp/hypr/sig_2"; read_config "bindings" "$tmp" sig_2)" 1
expect "no runtime folder, or an odd signature: nothing" "$(read_config "bindings" "")$(read_config "bindings" "$tmp" "../x")" 00
grep -q '^pcall(require, "grassfield.whole")' "$root/config/hypr/session.lua" && [[ $(grep -n 'grassfield.whole' "$root/config/hypr/session.lua" | cut -d: -f1) -lt $(grep -n 'require("grassfield.omarchy")' "$root/config/hypr/session.lua" | cut -d: -f1) ]] &&
  echo "PASS: session.lua loads it first" || { echo "FAIL: session.lua does not load it first"; fail=1; }
exit $fail
