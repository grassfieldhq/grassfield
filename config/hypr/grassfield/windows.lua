-- Window behavior (ADR-0002): floating-first, centered, opaque application windows.

-- Every new window floats. Users can still tile a window explicitly.
hl.window_rule({ name = "gf-float-all", match = { class = ".*" }, float = true })

-- No blur behind an app's window: they are opaque, and Highland Mist belongs to the shell and to menus (looknfeel.lua). Hyprland keeps a
-- blur it can use again for tiled windows only. Here every window floats: each one with an alpha channel (GTK 4, Firefox, Electron, for
-- the corners and the shadow they draw) had what is behind it blurred again at every frame, over the change and 270 px round it with the
-- Balanced effects (805 px with Full): nearly the whole screen for a caret that blinks, in every app (report of 2026-12-28; Hyprland
-- 0.57.2 Renderer.cpp shouldUseNewBlurOptimizations). A person's own window_rule after this one gives a terminal its blur back.
hl.window_rule({ name = "gf-windows-no-blur", match = { class = ".*" }, no_blur = true })
-- But the portal's panels, known by their tag (gf-client-chrome-panel below): the print sheet is drawn in Mist over a clear window
-- (docs/specs/system-dialogs.md section 7).
hl.window_rule({ name = "gf-portal-blur", match = { xdg_tag = "^file-panel$" }, no_blur = false })
-- And a translucent memo, over what is behind it (ADR-0051 D-7): its tag then ends with "~" (apps/memos/qml/MemoLogic.js clearTag), and
-- the rule follows it. An opaque one shows nothing of a blur, and paid for it at every blink of its caret (VQ-062).
hl.window_rule({ name = "gf-memos-blur", match = { class = "^org\\.grassfield\\.Memos$", xdg_tag = "^memo:.*~$" }, no_blur = false })

-- Don't let apps maximize themselves into a tiled state; Zoom is a Grassfield action.
-- Only a client-chrome window (ADR-0015, apps/windowchrome.h; the gf-client-chrome matches below) is exempt: its own zoom
-- control sends the request, and it is the only one that window has. Hyprland toggles the maximized mode on any maximize
-- request, so one request per press zooms and unzooms. Every other window, tagged by its toolkit or not, keeps the
-- suppression. Two rules make the negation of those matches (any class but Grassfield's, the Chromium browsers of
-- gf-csd-chrome, the third-party list below and Firefox; or no xdg tag and not in those) without reading the tag itself: the
-- tag is a dynamic effect, the suppression a static one read at map. Firefox left the third-party list for the plugin's
-- reading of its negotiation (ADR-0015 amendment 2026-11-08), and Chromium and Google Chrome for gf-csd-chrome (amendment
-- 2026-12-09); both keep their exemption: their own zoom control sends the request when they draw their own frame.
-- tests/shell/client_chrome_rules.sh checks that both negations are built from those lists. The first also leaves out the windows
-- tagged `terminal` or `terminal-settings` (gf-client-chrome-terminal below), whose class may be any.
hl.window_rule({ name = "gf-no-maximize-event", match = { class = "negative:^(org\\.grassfield\\.(Files|Settings|Preview|Store|Activity|Memos|Screenshot|Terminal|Messages|Phone|Passwords)|chromium|google-chrome|google-chrome-beta|google-chrome-unstable|brave-browser|brave-browser-beta|brave-browser-nightly|microsoft-edge|microsoft-edge-beta|microsoft-edge-dev|vivaldi|vivaldi-stable|helium|md\\.obsidian\\.Obsidian|org\\.gnome\\.Evince|org\\.gnome\\.Nautilus|sanaga|com\\.anthropic\\.Claude|grassfield-notes|firefox|firefox_firefox|org\\.mozilla\\.firefox)$", xdg_tag = "negative:^terminal(-settings)?$" }, suppress_event = "maximize" })
hl.window_rule({ name = "gf-no-maximize-event-untagged", match = { class = "negative:^(chromium|google-chrome|google-chrome-beta|google-chrome-unstable|brave-browser|brave-browser-beta|brave-browser-nightly|microsoft-edge|microsoft-edge-beta|microsoft-edge-dev|vivaldi|vivaldi-stable|helium|md\\.obsidian\\.Obsidian|org\\.gnome\\.Evince|org\\.gnome\\.Nautilus|sanaga|com\\.anthropic\\.Claude|grassfield-notes|firefox|firefox_firefox|org\\.mozilla\\.firefox)$", xdg_tag = "negative:.+" }, suppress_event = "maximize" })

