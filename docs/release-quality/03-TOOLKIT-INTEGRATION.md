# Grassfield 1.0 release-quality audit: 03, third-party toolkit integration (Audit B)

Stage 3 of the release-quality audit. It reads how Grassfield styles the applications it does not draw itself (GTK 3, GTK 4 and
libadwaita, Qt 5, Qt 6 and KDE, Chromium, Chrome, Sanaga, Electron, Firefox), runs every static check that does not need a
display, and writes the on-screen plan that the blocked part needs. Its findings are GF-RQ-100 to GF-RQ-108 in
`07-FINDINGS-REGISTER.md`; its runs are section 3 of `09-TEST-RESULTS.md`. No product file changed.

- **Tree.** Branch `docs/release-quality-toolkit` on `docs/release-quality-visual` (`f94d7e16c`), over `main` `79600358b`
  (1.0.0-rc14). Date 2026-12-14.
- **Machine.** Omarchy 4.6.0, Hyprland 0.57.2, Qt 6.12.1, GTK 3.24.52, GTK 4.24.2, libadwaita 1.10.0, Chromium 159.0.8154.58,
  electron43 43.8.9, xdg-desktop-portal 1.22.1, x-d-p-gtk 1.15.3, x-d-p-hyprland 1.5.0 (`pacman -Q`, read-only).
