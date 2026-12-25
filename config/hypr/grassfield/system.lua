-- Real-session system integration that Omarchy's own session provides and Grassfield would otherwise lose
-- (docs/audits/final-1.0/02-omarchy-compatibility.md §5.3). Loaded by session.lua only: the nested dev session has no
-- lid, no removable media and must never take screenshots of the owner's screen.

-- Screenshots, with Super as Command (the habit kept): Command+Shift+3 the screen (every display, one picture each), Command+Shift+4 and
-- Print a selection (a drag, or a click on a window; Esc cancels) (ADR-0035 D-10, owner decision Q4). Grassfield's capture (grim
-- and slurp in Grassfield's colours) saves where the toolbar's Save to says (by default the Screenshots folder in Pictures) under a dated name,
-- copies to the clipboard and shows a notice with "Open in Preview". Command+Shift+5 opens the capture toolbar, a shell surface bound in bindings.lua (ADR-0045 OC-1). Bound by
-- keycode (digits need Shift on some layouts). None of these keys runs under the session lock (no `locked` option).
local function capture(mode)
  return hl.dsp.exec_cmd("/usr/lib/grassfield/grassfield-capture " .. mode)
end
hl.bind("SUPER + SHIFT + code:12", capture("screen"), { description = "Screenshot of the screen" })
hl.bind("SUPER + SHIFT + code:13", capture("selection"), { description = "Screenshot of a selection" })
-- The numeric keypad's 3 and 4 do the same (<KP3> keycode 89, <KP4> keycode 83: KP_3 and KP_4 with NumLock on, KP_Next and
-- KP_Left without; a keycode is the same in both states).
hl.bind("SUPER + SHIFT + code:89", capture("screen"), { description = "Screenshot of the screen" })
hl.bind("SUPER + SHIFT + code:83", capture("selection"), { description = "Screenshot of a selection" })
hl.bind("PRINT", capture("selection"), { description = "Screenshot of a selection" })
-- Command+Shift+2 reads the text in an area (Capture Text, ADR-0066 A4; a crosshair, Esc cancels): the text goes to the clipboard.
-- Its keypad twin is <KP2> (keycode 88: KP_2 with NumLock on, KP_Down without).
hl.bind("SUPER + SHIFT + code:11", capture("text"), { description = "Capture text from the screen" })
hl.bind("SUPER + SHIFT + code:88", capture("text"), { description = "Capture text from the screen" })
-- Stop the screen recording (Super+Ctrl+Esc; ADR-0045 OC-1), or the countdown of a capture: the helper signals only
-- the recorder it started (its pid, start time and parent), never a process found by its name.
hl.bind("SUPER + CTRL + ESCAPE", capture("stop"), { description = "Stop the screen recording" })

-- Lid (closing the lid with an external display keeps the computer running on that display; without one it sleeps and
-- the screen is locked first). logind decides about suspend; the script locks, and turns the laptop panel off while the lid
-- is closed with an external display. The monitor events reconcile after hot-plug, and so does every configuration reload.
local lid = "/usr/lib/grassfield/grassfield-lid"
hl.bind("switch:on:Lid Switch", hl.dsp.exec_cmd(lid .. " closed"), { locked = true })
hl.bind("switch:off:Lid Switch", hl.dsp.exec_cmd(lid .. " opened"), { locked = true })
-- The same under the names other machines give their lid (Omarchy 4.6 binds them too): Apple Silicon's SMC, a Chromebook's embedded
-- controller, a device-tree laptop (Snapdragon X). Without them such a lid closed asked for no lock unless the computer slept
-- (R12 review of 2026-12-25).
for _, name in ipairs({ "Apple SMC power/lid events", "cros_ec_buttons", "gpio-keys" }) do
  hl.bind("switch:on:" .. name, hl.dsp.exec_cmd(lid .. " closed"), { locked = true })
  hl.bind("switch:off:" .. name, hl.dsp.exec_cmd(lid .. " opened"), { locked = true })
end
hl.on("monitor.added", function() hl.exec_cmd(lid .. " reconcile") end)
hl.on("monitor.removed", function() hl.exec_cmd(lid .. " reconcile") end)
hl.on("config.reloaded", function() hl.exec_cmd(lid .. " reconcile") end)

-- Clamshell mode across a configuration reload (audit G4): a reload (Settings > Displays, Mouse, Keyboard, a theme change)
-- drops the rule grassfield-lid added at run time, and the laptop panel came back on with the lid closed. The script's marker
-- ($XDG_RUNTIME_DIR/grassfield-lid-internal-off) names the panel while it is off; each parse keeps it off here, after the
-- user's monitors.lua and Settings' rules, so the panel never lights up between the reload and the script's next look. Only
-- while another display is up: a marker left behind must never leave the computer without a screen (at the session's
-- first parse no display is up yet: the script switches the panel off at the first monitor event, as before).
local M = {}

function M.marked_panel()
  local run = os.getenv("XDG_RUNTIME_DIR")
  if not run or run == "" then
    return nil
  end
  local f = io.open(run .. "/grassfield-lid-internal-off", "r")
  if not f then
    return nil
  end
  local name = (f:read(64) or ""):match("^([%w%-]+)\n?$")
  f:close()
  if name and (name:match("^eDP%-%w+$") or name:match("^LVDS%-%w+$") or name:match("^DSI%-%w+$")) then
    return name
  end
  return nil
end

function M.another_display(panel)
  local ok, monitors = pcall(hl.get_monitors)
  if not ok or type(monitors) ~= "table" then
    return false
  end
  for _, m in ipairs(monitors) do
    local ok_name, name = pcall(function() return m.name end)
    if ok_name and type(name) == "string" and name ~= "" and name ~= panel then
      return true
    end
  end
  return false
end

M.panel_off = M.marked_panel()
if M.panel_off and M.another_display(M.panel_off) then
  hl.monitor({ output = M.panel_off, disabled = true })
else
  M.panel_off = nil
end

return M
