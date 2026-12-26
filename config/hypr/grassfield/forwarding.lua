-- Keys forwarded to the focused window (Super as ⌘, GF-024): word navigation on Alt+arrows, Command+number and Command+Up
-- on Super. A description needs an entry in ui/Grassfield/Ui/Bindings.js and the fr catalog: the lists of shortcuts show it.
-- Loaded by core.lua for the real and the nested session.

-- bindings.lua has run (core.lua): the keys of the keyboard are set up, and the letters and signs it bound are marked.
local keys_of = require("grassfield.keys")
local session = require("grassfield.bindings")
session = type(session) == "table" and session or {}

-- A key the person gave to an action of the session (Settings > Keyboard, ADR-0097) goes to it, not to the application.
local own_ok, own = pcall(require, "grassfield.shortcuts")
if not own_ok then own = nil end

local function bind(keys, description, dispatcher, opts)
  -- The keys learnt on Windows take these chords (bindings.lua, windows_keys).
  if session.windows_keys and session.windows_keys[keys] then return end
  opts = opts or {}
  opts.description = description
  keys = keys_of.chord(keys)
  keys_of.mark(keys)
  if own and own.given[own.canonical(keys)] then return end
  hl.bind(keys, keys_of.first(keys, dispatcher), opts)
end
-- An action of the session that is bound here because its key depends on the ones above: the person can change it as those of bindings.lua.
local function bind_action(keys, description, dispatcher)
  keys = keys_of.chord(keys)
  keys_of.mark(keys)
  for _, now in ipairs(own and own.keys(keys, description) or { keys }) do
    hl.bind(now, keys_of.first(now, dispatcher), { description = description })
  end
end

local function bind_chords(chords, description, opts)
  for _, c in ipairs(chords) do
    local own = {}
    for k, v in pairs(opts or {}) do own[k] = v end
    bind(c[1], description, c[2], own)
  end
end

