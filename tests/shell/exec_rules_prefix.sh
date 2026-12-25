#!/usr/bin/env bash
# Hyprland's exec reads a leading `[...]` as window rules for the window the command opens, not as shell: a key whose
# command starts with the shell test `[ -f ... ]` loses that test and runs the rest, `&& ...`, as a broken command, so
# the key does nothing (Ctrl-Super-X, dictation). bindings.lua runs under a stub of `hl` in a real session's environment,
# with every optional tool present (grassfield.probe answers yes), and no exec command may start with `[`.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/exec-rules.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fail=0
check() { if "$@"; then echo "PASS: $desc"; else echo "FAIL: $desc"; fail=1; fi; }

if ! command -v lua >/dev/null; then
  echo "SKIP: no Lua interpreter (exec rules prefix)"
  exit 0
fi

cat >"$tmp/run.lua" <<'LUA'
local repo = arg[1]
package.path = repo .. "/config/hypr/?.lua;" .. package.path
local execs = {}
local function proxy(path)
  return setmetatable({}, { __index = function(_, k) return proxy(path .. "." .. k) end,
                            __call = function(_, ...)
                              local args = { ... }
                              if path == "dsp.exec_cmd" then execs[#execs + 1] = tostring(args[1]) end
                              return { dsp = path, args = args }
                            end })
end
package.preload["grassfield.probe"] = function() return { on_path = function() return true end } end
hl = setmetatable({ bind = function() end }, { __index = function() return function() end end })
hl.dsp = proxy("dsp")
dofile(repo .. "/config/hypr/grassfield/bindings.lua")
for _, c in ipairs(execs) do print(c) end
LUA

out=$(env -u GRASSFIELD_DEV GRASSFIELD_SESSION=1 lua "$tmp/run.lua" "$root")
desc="the bindings start commands at all (the stub saw exec commands)"
check bash -c '[ -n "$1" ]' _ "$out"
desc="the dictation key's command is among them"
check bash -c 'grep -q "dictation" <<<"$1"' _ "$out"
desc="no exec command starts with [ (Hyprland would read it as window rules)"
check bash -c '! grep -qE "^[[:space:]]*\[" <<<"$1"' _ "$out"

exit $fail
