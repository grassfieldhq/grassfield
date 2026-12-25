-- Grassfield Desktop session (ADR-0001). Installed to /usr/share/grassfield/hypr/session.lua and started by
-- /usr/share/wayland-sessions/grassfield.desktop through uwsm. The Omarchy session stays untouched.

-- The modules come from this file's own directory, never from the environment: a stray GRASSFIELD_CONFIG_DIR (a developer
-- setting leaked into the session) would have loaded another bindings.lua and system.lua, or none, and with them the lock
-- key and the lid lock (follow-up of the re-review of bf9e280). --verify-config runs on a copy pass that copy's path.
local self_path = debug and debug.getinfo and debug.getinfo(1, "S").source or ""
local config_dir = self_path:match("^@(.+)/[^/]+$") or "/usr/share/grassfield/hypr"
package.path = config_dir .. "/?.lua;" .. package.path

-- ADR-0001 amendment 2026-10-29: Hyprland's file watcher is off in the real session. A package upgrade unlinks and
-- recreates the installed files; the watcher reloaded in that window and failed ("cannot open ...session.lua", an error
-- the files coming back do not clear, or Grassfield's bindings and plugin dropped for a missing module). The installed
-- files are read again only at the next login or at an explicit reload (the shell's, grassfield-lid's, Omarchy's tools'
-- and Omarchy's own pacman hook after an omarchy-settings transaction). Set first: a reload resets every option before
-- it runs this file, so a parse that stops at a missing module still leaves the watcher off. dev.lua keeps the watcher.
hl.config({ misc = { disable_autoreload = true } })

-- A parse starts with none of Grassfield's modules loaded, so each one runs again on a reload (should Hyprland keep
-- package.loaded) and a module loaded before core.lua stays loaded for the rest of this parse: bindings.lua reads the
-- Trackpad gestures from grassfield.input, which omarchy.lua loads.
for module in pairs(package.loaded) do
  if module == "grassfield" or module:sub(1, 11) == "grassfield." then
    package.loaded[module] = nil
  end
end

-- Hardware/env from Omarchy (read-only). Grassfield defaults apply if it fails.
local omarchy = require("grassfield.omarchy")
if not omarchy.ok then
  print("grassfield: Omarchy include skipped: " .. tostring(omarchy.reason))
end
-- GF-066: the pointer defaults normally went in before the user's input.lua (omarchy.lua); without that include they apply here.
-- Optional, like every module before core.lua: a failure is logged and costs the pointer defaults and the Settings
-- choices, never the bindings, the lock key or the lid handling below.
if not omarchy.input_applied then
  local input_ok, input_err = pcall(require, "grassfield.input")
  if not input_ok then
    print("grassfield: input: " .. tostring(input_err))
  end
end
-- Caps Lock and Super as Settings > Keyboard has them: added to the options of the person's own input.lua, read by now. The module as
-- it was loaded, never loaded again: that would put its defaults over that file.
local input = package.loaded["grassfield.input"]
if type(input) == "table" then
  local modifiers_ok, modifiers_err = pcall(input.apply_modifiers)
  if not modifiers_ok then
    print("grassfield: modifier keys: " .. tostring(modifiers_err))
  end
end
if not omarchy.ok or not omarchy.monitors then
  hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })
end
-- ADR-0031: the displays set in Settings > Displays, after the user's monitors.lua (a display Settings never touched keeps
-- the user's rule). A failure costs only these rules.
local displays_ok, displays_err = pcall(require, "grassfield.displays")
if not displays_ok then
  print("grassfield: displays: " .. tostring(displays_err))
end
-- The session's language for the few notices this file posts (the shell's own strings are translated by Qt; Lua has
-- none): French when LC_ALL, LC_MESSAGES or LANG start with "fr", English otherwise.
local function french()
  local lang = os.getenv("LC_ALL") or os.getenv("LC_MESSAGES") or os.getenv("LANG") or ""
  if lang == "" then lang = os.getenv("LANG") or "" end
  return lang:sub(1, 2) == "fr"
end
-- Posted once the shell's notification server holds org.freedesktop.Notifications (SS-05, docs/specs/security.md): the wait
-- asks with busctl --auto-start=no, which never starts a daemon by D-Bus activation (Omarchy's mako would then hold the name
-- the shell needs), for at most 30 s after the first 8; with no server by then the notice is dropped (the journal keeps it).
local function notice(urgency, en, fr)
  local text = (french() and fr or en):gsub("'", "’")
  hl.on("hyprland.start", function()
    hl.exec_cmd("sleep 8; for i in $(seq 60); do busctl --user --auto-start=no call org.freedesktop.Notifications"
      .. " /org/freedesktop/Notifications org.freedesktop.Notifications GetServerInformation >/dev/null 2>&1"
      .. " && exec notify-send -a Grassfield -u " .. urgency .. " Grassfield '" .. text .. "'; sleep 0.5; done")
  end)
