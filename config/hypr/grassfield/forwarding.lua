-- Keys forwarded to the focused window (Super as ⌘, GF-024): word navigation on Alt+arrows, Command+number and Command+Up
-- on Super. Kept out of bindings.lua on purpose: the Settings Keyboard page parses that file's literal `bind("KEYS", "Description"`
-- lines and every description there needs an entry in apps/settings/qml/Bindings.js and the fr catalog (the page reads this
-- file's literal bind() and word_key() lines too). Loaded by core.lua for the real and the nested session.

-- A key the person gave to an action of bindings.lua (Settings > Keyboard, ADR-0083) goes to it, not to the application.
local own_ok, own = pcall(require, "grassfield.shortcuts")

local function bind(keys, description, dispatcher, opts)
  if own_ok and own.given[own.canonical(keys)] then return end
  opts = opts or {}
  opts.description = description
  hl.bind(keys, dispatcher, opts)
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

-- The class of the window that receives the forwarded chord, lower case; "" when a shell panel (a layer surface such as
-- Search, the switcher, a menu) or nothing holds the keyboard (CIO-08): the chord goes to the keyboard's holder, and
-- Hyprland keeps the last window active while a panel has the keys, so the active window would decide for Search. With the
-- compositor plugin it asks it (hl.plugin.grassfield.keyboard_holder); without it, a mapped layer that takes the keyboard
-- exclusively holds it, else the active window does.
local function holder_class()
  local ok, holder = pcall(function() return hl.plugin.grassfield.keyboard_holder() end)
  if ok and type(holder) == "string" then
    return (holder:match("^window:(.*)$") or ""):lower()
  end
  local listed, layers = pcall(hl.get_layers)
  for _, layer in ipairs(listed and type(layers) == "table" and layers or {}) do
    if layer.mapped and layer.interactivity == 1 then
      return ""
    end
  end
  local window = hl.get_active_window()
  return window and (window.class or ""):lower() or ""
end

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
-- as the Ctrl chord they understand. Browsers lose Alt+Left/Right for history: Super+[ and Super+] send it.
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
bind("SUPER + bracketleft", "Back", forward("ALT", "Left"))
bind("SUPER + bracketright", "Forward", forward("ALT", "Right"))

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

-- The other letters (ADR-0078): Super plays ⌘ for every command of an application, so Super+S saves, Super+T opens a tab and
-- Super+F finds, with Shift too. Without a bind here the chord reached the application with Super held and the letter was
-- typed in the document. Not in the list: the letters the session keeps for the window (Q, W, M, H: bindings.lua), and
-- those above. In a terminal the letters belong to the shell inside it: only the terminals' own commands go through, with
-- Ctrl+Shift as terminals have them (new window, new tab, find), the others do nothing.
-- The commands most applications share have a line of their own, so the shortcut sheet lists them.
bind("SUPER + N", "New", terminal_aware("CTRL", "N", "CTRL SHIFT"))
bind("SUPER + O", "Open", terminal_aware("CTRL", "O"))
bind("SUPER + S", "Save", terminal_aware("CTRL", "S"))
bind("SUPER + T", "New tab", terminal_aware("CTRL", "T", "CTRL SHIFT"))
bind("SUPER + F", "Find", terminal_aware("CTRL", "F", "CTRL SHIFT"))
bind("SUPER + P", "Print", terminal_aware("CTRL", "P"))
bind("SUPER + R", "Reload", terminal_aware("CTRL", "R"))
for _, letter in ipairs({ "B", "D", "E", "G", "I", "J", "K", "L", "U", "Y" }) do
  bind("SUPER + " .. letter, "Command+" .. letter .. " in the application", terminal_aware("CTRL", letter))
end
for _, letter in ipairs({ "A", "B", "C", "D", "E", "F", "G", "H", "I", "J", "K", "L", "M", "N", "O", "P", "R", "S", "T", "U", "V", "X", "Y" }) do
  bind("SUPER + SHIFT + " .. letter, "Command+Shift+" .. letter .. " in the application", terminal_aware("CTRL SHIFT", letter))
end
-- Command+comma opens the application's settings; Command+minus, equal and 0 change its zoom, in terminals too. The keys by
-- their symbol without Shift, so they are the same on every layout; the 0 by position, as the numbers below.
bind("SUPER + comma", "Settings of the application", terminal_aware("CTRL", "comma"))
bind("SUPER + minus", "Zoom out in the application", forward("CTRL", "minus"), { repeating = true })
bind("SUPER + equal", "Zoom in in the application", forward("CTRL", "equal"), { repeating = true })
bind("SUPER + SHIFT + equal", "Zoom in in the application", forward("CTRL SHIFT", "equal"), { repeating = true })
bind("SUPER + code:19", "Actual size in the application", forward("CTRL", "code:19"))

-- Command+number and Command+Up: the keys an application advertises with Ctrl (Files views Ctrl+1..4, Preview Zoom to Fit
-- Ctrl+9, a browser's tabs, Files Enclosing Folder Ctrl+Up, which is the Overview's here) are sent by Super+1..9 and
-- Super+Up. Bound by keycode, so they work on every layout.
for number = 1, 9 do
  bind("SUPER + code:" .. tostring(number + 9), "Command+" .. number .. " in the application", forward("CTRL", "code:" .. tostring(number + 9)))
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

release_dropped()
