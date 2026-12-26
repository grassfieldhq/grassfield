-- Grassfield's table of shortcuts and the person's own chords (cahier des charges R-6.14.11; ADR-0079 section 6, the mechanism of
-- ADR-0067 D-2). bindings.lua, forwarding.lua and system.lua bind their keys through this module; once all of them are read,
-- session.lua and dev.lua call apply(), which gives a shortcut the chord the person chose in Settings > Keyboard.
--
-- Adding a shortcut takes one line in one of those files, `bind("SUPER + …", "Description", dispatcher, opts)`, written with its
-- keys and its description as literal strings: Settings > Keyboard and the Shortcut Sheet read the lines as text
-- (ui/Grassfield/Ui/Chords.js), and the shortcut is editable with nothing more to write. Four functions, by what the person may do:
--   bind    change its chord; the person's chord replaces the default ones
--   keep    add a chord; the default one stays whatever the file says (Lock, Stop an App, stopping a recording)
--   fixed   nothing: the keys are part of what the shortcut does (the switcher's Super+Tab, the pointer, the forwarded keys)
--   series  nothing: one key per number (Ctrl+1 to 9)
-- A shortcut is named by its description ("Lock screen" is lock_screen): lines with one description are one shortcut with several
-- keys, and changing a description gives the shortcut its default chord back. The dedicated keys of a keyboard (XF86…) always stay.
--
-- The person's file: $GRASSFIELD_CONFIG_HOME or $XDG_CONFIG_HOME/grassfield (else ~/.config/grassfield) / shortcuts.lua, written
-- by Settings alone. It is data, never code: read as text, line by line, against one exact form,
--   return {
--     lock_screen = "SUPER + L",
--   }
-- and never run. A file that is too large, has any other line, an unknown modifier or key, a chord a shortcut may not take or the
-- same shortcut or chord twice is ignored whole: every default stays. All it can do is move the chord of a shortcut this
-- table already has: it names no command, no argument and no flag. Chords.js holds the same rules, and
-- tests/shell/shortcuts.sh and tests/unit/tst_chords.qml read the same files (tests/fixtures/shortcuts).

local M = {}

M.max_bytes = 16384
M.max_line = 200
M.max_entries = 128

local list = {}    -- every bound line, in order: { id, description, keys, dispatcher, opts, mode, handle }
local by_id = {}   -- the lines of a shortcut

function M.id(description)
  return (description:lower():gsub("[^a-z0-9]+", "_"):gsub("^_", ""):gsub("_$", ""))
end

local function attach(record, keys)
  return hl.bind(keys, record.dispatcher, record.opts)
end

local function add(mode, keys, description, dispatcher, opts)
  opts = opts or {}
  opts.description = description
  local record = { id = M.id(description), description = description, keys = keys, dispatcher = dispatcher, opts = opts, mode = mode }
  record.handle = attach(record, keys)
  list[#list + 1] = record
  by_id[record.id] = by_id[record.id] or {}
  table.insert(by_id[record.id], record)
end

function M.bind(keys, description, dispatcher, opts) add("bind", keys, description, dispatcher, opts) end
function M.keep(keys, description, dispatcher, opts) add("keep", keys, description, dispatcher, opts) end
function M.fixed(keys, description, dispatcher, opts) add("fixed", keys, description, dispatcher, opts) end

-- series("CTRL + code:", 10, 18, "Switch to Space %d", dispatcher_of): one key per number, counted from 1.
function M.series(keys, first, last, description, dispatcher_of, opts)
  for at = first, last do
    local n = at - first + 1
    local own = {}
    for k, v in pairs(opts or {}) do own[k] = v end
    add("fixed", keys .. at, (description:gsub("%%d", tostring(n))), dispatcher_of(n), own)
  end
end

-- ---- Chords ----------------------------------------------------------------------------------------------------------

local MODIFIERS = { "SUPER", "CTRL", "ALT", "SHIFT" }
-- The keys a person's chord may end with. Letters by name (they follow the layout), digits by position (they need Shift on some
-- layouts). No pointer button, no switch, no catch-all, no key alone but the function keys and Print.
local KEYS = {}
for letter in ("ABCDEFGHIJKLMNOPQRSTUVWXYZ"):gmatch(".") do KEYS[letter] = "letter" end
for code = 10, 19 do KEYS["code:" .. code] = "key" end
for n = 1, 12 do KEYS["F" .. n] = "function" end
for _, key in ipairs({ "RETURN", "SPACE", "TAB", "ESCAPE", "BACKSPACE", "DELETE", "INSERT", "HOME", "END", "PRIOR", "NEXT", "LEFT", "RIGHT", "UP", "DOWN" }) do
  KEYS[key] = "key"
end
KEYS.PRINT = "alone"

-- Whether the person may give this chord to a shortcut: written exactly as Settings writes it (SUPER, CTRL, ALT, SHIFT in this
-- order, then one key), with Super, Ctrl or Alt unless the key is a function key or Print. Ctrl and a letter belong to the
-- applications (Ctrl+C), Ctrl+Alt and a function key to the consoles.
function M.allowed(chord)
  if type(chord) ~= "string" or #chord > 60 then return false end
  local held, at = {}, 0
  local rest = chord
  while true do
    local modifier, after = rest:match("^(%u+) %+ (.+)$")
    if not modifier then break end
    local place
    for i, name in ipairs(MODIFIERS) do if name == modifier then place = i end end
    if not place or place <= at then return false end
    held[modifier], at, rest = true, place, after
  end
  local kind = KEYS[rest]
  if not kind then return false end
  if not (held.SUPER or held.CTRL or held.ALT) and kind ~= "function" and kind ~= "alone" then return false end
  if kind == "letter" and held.CTRL and not held.SUPER and not held.ALT then return false end
  if kind == "function" and held.CTRL and held.ALT then return false end
  return true
end

-- One name for one physical chord, to compare: the digits and the letters bound by keycode take the name of the key at that
-- place (the same on QWERTY and AZERTY for the ones Grassfield binds), and the modifiers one order.
local AT_CODE = {}
for i = 0, 9 do AT_CODE["CODE:" .. (10 + i)] = tostring((i + 1) % 10) end
for first, row in pairs({ [24] = "QWERTYUIOP", [38] = "ASDFGHJKL", [52] = "ZXCVBNM" }) do
  for i = 1, #row do AT_CODE["CODE:" .. (first + i - 1)] = row:sub(i, i) end
end

function M.canonical(keys)
  local held, key = {}, ""
  for part in keys:gmatch("[^+]+") do
    local token = part:match("^%s*(.-)%s*$"):upper()
    if token == "SUPER" or token == "CTRL" or token == "ALT" or token == "SHIFT" then held[token] = true else key = AT_CODE[token] or token end
  end
  local out = {}
  for _, name in ipairs(MODIFIERS) do if held[name] then out[#out + 1] = name end end
  out[#out + 1] = key
  return table.concat(out, "+")
end

-- ---- The person's file ------------------------------------------------------------------------------------------------

function M.path()
  local dev = os.getenv("GRASSFIELD_CONFIG_HOME")
  if dev and dev ~= "" then return dev .. "/shortcuts.lua" end
  local xdg = os.getenv("XDG_CONFIG_HOME")
  local base = (xdg and xdg ~= "") and xdg or ((os.getenv("HOME") or "") .. "/.config")
  return base .. "/grassfield/shortcuts.lua"
end

-- The text of a file Settings wrote -> { id = chord }, or nil and why it is refused whole.
function M.parse(text)
  if #text > M.max_bytes then return nil, "too large" end
  local chords, taken, entries, state = {}, {}, 0, "before"
  for raw in (text .. "\n"):gmatch("([^\n]*)\n") do
    if #raw > M.max_line then return nil, "a line is too long" end
    if raw:match("^%s*$") or raw:match("^%-%-") then
      -- A comment or an empty line, anywhere.
    elseif state == "before" and raw == "return {" then
      state = "inside"
    elseif state == "inside" and raw == "}" then
      state = "after"
    elseif state == "inside" then
      local id, chord = raw:match('^  ([a-z0-9][a-z0-9_]*) = "([%w:+ ]+)",$')
      if not id or not M.allowed(chord) then return nil, "a line is not a shortcut and a chord" end
      local same = M.canonical(chord)
      if chords[id] or taken[same] then return nil, "a shortcut or a chord is there twice" end
      entries = entries + 1
      if entries > M.max_entries then return nil, "too many shortcuts" end
      chords[id], taken[same] = chord, true
    else
      return nil, "a line does not belong there"
    end
  end
  if state ~= "after" then return nil, "not a list of shortcuts" end
  return chords
end

-- The file's text, or nil when there is none. The configuration is read on Hyprland's main thread: a plain file only, never
-- waiting (a FIFO or a symlink in its place is no file), through the compositor plugin when it answers (no process started,
-- grassfield.probe) and the guarded `head` of looknfeel.lua at a login's first parse.
local function read(path)
  if path:sub(1, 1) ~= "/" or path:find("%c") then return nil end
  local text, unavailable = require("grassfield.probe").read_file(path, M.max_bytes + 1)
  if unavailable and type(io.popen) == "function" then
    local q = "'" .. path:gsub("'", "'\\''") .. "'"
    local ok, p = pcall(io.popen, "[ -f " .. q .. " ] && [ ! -L " .. q .. " ] && timeout 2 head -c " .. (M.max_bytes + 1) .. " -- " .. q .. " 2>/dev/null", "r")
    if ok and p then
      text = p:read("a")
      p:close()
    end
  end
  return type(text) == "string" and text ~= "" and text or nil
end

-- ---- Applying it ------------------------------------------------------------------------------------------------------

-- A default the person's chord takes the place of: never a kept shortcut's, never a dedicated key's.
local function replaceable(record)
  return record.mode == "bind" and record.keys:sub(1, 4) ~= "XF86"
end

-- The chords that can hold together: the ones of a shortcut this table has, on keys nothing else of Grassfield keeps. A chord
-- that is taken (a default a later version added, a file written by hand) is left out and its shortcut keeps its default, which
-- can take a chord in turn: until nothing changes.
function M.resolve(wanted)
  local accepted = {}
  for id, chord in pairs(wanted) do
    if by_id[id] and by_id[id][1].mode ~= "fixed" then accepted[id] = chord end
  end
  local again
  repeat
    again = false
    local held = {}
    for _, record in ipairs(list) do
      if not (accepted[record.id] and replaceable(record)) then held[M.canonical(record.keys)] = record.id end
    end
    for id, chord in pairs(accepted) do
      if held[M.canonical(chord)] then
        accepted[id], again = nil, true
      end
    end
  until not again
  return accepted
end

-- Called once the whole table is bound. Whatever goes wrong here costs the person's chords only: the defaults are bound already.
function M.apply()
  local text = read(M.path())
  if not text then return end
  local wanted, why = M.parse(text)
  if not wanted then
    print("grassfield: shortcuts: the person's chords are ignored (" .. why .. "): every shortcut keeps its default")
    return
  end
  local accepted = M.resolve(wanted)
  -- Every replaced default goes first, so that a chord one shortcut leaves is free for another. A bind is put out by its handle:
  -- hl.unbind(keys) would also take what the person's own user.lua bound on the same keys. Never handle:remove(): Hyprland 0.56
  -- removes by modifiers and key, and a bind on a `code:` key has none (LuaKeybind.cpp keybindRemove, KeybindManager.cpp
  -- removeKeybind), so every other one with the same modifiers would go with it.
  for _, record in ipairs(list) do
    if accepted[record.id] and replaceable(record) then
      if record.handle then record.handle:set_enabled(false) else hl.unbind(record.keys) end
      record.handle = nil
    end
  end
  for id, chord in pairs(accepted) do attach(by_id[id][1], chord) end
  for id in pairs(wanted) do
    if by_id[id] and not accepted[id] then print("grassfield: shortcuts: " .. id .. " keeps its default: its chord is taken") end
  end
end

return M