-- Client chrome (ADR-0015): Grassfield apps that draw their own lights and toolbar are tagged
-- `grassfield-client-chrome`; the compositor plugin draws no titlebar on them (plugin work item P1, docs/specs/compositor.md)
-- and Overview and Stages leave no band above them. The tag is set at map (the xdg tag comes with the first commit). The
-- class list is the apps that set a tag; KIO and widget dialogs set none and keep the plugin titlebar. The plugin and the
-- shell read the same tag name: keep it in step with shell/overview/ClientChrome.js. Never `decorate = false`: it also
-- drops Hyprland's border and shadow.
-- Grassfield Memos (ADR-0051) draws a memo's strip instead of lights; its tag is the memo's (`memo:<id>...`, any tag matches).
hl.window_rule({ name = "gf-client-chrome", match = { class = "^org\\.grassfield\\.(Files|Settings|Preview|Store|Activity|Memos|Screenshot|Terminal|Messages|Phone|Passwords)$", xdg_tag = ".+" }, tag = "+grassfield-client-chrome" })

-- Grassfield Terminal (ADR-0102): whoever starts a command in a terminal may name the window's application id
-- (xdg-terminal-exec --app-id: Omarchy's menus and tools do), so the xdg tag alone says that the window draws its own chrome,
-- as the panels' below. The worst a claim gets is a window without the plugin's titlebar.
hl.window_rule({ name = "gf-client-chrome-terminal", match = { xdg_tag = "^terminal(-settings)?$" }, tag = "+grassfield-client-chrome" })

-- Third-party apps that draw their own window controls (GF-056; ADR-0015 amendment 2026-10-25). A window has one
-- set of controls, close, minimize, zoom, top-left; an app that draws its own title bar gets no second bar from the
-- system. Since the 1.0.0-rc6 report (two title bars on Telegram and the ArtCraft suite) the compositor plugin reads what each
-- client negotiated (docs/specs/compositor.md P9) and gives the same tag, whatever the app id, only where the request proves a
-- bar of the app's own: a KDE server-decoration client request (GTK 3 header bars, Firefox's own frame) or a decoration
-- manager bound by a client holding no decoration object that draws a frame of its own, its window geometry
-- inside its surface (a GTK 4 or libadwaita header bar with its shadow; a Qt frameless window with margins: Telegram, which
-- therefore needs no entry here, and is better
-- without one: with its "Use system window frame" it asks for server-side decorations and draws no bar). A frameless window
-- that draws nothing keeps the plugin's titlebar (rc7 audit R7-REQ-01: every window has its controls). An xdg client_side
-- request proves nothing on its own (foot -o csd.preferred=client asks it and draws nothing under Hyprland), so Electron apps
-- stay this list's and Chromium-family browsers have their own mark (gf-csd-chrome below). Only apps whose
-- own close, minimize and zoom were seen to work in the nested session with the session's GTK button layout
-- (close,minimize,maximize: on the left, packaging/dconf/grassfield.d/20-window-buttons.conf;
-- tests/compositor/third_party_chrome.sh): Obsidian (its controls top right, in its own order), Evince (GTK3 header bar)
-- and Nautilus (GTK4/libadwaita); Chromium's browser window was on it until 2026-12-09. Firefox (`firefox`;
-- `firefox_firefox` for the Ubuntu Snap; `org.mozilla.firefox` for the Flatpak) joined on the owner's rc1-22 screenshot, 2026-11-04 (with the plugin's bar it showed a second set of controls, its own, in its tab strip) and left on the rc7 audit,
-- 2026-11-08: listed, its "Title Bar" option (Customize Toolbar) left a window with no controls at all, since Firefox then
-- draws none and the list withheld the plugin's. Firefox is GTK 3: its own frame asks KDE server-decoration for client mode
-- (GTK's client-side decorations, an empty title bar widget) and the plugin tags it; its Title Bar mode asks for server mode
-- and gets the plugin's titlebar (tests/compositor/frameless_chrome.sh F4, F5, with GTK 3 stand-ins; Firefox itself NOT
-- VERIFIED: not installed on the dev machine, the owner checks it on the second machine).
-- Google Chrome (`google-chrome`, the app id of its desktop file and the class Omarchy's own browser rule names,
-- /usr/share/omarchy/default/hypr/apps/browser.lua) joined on the owner's 1.0.0-rc6 report and follows Chromium to
-- gf-csd-chrome: it is Chromium's code, so its frame, controls and request are Chromium's, seen here; not run on the dev
-- machine (not installed): the owner checks it.
-- The traffic lights themselves come from the Grassfield GTK themes (ui/tools/gen-gtk-themes.py, window.* tokens), which
-- GTK 3 and plain GTK 4 apps and Chromium's GTK appearance read (measured nested at 1.25: tests/compositor/gtk_lights.sh;
-- a new Chromium profile is "Classic" and draws plain grey buttons: Chromium gives new profiles its GTK appearance only on
-- desktops it knows as GNOME-like, which this session's XDG_CURRENT_DESKTOP is not, and changing that would move other
-- programs too, Chromium's own keyring choice among them). Omarchy's machine policy BrowserThemeColor (color.json, written by
-- its theme switcher) replaces the GTK appearance's lights with its colour theme in every profile, GTK appearance chosen or not
-- (nested, Chromium 155, the policy directory replaced in a mount namespace: lights without color.json, none with it).
-- The session starts the browsers through a stand-in (packaging/session-bin/chromium: first in PATH in this session only; the
-- session's entry for Google Chrome, /usr/share/grassfield/xdg/applications, names it): a profile with no Preferences file is
-- created in the GTK appearance (an existing profile and its later choice are never touched), and the browser runs in a private
-- mount namespace where only color.json is masked (empty; the files stay). Nothing is installed in /etc: the Omarchy session keeps its
-- browsers as shipped (R7-OMA-01, tests/shell/browser_session.sh). Without bubblewrap or user namespaces the browser starts as
-- it is. Firefox draws them
-- from the GTK theme only with its native titlebar buttons; not verified here (not installed); libadwaita apps (Nautilus) ignore gtk-theme
-- (ADR-0015 amendment 2026-11-04). Their zoom needs the exemption below (untagged, Evince's zoom request was suppressed), and GTK4's
-- minimize button needs the plugin to offer minimize in xdg wm_capabilities (plugin work item P8; without the plugin
-- Hyprland offers no minimize and GTK4 greys it). Others join only once verified. Same tag as Grassfield's apps: no
-- plugin titlebar, no band in Overview and Stages, the app's own minimize and zoom work (exempt from the maximize
-- suppression above). An app that can be set to use the system title bar draws no controls then: it does not belong in this
-- list, whose tag would withhold the plugin's capsule; it goes in gf-csd-chrome below when its request tells the two modes
-- apart. The GTK apps and Chromium draw the buttons of the GTK button layout, which the Grassfield session pins
-- (ADR-0015 amendment 2026-12-09: a lock in its own dconf database, so Omarchy 4.6's ':' cannot empty them here).
-- Sanaga (`sanaga`, the session's browser, ADR-0055; GTK 4 and WebKitGTK) always draws its own close, minimize and zoom in its
-- toolbar. GTK 4 binds KDE's decoration manager but makes no decoration object for a window with a header bar (measured with GTK
-- 4.24.2), so the plugin knows such a window by the margin of its shadow alone (P9), which a window that opens maximized does not
-- show at first (P9d): listed here, as Nautilus is (owner report on 1.0.0-rc13, 2026-12-12: the plugin's bar above Sanaga's own
-- controls, two sets). Its own controls: the owner checks them. The other GTK 4 and libadwaita apps need no entry: P9 sees them.
-- Claude Desktop (`com.anthropic.Claude`, Electron, frameless) always draws its own close, minimize and zoom at the left of its
-- toolbar, with no frame margin, so the plugin cannot tell it from a frameless window that draws nothing (ADR-0015, accepted
-- trade-off "two bars on a frameless app without margins"): listed here (owner report 2026-12-18: the plugin's bar above
-- its own controls, two sets). Its own controls NOT VERIFIED on the dev machine: the owner checks them.
-- Grassfield Notes (`grassfield-notes`; winit draws no frame of its own, so P9 keeps the plugin's titlebar on it): in a Grassfield
-- session it draws the capsule in its unified bar, as Grassfield's apps do (audit of 2026-12-24, D8). It also asks for the tag
-- itself, for a session whose rules do not name it yet.
hl.window_rule({ name = "gf-client-chrome-third-party", match = { class = "^(md\\.obsidian\\.Obsidian|org\\.gnome\\.Evince|org\\.gnome\\.Nautilus|sanaga|com\\.anthropic\\.Claude|grassfield-notes)$" }, tag = "+grassfield-client-chrome" })

-- Chromium and Google Chrome (P9c, ADR-0015 amendment 2026-12-09): their xdg-decoration request tells their two title bar
-- modes apart (measured nested with Chromium 159): their own frame asks client_side (a window geometry inset for its shadow,
-- close, minimize and zoom drawn in the tab strip); "Use system title bar and borders", which Omarchy 4.6 sets in every
-- profile (omarchy-install-chromium-system-title-bar), asks server_side and draws no controls. The rule only marks them; the
-- plugin gives them `grassfield-client-chrome` while they ask client_side, and its capsule otherwise. Known limit: Chromium
-- sends no new request for a window already open when the option is switched (measured): that window keeps what it opened
-- with until it is reopened (no controls after a switch to the system title bar, two sets after a switch back); new windows
-- follow the option. An xdg client_side request alone proves nothing for other clients (foot -o csd.preferred=client draws nothing),
-- so the mark goes only to apps measured this way. Their --app web apps (class chrome-<site>-<profile>) are not matched: they
-- draw no frame and keep the plugin's titlebar. Without the plugin there is no capsule for any window, and none is tagged.
-- Brave, Edge, Vivaldi and Helium are Chromium's code with the same two modes; the plugin also knows any program of that engine by the file
-- beside it (core enginePakPath), Electron applications included, so this rule is what a session without that knowledge still has.
hl.window_rule({ name = "gf-csd-chrome", match = { class = "^(chromium|google-chrome|google-chrome-beta|google-chrome-unstable|brave-browser|brave-browser-beta|brave-browser-nightly|microsoft-edge|microsoft-edge-beta|microsoft-edge-dev|vivaldi|vivaldi-stable|helium)$" }, tag = "+grassfield-csd-chrome" })
-- Their secondary windows (measured nested, Chromium 159, both modes): a window.open popup, detached DevTools and the Task
-- Manager carry the class, ask server_side and draw no controls: the capsule, one set. Picture in picture sets no app id
-- (class ""), asks client_side in both modes and draws its own close and back-to-tab buttons over the video: with the
-- capsule as well it had two sets. Its title is localized (measured: "Picture in picture", fr "Mode PIP
-- (Picture-in-Picture)", de "Bild im Bild", es "Imagen en imagen"), so no rule matches it: the plugin treats a window
-- without an app id as marked when a window of the same Wayland client carries the mark (core csdChrome, P9c), which is
-- Chromium's own connection whatever the language. Firefox's PiP is not concerned: P9 decides for it (NOT VERIFIED: not
-- installed).

-- A window that is only its own drawing: no title bar, border, shadow or round corners (Chromium's bar "Stop sharing"; placement.lua tags it).
hl.window_rule({ name = "gf-bare", match = { tag = "grassfield-bare" }, decorate = false, rounding = 0 })

-- The Open and Save panels (grassfield-portal, ADR-0035 D-4) draw a sheet's frame and no lights; a panel takes the Wayland app
-- id of the application it belongs to (its Dock tile, its menu bar), so its xdg tag alone says it is one: no plugin
-- titlebar on it.
hl.window_rule({ name = "gf-client-chrome-panel", match = { xdg_tag = "^file-panel$" }, tag = "+grassfield-client-chrome" })

-- The permission alerts (grassfield-portal, ADR-0035 D-5) draw the alert shape, its own buttons and no lights: no plugin
-- titlebar.
hl.window_rule({ name = "gf-client-chrome-alert", match = { xdg_tag = "^access-alert$" }, tag = "+grassfield-client-chrome" })
-- They draw the one form of every alert (Grassfield.Ui's AlertFrame, docs/design-system.md section 12.10, the UI audit of
-- 2026-12-09, section 10.5) filling the window, and the window's corner is the alert's: rounding 20 at the session's
-- rounding_power 2.6 is a corner of 26 pt on screen (Hyprland's perceived radius, rounding x power / 2), radius.alert, within
-- what a rule can round (ADR-0035 5a-4). Hyprland's border and shadow then follow the alert's corner: a round alert of 26 in a
-- window cut at 17 left transparent crescents between the alert and the shadow, and the window's edge crossed them (UI audit
-- of 2026-12-12, O4). tests/unit/tst_accessalert.qml holds 20 to radius.alert.
hl.window_rule({ name = "gf-access-alert-frame", match = { xdg_tag = "^access-alert$" }, rounding = 20 })

-- Get Info and Customize Folder draw the titlebar-only style (role "info"). One radius for every window (cahier des charges
-- R-4.5.1, owner decision Q-11; ADR-0024 C-1 replaced ADR-0015 Q5's 26 / 12): 17, the global decoration.rounding
-- (looknfeel.lua).
hl.window_rule({ name = "gf-client-chrome-info-rounding", match = { class = "^org\\.grassfield\\.Files$", xdg_tag = "^info$" }, rounding = 17 })

-- The progress window of Files opens while the person goes on working: it takes no keyboard (docs/specs/files.md, "The progress window"; its
-- place: placement.lua). A question of a copy is asked in the browser window, or asks for the keyboard itself.
hl.window_rule({ name = "gf-files-progress", match = { class = "^org\\.grassfield\\.Files$", xdg_tag = "^progress$" }, no_initial_focus = true, rounding = 17 })

-- Corner radius (cahier des charges R-4.5.1, owner decision Q-11: one radius for every window): Grassfield's windows take
-- 17 from decoration.rounding (looknfeel.lua: 16.7 pt circle-equivalent on screen); every other window, matched by a
-- negated class regex (also a window without a class), gets the same 17 from this rule. Rule regexes match the whole
-- class: the pattern must cover all of it (a bare prefix never matches, so its negation would match every window).
hl.window_rule({ name = "gf-third-party-rounding", match = { class = "negative:^org\\.grassfield\\..*$" }, rounding = 17 })

-- Grassfield Memos: a memo window has square corners (its paper and strip are rectangles, and the resize grip sits in the
-- bottom-right corner, which a rounded window cuts; ADR-0051). Only the corner radius is taken from the app id, a name any
-- client could claim: the worst a claim gets is square corners (ADR-0051 D-6).
hl.window_rule({ name = "gf-memos-square", match = { class = "^org\\.grassfield\\.Memos$" }, rounding = 0 })

-- Glance (quick look of Preview): a floating panel centered on the screen, without the plugin titlebar. It draws its own
-- header and close button, so it takes the client chrome tag (no plugin titlebar), and keeps its decorations: with
-- `decorate = false` it had no border, no shadow and no dark rim, and nothing set it apart from a dark window under it (UI
-- audit of 2026-12-12, O3; "Never decorate = false" above). The tag is taken from the class alone (Glance sets no xdg tag): a
-- client that claims the class only loses the plugin titlebar.
hl.window_rule({ name = "gf-glance", match = { class = "^org\\.grassfield\\.Preview\\.Glance$" }, float = true, center = true, tag = "+grassfield-client-chrome" })

-- Grassfield shell surfaces (layer-shell namespaces start with "grassfield-").
-- While a surface is shown its blur comes from BackgroundEffect, limited to its own shape, and these rules are the fallback (§5.5). They
-- alone blur the picture that Hyprland fades out once a surface is gone (fadeLayersOut), and there the shape is no longer known: what is
-- blurred is whatever is over the threshold. At 0.01 that was the shadow too, a wide halo round a banner or the Switcher as they left, and
-- the whole screen behind a password prompt, whose veil covers it (audit of January 2027, VQ-034). So a surface with a shadow that leaves
-- by that fade has a threshold between its shadow outside its shape (0.22 at most) and its clearest Mist (0.29: the panel class in Light
-- Mist with Transparency at its end); the two prompts one between their shadow over their veil (0.48) and their Mist over it (0.51).
-- The first rule is for the others: those that the compositor never fades (the no_anim rules below), and those that fade by
-- themselves before they go (the Overview) or stay (the widgets, whose clear style is clearer than any shadow). A surface of the
-- first rule gives its shape (BackgroundEffect; tests/unit/tst_overlayblur.qml). The Plateaus and the live miniatures give none: this is
-- what blurs them while they are shown, so they are in the second. At 0.01 the hover's veil (0.12) over a plateau's live window blurred the
-- window one was pointing at (VQ-046), and a miniature's shadow was a halo round it (VQ-048).
hl.layer_rule({ name = "gf-shell-blur", match = { namespace = "^grassfield-(menubar|dock|overlay|overview|search|notification-center|apps|widgets|layouts|capture|capture-countdown|capture-thumbnail|miniature-part)$" }, blur = true, ignore_alpha = 0.01 })
hl.layer_rule({ name = "gf-fading-blur", match = { namespace = "^grassfield-(switcher|banners|osd|widgets-menu|layout-strip|stages|miniature)$" }, blur = true, ignore_alpha = 0.27 })
hl.layer_rule({ name = "gf-prompts-blur", match = { namespace = "^grassfield-(polkit|secret)$" }, blur = true, ignore_alpha = 0.5 })
-- The desktop's context menu is an xdg popup of the icons layer; Hyprland 0.56.2 left it unblurred with
-- BackgroundEffect alone. Only its popups blur (never the icons layer itself), limited to the menu's own pixels: the threshold of the
-- bar's popups below. At 0.01 the menu's shadow was blurred too: a wide halo round the menu, in the Opaque level as well (audit of January
-- 2027, VQ-026).
hl.layer_rule({ name = "gf-desktop-menu-blur", match = { namespace = "^grassfield-desktop-icons$" }, blur_popups = true, ignore_alpha = 0.3 })
-- The menu bar's desktop tooltip (MenuBar.qml desktopTip) is an xdg popup of the bar's layer, drawn in Mist: its popups blur the
-- same way, limited to the tooltip's own pixels (UI audit of 2026-12-12, O5: its Mist was not blurred). The threshold stands between the
-- menu's shadow (0.24 at most) and the clearest Mist (0.58): with a lower one the shadow round the In Progress capsule, which reaches
-- over the bar, was blurred too, and the lower half of the bar's icons went with it for as long as a phone rang.
hl.layer_rule({ name = "gf-menubar-popup-blur", match = { namespace = "^grassfield-menubar$" }, blur_popups = true, ignore_alpha = 0.3 })

-- The menu bar and dock must appear instantly, and never fade out either (they are not unmapped in use). The other shell layers
-- appear at once too and leave by a fade of motion.fast (looknfeel.lua layersIn, fadeLayersOut), but the overlay and the panels
-- below, which run their own exit.
hl.layer_rule({ name = "gf-bar-no-anim", match = { namespace = "^grassfield-(menubar|dock)$" }, no_anim = true })
-- The panels that run their own exit (docs/design-system.md section 8, lot D; shell/platform/PanelMotion.qml): Le Fil (the
-- Feed), Search and its Clipboard view, the Apps panel. Each stays mapped until its 220 ms exit has ended, so the compositor's
-- fade-out would only follow the shell's: one owner of the motion, the shell.
hl.layer_rule({ name = "gf-panels-no-anim", match = { namespace = "^grassfield-(notification-center|search|apps)$" }, no_anim = true })
-- The overlay (menus, status menus, dialogs, Quick Settings and the popovers; shell/overlay/Overlay.qml) fades its menus and
-- dialogs out itself over motion.fast ("Menus: instant; 120 ms fade out", docs/design-system.md section 8) and its panels run
-- their own exit; it stays mapped until they end, so the compositor adds no fade (one owner of the motion).
hl.layer_rule({ name = "gf-overlay-no-anim", match = { namespace = "^grassfield-overlay$" }, no_anim = true })
-- The wallpaper maps with its final first frame and changes by the shell's own crossfade (ADR-0040 ID-3, ID-4): the
-- compositor never fades it in under that.
hl.layer_rule({ name = "gf-wallpaper-no-anim", match = { namespace = "^grassfield-wallpaper$" }, no_anim = true })
-- The icons' surface (and its desktop menu) is above the wallpaper of its output whatever the mapping order: both are on the
-- Background layer and Hyprland stacks a layer by map order unless a rule gives an order, so a display plugged in after the
-- session started (its icons surface maps before its wallpaper's first frame) would be covered by the picture. Measured on
-- Hyprland 0.56.2 (nested, 1.25, hotplugged outputs): the LOWER order is stacked above, so the icons get -10 and the wallpaper
-- 10 (the other way round left the icons under the wallpaper); tests/visual/desktop-hotplug.sh checks it.
hl.layer_rule({ name = "gf-wallpaper-order", match = { namespace = "^grassfield-wallpaper$" }, order = 10 })
hl.layer_rule({ name = "gf-desktop-icons-order", match = { namespace = "^grassfield-desktop-icons$" }, order = -10 })
-- The Layout Editor (docs/specs/tiling.md TL37) fades itself. Its ground, the wallpaper it draws over the windows, lies under the menu bar
-- and the Dock of the same layer (the lower order is stacked above, as measured for the icons).
hl.layer_rule({ name = "gf-layouts-no-anim", match = { namespace = "^grassfield-layouts(-ground)?$" }, no_anim = true })
hl.layer_rule({ name = "gf-layouts-ground-order", match = { namespace = "^grassfield-layouts-ground$" }, order = 10 })
-- A live miniature (docs/specs/window-tools.md § 2) fades itself and moves with the pointer; the part picker shows and goes at once.
hl.layer_rule({ name = "gf-miniature-no-anim", match = { namespace = "^grassfield-miniature(-part)?$" }, no_anim = true })
-- The exit cover fades itself (ADR-0040 ID-10, one owner of motion: ID-4); the compositor adds no fade in or out.
hl.layer_rule({ name = "gf-exit-cover-no-anim", match = { namespace = "^grassfield-exit-cover$" }, no_anim = true })
-- The screenshot crosshair (slurp's layer, namespace "selection") goes at once: grim takes the picture as slurp ends, and a
-- fade would put slurp's veil and outline in it (ADR-0035 D-10, fourth review of step 8; Omarchy ships the same rule).
hl.layer_rule({ name = "gf-capture-selection-no-anim", match = { namespace = "^selection$" }, no_anim = true })
-- The capture timer's countdown plate (ADR-0045 OC-1) goes at once too: the picture is taken half a second after the shell drops
-- it, and a fade would put the plate in the picture.
hl.layer_rule({ name = "gf-capture-countdown-no-anim", match = { namespace = "^grassfield-capture-countdown$" }, no_anim = true })
-- The capture toolbar's per-display surfaces are re-mapped when the keyboard follows the pointer to another display (a mapped
-- layer set to Exclusive does not get the focus); Hyprland's layer fade made the bar blink for about half a second each time.
-- The capture toolbar shows and hides at once, so its surfaces map and unmap without the compositor's fade.
hl.layer_rule({ name = "gf-capture-toolbar-no-anim", match = { namespace = "^grassfield-capture$" }, no_anim = true })
-- The floating thumbnail's cards (ADR-0066 A2) are unmapped before the next picture is taken (the shooting acknowledgement):
-- a fade would leave a card in that picture.
hl.layer_rule({ name = "gf-capture-thumbnail-no-anim", match = { namespace = "^grassfield-capture-thumbnail$" }, no_anim = true })
-- The frozen screen (ADR-0066 A5) is the screen as it was: it covers the live one and gives it back at once, never through a fade.
-- It is opaque, so it has no blur of its own (gf-shell-blur leaves it out).
hl.layer_rule({ name = "gf-capture-frozen-no-anim", match = { namespace = "^grassfield-capture-frozen$" }, no_anim = true })
-- Draw on Screen (ADR-0079 section 5) leaves at once, and the picture it freezes appears at once. No blur: it would show round the
-- highlighter's strokes (its bar is opaque).
hl.layer_rule({ name = "gf-capture-draw-no-anim", match = { namespace = "^grassfield-capture-draw$" }, no_anim = true })
-- The pointer's marks (Show Clicks, ADR-0079 section 5) open and fade themselves: one owner of motion.
hl.layer_rule({ name = "gf-pointer-marks-no-anim", match = { namespace = "^grassfield-pointer-marks$" }, no_anim = true })
