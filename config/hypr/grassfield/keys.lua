-- Which physical keys a shortcut takes on the person's keyboard (ADR-0078, amendment of 2026-12-25). Used by bindings.lua and
-- forwarding.lua.
--
-- A shortcut is named by a letter or a sign ("SUPER + minus") or by a place ("SUPER + code:15", the sixth digit key). Hyprland matches a
-- sign only where the key gives it without Shift, and runs every bind that matches: on a French keyboard the sixth digit key is
-- "-", so Super+- zoomed out twice and Super+6 zoomed out too; on a German one "/" is Shift+7 and Super+/ did not exist. So:
--   1. a sign wins over a place. The digit whose key is taken by a sign is reached as it is typed there, with Shift;
--   2. a sign that needs Shift is bound with Shift, by its place;
--   3. what the application receives is the digit, with Shift where the keyboard wants it.
-- The signs of each layout are in keysigns.lua. A layout that is not in it (the person's own) has the signs Hyprland finds and the
-- places as on a US keyboard. tests/shell/key_layouts.py checks every layout Settings offers.
--
-- Several layouts: the binds follow the one in use when every one of them types Latin letters (input.resolve_binds_by_sym, which
-- bindings.lua sets), so a place taken by a sign on one of them only is decided at the press (M.first and M.unless_first).

local M = {}

local ok, data = pcall(require, "grassfield.keysigns")
if not ok or type(data) ~= "table" or type(data.codes) ~= "table" then data = { codes = {} } end

-- The names of the signs that shortcuts are bound to, as xkb and Hyprland write them.
local SIGNS = { minus = "-", equal = "=", plus = "+", slash = "/", comma = ",", bracketleft = "[", bracketright = "]", colon = ":",
  period = ".", semicolon = ";" }
local MODS = { SUPER = true, CTRL = true, ALT = true, SHIFT = true }

-- One layout: { plain = { [code] = sign }, shifted = { [code] = sign }, at = { [sign] = code }, at_shift = { [sign] = code },
-- every = { [sign] = { code... } } }: a few layouts give one sign on two keys, and Hyprland takes both.
local function layout_of(name)
  for _, row in ipairs(data) do
    if (" " .. row[1] .. " "):find(" " .. name .. " ", 1, true) then
      local out = { plain = {}, shifted = {}, at = {}, at_shift = {}, every = {} }
      for level, sides in ipairs({ { out.plain, out.at }, { out.shifted, out.at_shift } }) do
        local i = 0
        for sign in row[level + 1]:gmatch(utf8.charpattern) do
          i = i + 1
          local code = data.codes[i]
          if code and sign ~= " " then
            sides[1][code] = sign
            if not sides[2][sign] then sides[2][sign] = code end
            if level == 1 then
              out.every[sign] = out.every[sign] or {}
              table.insert(out.every[sign], code)
            end
          end
        end
      end
      return out
    end
  end
  return nil
end

-- The layouts of the session, in order; false for one the table does not know.
M.layouts = {}
-- Chords already bound by a letter or a sign: taken["CTRL SUPER"][code][layout index] = true.
local taken = {}

function M.setup(kb_layout, kb_variant)
  M.layouts, taken = {}, {}
  local variants = {}
  for v in ((type(kb_variant) == "string" and kb_variant or "") .. ","):gmatch("([^,]*),") do variants[#variants + 1] = v end
  if type(kb_layout) ~= "string" or kb_layout == "" then kb_layout = "us" end
  for l in (kb_layout .. ","):gmatch("([^,]*),") do
    local variant = variants[#M.layouts + 1] or ""
    M.layouts[#M.layouts + 1] = layout_of(l .. (variant ~= "" and ":" .. variant or "")) or false
  end
  return M
end

-- "SUPER + SHIFT + minus" -> "SHIFT SUPER", "minus".
local function split(chord)
  local mods, key = {}, nil
  for token in chord:gmatch("[^+%s]+") do
    if MODS[token:upper()] then mods[#mods + 1] = token:upper() else key = token end
  end
  table.sort(mods)
  return table.concat(mods, " "), key
end

local function sign_of(key)
  if not key then return nil end
  return SIGNS[key] or (#key == 1 and key:lower()) or nil
end

-- A bind on a letter or a sign: its key is taken, on each layout where it gives that sign alone. Every bind of the session
-- goes through here (the bind() of bindings.lua and of forwarding.lua), before the ones by place with the same modifiers.
function M.mark(chord)
  local mods, key = split(chord)
  local code = key and key:match("^code:(%d+)$")
  local sign = sign_of(key)
  taken[mods] = taken[mods] or {}
  for i, layout in ipairs(M.layouts) do
    for _, at in ipairs(code and { tonumber(code) } or (layout and sign and layout.every[sign]) or {}) do
      taken[mods][at] = taken[mods][at] or {}
      taken[mods][at][i] = true
    end
  end
end

-- "all", "some" or "none" of the layouts have a bind on this key already.
local function taken_on(chord)
  local mods, key = split(chord)
  local at = taken[mods] and taken[mods][tonumber(key:match("%d+"))]
  if not at then return "none" end
  local n = 0
  for _ in pairs(at) do n = n + 1 end
  return n >= #M.layouts and "all" or "some"
end

-- Whether no letter or sign has the key of this chord by place.
function M.free(chord)
  return taken_on(chord) == "none"
end

-- With several layouts, a sign's bind says at the press that it ran, and the bind by place on the same key then does nothing
-- (Hyprland runs both, in the order they were bound).
local ran = false
local function run(dispatcher)
  if type(dispatcher) == "function" then return dispatcher() end
  return hl.dispatch(dispatcher)
end
function M.first(chord, dispatcher)
  local _, key = split(chord)
  if #M.layouts < 2 or not sign_of(key) then return dispatcher end
  return function()
    ran = true
    hl.timer(function() ran = false end, { timeout = 1, type = "oneshot" })
    return run(dispatcher)
  end
end
local function unless_first(dispatcher)
  return function()
    if not ran then return run(dispatcher) end
  end
end

-- The chords of a place: { { chord, dispatcher }... }. `other` is the chord where a sign has the key.
local function by_place(chord, other, dispatcher)
  local state, out = taken_on(chord), {}
  if state == "none" then out[1] = { chord, dispatcher } end
  if state == "some" then out[1] = { chord, unless_first(dispatcher) } end
  if state ~= "none" and other and taken_on(other) == "none" then out[#out + 1] = { other, dispatcher } end
  return out
end

-- Where a layout has the digit `n`, and whether it takes Shift there (nil: neither alone nor with Shift, as on a Lithuanian
-- keyboard; the place is then the n-th digit key, 0 the tenth).
local function digit_at(layout, n)
  local sign = tostring(n)
  if layout and layout.at[sign] then return layout.at[sign], false end
  if layout and layout.at_shift[sign] then return layout.at_shift[sign], true end
  return (n == 0 and 10 or n) + 9, nil
end

-- The key of the digit `n` with `mods`; with Shift where a sign has it.
function M.digit(mods, n, dispatcher)
  local out, seen = {}, {}
  for _, layout in ipairs(M.layouts) do
    local code = "code:" .. digit_at(layout, n)
    if not seen[code] then
      seen[code] = true
      local shifted = not mods:find("SHIFT", 1, true) and mods .. " + SHIFT + " .. code or nil
      for _, c in ipairs(by_place(mods .. " + " .. code, shifted, dispatcher)) do out[#out + 1] = c end
    end
  end
  return out
end

-- A sign wherever it is on the keyboard: alone (Hyprland finds it, on any layout), and with Shift by its place on a layout that
-- needs it. `signs`: the sign and those that stand for it ({ "plus", "equal" }), the first one free is taken with Shift.
function M.sign(mods, signs)
  local out, seen, unreached = {}, {}, {}
  for i, layout in ipairs(M.layouts) do
    local plain = not layout
    for _, name in ipairs(signs) do plain = plain or (layout and layout.at[SIGNS[name]] ~= nil) end
    if not plain then unreached[#unreached + 1] = i end
  end
  if #unreached < #M.layouts then
    for _, name in ipairs(signs) do
      for _, layout in ipairs(M.layouts) do
        local chord = mods .. " + " .. name
        if (not layout or layout.at[SIGNS[name]]) and not seen[chord] then
          seen[chord] = true
          out[#out + 1] = { chord = chord, key = name }
        end
      end
    end
  end
  for _, i in ipairs(unreached) do
    for _, name in ipairs(signs) do
      local code = M.layouts[i].at_shift[SIGNS[name]]
      local chord = code and mods .. " + SHIFT + code:" .. code
      if chord and (seen[chord] or taken_on(chord) == "none") then
        if not seen[chord] then out[#out + 1] = { chord = chord, key = "code:" .. code, shift = true } end
        seen[chord] = true
        break
      end
    end
  end
  return out
end

-- Keys bound by place for their position under the hand ({30, 31, 44, 45} for U, I, J, K): by place when none of them is taken, else by
-- `letters`. A list of key names in the same order.
function M.places(mods, codes, letters)
  for _, code in ipairs(codes) do
    if taken_on(mods .. " + code:" .. code) ~= "none" then return letters end
  end
  local out = {}
  for i, code in ipairs(codes) do out[i] = "code:" .. code end
  return out
end

-- Two keys side by side for Back and Forward where [ and ] need another key held: right of P, else right of L, else right of 0,
-- else the first pair from the right of a row of letters that no shortcut has.
local PAIRS = { { 34, 35 }, { 47, 48 }, { 20, 21 } }
for _, row in ipairs({ { 24, 35 }, { 38, 48 }, { 52, 61 } }) do
  for code = row[2] - 1, row[1], -1 do PAIRS[#PAIRS + 1] = { code, code + 1 } end
end
function M.side_by_side(mods)
  for _, pair in ipairs(PAIRS) do
    if M.free(mods .. " + code:" .. pair[1]) and M.free(mods .. " + code:" .. pair[2]) then
      return "code:" .. pair[1], "code:" .. pair[2]
    end
  end
  return nil
end

-- A letter that no layout of the session has (Q on an Esperanto keyboard) goes by its place on a US keyboard. Every bind of the
-- session asks: the chord to bind.
local us = layout_of("us")
local function missing(key)
  if not key or not key:match("^%a$") or not us then return nil end
  local at = us.at[key:lower()]
  for _, layout in ipairs(M.layouts) do
    if not layout or layout.at[key:lower()] then return nil end
    -- Another shortcut's letter or sign is there: a few layouts for one language's phonetics have no key left for this one.
    local there = layout.plain[at] or ""
    if there:match("^%a$") then return nil end
    for _, sign in pairs(SIGNS) do
      if there == sign then return nil end
    end
  end
  return at
end
function M.chord(chord)
  local code = missing(select(2, split(chord)))
  return code and chord:gsub("%a$", "code:" .. code) or chord
end

-- Whether a letter's key is free with `mods` (a shortcut by place has it on a few layouts).
function M.letter_free(mods, letter)
  for _, layout in ipairs(M.layouts) do
    local at = layout and (layout.at[letter:lower()] or us.at[letter:lower()])
    if at and not M.free(mods .. " + code:" .. at) then return false end
  end
  return true
end

-- Where a letter or a sign is on the first layout ("code:24"), nil when it is not on a key alone: two names of one key are then the same
-- keys for the person's own shortcuts (shortcuts.lua, as OwnShortcuts.js with the same signs).
function M.place(key)
  local first, sign = M.layouts[1], sign_of(key)
  local at = first and sign and first.at[sign]
  return at and "code:" .. at or nil
end

-- What to send so that the application receives a letter, a sign or a digit: the key by its place on the first layout.
-- Hyprland sends a forwarded key with the first layout in force, whatever layout is in use, but looks its name up on the one in
-- use: by name, Super+A sent Ctrl+Q with a US keyboard in use after a French one, and nothing at all with a Cyrillic one.
function M.to_send(key)
  local first = M.layouts[1]
  local sign = sign_of(key)
  if not first or not sign then return key end
  local lost = missing(key)
  if lost then return "code:" .. lost end
  return #M.layouts > 1 and first.at[sign] and "code:" .. first.at[sign] or key
end

-- The digit `n` as the application receives it: the key and whether Shift goes with it. A layout that types its digits neither
-- alone nor with Shift sends the keypad's (NumLock's modifier with them), which Qt and Chromium take for the digit.
local KEYPAD = { [0] = 90, 87, 88, 89, 83, 84, 85, 79, 80, 81 }
function M.digit_to_send(n)
  local first = M.layouts[1]
  local code, shift = digit_at(first, n)
  if first and shift == nil then return "code:" .. KEYPAD[n], "MOD2" end
  return "code:" .. code, shift and "SHIFT" or nil
end

-- The class of the window that has the keyboard, lower case; "" when a shell panel (a layer surface such as
-- Search, the switcher, a menu) or nothing holds it (CIO-08): a forwarded key goes to the keyboard's holder, and
-- Hyprland keeps the last window active while a panel has the keys, so the active window would decide for Search. With the
-- compositor plugin it asks it (hl.plugin.grassfield.keyboard_holder); without it, a mapped layer that takes the keyboard
-- exclusively holds it, else the active window does.
function M.holder_class()
  local answered, holder = pcall(function() return hl.plugin.grassfield.keyboard_holder() end)
  if answered and type(holder) == "string" then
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

return M
