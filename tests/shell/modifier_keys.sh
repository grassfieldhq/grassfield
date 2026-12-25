#!/usr/bin/env bash
# Modifier keys (Settings > Keyboard; cahier des charges R-6.14.11, ADR-0079 section 6): config/hypr/grassfield/input.lua turns the two
# choices of keyboard.lua into xkb options from its own list, added after the options the session already has, the person's own
# input.lua included. The vectors of tests/fixtures/modifier-vectors.json hold Settings' Keyboard.js to the same answers
# (tst_settingskeyboard.qml); the whole session.lua is run to see the order; and xkbcli says what the keys then are, on a QWERTY and
# an AZERTY layout: the Compose key is always somewhere, one Ctrl and one Super always stay. Needs `lua`.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
command -v lua >/dev/null || { echo "SKIP: no Lua interpreter"; exit 0; }
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/modifier-keys.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fail=0
check() { if "$@"; then echo "PASS: $desc"; else echo "FAIL: $desc"; fail=1; fi; }

cat >"$tmp/stub.lua" <<'LUA'
-- Hyprland's `hl` as far as input.lua uses it: hl.config merges, hl.get_config reads what was set.
local repo = os.getenv("REPO")
input, order = {}, {}
local function deep(path)
  return setmetatable({}, { __index = function(t, k) local v = deep(path .. "." .. k); rawset(t, k, v); return v end,
                            __call = function(_, ...) return { dsp = path, args = { ... } } end })
