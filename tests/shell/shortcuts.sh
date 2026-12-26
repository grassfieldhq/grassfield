#!/usr/bin/env bash
# The person's own chords (R-6.14.11, ADR-0079 section 6; docs/specs/settings.md "Shortcuts"): config/hypr/grassfield/shortcuts.lua run by a
# plain Lua interpreter against a stub of Hyprland's `hl` table. What is proved: the file is data (hostile content runs nothing and
# is ignored whole, the vectors of tests/fixtures/shortcuts-vectors.json that ui/Grassfield/Ui/Chords.js answers the same way in
# tests/unit/tst_chords.qml); a FIFO, a symlink or a directory in its place never blocks the configuration; a chord moves its
# shortcut and nothing else; Lock, Stop an App and stopping a recording keep their own key whatever the file says; a chord that is
# taken leaves the default. Whether Hyprland then delivers the key is the real session's check. Needs `lua` and `python3`.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
if ! command -v lua >/dev/null; then echo "SKIP: no Lua interpreter"; exit 0; fi
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/shortcuts.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fail=0
check() { if "$@"; then echo "PASS: $desc"; else echo "FAIL: $desc"; fail=1; fi; }

# --- the reader, on the shared vectors ---
python3 -I - "$root/tests/fixtures/shortcuts-vectors.json" "$tmp" <<'PY'
import json, pathlib, sys
out = pathlib.Path(sys.argv[2])
want = []
for i, case in enumerate(json.load(open(sys.argv[1], encoding="utf-8"))):
    (out / f"case{i}").write_bytes(case["text"].encode())
    chords = case["chords"]
    want.append(f"{case['name']}\t" + ("refused" if chords is None else " ".join(sorted(f"{k}={v}" for k, v in chords.items()))))
