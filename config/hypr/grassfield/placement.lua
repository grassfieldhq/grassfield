-- Placement (floating-first windows, CLAUDE.md §2): an application's first window opens large and centred, never smaller than the application's
-- usual default, and a window that arrives with a size of its own keeps it.
--
-- Every new window floats (windows.lua) and Hyprland gives a floating window the size its client committed. A browser
-- that has no stored geometry commits a small one, so it opened as a small window.
--   * Hyprland already centres a new floating window (over its parent for a dialog); no rule overrides that.
--   * The first window of a browser that is smaller than the default below is grown to it. Size is only ever raised, so
--     a size the browser restores from its own state is kept. Popups (empty title), dialogs and any later window of an
--     application (a sibling already mapped), Picture-in-Picture and pinned or xdg-tagged windows are skipped.
-- Other applications decide their own size (Grassfield apps, terminals, dialogs, panels).
--   * Every new floating window is then fitted: its title bar opens below the menu bar and the window on its
--     screen, made smaller when it is larger than the free area. See `fit`.
--   * A window that would open exactly over another one opens down and to the right of it. See `cascade`.
--   * Chromium's own little windows (the video taken out of a page, the bar "Stop sharing") are put where they belong. See `browser_panel`.

-- Fraction of the monitor's usable area. The window never covers the whole screen.
local DEFAULT_WIDTH = 0.72
local DEFAULT_HEIGHT = 0.82

-- Window classes (lower case) whose main window is grown to the default size.
local LARGE_CLASSES = {
  ["chromium"] = true, ["google-chrome"] = true, ["google-chrome-stable"] = true, ["google-chrome-beta"] = true,
  ["google-chrome-unstable"] = true, ["brave-browser"] = true, ["microsoft-edge"] = true, ["vivaldi-stable"] = true,
  ["helium"] = true, ["firefox"] = true, ["firefox_firefox"] = true, ["zen"] = true, ["zen-browser"] = true,
  ["librewolf"] = true, ["org.mozilla.firefox"] = true, ["org.chromium.chromium"] = true,
}

local function xy(value)
  if type(value) ~= "table" then
    return nil
  end
  local x, y = value.x or value[1], value.y or value[2]
  if type(x) ~= "number" or type(y) ~= "number" then
    return nil
  end
  return x, y
end

local function usable_size(monitor)
  local width, height = monitor.width, monitor.height
  if type(width) ~= "number" or type(height) ~= "number" then
    return nil
  end
  local scale = type(monitor.scale) == "number" and monitor.scale > 0 and monitor.scale or 1
  width, height = width / scale, height / scale
  local reserved = monitor.reserved
  if type(reserved) == "table" then
    -- Reserved area (menu bar, dock): { top, bottom, left, right } or the same names as fields.
    local top = reserved.top or reserved[1] or 0
    local bottom = reserved.bottom or reserved[2] or 0
    local left = reserved.left or reserved[3] or 0
    local right = reserved.right or reserved[4] or 0
    height = height - top - bottom
    width = width - left - right
  end
  return width, height
end