end
hl = deep("hl")
hl.config = function(t) for k, v in pairs(t.input or {}) do input[k] = v; if k == "kb_options" then order[#order + 1] = v end end end
hl.get_config = function(key) return input[key:match("^input%.(.+)$")] end
hl.env = function() end
package.path = repo .. "/config/hypr/?.lua;" .. package.path
LUA

# --- the shared vectors ---
python3 -I - "$root/tests/fixtures/modifier-vectors.json" >"$tmp/vectors.tsv" <<'PY'
import json, sys
for v in json.load(open(sys.argv[1], encoding="utf-8")):
    print("|".join(v[k] for k in ("current", "caps", "super", "options", "capsBy", "superBy")))
PY
cat >"$tmp/vectors.lua" <<'LUA'
dofile(os.getenv("TMPCASE") .. "/stub.lua")
local m = require("grassfield.input")
local n = 0
for line in io.lines(arg[1]) do
  local f = {}
  for field in (line .. "|"):gmatch("([^|]*)|") do f[#f + 1] = field end
  local options, caps_by, super_by = m.modifier_options(f[1], f[2], f[3])
  if options ~= f[4] or caps_by ~= f[5] or super_by ~= f[6] then print("BAD", line, options, caps_by, super_by) end
  n = n + 1
end
print("vectors " .. n)
LUA
out=$(REPO=$root TMPCASE=$tmp HOME=$tmp/none lua "$tmp/vectors.lua" "$tmp/vectors.tsv" 2>&1)
desc="the options of every vector ($(wc -l <"$tmp/vectors.tsv")): added at the end, only Compose moves off Caps Lock, an option that has the key wins"
check test "$out" = "vectors $(wc -l <"$tmp/vectors.tsv")"
grep BAD <<<"$out" || true

# --- the whole session: Omarchy's input, then the person's own input.lua, then the choices ---
cat >"$tmp/session.lua" <<'LUA'
dofile(os.getenv("TMPCASE") .. "/stub.lua")
hl.plugin = { load = function() end }
package.preload["grassfield.compositor"] = function()
  return { choose = function() return nil, "none" end, verifying = function() return true end, remember = function() end }
end
local ok, err = pcall(dofile, os.getenv("REPO") .. "/config/hypr/session.lua")
if not ok then print("error " .. tostring(err)) end
print("options " .. tostring(input.kb_options))
print("sensitivity " .. tostring(input.sensitivity))
LUA
session() { # session <keyboard.lua> [the person's input.lua]
  rm -rf "$tmp/s"
  mkdir -p "$tmp/s/cfg" "$tmp/s/home/.config/hypr" "$tmp/s/omarchy/default/hypr"
  printf 'o = o or {}\n' >"$tmp/s/omarchy/default/hypr/helpers.lua"
  : >"$tmp/s/omarchy/default/hypr/envs.lua"
  printf 'hl.config({ input = { kb_layout = "fr", kb_options = "compose:caps,shift:both_capslock_cancel" } })\n' >"$tmp/s/omarchy/default/hypr/input.lua"
  printf '%s\n' "$1" >"$tmp/s/cfg/keyboard.lua"
  [[ -z ${2:-} ]] || printf '%s\n' "$2" >"$tmp/s/home/.config/hypr/input.lua"
  env -i PATH="$PATH" REPO="$root" TMPCASE="$tmp" HOME="$tmp/s/home" OMARCHY_PATH="$tmp/s/omarchy" GRASSFIELD_CONFIG_HOME="$tmp/s/cfg" \
    XDG_STATE_HOME="$tmp/s/state" lua "$tmp/session.lua" 2>&1 | grep '^options\|^sensitivity\|^error' | paste -sd' '
}
desc="without a choice the session's options are left alone"
check test "$(session 'return { repeat_rate = 25 }')" = "options compose:caps,shift:both_capslock_cancel sensitivity 0"
desc="a choice is added to Omarchy's options, Compose moving off Caps Lock"
check test "$(session 'return { modifier_caps = "ctrl", modifier_super = "swap_alt" }')" = "options shift:both_capslock_cancel,ctrl:nocaps,compose:rctrl,altwin:swap_lalt_lwin sensitivity 0"
desc="the person's own input.lua is read first: its options are the ones added to, and its other values stay"
check test "$(session 'return { modifier_caps = "swap_ctrl" }' 'hl.config({ input = { kb_options = "compose:menu,kpdl:dot", sensitivity = 0.7 } })')" = "options compose:menu,kpdl:dot,ctrl:swapcaps sensitivity 0.7"
desc="...and an option of theirs that already gives the key a role wins"
check test "$(session 'return { modifier_caps = "escape", modifier_super = "swap_alt" }' 'hl.config({ input = { kb_options = "caps:super" } })')" = "options caps:super,altwin:swap_lalt_lwin sensitivity 0"
desc="a value that is not on the list changes nothing"
check test "$(session 'return { modifier_caps = "caps:none", modifier_super = "altwin:meta_alt" }')" = "options compose:caps,shift:both_capslock_cancel sensitivity 0"

# --- what the keys are then ---
if ! command -v xkbcli >/dev/null; then
  echo "SKIP: xkbcli (libxkbcommon) is not installed: the keymaps NOT VERIFIED"
  exit $fail
fi
key() { # key <layout> <options> <xkb key>: its first symbol, or nothing
  xkbcli compile-keymap --layout "$1" --options "$2" 2>/dev/null | tr -d '\n\t ' | grep -o "key<$3>{[^}]*}" | sed -n 's/.*\[\([A-Za-z0-9_]*\)[],].*/\1/p'
}
C=shift:both_capslock_cancel
for layout in us fr; do
  desc="$layout: swapped, Caps Lock is Ctrl, the left Ctrl is Compose (what Caps Lock was); the right Ctrl stays"
  check test "$(key $layout "$C,ctrl:nocaps,compose:lctrl" CAPS) $(key $layout "$C,ctrl:nocaps,compose:lctrl" LCTL) $(key $layout "$C,ctrl:nocaps,compose:lctrl" RCTL)" = "Control_L Multi_key Control_R"
  desc="$layout: swapped where Caps Lock is Caps Lock (Omarchy 4.5): the left Ctrl is Caps Lock, the right one Compose"
  check test "$(key $layout ctrl:swapcaps,compose:rctrl CAPS) $(key $layout ctrl:swapcaps,compose:rctrl LCTL) $(key $layout ctrl:swapcaps,compose:rctrl RCTL)" = "Control_L Caps_Lock Multi_key"
  desc="$layout: Caps Lock as one more Ctrl, or as Esc, Compose on the right Ctrl"
  check test "$(key $layout "$C,ctrl:nocaps,compose:rctrl" CAPS) $(key $layout "$C,ctrl:nocaps,compose:rctrl" LCTL) $(key $layout "$C,ctrl:nocaps,compose:rctrl" RCTL) $(key $layout "$C,caps:escape,compose:rctrl" CAPS)" = "Control_L Control_L Multi_key Escape"
  desc="$layout: the left Alt and Super change places; the right-hand keys (AltGr on AZERTY) do not"
  altgr=$(key $layout "" RALT)
  check test "$(key $layout altwin:swap_lalt_lwin LALT) $(key $layout altwin:swap_lalt_lwin LWIN) $(key $layout altwin:swap_lalt_lwin RALT) $(key $layout altwin:swap_lalt_lwin RWIN)" = "Super_L Alt_L $altgr Super_R"
done
exit $fail