end
-- ADR-0001: a failed include is announced once, in plain words (the details go to the journal, lines starting with
-- "grassfield: Omarchy include"; a command line is not something to show on screen).
if not omarchy.ok or #omarchy.problems > 0 then
  notice("critical", "Some of your Omarchy settings (keyboard, displays, environment) could not be loaded. Grassfield uses its defaults for them.",
    "Certains de vos réglages Omarchy (clavier, écrans, environnement) n’ont pas pu être chargés. Grassfield utilise ses réglages par défaut.")
end

-- Owner decision Q-39: the person's own Hyprland additions for this session go in ~/.config/grassfield/hypr/user.lua,
-- loaded last so they win; a failure there costs only that file. The Omarchy files in ~/.config/hypr other than monitors.lua
-- and input.lua (bindings, autostart, look and feel) are not read here: Grassfield has its own; the person is told once.
local home = os.getenv("HOME") or ""
local user_lua = home .. "/.config/grassfield/hypr/user.lua"
local uf = io.open(user_lua, "r")
if uf then
  uf:close()
  local user_ok, user_err = pcall(dofile, user_lua)
  if not user_ok then
    print("grassfield: user.lua: " .. tostring(user_err))
    notice("normal", "Your additions in ~/.config/grassfield/hypr/user.lua could not be loaded. The rest of the session is unaffected.",
      "Vos ajouts dans ~/.config/grassfield/hypr/user.lua n’ont pas pu être chargés. Le reste de la session n’est pas touché.")
  end
end
local state_dir = (os.getenv("XDG_STATE_HOME") or (home .. "/.local/state")) .. "/grassfield"
local told = state_dir .. "/hypr-user-notice"
local tf = io.open(told, "r")
if tf then
  tf:close()
elseif (function()
      for _, name in ipairs({ "bindings.lua", "autostart.lua", "looknfeel.lua" }) do
        local h = io.open(home .. "/.config/hypr/" .. name, "r")
        if h then
          h:close()
          return true
        end
      end
      return false
    end)() then
  -- Quoted for the shell: a ' in the path ends the quote, an escaped one, and opens it again.
  os.execute("mkdir -p -- '" .. state_dir:gsub("'", "'\\''") .. "'")
  local mark = io.open(told, "w")
  if mark then
    mark:write("1\n")
    mark:close()
    notice("normal", "Grassfield has its own shortcuts, start-up apps and look. Your Hyprland changes in ~/.config/hypr (other than displays and input) apply in the Omarchy session only; put additions for Grassfield in ~/.config/grassfield/hypr/user.lua.",
      "Grassfield a ses propres raccourcis, apps au démarrage et apparence. Vos changements Hyprland dans ~/.config/hypr (hors écrans et saisie) ne s’appliquent que dans la session Omarchy ; mettez vos ajouts pour Grassfield dans ~/.config/grassfield/hypr/user.lua.")
  end
end
-- GF-032: the Omarchy shell must never start inside this session (updates, theme and font changes try to start it).
-- The stand-ins' directory is fixed: a stray GRASSFIELD_SHIM_DIR would have let Omarchy's sleep-lock call Omarchy's own
-- omarchy-shell instead of the stand-in that asks grassfield-shell to lock (the sleep-lock fallback, D-12).
-- ADR-0035 D-3: Hyprland's "not responding" dialog goes through Grassfield's stand-in (session-bin/hyprland-dialog).
omarchy.guard_path("/usr/lib/grassfield/omarchy-shims", "/usr/lib/grassfield/session-bin")

hl.env("XDG_SESSION_DESKTOP", "Grassfield")
-- Omarchy's envs.lua (above) sets XDG_CURRENT_DESKTOP=Hyprland; uwsm finalize exports the compositor's value. Grassfield first,
-- Hyprland kept: the colon list is read item by item (the portals' UseIn=Hyprland, xdg-desktop-portal's
-- <item>-portals.conf, OnlyShowIn/NotShowIn, Qt, GTK and Chromium take the first item they know), and the frontend then reads
-- the user's grassfield-portals.conf (a link made by grassfield-portal-config) before Omarchy 4.5.0's hyprland-portals.conf,
-- which Grassfield never touches. Only here: the Omarchy session keeps "Hyprland", and the nested dev session its own value.
hl.env("XDG_CURRENT_DESKTOP", "Grassfield:Hyprland")
hl.env("GRASSFIELD_SESSION", "1")

