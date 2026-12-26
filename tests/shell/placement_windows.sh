#!/usr/bin/env bash
# Where a new window opens (config/hypr/grassfield/placement.lua) and which one keeps the keyboard in sight (stacking.lua), run by a plain Lua
# interpreter against a stub of Hyprland's `hl`:
#   - fit: the margin of a filled window on a side with no room, and the title bar's place only above a window that has the plugin's
#     (audit of 2026-12-25, A3-28);
#   - cascade: a window never opens exactly over another one (A3-14, A11-19; ADR-0026 point 2);
#   - Chromium's windows without an app id: the video pinned at its proportions, the bar "Stop sharing" bare at the foot of the screen, the
#     front given back (A3-32, A4-42); Firefox's video by its translated titles (apps.lua);
#   - a display that goes away: the Desktop of the active window is shown (A3-16);
#   - a request for the front while the person types is held back (attention.lua, A11-09).
# Needs `lua`.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
if ! command -v lua >/dev/null; then echo "SKIP: no Lua interpreter"; exit 0; fi
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/placement-windows.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fail=0
expect() { if [[ $2 == "$3" ]]; then echo "PASS: $1"; else echo "FAIL: $1: got [$2], want [$3]"; fail=1; fi; }

cat >"$tmp/run.lua" <<'LUA'
local repo = arg[1]
local handlers, log, windows, timers = {}, {}, {}, {}
local active, monitors, typing
local function proxy(path)
  return setmetatable({}, { __index = function(_, k) return proxy(path .. "." .. k) end,
                            __call = function(_, a) return { dsp = path:gsub("^dsp%.window%.", ""):gsub("^dsp%.", ""), a = a or {} } end })
