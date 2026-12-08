-- Grassfield's login screen: the Hyprland configuration greetd's greeter runs (ADR-0071; packaging/greetd/greeter). It runs
-- the Quickshell greeter and nothing else, and exits once the greeter has handed greetd the session or has died, so that
-- greetd starts the session, or ends and is started again (grassfield-greetd-start then decides which login screen).
-- Nothing here reads a user's files: the greeter user has no home.

hl.config({
  -- The layouts of /etc/vconsole.conf (the greeter exports them), the first one active; no layout shortcut options: the
  -- login screen's keyboard button switches (hyprctl switchxkblayout), the UI shows which one types.
  input = {
    kb_layout = os.getenv("GRASSFIELD_GREETER_XKBLAYOUT") or "us",
    kb_variant = os.getenv("GRASSFIELD_GREETER_XKBVARIANT") or "",
    kb_options = "",
  },

  misc = {
    disable_hyprland_logo = true,
    disable_splash_rendering = true,
    -- The ground before the greeter has drawn: the default artwork's (session.ground, as config/hypr/grassfield/looknfeel.lua).
    background_color = "rgba(2f6d5fff)",
    force_default_wallpaper = 0,
    -- Run as Hyprland itself, without start-hyprland, on purpose (packaging/greetd/greeter).
    disable_watchdog_warning = true,
  },

  -- The greeter's own motion follows its tokens; the compositor adds none.
  animations = {
    enabled = false,
  },

  cursor = {
    inactive_timeout = 3,
    hide_on_key_press = true,
  },

  -- Hyprland's update and donation windows would open over the login screen.
  ecosystem = {
    no_update_news = true,
    no_donation_nag = true,
  },
})

hl.on("hyprland.start", function()
  hl.exec_cmd("quickshell --path /usr/share/grassfield/greeter/ui/shell.qml; hyprctl dispatch 'hl.dsp.exit()'")
end)
