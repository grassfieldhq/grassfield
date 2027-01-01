-- Grassfield keyboard and pointer bindings (ADR-0002). SUPER plays the role of Command.
-- Shell actions reach the running grassfield-shell in-process: Hyprland's `event` dispatcher writes them on socket2, which
-- the shell reads (shell/platform/shortcuts/Shortcuts.qml; CIO-01). Only the lock key starts a process (`qs ipc` to the
-- security process, with its stand-in): it must lock with the UI process dead.

-- The dev session runs the shell from the repository (-p $GRASSFIELD_SHELL_DIR); the installed session always from the
-- system location, never by name (`-c` would also search the user-writable ~/.config/quickshell, GF-115).
-- GRASSFIELD_SHELL_DIR is dev plumbing (ADR-0019): honoured only in a dev session (GRASSFIELD_DEV exactly "1" and
-- GRASSFIELD_SESSION not "1"; session.lua sets GRASSFIELD_SESSION=1 before this file loads), so a stray value in a real
-- session cannot send the lock key's request to another shell (follow-up of the re-review of bf9e280).
local dev_session = os.getenv("GRASSFIELD_DEV") == "1" and os.getenv("GRASSFIELD_SESSION") ~= "1"
local shell_dir = dev_session and os.getenv("GRASSFIELD_SHELL_DIR") or nil
local shell_selector = (shell_dir and shell_dir ~= "") and ("-p '" .. shell_dir .. "'") or "-p '/usr/share/grassfield/shell'"

-- Every request runs with Quickshell's option variables cleared: a stray QS_MANIFEST or QS_CONFIG_NAME in the session
-- made `qs ipc -p` exit 108 ("--path excludes --manifest"), so the lock key did nothing (re-review of bf9e280, M1;
-- the list is the one grassfield-shell.service clears; tests/security/lock_request_env.sh).
local qs_ipc = "env -u QS_CONFIG_PATH -u QS_CONFIG_NAME -u QS_MANIFEST qs ipc " .. shell_selector

-- In-process delivery (CIO-01): `custom>>gfkey/1 <target> <function> [argument...]` on socket2, read by the shell's own
-- Hyprland connection (shell/platform/shortcuts/Shortcuts.qml, which accepts exactly the requests of this file). Before, every key
-- forked `sh`, `env` and a whole Quickshell client: a held volume key started 40 of them a second, in no guaranteed order.
-- socket2 keeps the order of the keys. With a Hyprland that lacks the dispatcher, keys go through `qs ipc` as before. An empty
-- argument ('') is left out of the event (the shell reads a missing output name as "").
local in_process = (function()
  local ok, event = pcall(function() return hl.dsp.event end)
  return ok and event ~= nil
end)()

local function shell_event(target, fn)
  return "gfkey/1 " .. target .. " " .. (fn:gsub(" ''", ""))
end

local function shell(target, fn)
  if in_process then
    return hl.dsp.event(shell_event(target, fn))
  end
  return hl.dsp.exec_cmd(qs_ipc .. " call " .. target .. " " .. fn)
end

-- The security process (ADR-0041 step 1, S2): the lock lives in its own Quickshell instance, the root security.qml next to
-- the UI's shell.qml (grassfield-security.service, `qs -n -p /usr/share/grassfield/shell/security.qml`), so the lock key is
-- sent there, with the same cleared variables and the same dev rule for the directory.
local security_selector = (shell_dir and shell_dir ~= "") and ("-p '" .. shell_dir .. "/security.qml'") or "-p '/usr/share/grassfield/shell/security.qml'"
local security_ipc = "env -u QS_CONFIG_PATH -u QS_CONFIG_NAME -u QS_MANIFEST qs ipc " .. security_selector

-- A lock request always ends in a locked session (the opus review of 77a0ceb3, MAJOR-1): when the security process
-- does not answer `lock lock` (restarting, stopped at its start limit, an earlier build without the target), the request goes
-- to Grassfield's stand-in, which clears the unit's failed state, starts it and asks it to lock (its own 10 s of tries), as
-- grassfield-lid's fallback does. A real session only: in a dev session the installed stand-in would act on the owner's
-- units, so the dev lock key only asks the dev security process.
local lock_fallback = dev_session and "" or "/usr/lib/grassfield/omarchy-shims/omarchy-shell"

local function security(target, fn)
  local request = security_ipc .. " call " .. target .. " " .. fn
  if target == "lock" and fn == "lock" and lock_fallback ~= "" then
    return hl.dsp.exec_cmd("a=$(timeout -k 1 5 " .. request .. " 2>/dev/null); case $a in ok|already-locked|refused:*) echo \"$a\" ;; *) exec "
      .. lock_fallback .. " lock lock ;; esac")
  end
  return hl.dsp.exec_cmd(request)
end

