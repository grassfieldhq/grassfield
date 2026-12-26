-- An application that asks for the front while the person types elsewhere (audit of 2026-12-25, A11-09; docs/specs/compositor.md
-- "Activation requests").
--
-- `misc.focus_on_activate` is on (looknfeel.lua): a link opened from another application, a file chosen in Files, bring their window forward.
-- Hyprland 0.57 gives the front only to a request that carries the serial of an input its application received, but it keeps the last few
-- hundred serials, however old, and an X11 application's request carries none: a message that arrives or a page that has loaded could
-- still take the keyboard in the middle of a sentence. So while the person types (hl.plugin.grassfield.typing: two keys within three
-- seconds, no click, Return or shortcut since) the window keeps its mark, which the Dock shows on its tile, and not the focus.
--
-- Hyprland says `window.urgent` before it decides and reads the window's own `focus_on_activate` after it: the property is set there, and taken
-- back as soon as the person has stopped (it says nothing of a second request while the window's mark stands). A window that a rule
-- already refuses (Telegram, apps.lua) is refused as before. Without the plugin nothing is known of the typing: every request takes the
-- front, as before.

local M = {}

-- How often the held windows are looked at while there are any, in ms.
M.CHECK = 200
-- address -> true: windows whose requests are held back now.
M.held = {}

function M.typing()
  local ok, typing = pcall(function() return hl.plugin.grassfield.typing() end)
  return ok and typing == true
end

local function prop(address, value)
  pcall(hl.dispatch, hl.dsp.window.set_prop({ prop = "focus_on_activate", value = value, window = "address:" .. address }))
end

local function check()
  if M.typing() then
    hl.timer(check, { timeout = M.CHECK, type = "oneshot" })
    return
  end
  for address in pairs(M.held) do prop(address, "unset") end
  M.held = {}
end

function M.on_request(window)
  if not window or window.active or type(window.address) ~= "string" or not M.typing() then return false end
  local waiting = next(M.held) ~= nil
  M.held[window.address] = true
  prop(window.address, "0")
  if not waiting then hl.timer(check, { timeout = M.CHECK, type = "oneshot" }) end
  return true
end

hl.on("window.urgent", function(window)
  local ok, err = pcall(M.on_request, window)
  if not ok then
    print("grassfield: holding back a request for the front failed: " .. tostring(err))
  end
end)

return M