end
local rules = {}
hl = setmetatable({
  on = function(name, fn) handlers[name] = fn end,
  timer = function(fn) timers[#timers + 1] = fn end,
  window_rule = function(r) rules[r.name or ""] = r end,
  dispatch = function(d)
    local a, out = d.a, d.dsp
    for _, k in ipairs({ "x", "y", "tag", "prop", "value", "action", "workspace" }) do if a[k] ~= nil then out = out .. " " .. tostring(a[k]):gsub("%.0$", "") end end
    if type(a.window) == "string" then out = out .. " @" .. a.window:gsub("address:", "") end
    log[#log + 1] = out
    if type(a.window) == "table" and d.dsp == "resize" then a.window.size = { a.x, a.y } end
    if type(a.window) == "table" and d.dsp == "move" then a.window.at = { a.x, a.y } end
  end,
  get_windows = function() return windows end,
  get_active_window = function() return active end,
  get_monitors = function() return monitors end,
  plugin = { grassfield = { typing = function() return typing end } },
}, { __index = function() return function() end end })
hl.dsp = proxy("dsp")
for _, file in ipairs({ "placement", "stacking", "attention", "apps", "windows" }) do dofile(repo .. "/config/hypr/grassfield/" .. file .. ".lua") end
-- A 14-inch laptop: 1280 x 720, the menu bar and the Dock reserved.
local monitor = { x = 0, y = 0, width = 1280, height = 720, scale = 1, reserved = { top = 24, bottom = 80, left = 0, right = 0 } }
local n = 0
local function open(t)
  n = n + 1
  local w = { address = "0x" .. n, floating = true, fullscreen = 0, class = "org.example.app", title = "x", monitor = monitor, workspace = { id = 1 }, pid = 10, focus_history_id = 0 }
  for k, v in pairs(t) do w[k] = v end
  for _, o in ipairs(windows) do o.focus_history_id = o.focus_history_id + 1 end
  windows[#windows + 1] = w
  log = {}
  handlers["window.open"](w)
  return w, table.concat(log, "; ")
end
local function box(w) return string.format("%d,%d %dx%d", w.at[1], w.at[2], w.size[1], w.size[2]) end
print("own bar " .. box(open({ class = "sanaga", tags = { "grassfield-client-chrome*" }, at = { 0, 0 }, size = { 1400, 900 } })))
windows = {}
print("plugin bar " .. box(open({ at = { 0, 0 }, size = { 1400, 900 } })))
windows = {}
print("small " .. box(open({ at = { 0, 300 }, size = { 400, 300 } })))
windows = {}
local places = {}
for _ = 1, 6 do places[#places + 1] = string.format("%d,%d", table.unpack(open({ class = "foot", at = { 290, 85 }, size = { 700, 500 } }).at)) end
print("cascade " .. table.concat(places, " "))
windows = {}
open({ at = { 290, 85 }, size = { 700, 500 } })
print("other desktop " .. box(open({ at = { 290, 85 }, size = { 700, 500 }, workspace = { id = 2 } })))
windows = {}
open({ at = { 290, 85 }, size = { 700, 500 }, accepts_input = false })
print("plateau " .. box(open({ at = { 290, 85 }, size = { 700, 500 } })))
windows = {}
open({ class = "org.grassfield.Files", xdg_tag = "browser", at = { 100, 60 }, size = { 800, 500 } })
print("copying " .. box(open({ class = "org.grassfield.Files", xdg_tag = "progress", at = { 400, 250 }, size = { 480, 120 } })))
windows = {}
print("alone " .. box(open({ class = "org.grassfield.Files", xdg_tag = "progress", at = { 400, 250 }, size = { 480, 120 } })))
print("quiet " .. tostring(rules["gf-files-progress"] and rules["gf-files-progress"].no_initial_focus))
windows = {}
local chrome = open({ class = "google-chrome", at = { 100, 100 }, size = { 900, 500 }, pid = 77 })
print("video " .. select(2, open({ class = "", title = "Mode PIP (Picture-in-Picture)", at = { 500, 300 }, size = { 320, 180 }, pid = 77 })))
local bar = select(2, open({ class = "", title = "Votre écran est partagé", at = { 277, 329 }, size = { 726, 62 }, pid = 77 })):gsub(chrome.address, "chrome")
print("bar " .. bar)
print("stranger " .. select(2, open({ class = "", title = "Votre écran est partagé", at = { 277, 329 }, size = { 726, 62 }, pid = 78 })))
-- A display went away.
local function unplug()
  log, timers = {}, {}
  handlers["monitor.removed"]()
  for _, t in ipairs(timers) do t() end
  return table.concat(log, "; ")
end
monitors = { { active_workspace = { id = 1 } } }
active = { address = "0xaa", workspace = { id = 2 } }
print("unplugged " .. unplug())
active = { address = "0xaa", workspace = { id = 1 } }
print("in sight [" .. unplug() .. "]")
active = { address = "0xaa", workspace = { id = -98 } }
print("special [" .. unplug() .. "]")
active = nil
print("nothing [" .. unplug() .. "]")
-- A request for the front.
local function urgent(t)
  log, timers = {}, {}
  handlers["window.urgent"](t)
  return table.concat(log, "; ")
end
typing = false
print("asked [" .. urgent({ address = "0xbb" }) .. "]")
typing = true
print("typing " .. urgent({ address = "0xbb" }))
log = {}
local again = timers[1]
timers = {}
again()
print("still typing [" .. table.concat(log, "; ") .. "] " .. #timers)
typing = false
timers[1]()
print("stopped " .. table.concat(log, "; "))
local pip = rules["gf-app-pip"].match.title
for _, title in ipairs({ "Incrustation vidéo", "Bild-im-Bild", "Picture-in-Picture", "ピクチャーインピクチャー" }) do
  if not ("|" .. pip:gsub("^%^%(", ""):gsub("%)%$$", "") .. "|"):find("|" .. title .. "|", 1, true) and title ~= "Picture-in-Picture" then print("MISSING " .. title) end
end
print("anchored " .. tostring(pip:sub(1, 2) == "^(" and pip:sub(-2) == ")$"))
LUA
out=$(lua "$tmp/run.lua" "$root")
printf '%s\n' "$out" | sed 's/^/    /'
of() { sed -n "s/^$1 //p" <<<"$out"; }
expect "a window that draws its own bar, too large: the filled window's margins, nothing kept for a bar it does not have" "$(of 'own bar')" "8,32 1264x600"
expect "a window with the plugin's bar: 32 px above it, the margins at the sides and the foot" "$(of 'plugin bar')" "8,56 1264x576"
expect "a window that fits may stand at the screen's edge" "$(of small)" "0,300 400x300"
expect "windows opened at the same place go down and to the right, then start again at the top left" "$(of cascade)" "290,85 322,117 8,56 40,88 72,120 40,56"
expect "a window on another Desktop is not in the way" "$(of 'other desktop')" "290,85 700x500"
expect "nor one of another plateau, which stands in the strip" "$(of plateau)" "290,85 700x500"
expect "Files' progress window: the lower right corner of its browser window, not its middle" "$(of copying)" "404,424 480x120"
expect "without a browser window, the corner of the free area" "$(of alone)" "784,504 480x120"
expect "it opens without taking the keyboard" "$(of quiet)" "true"
expect "Chrome's video keeps its proportions and stays above" "$(of video)" "set_prop keep_aspect_ratio 1; pin enable"
expect "Chrome's bar: bare, at the foot in the middle, above, and the front goes back" "$(of bar)" "tag +grassfield-bare; move 277 578; pin enable; focus @chrome"
expect "a window without an app id of another program is left alone" "$(of stranger)" ""
expect "a display goes away: the Desktop of the active window is shown, and it keeps the keyboard" "$(of unplugged)" "focus 2; focus @0xaa"
expect "nothing to do when it is in sight, on a special workspace, or when there is none" "$(of 'in sight')$(of special)$(of nothing)" "[][][]"
expect "a request for the front is granted when the person does not type" "$(of asked)" "[]"
expect "and held back while they do" "$(of typing)" "set_prop focus_on_activate 0 @0xbb"
expect "for as long as they do" "$(of 'still typing')" "[] 1"
expect "not after" "$(of stopped)" "set_prop focus_on_activate unset @0xbb"
expect "Firefox's video is known by its title in every language, exactly" "$(of anchored)$(of MISSING)" "true"
exit $fail
