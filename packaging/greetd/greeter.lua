-- Grassfield's login screen: the Hyprland configuration greetd's greeter runs (ADR-0071; packaging/greetd/greeter). It runs
-- the Quickshell greeter and nothing else, and exits once the greeter has handed greetd the session or has died, so that
-- greetd starts the session, or ends and is started again (grassfield-greetd-start then decides which login screen).
-- Nothing here reads a user's files: the greeter user has no home.

-- A bind first (R12 review, round 2): Hyprland adds its emergency binds (a terminal on SUPER+Q, hyprland-run on SUPER+R)
-- when a config error left no bind registered; with this one registered, an error further down cannot give a shell at the
-- login screen. The key is one no keyboard sends in practice and runs only `true`. A file that fails before this line (a
-- syntax error, a renamed hl.bind) is refused before Hyprland starts: grassfield-greetd-start runs --verify-config first.
hl.bind("SUPER + CTRL + ALT + SHIFT + F24", hl.dsp.exec_cmd("true"))

-- The greeter first, before any setting: whatever a setting below does on this Hyprland, the login screen still starts.
hl.on("hyprland.start", function()
  hl.exec_cmd("quickshell --path /usr/share/grassfield/greeter/ui/shell.qml; hyprctl dispatch 'hl.dsp.exit()'")
end)

-- Each block on its own and protected: Hyprland 0.56.2 records an unknown key and goes on (verified with --verify-config,
-- tests/shell/greetd_start.sh); a Hyprland that raises instead loses that block only, never the greeter above.
local function set(block)
  local ok, err = pcall(hl.config, block)
  if not ok then
    print("grassfield-greeter: a setting was refused: " .. tostring(err))
  end
end

-- The layouts of /etc/vconsole.conf (the greeter exports them), the first one active; no layout shortcut options: the login
-- screen's keyboard button switches (hyprctl switchxkblayout), the UI shows which one types.
set({
  input = {
    kb_layout = os.getenv("GRASSFIELD_GREETER_XKBLAYOUT") or "us",
    kb_variant = os.getenv("GRASSFIELD_GREETER_XKBVARIANT") or "",
    kb_options = "",
  },
})

set({
  misc = {
    disable_hyprland_logo = true,
    disable_splash_rendering = true,
    -- The ground before the greeter has drawn: the default artwork's (session.ground, as config/hypr/grassfield/looknfeel.lua).
    background_color = "rgba(2f6d5fff)",
    force_default_wallpaper = 0,
    -- Run as Hyprland itself, without start-hyprland, on purpose (packaging/greetd/greeter).
    disable_watchdog_warning = true,
  },
})

-- The greeter's own motion follows its tokens; the compositor adds none.
set({ animations = { enabled = false } })

set({ cursor = { inactive_timeout = 3, hide_on_key_press = true } })

-- Hyprland's update and donation windows would open over the login screen.
set({ ecosystem = { no_update_news = true, no_donation_nag = true } })
