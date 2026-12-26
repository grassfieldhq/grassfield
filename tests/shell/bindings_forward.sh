#!/usr/bin/env bash
# GF-024 / A11Y-04, ADR-0078: Super with a letter reaches the application as its Ctrl chord, Ctrl+arrows and Ctrl+1..9 are the
# applications' (the Desktops are on Super+Alt+arrows and Super+Ctrl+1..9, and on Ctrl too when Settings asks), Ctrl+Up stays
# Overview; word navigation works through Alt+arrows too (forwarded as the Ctrl chord), terminals keep their Alt+arrows, and
# Super+1..9 / Super+Up reach the keys Grassfield Files and Preview advertise (Ctrl+1..4, Ctrl+9, Ctrl+Up). bindings.lua and forwarding.lua in config/hypr/grassfield
# run by a plain Lua interpreter against a stub of Hyprland's `hl` table: what each bind sends is checked, not whether
# Hyprland delivers it (that is the nested check in docs/owner-setup/real-session.md section 5). Needs `lua`.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
if ! command -v lua >/dev/null; then echo "SKIP: no Lua interpreter"; exit 0; fi
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/bindings-forward.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fail=0
check() { if "$@"; then echo "PASS: $desc"; else echo "FAIL: $desc"; fail=1; fi; }

cat >"$tmp/run.lua" <<'LUA'
local repo = arg[1]
local binds, dispatched, timers, active, windows = {}, {}, {}, nil, {}
local current = ""
local layers, listeners = {}, {}
local function proxy(path)
  return setmetatable({}, { __index = function(_, k) return proxy(path .. "." .. k) end,
                            __call = function(_, ...) return { dsp = path, args = { ... } } end })
