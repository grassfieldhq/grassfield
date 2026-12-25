-- Stacking (floating-first windows): the window that takes focus comes to the front, whole, above every other window.
--
-- Hyprland 0.56 focuses a floating window on a click but does not raise it, so clicking the visible part of a
-- window that sits behind another one left the front window on top. The Grassfield titlebar already raises on its
-- own press (compositor/src/Titlebar.cpp focusAndRaise); this covers a press anywhere else in the window, and every
-- other way a window becomes active (Dock click, switcher, a program asking for focus).
--
-- Windows that are not floating cannot overlap. A full-screen window owns its workspace: a window activated over it
-- comes in front (Hyprland marks a focused floating window allowed over full screen), and when the full-screen window
-- takes the focus back everything over it goes behind it again. Without that, a terminal focused over a full-screen
-- game stayed drawn above it after switching back (owner report 2026-12-20). A zoomed window (Grassfield Zoom is
-- Hyprland's maximized mode) is an ordinary window: it is raised when it takes focus, and a window activated
-- over it comes in front of it (owner report 2026-10-23: a zoomed Spotify clicked behind Chrome took the focus and
-- stayed behind). Hyprland's fullscreen value is a mode mask: 1 maximized, 2 full screen, 3 both.

local function full_screen(window)
  return window ~= nil and (window.fullscreen or 0) >= 2
end

-- Grassfield Memos has no Float on Top (ADR-0051 D-6): a rule keyed on the app id and a tag would trust names any Wayland
-- client can claim. It returns with a compositor-plugin check of the client's real credentials.

-- Hyprland draws a zoomed or full-screen window's workspace in its own pass: a floating window raised over it
-- (allowed_over_fullscreen) stays drawn above it whatever the order. When that window itself takes focus, the
-- windows over it go behind it, top one first so that they keep their order among themselves; activating one of them
-- later raises it over it again. alter_zorder bottom clears allowed_over_fullscreen. Pinned windows stay above everything.
local function lower_over_fullscreen(window, workspace)
  if not workspace then
    return
  end
  local others = workspace:get_windows() or {}
  for i = #others, 1, -1 do
    local other = others[i]
    if other.address ~= window.address and other.floating and other.allowed_over_fullscreen and not other.pinned then
      hl.dispatch(hl.dsp.window.alter_zorder({ mode = "bottom", window = "address:" .. other.address }))
    end
  end
end

local function raise(window)
  if not window then
    return
  end
  local workspace = window.workspace
  if full_screen(window) then
    local ok, err = pcall(lower_over_fullscreen, window, workspace)
    if not ok then
      print("grassfield: raise on focus failed: " .. tostring(err))
    end
    return
  end
  if not window.floating then
    return
  end
  if workspace and full_screen(workspace.fullscreen_window) then
    return
  end
  local ok, err = pcall(function()
    if window.fullscreen == 1 then
      lower_over_fullscreen(window, workspace)
    end
    hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = window }))
  end)
  if not ok then
    print("grassfield: raise on focus failed: " .. tostring(err))
  end
end

hl.on("window.active", function(window)
  raise(window or hl.get_active_window())
end)

-- The window with the keyboard is always in sight (audit of 2026-12-25, A3-16). When a display goes away (unplugged, or a laptop's lid closed on
-- an external one) Hyprland moves its Desktops to another display without showing them, and the active window stays the active one: what the person
-- typed went on into a window nobody saw, and a command ran there. Its Desktop is shown instead: the work in hand stays under the eyes.
-- After Hyprland has moved everything.
local function keep_in_sight()
  local window = hl.get_active_window()
  local workspace = window and window.workspace
  local id = workspace and workspace.id
  if type(id) ~= "number" or id <= 0 or window.pinned then
    return
  end
  for _, monitor in ipairs(hl.get_monitors() or {}) do
    local shown = monitor.active_workspace
    if shown and shown.id == id then
      return
    end
  end
  hl.dispatch(hl.dsp.focus({ workspace = tostring(id) }))
  hl.dispatch(hl.dsp.focus({ window = "address:" .. window.address }))
end

hl.on("monitor.removed", function()
  hl.timer(function()
    local ok, err = pcall(keep_in_sight)
    if not ok then
      print("grassfield: keeping the active window in sight failed: " .. tostring(err))
    end
  end, { timeout = 100, type = "oneshot" })
end)
