-- Real-session autostart (ADR-0001). The nested dev session does not use this file.

hl.on("hyprland.start", function()
  -- Hand the session environment to systemd and D-Bus activation (uwsm finalizes the compositor unit).
  local vars = "WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_DESKTOP HYPRLAND_INSTANCE_SIGNATURE GRASSFIELD_SESSION GRASSFIELD_APPS_QT_QPA_PLATFORMTHEME"
  -- Pointer theme (cursor.lua, ADR-0014): uwsm finalize exports only the variables it is given, so the shell and
  -- D-Bus activated apps (systemd user units do not inherit Hyprland's environment) need these named.
  vars = vars .. " XCURSOR_THEME XCURSOR_SIZE HYPRCURSOR_THEME HYPRCURSOR_SIZE"
  local import_env = "if command -v uwsm >/dev/null; then uwsm finalize " .. vars .. "; else dbus-update-activation-environment --systemd " .. vars .. "; fi"

  -- Then everything the person sees at once: one import, one `systemctl start --no-block` for its units. They used to start one after
  -- the other, each `systemctl` waiting for the one before, and the shell, which draws the menu bar and the Dock, came last but one:
  -- the person looked at an empty screen meanwhile (usage audit of 24 December, A11-04; the times are in docs/testing/gates.md, P5).
  -- systemd keeps the few orders that matter, written in the units (After=). Every unit has
  -- ConditionEnvironment=GRASSFIELD_SESSION=1 (packaging/uwsm/env-grassfield gives it to the user manager before the compositor), and
  -- one that is missing or fails keeps no other from starting: the shell comes up in any case (the bar then shows T0).
  --
  -- - The shell (menu bar, Dock, desktop) and the security process beside it (ADR-0041 step 1, S2: the lock, idle, the sleep inhibitor,
  --   the polkit agent). The shell reads the session as locked until the security process has published its first state. Both are
  --   systemd user services, so they restart on a crash (gate R1).
  -- - The menu bridge (ADR-0008), which the shell's unit comes after: it is in standby (no com.canonical.AppMenu.Registrar) until the
  --   shell reports the plugin's appmenu feature, so apps started without the plugin keep their in-window menus.
  -- - The password-prompt bridge (ADR-0035 D-9): it owns gcr's system prompter name only once the shell has connected to its socket,
  --   and until then (or without a shell) the stock prompter answers as before.
  -- - The Secret Service handover (ADR-0035 D-12), before all of them when a ksecretd left over from an earlier session still runs:
  --   `systemctl --user start` then returns once it has let go of org.freedesktop.secrets (at most 10 s), so no app the person opens
  --   from the Dock can reach KWallet there. Without one there is nothing to wait for, and it does its work beside the others.
  -- - The Settings portal backend (ADR-0035 D-8): an app that reads the portal before it is up starts it by D-Bus activation.
  local units = "grassfield-shell.service grassfield-security.service grassfield-menu-bridge.service grassfield-prompter.service"
    .. " grassfield-secrets-handover.service grassfield-portal-settings.service"
  -- What nobody looks at as they log in comes a few seconds later, so that it takes no processor time from the menu bar and the Dock:
  -- - session services that Omarchy's own session provides through its shell or its autostart (02 §5.3): crash and low-battery
  --   notifications, the pending-migrations notice, removable media (udiskie; a stick already there is mounted then). Each skips itself
  --   where it does not apply (no battery);
  -- - grassfield-server-documents.service (ADR-0093): the documents of servers an earlier session could not send back; not started without;
  -- - grassfield-pacman-watch.path (ADR-0041 step 2b, U31): watches pacman's local database and asks the shell for a check once a
  --   transaction's burst settled: a package installed from a terminal is seen without waiting for the next scheduled check;
  -- - grassfield-shell-watchdog.timer (ADR-0041 step 6a, SQ-5 A): starts one long-lived probe that reads the beats the shell and the
  --   security process write, and restarts either one that stopped beating (ADR-0041, amendment of 2026-11-30);
  -- - grassfield-login-language (its .path, and the service once at each login): tells AccountsService the language this person chose,
  --   which the login screen reads: it runs before anyone has logged in, as another user.
  local later = "grassfield-crash-watch.service grassfield-battery-watch.service grassfield-migrate-notify.service grassfield-automount.service grassfield-server-documents.service"
    .. " grassfield-pacman-watch.path grassfield-shell-watchdog.timer grassfield-login-language.path grassfield-login-language.service"
  hl.exec_cmd("{ " .. import_env .. "; }; if pgrep -u \"$(id -u)\" -x ksecretd >/dev/null; then systemctl --user start grassfield-secrets-handover.service; fi; "
    .. "systemctl --user start --no-block " .. units .. "; sleep 5; systemctl --user start --no-block " .. later)

  -- What Omarchy does at the first login of an account and "at the next login" after an update, which a person who only opens Grassfield
  -- never got (audit of 2026-12-25, A1-08, A11-37): the account's theme, folders and launchers, without the theme of which each terminal
  -- opened on an error line; then the commands an update left in ~/.local/state/omarchy/next-boot (they need the browser closed, so at
  -- once). In this order: the first may leave something for the second. The first check costs one file on every later login.
  hl.exec_cmd("[ -e \"$HOME/.local/state/omarchy/done/finalize-user\" ] || /usr/lib/grassfield/grassfield-terminal-theme account; command -v omarchy-provision-next-boot >/dev/null && omarchy-provision-next-boot")

  -- Default applications (decision F-19 of docs/specs/files.md, owner report 2026-11-07): Grassfield's own apps (Preview for
  -- pictures and PDF, Files for folders) become this session's defaults where the user's grassfield-mimeapps.list has no entry
  -- for the type yet. The XDG MIME applications specification reads that file before mimeapps.list only where
  -- XDG_CURRENT_DESKTOP names Grassfield (session.lua): the Omarchy session keeps its own defaults, and a choice the user makes
  -- here (Files' Get Info > Change All…) is never replaced. Grassfield Files does it and exits; no window.
  hl.exec_cmd("command -v grassfield-files >/dev/null && grassfield-files --seed-default-apps")

  -- The person's folders among the places of the file window Qt draws itself (LibreOffice's), once, where they have no list yet.
  hl.exec_cmd("/usr/lib/grassfield/grassfield-qt-places")

  -- What Omarchy's autostart does besides starting its shell: the power profile for the current power source, the
  -- post-boot hooks of ~/.config/omarchy/hooks, and the lid state (clamshell with an external display at start).
  hl.exec_cmd("command -v omarchy-powerprofiles-init >/dev/null && omarchy-powerprofiles-init")
  hl.exec_cmd("sleep 2; command -v omarchy-hook >/dev/null && omarchy-hook post-boot")
  hl.exec_cmd("/usr/lib/grassfield/grassfield-lid reconcile")
end)