-- ADR-0054 (amends Q3 of ADR-0035): Qt apps get Grassfield's Open and Save panels and keep the GTK look. Omarchy's envs.lua
-- (above) set QT_QPA_PLATFORMTHEME=gtk3; here the "xdgdesktopportal" theme replaces it when the "grassfield" platform-theme
-- plugin is installed for the Qt that runs, and gtk3 stays otherwise (the reason goes to the journal). LibreOffice's Qt 6 plugin
-- (SAL_USE_VCLPLUGIN) is set by packaging/uwsm/env-grassfield, which every launch path of the session sees (the Dock, Launchpad and
-- Open With start apps from the systemd user manager's environment, not the compositor's).
do
  local ok, qttheme = pcall(require, "grassfield.qttheme")
  if ok then
    local chosen, theme, why = pcall(qttheme.choose)
    -- The shell and the security process pin gtk3 in their units (they must not wait on the portal at start), and every app the
    -- shell starts inherits the shell's environment: the session's choice travels in GRASSFIELD_APPS_QT_QPA_PLATFORMTHEME (named in
    -- autostart.lua's finalize list) and the shell gives it back to the apps it starts (shell/services/Apps.qml launchEnvironment).
    -- Always defined, empty when gtk3 is kept, so that `uwsm finalize` overwrites a value an unclean session end left in the user
    -- manager (an old "xdgdesktopportal" would load a plugin built for another Qt).
    local apps_theme = ""
    if chosen and theme == "xdgdesktopportal" then
      hl.env("QT_QPA_PLATFORMTHEME", theme)
      apps_theme = theme
    elseif chosen then
      print("grassfield: Qt platform theme: gtk3 kept: " .. tostring(why))
    else
      print("grassfield: Qt platform theme: gtk3 kept: " .. tostring(theme))
    end
    hl.env("GRASSFIELD_APPS_QT_QPA_PLATFORMTHEME", apps_theme)
  else
    print("grassfield: Qt platform theme: gtk3 kept: module failed: " .. tostring(qttheme))
    hl.env("GRASSFIELD_APPS_QT_QPA_PLATFORMTHEME", "")
  end
end

require("grassfield.core")
require("grassfield.autostart")
require("grassfield.system")
-- The person's own chords (Settings > Keyboard), once every shortcut is bound. A failure costs only them: the defaults stay.
local chords_ok, chords_err = pcall(function() require("grassfield.shortcuts").apply() end)
if not chords_ok then
  print("grassfield: shortcuts: " .. tostring(chords_err))
end

-- Hyprland would write cursor-theme/cursor-size into the owner's dconf (org.gnome.desktop.interface), a database shared
-- with the Omarchy session. Never touch it from this session; the theme reaches clients through XCURSOR_* (cursor.lua).
-- GTK applications read the pointer from the session's own read-only dconf database, where cursor-theme and cursor-size are
-- locked to the packaged theme at the default size (packaging/dconf/grassfield.d/40-cursor.conf), and the live pointer
-- (pointer.size, custom colours, the still twin under Reduce Motion) from the Settings portal (apps/portal-settings), which
-- GTK 3, GTK 4, libadwaita and Flatpak applications ask first (UI audit 2026-12-10, sections 10.3 and 10.5).
hl.config({ cursor = { sync_gsettings_theme = false } })

-- Optional compositor extension (ADR-0009, "Amendment 2026-10-23"). Loaded at parse time (Hyprland applies the plugin
-- list right after parsing). grassfield.compositor picks the build made for the Hyprland that runs: the packaged one, else
-- the one the user built (grassfield-compositor-rebuild, vouched for by its --vetted check). With none, nothing is loaded:
-- the shell runs in degraded mode (§5.6, gate C2) and tells the user, translated, with the Hyprland version and the
-- recovery (it builds the extension itself when the user turned on Settings windows.rebuildExtension). A config reload in
-- the same Hyprland keeps the build its first parse loaded.
local plugin, why = nil, "no choice"
local chose, compositor = pcall(require, "grassfield.compositor")
if chose then
  local ok, path, reason = pcall(compositor.choose)
  if ok then
    plugin, why = path, reason
  else
    why = "choice failed: " .. tostring(path)
  end
else
  why = "module failed: " .. tostring(compositor)
end
if why:find("failed", 1, true) then
  -- A loader defect must not cost the extension: the packaged build checks Hyprland's hash itself and refuses another
  -- build with a notice.
  print("grassfield: compositor extension: " .. why)
  plugin = "/usr/lib/grassfield/grassfield-compositor.so"
end
local f = plugin and io.open(plugin, "r")
if f then
  f:close()
  local ok, err = pcall(hl.plugin.load, plugin)
  -- The runtime note is this instance's: never written by Hyprland --verify-config (`just check`), which inherits the
  -- signature of the instance it was started from.
  local verifying = chose and select(2, pcall(compositor.verifying)) == true
  if ok and chose and why ~= "kept" and not verifying then
    pcall(compositor.remember, plugin)
  elseif not ok then
    print("grassfield: compositor extension not loaded: " .. tostring(err))
  end
elseif why == "no-match" then
  print("grassfield: no compositor extension built for this Hyprland: degraded mode (grassfield-compositor-rebuild --check)")
elseif why == "updated" then
  print("grassfield: Hyprland was updated under this session: the compositor extension is reconsidered at the next login")
end