-- The keys of the person's keyboard (grassfield.keys): a shortcut named by a sign follows the sign, one named by a place yields to a
-- sign on the same key. The layouts are the ones this parse has reached (Omarchy's, Settings' or the person's own input.lua).
local kb_layout, kb_variant = hl.get_config("input.kb_layout"), hl.get_config("input.kb_variant")
local keys_of = require("grassfield.keys").setup(kb_layout, kb_variant)

-- The person's own shortcuts (Settings > Keyboard, ADR-0097): shortcuts.lua beside keyboard.lua. Without the module every bind keeps its keys.
local own_ok, own = pcall(require, "grassfield.shortcuts")
if not own_ok then own = nil end
if own then own.setup(keys_of.layouts[1] and keys_of.place or nil, nil, keys_of.chord) end

local function bind(keys, description, dispatcher, opts)
  opts = opts or {}
  opts.description = description
  keys = keys_of.chord(keys)
  keys_of.mark(keys)
  for _, now in ipairs(own and own.keys(keys, description) or { keys }) do hl.bind(now, keys_of.first(now, dispatcher), opts) end
end
-- The screenshot keys are bound by system.lua, after this file: nothing else takes their places.
for _, code in ipairs({ 11, 12, 13 }) do keys_of.mark("SUPER + SHIFT + code:" .. code) end

-- Which of an action's first keys (`firsts`: one chord or a list) the person changed, nil when it has them all still.
local function changed(firsts, description)
  for _, keys in ipairs(type(firsts) == "table" and firsts or { firsts }) do
    if own and not own.untouched(keys_of.chord(keys), description) then return keys end
  end
  return nil
end
-- Second keys for an action: there while its first ones are.
local function also(keys, firsts, description, dispatcher, opts)
  if not changed(firsts, description) then bind(keys, description, dispatcher, opts) end
end

-- The chords keys_of chose for one action: { { chord, dispatcher }... }. One is the same shortcut on another layout: all of them go when
-- the person changes it. Gives the chords, for also().
local function bind_chords(chords, description, opts)
  local firsts = {}
  for i, c in ipairs(chords) do firsts[i] = c[1] end
  local own_keys = changed(firsts, description)
  for _, c in ipairs(chords) do
    local options = {}
    for k, v in pairs(opts or {}) do options[k] = v end
    if own_keys == nil or own_keys == c[1] then bind(c[1], description, c[2], options) else keys_of.mark(keys_of.chord(c[1])) end
  end
  return firsts
end

-- An action on a sign, wherever the keyboard has it.
local function bind_sign(mods, signs, description, dispatcher, opts)
  local chords = {}
  for _, c in ipairs(keys_of.sign(mods, signs)) do chords[#chords + 1] = { c.chord, dispatcher } end
  return bind_chords(chords, description, opts)
end

-- App switcher (Super+Tab, Super as ⌘; shell/switcher; docs/specs/switcher.md, Key handling). No key map (submap) is used: the
-- shell takes the keyboard with an exclusive layer surface when SUPER+TAB fires, so no global mode can get stuck.
-- Hyprland records the key map that was active when a key went DOWN and checks only that map's binds on release
-- (KeybindManager.cpp, efb5099), so a release bind inside a map entered after SUPER went down never fires; the release
-- bind below lives in the default map, where SUPER went down.
--
-- Every request carries a hold id (one per physical hold of SUPER): socket2 delivers `next` and `release` in order, but
-- the `qs ipc` fallback (a Hyprland without the event dispatcher) runs them as separate processes that can arrive in
-- either order after a quick tap, and the shell orders them by id.
-- Ids start from the clock, so that a config reload (a new Lua state) never reuses ids the shell has already seen.
local switcher_id = os.time()
local switcher_held = false

local function switcher_request(request)
  return function()
    if not switcher_held then
      switcher_held = true
      switcher_id = switcher_id + 1
    end
    hl.dispatch(shell("switcher", request .. " " .. switcher_id))
  end
end

-- SUPER released: tell the shell once per hold (a stale request is ignored by the shell).
local function switcher_release()
  if not switcher_held then
    return
  end
  switcher_held = false
  hl.dispatch(shell("switcher", "release " .. switcher_id))
end

-- True while the switcher surface (exclusive keyboard grab) is mapped: SUPER+Q and SUPER+H then act on the selected app.
local function switcher_mapped()
  for _, layer in ipairs(hl.get_layers({ namespace = "grassfield-switcher" })) do
    if layer.mapped then
      return true
    end
  end
  return false
end

local function in_switcher_else(request, otherwise)
  return function()
    hl.dispatch(switcher_mapped() and shell("switcher", request) or otherwise)
  end
end

-- Full Screen and Zoom keys, as the Window menu has them (ADR-0040 step 1b's review): a window of fixed size is left alone
-- (only Exit Full Screen and Unzoom act on it). The compositor plugin decides at each press: hl.plugin.grassfield.window_size
-- returns Hyprland's own dispatcher, or a no-op for such a window. Without the plugin (or if it fails), Hyprland's dispatcher
-- as before (gate C2).
local function window_size(mode)
  local plain = hl.dsp.window.fullscreen({ mode = mode })
  return function()
    local ok, decided = pcall(function()
      return hl.plugin.grassfield.window_size(mode)
    end)
    hl.dispatch((ok and decided) or plain)
  end
end

-- Windows
-- Super+Q quits the application (every window of it is asked to close, as the app menu's Quit does), Super+W closes the window.
bind("SUPER + Q", "Quit the application", in_switcher_else("quit", shell("windows", "quit")))
bind("SUPER + W", "Close window", hl.dsp.window.close())
bind("SUPER + CTRL + F", "Full screen", window_size("fullscreen"))
bind("SUPER + ALT + F", "Zoom (fill the screen)", window_size("maximized"))
-- Window tiling (Super+Ctrl+arrows; Super plays Command here): halves, and back to the size from before. The
-- compositor plugin places the window (window-tiling); the Window menu's Move & Resize shows the same keys
-- (docs/specs/tiling.md TL26). The quarters are bound by key position (code: keycodes 30, 31, 44 and 45: U, I, J and K, in
-- the same place on QWERTY and AZERTY), as the active layout's (O arranges the windows in it, P goes to the next one:
-- docs/specs/tiling.md TL38), the arrangements take the window and the next ones of its output (tiling-arrange),
-- Super+Ctrl+Alt+Left/Right move it to the next display and Super+Ctrl+L (keycode 46, by position too, T2a) opens its tiling
-- popover with the keyboard (tile-hover). Where another shortcut's letter is on one of those keys (BÉPO, Dvorak), all seven
-- go by their letters U, I, J, K, L, O and P instead (below, after the letters are bound).
bind("SUPER + CTRL + LEFT", "Tile the window to the left half", shell("windows", "tile left"))
bind("SUPER + CTRL + RIGHT", "Tile the window to the right half", shell("windows", "tile right"))
bind("SUPER + CTRL + UP", "Tile the window to the top half", shell("windows", "tile top"))
bind("SUPER + CTRL + DOWN", "Tile the window to the bottom half", shell("windows", "tile bottom"))
bind("SUPER + CTRL + R", "Return the window to its previous size", shell("windows", "tile previous"))
bind("SUPER + CTRL + RETURN", "Fill the screen with the window", shell("windows", "tile fill"))
bind("SUPER + CTRL + C", "Center the window", shell("windows", "tile center"))
bind("SUPER + CTRL + SHIFT + LEFT", "Arrange the windows left and right", shell("windows", "arrange left-right"))
bind("SUPER + CTRL + SHIFT + RIGHT", "Arrange the windows right and left", shell("windows", "arrange right-left"))
bind("SUPER + CTRL + SHIFT + UP", "Arrange the windows top and bottom", shell("windows", "arrange top-bottom"))
bind("SUPER + CTRL + SHIFT + DOWN", "Arrange the windows bottom and top", shell("windows", "arrange bottom-top"))
bind("SUPER + CTRL + ALT + SHIFT + LEFT", "Arrange the windows left and in quarters", shell("windows", "arrange left-quarters"))
bind("SUPER + CTRL + ALT + SHIFT + RIGHT", "Arrange the windows right and in quarters", shell("windows", "arrange right-quarters"))
bind("SUPER + CTRL + ALT + SHIFT + UP", "Arrange the windows top and in quarters", shell("windows", "arrange top-quarters"))
bind("SUPER + CTRL + ALT + SHIFT + DOWN", "Arrange the windows bottom and in quarters", shell("windows", "arrange bottom-quarters"))
bind("SUPER + CTRL + ALT + LEFT", "Move the window to the display on the left", shell("windows", "nextOutput left"))
bind("SUPER + CTRL + ALT + RIGHT", "Move the window to the display on the right", shell("windows", "nextOutput right"))
bind("SUPER + CTRL + G", "Toggle floating/tiling", hl.dsp.window.float({ action = "toggle" }))
bind("SUPER + M", "Minimize window", shell("windows", "minimize"))
bind("SUPER + H", "Hide app", in_switcher_else("hide", shell("windows", "hide")))
-- Alt+F4 closes the window too: the key learnt elsewhere, free here (F4 alone is Apps).
also("ALT + F4", "SUPER + W", "Close window", hl.dsp.window.close())
bind("SUPER + mouse:272", "Move window", hl.dsp.window.drag(), { mouse = true })
bind("SUPER + mouse:273", "Resize window", hl.dsp.window.resize(), { mouse = true })

-- Application switcher: Tab (and its key repeat) moves the selection; arrows and Esc reach the shell through its grab.
bind("SUPER + TAB", "Switch application", switcher_request("next"), { repeating = true })
bind("SUPER + SHIFT + TAB", "Switch to the previous application", switcher_request("previous"), { repeating = true })
for _, key in ipairs({ "SUPER + Super_L", "SUPER + Super_R", "Super_L", "Super_R" }) do
  -- transparent: Hyprland shadows every bind whose key is still down once another bind fired (shadowKeybinds), so
  -- without it the SUPER release would be ignored after SUPER+TAB.
  bind(key, "Activate the selected application", switcher_release, { release = true, non_consuming = true, transparent = true })
end

-- Alt+Tab goes through the windows of the Desktop (or of the active Stage; docs/specs/stages.md ST10), the most recently used
-- first: one press goes back to the window used just before, held Alt goes further with each Tab. The order is read once, when
-- the hold starts: every step gives a window the focus, which would reorder a list read again. Windows that take no input (the
-- other Stages' tiers) are left out, as Hyprland's own cycle does. Without the window list (another Hyprland), or with a list of
-- one, that cycle as before.
local cycle = { held = false, list = {}, at = 1 }

local function recent_windows()
  local ok, workspace = pcall(hl.get_active_workspace)
  if not ok or type(workspace) ~= "table" and type(workspace) ~= "userdata" then return {} end
  local listed, windows = pcall(hl.get_workspace_windows, workspace)
  local out = {}
  for _, w in ipairs(listed and type(windows) == "table" and windows or {}) do
    if w.mapped ~= false and not w.hidden and w.accepts_input ~= false and type(w.address) == "string" and type(w.focus_history_id) == "number" then
      out[#out + 1] = { address = w.address, id = w.focus_history_id }
    end
  end
  table.sort(out, function(a, b) return a.id < b.id end)
  return out
end

local function cycle_windows(step)
  return function()
    if not cycle.held then
      cycle.held, cycle.list, cycle.at = true, recent_windows(), 1
    end
    if #cycle.list < 2 then
      hl.dispatch(hl.dsp.window.cycle_next({ next = step > 0 }))
      hl.dispatch(hl.dsp.window.bring_to_top())
      return
    end
    cycle.at = (cycle.at - 1 + step) % #cycle.list + 1
    hl.dispatch(hl.dsp.focus({ window = "address:" .. cycle.list[cycle.at].address }))
    hl.dispatch(hl.dsp.window.bring_to_top())
  end
end

local function cycle_release()
  cycle.held = false
end
bind("ALT + TAB", "Next window", cycle_windows(1))
bind("ALT + SHIFT + TAB", "Previous window", cycle_windows(-1))
for _, key in ipairs({ "ALT + Alt_L", "ALT + Alt_R", "Alt_L", "Alt_R" }) do
  bind(key, "End the window cycle", cycle_release, { release = true, non_consuming = true, transparent = true })
end

-- Desktops. Super+Alt+Left/Right goes to the next one, with Shift the window goes along; Super+Ctrl+1..9 goes to the n-th of the
-- display in use, with Shift the window goes there and the view follows it. Ctrl+Left/Right and Ctrl+1..9 stay with the
-- applications, where they move by word and open tabs and views (ADR-0098, which amends ADR-0002); Settings > Keyboard gives
-- them back to the Desktops (desktop_keys = "control" in keyboard.lua, read by input.lua).
-- The shell finds the desktop (Compositor.goToDesktop): the number is the one it shows, the place in the display's row, not
-- Hyprland's own number, which skips (ADR-0070, amendment of 2026-12-25); past the last one it makes one new desktop, never a
-- second empty one. While the shell is not there (its menu bar is not mapped: it restarts), Hyprland's own numbers do.
local input = package.loaded["grassfield.input"]
local function shell_up()
  local ok, layers = pcall(hl.get_layers, { namespace = "grassfield-menubar" })
  for _, layer in ipairs(ok and type(layers) == "table" and layers or {}) do
    if layer.mapped then return true end
  end
  return false
end
-- `where`: "previous", "next" or a number; `with_window`: the window in front goes along.
local function desktop(where, with_window)
  local own = where == "previous" and "r-1" or where == "next" and "r+1" or tostring(where)
  local without = with_window and hl.dsp.window.move({ workspace = own, follow = true }) or hl.dsp.focus({ workspace = own })
  local asked = with_window and shell("desktops", "send " .. where) or shell("desktops", "go " .. where)
  return function() hl.dispatch(shell_up() and asked or without) end
end
bind("SUPER + ALT + LEFT", "Previous Space", desktop("previous"))
bind("SUPER + ALT + RIGHT", "Next Space", desktop("next"))
bind("SUPER + ALT + SHIFT + LEFT", "Move the window to the previous Space", desktop("previous", true))
bind("SUPER + ALT + SHIFT + RIGHT", "Move the window to the next Space", desktop("next", true))

-- The keys by place come after the letters and signs with the same modifiers, which win over them (grassfield.keys). `finish` runs at the
-- end of this file.
local function by_place()
  local at = keys_of.places("SUPER + CTRL", { 30, 31, 44, 45, 46, 32, 33 }, { "U", "I", "J", "K", "L", "O", "P" })
  bind("SUPER + CTRL + " .. at[1], "Tile the window to the top-left quarter", shell("windows", "tile top-left"))
  bind("SUPER + CTRL + " .. at[2], "Tile the window to the top-right quarter", shell("windows", "tile top-right"))
  bind("SUPER + CTRL + " .. at[3], "Tile the window to the bottom-left quarter", shell("windows", "tile bottom-left"))
  bind("SUPER + CTRL + " .. at[4], "Tile the window to the bottom-right quarter", shell("windows", "tile bottom-right"))
  bind("SUPER + CTRL + " .. at[5], "Show the tiling options of the window", shell("windows", "tilePopover"))
  bind("SUPER + CTRL + " .. at[6], "Arrange the windows in the active layout", shell("layouts", "arrange"))
  bind("SUPER + CTRL + " .. at[7], "Use the next layout on this desktop", shell("layouts", "next"))
  bind("SUPER + CTRL + SHIFT + " .. at[7], "Use the previous layout on this desktop", shell("layouts", "previous"))
  for n = 1, 9 do
    bind_chords(keys_of.digit("SUPER + CTRL", n, desktop(n)), "Go to Desktop 1 to 9")
    bind_chords(keys_of.digit("SUPER + CTRL + SHIFT", n, desktop(n, true)), "Move the window to Desktop 1 to 9")
  end
  -- Plateaus (cahier des charges R-4.8.2: the UI name of Stages; the shell's IPC target keeps "stages"; they only do anything
  -- while Plateaus is on): bring the group of the n-th tier forward (1 = the front tier, the most recent group).
  for n = 1, 4 do
    bind_chords(keys_of.digit("SUPER + ALT", n, shell("stages", "activate " .. n)), "Bring plateau 1 to 4 forward")
  end
  bind_chords(keys_of.digit("SUPER + ALT", 8, shell("zoom", "toggle")), "Turn screen zoom on or off")
  -- The colour filter, beside the zoom: the way back too, whatever the screen looks like.
  bind_chords(keys_of.digit("SUPER + ALT", 9, shell("colorfilter", "toggle")), "Turn the colour filter on or off")
  -- Find Pointer (ADR-0079 section 5): a ring closes on the pointer, as a shake of it does.
  bind_chords(keys_of.digit("SUPER + ALT", 0, shell("pointer", "find")), "Find the pointer")
  if type(input) == "table" and input.control_changes_desktop and input.control_changes_desktop() then
    also("CTRL + LEFT", "SUPER + ALT + LEFT", "Previous Space", desktop("previous"))
    also("CTRL + RIGHT", "SUPER + ALT + RIGHT", "Next Space", desktop("next"))
    for n = 1, 9 do bind_chords(keys_of.digit("CTRL", n, desktop(n)), "Go to Desktop 1 to 9") end
  end
end

-- Input sources (Ctrl+Space selects the previous input source, Ctrl+Alt+Space the next one). Hyprland 0.56 has no Lua
-- dispatcher for it (only `hyprctl switchxkblayout`), and an xkb group option would switch only the keyboard being typed on,
-- so both go through hyprctl with "all": every keyboard follows. Bound from two layouts only: with one, Ctrl+Space stays with
-- the applications (completion in an editor), as with a single input source. Settings > Keyboard writes the layouts and
-- reloads, which parses this file again: the keys appear and disappear with that reload (the count is the kb_layout this parse
-- has reached, read with hl.get_config: the layout of Omarchy, Settings or the user's own input.lua). They are `locked`: the
-- password of the lock screen must be typeable in either layout (the old xkb option worked there too).
-- (Omarchy binds no CTRL+SPACE nor CTRL+ALT+SPACE; its SPACE binds all hold SUPER.)
local layouts, all_latin = 0, true
if type(kb_layout) == "string" and kb_layout ~= "" then
  for layout in (kb_layout .. ","):gmatch("([^,]*),") do
    layouts = layouts + 1
    all_latin = all_latin and not (type(input) == "table" and input.latin and not input.latin(layout))
  end
end
-- An input method (Japanese, Chinese, Korean: fcitx5's, ADR-0097) counts as a source: with one, the shell steps through the layouts and
-- the methods (InputSource.stepSource), since Hyprland knows only the layouts. The shell has this file read again when the first one comes.
local methods = (not dev_session and type(input) == "table" and input.input_methods) and input.input_methods() or 0
if layouts + methods >= 2 then
  -- The shortcuts follow the layout in use (the one the menu bar names): with French then US, Super+A pressed on the US layout
  -- closed the application, that key being Q on the first one. Only while every layout types Latin letters: on a Cyrillic one no
  -- letter would be found, and the first layout (always a Latin one, input.lua) goes on deciding.
  if layouts >= 2 and all_latin then hl.config({ input = { resolve_binds_by_sym = true } }) end
  local previous, following = hl.dsp.exec_cmd("hyprctl switchxkblayout all prev"), hl.dsp.exec_cmd("hyprctl switchxkblayout all next")
  if methods > 0 then previous, following = shell("input", "previous"), shell("input", "next") end
  bind("CTRL + SPACE", "Previous input source", previous, { locked = true })
  bind("CTRL + ALT + SPACE", "Next input source", following, { locked = true })
end

-- Dictation (ADR-0045 OC-5, Settings > Keyboard > Dictation): Ctrl-Super-X starts and stops the dictation tool chosen in Omarchy. 4.0.6's own
-- binding (default/hypr/bindings/voxtype.lua) runs `voxtype record toggle`; 4.5 removed that file and toggles the configured
-- backend from default/hypr/bindings/dictation.lua (`omarchy-dictation toggle`, Alt-Space): Voxtype, and since 4.6 Superwhisper (its default)
-- or Hex. The key follows both: where `omarchy-default-dictation` names a backend whose program is there it runs `omarchy-dictation toggle`,
-- else (4.0.6, no backend chosen, or its program removed) `voxtype record toggle`. Its push-to-talk on plain F9 and on the right Alt key is not
-- bound, the function keys stay the applications'. The key exists only where one of these programs is installed when this file is read, by
-- Omarchy's own rule (the backend's name is its program's; every install and removal reads the configuration again: `hyprctl reload`), and
-- never in a dev session (the owner's dictation tool would type into the owner's session). The switch, keyboard.dictation of grassfield.json, is read when
-- the key is pressed, by the command the key starts (so it needs no reload when it changes, and nothing is read on the
-- compositor's thread): a regular file only, through `timeout` (a FIFO in its place never blocks it), matched on the key
-- `"dictation": true` (the contract names no other key dictation, and a JSON string cannot hold that text unescaped). While
-- a tool is installed the key is Grassfield's even with the switch off; it then does nothing. The command starts with `test`,
-- never `[`: Hyprland's exec reads a leading `[...]` as window rules and would drop the check (tests/shell/exec_rules_prefix.sh).
-- Looked up on PATH by Lua alone (grassfield.probe.on_path, CIO-10): no `command -v` shell on Hyprland's main thread at each parse.
local function command_present(name)
  local ok, probe = pcall(require, "grassfield.probe")
  return ok and probe.on_path(name) or false
end

local function settings_file()
  local dev = os.getenv("GRASSFIELD_CONFIG_HOME")
  if dev and dev ~= "" then return dev .. "/grassfield.json" end
  local xdg = os.getenv("XDG_CONFIG_HOME")
  local base = (xdg and xdg ~= "") and xdg or ((os.getenv("HOME") or "") .. "/.config")
  return base .. "/grassfield/grassfield.json"
end

-- The tool chosen in Omarchy ("superwhisper", "hex", "voxtype"), nil when none is or the name is not one: the first line of its own file.
local function dictation_backend()
  local xdg = os.getenv("XDG_CONFIG_HOME")
  local path = ((xdg and xdg ~= "") and xdg or ((os.getenv("HOME") or "") .. "/.config")) .. "/omarchy/defaults/dictation"
  local ok, probe = pcall(require, "grassfield.probe")
  local text, unavailable = nil, true
  if ok and probe.read_file then text, unavailable = probe.read_file(path, 256) end
  if unavailable then
    local f = io.open(path, "r")
    if f then
      text = f:read(256)
      f:close()
    end
  end
  return type(text) == "string" and text:match("^([a-z0-9][a-z0-9-]*)%f[%s%z]") or nil
end

local backend = not dev_session and dictation_backend() or nil
if not dev_session and (backend and command_present(backend) or command_present("voxtype")) then
  local file = settings_file()
  if not file:find("%c") then
    local q = "'" .. file:gsub("'", "'\\''") .. "'"
    bind("SUPER + CTRL + X", "Start or stop dictation", hl.dsp.exec_cmd("test -f " .. q .. " && timeout 2 grep -Eq '\"dictation\"[[:space:]]*:[[:space:]]*true' -- "
      .. q .. " && { if command -v omarchy-dictation >/dev/null 2>&1 && tool=$(omarchy-default-dictation 2>/dev/null)"
      .. " && command -v \"$tool\" >/dev/null 2>&1; then"
      .. " exec omarchy-dictation toggle; else exec voxtype record toggle; fi; }"))
  end
end

-- Apps. The terminal gets a scope of its own in a real session (`uwsm-app --`, as the Dock and Omarchy's own bindings start
-- apps; ADR-0011): started straight from the compositor it lived in the compositor's unit (the stability audit of 2026-11-30,
-- G5). A dev session, or no uwsm-app, keeps the plain command (nothing in the owner's user manager).
local terminal = (not dev_session and command_present("uwsm-app")) and "uwsm-app -- xdg-terminal-exec" or "xdg-terminal-exec"
bind("SUPER + RETURN", "Terminal", hl.dsp.exec_cmd(terminal))
-- The drop-down terminal (ADR-0102, docs/specs/terminal.md TM5), always Grassfield's own: the running Terminal shows or hides it, or
-- one is started for it.
local drop_down = (not dev_session and command_present("uwsm-app")) and "uwsm-app -- grassfield-terminal --drop-down"
  or "grassfield-terminal --drop-down"
bind("SUPER + ALT + RETURN", "Show or hide the drop-down terminal", hl.dsp.exec_cmd(drop_down))

-- Shell surfaces (handled by grassfield-shell IPC targets)
bind("SUPER + SPACE", "Search", shell("search", "toggle"))
-- José (Q-182; ADR-0123 D-5, docs/specs/jose.md section 6): a tap opens or folds her panel; held, it opens the microphone of the dictation tool, and
-- letting go closes it. Hyprland runs a release bind only with the very modifiers it names, so a hold ends with the release of any key of the
-- chord: Super let go first would otherwise leave the microphone open. The shell ends a hold by itself too (Voice.qml). `qs ipc` calls can arrive in
-- any order, so without the event dispatcher the key only opens and folds.
do
  local chord, name, held = "SUPER + SHIFT + SPACE", "José", false
  if in_process then
    local function let_go()
      if not held then return end
      held = false
      hl.dispatch(shell("jose", "release"))
    end
    bind(chord, name, function()
      held = true
      hl.dispatch(shell("jose", "press"))
    end)
    bind(chord, name, let_go, { release = true })
    local sides = { SUPER = { "Super_L", "Super_R" }, CTRL = { "Control_L", "Control_R" }, ALT = { "Alt_L", "Alt_R" }, SHIFT = { "Shift_L", "Shift_R" } }
    local now_keys = own and own.keys(keys_of.chord(chord), name) or { keys_of.chord(chord) }
    for _, now in ipairs(now_keys) do
      local mods = {}
      for word in now:gmatch("%u+") do if sides[word] then mods[#mods + 1] = word end end
      for i, mod in ipairs(mods) do
        local others = {}
        for j, other in ipairs(mods) do if j ~= i then others[#others + 1] = other end end
        -- With and without itself: which of the two Hyprland reports for a modifier's own release is not the same for every key.
        for _, with in ipairs({ mods, others }) do
          for _, side in ipairs(sides[mod]) do
            local parts = {}
            for _, m in ipairs(with) do parts[#parts + 1] = m end
            parts[#parts + 1] = side
            hl.bind(table.concat(parts, " + "), let_go, { release = true, non_consuming = true, transparent = true, description = "José’s key let go" })
          end
        end
      end
    end
  else
    bind(chord, name, shell("jose", "toggle"))
  end
end
-- The clipboard history in Search (ADR-0034, docs/specs/clipboard.md CB-5): opens Search in its Clipboard view; again closes it.
bind("SUPER + CTRL + V", "Clipboard history", shell("search", "clipboard"))
-- Emoji & Characters (owner decision Q-25; ADR-0045 OC-3, docs/specs/clipboard.md ES-1): the popover at the pointer; again
-- closes it. The shell refuses it while the session is locked. Super+; is the key people bring from Windows (audit A13-04; fcitx5's quick
-- phrases, which had it, have no key in this session: packaging/xdg-config/fcitx5).
bind("SUPER + CTRL + SPACE", "Emoji & Characters", shell("emoji", "toggle"))
also("SUPER + semicolon", "SUPER + CTRL + SPACE", "Emoji & Characters", shell("emoji", "toggle"))
-- The page of the browser in front goes on on the phone (docs/specs/connect.md CN-25, ADR-0110); B for browser.
bind("SUPER + CTRL + B", "Continue the page on another device", shell("page", "continueOn"))
-- Apps: F4 (owner decision Q-36) and the dedicated Apps media key (docs/specs/apps.md A11).
bind("F4", "Apps", shell("apps", "toggle"))
bind("XF86LaunchA", "Apps", shell("apps", "toggle"))
bind("CTRL + UP", "Overview", shell("overview", "toggle"))
bind("SUPER + CTRL + Q", "Lock screen", security("lock", "lock"))
-- Log out, also with no shell (stability audit of 2026-12-30, ST-L02: with neither the shell nor the security process the screen was
-- empty and no key ended the session). The shell that answers opens the Grassfield menu, where Log Out… asks as always. When none
-- answers (at once with none running or in safe mode; after 20 s with a hung one, since a slow computer's shell can take more than 5
-- and still asks), the session's own way out runs: every app is asked to close and may keep its window to save, then the session ends
-- (packaging/bin/grassfield-session-end, the Grassfield menu's own path; never a kill). Not under the lock (no `locked`), and a real
-- session only: in a dev session the installed helper would end the owner's own session.
-- Super+Shift+Q is no app's command here (forwarding.lua leaves Q out of the letters it forwards with Shift).
local function log_out()
  local request = qs_ipc .. " call menubar open system ''"
  if dev_session then return hl.dsp.exec_cmd(request) end
  return hl.dsp.exec_cmd("timeout -k 1 20 " .. request .. " >/dev/null 2>&1 || exec /usr/lib/grassfield/grassfield-session-end logout")
end
bind("SUPER + SHIFT + Q", "Log out", log_out())
-- The lid switch is bound once, in system.lua (real session only): /usr/lib/grassfield/grassfield-lid calls `lock lid`.
bind("SUPER + CTRL + H", "Notification Center", shell("notifications", "toggleCenter"))
-- The capture toolbar (Shift-Super-5; ADR-0045 OC-1): a shell surface, so it opens in the nested session too, where it
-- runs no capture (shell/services/CaptureState.qml). Bound by keycode (digits need Shift on some layouts). The screenshot keys
-- and the stop key are system.lua's (real session only), which binds them with this file's bind().
bind("SUPER + SHIFT + code:14", "Screenshot and recording options", shell("capture", "toggle"))
-- The numeric keypad's 5 does the same (<KP5>, keycode 84: KP_5 with NumLock on, KP_Begin without; a keycode is the same in
-- both states). hl.bind, not bind(): Settings > Keyboard lists the literal bind() lines, and this is the same shortcut.
also("SUPER + SHIFT + code:84", "SUPER + SHIFT + code:14", "Screenshot and recording options", shell("capture", "toggle"))
bind("SUPER + ALT + ESCAPE", "Force Quit Applications", shell("menubar", "panel forcequit ''"))
bind("CTRL + ALT + DELETE", "Force Quit Applications", shell("menubar", "panel forcequit ''"))
-- The keyboard shortcuts sheet: Super+/ (with Shift where the keyboard wants it) and Super+F1, which is on every keyboard. F1 alone
-- shows it too, on the desktop and in Grassfield's own windows, which have no other help; everywhere else F1 is the application's help
-- (forwarding.lua).
local shortcuts_sheet = shell("menubar", "panel shortcuts ''")
local sheet_keys = bind_sign("SUPER", { "slash" }, "Keyboard shortcuts", shortcuts_sheet)
also("SUPER + F1", sheet_keys, "Keyboard shortcuts", shortcuts_sheet)

-- Keyboard access to the menu bar, its status menus and the Dock (gate A1): Ctrl+F2, Ctrl+F8 and Ctrl+F3.
bind("CTRL + F2", "Focus the menu bar", shell("menubar", "open system ''"))
-- "Move focus to status menus": the first status item's menu (MenuBar.openFirstStatus); Left/Right then walk the bar.
bind("CTRL + F8", "Focus the status menus", shell("menubar", "open status ''"))
bind("CTRL + F3", "Focus the Dock", shell("dock", "keyboard"))
-- Show Desktop (Super+F3, Super as ⌘): hides the windows of the Desktop and gives the desktop icons the keyboard; again, they return.
bind("SUPER + F3", "Show Desktop", shell("windows", "showDesktop"))
-- The screen reader (Super+F5, Super as ⌘; cahier des charges R-8.2): Orca reads the screen aloud, or stops.
bind("SUPER + F5", "Turn the screen reader on or off", shell("screenreader", "toggle"))
-- Screen zoom (Super+Alt+8, = or + and -; GF-064). By the signs, as they are printed: by place, "-" was the key ")" of a French
-- keyboard, so a person could enlarge the screen and not reduce it. The keypad's + and - do the same.
local zoom_in = bind_sign("SUPER + ALT", { "plus", "equal" }, "Zoom in", shell("zoom", "zoomIn"), { repeating = true })
local zoom_out = bind_sign("SUPER + ALT", { "minus" }, "Zoom out", shell("zoom", "zoomOut"), { repeating = true })
also("SUPER + ALT + KP_Add", zoom_in, "Zoom in", shell("zoom", "zoomIn"), { repeating = true })
also("SUPER + ALT + KP_Subtract", zoom_out, "Zoom out", shell("zoom", "zoomOut"), { repeating = true })
-- Turn Dock hiding on or off (Super+Alt+D).
bind("SUPER + ALT + D", "Turn Dock hiding on or off", shell("dock", "toggleAutohide"))
-- Plateaus (by_place above brings the n-th forward): make the focused window a group of its own, give the plateaus of the focused
-- display the keyboard (R-8.3: Up and Down between the tiers, Return brings a group forward, Escape gives the keyboard back).
bind("SUPER + ALT + S", "Move the window to a plateau of its own", shell("stages", "newStage"))
bind("SUPER + ALT + P", "Focus the plateaus", shell("stages", "keyboard"))

-- Keyboard launch keys: each opens the user's default app, resolved at press time by grassfield-launch-key (desktop entries
-- and xdg-mime, no package names); the Search key opens Grassfield's Search. Keys with no target here stay unbound.
-- GRASSFIELD_LAUNCH_KEY (another launcher, quoted as is below) is dev plumbing like GRASSFIELD_SHELL_DIR: the real
-- session ignores it, so a stray value cannot make these keys run another program.
local launch_key = dev_session and os.getenv("GRASSFIELD_LAUNCH_KEY") or "/usr/lib/grassfield/grassfield-launch-key"
if launch_key == "" or launch_key:find("'", 1, true) then launch_key = "/usr/lib/grassfield/grassfield-launch-key" end
local function launch(kind)
  return hl.dsp.exec_cmd("'" .. launch_key .. "' " .. kind)
end
bind("XF86Calculator", "Calculator", launch("calculator"), { locked = false })
bind("XF86Mail", "Mail", launch("mail"), { locked = false })
bind("XF86WWW", "Web browser", launch("web"), { locked = false })
bind("XF86HomePage", "Web browser", launch("web"), { locked = false })
bind("XF86Search", "Search", shell("search", "toggle"), { locked = false })
bind("XF86Explorer", "Files", launch("files"), { locked = false })
bind("XF86MyComputer", "Files", launch("files"), { locked = false })
bind("XF86Tools", "Grassfield Settings", launch("settings"), { locked = false })
bind("XF86AudioMedia", "Music", launch("music"), { locked = false })
-- Ctrl+Shift+Esc opens Activity Monitor from anywhere (Windows' Task Manager key; owner AQ6, ADR-0038 AM64).
bind("CTRL + SHIFT + ESCAPE", "Activity Monitor", launch("activity"), { locked = false })

-- Connect's shared mouse and keyboard (ADR-0103 lot C6, docs/specs/connect.md CN-20): while the pointer is on another computer, every key goes
-- there; this one stays here (allow_input_capture) and brings the pointer back, whatever became of the other computer. Without a
-- capture the dispatcher does nothing. Read with pcall: a Hyprland without the dispatcher has no capture either.
local has_release, release = pcall(function() return hl.dsp.release_input_capture() end)
if has_release and release then
  bind("SUPER + SHIFT + ESCAPE", "Bring the pointer back", release, { locked = true, allow_input_capture = true })
end

-- Hardware keys: real volume/brightness changes plus the OSD (shell/osd).
bind("XF86AudioRaiseVolume", "Volume up", shell("volume", "up"), { repeating = true, locked = true })
bind("XF86AudioLowerVolume", "Volume down", shell("volume", "down"), { repeating = true, locked = true })
bind("XF86AudioMute", "Mute", shell("volume", "mute"), { locked = true })
bind("XF86MonBrightnessUp", "Brightness up", shell("brightness", "up"), { repeating = true, locked = true })
bind("XF86MonBrightnessDown", "Brightness down", shell("brightness", "down"), { repeating = true, locked = true })
bind("XF86KbdBrightnessUp", "Keyboard brightness up", shell("keyboard", "up"), { repeating = true, locked = true })
bind("XF86KbdBrightnessDown", "Keyboard brightness down", shell("keyboard", "down"), { repeating = true, locked = true })
bind("XF86AudioMicMute", "Mute the microphone", shell("volume", "microphone"), { locked = true })
-- The player in the bar (shell/services/Media.qml), under the lock too, as the volume. A keyboard's one key sends Play or Pause.
bind("XF86AudioPlay", "Play or pause", shell("media", "toggle"), { locked = true })
bind("XF86AudioPause", "Play or pause", shell("media", "toggle"), { locked = true })
bind("XF86AudioNext", "Next track", shell("media", "next"), { locked = true })
bind("XF86AudioPrev", "Previous track", shell("media", "previous"), { locked = true })
-- Keys that act on the computer itself, by Omarchy's own commands (a real session only: they would act on the developer's keyboard).
if not dev_session then
  local function omarchy(command)
    return hl.dsp.exec_cmd("command -v " .. command:match("^%S+") .. " >/dev/null && exec " .. command)
  end
  bind("XF86KbdLightOnOff", "Keyboard light", omarchy("omarchy-brightness-keyboard cycle"), { locked = true })
  bind("XF86TouchpadToggle", "Turn the trackpad on or off", omarchy("omarchy-device-touchpad"), { locked = true })
  bind("XF86TouchpadOn", "Turn the trackpad on or off", omarchy("omarchy-device-touchpad on"), { locked = true })
  bind("XF86TouchpadOff", "Turn the trackpad on or off", omarchy("omarchy-device-touchpad off"), { locked = true })
end
-- The computer's power button asks what to do (Omarchy tells logind to leave it to the session); under the lock it puts the computer to
-- sleep (shell.qml, the "power" target).
bind("XF86PowerOff", "Power button", shell("power", "button"), { locked = true })

-- Super alone, pressed and let go, opens Apps: the key that opens the menu of the applications on most other systems. Only a clean
-- tap: no other key down before or during it, no click, less than half a second, and never over a full-screen window (a game). Settings >
-- Keyboard turns it off (super_alone = "off" in keyboard.lua), and so does Sticky Keys (input.lua).
local tap = { down = {}, count = 0 }
if not (type(input) == "table" and input.super_alone and not input.super_alone()) then
  -- Sees every key before the binds do; keeps only whether one key went down and up alone, never which.
  local watching = pcall(hl.on, "input.keyboard.key", function(code, time, state)
    if state == 0 then
      tap.clean = tap.only == code and type(time) == "number" and time - tap.since <= 500
      tap.only = nil
      if tap.down[code] then tap.down[code], tap.count = nil, tap.count - 1 end
    elseif not tap.down[code] then
      tap.down[code], tap.count = true, tap.count + 1
      tap.only, tap.since, tap.clean = tap.count == 1 and code or nil, time or 0, false
    end
  end)
  if watching then
    local open = shell("apps", "toggle")
    local function tapped()
      if not tap.clean then return end
      tap.clean = false
      local window = hl.get_active_window()
      if window and (window.fullscreen or 0) >= 2 then return end
      hl.dispatch(open)
    end
    -- Not `transparent`, unlike the switcher's: Hyprland drops it when another bind ran while Super was down, a click with Super too.
    for _, key in ipairs({ "SUPER + Super_L", "SUPER + Super_R", "Super_L", "Super_R" }) do
      hl.bind(key, tapped, { release = true, non_consuming = true, description = "Apps" })
    end
  end
end

-- The keys learnt on Windows (Settings > Keyboard, windows_keys = true in keyboard.lua; off as shipped): they take the place of
-- Super's command in the application, which Ctrl keeps. forwarding.lua leaves these chords alone.
local windows_keys = {}
if type(input) == "table" and input.windows_keys and input.windows_keys() then
  local function windows(keys, description, dispatcher)
    windows_keys[keys] = true
    bind(keys, description, dispatcher)
  end
  windows("SUPER + L", "Lock screen", security("lock", "lock"))
  windows("SUPER + D", "Show Desktop", shell("windows", "showDesktop"))
  windows("SUPER + E", "Files", launch("files"))
  windows("SUPER + I", "Grassfield Settings", launch("settings"))
  windows("SUPER + P", "Displays", launch("displays"))
  windows("SUPER + V", "Clipboard history", shell("search", "clipboard"))
  windows("SUPER + SHIFT + S", "Screenshot and recording options", shell("capture", "toggle"))
  windows("SUPER + LEFT", "Tile the window to the left half", shell("windows", "tile left"))
  windows("SUPER + RIGHT", "Tile the window to the right half", shell("windows", "tile right"))
  windows("SUPER + UP", "Fill the screen with the window", shell("windows", "tile fill"))
  windows("SUPER + DOWN", "Return the window to its previous size", shell("windows", "tile previous"))
end

by_place()

-- Trackpad gestures (L2: verified by the owner on real hardware; nested sessions have no touchpad). Settings > Trackpad > More
-- Gestures turns each off (mouse-trackpad.lua, read by grassfield.input, which the session loads first; without it, all on).
local gestures = (type(input) == "table" and input.settings) and input.settings() or { gesture_spaces = true, gesture_overview = true, gesture_apps = true }
if gestures.gesture_spaces then
  hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })
end
-- Overview and Apps follow the fingers (CIO-01's gesture part): each update of the swipe or pinch sends its progress
-- (0..1) to the shell, `custom>>gfgesture/1 <kind> <phase> <progress>` on socket2, and the end says whether the gesture
-- completes (past half way, or flicked toward its goal) or goes back. A shell surface that follows the progress animates
-- with it; otherwise the shell opens or closes at a completed end, as the discrete gesture did (shell/platform/shortcuts/Shortcuts.qml).
-- A Hyprland without the event dispatcher: the discrete gesture through `qs ipc`, as before.
local tracked = {}
tracked.swipe_distance = (function()
  local ok, v = pcall(hl.get_config, "gestures.workspace_swipe_distance")
  v = ok and tonumber(v) or nil
  return (v and v >= 50 and v <= 5000) and v or 300
end)()

-- progress(e, state) -> 0..1 from the accumulated motion of this gesture (state.dy: swipe distance, state.scale: pinch).
function tracked.gesture(kind, progress_of)
  local state = {}
  local function send(phase, p, tail)
    hl.dispatch(hl.dsp.event(string.format("gfgesture/1 %s %s %s%s", kind, phase, tracked.format(p), tail or "")))
  end
  local function step(e)
    if e.delta and type(e.delta.y) == "number" then state.dy = state.dy + e.delta.y end
    if type(e.scale) == "number" then state.scale = e.scale end
    local p = math.max(0, math.min(1, progress_of(state)))
    local t = tonumber(e.time_ms) or 0
    if state.t and t > state.t then state.speed = (p - state.p) * 1000 / (t - state.t) end
    state.t, state.p = t, p
    return p
  end
  return {
    start = function(e)
      state = { dy = 0, scale = 1, p = 0, sent = 0, speed = 0 }
      send("begin", step(e))
    end,
    update = function(e)
      local p = step(e)
      -- At most one event per 1 % of progress (and every return to 0 or 1): the shell follows the fingers, socket2 is not flooded.
      if math.abs(p - state.sent) >= 0.01 or ((p == 0 or p == 1) and p ~= state.sent) then
        state.sent = p
        send("update", p)
      end
    end,
    -- Hyprland reads the end callback as `finish` (LuaBindingsConfigRules.cpp, 0.56 and 0.57): an `end` key is never called.
    finish = function(e)
      if e.cancelled then
        send("cancel", state.p or 0)
        return
      end
      send("end", state.p or 0, tracked.completes(state.p or 0, state.speed or 0) and " commit" or " back")
    end,
  }
end

-- "0", "1" or "0.xxxx": the shell's parser takes nothing else.
function tracked.format(p)
  if p <= 0 then return "0" end
  if p >= 1 then return "1" end
  local s = string.format("%.4f", p):gsub("0+$", "")
  -- 0.99996 rounds to "1.0000": "1." would be refused by the parser and the gesture's end lost (review of this series).
  if s == "1." then return "1" end
  return s == "0." and "0" or s
end

-- The gesture completes past half way, or when the fingers leave moving toward its goal (2 lengths a second), not from the
-- very start.
function tracked.completes(p, speed)
  return p >= 0.5 or (p >= 0.1 and speed >= 2)
end

local function swipe_up(s) return -s.dy / tracked.swipe_distance end
local function swipe_down(s) return s.dy / tracked.swipe_distance end
-- A pinch from the whole hand to half its span (scale 1 to 0.5) is the whole way, and the spread back likewise (1 to 2).
local function pinch_in(s) return (1 - s.scale) * 2 end
local function pinch_out(s) return (s.scale - 1) end

if gestures.gesture_overview then
  if in_process then
    hl.gesture({ fingers = 3, direction = "up", action = tracked.gesture("overview-open", swipe_up) })
    hl.gesture({ fingers = 3, direction = "down", action = tracked.gesture("overview-close", swipe_down) })
  else
    hl.gesture({ fingers = 3, direction = "up", action = function() hl.exec_cmd(qs_ipc .. " call overview open") end })
    hl.gesture({ fingers = 3, direction = "down", action = function() hl.exec_cmd(qs_ipc .. " call overview close") end })
  end
end
-- Apps: pinch with the thumb and three fingers opens it, spreading them closes it (docs/specs/apps.md A11).
if gestures.gesture_apps then
  if in_process then
    hl.gesture({ fingers = 4, direction = "pinchin", action = tracked.gesture("apps-open", pinch_in) })
    hl.gesture({ fingers = 4, direction = "pinchout", action = tracked.gesture("apps-close", pinch_out) })
  else
    hl.gesture({ fingers = 4, direction = "pinchin", action = function() hl.exec_cmd(qs_ipc .. " call apps open") end })
    hl.gesture({ fingers = 4, direction = "pinchout", action = function() hl.exec_cmd(qs_ipc .. " call apps close") end })
  end
end

-- The commands of Search the person gave keys to (shortcuts.lua, ADR-0097). A command is named by its id, which has only letters, digits, dots and dashes.
-- Lock Screen is asked of the security process, as the lock key is: it locks whatever state the shell is in.
for _, command in ipairs(own and own.commands or {}) do
  local request = command.id == "sys.lock" and security("lock", "lock") or shell("search", "run " .. command.id)
  hl.bind(command.keys, keys_of.first(command.keys, request), { description = command.action })
end

-- The module's value (require("grassfield.bindings")): what forwarding.lua leaves alone and shows, what system.lua binds with, and
-- what tests/shell/bindings_inprocess.sh checks.
return { bind = bind, also = also, tracked = tracked, shell_event = shell_event, in_process = in_process, windows_keys = windows_keys,
  shortcuts_sheet = not changed(sheet_keys, "Keyboard shortcuts") and shortcuts_sheet or nil, next_window = shell("windows", "cycleApp") }
