-- The person's own keyboard shortcuts (ADR-0097). Settings > Keyboard > Keyboard Shortcuts writes shortcuts.lua beside keyboard.lua, one
-- line for each shortcut that is not Grassfield's own any more:
--   { "Lock screen", "SUPER + CTRL + Q", "SUPER + CTRL + K" },     the action, the keys it had, the keys it has
--   { "Show Desktop", "SUPER + F3", "" },                          no keys: switched off
-- Read as text, never run (as input.lua's read_table), and only keys can come from it: what an action does stays in bindings.lua. A line
-- acts on a bind only when both its action and its first keys are that bind's, so one written for another version of Grassfield changes
-- nothing. A key the person gave to an action is that action's alone: every other bind of the same keys is left out, those of the
-- application in front (forwarding.lua) included. bindings.lua and forwarding.lua ask M.keys for each bind; the shell has them read again
-- when the file changes (shell/platform/SessionConfig.qml). The rules are those of ui/Grassfield/Ui/OwnShortcuts.js, which writes the file.

local M = {}

local MODIFIERS = { SUPER = true, CTRL = true, ALT = true, SHIFT = true }
-- Keys bound by their place, by the name they have in the list (OwnShortcuts.js keyName).
local PLACES = { ["code:30"] = "U", ["code:31"] = "I", ["code:44"] = "J", ["code:45"] = "K", ["code:46"] = "L", ["code:19"] = "0" }
for n = 1, 9 do PLACES["code:" .. (n + 9)] = tostring(n) end

local function split(keys)
  local held, key = {}, nil
  for token in (keys .. "+"):gmatch("%s*(.-)%s*%+") do
    if MODIFIERS[token] then held[token] = true
    elseif key == nil and token ~= "" then key = token
    else return nil end
  end
  if key == nil then return nil end
  return held, key
end

-- Where a letter or a sign is on the keyboard ("code:24", nil when it is not known): set by whoever knows its layout (M.setup), so that two
-- names of one key are the same keys.
M.place = nil

-- One spelling for the same keys: the modifiers in one order, then the key by its place where it is known, else by its name.
function M.canonical(keys)
  local held, key = split(keys)
  if not held then return keys end
  local out = {}
  for _, name in ipairs({ "SUPER", "CTRL", "ALT", "SHIFT" }) do if held[name] then out[#out + 1] = name end end
  if M.place then
    out[#out + 1] = key:match("^code:") and key or M.place(key) or key:upper()
  else
    out[#out + 1] = PLACES[key] or key:upper()
  end
  return table.concat(out, "+")
end

-- Keys a person may choose: with Super, or with two of Ctrl, Alt and Shift of which one is not Shift, or a function key. A letter alone
-- could not be typed any more, and Ctrl with a letter belongs to the applications.
function M.valid(keys)
  if type(keys) ~= "string" or #keys > 64 then return false end
  local held, key = split(keys)
  if not held or not (key:match("^[%w_]+$") or key:match("^code:%d%d?%d?$")) or key:match("^XF86") then return false end
  if key:match("^F%d%d?$") then return true end
  local others = (held.CTRL and 1 or 0) + (held.ALT and 1 or 0) + (held.SHIFT and 1 or 0)
  return held.SUPER == true or (others >= 2 and (held.CTRL or held.ALT) ~= nil)
end

function M.path()
  local dev = os.getenv("GRASSFIELD_CONFIG_HOME")
  if dev and dev ~= "" then return dev .. "/shortcuts.lua" end
  local xdg = os.getenv("XDG_CONFIG_HOME")
  local base = (xdg and xdg ~= "") and xdg or ((os.getenv("HOME") or "") .. "/.config")
  return base .. "/grassfield/shortcuts.lua"
end

-- {[action .. "\0" .. its first keys, canonical] = keys now ("" for none)} and the set of the keys given.
function M.read(path)
  local changes, given = {}, {}
  local f = io.open(path or M.path(), "r")
  if not f then return changes, given end
  local text = f:read(65536) or ""
  f:close()
  for line in text:gmatch("[^\n]+") do
    if #line <= 300 then
      local action, first, now = line:match('^%s*{ "([^"\\]*)", "([^"\\]*)", "([^"\\]*)" },%s*$')
      if action and (now == "" or (M.valid(now) and not given[M.canonical(now)])) then
        changes[action .. "\0" .. M.canonical(first)] = now
        if now ~= "" then given[M.canonical(now)] = true end
      end
    end
  end
  return changes, given
end

-- Reads the file, with `place` for the keyboard in use (nil: keys are told apart by their names).
function M.setup(place, path)
  M.place = place
  M.changes, M.given = M.read(path)
  return M
end
M.setup()

-- The keys to bind for an action whose own keys are `keys`: a list, empty when the person switched it off or gave its keys to another.
-- A media key (XF86...) stays beside the keys the person adds to its action.
function M.keys(keys, action)
  local now = M.changes[(action or "") .. "\0" .. M.canonical(keys)]
  if now ~= nil then
    local out = {}
    if keys:match("^XF86") then out[1] = keys end
    if now ~= "" then out[#out + 1] = now end
    return out
  end
  if M.given[M.canonical(keys)] then return {} end
  return { keys }
end

-- Whether the action still has its own first keys (a second set of keys for it follows them).
function M.untouched(keys, action)
  return M.changes[action .. "\0" .. M.canonical(keys)] == nil
end

return M