-- Titlebar that grassfield-compositor draws above a window's surface (compositor/src/core/Theme.hpp kTitlebarHeight,
-- tests/compositor/titlebar_geometry.sh). Kept without the plugin: the window then opens 32 px below the menu bar.
local TITLEBAR = 32
-- The space kept round a window made to fit its screen (token tiling.margin, as a filled window's).
local MARGIN = 8

-- Free area of a monitor in layout coordinates (the menu bar and the Dock left out): x, y, width, height.
local function work_area(monitor)
  if not monitor or type(monitor.x) ~= "number" or type(monitor.y) ~= "number" then
    return nil
  end
  local width, height = usable_size(monitor)
  if not width then
    return nil
  end
  local reserved = type(monitor.reserved) == "table" and monitor.reserved or {}
  local top = reserved.top or reserved[1] or 0
  local left = reserved.left or reserved[3] or 0
  return monitor.x + left, monitor.y + top, width, height
end

-- Hyprland's Lua window object exposes no parent, transient-for or modal field (hl.meta.lua), so "not a dialog" is
-- inferred: a dialog, a popup or a second window belongs to an application that already has a mapped window.
local function has_sibling(window)
  local class = (window.class or ""):lower()
  for _, other in ipairs(hl.get_windows({ mapped = true }) or {}) do
    if other.address ~= window.address and (other.class or ""):lower() == class then
      return true
    end
  end
  return false
end

-- Grassfield's own applications name each window's role in its xdg-toplevel tag (ADR-0015). These are the main windows of the ones that open
-- several; any other tag is a panel, an alert, a memo or the drop-down terminal, which have a place of their own.
local MAIN_TAGS = { ["browser"] = true, ["viewer"] = true, ["terminal"] = true }

-- Picture-in-Picture, utility and tagged windows keep the size and the place they ask for.
local function is_auxiliary(window)
  local title = ((window.title or "") .. " " .. (window.initial_title or "")):lower()
  if title:find("picture[- ]in[- ]picture") then
    return true
  end
  local tag = window.xdg_tag or ""
  return window.pinned == true or (tag ~= "" and not MAIN_TAGS[tag])
end

local function has_tag(window, name)
  local tags = window.tags
  if type(tags) == "string" then tags = { tags } end
  for _, tag in ipairs(type(tags) == "table" and tags or {}) do
    if type(tag) == "string" and tag:gsub("%*$", "") == name then return true end
  end
  return false
end

local function grow(window)
  if not window or not window.floating or window.fullscreen ~= 0 then
    return
  end
  if not LARGE_CLASSES[(window.class or ""):lower()] or (window.title or "") == "" then
    return
  end
  if is_auxiliary(window) or has_sibling(window) then
    return
  end
  local monitor = window.monitor
  local usable_w, usable_h
  if monitor then
    usable_w, usable_h = usable_size(monitor)
  end
  local w, h = xy(window.size)
  if not usable_w or not w then
    return
  end
  local want_w, want_h = math.floor(usable_w * DEFAULT_WIDTH), math.floor(usable_h * DEFAULT_HEIGHT)
  if w >= want_w and h >= want_h then
    return
  end
  want_w, want_h = math.max(w, want_w), math.max(h, want_h)
  hl.dispatch(hl.dsp.window.resize({ x = want_w, y = want_h, window = window }))
  hl.dispatch(hl.dsp.window.center({ window = window }))
  return true
end

-- A window opens with its title bar below the menu bar and on its screen, never under the bar or off the
-- screen, and a window larger than the free area is made to fit it. Hyprland centres a floating window that is taller
-- than the free area over it (a 1080-px window on a 1080-px screen opened at y -29) and keeps the position an X11 client
-- asks for (an application restoring a stored geometry at the top-left corner opened under the bar): either way the
-- title bar was out of reach and the window could not be moved (owner defect 2026-10-22, Spotify).
-- tests/compositor/window_reachable.sh.
local function fit(window)
  if not window or not window.floating or window.fullscreen ~= 0 or window.pinned then
    return
  end
  local area_x, area_y, area_w, area_h = work_area(window.monitor)
  local x, y = xy(window.at)
  local w, h = xy(window.size)
  if not area_x or not x or not w then
    return
  end
  -- The titlebar's place above the surface, for a window that has the plugin's; one that draws its own bar has none to leave (a strip of
  -- wallpaper showed there, and the window lost that height on a laptop). A side with no room keeps the margin of a filled window.
  local bar = has_tag(window, "grassfield-client-chrome") and 0 or TITLEBAR
  local new_w = w > area_w - 2 * MARGIN and area_w - 2 * MARGIN or w
  local new_h = h > area_h - bar - MARGIN - (bar == 0 and MARGIN or 0) and area_h - bar - MARGIN - (bar == 0 and MARGIN or 0) or h
  local side, foot = new_w ~= w and MARGIN or 0, new_h ~= h and MARGIN or 0
  local new_x = math.max(area_x + side, math.min(x, area_x + area_w - side - new_w))
  local new_y = math.max(area_y + (bar == 0 and foot or bar), math.min(y, area_y + area_h - foot - new_h))
  local changed = false
  if new_w ~= w or new_h ~= h then
    hl.dispatch(hl.dsp.window.resize({ x = new_w, y = new_h, exact = true, window = window }))
    changed = true
  end
  if new_x ~= x or new_y ~= y then
    hl.dispatch(hl.dsp.window.move({ x = new_x, y = new_y, window = window }))
    changed = true
  end
  return changed
end

-- A window that would open with its corner on another window's opens one titlebar down and to the right (ADR-0026 point 2): the bar of
-- the one behind stays readable. Hyprland centres every new window, so four terminals stood in one place and looked like one, their shadows
-- adding up (audit of 2026-12-25, A3-14, A11-19). Past the free area's edge it starts again at its top left. A window as large as the area stays:
-- there is nowhere to go.
local function cascade(window)
  if not window or not window.floating or window.fullscreen ~= 0 or is_auxiliary(window) or window.class == "org.grassfield.Memos" then
    return
  end
  local area_x, area_y, area_w, area_h = work_area(window.monitor)
  local x, y = xy(window.at)
  local w, h = xy(window.size)
  if not area_x or not x or not w then
    return
  end
  local top = area_y + (has_tag(window, "grassfield-client-chrome") and MARGIN or TITLEBAR)
  local right, bottom = area_x + area_w - w, area_y + area_h - h
  if right - area_x < TITLEBAR or bottom - top < TITLEBAR then
    return
  end
  local taken = {}
  for _, other in ipairs(hl.get_windows({ mapped = true }) or {}) do
    -- A window of another plateau (Stages) stands in the strip, whatever box Hyprland keeps for it: it takes no input.
    if other.address ~= window.address and not other.hidden and other.accepts_input ~= false and other.workspace and window.workspace and other.workspace.id == window.workspace.id then
      taken[#taken + 1] = { xy(other.at) }
    end
  end
  local function free(at_x, at_y)
    for _, at in ipairs(taken) do
      if at[1] and math.abs(at[1] - at_x) < TITLEBAR / 2 and math.abs(at[2] - at_y) < TITLEBAR / 2 then return false end
    end
    return true
  end
  local new_x, new_y, round = x, y, 0
  for _ = 1, 200 do
    if free(new_x, new_y) then break end
    new_x, new_y = new_x + TITLEBAR, new_y + TITLEBAR
    if new_x > right or new_y > bottom then
      -- Each new diagonal starts one step further right, so a full one never comes back on itself.
      round = round + 1
      new_x, new_y = area_x + MARGIN + (round - 1) * TITLEBAR, top
      if new_x > right then return end
    end
  end
  if new_x == x and new_y == y then
    return
  end
  hl.dispatch(hl.dsp.window.move({ x = new_x, y = new_y, window = window }))
  return true
end

-- Two windows of Chromium come without an app id, under a title in the person's language, so no rule can name them: the video taken out of a
-- page (Picture-in-Picture), and the bar that says the screen is shared. They are known by the browser's process, and told apart by their shape:
-- the bar is a strip, a video never is. The video stays above the other windows, on every Desktop, at its proportions (as the rule
-- gf-app-pip does for a browser that names it). The bar goes to the foot of the screen, bare, on every Desktop, and leaves the front to
-- the window being shown: it opened framed in the middle of what was presented (audit of 2026-12-25, A3-32, A4-42).
local function browser_panel(window)
  if not window or (window.class or "") ~= "" or window.xwayland or not window.floating or window.fullscreen ~= 0 then
    return
  end
  local browser, before
  for _, other in ipairs(hl.get_windows({ mapped = true }) or {}) do
    if other.address ~= window.address then
      local class = (other.class or ""):lower()
      if type(window.pid) == "number" and window.pid > 0 and other.pid == window.pid and (LARGE_CLASSES[class] or class:find("^chrome%-") or class:find("^vivaldi")) then
        browser = true
      end
      if class ~= "" and type(other.focus_history_id) == "number" and (not before or other.focus_history_id < before.focus_history_id) and other.accepts_input ~= false then
        before = other
      end
    end
  end
  local w, h = xy(window.size)
  if not browser or not w or h <= 0 then
    return
  end
  local strip = h <= 120 and w / h >= 5
  if strip then
    hl.dispatch(hl.dsp.window.tag({ tag = "+grassfield-bare", window = window }))
    local area_x, area_y, area_w, area_h = work_area(window.monitor)
    if area_x then
      hl.dispatch(hl.dsp.window.move({ x = math.floor(area_x + (area_w - w) / 2), y = area_y + area_h - h, window = window }))
    end
  else
    hl.dispatch(hl.dsp.window.set_prop({ prop = "keep_aspect_ratio", value = "1", window = window }))
  end
  hl.dispatch(hl.dsp.window.pin({ action = "enable", window = window }))
  if strip and before then
    hl.dispatch(hl.dsp.focus({ window = "address:" .. before.address }))
  end
  return true
end

-- Grassfield Memos (ADR-0051 D-6): a memo window names the position it had in its xdg-toplevel tag,
-- "memo:<32 hex>@<x>,<y>" (layout coordinates, as Hyprland's window list gave them to the app); it opens there, kept
-- inside the free area of the display it opens on (the same bounds as `fit`). A tag without a position (a memo never seen by
-- the compositor) leaves Hyprland's placement. Known limit: a memo whose display is gone comes back on the one it opens on.
local function memo_place(window)
  if not window or not window.floating or window.fullscreen ~= 0 then
    return
  end
  -- The app id exactly (case-sensitive, as Memos sets it) and the tag exactly: 32 lowercase hex digits,
  -- then the position (review of the memos slice: any client could pass a loose match).
  if window.class ~= "org.grassfield.Memos" then
    return
  end
  local tag = (window.xdg_tag or ""):gsub("~$", "") -- "~": a translucent memo (windows.lua, gf-memos-blur)
  local id = "^memo:" .. string.rep("[0-9a-f]", 32)
  -- The tag may end with "!<w>x<h>" (a collapse or an expand sent it later, memo_resize below): not a position's concern.
  local hx, hy = tag:match(id .. "@(%-?%d+),(%-?%d+)$")
  if not hx then
    hx, hy = tag:match(id .. "@(%-?%d+),(%-?%d+)!%d+x%d+$")
  end
  if not hx then
    return
  end
  local area_x, area_y, area_w, area_h = work_area(window.monitor)
  local w, h = xy(window.size)
  if not area_x or not w then
    return
  end
  local x = math.max(area_x, math.min(tonumber(hx), area_x + area_w - w))
  local y = math.max(area_y + TITLEBAR, math.min(tonumber(hy), area_y + area_h - h))
  hl.dispatch(hl.dsp.window.move({ x = x, y = y, window = window }))
  return true
end

-- The drop-down terminal (ADR-0102; docs/specs/terminal.md TM5): a window of the Terminal whose xdg-toplevel tag is
-- "terminal-dropdown-<percent>" opens against the menu bar of the display in use, in its middle, that many hundredths of the
-- free area high. Nothing is left free above it: it draws its own bar (windows.lua, gf-client-chrome). It is not pinned: no rule raises a
-- window on the strength of a name its client chose (ADR-0051 D-6); its keys bring it to the desktop in use instead.
local DROPDOWN_WIDTH = 0.8
local DROPDOWN_LEAST = 20

local function dropdown_place(window)
  if not window or not window.floating or window.fullscreen ~= 0 or window.class ~= "org.grassfield.Terminal" then
    return
  end
  local percent = tonumber((window.xdg_tag or ""):match("^terminal%-dropdown%-(%d%d?%d?)$"))
  if not percent then
    return
  end
  local area_x, area_y, area_w, area_h = work_area(window.monitor)
  if not area_x then
    return
  end
  local w = math.floor(area_w * DROPDOWN_WIDTH)
  local h = math.floor(area_h * math.max(DROPDOWN_LEAST, math.min(100, percent)) / 100)
  hl.dispatch(hl.dsp.window.resize({ x = w, y = h, exact = true, window = window }))
  hl.dispatch(hl.dsp.window.move({ x = area_x + math.floor((area_w - w) / 2), y = area_y, window = window }))
  return true
end

-- Grassfield Memos' collapse (ADR-0051 D-6): a Wayland client cannot resize its own floating window, and Hyprland 0.56 keeps a
-- floating window at the size it has when the client only commits a smaller or larger surface (a collapsed memo sat on an empty
-- rectangle). So a memo that collapses or expands sends its tag again with the size it wants, "...!<w>x<h>"; when that suffix
-- changes, the window is resized to it with its top-left corner kept (a memo shrinks to its strip in place). The
-- request is only ever for the window that sent it, and the size is bounded: nothing here gives a client more than it could
-- take by resizing its own window. Only a change of the suffix acts, so a resize by the user is never undone.
local MEMO_SIZE_MAX = 16384
local MEMO_TAG_MAX = 96 -- a real tag is at most ~71 characters; a longer one is not Memos'
local memo_sizes = {}

local function memo_resize(window)
  if not window or not window.mapped or not window.floating or window.fullscreen ~= 0 or window.class ~= "org.grassfield.Memos" then
    return
  end
  local tag = window.xdg_tag or ""
  if #tag > MEMO_TAG_MAX then
    return
  end
  tag = tag:gsub("~$", "")
  local id = "^memo:" .. string.rep("[0-9a-f]", 32)
  -- The tag also carries the position the memo had when it asked ("@x,y": the app read it from Hyprland just before the
  -- change); Hyprland moves a window whose surface grows or shrinks, so the corner is put back there.
  local hx, hy, w, h = tag:match(id .. "@(%-?%d+),(%-?%d+)!(%d+)x(%d+)$")
  if not w then
    w, h = tag:match(id .. "!(%d+)x(%d+)$")
  end
  if not w then
    return
  end
  w, h = tonumber(w), tonumber(h)
  local key = tostring(window.address)
  local want = w .. "x" .. h
  if memo_sizes[key] == want then
    return
  end
  memo_sizes[key] = want
  local x, y = tonumber(hx), tonumber(hy)
  if not x then
    x, y = xy(window.at)
  end
  if not x or w < 1 or h < 1 or w > MEMO_SIZE_MAX or h > MEMO_SIZE_MAX then
    return
  end
  -- The size and the corner stay inside the free area of the display, as `fit` and memo_place do: a client gets no more
  -- than a window it could resize itself within its display. Without a display there is nothing to bound it by: no action.
  local area_x, area_y, area_w, area_h = work_area(window.monitor)
  if not area_x then
    return
  end
  w = math.min(w, area_w)
  h = math.min(h, area_h - TITLEBAR)
  if w < 1 or h < 1 then
    return
  end
  x = math.max(area_x, math.min(x, area_x + area_w - w))
  y = math.max(area_y + TITLEBAR, math.min(y, area_y + area_h - h))
  hl.dispatch(hl.dsp.window.resize({ x = w, y = h, exact = true, window = window }))
  hl.dispatch(hl.dsp.window.move({ x = x, y = y, window = window }))
end

hl.on("window.update_rules", function(window)
  local ok, err = pcall(memo_resize, window)
  if not ok then
    print("grassfield: resizing the memo failed: " .. tostring(err))
  end
end)

hl.on("window.close", function(window)
  if window then
    memo_sizes[tostring(window.address)] = nil
  end
end)

-- The progress window of Files (xdg tag "progress"): in the lower right corner of the Files window that is in front, where it covers the
-- fewest items, not over its centre; without one on this Desktop, in the corner of the free area. It opens without the keyboard
-- (windows.lua, gf-files-progress).
local PROGRESS_MARGIN = 16
local function progress_place(window)
  if not window or not window.floating or window.class ~= "org.grassfield.Files" or window.xdg_tag ~= "progress" then
    return
  end
  local area_x, area_y, area_w, area_h = work_area(window.monitor)
  local w, h = xy(window.size)
  if not area_x or not w then
    return
  end
  local browser
  for _, other in ipairs(hl.get_windows({ mapped = true }) or {}) do
    if other.address ~= window.address and other.class == window.class and other.xdg_tag == "browser" and other.workspace and window.workspace
      and other.workspace.id == window.workspace.id and (not browser or (other.focus_history_id or 0) < (browser.focus_history_id or 0)) then
      browser = other
    end
  end
  local right, bottom = area_x + area_w, area_y + area_h
  if browser then
    local bx, by = xy(browser.at)
    local bw, bh = xy(browser.size)
    if bx and bw then
      right, bottom = math.min(right, bx + bw), math.min(bottom, by + bh)
    end
  end
  local x = math.max(area_x, right - w - PROGRESS_MARGIN)
  local y = math.max(area_y, bottom - h - PROGRESS_MARGIN)
  hl.dispatch(hl.dsp.window.move({ x = x, y = y, window = window }))
  return true
end

-- CIO-17: what the hook below changed is the window's box from its first frame, not a 300 ms windowsMove animation over its
-- opening (a browser's first window seen growing, an oversized one sliding down from under the menu bar). The compositor
-- plugin warps the window to its new box (hl.plugin.grassfield.settle); without the plugin the change animates, as before.
local function settle(window)
  if not window or window.address == nil then return end
  pcall(function() hl.plugin.grassfield.settle(tostring(window.address)) end)
end

hl.on("window.open", function(window)
  local changed = false
  local ok, err = pcall(browser_panel, window)
  if not ok then
    print("grassfield: placing a browser's panel failed: " .. tostring(err))
  elseif err == true then
    settle(window)
    return
  end
  ok, err = pcall(progress_place, window)
  if not ok then
    print("grassfield: placing Files' progress window failed: " .. tostring(err))
  elseif err == true then
    settle(window)
    return
  end
  ok, err = pcall(dropdown_place, window)
  if not ok then
    print("grassfield: placing the drop-down terminal failed: " .. tostring(err))
  elseif err == true then
    settle(window)
    return -- `fit` would take it off the menu bar: a filled window's margin
  end
  ok, err = pcall(memo_place, window)
  if not ok then
    print("grassfield: placing the memo failed: " .. tostring(err))
  end
  changed = changed or (ok and err == true)
  ok, err = pcall(grow, window)
  if not ok then
    print("grassfield: default size failed: " .. tostring(err))
  end
  changed = changed or (ok and err == true)
  ok, err = pcall(fit, window)
  if not ok then
    print("grassfield: fitting the window failed: " .. tostring(err))
  end
  changed = changed or (ok and err == true)
  ok, err = pcall(cascade, window)
  if not ok then
    print("grassfield: cascading the window failed: " .. tostring(err))
  end
  changed = changed or (ok and err == true)
  -- Only a window whose box changed here: any other keeps its opening animation untouched.
  if changed then
    settle(window)
  end
end)
