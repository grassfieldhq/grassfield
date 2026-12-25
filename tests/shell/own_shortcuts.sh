#!/usr/bin/env bash
# The person's own keyboard shortcuts (A2a-30, ADR-0083): config/hypr/grassfield/shortcuts.lua read by bindings.lua and forwarding.lua, run
# by a plain Lua interpreter against a stub of Hyprland's `hl`. Settings writes the file (Bindings.serializeChanges; the same rules in
# tests/unit/tst_ownshortcuts.qml).
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
if ! command -v lua >/dev/null; then echo "SKIP: no Lua interpreter"; exit 0; fi
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/own-shortcuts.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fail=0
check() { if "$@"; then echo "PASS: $desc"; else echo "FAIL: $desc"; fail=1; fi; }
cat >"$tmp/run.lua" <<'LUA'
local repo = arg[1]
local function proxy(path)
  return setmetatable({}, { __index = function(_, k) return proxy(path .. "." .. k) end,
                            __call = function(_, ...) return { dsp = path, args = { ... } } end })
end
hl = setmetatable({
  bind = function(keys, d, opts)
    if not (opts and opts.release) then print(keys .. " = " .. tostring(opts and opts.description)) end
  end,
  get_layers = function() return {} end, get_config = function() return nil end,
}, { __index = function() return function() end end })
hl.dsp = proxy("dsp")
package.path = repo .. "/config/hypr/?.lua;" .. package.path
dofile(repo .. "/config/hypr/grassfield/bindings.lua")
dofile(repo .. "/config/hypr/grassfield/forwarding.lua")
LUA
binds() { env -i PATH="$PATH" HOME="$tmp/home" GRASSFIELD_CONFIG_HOME="$tmp/cfg" lua "$tmp/run.lua" "$root"; }
write() { mkdir -p "$tmp/cfg"; printf 'return {\n%s\n}\n' "$1" >"$tmp/cfg/shortcuts.lua"; }
has() { grep -qxF -- "$1" <<<"$out"; }
hasnt() { ! grep -qF -- "$1" <<<"$out"; }

plain=$(binds)
desc="without the file every shortcut keeps its keys"
check test "$(grep -cxF "SUPER + SPACE = Search" <<<"$plain")" = 1
write ""
out=$(binds)
desc="an empty list changes nothing"
check test "$out" = "$plain"

write '  { "Lock screen", "SUPER + CTRL + Q", "SUPER + CTRL + L" },
  { "Show the tiling options of the window", "SUPER + CTRL + code:46", "" },
  { "Search", "SUPER + SPACE", "SUPER + J" },
  { "Files", "XF86Explorer", "SUPER + ALT + E" },'
out=$(binds)
desc="a changed shortcut has its new keys and not its old ones"
check has "SUPER + CTRL + L = Lock screen"
check hasnt "SUPER + CTRL + Q ="
desc="a shortcut switched off is bound to nothing"
check hasnt "Show the tiling options of the window"
desc="a key given to an action goes to it, not to the application in front"
check has "SUPER + J = Search"
check hasnt "Command+J in the application"
check has "SUPER + K = Command+K in the application"
desc="a media key stays beside the keys added to its action"
check has "XF86Explorer = Files"
check has "SUPER + ALT + E = Files"

write '  { "Terminal", "SUPER + RETURN", "SUPER + SPACE" },'
out=$(binds)
desc="keys taken without a word from the action that had them are the person's choice alone (a new version's own shortcut, too)"
check has "SUPER + SPACE = Terminal"
check test "$(grep -c '^SUPER + SPACE = ' <<<"$out")" = 1

write '  { "Keyboard shortcuts", "SUPER + slash", "SUPER + F1" },'
out=$(binds)
desc="the second keys of an action go with its first ones"
check has "SUPER + F1 = Keyboard shortcuts"
check hasnt "SUPER + SHIFT + slash"

write '  { "Search", "SUPER + F9", "SUPER + K" },
  { "Nothing of that name", "SUPER + SPACE", "" },
  { "Mail", "XF86Mail", "K" },
  { "Mail", "XF86Mail", "CTRL + C" },
  { "Mail", "XF86Mail", "SUPER + K\"}) os.execute(\"touch '"$tmp"'/ran\") --" },
  os.execute("touch '"$tmp"'/ran"),'
out=$(binds)
desc="a line of another version, keys that could not be typed any more, and code change nothing; nothing runs"
check test ! -e "$tmp/ran"
check has "SUPER + SPACE = Search"
check hasnt "K = Mail"
check hasnt "CTRL + C = Mail"
exit "$fail"