end
hl = setmetatable({
  bind = function(keys, d, opts)
    -- Super alone has two binds for its release (the switcher's and Apps'); the first is kept here, the second under its own name.
    if binds[keys] and opts.release then keys = keys .. " tap" end
    -- A key bound twice is a clash.
    assert(binds[keys] == nil, "duplicate bind: " .. keys)
    binds[keys] = { d = d, opts = opts or {}, file = current }
  end,
  dispatch = function(d) dispatched[#dispatched + 1] = d end,
  timer = function(fn) timers[#timers + 1] = fn end,
  get_active_window = function() return active end,
  get_active_workspace = function() return { id = 1 } end,
  get_workspace_windows = function() return windows end,
  get_layers = function() return layers end,
  on = function(event, fn) listeners[event] = fn end,
  gesture = function() end,
}, { __index = function() return function() end end })
hl.dsp = proxy("dsp")
current = "bindings"
package.path = repo .. "/config/hypr/?.lua;" .. package.path
require("grassfield.bindings")
current = "forwarding"
package.path = repo .. "/config/hypr/?.lua;" .. package.path
require("grassfield.forwarding")

local function press(keys, class)
  active = class and { class = class } or nil
  dispatched, timers = {}, {}
  local b = assert(binds[keys], "no bind for " .. keys)
  if type(b.d) == "function" then b.d() end
  for _, t in ipairs(timers) do t() end  -- the oneshot key-up
  local out = {}
  for _, d in ipairs(dispatched) do
    local a = type(d.args[1]) == "table" and d.args[1] or {}
    out[#out + 1] = d.dsp:gsub("^dsp%.", "") .. "(" .. (a.mods or "") .. "," .. (a.key or "") .. "," .. (a.state or "") .. ")"
  end
  return table.concat(out, " ")
end
local function sent(keys, class, expect)
  local got = press(keys, class)
  print((got == expect and "ok" or "BAD") .. " " .. keys .. " [" .. tostring(class) .. "] -> " .. got)
end

-- The Desktops: Super+Alt+arrows and Super+Ctrl+1..9, with Shift the window goes along; Ctrl+arrows and Ctrl+1..9 are the
-- applications'. Overview keeps Ctrl+Up.
local function dsp_of(keys)
  local b = binds[keys]
  if not b then return "free" end
  local d = b.d
  if type(d) == "function" then
    dispatched = {}
    d()
    d = dispatched[1]
  end
  local a = d.args[1]
  if d.dsp == "dsp.event" then return (a:gsub("gfkey/1 ", ""):gsub(" ", ":")) end
  return d.dsp .. (type(a) == "table" and a.workspace and "(" .. a.workspace .. (a.follow and ",follow" or "") .. ")" or "")
end
for _, up in ipairs({ false, true }) do
layers = up and { { mapped = true, namespace = "grassfield-menubar" } } or {}
local line = {}
for _, k in ipairs({ "CTRL + LEFT", "CTRL + RIGHT", "CTRL + code:10", "CTRL + code:18", "CTRL + UP", "SUPER + ALT + LEFT", "SUPER + ALT + RIGHT",
  "SUPER + ALT + SHIFT + RIGHT", "SUPER + CTRL + code:12", "SUPER + CTRL + SHIFT + code:12" }) do line[#line + 1] = dsp_of(k) end
print((up and "desktops " or "without the shell ") .. table.concat(line, " "))
end
layers = {}
-- Super alone opens Apps on a clean tap only: not after another key, not held long, not over a full-screen window.
local function tap(...)
  local out = {}
  for _, e in ipairs({ ... }) do listeners["input.keyboard.key"](e[1], e[2], e[3]) end
  dispatched = {}
  binds["Super_L tap"].d()
  for _, d in ipairs(dispatched) do out[#out + 1] = d.args[1] end
  return #out > 0 and table.concat(out, " ") or "nothing"
end
print("tap clean " .. tap({ 133, 1000, 1 }, { 133, 1150, 0 }))
print("tap with a key " .. tap({ 133, 1000, 1 }, { 54, 1050, 1 }, { 54, 1080, 0 }, { 133, 1150, 0 }))
print("tap long " .. tap({ 133, 1000, 1 }, { 133, 1700, 0 }))
print("tap after Ctrl " .. tap({ 37, 900, 1 }, { 133, 1000, 1 }, { 133, 1150, 0 }, { 37, 1200, 0 }))
active = { class = "game", fullscreen = 2 }
print("tap in a game " .. tap({ 133, 1000, 1 }, { 133, 1150, 0 }))
active = nil
-- Alt+Tab: the windows by last use, the order read once per hold; a window that takes no input (another tier) is left out.
local function cycle_keys(...)
  local out = {}
  for _, k in ipairs({ ... }) do
    dispatched = {}
    binds[k].d()
    for _, d in ipairs(dispatched) do
      local a = d.args[1]
      out[#out + 1] = d.dsp == "dsp.focus" and a.window or (d.dsp == "dsp.window.cycle_next" and "hyprland") or nil
    end
  end
  return table.concat(out, " ")
end
windows = { { address = "0xc", focus_history_id = 2, mapped = true }, { address = "0xa", focus_history_id = 0, mapped = true },
  { address = "0xz", focus_history_id = 1, mapped = true, accepts_input = false }, { address = "0xb", focus_history_id = 1, mapped = true } }
print("cycle one " .. cycle_keys("ALT + TAB", "Alt_L"))
print("cycle held " .. cycle_keys("ALT + TAB", "ALT + TAB", "ALT + TAB", "ALT + SHIFT + TAB", "Alt_L"))
windows = { { address = "0xa", focus_history_id = 0, mapped = true } }
print("cycle single " .. cycle_keys("ALT + TAB", "Alt_L"))

-- Word navigation in a normal application: the Ctrl chord, key down then up.
sent("ALT + LEFT", "firefox", "send_key_state(CTRL,Left,down) send_key_state(CTRL,Left,up)")
sent("ALT + RIGHT", "org.kde.kate", "send_key_state(CTRL,Right,down) send_key_state(CTRL,Right,up)")
sent("ALT + SHIFT + LEFT", "firefox", "send_key_state(CTRL SHIFT,Left,down) send_key_state(CTRL SHIFT,Left,up)")
sent("ALT + SHIFT + RIGHT", "firefox", "send_key_state(CTRL SHIFT,Right,down) send_key_state(CTRL SHIFT,Right,up)")
sent("ALT + BACKSPACE", "firefox", "send_key_state(CTRL,BackSpace,down) send_key_state(CTRL,BackSpace,up)")
sent("ALT + DELETE", "firefox", "send_key_state(CTRL,Delete,down) send_key_state(CTRL,Delete,up)")
sent("ALT + LEFT", nil, "send_key_state(CTRL,Left,down) send_key_state(CTRL,Left,up)")
-- Terminals keep Alt+arrows (tmux, vim, readline).
sent("ALT + LEFT", "kitty", "send_key_state(ALT,Left,down) send_key_state(ALT,Left,up)")
sent("ALT + SHIFT + RIGHT", "Alacritty", "send_key_state(ALT SHIFT,Right,down) send_key_state(ALT SHIFT,Right,up)")
sent("ALT + BACKSPACE", "com.mitchellh.ghostty", "send_key_state(ALT,BackSpace,down) send_key_state(ALT,BackSpace,up)")
sent("ALT + LEFT", "org.omarchy.btop", "send_key_state(ALT,Left,down) send_key_state(ALT,Left,up)")
-- History keys for browsers: Command+[ and ].
sent("SUPER + bracketleft", "firefox", "send_key_state(ALT,Left,down) send_key_state(ALT,Left,up)")
sent("SUPER + bracketright", "firefox", "send_key_state(ALT,Right,down) send_key_state(ALT,Right,up)")
-- F1 is the application's help; on the desktop and in Grassfield's own windows it shows the shortcuts, as Super+F1 does.
sent("F1", "libreoffice-writer", "send_key_state(,F1,down) send_key_state(,F1,up)")
sent("F1", "org.grassfield.Files", "event(,,)")
sent("F1", nil, "event(,,)")
-- Command+number and Command+Up reach the keys the Grassfield apps advertise with Ctrl (by keycode: every layout).
for n = 1, 9 do sent("SUPER + code:" .. (n + 9), "org.grassfield.Files", "send_key_state(CTRL,code:" .. (n + 9) .. ",down) send_key_state(CTRL,code:" .. (n + 9) .. ",up)") end
local function both(mods, key) return "send_key_state(" .. mods .. "," .. key .. ",down) send_key_state(" .. mods .. "," .. key .. ",up)" end
-- Command+C/V/X/A/Z: the editing keys; Copy and Paste become Ctrl+Shift in terminals.
sent("SUPER + C", "firefox", both("CTRL", "C"))
sent("SUPER + C", "kitty", both("CTRL SHIFT", "C"))
for _, terminal in ipairs({ "org.gnome.Ptyxis", "org.gnome.Console", "org.kde.konsole", "XTerm", "xterm", "com.gexperts.Tilix" }) do
  sent("SUPER + C", terminal, both("CTRL SHIFT", "C"))
  sent("SUPER + Z", terminal, "")
end
sent("SUPER + C", "org.omarchy.btop", both("CTRL SHIFT", "C"))
sent("SUPER + C", nil, both("CTRL", "C"))
sent("SUPER + V", "org.gnome.TextEditor", both("CTRL", "V"))
sent("SUPER + V", "Alacritty", both("CTRL SHIFT", "V"))
sent("SUPER + X", "firefox", both("CTRL", "X"))
sent("SUPER + A", "org.grassfield.Notes", both("CTRL", "A"))
sent("SUPER + Z", "firefox", both("CTRL", "Z"))
for _, k in ipairs({ "SUPER + X", "SUPER + A", "SUPER + Z", "SUPER + SHIFT + Z" }) do sent(k, "kitty", ""); sent(k, "org.omarchy.btop", "") end
sent("SUPER + SHIFT + Z", "firefox", both("CTRL SHIFT", "Z"))
-- Super with any other letter is the application's command, with Shift too; in a terminal only its own commands go through.
for _, l in ipairs({ "S", "T", "F", "N", "O", "P", "R", "L", "B", "K" }) do sent("SUPER + " .. l, "org.kde.kate", both("CTRL", l)) end
for _, l in ipairs({ "S", "T", "N", "P", "C", "V" }) do sent("SUPER + SHIFT + " .. l, "firefox", both("CTRL SHIFT", l)) end
for _, l in ipairs({ "T", "N", "F" }) do sent("SUPER + " .. l, "foot", both("CTRL SHIFT", l)) end
for _, l in ipairs({ "S", "R", "P", "O", "L", "D", "K", "U" }) do sent("SUPER + " .. l, "kitty", "") end
sent("SUPER + SHIFT + T", "kitty", "")
sent("SUPER + comma", "org.kde.kate", both("CTRL", "comma"))
sent("SUPER + minus", "foot", both("CTRL", "minus"))
sent("SUPER + equal", "firefox", both("CTRL", "equal"))
sent("SUPER + code:19", "firefox", both("CTRL", "code:19"))
-- Every letter does something: none is typed in the document with Super held.
local silent = {}
for c = string.byte("A"), string.byte("Z") do
  for _, m in ipairs({ "SUPER + ", "SUPER + SHIFT + " }) do
    if not binds[m .. string.char(c)] and not (m == "SUPER + SHIFT + " and (c == string.byte("Q") or c == string.byte("W"))) then silent[#silent + 1] = m .. string.char(c) end
  end
end
print("unbound letters: " .. table.concat(silent, ", "))
-- Command+arrows (the text habit); Grassfield Files keeps Enclosing Folder / Open on Command+Up / Down.
sent("SUPER + UP", "org.grassfield.Files", both("CTRL", "Up"))
sent("SUPER + DOWN", "org.grassfield.Files", both("CTRL", "Down"))
sent("SUPER + UP", "firefox", both("CTRL", "Home"))
sent("SUPER + DOWN", "firefox", both("CTRL", "End"))
sent("SUPER + UP", "kitty", both("CTRL", "Home"))
sent("SUPER + LEFT", "firefox", both("", "Home"))
sent("SUPER + RIGHT", "kitty", both("", "End"))
sent("SUPER + SHIFT + LEFT", "firefox", both("SHIFT", "Home"))
sent("SUPER + SHIFT + RIGHT", "firefox", both("SHIFT", "End"))
sent("SUPER + SHIFT + UP", "firefox", both("CTRL SHIFT", "Home"))
sent("SUPER + SHIFT + DOWN", "org.grassfield.Files", both("CTRL SHIFT", "End"))
-- Command+Backspace: Shift+Home, then BackSpace from the timer (the stub runs timers in order, including ones they add).
sent("SUPER + BACKSPACE", "firefox", both("SHIFT", "Home") .. " " .. both("", "BackSpace"))
-- In Files it is Move to Trash.
sent("SUPER + BACKSPACE", "org.grassfield.Files", both("CTRL", "BackSpace"))
print("repeat " .. tostring(binds["ALT + LEFT"].opts.repeating) .. " " .. tostring(binds["ALT + BACKSPACE"].opts.repeating) .. " undo " .. tostring(binds["SUPER + Z"].opts.repeating) .. " " .. tostring(binds["SUPER + SHIFT + Z"].opts.repeating))
-- Keyboard access to the bar (gate A1, rc7 audit R7-A11Y-02): what Ctrl+F2 and Ctrl+F8 run, and their descriptions.
local function cmd_of(keys)
  local b = binds[keys]
  if not b or type(b.d) ~= "table" or (b.d.dsp ~= "dsp.exec_cmd" and b.d.dsp ~= "dsp.event") then return "unbound" end
  return b.opts.description .. " | " .. tostring(b.d.args[1])
end
print("menubar-f2 " .. cmd_of("CTRL + F2"))
print("menubar-f8 " .. cmd_of("CTRL + F8"))
LUA

cat >"$tmp/sources.lua" <<'LUA'
-- Input sources: bindings.lua reads the layout count omarchy.lua left in package.loaded, once per parse.
local repo, kb_layout = arg[1], arg[2]
local binds, locks = {}, {}
local function proxy(path)
  return setmetatable({}, { __index = function(_, k) return proxy(path .. "." .. k) end,
                            __call = function(_, ...) return { dsp = path, args = { ... } } end })
end
hl = setmetatable({
  bind = function(keys, d, opts) binds[keys] = d; locks[keys] = opts and opts.locked end,
  get_layers = function() return {} end,
  get_config = function(key) if key == "input.kb_layout" then return kb_layout end end,
}, { __index = function() return function() end end })
hl.dsp = proxy("dsp")
package.path = repo .. "/config/hypr/?.lua;" .. package.path
require("grassfield.bindings")
local function cmd(keys) return binds[keys] and binds[keys].args[1] or "unbound" end
print(kb_layout .. " " .. cmd("CTRL + SPACE") .. " | " .. cmd("CTRL + ALT + SPACE") .. " locked " .. tostring(locks["CTRL + SPACE"]) .. " " .. tostring(locks["CTRL + ALT + SPACE"]))
LUA

out=$(env -i PATH="$PATH" lua "$tmp/run.lua" "$root")
echo "$out" | sed 's/^/    /'
# ADR-0083: an input method of fcitx5's profile counts as a source, and the shell steps through both.
cat >"$tmp/methods.lua" <<'LUA'
local repo = arg[1]
local binds = {}
local function proxy(path)
  return setmetatable({}, { __index = function(_, k) return proxy(path .. "." .. k) end,
                            __call = function(_, ...) return { dsp = path, args = { ... } } end })
end
hl = setmetatable({
  bind = function(keys, d, opts) binds[keys] = d; if type(d) == "table" then d.locked = opts and opts.locked end end,
  get_layers = function() return {} end,
  get_config = function(key) if key == "input.kb_layout" then return "fr" end end,
}, { __index = function() return function() end end })
hl.dsp = proxy("dsp")
package.path = repo .. "/config/hypr/?.lua;" .. package.path
package.loaded["grassfield.input"] = dofile(repo .. "/config/hypr/grassfield/input.lua")
dofile(repo .. "/config/hypr/grassfield/bindings.lua")
local function of(k) return binds[k] and binds[k].args[1] .. " " .. tostring(binds[k].locked) or "unbound" end
print(of("CTRL + SPACE") .. " | " .. of("CTRL + ALT + SPACE"))
LUA
mkdir -p "$tmp/none/fcitx5" "$tmp/one/fcitx5"
printf '[Groups/0]\nName=Default\nDefault Layout=fr\nDefaultIM=mozc\n\n[Groups/0/Items/0]\nName=keyboard-fr\nLayout=\n' | tee "$tmp/none/fcitx5/profile" >"$tmp/one/fcitx5/profile"
printf '\n[Groups/0/Items/1]\nName=mozc\nLayout=\n\n[GroupOrder]\n0=Default\n' >>"$tmp/one/fcitx5/profile"
desc="A12-01: with an input method in use, Ctrl+Space goes to the shell even with one layout, on the lock screen too"
check test "$(env -i PATH="$PATH" XDG_CONFIG_HOME="$tmp/one" lua "$tmp/methods.lua" "$root")" = "gfkey/1 input previous true | gfkey/1 input next true"
desc="A12-01: one layout and no input method: Ctrl+Space stays the applications', in a dev session always"
check test "$(env -i PATH="$PATH" XDG_CONFIG_HOME="$tmp/none" lua "$tmp/methods.lua" "$root")" = "unbound | unbound"
check test "$(env -i PATH="$PATH" XDG_CONFIG_HOME="$tmp/one" GRASSFIELD_DEV=1 lua "$tmp/methods.lua" "$root")" = "unbound | unbound"

desc="ADR-0078: Ctrl+arrows and Ctrl+1..9 are free for the applications, the Desktops are on Super+Alt+arrows and Super+Ctrl+1..9 (Shift: with the window), Ctrl+Up sends the Overview request in-process"
check grep -qxF "desktops free free free free overview:toggle desktops:go:previous desktops:go:next desktops:send:next desktops:go:3 desktops:send:3" <<<"$out"
desc="A3-24, A3-25: the shell finds the desktop by the number it shows; while it restarts Hyprland's own numbers do"
check grep -qxF "without the shell free free free free overview:toggle dsp.focus(r-1) dsp.focus(r+1) dsp.window.move(r+1,follow) dsp.focus(3) dsp.window.move(3,follow)" <<<"$out"
desc="A13-03: Super alone, pressed and let go, opens Apps; not with another key, not held, not over a full-screen window"
check bash -c 'grep -qx "tap clean gfkey/1 apps toggle" <<<"$1" && [[ $(grep -c "^tap .* nothing$" <<<"$1") == 4 ]]' _ "$out"
desc="A13-03: Alt+F4 closes the window, Ctrl+Alt+Delete stops an app"
check bash -c 'grep -qF "also(\"ALT + F4\", \"SUPER + W\", \"Close window\"" "$1/config/hypr/grassfield/bindings.lua" && grep -qF "bind(\"CTRL + ALT + DELETE\", \"Force Quit Applications\"" "$1/config/hypr/grassfield/bindings.lua"' _ "$root"
desc="ADR-0078: Settings' switch gives Ctrl+arrows and Ctrl+1..9 back to the Desktops, and the new keys stay"
mkdir -p "$tmp/config"
printf 'return {\n  desktop_keys = "control",\n}\n' >"$tmp/config/keyboard.lua"
cat >"$tmp/desktop-keys.lua" <<'LUA'
local repo = arg[1]
local binds, configured = {}, {}
local function proxy(path)
  return setmetatable({}, { __index = function(_, k) return proxy(path .. "." .. k) end,
                            __call = function(_, ...) return { dsp = path, args = { ... } } end })
end
hl = setmetatable({
  bind = function(keys, d) binds[keys] = d end,
  config = function(c) for k in pairs(c.input or {}) do configured[k] = true end end,
  get_layers = function() return {} end,
  get_config = function() return nil end,
}, { __index = function() return function() end end })
hl.dsp = proxy("dsp")
package.loaded["grassfield.input"] = dofile(repo .. "/config/hypr/grassfield/input.lua")
package.path = repo .. "/config/hypr/?.lua;" .. package.path
require("grassfield.bindings")
local sent = {}
hl.dispatch = function(d) sent[1] = d end
local function of(k)
  if not binds[k] then return "free" end
  binds[k]()
  return sent[1].args[1].workspace
end
print(of("CTRL + LEFT") .. " " .. of("CTRL + RIGHT") .. " " .. of("CTRL + code:18") .. " " .. of("SUPER + ALT + LEFT") .. " option " .. tostring(configured.desktop_keys))
LUA
check test "$(env -i PATH="$PATH" GRASSFIELD_CONFIG_HOME="$tmp/config" lua "$tmp/desktop-keys.lua" "$root")" = "r-1 r+1 9 r-1 option nil"
check test "$(env -i PATH="$PATH" GRASSFIELD_CONFIG_HOME="$tmp/none" lua "$tmp/desktop-keys.lua" "$root")" = "free free free r-1 option nil"
desc="A13-03: Settings' switch gives the keys learnt on Windows, and the application's command leaves those chords"
printf 'return {\n  windows_keys = true,\n  super_alone = "off",\n}\n' >"$tmp/config/keyboard.lua"
cat >"$tmp/windows-keys.lua" <<'LUA'
local repo = arg[1]
local binds, count, listened = {}, {}, false
local function proxy(path)
  return setmetatable({}, { __index = function(_, k) return proxy(path .. "." .. k) end,
                            __call = function(_, ...) return { dsp = path, args = { ... } } end })
end
hl = setmetatable({
  bind = function(keys, d) binds[keys] = d; count[keys] = (count[keys] or 0) + 1 end,
  on = function(event) if event == "input.keyboard.key" then listened = true end end,
  get_layers = function() return {} end,
  get_config = function() return nil end,
}, { __index = function() return function() end end })
hl.dsp = proxy("dsp")
package.path = repo .. "/config/hypr/?.lua;" .. package.path
package.loaded["grassfield.input"] = dofile(repo .. "/config/hypr/grassfield/input.lua")
require("grassfield.bindings")
require("grassfield.forwarding")
local out = {}
for _, k in ipairs({ "SUPER + D", "SUPER + V", "SUPER + LEFT", "SUPER + UP", "SUPER + SHIFT + S" }) do
  out[#out + 1] = tostring(binds[k].args and binds[k].args[1]):gsub("gfkey/1 ", "") .. " x" .. count[k]
end
print(table.concat(out, ", ") .. " listens " .. tostring(listened))
LUA
check test "$(env -i PATH="$PATH" GRASSFIELD_CONFIG_HOME="$tmp/config" lua "$tmp/windows-keys.lua" "$root")" = "windows showDesktop x1, search clipboard x1, windows tile left x1, windows tile fill x1, capture toggle x1 listens false"
desc="Alt+Tab goes back to the window used just before, further while Alt is held, and leaves Hyprland's cycle to a single window"
check bash -c 'grep -qx "cycle one address:0xb" <<<"$1" && grep -qx "cycle held address:0xb address:0xc address:0xa address:0xc" <<<"$1" && grep -qx "cycle single hyprland" <<<"$1"' _ "$out"
desc="no letter is left to be typed in a document with Super held"
check grep -qx "unbound letters: " <<<"$out"
desc="every forwarded key sends exactly the expected chord (no BAD line)"
check bash -c '! grep -q "^BAD" <<<"$1" && [[ $(grep -c "^ok " <<<"$1") == 100 ]]' _ "$out"
desc="the editing keys (Super+C/V/X/A/Z, Super+Shift+Z) are bound once, only in forwarding.lua, with a literal bind() line each (Settings > Keyboard lists them) and clash with no other Grassfield bind"
check bash -c 'for k in "SUPER + C" "SUPER + V" "SUPER + X" "SUPER + A" "SUPER + Z" "SUPER + SHIFT + Z"; do [ "$(grep -c "^bind(\"$k\"" "$1/config/hypr/grassfield/forwarding.lua")" = 1 ] && ! grep -q "^bind(\"$k\"" "$1/config/hypr/grassfield/bindings.lua" || exit 1; done; grep -q "^bind(\"SUPER + CTRL + V\", \"Clipboard history\"" "$1/config/hypr/grassfield/bindings.lua"' _ "$root"
desc="word navigation repeats while the keys are held"
check grep -q "^repeat true true undo true true$" <<<"$out"

desc="Files and Preview advertise the keys that Super now delivers (Ctrl+1..4, Ctrl+Up; Ctrl+9)"
check bash -c 'grep -q "Ctrl+1" "$1/apps/files/qml/BrowserWindow.qml" && grep -q "Ctrl+Up" "$1/apps/files/qml/BrowserWindow.qml" && grep -q "Ctrl+9" "$1/apps/preview/qml/Viewer.qml"' _ "$root"

desc="Files and Preview menus show the chord the user presses (Super+1..4, Super+Up, Super+9; Open is Cmd+O, decision F-4), not the Ctrl one they accept"
check bash -c 'f="$1/apps/files/qml/GlobalMenu.qml"; p="$1/apps/preview/qml/GlobalMenu.qml"; for k in 1 2 3 4 Up; do grep -q "shortcut: \"Super+$k\"" "$f" || exit 1; done; grep -q "shortcut: \"Super+9\"" "$p" && grep -q "shortcut: \"Ctrl+O\"" "$f" && ! grep -q "shortcut: \"Ctrl+\(1\|2\|3\|4\|Up\|Down\|9\)\"" "$f" "$p"' _ "$root"

desc="Settings > Keyboard, the shell's sheet and Help list what the compositor has (hyprctl binds -j), named by the keyboard in use"
check bash -c 'grep -qF "[\"hyprctl\", \"binds\", \"-j\"]" "$1/apps/settings/qml/KeyboardPage.qml" && grep -q "OwnShortcuts.entries(binds" "$1/apps/settings/qml/KeyboardShortcutsSheet.qml" && grep -q "Bindings.signs(" "$1/apps/settings/qml/KeyboardPage.qml" && grep -qF "line: \"j/binds\"" "$1/shell/platform/SessionKeys.qml" && grep -q "SessionKeys {" "$1/shell/overlay/ShortcutsPanel.qml" && grep -q "SessionKeys {" "$1/shell/overlay/HelpPanel.qml"' _ "$root"

f2=$(sed -n 's/^menubar-f2 //p' <<<"$out")
f8=$(sed -n 's/^menubar-f8 //p' <<<"$out")
desc="R7-A11Y-02: Ctrl+F8 (Move focus to status menus) is bound, and runs exactly Ctrl+F2's request with 'open status' for 'open system' (the shell's MenuBar.openFirstStatus)"
want=$(sed -e 's/^Focus the menu bar | /Focus the status menus | /' -e "s/ menubar open system\$/ menubar open status/" <<<"$f2")
check bash -c '[[ $1 == *"| gfkey/1 menubar open system" && $2 == *"| gfkey/1 menubar open status" && $2 == "$3" ]]' _ "$f2" "$f8" "$want"
desc="R7-A11Y-02: Settings > Keyboard lists Ctrl+F8 (a literal bind() line, its description listed for translation, with a French text)"
check bash -c 'grep -qx "bind(\"CTRL + F8\", \"Focus the status menus\", shell(\"menubar\", \"open status '"''"'\"))" "$1/config/hypr/grassfield/bindings.lua" && grep -qF "QT_TRANSLATE_NOOP(\"Bindings\", \"Focus the status menus\")" "$1/ui/Grassfield/Ui/Bindings.js" && grep -A1 -F "<source>Focus the status menus</source>" "$1/translations/grassfield_fr.ts" | grep -qF "<translation>Activer les menus d’état</translation>"' _ "$root"

desc="GF-106: Show Desktop on Super+F3 reaches the shell (the zoom keys: tests/shell/key_layouts.py)"
check bash -c 'grep -q "^bind(\"SUPER + F3\", \"Show Desktop\", shell(\"windows\", \"showDesktop\"))" "$1/config/hypr/grassfield/bindings.lua"' _ "$root"

desc="WezTerm (class org.wezfurlong.wezterm) is a terminal that keeps its Alt+arrows, with the other terminals of Omarchy's list"
check bash -c 'for c in alacritty kitty com.mitchellh.ghostty foot org.codeberg.dnkl.foot wezterm org.wezfurlong.wezterm; do grep -q "TERMINAL_CLASSES = {.*\"$c\"" "$1/config/hypr/grassfield/forwarding.lua" || exit 1; done' _ "$root"

desc="Input sources: with two layouts Ctrl+Space selects the previous and Ctrl+Option+Space the next one on ALL keyboards, and both are locked (they work at the lock screen)"
check grep -q "^fr,us hyprctl switchxkblayout all prev | hyprctl switchxkblayout all next locked true true$" <<<"$(env -i PATH="$PATH" lua "$tmp/sources.lua" "$root" fr,us)"
desc="Input sources: with one layout, none or an unreadable value Ctrl+Space stays free for the applications"
check grep -q "^us unbound | unbound locked nil nil$" <<<"$(env -i PATH="$PATH" lua "$tmp/sources.lua" "$root" us)"
check grep -q "^ unbound | unbound locked nil nil$" <<<"$(env -i PATH="$PATH" lua "$tmp/sources.lua" "$root" "")"
desc="Input sources: no xkb group option is set anywhere in config/"
check bash -c '! grep -rq "grp:ctrl_space_toggle" "$1/config"' _ "$root"

# CIO-08: the forwarded chord goes to the keyboard's holder, so the terminal and Files decisions are made on it, not on the
# active window (Hyprland keeps a terminal active while Search holds the keys). With the plugin: its keyboard_holder();
# without it: a mapped exclusive layer holds the keys.
cat >"$tmp/holder.lua" <<'LUA'
local repo, holder, layer_exclusive = arg[1], arg[2], arg[3] == "1"
local binds, dispatched = {}, {}
local function proxy(path)
  return setmetatable({}, { __index = function(_, k) return proxy(path .. "." .. k) end,
                            __call = function(_, ...) return { dsp = path, args = { ... } } end })
end
local plugin = holder ~= "none-plugin" and { grassfield = { keyboard_holder = function() return holder end } } or {}
hl = setmetatable({
  bind = function(keys, d) binds[keys] = d end,
  dispatch = function(d) dispatched[#dispatched + 1] = d end,
  timer = function() end,
  plugin = plugin,
  get_active_window = function() return { class = "foot" } end,
  get_layers = function() return { { mapped = true, interactivity = layer_exclusive and 1 or 2, namespace = "grassfield-search" } } end,
}, { __index = function() return function() end end })
hl.dsp = proxy("dsp")
package.path = repo .. "/config/hypr/?.lua;" .. package.path
require("grassfield.forwarding")
local function first(keys) dispatched = {}; binds[keys](); local a = dispatched[1].args[1]; return a.mods .. "," .. a.key end
print(holder .. " " .. tostring(layer_exclusive) .. " alt-left=" .. first("ALT + LEFT") .. " super-up=" .. first("SUPER + UP") .. " super-backspace=" .. first("SUPER + BACKSPACE"))
LUA
held() { lua "$tmp/holder.lua" "$root" "$1" "$2" | sed 's/ super-backspace=.*//'; }
h1=$(held layer:grassfield-search 0)
h2=$(held window:foot 0)
h3=$(held window:org.grassfield.Files 0)
h4=$(held none-plugin 1)
h5=$(held none-plugin 0)
printf '    %s\n' "$h1" "$h2" "$h3" "$h4" "$h5"
desc="CIO-08: with a terminal active and Search holding the keys, Alt+Left reaches Search as Ctrl+Left and Super+Up as Home (plugin's holder, or an exclusive layer without the plugin); the terminal itself keeps Alt+Left; Files gets Ctrl+Up"
check bash -c '[[ $1 == "layer:grassfield-search false alt-left=CTRL,Left super-up=CTRL,Home" && $2 == "window:foot false alt-left=ALT,Left super-up=CTRL,Home" &&
  $3 == "window:org.grassfield.Files false alt-left=CTRL,Left super-up=CTRL,Up" && $4 == "none-plugin true alt-left=CTRL,Left super-up=CTRL,Home" &&
  $5 == "none-plugin false alt-left=ALT,Left super-up=CTRL,Home" ]]' _ "$h1" "$h2" "$h3" "$h4" "$h5"
# A4-10: on the desktop Super+Backspace moves the selected files to the Trash, as in Files; any other panel deletes to the line's start.
back() { lua "$tmp/holder.lua" "$root" "$1" 0 | sed 's/.* super-backspace=//'; }
desc="A4-10: Super+Backspace is Ctrl+Backspace for the desktop's icons and for Files, Shift+Home first anywhere else"
check test "$(back layer:grassfield-desktop-icons) $(back window:org.grassfield.Files) $(back layer:grassfield-search) $(back layer) $(back window:kate)" = "CTRL,BackSpace CTRL,BackSpace SHIFT,Home SHIFT,Home SHIFT,Home"

exit $fail
