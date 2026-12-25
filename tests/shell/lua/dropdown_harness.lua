-- Runs config/hypr/grassfield/placement.lua against a stub `hl` and checks where the drop-down terminal opens (window.open).
-- Usage: lua dropdown_harness.lua <placement.lua>; prints "PASS|FAIL <name>" lines, exit 1 on any FAIL.
local calls, handlers = {}, {}
hl = {
  dispatch = function(d) calls[#calls + 1] = d end,
  get_windows = function() return {} end,
  on = function(ev, fn) handlers[ev] = fn end,
  dsp = { window = {
    resize = function(a) return { kind = "resize", x = a.x, y = a.y } end,
    move = function(a) return { kind = "move", x = a.x, y = a.y } end,
    center = function() return { kind = "center" } end,
  } },
}
assert(loadfile(arg[1]))()
local fails = 0
-- The second display of two, at scale 1.25: free area x 2000, y 30, w 1536, h 834.
local mon = { x = 2000, y = 0, width = 1920, height = 1080, scale = 1.25, reserved = { top = 30, bottom = 0, left = 0, right = 0 } }
local function open(tag, more)
  calls = {}
  local w = { mapped = true, floating = true, fullscreen = 0, class = "org.grassfield.Terminal", title = "bash", xdg_tag = tag,
    address = "0x1", at = { x = 2300, y = 200 }, size = { x = 1000, y = 600 }, monitor = mon }
  for k, v in pairs(more or {}) do w[k] = v end
  handlers["window.open"](w)
  return calls
end
local function check(name, ok)
  print((ok and "PASS " or "FAIL ") .. name)
  if not ok then fails = fails + 1 end
end

local c = open("terminal-dropdown-50")
check("against the menu bar, in the middle, half the free area high", #c == 2 and c[1].kind == "resize" and c[1].x == 1228
  and c[1].y == 417 and c[2].kind == "move" and c[2].x == 2154 and c[2].y == 30)
c = open("terminal-dropdown-100")
check("the whole free area at most", #c == 2 and c[1].y == 834 and c[2].y == 30)
c = open("terminal-dropdown-999")
check("a larger number is the whole free area", #c == 2 and c[1].y == 834)
c = open("terminal-dropdown-1")
check("a smaller number than the settings allow is their least", #c == 2 and c[1].y == 166)
for _, tag in ipairs({ "terminal", "terminal-dropdown-", "terminal-dropdown-5000", "terminal-dropdown-50x", "xterminal-dropdown-50" }) do
  check("not a drop-down terminal: " .. tag, #open(tag) == 0)
end
check("another app that claims the tag is left alone", #open("terminal-dropdown-50", { class = "org.example.App" }) == 0)
check("no display: nothing is dispatched", #open("terminal-dropdown-50", { monitor = false }) == 0)
check("full screen: nothing is dispatched", #open("terminal-dropdown-50", { fullscreen = 2 }) == 0)
os.exit(fails == 0 and 0 or 1)