(out / "want").write_text("\n".join(want) + "\n", encoding="utf-8")
PY
cat >"$tmp/parse.lua" <<'LUA'
package.path = arg[1] .. "/config/hypr/?.lua;" .. package.path
os.execute = function() print("RAN") end
local shortcuts = require("grassfield.shortcuts")
local i = 0
for line in io.lines(arg[2] .. "/want") do
  local f = assert(io.open(arg[2] .. "/case" .. i, "rb"))
  local text = f:read("a")
  f:close()
  local chords, why = shortcuts.parse(text)
  local parts = {}
  for id, chord in pairs(chords or {}) do parts[#parts + 1] = id .. "=" .. chord end
  table.sort(parts)
  assert(chords or type(why) == "string", "a refusal says why")
  print(line:match("^[^\t]*") .. "\t" .. (chords and table.concat(parts, " ") or "refused"))
  i = i + 1
end
LUA
lua "$tmp/parse.lua" "$root" "$tmp" >"$tmp/got"
desc="every shared vector gets the same answer from the Lua reader ($(wc -l <"$tmp/want") files, hostile ones refused whole, none of them run)"
check diff "$tmp/want" "$tmp/got"

# --- applying a file to the real table ---
cat >"$tmp/apply.lua" <<'LUA'
local repo = arg[1]
package.path = repo .. "/config/hypr/?.lua;" .. package.path
local binds, order = {}, 0
local handles = arg[2] ~= "no-handles"
-- What Hyprland 0.56 compares when a handle is removed: the modifiers and the key, and it knows no key for `code:` ones.
local function parsed(keys)
  local mods, key = keys:match("^(.*)%+%s*(%S+)$")
  return (mods or "") .. "|" .. ((key or keys):find("^code:") and "" or key or keys)
end
local function proxy(path)
  return setmetatable({}, { __index = function(_, k) return proxy(path .. "." .. k) end,
                            __call = function(_, ...) return { dsp = path, args = { ... } } end })
end
hl = setmetatable({
  bind = function(keys, d, opts)
    order = order + 1
    local at = order
    binds[at] = { keys = keys, d = d, opts = opts or {} }
    return handles and {
      set_enabled = function(_, on) if not on then binds[at] = nil end end,
      remove = function()
        local same = parsed(keys)
        for other, b in pairs(binds) do if parsed(b.keys) == same then binds[other] = nil end end
      end,
    } or nil
  end,
  unbind = function(keys) for at, b in pairs(binds) do if b.keys == keys then binds[at] = nil end end end,
  get_config = function(key) if key == "input.kb_layout" then return "us,fr" end end,
  get_layers = function() return {} end,
}, { __index = function() return function() end end })
hl.dsp = proxy("dsp")
-- What the person's own user.lua binds is not Grassfield's to take away.
hl.bind("SUPER + M", { dsp = "mine", args = {} }, { description = "mine" })
require("grassfield.bindings")
require("grassfield.forwarding")
require("grassfield.system")
require("grassfield.shortcuts").apply()
local function shown(arg_)
  if type(arg_) ~= "table" then return tostring(arg_):sub(1, 60) end
  local k, v = next(arg_)
  return tostring(k) .. "=" .. tostring(v)
end
local out = {}
for _, b in pairs(binds) do
  local flags = {}
  for _, k in ipairs({ "locked", "repeating", "release", "mouse" }) do if b.opts[k] then flags[#flags + 1] = k end end
  out[#out + 1] = tostring(b.opts.description) .. "\t" .. b.keys .. "\t" .. table.concat(flags, ",") .. "\t" .. (type(b.d) == "table" and shown(b.d.args[1]) or "function")
end
table.sort(out)
print(table.concat(out, "\n"))
LUA
apply() { # apply NAME [lines...]: the table bound with these lines in the person's file
  local name=$1; shift
  mkdir -p "$tmp/$name"
  if (($#)); then { echo "return {"; printf '  %s\n' "$@"; echo "}"; } >"$tmp/$name/shortcuts.lua"; fi
  run_table "$name"
}
run_table() { env -i PATH="$PATH" HOME="$tmp" GRASSFIELD_CONFIG_HOME="$tmp/$1" timeout 20 lua "$tmp/apply.lua" "$root" "${2:-handles}" >"$tmp/$1.out" 2>&1; }
moved() { diff <(grep -v '^grassfield:' "$tmp/default.out") <(grep -v '^grassfield:' "$tmp/$1.out") | grep '^[<>]' || true; }

apply default
desc="without a file every shortcut has its default ($(grep -c . "$tmp/default.out") binds), one bind per chord of Grassfield's own"
check bash -c '[[ $(grep -v "^mine" "$1" | cut -f2 | sort | uniq -d | wc -l) == 0 && $(wc -l <"$1") -gt 100 ]]' _ "$tmp/default.out"

apply one 'overview = "SUPER + code:19",'
desc="a chord moves its shortcut and nothing else (Overview: Ctrl+Up goes, Super+0 comes, the same request)"
check diff <(printf '%s\n' $'< Overview\tCTRL + UP\t\tgfkey/1 overview toggle' $'> Overview\tSUPER + code:19\t\tgfkey/1 overview toggle') <(moved one)

apply protect 'lock_screen = "SUPER + L",' 'force_quit_applications = "SUPER + ALT + K",' 'stop_the_screen_recording = "SUPER + ALT + code:19",'
desc="Lock, Stop an App and stopping a recording gain a second chord and never lose their own"
check bash -c '! grep -q "^<" <<<"$1" && [[ $(grep -c "^>" <<<"$1") == 3 ]]' _ "$(moved protect)"
apply steal 'search = "SUPER + CTRL + Q",' 'overview = "SUPER + ALT + ESCAPE",' 'apps = "SUPER + CTRL + ESCAPE",' 'terminal = "SUPER + C",' 'hide_app = "CTRL + code:12",' 'emoji_characters = "SUPER + TAB",'
desc="a chord another shortcut keeps is not given: the keys that protect the person, the forwarded keys, the numbered ones, the switcher's"
check bash -c '[[ -z $1 && $(grep -c "keeps its default: its chord is taken" "$2") == 6 ]]' _ "$(moved steal)" "$tmp/steal.out"
desc="the three protective shortcuts are the ones the table keeps"
check bash -c '[[ $(cat "$1"/config/hypr/grassfield/{bindings,forwarding,system}.lua | grep -oE "^keep\(\"[^\"]*\", \"[^\"]*\"" | sort | tr "\n" ";") == \
  "keep(\"SUPER + ALT + ESCAPE\", \"Force Quit Applications\";keep(\"SUPER + CTRL + ESCAPE\", \"Stop the screen recording\";keep(\"SUPER + CTRL + Q\", \"Lock screen\";" ]]' _ "$root"

apply swap 'search = "CTRL + UP",' 'overview = "SUPER + SPACE",'
desc="two shortcuts can trade their chords (Search and Overview); the dedicated Search key stays"
check bash -c '[[ $(grep -c "^>" <<<"$1") == 2 ]] && grep -qF "> Search	CTRL + UP		gfkey/1 search toggle" <<<"$1" && grep -qF "> Overview	SUPER + SPACE		gfkey/1 overview toggle" <<<"$1" && grep -q "^Search	XF86Search" "$2"' _ "$(moved swap)" "$tmp/swap.out"
apply chain 'terminal = "SUPER + SPACE",' 'search = "CTRL + UP",'
desc="a chord whose shortcut cannot move leaves the chain at its defaults: nothing is lost, nothing is bound twice"
check bash -c '[[ -z $1 ]] && grep -q "terminal keeps its default" "$2" && grep -q "search keeps its default" "$2"' _ "$(moved chain)" "$tmp/chain.out"

apply several 'close_window = "SUPER + SHIFT + W",' 'apps = "F6",' 'screenshot_and_recording_options = "PRINT",' 'screenshot_of_a_selection = "SUPER + SHIFT + S",'
desc="one chord takes the place of every default of its shortcut (Close window, a keypad twin), never of a dedicated key"
check bash -c 'grep -c "^Close window" "$1" | grep -qx 1 && grep -q "^Apps	F6" "$1" && grep -q "^Apps	XF86LaunchA" "$1" && ! grep -q "^Apps	F4" "$1" &&
  grep -c "^Screenshot and recording options" "$1" | grep -qx 1 && grep -c "^Screenshot of a selection" "$1" | grep -qx 1' _ "$tmp/several.out"
apply flags 'zoom_in = "SUPER + ALT + Z",' 'volume_up = "SUPER + F12",' 'previous_input_source = "SUPER + ALT + SPACE",'
desc="the flags of a shortcut follow it (a held key repeats, the volume and the input source work at the lock screen)"
check bash -c 'grep -q "^Zoom in	SUPER + ALT + Z	repeating	" "$1" && grep -q "^Volume up	SUPER + F12	locked,repeating	" "$1" && grep -q "^Volume up	XF86AudioRaiseVolume	locked,repeating" "$1" && grep -q "^Previous input source	SUPER + ALT + SPACE	locked	" "$1"' _ "$tmp/flags.out"
apply bycode 'zoom_in = "SUPER + ALT + Z",'
desc="a shortcut on a key taken by its place moves alone: the others with the same modifiers stay (Hyprland 0.56 removes them together)"
check bash -c '[[ $(grep -c "^<" <<<"$1") == 1 && $(grep -c "^>" <<<"$1") == 1 ]] && grep -q "^< Zoom in	SUPER + ALT + code:21	" <<<"$1"' _ "$(moved bycode)"
apply cycle 'next_window = "SUPER + F6",'
desc="the raise that follows the window cycling moves with it (one bind, both steps)"
check bash -c '[[ $(grep -c "ALT + TAB" "$1") == 0 ]] && grep -q "^Next window	SUPER + F6		function" "$1"' _ "$tmp/cycle.out"
apply mine 'minimize_window = "SUPER + ALT + M",'
desc="what the person's own user.lua bound on a chord Grassfield leaves is still there"
check bash -c 'grep -q "^mine	SUPER + M	" "$1" && ! grep -q "^Minimize window	SUPER + M	" "$1"' _ "$tmp/mine.out"
run_table one no-handles
desc="a Hyprland whose hl.bind returns no handle: the default is unbound by its keys"
check bash -c '! grep -q "^Overview	CTRL + UP	" "$1" && grep -q "^Overview	SUPER + code:19" "$1"' _ "$tmp/one.out"
apply twice 'something_else = "SUPER + J",' 'switch_application = "SUPER + J",'
desc="the same chord twice: the file is ignored whole"
check bash -c '[[ -z $1 ]] && grep -q "ignored (a shortcut or a chord is there twice)" "$2"' _ "$(moved twice)" "$tmp/twice.out"
apply unknown 'something_else = "SUPER + J",' 'switch_application = "SUPER + K",'
desc="a shortcut this version does not have, or whose keys are fixed, changes nothing"
check test -z "$(moved unknown)"

for kind in fifo symlink directory huge; do
  mkdir -p "$tmp/$kind"
  case $kind in
    fifo) mkfifo "$tmp/fifo/shortcuts.lua" ;;
    symlink) ln -s /dev/zero "$tmp/symlink/shortcuts.lua" ;;
    directory) mkdir "$tmp/directory/shortcuts.lua" ;;
    huge) head -c 4000000 /dev/zero | tr '\0' 'x' >"$tmp/huge/shortcuts.lua" ;;
  esac
  desc="a $kind in the file's place: every default, at once"
  check bash -c '[[ $1 == 0 && -z $2 ]]' _ "$(run_table "$kind" && echo 0 || echo "rc $?")" "$(moved "$kind")"
done
exit $fail
