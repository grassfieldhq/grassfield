-- Grassfield look and feel (master-prompt §5.5, ADR-0002, ADR-0003).
-- Values mirror ui/tokens/tokens.json ("window.*", "motion.*"); keep both in sync.

hl.config({
  general = {
    -- Floating-first desktop: gaps only matter for the rare tiled window.
    gaps_in = 4,
    gaps_out = 8,
    float_gaps = 0,
    border_size = 1,
    col = {
      -- The window's contact edge, a dark device pixel outside the window: the dark appearance's (tokens
      -- window.edgeDark and window.edge*OpacityDark). The shell pushes the current appearance's pair at start, on a change
      -- and after a reload (fainter in the light appearance; ADR-0039 step 6, C-4; ADR-0024 note 2026-11-03;
      -- shell/platform/Compositor.qml pushEdge). At 1.25 the border is one device pixel (0.8 pt). The dark appearance's light
      -- inner rim is left to the plugin: Hyprland 0.56.2's inner glow (decoration.glow) has no window rule and skips the
      -- rounded corners, and it lit the client's top row under a third-party window's titlebar (ADR-0024 note 2026-11-03).
      active_border = "rgba(00000094)",
      inactive_border = "rgba(00000080)",
    },
    resize_on_border = true,
    extend_border_grab_area = 8,
    hover_icon_on_border = true,
    allow_tearing = false,
    -- A window whose dialog asks a question takes its own clicks (Hyprland's default hands them to whatever lies behind it): a click beside
    -- LibreOffice's "Save changes?" brought a hidden window over the question, which then no longer had the keyboard (A3-26).
    modal_parent_blocking = false,
    layout = "dwindle",
    snap = {
      enabled = true,
      window_gap = 8,
      monitor_gap = 8,
    },
  },

  decoration = {
    -- One window radius for every window (cahier des charges R-4.5.1, owner decision Q-11; token radius.sheet): 16.7 pt
    -- circle-equivalent at 45 degrees. Hyprland 0.56.2 draws a corner of CWindow::rounding() = rounding x rounding_power / 2
    -- pt (22.1 here), cut to whole device pixels (27 at 1.25), as a superellipse of that power: its 45-degree point is that
    -- radius x (1 - 2^(-1/2.6)) in. Measured on GF-REF at 1.25 (ADR-0024 note 2026-11-04): 17 puts it 4.88 to 4.89 pt from
    -- both edges (16.7 circle-equivalent), 16 gives 16.2, 18 gives 18.1, 20 gave 19.8. The rules gf-third-party-rounding and
    -- gf-client-chrome-info-rounding (windows.lua) set the same 17 (a rule's cap is 20).
    rounding = 17,
    rounding_power = 2.6,
    active_opacity = 1.0,
    inactive_opacity = 1.0,
    fullscreen_opacity = 1.0,
    dim_inactive = false,

    -- The window shadow, on Grassfield's elevation scale (cahier des charges R-4.5.2 and R-4.1.8; docs/design-system.md
    -- section 7, tokens window.shadow*): the active window's 0 24 60 at 28 %, black (color.light.shadow). offset is its y
    -- (window.shadowActiveOffsetY), color's alpha its opacity (window.shadowActiveOpacity: 71 / 255). Hyprland 0.56.2 draws
    -- alpha x (1 - d / range)^render_power outside the window box moved by the offset, alpha inside it
    -- (tests/compositor/edge_measure.py model). render_power 2 is the falloff the compositor plugin draws its soft shadow with
    -- (compositor/src/core/WindowShadow.hpp); range is for the session without the plugin: it puts as much shadow outside the window
    -- as the section's blur of 60 (window.shadowActiveBlur) does, a Gaussian of sigma = blur / 2 at the same opacity:
    -- range / (power + 1) = blur / (2 sqrt(2 pi)) = 0.1995 blur, so 36.
    -- An inactive window has the reduced shadow: color_inactive's alpha is window.shadowInactiveOpacity (41 / 255).
    -- Hyprland 0.56.2 holds one range and one offset for every window (no window rule sets them; its only shadow rule is
    -- no_shadow), so with the compositor plugin loaded the plugin draws the shadow itself, section 7's 0 10 28 on a window that
    -- is not key, at these colours (ADR-0076, docs/specs/compositor.md FR3); this range and offset are the shadow without the
    -- plugin, where an inactive window keeps the active size. These are the light appearance's opacities: the shell pushes the pair of the appearance
    -- shown (window.shadow*OpacityDark, 50 % and 35 %, in the dark one) at start, on a change and after a reload
    -- (shell/platform/Compositor.qml pushShadow; UI audit of 2026-12-12, O1). tests/unit/tst_windowshadow.qml holds these
    -- values to the tokens.
    shadow = {
      enabled = true,
      range = 36,
      render_power = 2,
      sharp = false,
      color = "rgba(00000047)",
      color_inactive = "rgba(00000029)",
      offset = { 0, 24 },
      scale = 1.0,
    },

    -- Blur is used by Grassfield shell surfaces (layer rules); app windows stay opaque.
    blur = {
      enabled = true,
      size = 18,
      -- The Balanced effects, the default (cahier des charges section 5.2); the shell asks for 3 passes with Full and turns the blur
      -- off with Reduced (shell/platform/Compositor.qml pushBlur).
      passes = 2,
      new_optimizations = true,
      ignore_opacity = true,
      xray = false,
      noise = 0.015,
      contrast = 1.0,
      brightness = 1.0,
      vibrancy = 0.18,
      vibrancy_darkness = 0.0,
      popups = true,
      special = false,
    },
  },

  animations = {
    enabled = true,
    workspace_wraparound = false,
  },

  -- VRR, direct scanout and tearing (CIO audit note, decision 2026-11-19): a full-screen game or video gets
  -- variable refresh (Adaptive-Sync applies to the frontmost full-screen content, never as a desktop-wide
  -- flicker risk on panels whose brightness wobbles at low refresh), and its surface goes straight to the display when it
  -- declares itself a game (content-type), which the plugin's decorations never defeat (none is drawn in full screen).
  -- Tearing stays off: nothing tears, and an app that asks for it gets vsync. The desktop itself keeps a fixed refresh.
  -- The owner checks it on a VRR display (docs/specs/compositor.md, owner checks).
  render = {
    direct_scanout = 2, -- auto: full-screen surfaces with content-type game
  },

  misc = {
    -- 2: VRR on full-screen windows only (see above).
    vrr = 2,
    disable_hyprland_logo = true,
    disable_splash_rendering = true,
    disable_scale_notification = true,
    focus_on_activate = true,
    animate_manual_resizes = false,
    animate_mouse_windowdragging = false,
    allow_session_lock_restore = true,
    -- ADR-0041 "A compositor crash ends the session" (audit G1): the session runs Hyprland without start-hyprland, so no red
    -- "started without start-hyprland" notification at login.
    disable_watchdog_warning = true,
    -- ADR-0040 IQ-T5 A (the owner's « Le retarder »): the red "lock screen died" screen waits past a normal shell restart
    -- (the shell is back with its lock in about 1 to 2 s); the session stays locked by the compositor meanwhile and the screen
    -- is black; a shell that does not come back still shows the red screen after the delay. VERIFY on 0.56.2 in the nested
    -- pass: only black is drawn during the delay (tests/security/reload_locked.sh).
    lockdead_screen_delay = 5000,
    session_lock_xray = false,
    -- The shell switches the displays off on an idle lock screen (D-4, shell/security/idle/Idle.qml); the compositor
    -- itself wakes them on any key or pointer motion, so a shell that is restarting can never leave the screen dark
    -- (same values as Omarchy's default/hypr/input.lua, which this session does not load).
    key_press_enables_dpms = true,
    mouse_move_enables_dpms = true,
    on_focus_under_fullscreen = 1,
    initial_workspace_tracking = 0,
    -- The ground behind every surface (ADR-0040 ID-2): the default artwork's (the dark Grassfield evening, session.ground);
    -- the shell sets the shown wallpaper's at its start and on each change (shell/platform/Compositor.qml).
    background_color = "rgba(2f6d5fff)",
    -- ADR-0035 D-3: an app is "not responding" after three missed pings, about 4.5 s (Omarchy's own value); the shell then
    -- marks it in Force Quit and its Dock menu (packaging/session-bin/hyprland-dialog).
    anr_missed_pings = 3,
  },

  cursor = {
    hide_on_key_press = false,
    -- The shell focuses windows explicitly (desktop keyboard handoff); never warp the pointer to them.
    no_warps = true,
  },

  -- Hyprland's own update and donation windows stay off in this session (ADR-0035 D-1). Set here, after the Omarchy
  -- include, so they stay off when that include fails or Omarchy's envs.lua drops its line. The welcome tour only runs for a
  -- config marked `autogenerated = true`, which no Grassfield file is (tests/shell/hyprland_screens.sh).
  -- enforce_permissions is left at Hyprland's default (off), so an opt-in to Hyprland's permission prompts (the user's
  -- input.lua, a future Omarchy) still wins. While it is off, apps that go through the screen-cast portal ask there, but a
  -- native Wayland client can capture the screen through wlr-screencopy or hyprland-toplevel-export without any prompt, as
  -- in the Omarchy session.
  ecosystem = {
    no_update_news = true,
    no_donation_nag = true,
  },
})

-- The ground of the owner's wallpaper (ADR-0040 ID-2, P-1, amended): before the shell has drawn, the screen shows the ground the
-- shell last gave the compositor (wallpaper.json `ground`, written when Hyprland accepted it: the mean colour of the picture,
-- the colour itself, the artwork's), not the default artwork's green. No file, no `ground` or anything but a plain file: the
-- static ground above stays. Read through `head` behind `test -f` and `timeout` (a FIFO or a symlink never blocks the
-- configuration, a directory is no file); Lua has no stat.
do
  local home = os.getenv("GRASSFIELD_STATE_HOME")
  if not home or home == "" then
    local xdg = os.getenv("XDG_STATE_HOME")
    local base = (xdg and xdg ~= "") and xdg or ((os.getenv("HOME") or "") .. "/.local/state")
    home = base .. "/grassfield"
  end
  local path = home .. "/wallpaper.json"
  -- From the second parse of a login on, the compositor plugin reads it in-process (a regular file only, never blocking,
  -- bounded: grassfield.probe, CIO-10); the first parse forks the guarded `head` below.
  local text, unavailable = nil, true
  if not path:find("%c") and path:sub(1, 1) == "/" then
    local probe_ok, probe = pcall(require, "grassfield.probe")
    if probe_ok then text, unavailable = probe.read_file(path, 65536) end
  end
  if unavailable and type(io.popen) == "function" and not path:find("%c") then
    local q = "'" .. path:gsub("'", "'\\''") .. "'"
    local cmd = "[ -f " .. q .. " ] && [ ! -L " .. q .. " ] && timeout 2 head -c 65536 -- " .. q .. " 2>/dev/null"
    local ok, p = pcall(io.popen, cmd, "r")
    if ok and p then
      text = p:read("a") or ""
      p:close()
    end
  end
  local ground = type(text) == "string" and text:match('"ground"%s*:%s*"#(%x%x%x%x%x%x)"')
  if ground then
    hl.config({ misc = { background_color = "rgba(" .. ground:lower() .. "ff)" } })
  end
end

-- Motion curves (tokens "motion.curve.*").
hl.curve("gfStandard", { type = "bezier", points = { { 0.2, 0.0 }, { 0.0, 1.0 } } })
hl.curve("gfDecelerate", { type = "bezier", points = { { 0.32, 0.72 }, { 0.0, 1.0 } } })
hl.curve("gfAccelerate", { type = "bezier", points = { { 0.4, 0.0 }, { 1.0, 1.0 } } })
hl.curve("gfLinear", { type = "bezier", points = { { 0, 0 }, { 1, 1 } } })
-- The sprout's curve (token motion.curveSprout; cahier des charges R-7.2, docs/design-system.md section 8): it rises, passes
-- its end by a fifth of the travel and settles with no speed left. A bezier, not one of Hyprland 0.56's springs: a spring
-- runs for as long as its physics says (the leaf's speed does not bound it) and the token spring (260 / 0.82) passes its end
-- by 1.1 % of the travel, which no one sees on a window growing by 15 %.
hl.curve("gfSprout", { type = "bezier", points = { { 0.5, 1.86 }, { 0.7, 1.0 } } })

-- Speeds are in Hyprland units (1 = 100 ms), every one on the motion scale of docs/design-system.md section 8 (fast 1.2, normal
-- 2.2, slow 3.5; the UI audit of 2026-12-09, T5: 2, 3 and 4 were off it). What is not named below moves in motion.normal on
-- the standard curve; the border's colour (the horizon line of the key window) changes in motion.fast.
hl.animation({ leaf = "global", enabled = true, speed = 2.2, bezier = "gfStandard" })
hl.animation({ leaf = "border", enabled = true, speed = 1.2, bezier = "gfStandard" })
-- Opening (owner decision Q-54): a window sprouts only from a visible source; with none, it fades in. Hyprland's styles start
-- from the window itself (0.56.2: popin, slide, gnomed), so no new window has a source here: it keeps its size (popin 100%) and
-- fades in with fadeIn (motion.normal on the decelerate curve). The sprout from its Dock tile (R-7.2, gfSprout above) is the
-- plugin's, still to be written (docs/specs/compositor.md "Sprout from the Dock tile"). Closing is short: the window draws back
-- to 96 % and fades on the exit curve in motion.fast (120 ms). Reduce Motion replaces both with a fade of at most
-- motion.reducedMax (shell/platform/Minimized.js motionLeaves, tests/unit/tst_sprout.qml).
hl.animation({ leaf = "windowsIn", enabled = true, speed = 2.2, bezier = "gfDecelerate", style = "popin 100%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.2, bezier = "gfAccelerate", style = "popin 96%" })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 2.2, bezier = "gfStandard" })
hl.animation({ leaf = "zoomFactor", enabled = true, speed = 2.2, bezier = "gfStandard" })
hl.animation({ leaf = "fadeIn", enabled = true, speed = 2.2, bezier = "gfDecelerate" })
hl.animation({ leaf = "fadeOut", enabled = true, speed = 1.2, bezier = "gfAccelerate" })
-- The shell's layers (cahier des charges R-7.7, docs/design-system.md section 8; the UI audit of 2026-12-09, T5): they appear at
-- once, since each surface runs its own entrance (menus are instant, panels come in from their edge, the alerts and banners
-- move by themselves), and the compositor's fade-in made menus fade and doubled every panel's entrance. They leave by a fade
-- of motion.fast (120 ms) on the exit curve; the surfaces that run their own exit have no compositor fade at all: the overlay,
-- whose menus fade out in the shell over motion.fast ("Menus: instant; 120 ms fade out" of section 8), and the panels (the Feed,
-- Search, Apps; windows.lua, gf-overlay-no-anim and gf-panels-no-anim). The fade's alpha is the fadeLayers leaves,
-- which otherwise follow "global" (motion.normal). Reduce Motion: the same, the fade-out at most motion.reducedMax (Minimized.js).
hl.animation({ leaf = "layersIn", enabled = false, speed = 1, bezier = "gfStandard", style = "fade" })
hl.animation({ leaf = "fadeLayersIn", enabled = false, speed = 1, bezier = "gfStandard" })
hl.animation({ leaf = "layersOut", enabled = true, speed = 1.2, bezier = "gfAccelerate", style = "fade" })
hl.animation({ leaf = "fadeLayersOut", enabled = true, speed = 1.2, bezier = "gfAccelerate" })
-- Desktops slide horizontally in motion.slow on the standard curve (docs/design-system.md section 8, "Switch desktop": it was
-- 400 ms on the decelerating curve); the scratchpad desktop fades in motion.normal.
hl.animation({ leaf = "workspaces", enabled = true, speed = 3.5, bezier = "gfStandard", style = "slide" })
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 2.2, bezier = "gfStandard", style = "fade" })