-- A forwarded key's release survives a config reload (audit 2026-11-30, G5). Hyprland drops every hl.timer of the old Lua
-- state at a reload (0.56.2 CConfigManager::reinitLuaState, cleanTimers), so a reload within the 50 ms between a key-down
-- and its scheduled key-up left the synthetic key pressed in the client, which repeated it until another key came. Each
-- key waiting for its release is listed in a file of this Hyprland instance under XDG_RUNTIME_DIR, written only when that
-- list changes (a held repeating key keeps it as it is); the next parse, the reload's own, sends those releases and removes
-- the file. Nothing in verify mode (Hyprland --verify-config parses this config with a running instance's signature) nor
-- without XDG_RUNTIME_DIR or a signature.
local held_path = (function()
  local dir, sig = os.getenv("XDG_RUNTIME_DIR"), os.getenv("HYPRLAND_INSTANCE_SIGNATURE")
  if not dir or dir == "" or type(sig) ~= "string" then return nil end
  local id = sig:gsub("[^%w_]", "")
  if id == "" then return nil end
  local ok, compositor = pcall(require, "grassfield.compositor")
  if not ok or type(compositor) ~= "table" or type(compositor.verifying) ~= "function" or compositor.verifying() then return nil end
  return dir .. "/grassfield-forward-held-" .. id
end)()
local held = {} -- "mods\tkey" -> number of key-ups still scheduled
local known = {} -- every chord forward() can press: the only ones a dropped release is sent for

local function record_held()
  if not held_path then return end
  local lines = {}
  for id in pairs(held) do lines[#lines + 1] = id end
  if #lines == 0 then
    os.remove(held_path)
    return
  end
  table.sort(lines)
  local f = io.open(held_path, "w")
  if f then
    f:write(table.concat(lines, "\n"), "\n")
    f:close()
  end
end

-- Hyprland sends the chord to the focused surface itself (a window or a layer-shell panel such as Search) with explicit
-- modifiers, so the physically held Alt or Super does not merge into it, and the chord does not run through the binds again
-- (with the Desktops back on Ctrl, CTRL+LEFT in bindings.lua is a Spaces bind). The down/up split
-- follows Omarchy's universal clipboard (default/hypr/bindings/clipboard.lua): one send_shortcut can leave synthetic key
-- state stuck (https://github.com/hyprwm/Hyprland/discussions/14099).
local function forward(mods, key)
  key = keys_of.to_send(key)
  local id = mods .. "\t" .. key
  known[id] = { mods = mods, key = key }
  return function()
    hl.dispatch(hl.dsp.send_key_state({ mods = mods, key = key, state = "down" }))
    local first = not held[id]
    held[id] = (held[id] or 0) + 1
    if first then record_held() end
    hl.timer(function()
      hl.dispatch(hl.dsp.send_key_state({ mods = mods, key = key, state = "up" }))
      local left = (held[id] or 1) - 1
      held[id] = left > 0 and left or nil
      if left <= 0 then record_held() end
    end, { timeout = 50, type = "oneshot" })
  end
end

-- The releases a reload dropped (see held_path above), sent at the end of the parse, once every chord is known.
local function release_dropped()
  if not held_path then return end
  local f = io.open(held_path, "r")
  if not f then return end
  local text = f:read("a") or ""
  f:close()
  os.remove(held_path)
  for line in text:gmatch("[^\n]+") do
    local chord = known[line]
    if chord then
      hl.dispatch(hl.dsp.send_key_state({ mods = chord.mods, key = chord.key, state = "up" }))
    end
  end
end

local holder_class = keys_of.holder_class

-- Terminals (Omarchy's definition, default/hypr/apps/terminals.lua, plus the common ones) keep Alt+arrows: tmux, vim and readline bind them.
local TERMINAL_CLASSES = { "alacritty", "kitty", "com.mitchellh.ghostty", "foot", "footclient", "org.codeberg.dnkl.foot", "wezterm", "org.wezfurlong.wezterm",
  -- Other common terminals (Omarchy's list stays the base): GNOME, KDE, XFCE, X11 and tiling-friendly ones.
  "org.gnome.ptyxis", "org.gnome.console", "org.gnome.terminal", "gnome-terminal-server", "org.kde.konsole", "konsole", "xterm", "uxterm", "xterm-256color",
  "st", "st-256color", "urxvt", "rxvt", "terminator", "com.gexperts.tilix", "tilix", "xfce4-terminal", "lxterminal", "qterminal", "terminology",
  "rio", "contour", "cool-retro-term" }
local function terminal_focused()
  local class = holder_class()
  if class == "" then
    return false
  end
  for _, name in ipairs(TERMINAL_CLASSES) do
    if class == name then
      return true
    end
  end
  return class:find("^org%.omarchy%.") ~= nil or class:find("^tui%.") ~= nil
end

-- Word navigation: Alt+arrows move by word in every text field, the habit kept with Super as ⌘. Toolkits on
-- Linux use Ctrl for words, so Alt+Left/Right (with Shift: select, with Backspace/Delete: delete) reach the focused window
-- as the Ctrl chord they understand. Browsers lose Alt+Left/Right for history: Super+[ and Super+] send it, or the two keys right
-- of P where [ and ] need another key held (^ and $ on a French keyboard; ö and ä on a German one, whose "+" is right of P).
local function word_key(keys, description, mods, key)
  local to_ctrl = forward(mods, key)
  local unchanged = forward(keys:find("SHIFT", 1, true) and "ALT SHIFT" or "ALT", key)
  bind(keys, description, function()
    if terminal_focused() then
      unchanged()
    else
      to_ctrl()
    end
  end, { repeating = true })
end
word_key("ALT + LEFT", "Previous word", "CTRL", "Left")
word_key("ALT + RIGHT", "Next word", "CTRL", "Right")
word_key("ALT + SHIFT + LEFT", "Select to the previous word", "CTRL SHIFT", "Left")
word_key("ALT + SHIFT + RIGHT", "Select to the next word", "CTRL SHIFT", "Right")
word_key("ALT + BACKSPACE", "Delete the previous word", "CTRL", "BackSpace")
word_key("ALT + DELETE", "Delete the next word", "CTRL", "Delete")

-- Command+C/V/X/A/Z: the editing keys, with Super as ⌘. Omarchy's default/hypr/bindings/clipboard.lua is not loaded here, so without
-- these binds the chord reaches the application with Super held and the letter is typed. Every toolkit takes the Ctrl
-- chord; terminals keep Ctrl+C (interrupt) and Ctrl+V, so Copy and Paste are Ctrl+Shift+C / Ctrl+Shift+V there. The other
-- four do nothing in a terminal: Ctrl+Z suspends the foreground job, Ctrl+A/Ctrl+X belong to readline,
-- tmux and screen. The chord is sent with explicit modifiers (forward above), so it does not run through these binds again
-- (Ctrl+C is not bound). Super+Ctrl+V (Clipboard history) and Super+Shift+3/4/5 (capture) are other chords.
local function terminal_aware(mods, key, terminal_mods)
  local plain = forward(mods, key)
  local in_terminal = terminal_mods and forward(terminal_mods, key) or function() end
  return function()
    if terminal_focused() then
      in_terminal()
    else
      plain()
    end
  end
end
bind("SUPER + C", "Copy", terminal_aware("CTRL", "C", "CTRL SHIFT"))
bind("SUPER + V", "Paste", terminal_aware("CTRL", "V", "CTRL SHIFT"))
bind("SUPER + X", "Cut", terminal_aware("CTRL", "X"))
bind("SUPER + A", "Select all", terminal_aware("CTRL", "A"))
-- Undo and Redo repeat while the keys are held.
bind("SUPER + Z", "Undo", terminal_aware("CTRL", "Z"), { repeating = true })
bind("SUPER + SHIFT + Z", "Redo", terminal_aware("CTRL SHIFT", "Z"), { repeating = true })

-- The other letters (ADR-0098): Super plays ⌘ for every command of an application, so Super+S saves, Super+T opens a tab and
-- Super+F finds, with Shift too. Without a bind here the chord reached the application with Super held and the letter was
-- typed in the document. Not in the list: the letters the session keeps for the window (Q, W, M, H: bindings.lua), and
-- those above. In a terminal the letters belong to the shell inside it: only the terminals' own commands go through, with
-- Ctrl+Shift as terminals have them (new window, new tab, find), the others do nothing.
-- The commands most applications share have a name, so the shortcut list shows them; the others have none and are not in it.
bind("SUPER + N", "New", terminal_aware("CTRL", "N", "CTRL SHIFT"))
bind("SUPER + O", "Open", terminal_aware("CTRL", "O"))
bind("SUPER + S", "Save", terminal_aware("CTRL", "S"))
bind("SUPER + T", "New tab", terminal_aware("CTRL", "T", "CTRL SHIFT"))
bind("SUPER + F", "Find", terminal_aware("CTRL", "F", "CTRL SHIFT"))
bind("SUPER + P", "Print", terminal_aware("CTRL", "P"))
bind("SUPER + R", "Reload", terminal_aware("CTRL", "R"))
for _, letter in ipairs({ "B", "D", "E", "G", "I", "J", "K", "L", "U", "Y" }) do
  if keys_of.letter_free("SUPER", letter) then bind("SUPER + " .. letter, nil, terminal_aware("CTRL", letter)) end
end
for _, letter in ipairs({ "A", "B", "C", "D", "E", "F", "G", "H", "I", "J", "K", "L", "M", "N", "O", "P", "R", "S", "T", "U", "V", "X", "Y" }) do
  if keys_of.letter_free("SUPER + SHIFT", letter) then bind("SUPER + SHIFT + " .. letter, nil, terminal_aware("CTRL SHIFT", letter)) end
end
-- An application's own command on a sign, wherever the keyboard has it: the application receives the key as it is typed there.
local function bind_sign(signs, description, handler, opts)
  for _, c in ipairs(keys_of.sign("SUPER", signs)) do
    bind(c.chord, description, handler(c.shift and "CTRL SHIFT" or "CTRL", c.key), opts and { repeating = opts.repeating })
  end
end
-- Command+comma opens the application's settings; Command with - and with = or + change its zoom, in terminals too (the
-- keypad's as well).
bind_sign({ "comma" }, "Settings of the application", terminal_aware)
bind_sign({ "minus" }, "Zoom out in the application", forward, { repeating = true })
bind_sign({ "plus", "equal" }, "Zoom in in the application", forward, { repeating = true })
-- Where = is a key of its own, + is that key with Shift: the same command.
if keys_of.free("SUPER + SHIFT + equal") then
  bind("SUPER + SHIFT + equal", "Zoom in in the application", forward("CTRL SHIFT", "equal"), { repeating = true })
end
bind("SUPER + KP_Subtract", "Zoom out in the application", forward("CTRL", "KP_Subtract"), { repeating = true })
bind("SUPER + KP_Add", "Zoom in in the application", forward("CTRL", "KP_Add"), { repeating = true })

local back, ahead = "bracketleft", "bracketright"
if #keys_of.sign("SUPER", { back }) == 0 or #keys_of.sign("SUPER", { ahead }) == 0 or keys_of.sign("SUPER", { back })[1].shift then
  back, ahead = keys_of.side_by_side("SUPER")
end
if back then
  bind("SUPER + " .. back, "Back", forward("ALT", "Left"))
  bind("SUPER + " .. ahead, "Forward", forward("ALT", "Right"))
end

-- Command+number and Command+Up: the keys an application advertises with Ctrl (Files views Ctrl+1..4, Preview Zoom to Fit
-- Ctrl+9, a browser's tabs, Files Enclosing Folder Ctrl+Up, which is the Overview's here) are sent by Super+1..9 and
-- Super+Up; Command+0 is the actual size. By place, so they are the digit keys of every layout; where a sign above has one of them (on a
-- French keyboard the sixth is "-"), that digit is typed with Shift, as everywhere on that keyboard.
-- The application receives the digit: with Shift where the layout gives digits so (Ctrl and the key alone is Ctrl+é, which Qt
-- and GTK do not take for Ctrl+2). Chromium and what is built on it read the place and refuse the Shift.
local CHROMIUM = { "^chrom", "^google%-chrome", "^brave", "^microsoft%-edge", "^vivaldi", "^opera", "^helium", "^thorium", "^code", "^vscodium",
  "^codium", "^cursor", "^slack", "^discord", "^vesktop", "^signal", "^spotify", "^element", "^obsidian", "^md%.obsidian", "^notion", "^figma",
  "^teams", "^1password", "^bitwarden", "^typora", "^electron", "^claude" }
local function chromium_focused()
  local class = holder_class()
  for _, pattern in ipairs(CHROMIUM) do
    if class:find(pattern) then return true end
  end
  return false
end
local function digit(n)
  local code, with = keys_of.digit_to_send(n)
  if not with then return forward("CTRL", code) end
  local typed, place = forward("CTRL " .. with, code), forward("CTRL", with == "SHIFT" and code or "code:" .. ((n == 0 and 10 or n) + 9))
  return function()
    if chromium_focused() then place() else typed() end
  end
end
bind_chords(keys_of.digit("SUPER", 0, digit(0)), "Actual size in the application")
for number = 1, 9 do
  bind_chords(keys_of.digit("SUPER", number, digit(number)), "Tab or view 1 to 9 in the application")
end

-- Command+arrows, the text habit kept: Left/Right go to the line start/end, Up/Down to the document start/end, with Shift
-- they select. Terminals receive the plain keys too. Grassfield Files has its own meaning: Command+Up is Enclosing Folder
-- (Ctrl+Up there) and Command+Down is Open (Ctrl+Down). Nothing else binds these chords (the tiling binds all carry Ctrl).
local function files_focused()
  return holder_class() == "org.grassfield.files"
end
-- The desktop's icons hold the keyboard: files too, with the keys of Files. Only the compositor plugin can tell (it names the layer).
local function desktop_focused()
  local ok, holder = pcall(function() return hl.plugin.grassfield.keyboard_holder() end)
  return ok and holder == "layer:grassfield-desktop-icons"
end
local function vertical(mods, key_in_files, key_elsewhere)
  local in_files, elsewhere = forward("CTRL", key_in_files), forward(mods, key_elsewhere)
  return function()
    if files_focused() then
      in_files()
    else
      elsewhere()
    end
  end
end
bind("SUPER + LEFT", "Beginning of the line", forward("", "Home"))
bind("SUPER + RIGHT", "End of the line", forward("", "End"))
bind("SUPER + SHIFT + LEFT", "Select to the beginning of the line", forward("SHIFT", "Home"))
bind("SUPER + SHIFT + RIGHT", "Select to the end of the line", forward("SHIFT", "End"))
bind("SUPER + UP", "Beginning of the document", vertical("CTRL", "Up", "Home"))
bind("SUPER + DOWN", "End of the document", vertical("CTRL", "Down", "End"))
bind("SUPER + SHIFT + UP", "Select to the beginning of the document", forward("CTRL SHIFT", "Home"))
bind("SUPER + SHIFT + DOWN", "Select to the end of the document", forward("CTRL SHIFT", "End"))

-- Command+Backspace deletes to the start of the line: select to it (Shift+Home), then Backspace, as two chords. The second
-- goes right after the first one's key-up (50 ms, forward above): a longer wait only lets typed keys land between the two.
-- In Files, Command+Backspace moves the selection to the Trash (Files' own Ctrl+Backspace, which deletes
-- the word before the cursor while a name is edited). On the desktop too: the same files, the same keys (audit of 2026-12-25).
local select_to_line_start, delete_back = forward("SHIFT", "Home"), forward("", "BackSpace")
local files_trash = forward("CTRL", "BackSpace")
bind("SUPER + BACKSPACE", "Delete to the beginning of the line", function()
  if files_focused() or desktop_focused() then
    files_trash()
    return
  end
  select_to_line_start()
  hl.timer(delete_back, { timeout = 60, type = "oneshot" })
end)

-- The key above Tab (grave on a US layout, ² on AZERTY), by place: it is there on every keyboard. Where another shortcut's sign or
-- letter is on it, the key beside the left Shift, else the one beside Return.
for _, code in ipairs({ 49, 94, 51 }) do
  if session.next_window and keys_of.free("SUPER + code:" .. code) then
    bind_action("SUPER + code:" .. code, "Next window of the application", session.next_window)
    break
  end
end

-- F1 is the application's help. On the desktop and in Grassfield's own windows, which have none, it shows the shortcuts (as Super+F1),
-- unless the person gave the list other keys (session.shortcuts_sheet is nil then).
if session.shortcuts_sheet then
  local help = forward("", "F1")
  bind("F1", "Keyboard shortcuts", function()
    local class = holder_class()
    if class == "" or class:find("^org%.grassfield%.") or class == "grassfield-notes" then
      hl.dispatch(session.shortcuts_sheet)
    else
      help()
    end
  end)
end

release_dropped()
