#!/usr/bin/env bash
# config/hypr/grassfield/whole.lua: a configuration Hyprland stopped before its end is read again, twice at most in a row, at the start
# of the session as hours later; one read to its end asks for nothing. Every module of the folder is watched, or named here.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
lua=$(command -v lua5.5 || command -v lua || true)
[[ -n $lua ]] || { echo "SKIP: no Lua interpreter"; exit 0; }
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/whole.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fail=0
check() { if "$@"; then echo "PASS: $desc"; else echo "FAIL: $desc"; fail=1; fi; }
mkdir -p "$tmp/hypr/sig_1"
cat >"$tmp/case.lua" <<'LUA'
package.path = arg[1] .. "/config/hypr/?.lua;" .. package.path
local asked, handler = 0, nil
hl = { on = function(name, f) assert(name == "config.reloaded"); handler = f end, exec_cmd = function(c) assert(c:find("hyprctl reload")); asked = asked + 1 end }
print = function() end
local M = require("grassfield.whole")
local function read(lost) -- one reading of the configuration: every module there, but `lost`
  for _, m in ipairs(M.MODULES) do package.loaded["grassfield." .. m] = m ~= lost and true or {} end
  asked = 0; handler(); io.write(asked, " ")
end
read(); read("keys"); read("bindings"); read("keys"); read(); read("input"); read("system"); read("core"); read()
local listed = {}
for _, m in ipairs(M.MODULES) do listed[m] = true end
for i = 2, #arg do if not listed[arg[i]] then io.write("unwatched:", arg[i], " ") end end
LUA
modules=(); for f in "$root"/config/hypr/grassfield/*.lua; do modules+=("$(basename "$f" .lua)"); done
out=$(XDG_RUNTIME_DIR=$tmp HYPRLAND_INSTANCE_SIGNATURE=sig_1 "$lua" "$tmp/case.lua" "$root" "${modules[@]}" 2>&1 || true)
desc="read again twice at most in a row, and again after a whole reading (${out%% u*})"
check test "$(cut -d' ' -f1-9 <<<"$out")" = "0 1 1 0 0 1 1 0 0"
desc="every module is watched but those that may be absent"
check test "$(grep -o 'unwatched:[a-z]*' <<<"$out" | cut -d: -f2 | sort | tr '\n' ' ')" = "compositor probe qttheme whole "
out=$(env -u XDG_RUNTIME_DIR HYPRLAND_INSTANCE_SIGNATURE='../x' "$lua" "$tmp/case.lua" "$root" 2>&1 || true)
desc="without a folder for the count, nothing is asked for"
check test "$(cut -d' ' -f1-9 <<<"$out")" = "0 0 0 0 0 0 0 0 0"
exit "$fail"