- **Installed Grassfield is rc11, not rc14.** `pacman -Q grassfield-desktop` gives `1.0.0rc11-1`; `/usr/lib/grassfield/BUILD-COMMIT`
  is `e0ba161`. The installed GTK themes have no variant files, no capsule assets and no libadwaita sheet (261 differences
  between `/usr/share/themes/Grassfield-*` and the tree's generator output), the dconf database has no pointer lock, the KDE
  colour schemes are not installed and `~/.config/gtk-4.0/gtk.css` does not exist. Nothing read from `/usr/share` describes
  rc14; every rc14 statement below comes from the tree.
- **Status words.** As stage 2: **verified** (seen, measured or run in this stage, with how), **NOT TESTED** (in scope, not run;
  the exact command is given), **expected** (what the configuration asks for, read at `file:line`; nothing was run), **prior
  evidence** (an earlier run's artefact, re-read but not re-made), **hypothesis**.
- **Evidence.** Logs and the scratch scripts under `.claude/integrator/evidence/release-quality/toolkit/` in the main checkout
  (not committed). The two earlier captures this stage relies on (the rc13 verify run of `chromium_frame.sh`, 2026-12-11) are
  copied to `toolkit/prior/`, and their crops are committed as `docs/release-quality/shots/prior-rc13-chromium-*.png`.

---

## 1. Method and limits

1. Read the mechanisms in the code and the packaging, `file:line` at the tree above.
2. Read the installed system: `pacman -Q`, `pacman -Qi` "Depends On", `/usr/share`, `/etc`, `gsettings get` (read-only), `fc-match`,
   `strings` on the toolkit libraries, the owner's `~/.config` read-only (two Chromium preferences only: `browser.custom_chrome_frame`
   and the theme keys).
3. Run the static checks that need no display: the generators, a parse of every generated stylesheet by the real GTK 3 and
   GTK 4 CSS parsers, an independent comparison of every exported colour with `ui/tokens/tokens.json`, the fonts, the portal
   routing, and the repository's own tests for this area.
4. **Not done, by rule:** no nested compositor (the owner's panel is off, so a nested session gets no frames), nothing against
   the owner's session (no `hyprctl dispatch`, no app launched there, no D-Bus call to the live portal). Every on-screen
   cell of the matrix is NOT TESTED, with the command of section 8.

Two facts found here change the on-screen plan of stage 1 (`00-INVENTORY.md` § 7.4):

- **The nested session cannot test the portal chain.** Its private bus has no service folder (`scripts/dev/dev-bus.conf:2-8`)
  and `shell-run.sh` masks `org.freedesktop.portal.Desktop` with `Exec=/bin/false` (ADR-0011:79-84); `tests/compositor/third_party_chrome.sh:294-299`
  asserts the portal is refused there. So in the nested session a third-party app reads dconf only: no Grassfield
  `gtk-theme` (the Grassfield dconf database sets none; the owner's user database says `Adwaita-dark`), no accent, no live
  switching, no portal file chooser. Stage 1's open precondition ("whether `nested-up.sh --session-bus` starts the portal") is
  answered: the private bus never does, and `--session-bus` is the owner's live bus, which this audit may not use. The nested
  tests set `GTK_THEME` instead (`tests/compositor/gtk_lights.sh:5`). See GF-RQ-101.
- **The headless routes are missing on this machine.** `Xvfb` and `weston` are not installed, so `tests/integration/gtk_themes.sh`
  (Xvfb) SKIPs in full and `tests/integration/portal_settings.sh` scenario 7 (weston: a GTK 3, GTK 4 and libadwaita app following
  the portal live) SKIPs, as does `qt_platform_theme.sh` section K (KDE apps under KColorScheme, Xvfb).

---

## 2. Mechanisms, per toolkit

### 2.1 What every toolkit shares

| Piece | What it does | Where |
|---|---|---|
| Session environment | `GTK_USE_PORTAL=1`, `GDK_DEBUG=portals`, the portal routing directory first in `XDG_DATA_DIRS`, `DCONF_PROFILE`, `FONTCONFIG_FILE`, `QT_QPA_SYSTEM_ICON_THEME=grassfield-icons`, `SAL_USE_VCLPLUGIN=qt6`, `QSG_DISTANCEFIELD_ANTIALIASING=gray` | `packaging/uwsm/env-grassfield:45-47,51,59-66,73-75,97-114,121` |
| Settings portal backend | `grassfield-portal-settings` publishes `org.freedesktop.appearance` (color-scheme, accent-color, contrast, reduced-motion), `org.gnome.desktop.interface` (gtk-theme, color-scheme, enable-animations, cursor-theme, cursor-size, text-scaling-factor) and `org.gnome.desktop.wm.preferences` (button-layout); live from `grassfield.json` | `apps/portal-settings/src/settingsbackend.cpp:182-203,142,311-313`; `portalvalues.h:4-24,113-123,171-189` |
| Portal routing | `Settings=grassfield-settings;gtk`, `FileChooser`, `Access`, `AppChooser`, `Print` = `grassfield;gtk`, `Secret=gnome-keyring` | `packaging/xdg/xdg-desktop-portal/hyprland-portals.conf:22-28`; linked into `~/.config/xdg-desktop-portal/grassfield-portals.conf` by `packaging/bin/grassfield-portal-config:35-51`, run as `ExecStartPre` of the frontend (`/usr/lib/systemd/user/xdg-desktop-portal.service.d/10-grassfield.conf`) |
| dconf profile | The user's database first, then a read-only Grassfield database: icon theme (locked), Inter 9.75 with grayscale and slight hinting, the button layout (locked), sounds, the pointer (locked) | `packaging/dconf/profile:4-5`, `grassfield.d/00-icons.conf:2`, `10-fonts.conf:6-10`, `20-window-buttons.conf:11-12`, `40-cursor.conf:9-11`, `locks/*` |
| Fontconfig | Inter for `sans-serif`, `sans`, `Sans Serif`, `system-ui` (and the "UI" names behind it); Inter Display from 20 px; grayscale, slight hinting; the system file and the user's own still load | `packaging/fontconfig/fonts.conf:26-53` |
| Token exports | The portal's accent table and the Qt palette are generated from the tokens; the GTK themes, the libadwaita sheets and the KDE schemes are generated at package build | `ui/tools/gen-tokens.py:34-35,641-642`; `ui/tools/gen-gtk-themes.py`; `ui/tools/gen-kde-colors.py`; `packaging/arch/PKGBUILD:190,194,232-234,552` |

The appearance change path is the one stage 1 wrote (`00-INVENTORY.md` § 3, "How an appearance change propagates"); it was re-read
and is right.

### 2.2 GTK 3

- **Theme.** 36 CSS themes `Grassfield-<accent>[-hc][-dark]` (`gen-gtk-themes.py:599` `gtk3_css`): GTK's own Adwaita or
  HighContrast stylesheet imported from the library's resources (`:79-82`), then Grassfield's rules: the grounds (`:575`), the
  widgets from the tokens (`:511`), the focus ring (`:485`), the selection, the menu highlight and the capsule (`:393`) with SVG
  assets at 1x and 2x (`:357`). The portal names the theme in `gtk-theme` (`portalvalues.h:113-117`), read with `GTK_USE_PORTAL=1`.
- **Dark and Increase Contrast.** By theme name (`-dark`, `-hc`); an app asking for dark gets `gtk-dark.css` (`:89`).
- **Icons, cursor, fonts, button layout.** dconf (section 2.1); the live pointer and the button layout from the portal.
- **Dialogs.** `GtkFileChooserNative` and `GtkPrintOperation` go to the portal (Grassfield's panels) with `GTK_USE_PORTAL=1`;
  an app that builds a `GtkFileChooserDialog` itself keeps GTK's in-process dialog, drawn by the Grassfield theme. x-d-p-gtk's own
  dialogs follow the user's GTK theme (ADR-0035:1357-1359, written down).
- **Left to GTK.** Every metric (Adwaita's), the highlight colour setting (`gen-gtk-themes.py:36-38`), the monospace font.

### 2.3 GTK 4 and libadwaita

- **GTK 4.** The same 36 themes, `gtk-4.0/gtk.css` plus `gtk-dark.css`, `gtk-hc.css`, `gtk-hc-dark.css` (`gen-gtk-themes.py:83-88,720`),
  importing GTK's `Default` stylesheets. GTK 4 reads the portal only with `GDK_DEBUG=portals` outside a sandbox
  (`env-grassfield:110-113`). Verified here: GTK 4.24.2 still has the `portals` debug key ("Force use of portals", `strings
  /usr/lib/libgtk-4.so.1`), and the `prefers-contrast` and `prefers-reduced-motion` media features exist in it.
- **libadwaita.** libadwaita apps load no GTK theme. Grassfield links `~/.config/gtk-4.0/gtk.css` to
  `$XDG_RUNTIME_DIR/grassfield-libadwaita/gtk.css` (`grassfield-portal-config:53-70`), which the backend points at
  `/usr/share/themes/Grassfield-<accent>/gtk-4.0/libadwaita.css` (`apps/portal-settings/src/libadwaitasheet.cpp:12-41`): libadwaita's
  named colours for both appearances, the radii, the focus ring and the capsule (`gen-gtk-themes.py:818-900`). libadwaita itself
  takes the colour scheme, the contrast and an accent from the portal, rounded to its own nearest named accent
  (`tests/integration/portal_settings.sh:527`, "green (multicolor's nearest)"); the sheet's `@define-color accent_bg_color`
  then replaces it, since libadwaita 1.10 builds `--accent-bg-color` from that named colour (its stylesheet, read from the
  library's resources: `:root { … --accent-bg-color: @accent_bg_color; --accent-fg-color: @accent_fg_color; --accent-color:
  oklab(from var(--accent-bg-color) …) }`). The sheet's `accent_color` is not used by libadwaita 1.10 (GF-RQ-107).
- **Written limits.** A running libadwaita app takes a new accent only after a restart (ADR-0035:3634-3635); a `gtk.css` of the
  user's is never replaced, so libadwaita then stays unthemed (`grassfield-portal-config:59-66`). Neither is signalled to the
  person. Aether (an Omarchy theming app, installed here) is one tool that may write that file: not checked.
- **The GNOME accent key.** The backend does not serve `org.gnome.desktop.interface accent-color`; x-d-p-gtk answers it from
  dconf, where the owner's database says `'blue'` (`gsettings get`, read-only). libadwaita reads the freedesktop key, so this
  matters only to programs reading the GNOME key directly. Observation, not a finding.

### 2.4 Qt 6 and KDE

- **Choice of platform theme.** At login `config/hypr/grassfield/qttheme.lua:57-82` picks `xdgdesktopportal` when
  `libgrassfield-qt-theme.so` is a whole ELF and its Qt stamp has the installed major.minor; `gtk3` otherwise.
  `config/hypr/session.lua:132-157` applies it and passes it to the apps the shell starts in
  `GRASSFIELD_APPS_QT_QPA_PLATFORMTHEME` (`shell/services/Apps.qml:239-240`); the shell itself is pinned to `gtk3`
  (`packaging/systemd/grassfield-shell.service:72-76`). Verified on this machine: the plugin and its stamp `6.12.1` exist, Qt is
  `6.12.1` (`/usr/lib/cmake/Qt6Core/Qt6CoreConfigVersionImpl.cmake:10`), so the choice is `xdgdesktopportal`; the live
  environment says the same.
- **The plugin.** Keyed `grassfield` (the first `XDG_CURRENT_DESKTOP` item), active only under `xdgdesktopportal`
  (`GrassfieldThemePlugin.cpp:374`); its base is Qt's `gtk3` theme (`:377`) for fonts, icons, dialogs and hints; its palette is
  Grassfield's (`:92-134`, from `QtPaletteTokens.hpp`), following the portal's colour scheme and accent live. QFileDialog goes to
  the portal (Grassfield's panels).
- **KDE.** The plugin names one of 36 KColorScheme files (`gen-kde-colors.py`, installed in `/usr/share/grassfield/color-schemes`)
  in the application property `KDE_COLOR_SCHEME_PATH` and keeps it named live; `kdeglobals` is never read or written.
- **Increase Contrast.** The Qt palette has no Increase Contrast form (`grassfieldPalette(bool dark, const tk::Accent &)`, `:92`);
  only the KDE `-hc` scheme changes, and only its `ForegroundInactive` (`diff Grassfield-multicolor.colors Grassfield-multicolor-hc.colors`).
  GF-RQ-104.
- **Written limits.** Qt bundled in a Flatpak or an AppImage does not load the plugin; `-platformtheme xdgdesktopportal` on the
  command line gets Fusion (ADR-0054:84-87); LibreOffice on `qt6` is visually unverified (ADR-0054:163-164).
- **Omarchy 4.6 changed its own Qt theme to qtengine** (`/usr/share/omarchy/default/hypr/envs.lua:14`, migration `1792902457`);
  the repository still calls `gtk3` "Omarchy's value" and never names qtengine. GF-RQ-105.

### 2.5 Qt 5

Nothing. No plugin is built for Qt 5 (`packaging/qt-platform-theme/CMakeLists.txt:14`), no qt5ct, no Kvantum, no written limit;
`qt5-base` is not installed here. The finish standard still lists Qt 5 (`docs/design-system.md:1445`). GF-RQ-106.

### 2.6 Chromium, Google Chrome and Sanaga

- **Stand-in.** `packaging/session-bin/chromium` (first in `PATH` in the session only; `google-chrome-stable` links to it):
  1. a profile with no `Preferences` is created with `extensions.theme.system_theme 1` (the GTK appearance) and
     `browser.custom_chrome_frame true` (`:70-84`);
  2. Omarchy's `color.json` policy is masked in a private mount namespace (`:112-121`);
  3. Q-43: in an existing profile whose `custom_chrome_frame` is false, it is set to true while the browser is not running
     (`:86-111`). The theme of an existing profile is never touched (`:13-14`). GF-RQ-100.
- **Decorations.** `gf-csd-chrome` marks `chromium` and `google-chrome` (`windows.lua:91`); the plugin reads the xdg request:
  client-side, the browser's own frame and no plugin bar; server-side, the plugin's capsule (`docs/specs/compositor.md:1862`, P9c).
- **What the browser draws.** In the GTK appearance, its title buttons come from the GTK theme's capsule and the icon theme's
  `window-*-symbolic` (`gen-gtk-themes.py:57-62`); in any other appearance, Chromium's own buttons and colours.
- **Dark mode, accent.** Chromium follows the portal's colour scheme; whether Chromium 159 takes the portal's accent colour is
  not known here (hypothesis: only through the GTK appearance's colours).
- **File dialogs, notifications.** Expected through the portal (Chromium's portal file chooser) and the freedesktop notification
  service (the shell); NOT TESTED.
- **Flags.** `~/.config/chromium-flags.conf` (Omarchy's): Wayland ozone, `OverlayScrollbar`, Omarchy's extensions. Grassfield adds no flag.
- **Web apps.** Omarchy's web apps (`omarchy-launch-webapp`, nine on this machine) run `chromium --app=…` through the stand-in, so
  the same profile and the same frame preference. Prior evidence: a `--app` window with `custom_chrome_frame true` showed one
  bar, the plugin's capsule (`chromium_frame.sh` negative control, rc13 verify run of 2026-12-11, `full-webapp.png`).
- **Google Chrome.** A replacement entry (`packaging/xdg/applications/google-chrome.desktop`) names the stand-in. Chrome is not
  installed here: NOT TESTED.
- **Sanaga.** GTK 4 with WebKitGTK 6 and an egui interface (its package ships egui's default font licences:
  `pacman -Ql grassfield-sanaga`), so its own chrome follows neither the GTK theme nor the libadwaita sheet. It is on the S1b
  list (`windows.lua:79`): its own close, minimize and zoom, no plugin bar. Installed here (`0.6.0.r204.g67b0296-1`), though
  `windows.lua:75-78` says it is not. NOT TESTED on screen.

### 2.7 Electron, Firefox and the others

- **Electron** (Obsidian, electron43): no Grassfield mechanism; it inherits the portal's colour scheme, fontconfig, the icon theme
  and the cursor. Obsidian is on the S1b list (`windows.lua:79`): its own controls, top right, in its own order (`windows.lua:41`).
- **Firefox**: not installed; "NOT VERIFIED" in `windows.lua:47-48`. Its frame is GTK 3 (KDE client request, P9), so it would draw
  the GTK theme's capsule; NOT TESTED.
- **Spotify** (CEF on GTK 3), **Android Studio** (Java on XWayland), **Zed** (GPUI), **Gliff** (Vulkan only, no GTK: stage 1's
  inventory lists it as libadwaita, which `pacman -Qi gliff` does not show), **Grassfield Notes** and **Sanaga** (egui), **LocalSend**
  (Flutter on GTK 3): each draws its own interface; Grassfield reaches only fonts, cursor, colour scheme and, for XWayland,
  `xwayland.force_zero_scaling` (Omarchy's `envs.lua:42-43`).

### 2.8 Window decorations: one title bar

The rule (R-4.1, ADR-0015): a window has one set of controls, close, minimize, zoom, on the left. Three routes give it:

1. **Grassfield's own apps** draw their capsule and are tagged `grassfield-client-chrome` (`windows.lua:26`).
2. **S1b**, a fixed list of third-party apps that draw their own controls: Obsidian, Evince, Nautilus, Sanaga (`windows.lua:79`).
   **Neither Evince nor Nautilus is installed with Omarchy 4.6** (`pacman -Q`); Omarchy's document viewer is Papers.
3. **P9**, the plugin's reading of the negotiation: a KDE server-decoration request for client mode proves a header bar
   (GTK 3, and per the spec GTK 4 and libadwaita); a frameless Qt window with its own frame; Chromium's xdg request (P9c).
   Otherwise the plugin's bar stays.

The spec contradicts itself on GTK 4: P9 says GTK 4 header bars and libadwaita send the KDE request, S1b says "GTK 4 binds no
decoration protocol, so P9 cannot see" Sanaga (`docs/specs/compositor.md:1861` against `:1865`, and `windows.lua:75-78`).
`strings /usr/lib/libgtk-4.so.1` shows `org_kde_kwin_server_decoration` and `org_kde_kwin_server_decoration_manager` in GTK 4.24.2,
so GTK 4 has the protocol; whether a given app sends the client request is a runtime question. No nested test runs a GTK 4 or
libadwaita app that is not on the S1b list (`decorations.sh` and `frameless_chrome.sh` use GTK 3 and Qt; `gtk_lights.sh:152-153`
gives its GTK 4 fixture Evince's app id). GF-RQ-102.

The session's GTK button layout is pinned in Grassfield's dconf database against Omarchy 4.6's `':'` (`20-window-buttons.conf:6-12`);
verified with `gsettings get org.gnome.desktop.wm.preferences button-layout`: `'close,minimize,maximize:'` under the session profile,
`'appmenu:close'` in the owner's user database alone.

### 2.9 Cross-cutting settings

| Setting | GTK 3 | GTK 4 / libadwaita | Qt 6 / KDE | Chromium / Electron |
|---|---|---|---|---|
| Light / dark | theme name `-dark` (portal, live) | portal color-scheme (live) | plugin palette (portal, live) | portal color-scheme |
| Accent | theme per accent (live) | GTK 4 theme (live); libadwaita sheet (restart) | plugin palette, KDE scheme (live) | GTK appearance only (hypothesis) |
| Increase Contrast | `-hc` theme (GTK's HighContrast + Grassfield grounds) | `gtk-hc.css`; portal `contrast` → libadwaita high contrast | KDE `-hc` scheme only; no Qt palette change (GF-RQ-104) | not served beyond the portal `contrast` key (hypothesis: not read) |
| Reduce Motion | `enable-animations` false (portal) | `enable-animations` and `reduced-motion` | none in the plugin; the gtk3 base reads GTK's setting (hypothesis) | `prefers-reduced-motion` from GTK's setting (hypothesis) |
| Text Size | `text-scaling-factor` (portal) | the same | through the gtk3 base's font (hypothesis) | not known (hypothesis: not followed on Wayland) |
| Cursor | dconf lock + portal live theme and size; `-still` under Reduce Motion | the same; GTK 4 also uses the compositor's cursor-shape protocol | `XCURSOR_*`, cursor-shape | `XCURSOR_*`, cursor-shape |
| Fonts | dconf `Inter 9.75` via x-d-p-gtk | the same | the gtk3 base's font | fontconfig (`sans-serif` → Inter) |
| File chooser | portal (`GtkFileChooserNative` only) | portal | portal (QFileDialog) | portal (expected) |

---

## 3. What is installed

Toolkit of each app from `pacman -Qi` "Depends On" (read-only).

| Toolkit | Installed apps | Missing (gaps for this audit) |
|---|---|---|
| GTK 3 | gparted, system-config-printer, xournalpp, LocalSend (Flutter), Aether (WebKit2GTK 4.1), Spotify (CEF), gnome-disk-utility 46 (GTK 3 + libhandy) | Evince (on S1b, not installed) |
| GTK 4 / libadwaita | Papers 51, Pinta 3.1 (.NET), Ghostty 1.4; Sanaga (GTK 4 without libadwaita, egui interface); hyprland-preview-share-picker | Nautilus (on S1b, not installed); a plain GTK 4 app without libadwaita other than the picker |
| Qt 6 Widgets | OBS 33, qt6-tools (Designer, Linguist, Assistant, qdbusviewer), cmake-gui, pinentry-qt | none |
| Qt 6 Quick | Omarchy's own apps, moonlight-qt | none |
| KDE Frameworks | kdenlive 26.08 (KXmlGui, KColorScheme); KIO dialogs | Breeze (not installed: KDE apps get Fusion or the gtk3 base's style), a simple KDE app (KWrite, KCalc) |
| Qt 5 | none (`qt5-base` absent) | every Qt 5 app |
| Chromium family | Chromium 159; nine Omarchy web apps in `~/.local/share/applications` | Google Chrome |
| Electron | Obsidian (electron43) | a second Electron app with a native frame |
| Firefox | none | Firefox |
| Other | LibreOffice 26.8 (qt6 VCL), Zed, Android Studio (XWayland), Gliff (Vulkan), mpv, foot, Grassfield Notes (egui) | an XWayland GTK app |

Also installed: `qtengine` 0.2.4 (Omarchy 4.6's Qt platform theme, "Required By: None"), `folio` 0.8.4 (Omarchy 4.6's file chooser
portal), `gnome-themes-extra`. Not installed: Xvfb, weston, qt6ct, qt5ct, Kvantum, Breeze, adw-gtk-theme.

---

## 4. Static checks run

Every exit code is the command's own; logs are in the evidence folder (`logs/`).

| # | Check | Result |
|---|---|---|
| T-01 | `python3 -I tests/ci/gtk_themes.py` | exit 0, 37 PASS: 36 themes, the variant files, the imports, no colour function, the grounds, the capsule, the focus ring, the libadwaita sheets, the window symbols |
| T-02 | `python3 -I tests/ci/kde_colors.py` | exit 0, 367 PASS |
| T-03 | `python3 -I ui/tools/gen-tokens.py --check` | exit 0, "up to date": `PaletteTokens.hpp` and `QtPaletteTokens.hpp` match the tokens |
| T-04 | Generate the 36 GTK themes and the 36 KDE schemes into a scratch folder | exit 0 each |
| T-05 | **Parse every generated stylesheet with GTK 4.24.2's own CSS parser** (`Gtk.CssProvider` `parsing-error`, PyGObject, no display; scratch script `cssparse.py`) | exit 0: 153 files (36 × 4 GTK 4 files and 9 libadwaita sheets), 0 parse errors, every `resource:///org/gtk/libgtk/theme/Default/*.css` import found. Negative control (an unknown property, a bad `mix()`, a missing resource): 3 errors reported, exit 1 |
| T-06 | The same with **GTK 3.24.52's parser** | exit 0: 72 files (`gtk.css`, `gtk-dark.css` × 36), 0 parse errors, every Adwaita and HighContrast import found. Negative control: 4 errors, exit 1. The 2088 `gtk_icon_theme_get_for_screen` criticals are the missing display, not the CSS |
| T-07 | **Every exported colour against `tokens.json`**, independently of the repo's tests (scratch script `crosscheck.py`): the portal accent table, the Qt palette (neutrals, nine accents, their text and dark selection), the GTK 3 and GTK 4 grounds, selection and menu highlight of the 36 themes, the 9 libadwaita sheets (accent, grounds, sidebar, cards, both appearances), the 36 KDE schemes (window, view, selection, focus decoration) | 694 comparisons, 690 equal. The 4 others are the KDE focus decoration of the light yellow and green schemes (`-hc` included): the text colour `#1D1B18` instead of the accent, which is the focus-ring rule (`control.focusRingMinContrast`, `Accent.js` `focusRing`), not a defect |
| T-08 | Fonts: `fc-match` under the tree's `fonts.conf` | `sans-serif`, `sans`, `system\-ui`, Cantarell, Segoe UI → Inter; `Inter:pixelsize=20` → Inter Display, 19 → Inter; `monospace` → JetBrainsMono Nerd Font (the user's); `serif` → Liberation Serif; Fraunces is not offered (→ Liberation Sans); rendering `antialias true`, `hintstyle 1` (slight), `rgba 5` (none), `lcdfilter 0`. Inter 4.1 installed with Inter and Inter Display. (Unescaped `system-ui` parses as family "system", a fontconfig name rule; the test escapes it.) |
| T-09 | dconf, read-only, live profile (`gsettings get`) | `icon-theme 'grassfield-icons'`, `button-layout 'close,minimize,maximize:'`, `font-name 'Inter 10'` (rc11's value; the tree says 9.75), `cursor-theme 'default'` (rc11 has no pointer lock; the tree's `40-cursor.conf` sets `grassfield-cursors`), `gtk-theme 'Adwaita-dark'` (the owner's user database: Grassfield sets none in dconf and serves it through the portal) |
| T-10 | Portal routing | installed routing equals the tree's; the owner's `~/.config/xdg-desktop-portal/grassfield-portals.conf` links to it; the owner's `hyprland-portals.conf` (Omarchy 4.6) routes `FileChooser=folio;gtk`, which the Grassfield session does not read |
| T-11 | libadwaita 1.10.0's stylesheet, read from the library's resources (`Gio.resources_lookup_data`, no display) | `--accent-bg-color: @accent_bg_color`, `--accent-color: oklab(from var(--accent-bg-color) …)`; the named `accent_color` feeds nothing in libadwaita's own rules (GF-RQ-107) |
| T-12 | GTK 4.24.2 protocol strings | `org_kde_kwin_server_decoration` and its manager are in `libgtk-4.so.1`, as in GTK 3's `libgdk-3.so.0` (GF-RQ-102) |
| T-13 | GTK 4's `portals` debug key and libadwaita's debug variables (`strings`) | "Force use of portals" is in GTK 4.24.2; `ADW_DEBUG_COLOR_SCHEME`, `ADW_DEBUG_HIGH_CONTRAST`, `ADW_DEBUG_ACCENT_COLOR` are in libadwaita 1.10.0 |
| T-14 to T-27 | Repository tests (`09-TEST-RESULTS.md` § 3.2) | the eight `tests/shell/` tests of this area and `xdg_settings_standin.sh` pass; `gtk_themes.sh` SKIPs (no Xvfb); `portal_settings.sh` passes bare (56 PASS; scenario 7 SKIPs, no weston); `qt_platform_theme.sh` passes bare (25 PASS; section K SKIPs without Xvfb, section C without the nested session) |

---

## 5. Comparison matrix

Rows are the master prompt's; columns are Grassfield's own apps (native, Qt Quick with `Grassfield.Ui`) and the four toolkits.
Each cell gives the **expected** look with its source, then its status. "Grassfield form" means the token value or component of
`docs/design-system.md`. Differences are classified in section 6.

| Aspect | Native (Grassfield.Ui) | GTK 3 | GTK 4 / libadwaita | Qt 6 / KDE | Chromium (and Electron) |
|---|---|---|---|---|---|
| **Typography** | Inter by role, `typography.*` (design-system § 5). Stage 2 (offscreen) | Inter 9.75 pt = 13 px, grayscale (`10-fonts.conf:7-10`). Fontconfig verified (T-08); rendering NOT TESTED; installed rc11 still serves 10 pt (T-09) | The same through x-d-p-gtk; libadwaita's type scale and weights are libadwaita's. NOT TESTED | Font of the gtk3 base (`GrassfieldThemePlugin.cpp:215`) = GTK's `Inter 9.75`. NOT TESTED | `sans-serif` → Inter (T-08, verified); Chromium's UI font from GTK's settings. NOT TESTED |
| **Colours** | Tokens (stage 2) | Grounds, text, selection, highlight, link from tokens: **verified equal** (T-07); drawn NOT TESTED | GTK 4 theme and libadwaita sheet: **verified equal** (T-07); libadwaita's accent text is its own oklab shade (GF-RQ-107); drawn NOT TESTED | Qt palette and KDE schemes: **verified equal** (T-07); the plugin serves the palette of the portal's appearance and accent, and follows a change, on a private bus (T-27 A3); drawn NOT TESTED | GTK appearance: GTK's colours; Classic profiles: Chromium's own (prior evidence, GF-RQ-100); Electron: the app's |
| **Window controls** | Capsule, `window.*` (R-4.1) | Header bar buttons drawn as the capsule (`gen-gtk-themes.py:393`); single bar via P9 (`decorations.sh` D7, GTK 3) or S1b. Prior claim: `gtk_lights.sh` measured nested at 1.25 (`windows.lua:53-54`). Re-run NOT TESTED | GTK 4 theme and the sheet draw the capsule; the single bar of an unlisted GTK 4 or libadwaita app is **untested** (GF-RQ-102) | QtWayland frameless: P9 frame read; a plain Qt window gets the plugin's bar (`decorations.sh`). NOT TESTED here | Own frame (Q-43): capsule only in the GTK appearance; **Classic buttons in an existing profile** (GF-RQ-100); web apps: the plugin's bar (prior evidence); Obsidian: its own controls top right (S1b) |
| **Dialogs** | Grassfield panels (portal, ADR-0035) | Portal for `GtkFileChooserNative` and printing; in-process `GtkFileChooserDialog` themed; x-d-p-gtk's own dialogs follow the user's GTK theme (written down). NOT TESTED | Portal (GTK 4 file dialog). NOT TESTED | Portal (QFileDialog via the plugin): **verified** off screen, `qt_platform_theme.sh` B (T-27: the real frontend routes a QFileDialog to the Grassfield backend, which shows its panel); drawn NOT TESTED | Portal file chooser expected. NOT TESTED |
| **Menus** | Mist menu, `radius.menu`, rows `radius.highlight` (§ 12.6) | `menu`, `radius.menu`, rows at `radius.highlight`, highlight `accent` + `accentText` (T-07 verified); global menu through the bridge where exported | Popover menus on `groupFill`, `radius.menu` (T-07); libadwaita's own popovers keep libadwaita's metrics | The gtk3 base's style; global menus through the bridge (ADR-0008). NOT TESTED | Chromium's own menus; global menu through the bridge (`electron_menus.sh` exists). NOT TESTED |
| **Buttons** | `Button`, control fill, `radius.control` | Control fill over the ground, `radius.control` 6, suggested = selection fill (T-07) | The same in GTK 4; libadwaita keeps its button shapes with the sheet's colours | Palette `Button` = control fill over the window (`GrassfieldThemePlugin.cpp:110`); shapes are the style's | Chromium's own |
| **Inputs** | `TextField`, `fieldFill` light, control fill dark | Fields `fieldFill` (light) / control fill (dark), placeholder `fieldPlaceholder` (T-01 "light fields are fieldFill") | The same in GTK 4; libadwaita entries take the sheet's colours | Palette `Base`, `PlaceholderText` (T-07) | Web content: the page's |
| **Focus** | 3 px ring, 2 px gap, `accentLine` (§ 11) | 3 px, 2 px off, accent where it holds `focusRingMinContrast`, else the text colour (T-01) | The same; the sheet sets the ring (T-01); whether it outranks every libadwaita outline rule is NOT TESTED | The style's focus frame; KDE `DecorationFocus` (T-07) | Chromium's own focus ring |
| **Dark mode** | `appearance` (live) | `-dark` theme by portal (live) | portal color-scheme (live) | plugin palette (live); KDE scheme re-named live | portal color-scheme; Classic profile follows it too |
| **Scaling** | Device-pixel grid (ADR-0073; stage 2 offscreen at 1 to 2) | Expected: GTK 3 has no fractional scale, so it draws at 2 and the compositor scales to 1.25; capsule assets 1x and 2x (`-gtk-scaled`). NOT TESTED at 1.25 | Expected: GTK 4.24 fractional scaling; capsule 1x/2x data URLs. NOT TESTED at 1.25 | Expected: Qt 6.12 fractional scaling. NOT TESTED | Expected: Chromium fractional on Wayland; XWayland apps zero-scaled (small, sharp). NOT TESTED |

**Increase Contrast, Reduce Motion, Text Size** are in section 2.9; their on-screen effect is NOT TESTED in every column.

---

## 6. Classification of the differences

| Difference | Class | Reference |
|---|---|---|
| Metrics, spacing and control shapes of GTK, libadwaita, Qt styles and Chromium are their own | Acceptable toolkit convention | design-system.md:1445 "where the toolkit lets them" |
| libadwaita takes a new accent only after a restart | Cannot be fixed without upstream (GTK reads the user stylesheet once per process) | ADR-0035:3634-3635 |
| A user `gtk-4.0/gtk.css` leaves libadwaita unthemed | Acceptable by decision (the user's file is never replaced); worth a note in Settings | `grassfield-portal-config:59-66` |
| x-d-p-gtk's own dialogs follow the user's GTK theme | Cannot be fixed without upstream (it unsets `GTK_USE_PORTAL` for itself) | ADR-0035:1357-1359 |
| Bundled Qt (Flatpak, AppImage) loses the look | Cannot be fixed without upstream | ADR-0054:86-87 |
| Chromium in an existing profile draws Classic controls in its own frame | **Damages the experience**; needs integration work | GF-RQ-100 |
| Single title bar of GTK 4 / libadwaita apps not on S1b | Needs integration work (a test, and a list that matches Omarchy 4.6) | GF-RQ-102 |
| Thin marks of the light yellow and green accents under 3:1 in GTK and libadwaita | Needs integration work (use `accentInkLight`, as the shell's horizon line) | GF-RQ-103 |
| Increase Contrast does not change the Qt palette | Needs integration work | GF-RQ-104 |
| libadwaita's accent text is its own oklab shade, not `accentInk` | Acceptable toolkit convention (both pass A2), to be written down or overridden through `--accent-color` | GF-RQ-107 |
| Obsidian's controls top right in its own order | Cannot be fixed without upstream (Electron app's own frame); the person can pick Obsidian's native frame | `windows.lua:41` |
| Qt 5 and Firefox not covered | Needs a written limit (or Qt 5 work) | GF-RQ-106 |
| XWayland apps at 1.25 drawn small (zero scaling) | Acceptable (Omarchy's choice, sharp rather than blurred); to be written down | Omarchy `envs.lua:42-43` |

---

## 7. Findings

The full entries are in `07-FINDINGS-REGISTER.md`.

| ID | Severity | Category | Component | Title |
|---|---|---|---|---|
| GF-RQ-100 | P1 | Confirmed inconsistency | Chromium stand-in (Q-43) | An existing Chromium profile gets its own frame with Chromium's Classic controls, not the capsule |
| GF-RQ-101 | P2 | Potential risk | Third-party theming, test routes | The portal chain has never run on Hyprland: the nested bus has no portal, the headless routes are absent here, the owner's machine runs rc11 |
| GF-RQ-102 | P2 | Potential risk | Decorations (P9, S1b) | One title bar for GTK 4 and libadwaita apps outside S1b is untested; S1b names apps Omarchy 4.6 does not ship; the spec contradicts itself |
| GF-RQ-103 | P3 | Accessibility problem | GTK themes, libadwaita sheet | Thin marks of the light yellow and green accents at 1.91:1 and 2.33:1, where the shell draws the horizon line at 5.4:1 |
| GF-RQ-104 | P3 | Accessibility problem | Qt plugin | Increase Contrast does not reach Qt Widgets apps' palette |
| GF-RQ-105 | P3 | Confirmed inconsistency | Qt theme choice, portals, compat | Omarchy 4.6's qtengine and Folio are unrecorded; "gtk3 is Omarchy's value" is no longer true |
| GF-RQ-106 | P3 | Confirmed inconsistency | Finish standard | Qt 5 and Firefox are claimed; there is no mechanism and no written limit |
| GF-RQ-107 | P4 | Confirmed inconsistency | libadwaita sheet | `accent_color` is unused by libadwaita 1.10: accent text is libadwaita's oklab shade |
| GF-RQ-108 | P4 | Confirmed inconsistency | Document drift | Sanaga "not installed", GTK 4 "binds no decoration protocol", Gliff "libadwaita": three stale statements |

---

## 8. On-screen plan

Run once the owner's display is on (`hyprctl monitors -j | jq '.[] | {name, dpmsStatus}'`, read-only, says `true`), one nested
session at a time. Two parts: what the nested session can show (decorations, metrics, scaling, with themes forced), and what
needs the portal chain (a real Grassfield session with rc14 installed).

### 8.1 Preconditions

1. Build the plugin and the apps in the worktree (`just plugin-build`; the apps as stage 2 did, `logs/build-summary.txt` of the
   visual evidence), then generate the themes and schemes the nested apps will use (the nested session does not: only the
   window symbols are generated by `scripts/dev/devenv.sh:37`):

   ```sh
   D=$(git rev-parse --show-toplevel)/.dev/share
   python3 -I ui/tools/gen-gtk-themes.py "$D/themes"
   python3 -I ui/tools/gen-kde-colors.py "$D/grassfield/color-schemes"
   ```
2. In the nested session the portal is refused (section 1): every app below gets its look from the environment, never from
   the portal. GTK 3 and GTK 4: `GTK_THEME=Grassfield-<accent>[-hc][-dark]` with `XDG_DATA_DIRS=$D:/usr/share` (what
   `gtk_lights.sh` does). libadwaita: a scratch `XDG_CONFIG_HOME` whose `gtk-4.0/gtk.css` is a copy of
   `$D/themes/Grassfield-<accent>/gtk-4.0/libadwaita.css`, with `ADW_DEBUG_COLOR_SCHEME=prefer-dark` or `prefer-light` and
   `ADW_DEBUG_HIGH_CONTRAST=1` (libadwaita's debug variables, with `ADW_DEBUG_ACCENT_COLOR`; all three are in libadwaita
   1.10.0, `strings /usr/lib/libadwaita-1.so.0`). Qt: `QT_QPA_PLATFORMTHEME=gtk3` (the
   plugin's palette needs the portal). Chromium: a throwaway `--user-data-dir`.
3. Start every app with `vs_spawn` from `tests/visual/lib.sh` (the nested socket, the private bus, `scripts/dev/isolated.sh`
   homes), never a bare command: `GRASSFIELD_SESSION=1` is inherited and a bare app reaches the owner's session. Run the
   script bare (the helpers refuse the agent sandbox).

### 8.2 Nested script

```sh
#!/usr/bin/env bash
# Toolkit captures in the nested session. Bare; one nested session at a time; the owner's panel on.
. tests/visual/lib.sh
D=$VS_ROOT/.dev/share
export VISUAL_SHOTS=$VS_DEV/toolkit-shots; mkdir -p "$VISUAL_SHOTS"
vs_session en                                  # nested session on the private bus, GF-REF 1920x1080 at scale 1
# The decoration tests first (each documents its own preconditions):
for t in decorations third_party_chrome frameless_chrome gtk_lights chromium_frame; do tests/compositor/$t.sh; done
adw_home() { # adw_home ACCENT: a scratch config home with the libadwaita sheet as the user stylesheet
  local h=$VS_DEV/isolated/adw-$1; mkdir -p "$h/gtk-4.0"
  cp "$D/themes/Grassfield-$1/gtk-4.0/libadwaita.css" "$h/gtk-4.0/gtk.css"; echo "$h"
}
for scale in 1 1.25; do
  # Scale of GF-REF: the route stage 2 left unverified (V-33); if it fails, restart with nested-up at that scale.
  scripts/nestctl eval "hl.monitor({ output = 'GF-REF', mode = '1920x1080', position = '0x0', scale = $scale })"
  for look in light dark; do
    sfx=$([[ $look == dark ]] && echo -dark); scheme=$([[ $look == dark ]] && echo prefer-dark || echo prefer-light)
    for accent in multicolor yellow; do
      gtkenv=(env GTK_THEME=Grassfield-$accent$sfx XDG_DATA_DIRS="$D:/usr/share" QT_QPA_PLATFORMTHEME=gtk3)
      adwenv=(env XDG_CONFIG_HOME="$(adw_home "$accent")" ADW_DEBUG_COLOR_SCHEME=$scheme XDG_DATA_DIRS="$D:/usr/share")
      for app in gparted system-config-printer xournalpp gnome-disks designer6 obs kdenlive; do
        vs_spawn "${gtkenv[@]}" "$app"; vs_sleep 4; vs_capture "tk-$app-$accent-$look-${scale}x"; vs_kill_clients
      done
      for app in papers pinta ghostty; do
        vs_spawn "${adwenv[@]}" "$app"; vs_sleep 4; vs_capture "tk-$app-$accent-$look-${scale}x"; vs_kill_clients
      done
    done
  done
  for app in obsidian sanaga grassfield-notes; do
    vs_spawn "$app"; vs_sleep 5; vs_capture "tk-$app-${scale}x"; vs_kill_clients
  done
  # Chromium, an existing-profile stand-in (GF-RQ-100): own frame, no theme key, then the GTK appearance.
  for theme in classic gtk; do
    p=$VS_DEV/isolated/chromium-$theme; rm -rf "$p"; mkdir -p "$p/Default"; : >"$p/First Run"
    if [[ $theme == gtk ]]; then pref='{"browser":{"custom_chrome_frame":true},"extensions":{"theme":{"system_theme":1}}}'
    else pref='{"browser":{"custom_chrome_frame":true}}'; fi
    printf '%s\n' "$pref" >"$p/Default/Preferences"
    vs_spawn "${gtkenv[@]}" /usr/bin/chromium --user-data-dir="$p" --ozone-platform=wayland about:blank
    vs_sleep 6; vs_capture "tk-chromium-$theme-${scale}x"; vs_kill_clients
    # S-08: a web app (--app) in the same profile.
    vs_spawn "${gtkenv[@]}" /usr/bin/chromium --user-data-dir="$p" --ozone-platform=wayland --app=about:blank
    vs_sleep 6; vs_capture "tk-chromium-$theme-webapp-${scale}x"; vs_kill_clients
  done
done
# French: the same GTK and Qt apps once, at 1.25, dark.
for app in gparted system-config-printer designer6; do
  vs_spawn env LC_ALL=fr_FR.UTF-8 LANGUAGE=fr GTK_THEME=Grassfield-multicolor-dark XDG_DATA_DIRS="$D:/usr/share" \
    QT_QPA_PLATFORMTHEME=gtk3 "$app"
  vs_sleep 4; vs_capture "tk-$app-fr-1.25x"; vs_kill_clients
done
scripts/dev/nested-down.sh
```

The apps' own first-run dialogs (gparted asks for root: observe its refusal window only) can hide the window under test: close
them with `scripts/nestctl` before the capture when they appear.

### 8.3 Checklist (each capture, at 1 and 1.25, light and dark)

| # | App | Check | Pass when |
|---|---|---|---|
| S-01 | Papers, Pinta, Ghostty (libadwaita, not on S1b) | Title bars | One bar, one set of controls; if the plugin's bar sits above the app's header bar, GF-RQ-102 is confirmed |
| S-02 | the same | Capsule | The sheet's capsule (outline, symbols, Terre on hover), not Adwaita's round buttons |
| S-03 | gparted, xournalpp, system-config-printer (GTK 3) | Grounds and capsule | `windowBackground` ground, cards on `groupFill`, the capsule where a header bar exists, the plugin's bar otherwise |
| S-04 | GTK 3 and GTK 4 apps | Thin marks with the yellow and green accents, light | A progress bar or slider: compare with the shell's horizon line (GF-RQ-103) |
| S-05 | Designer, OBS (Qt Widgets) | Palette | Under `gtk3` here; the Grassfield palette only in 8.4 |
| S-06 | kdenlive | KColorScheme | Grassfield scheme named (8.4 only: needs the plugin) |
| S-07 | Chromium, throwaway profile with `{"browser":{"custom_chrome_frame":true}}` and no theme key | Own frame | Expected per GF-RQ-100: Chromium's Classic buttons; with `"extensions":{"theme":{"system_theme":1}}` added: the capsule |
| S-08 | Chromium `--app` | Web app | One bar, the plugin's capsule (re-check of the prior evidence) |
| S-09 | Obsidian, Sanaga, Grassfield Notes | Own frames | One set of controls each; note side and form |
| S-10 | every app at 1.25 | Sharpness | Capsule symbols on whole device pixels (GTK 3 is drawn at 2 and scaled: note any blur) |
| S-11 | French | Long labels | `LANG=fr_FR.UTF-8`: no clipped title or button in the Grassfield-themed widgets |

### 8.4 Real session with rc14 (the owner, or the VM)

Only a real Grassfield session runs the portal chain. Install the rc14 packages first (the machine has rc11), log in, then:

1. `ls -l ~/.config/gtk-4.0/gtk.css` → a link to `$XDG_RUNTIME_DIR/grassfield-libadwaita/gtk.css`, which links to the current
   accent's `libadwaita.css`.
2. `busctl --user call org.freedesktop.portal.Desktop /org/freedesktop/portal/desktop org.freedesktop.portal.Settings ReadAll as 0`
   → Grassfield's values (owner's command; this audit made no call to the live bus).
3. Settings › Appearance: light → dark → light with Papers, gparted, Designer, kdenlive and Chromium open; then the accent to
   yellow; then Increase Contrast; then Reduce Motion; then Text Size 1.3. Capture each app after each step (`grim -o eDP-1`).
   Pass: GTK 3, GTK 4, Qt and KDE follow the appearance and accent live; libadwaita follows the appearance live and the accent
   after a restart; Qt's palette does not change under Increase Contrast (GF-RQ-104, expected failure).
4. Open a file from Papers, gparted (if it has one), Designer, LibreOffice and Chromium: each shows Grassfield's Open panel.
5. Chromium with the owner's own profile (created by 152, Classic): after the first rc14 launch, which controls are in the tab
   strip? (GF-RQ-100's validation).
6. Firefox and Google Chrome on the second machine (not installed here).

---

## 9. Corrections to earlier stages

- `00-INVENTORY.md` § 7.4 lists Gliff under GTK 4 / libadwaita; `pacman -Qi gliff` shows only `vulkan-icd-loader` among
  toolkits.
- `00-INVENTORY.md` § 7.4's precondition ("whether the portal backends answer on the nested private bus") is answered: they do not,
  by design (section 1).
- `00-INVENTORY.md` § 3's statements on what the session installs are the tree's; the machine runs rc11 (header).
