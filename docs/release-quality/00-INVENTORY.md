# Grassfield 1.0 release-quality audit: 00, inventory and test plan

Stage 1 of the release-quality audit: reconnaissance only. Static reading of the tree, no source change, no nested session
and no access to the owner's live session.

- **Tree.** `main` at `79600358b` (`VERSION`: 1.0.0-rc14), branch `docs/release-quality`, 2026-12-13.
- **Read-only state.** `pacman -Q`, `lspci`, `uname -r` and `free` were read on this machine. `~/workspace/grassfield-internal/docs/STATE.md`
  (last updated 2026-12-13) was read only.
- **What this document is.** It lists what exists and where. It does not judge quality: stages 2 and later re-verify every
  claim. Anything quoted from an earlier document is marked **prior claim**.
- **References.** `file:line` refers to the tree at `79600358b`. "STATE" means `grassfield-internal/docs/STATE.md`.

---

## 1. Component inventory

### 1.1 Processes of the session

| Process | Started by | What runs | Notes |
|---|---|---|---|
| Shell (UI) | `packaging/systemd/grassfield-shell.service:82` | `qs -n -p /usr/share/grassfield/shell` (`shell/shell.qml`) | `shell/shell.qml:1` forces `QSG_RENDER_LOOP=basic`: every shell window renders on the GUI thread (ADR-0060 amendment 2026-12-01) |
| Security process | `packaging/systemd/grassfield-security.service` | `qs -n -p /usr/share/grassfield/shell/security.qml` (`shell/security.qml`) | Runs the lock, idle, the sleep inhibitor, the polkit and secret sheets, and safe mode (`shell/security/host/SecurityHost.qml`, `SheetHost.qml:47,55`) |
| Compositor plugin | Hyprland, loaded by the session config | `compositor/src/*` (C++), built as `grassfield-compositor` | Optional features, each advertised only if it starts (`compositor/src/main.cpp:405-512`) |
| Menu bridge | `grassfield-menu-bridge.service` | `/usr/bin/grassfield-menu-bridge` (`bridges/menu-bridge`, C++) | Also hosts the In Progress (`org.grassfield.Ongoing1`) objects (`bridges/menu-bridge/src/Ongoing*.cpp`) |
| Prompter | `grassfield-prompter.service:27` | `grassfield-prompter --peer-unit grassfield-security.service` (`bridges/prompter`, C++) | Handles gcr prompts, askpass, NetworkManager secrets, Bluetooth pairing and KIO auth. It draws in the security process |
| File chooser and print portal | `grassfield-portal.service` | `/usr/lib/grassfield/grassfield-portal` (`apps/portal`, C++) | FileChooser, AppChooser, Access and Print (`apps/portal/src/*.cpp`) |
| Settings portal | `grassfield-portal-settings.service` | `apps/portal-settings` (C++) | The appearance for other toolkits (section 3) |
| Login screen | greetd, through `packaging/greetd/grassfield-greetd-start` | its own Hyprland (`greeter.lua`) plus `qs` on `packaging/greetd/ui/shell.qml` | Runs as the greeter user. R12 |
| Helpers and watchers | user units in `packaging/systemd/` | `grassfield-{automount,battery-watch,crash-watch,migrate-notify,pacman-watch,secrets-handover,shell-failed,shell-watchdog}` | The watchdog restarts the shell or the security process when one stalls (`grassfield-shell-watchdog.service`) |
| Session entry | `packaging/wayland-sessions/grassfield.desktop:11` | `uwsm start … Hyprland --config /usr/share/grassfield/hypr/session.lua` | Environment in `packaging/uwsm/env-grassfield` |

Lines of code per component (QML, JS, C++, shell and Python; counted with `wc -l` on this tree):

| Component | Lines |
|---|---|
| shell/services | 15,240 |
| shell/security | 10,618 |
| shell/platform | 10,327 |
| compositor/src | 30,653 |
| apps/files | 39,980 |
| apps/settings | 29,696 |
| apps/store | 18,267 |
| apps/activity | 16,553 |
| ui/Grassfield | 21,488 |
| bridges/prompter | 9,741 |
| bridges/menu-bridge | 6,838 |

### 1.2 Shell surfaces (shell process unless stated)

| Component | Path | Language | Process | Governing spec and ADRs |
|---|---|---|---|---|
| Login screen | `packaging/greetd/` (`ui/Login.qml`, `AccountPicker.qml`, `GreeterScreen.qml`, `greeter.lua`, `login-session`, `grassfield-greetd-start`) | QML, Lua, bash | greeter (greetd) | `docs/specs/security.md:1783` and following; ADR-0071 (**Proposed**, R12), ADR-0042, ADR-0062 (**Proposed**) |
| Lock screen | `shell/security/lock/` (`Lock.qml:713` uses `WlSessionLock`), `shell/security/idle/` | QML, JS | security | `docs/specs/security.md`; ADR-0010, ADR-0041, ADR-0065 |
| Global menu bar | `shell/menubar/` (`MenuBar.qml`, `StatusLogic.js`, `TrayHost.qml`) | QML, JS | shell | `docs/specs/menubar.md` |
| App menus | `bridges/menu-bridge/src/`, `shell/menubar/AppMenus.qml`, `BridgeMenu.qml`, `shell/platform/MenuBridge.qml`; plugin `compositor/src/AppmenuServer.cpp` | C++, QML | menu bridge, shell, plugin | `docs/specs/menu-bridge.md`; ADR-0008 |
| Dock | `shell/dock/` | QML, JS | shell | `docs/specs/dock.md` |
| Quick Settings | `shell/overlay/QuickSettings.qml` (instantiated at `Overlay.qml:693`), `shell/overlay/controlcenter/` | QML | shell | `docs/specs/controlcenter.md` |
| Notifications (banners) | `shell/notifications/` (`Notifications.qml`, `Banners.qml`, `BannerStack.qml`, `Sanitizer.js`) | QML, JS | shell | `docs/specs/notifications.md`; ADR-0004 |
| Le Fil (the Feed) | `shell/notifications/Feed.qml`, `FeedHead.qml`, `History.js` | QML, JS | shell | `docs/specs/notifications.md:3,18` |
| Calm | `shell/notifications/CalmMode.js`; the Settings pane `calm` (`apps/settings/qml/Main.qml:66`, drawn by `FocusPage.qml`, `Main.qml:1219`) | JS, QML | shell, Settings | `docs/specs/notifications.md:4-8` (Q-42) |
| Search | `shell/search/` (`Search.qml`, `SearchPanel.qml`, `CommandStore.qml`, `BuiltinCommands.qml`) | QML, JS, Python | shell | `docs/specs/search.md`, `docs/specs/command-palette.md`; ADR-0067 (**Proposed**) |
| Apps panel | `shell/apps/` (`AppsController.qml`, `AppsWindow.qml:457`) | QML, JS | shell | `docs/specs/apps.md` |
| Overview | `shell/overview/`; plugin `Overview.cpp`, `OverviewFocus.cpp`, `WindowTransform.cpp` | QML, C++ | shell, plugin | `docs/specs/overview.md` |
| Plateaus | `shell/plateaus/`; plugin `Stages.cpp` | QML, C++ | shell, plugin | `docs/specs/stages.md` ("Plateaus spec (formerly Stages)"); ADR-0013 |
| Desktop | `shell/desktop/` (icons, wallpaper, hot corners) | QML, JS | shell | `docs/specs/desktop.md`; ADR-0012, ADR-0016, ADR-0022 |
| Widgets | `shell/widgets/` (built-ins: battery, calendar, clock, nowplaying, system, weather) | QML, JS | shell | `docs/specs/widgets.md` |
| OSD | `shell/osd/` (`OsdWindow.qml`, `EdgeFlashWindow.qml`) | QML | shell | `docs/specs/osd.md` |
| App switcher | `shell/switcher/` (`SwitcherWindow` built on demand, `shell/shell.qml:774`) | QML, JS | shell | `docs/specs/switcher.md` |
| In Progress capsule | `shell/menubar/OngoingCapsule.qml` (`MenuBar.qml:2171`), `shell/overlay/OngoingPopover.qml`, `shell/platform/Ongoing.js`; host in the menu bridge | QML, C++ | shell, menu bridge | `docs/specs/menubar.md:79`, `menu-bridge.md` MB18; ADR-0052, ADR-0074 |
| What's New | `shell/whatsnew/` | QML, JS | shell | `docs/specs/updates.md:462-498` |
| Screen saver | `shell/saver/` | QML, JS | shell | ADR-0032 |
| Capture toolbar | `shell/capture/` (`shell/shell.qml:784`) | QML, JS | shell | `docs/specs/capture-suite.md`; ADR-0066 (**Proposed**) |
| Overlay menus and panels | `shell/overlay/` (system, battery, network, volume, input and tray menus; Emoji, Force Quit, Share picker, tiling popover, dialogs) | QML | shell | `docs/specs/system-dialogs.md`, `tiling.md` |

### 1.3 Apps (one binary each, C++ and QML on Qt 6)

| App | Path | Binary and desktop name | Spec and ADRs |
|---|---|---|---|
| Files | `apps/files/` (44 QML files, 73 sources) | `grassfield-files`, "Files" | `docs/specs/files.md`; ADR-0022, ADR-0025 to ADR-0029, ADR-0063 |
| Viewer | `apps/preview/` | `grassfield-preview`, "Viewer" | `docs/specs/preview.md` ("Preview + Glance") |
| Store | `apps/store/`; privileged helper `packaging/store/grassfield-store-helper` with polkit policy `org.grassfield.store.policy` | `grassfield-store`, "Grassfield Store" | `docs/specs/store.md`; ADR-0037, ADR-0046, ADR-0049 |
| Activity | `apps/activity/`; projection `shell/services/ActivityLink*.qml` | `grassfield-activity`, "Activity" | `docs/specs/activity.md`; ADR-0038 |
| Memos | `apps/memos/` | `grassfield-memos`, "Memos" | `docs/specs/memos.md`; ADR-0051 |
| Capture | `apps/screenshot/`, `packaging/bin/grassfield-capture`, `shell/capture/` | `grassfield-screenshot`, "Capture" | `docs/specs/capture-suite.md`; ADR-0066 |
| Settings | `apps/settings/` (about 150 QML files; C++ backend `src/backend.cpp`, `systembus.cpp`, `systemguard.cpp`) | `grassfield-settings`, "Grassfield Settings" | `docs/specs/settings.md`; ADR-0020, ADR-0030, ADR-0031 |
| Helpers | `apps/stack-helper`, `apps/clipboard-helper`, `apps/wallpaper-tool`, `apps/secrets-handover` | no desktop entry | ADR-0025, ADR-0034, ADR-0016 |

**The Settings panes**, from the table at `apps/settings/qml/Main.qml:45-92`.

The sidebar has 25 sections in 5 groups:

| Group | Sections |
|---|---|
| 1 | Wi-Fi, Bluetooth, Network, VPN, Battery, Energy |
| 2 | General, Accessibility, Appearance, Desktop & Dock, Windows, Displays, Menu Bar, Search, Wallpaper |
| 3 | Notifications, Sound, Calm |
| 4 | Lock Screen, Privacy & Security, Fingerprint & Key |
| 5 | Keyboard, Mouse, Trackpad, Printers |

On a computer without a battery, Energy takes Battery's place (`Main.qml:51`).

The sub-panes open from their hub. There are 18, plus one sub-pane per app:

| Hub | Sub-panes |
|---|---|
| General | About, Updates, Storage, Date & Time, Login Items, Language & Region, Default Apps, Sharing |
| Accessibility | Zoom, Display, Motion, Alerts, Keyboard |
| Privacy & Security | Location Services, Background Apps, Camera, Remote Desktop, Screen Sharing |
| Notifications | one per app, `notifications/<app>` (`Main.qml:56`) |

### 1.4 External packages

| Package | Origin | Toolkit | How it reaches the session |
|---|---|---|---|
| `grassfield-sanaga` (browser, `/usr/bin/sanaga`) | github.com/grassfieldhq/sanaga, pinned `67b0296` (0.6.0) | Rust, GTK 4, WebKitGTK 6 | A `depends` of `grassfield-desktop` (`packaging/arch/PKGBUILD:291,300`); built in `grassfield-packages`; ADR-0055 (**Proposed**, applied provisionally). Installed: `0.6.0.r204.g67b0296-1` |
| `grassfield-notes` (`/usr/bin/grassfield-notes`) | github.com/grassfieldhq/grassfield-notes, pinned `0fcc1fd` | Rust, egui (not GTK and not Qt) | The same route. Installed: `1.0.0.r40.g0fcc1fd-1` |

ADR-0055 (`docs/decisions/ADR-0055-bundled-apps.md:10-13`) records an owner-approved exception: Sanaga keeps its own Apple
device names. Sanaga is the only GTK 4 app Grassfield ships, so its look is part of the toolkit audit.

### 1.5 System dialogs, safe mode and updates

| Component | Path | Process | Spec, ADR, R12 |
|---|---|---|---|
| Polkit sheet | `shell/security/polkit/` (`AuthAgent.qml`, `AuthDialog.qml`, `AuthDialogModel.qml`) | security | `docs/specs/security.md`; ADR-0010, ADR-0041 S3. **R12** |
| Secret sheets | `shell/security/secret/` (`SecretAgent.qml`, `SecretSheet.qml`, `PrompterClient.qml`); `bridges/prompter/` | security, prompter | `docs/specs/security.md`, `security-images.md`. **R12** |
| Safe mode | `shell/security/safemode/`; `packaging/systemd/grassfield-shell-failed.service` | security | `docs/specs/security.md:1765,2044`. **R12** |
| Portal panels (Open/Save, Choose Application, Print, permission alert) | `apps/portal/src/` | portal | `docs/specs/system-dialogs.md`; ADR-0035, ADR-0072 (**Proposed**) |
| Update helper | `packaging/pacman/grassfield-update-helper`, `grassfield-update-sudo`, `49-grassfield-update.rules`, `org.grassfield.packages.policy`, `grassfield-channel-*`, `grassfield-hold-helper` | root through polkit | `docs/specs/updates.md`; ADR-0033, ADR-0050. **R12** |
| Update runner and check | `packaging/bin/grassfield-update-run`, `grassfield-update-check`, `grassfield-pacman-watch` (path unit); `shell/services/SoftwareUpdate.qml`; Settings › Updates | user | `docs/specs/updates.md` |
| Diagnostic report | `packaging/bin/grassfield-report` (Python stdlib) | user | ADR-0053 |

### 1.6 The compositor plugin

`compositor/src/` and its testable core `compositor/src/core/` (30,653 lines; 31 gtest suites in `compositor/tests/`).

- **Required at load:** the IPC (`Ipc.cpp`) and capture privacy (`CapturePrivacy.cpp`). Capture privacy keeps protected
  surfaces out of captures and is not a capability (`main.cpp:406-409`).
- **Optional features:** each one drops only its own capability when it fails (`main.cpp:410-512`).

| Feature | File |
|---|---|
| minimize | `Minimize.cpp` |
| overview | `Overview.cpp`, `WindowTransform.cpp` |
| appmenu | `AppmenuServer.cpp` |
| desktop-focus | `DesktopFocus.cpp` |
| stages, the Plateaus (behind a flag) | `Stages.cpp` |
| overview-focus | `OverviewFocus.cpp` |
| cursor-refresh | `CursorRefresh.cpp` |
| layer-pointer | `LayerPointer.cpp` |
| client-chrome | `ClientChrome.cpp` |
| frame-times (the P3 probe) | `FrameProbe.cpp`, `core/FrameLog` |
| top clamp | `TopClamp.cpp` |
| tiling-arrange | `Tiling.cpp` |
| toplevel-drag | `ToplevelDrag.cpp` |
| monitor-reapply | `MonitorReapply.cpp` |
| monitor-presented | `MonitorPresented.cpp` |

- **Drawn by the plugin:** titlebars and the capsule (`Titlebar.cpp`), the active window's horizon line (`WindowRim.cpp`),
  window shadows (`WindowShadow.cpp`, ADR-0076, **Proposed**), deferred focus (`DeferredFocus.cpp`) and layer surfaces
  (`Surfaces.cpp`).
- **Unload:** tears features down in order (`main.cpp:290-321`) and posts "withdrawn" last, so the shell falls back.
- **ABI compatibility:** `compositor/src/HyprCompat.hpp`.

### 1.7 Mismatches found between the docs and the tree

| # | Mismatch | Evidence |
|---|---|---|
| M1 | The shell unit says it hosts the polkit agent; the agent runs in the security process | `packaging/systemd/grassfield-shell.service:2` against `shell/shell.qml:121` and `shell/security/host/SheetHost.qml:47` |
| M2 | Two specs say "Nothing here is built", yet the code exists (`shell/capture/` 3,015 lines, `apps/screenshot/`, `shell/search/CommandStore.qml`, `BuiltinCommands.qml`). command-palette.md's own later status lines describe built parts | `docs/specs/capture-suite.md:3`, `docs/specs/command-palette.md:3` against `command-palette.md:236,255` |
| M3 | The gate table says P4 has no tool; a tool exists | `docs/testing/gates.md:27` against `scripts/gates/p4-search-latency.sh` |
| M4 | The `gate-frames` recipe says "while the Dock magnifies". Magnification was retired in lot 4; the script sweeps the horizon-line hover | `justfile:279` against `scripts/gates/frame-pacing.sh:2-13` and `docs/design-system.md` § 15 |
| M5 | The matrix doc counts 19 scenarios and omits `ongoing-capsule`; there are 20 | `docs/testing/visual.md:200,206-210` against `tests/visual/scenarios/` |
| M6 | `docs/compat.md` is dated 2026-10-17 (Omarchy 4.0.4, Hyprland 0.56.2, kernel 7.2.5) and still says Hyprland 0.57.2 "runtime NOT VERIFIED". The machine runs Omarchy 4.6.0 and Hyprland 0.57.2, and the rc14 notes report nested runs on 0.57.2 | `docs/compat.md:8-20` against `docs/release/1.0.0-rc14-notes.md:34` |
| M7 | ADRs still **Proposed** but built and shipped: 0055, 0062, 0066, 0067, 0071 (R12), 0072, 0073, 0075, 0076 | the Status line of each ADR |
| M8 | The finish standard claims third-party coverage of "Qt 5 and 6, Electron and Chromium, Firefox". No Qt 5 mechanism exists, and Firefox is unverified and not installed | `docs/design-system.md:1445` against `packaging/qt-platform-theme/CMakeLists.txt:14` (Qt 6 only) and `config/hypr/grassfield/windows.lua:48-49` |
| M9 | The Qt palette's Window role: ADR-0054's amendment says `groupFill`; the code uses `windowBackground` (as Q-48 decided) | `docs/decisions/ADR-0054-qt-platform-theme.md:182` against `packaging/qt-platform-theme/src/QtPaletteTokens.hpp:12-13` |
| M10 | Superseded ADR text not edited in place: ADR-0003 still lists the Apple-name font aliases removed by R-4.6.2; ADR-0035 says "the radii stay GTK's"; ADR-0015 says Grassfield never writes `gtk.css` | `ADR-0003:27-31`, `ADR-0035:1346`, `ADR-0015:905` against `packaging/fontconfig/fonts.conf`, `ui/tools/gen-gtk-themes.py:46-48`, `ADR-0035:3635` |
| M11 | The dconf font file says only icon-theme is locked; `locks/` also holds cursor and window-buttons | `packaging/dconf/grassfield.d/10-fonts.conf:1` against `packaging/dconf/grassfield.d/locks/` |
| M12 | The finish plan's § 2 snapshot (43 fixed, 7 partial, 15 deferred, 8 not verified, 1 prepared) disagrees with the audit's updated § 9.1 (63 fixed, 8 not verified, 2 partial, 1 prepared) | `docs/testing/finish-plan-2026-12-12.md:44-46` against `docs/testing/ui-audit-2026-12-12.md:568-648` |
| M13 | The brief cites `docs/audits/`, which is not in the tree. In the main checkout it is a symlink to `grassfield-internal/docs/audits` (private) | `ls -la docs/` in the main checkout |
| M14 | The installed system is not the audited tree: `grassfield-desktop`, `grassfield-compositor` and their siblings are `1.0.0rc11-1` and `/usr/share/grassfield/VERSION` says `1.0.0-rc11` | `pacman -Q`, read 2026-12-13 |

Every component the brief names exists in the tree. The capture suite and the command palette exist despite their specs
(M2).

---

## 2. Design system

- **Where it lives.**
  - The rules: `docs/design-system.md` (1,501 lines).
  - The values: `ui/tokens/tokens.json` (2,343 lines). Every token carries a `value` and a `source`.
  - The token file the code uses is `ui/Grassfield/Ui/Tokens.qml`, generated by `ui/tools/gen-tokens.py`.
  - `ui/tokens/design-tokens.json` is a second token file, also with value and source.
  - The library: `ui/Grassfield/Ui/` (120 entries), with a `QtQuick.Controls` style in `ui/Grassfield/*.qml`.
  - The public API changelog: `docs/specs/ui-api.md`, checked by `tests/ci/ui_api.py`.
- **Token families** (top level of `tokens.json`, with entry counts).
  - Primitives: `color` (8 groups), `typography` 37, `spacing` 6, `radius` 16, `opacity` 12, `shadow` 15, `motion` 21,
    `material` 22, `mist` 53, `horizon` 8, `sprout` 1, `density` 4, `selection`, `drop`, `cursor` 12, `gtk` 1.
  - Component families: `menubar` 27, `dock` 85, `menu` 17, `control` 84, `panel` 35, `toolbar` 13, `quicksettings` 24,
    `notification` 36, `osd` 13, `search` 44, `lock` 32, `boot` 13, `saver` 13, `overview` 45, `switcher` 15, `widget` 35,
    `desktopIcon` 20, `window` 59, `titlebar` 17, `plateaus` 22, `tiling` 43, `ongoing` 12, `wallpaper` 37, `artwork` 46,
    `iconMode` 81.
  - App families: `settings` 285, `files` 208, `store` 138, `preview` 47, `screenshot` 31, `capture` 45, `activity` 40,
    `memos` 32, `softwareUpdate` 20.
- **Highland Mist** (`docs/design-system.md` § 4).
  - Recipe (§ 4.1): tint `#E8F1E6` / `#17221C`; blur 28 px, Light Mist 18 px; saturation 1.15; screen-fixed grain at about 2 %;
    1 px rim and 1 px edge.
  - Levels (§ 4.2): Opaque (= Reduce Transparency, alpha 0.97, no blur, no grain), Mist, Light Mist (×0.78, 18 px).
    Increase Contrast turns the grain off, adds 0.12 alpha and doubles the edge.
  - Classes (§ 4.3), tokens `mist.class*`: menu bar, Dock, sidebar, panel/sheet/popover/Quick Settings, menu,
    notification/Le Fil, overlay, lock.
  - Time of day (§ 4.5, ADR-0075 **Proposed**): four phase tints.
  - Implementation (§ 4.4): `Material.qml` and `MistGrain.qml` in the library. Blur profiles are Full (3 passes),
    Balanced (2) and Reduced (no blur).
  - Hyprland blur: `size = 18, passes = 3` (`config/hypr/grassfield/looknfeel.lua:74-77`). The shell pushes size and passes
    at run time (`shell/platform/Compositor.qml:486,551-556`).
- **Typography** (§ 5).
  - Fraunces for headings and the clock only: 44, 34, 26, clock 96. Inter for Title 15/600, Headline 13/600, Body 13/400,
    Callout 12 and Caption 11. Inter Display from 20 px.
  - Line-height tokens per role. Fraunces is bundled as `ui/Grassfield/Ui/fonts/Fraunces-VF.ttf`.
- **Motion** (§ 8).
  - Durations: `motion.fast` 120, `normal` 220, `slow` 350, `panel` 650, `reducedMax` 100.
  - Curves: Standard, Panel, Enter, Exit, Sprout.
  - Gesture tokens: sprout, fold, restore, overviewStagger, overviewOpen, alertFrom.
  - Each gesture's Reduce Motion form is a fade of at most 100 ms (the table in § 8).
  - Retargeting follows ADR-0059.
- **Components** (§ 12, 22 subsections).
  - Window and titlebar, horizon line, capsule, Dock, menu bar, menus, buttons and controls, fields, sidebars and toolbars,
    sheets, alerts and popovers, notifications and Le Fil, Quick Settings, Overview, Plateaux, Apps panel, lock and login,
    first run and What's New, desktop, drop target, states, section header.
  - The library has one implementation per role: `Button`, `ToolButton`, `CapsuleButton`, `TextField`, `SearchField`,
    `PasswordField`, `SegmentedControl`, `ToolbarGroup`, `Popover`, `PopupMenu`/`MenuPopup`, `Sheet`, `AlertFrame`,
    `SectionHeader`, `SidebarRow`, `SelectionRing`, `FocusRing`, `CloseGlyph`, `HorizonProgress`, `HorizonPager`,
    `StateMessage`, `UnifiedToolbar`, `WindowControls`, `PixelGrid.js`, `SproutScale`/`SproutPath.js` and others.
- **Finish standard** (§ 16): criteria by layer (§ 16.1), the declaration process (§ 16.2) and per-surface status (§ 16.3).
  Status is summarised in section 6.
- **Automated design checks.**

  | Check | What it enforces | Where |
  |---|---|---|
  | `just check-literals` | No literal design value in QML (`qml_literals.py`); motion curves (`motion_curves.py`); retargetable animations (`retarget.py`, ADR-0059); token references to primitives (`token_primitives.py`); shared rings (`rings.py`), drop rings (`drop_rings.py`), pixel grid (`pixel_grid.py`, ADR-0073), shared components (`components.py`), buttons (`buttons.py`), line heights (`line_heights.py`), type roles and Fraunces confinement (`type_roles.py`) | `justfile:132-156`, `tests/ci/*.py` |
  | `just check-contrast` | A2 roles (`tests/visual/test_contrast_tokens.py`, `contrast-roles.json`); D1a provenance (`test_token_provenance.py`); D1a scan (`scripts/dev/d1a-scan`, `tests/visual/d1a-reference.json`) | `justfile:118-121` |
  | Names | No Apple product names in visible strings (`tests/ci/ui_names.py`) | `justfile:76-77` |
  | Icons | Stroke grid (`tests/ci/icon_strokes.py`) | `tests/inventory.json` |
  | Third-party theme generators | `tests/ci/gtk_themes.py`, `tests/ci/kde_colors.py` (offline); rendering under Xvfb in `tests/integration/gtk_themes.sh` | `scripts/dev/test.sh:445-449` |
  | Pixel grid and material units | `tests/unit/tst_pixelgrid.qml` (1, 1.25, 2), `tst_glassclasses.qml`, `tst_mist.qml`, `tst_mistphase.qml`, `tst_textsizelayout` | headless layer |
  | Contracts | `gfc_parity.py` (shell to plugin IPC, ADR-0007) and `ui_api.py` | `just check-contracts` |
  | Live contrast | `just contrast` (5 worst-case wallpapers × light/dark × transparency; nested) and `just test-icons` (icon modes) | `justfile:235,212` |

---

## 3. Toolkit integration

The central mechanism is a Settings portal backend, `grassfield-portal-settings`.

- Routing: `packaging/xdg/xdg-desktop-portal/hyprland-portals.conf:24`,
  `org.freedesktop.impl.portal.Settings=grassfield-settings;gtk`. Grassfield answers first; `x-d-p-gtk` answers every key
  Grassfield does not.
- `org.freedesktop.appearance`: color-scheme, accent-color, contrast and reduced-motion.
- `org.gnome.desktop.interface`: gtk-theme `Grassfield-<accent>[-hc][-dark]`, color-scheme, enable-animations, cursor-theme,
  cursor-size and text-scaling-factor.
- `org.gnome.desktop.wm.preferences`: button-layout.
- Sources: `apps/portal-settings/src/settingsbackend.cpp:182-203`, `portalvalues.h:4-24,113-117`.
- Governed by ADR-0035 D-8 and amendment Q-26 (`docs/decisions/ADR-0035-system-dialogs.md:1318-1380,3618-3645`).
- Fonts and icons are not served by this backend: `x-d-p-gtk` reads them from the session's dconf.

| Toolkit | Mechanism and files | ADR | Themed | Left to the toolkit, or admitted gaps |
|---|---|---|---|---|
| GTK 3 | dconf profile (`packaging/uwsm/env-grassfield:59-66`, `packaging/dconf/profile`, `grassfield.d/00-icons.conf`, `10-fonts.conf`, `20-window-buttons.conf`, `30-sounds.conf`, `40-cursor.conf`, `locks/`); `GTK_USE_PORTAL=1` (`env-grassfield:97-114`); 36 CSS themes from `ui/tools/gen-gtk-themes.py` | ADR-0017, ADR-0035 | Accent, selection, grounds (`windowBackground`, `groupFill`; Q-48), focus ring, title buttons as the capsule, light/dark/HC, icon theme, cursor, Inter 9.75 with grayscale AA, button layout | Layout and metrics come from Adwaita/Default; `x-d-p-gtk`'s own dialogs follow the user's GTK theme (ADR-0035:1357-1359); the highlight colour is not followed (`gen-gtk-themes.py:37-38`); monospace is the user's |
| GTK 4 / libadwaita | GTK 4 reads the portal through `GDK_DEBUG=portals` (`env-grassfield`); libadwaita gets a per-accent sheet linked as `~/.config/gtk-4.0/gtk.css` to `$XDG_RUNTIME_DIR/grassfield-libadwaita/gtk.css` (`packaging/bin/grassfield-portal-config:53-70`, `apps/portal-settings/src/libadwaitasheet.cpp:5-40`); `GTK_THEME` is never set | ADR-0035 Q-26 | The same as GTK 3, plus libadwaita's accent and appearance | A running libadwaita app takes a new accent only when it restarts (ADR-0035:3634-3635); a user's own `gtk.css` is never replaced, so libadwaita stays unthemed for that user (`grassfield-portal-config:66`); "not yet on Hyprland or at 1.25" (`docs/design-system.md:1494`) |
| Qt 6 | Platform theme plugin `grassfield` (`packaging/qt-platform-theme/src/GrassfieldThemePlugin.cpp`), active only when `QT_QPA_PLATFORMTHEME=xdgdesktopportal` (:374). It wraps Qt's gtk3 theme (:377) and takes its palette from the tokens (`QtPaletteTokens.hpp`), live from the portal. `config/hypr/grassfield/qttheme.lua:57-82` picks `xdgdesktopportal` only when the plugin's Qt stamp matches the installed Qt, and `gtk3` otherwise. Apps started by the shell get the choice through `GRASSFIELD_APPS_QT_QPA_PLATFORMTHEME` (`shell/services/Apps.qml:239-240`) | ADR-0054 | Palette (light/dark/accent, live); fonts, icons, dialogs and hints are gtk3's | Qt bundled in a Flatpak or an AppImage does not load the plugin (ADR-0054:86-87); `-platformtheme xdgdesktopportal` gets Fusion (:85); LibreOffice on qt6 (`SAL_USE_VCLPLUGIN=qt6`, `env-grassfield:45-47`) is visually unverified (:163-164); the Qt stamp must match after every Qt update |
| KDE colour schemes | `KDE_COLOR_SCHEME_PATH` names one of 36 schemes from `ui/tools/gen-kde-colors.py`, installed in `/usr/share/grassfield/color-schemes`; `kdeglobals` is never read or written | ADR-0054:204-206 | KColorScheme apps (live, through the plugin) | Breeze widget style metrics |
| Qt 5 | None. No plugin is built (`packaging/qt-platform-theme/CMakeLists.txt:14`, Qt 6 only), no qt5ct, no Kvantum | none | Nothing | Everything; no limitation is written down (M8). `qt5-base` is not installed on this machine |
| Chromium | Session-only wrapper `packaging/session-bin/chromium`: seeds a new profile with `extensions.theme.system_theme 1` and `custom_chrome_frame true`, masks Omarchy's `BrowserThemeColor` policy with `bwrap --ro-bind /dev/null` and restores the frame flag while the browser is closed. No managed policy is shipped since rc7 (`packaging/arch/PKGBUILD:324-325`). Chrome gets a replacement entry, `packaging/xdg/applications/google-chrome.desktop` | Q-43 (`docs/cahier-des-charges.md:561`); P9c (`docs/specs/compositor.md:1862`) | Light/dark and accent from the portal; the GTK appearance; Chromium's own frame with the capsule in the tab strip | A `color.json` written while the browser runs shows until restart; a title-bar change for an open window is not followed; Omarchy's colour step is refused (`docs/compat.md:93`); title buttons unchecked (`design-system.md:1494`). The owner's Chromium check is listed for rc14 (`docs/release/1.0.0-rc14-notes.md:52-53`). `apps/chromecaps.h` is unrelated: it reads the plugin's capabilities |
| Electron, Firefox | No specific mechanism: they inherit the portal's color-scheme, fontconfig, icons and cursor. Electron apps (Obsidian) are on the S1b decoration rule list (`config/hypr/grassfield/windows.lua:37-41`) | none | color-scheme | Firefox is "NOT VERIFIED" (`windows.lua:48-49`) and not installed here |
| Cursors | `config/hypr/grassfield/cursor.lua:72-75` (`HYPRCURSOR_*`, `XCURSOR_*`, theme `grassfield-cursors`, size 24); `sync_gsettings_theme=false` (`session.lua:165-171`); dconf lock `40-cursor.conf`; the portal serves the live theme and its `-still` twin; `shell/platform/PointerTheme.qml`, `Pointer.qml`; build `branding/cursors/build.sh` | ADR-0014 (amendment :112-146) | Theme, size and accessibility colours | Running apps keep their size (ADR-0014:86); running XCursor clients keep the moving theme (:131-132); hashed Qt/KDE cursor names are not covered (:142) |
| Fonts | `packaging/fontconfig/fonts.conf` through `FONTCONFIG_FILE` (`env-grassfield:73-75`): Inter for sans-serif, sans and system-ui; Inter Display from 20 px; grayscale AA and slight hinting; a user hook loads last | ADR-0003, ADR-0068 (R-4.6.2), ADR-0069 | Sans families | monospace, serif, Helvetica and Arial are untouched; a missing named family falls to Liberation Sans through Omarchy (`fonts.conf:47-48`); Fraunces is not offered to other toolkits (ADR-0069:31) |

### How an appearance change propagates

1. Settings writes `appearance` in `grassfield.json`.
2. `grassfield-portal-settings` watches the file (`settingsbackend.cpp:138-143`). For Auto it re-checks every whole minute
   (`apps/autoappearance.h:127-162`). It then emits `SettingChanged`.
3. GTK 3, GTK 4, the Qt plugin and Chromium follow live. A running libadwaita app follows the colour scheme; a new accent
   needs a restart.
4. Separately, `shell/services/TerminalTheme.qml` runs `packaging/bin/grassfield-terminal-theme` (Omarchy's
   `omarchy-theme-set`).

### Tests that exist

- `tests/shell/`: `dconf_profile.sh`, `fontconfig_session.sh`, `browser_session.sh`, `qt_platform_theme.sh`,
  `cursor_env.sh`, `cursors.sh`, `icon_theme.sh`, `terminal_theme.sh`, `auto_appearance_tokens.sh`.
- `tests/integration/`: `portal_settings.sh`, `gtk_themes.sh` (Xvfb), `qt_platform_theme.sh`.
- `tests/unit/portal-settings/tst_portalvalues.cpp`.
- `tests/compositor/`: `chromium_frame.sh`, `third_party_chrome.sh`, `frameless_chrome.sh`, `gtk_lights.sh`, `decorations.sh`.

---

## 4. Performance instrumentation

### 4.1 Gates

Exit codes: 0 PASS, 1 FAIL, 2 INCONCLUSIVE (`docs/testing/gates.md:4`). Thresholds come from ADR-0006 (as amended
2026-11-19 and by Q-57).

| Gate | Command (bare) | Measures and how | Threshold | Nested or real |
|---|---|---|---|---|
| P1 idle CPU | `just gate-idle --real [--baseline-pid PID]` or `--nested` → `scripts/gates/idle-cpu.sh` | utime + stime from `/proc/<pid>/stat` of the shell and the menu bridge, every 10 s for 600 s | ≤ baseline + 0.5 pt of one core | PASS only `--real` over 600 s; nested prints "PROXY, NOT VERIFIED" |
| P2 memory | `just gate-rss --real --baseline-mb 458` (or `--nested`) → `scripts/gates/rss.sh` | VmRSS and PSS of the shell plus the security process | ≤ 458 + 150 = 608 MB | both; ADR-0006 measures memory nested |
| P3 frames | `just gate-frames [--real\|--nested\|--proxy] [dock\|overview\|apps\|all] [N]` → `scripts/gates/frame-pacing.sh`, judged by `frame_pacing.py` | `tests/tools/presentprobe` (a 1×1 layer surface recording `wp_presentation` feedback) over windows of the request + token duration + 100 ms; the Dock is swept by pointer | ≥ 95 % of frames within 1.2 refresh periods | PASS only `--real`; nested is "NOT VERIFIED", because a headless output has no real scanout; `--proxy` (render timing) never PASSes |
| P3s signature gestures | `just gate-frames --real overview` | the same judge at `--signature-share 99` | ≥ 99 % | real only; the desktop-switch, Sprout and resize scenarios are not written (`gates.md:13`) |
| P4 search | `scripts/gates/p4-search-latency.sh` (no recipe) | plocate on a 100k fixture (proxy), or the shell's "search keystroke->results" log line | files ≤ 300 ms, apps ≤ 50 ms | proxy only; listed as "no tool" (M3) |
| P5 startup | `just gate-startup [--boots N]` → `scripts/gates/session-start.sh`, `session_start.py` | from the uwsm start line in the user journal to `grassfield-shell: usable` (`shell/platform/Usable.qml:49`) | ≤ 2 s | real journal only (the sandbox cannot read it) |
| R1 restart | `scripts/gates/r1-restart.sh [--journal\|--nested]` | exit to "started" | ≤ 3 s | journal; nested is a proxy |
| C1 soak | `tests/compositor/soak.sh [seconds] [stages]` | scripted titlebar churn; RSS slope after a 300 s warm-up; shell PID, core dumps and log exceptions | ≤ 10 MB/h; gate run 8 h (default 3,600 s) | nested only (refuses the live instance, `soak.sh:76-77`) |
| Q1 lint | `just check` (qmllint, `scripts/dev/tidy.sh`) | warnings | 0 | offline |
| Q3 coverage | `just coverage` → `scripts/gates/coverage.sh` | gcov of `compositor/src/core` and the menu-bridge logic | ≥ 70 % | offline |
| Others | `just gate-version --nested\|--installed` (GF-013), `just gate-rc` (docker, rc toolkit), `just release-check`, `just ci`, `scripts/gates/vm-drill.sh`; `just gate NAME CMD` writes `.dev/gate-runs/` and `just gate-archive` copies to `docs/testing/runs/` | | | |

### 4.2 Latest recorded runs (prior claims, to re-verify)

- **Archive.** `docs/testing/runs/` holds a single run: D1a PASS on 2026-12-03 (`runs/20261203T005853Z-d1a.md:13`).
  No P or C run is archived in the repository.
- **P1.** Never PASSed on the real session.
  - STATE gate table "as of 2026-10-24": NOT VERIFIED (STATE:230).
  - The GF-040 amendment measured 0.25-0.33 % of one core (ADR-0006:57).
- **P2.**
  - PASS on the real rc7 session, 2026-11-09: shell 462 MB + security 99 MB = 562 MB (STATE:914-922).
  - The headless-sway proxy of 2026-12-01 gave 412 MB with 1 output and **790-824 MB with 3 outputs**, growing on every
    plug/unplug cycle (790 → 807 MB) (`docs/testing/gates.md:52-70`). It is a proxy on llvmpipe, not the gate.
  - rc14: not verified (`docs/release/1.0.0-rc14-notes.md:56-57`).
- **P3.** Never run `--real` ("Open: the owner's first real-session run", ADR-0006:116-118).
  - Last recorded nested run, 2026-10-24 (STATE:232): Overview open 95-100 %, Launchpad 97.6-100 %, Dock 96.5 %,
    **Overview close 41.9-82.1 %, FAIL**.
  - Later and undated: overview-close with no window at 70.6 % (STATE:7385).
  - rc10 and rc14 list P3 as not verified (`rc10-notes:38`, `rc14-notes:56-57`).
- **P5.** Never verified (STATE:234, rc14-notes:57).
- **C1.** The 8 h run was never done. Shorter soaks:
  - 1,260 s PASS around 2026-10-19
  - 600 s harness error on 2026-10-30
  - 900 s PASS, undated
  - "soak FAIL (load 31)" on 2026-11-09 (STATE:91,99,927,2633-2636,5997)
  - rc13 and rc14 notes: not run.
- **Q1.** rc14: qmllint over 1,075 files with 0 warnings; tidy over 85 files with 0 findings (rc14-notes:31-32).
- **Q3.** NOT VERIFIED (STATE:237).

### 4.3 Frame timing, report and latency instrumentation

- **Presentation timestamps.**
  - Plugin probe: `compositor/src/FrameProbe.cpp`, `core/FrameLog.{hpp,cpp}`, on `CMonitor` presented events.
  - Read through `hyprctl grassfield-frames` and `grassfield-frames-start` (feature `frame-times`; off while locked).
    `hyprctl grassfield-presented` comes from `MonitorPresented`.
  - Consumers: `tests/visual/presented-frames.sh`, `overview-frames.sh`, `frame-stats.py`, `frame-attribution.py`,
    `animation-windows.py`, `apps-frames.py`.
  - Gate probe: `tests/tools/presentprobe/`, tested offline by `tests/shell/frame_pacing_probe.sh`.
  - Other tools: `tests/tools/framepulse`, `tests/tools/sampcost`.
- **Render timing.** `scripts/dev/nested-up.sh --render-timing` and `scripts/dev/shell-run.sh` (QSG render timing).
- **Diagnostic report.** `packaging/bin/grassfield-report` (ADR-0053, Python) collects:
  - versions and plugin status
  - displays and audio
  - unit states and `CPUUsageNSec`
  - Quickshell memory and threads, memory pressure
  - core dumps and OOM lines
  - journals, redacted

  It collects no frame or latency data.
- **Per-interaction latency.** Log lines in the journal:

  | Location | What it logs |
  |---|---|
  | `shell/search/Search.qml:477` | "search keystroke->results" |
  | `shell/search/Search.qml:553` | the files merge |
  | `shell/search/SearchPanel.qml:198` | "search open->visible" |
  | `shell/apps/AppsController.qml:167-168` | Apps search; over 16 ms, or every time with `GRASSFIELD_APPS_TRACE` |
  | `shell/apps/AppsWindow.qml:141` | "apps open->visible" |
  | `shell/services/Journal.qml:18-22` | "shown/hidden <surface> <ms>" |
  | `shell/dock/Dock.qml:2295,2614` | attention and launch |
  | `apps/preview/src/main.cpp:139` | `TIMING first-frame`, with `GRASSFIELD_PREVIEW_TIMING` |
  | `apps/portal/src/requesthost.cpp:313` | "panel shown in N ms" |
  | `apps/files/src/foldermodel.cpp` | list, search and sort timings (qCDebug) |
  | `scripts/dev/notify-latency.sh` | notification latency |

  Not instrumented: menu open, Quick Settings open, Settings pane switch, app launch to first frame (except the Viewer),
  window resize and desktop switch.
- **Nested or real.**

  | Where | What runs |
  |---|---|
  | Nested session | P2 (`--nested`); the frame tools and P3 (`--nested`) as **non-verdict** measurements on a headless output; C1; P4 proxy; R1 proxy; version agreement |
  | Offline | Q1 and Q3 |
  | Real session only (owner) | P1, P3 and P3s verdicts, P5, R1 `--journal`, `grassfield-report` on the live session |

---

## 5. Tests

### 5.1 Inventory

`tests/inventory.json` declares 5 layers and lists 967 tests:

| Layer | Count | Main places |
|---|---|---|
| data | 30 | `tests/shell` 21, `tests/security` 8, `tests/integration` 1 |
| logic | 330 | `tests/unit` 134 (gtest), `tests/shell` 103, `tests/ci` 32, `compositor/tests` 31, `tests/integration` 11, other 19 |
| headless | 429 | `tests/unit` 267 (`tst_*.qml`), `tests/shell` 101, `tests/security` 45, `tests/integration` 13, `tests/apps` 2, other 1 |
| nested | 108 | `tests/compositor` 38, `tests/visual` 36, `tests/shell` 15, `tests/security` 7, `scripts/gates` 6, `tests/apps` 3, `tests/integration` 3 |
| visual | 70 | `tests/visual` 66 (20 of them scenarios), `tests/apps` 4 |

`tests/unit` holds 276 `tst_*` files.

### 5.2 CI

`.github/workflows/ci.yml` is one job for pull requests and pushes to `main`.

- It runs a matrix of 7 parts in `archlinux:latest`: `checks`, `headless`, `scripts` (data and logic without gtest), and
  `gtest-0` to `gtest-3`.
- Checks: `just check` when `compositor/` changed, `just check-quick` otherwise.
- Tests: `just test` for the data, logic and headless layers only. **The nested and visual layers never run in CI**
  (`ci.yml:5-8`).
- The CI toolchain is "the Hyprland 0.56.2 stack from the Arch archive, Omarchy's Quickshell 0.3.2.r7" (`ci.yml:2-3`).
  It does not test 0.57.2, the version this machine and Omarchy 4.6 run.

### 5.3 Visual harness

- **`just shot NAME`** (`scripts/dev/shot.sh`) runs grim on the nested output (default `GF-REF`) and writes
  `.dev/shots/NAME.png`. `--cursor` paints the pointer.
- **Nested reference output.** `config/hypr/dev.lua:55-69` makes a headless `GF-REF` at `1920x1080@60`. Its scale comes from
  `GRASSFIELD_REF_SCALE`, which `scripts/dev/nested-up.sh --ref-scale` sets. The scale is one of 1, 1.25, 1.5, 1.75 or 2;
  any other value falls back to 1 (`dev.lua:59-60`).
- **`just visual`** (`tests/visual/run.sh`):
  - runs every scenario in English and French and compares it with `tests/visual/baselines/<scenario>.<lang>.png`;
  - flags: `--update` (writes candidates to `.dev/visual/candidates/`), `--determinism`, `--only`, `--lang`, `--keep`;
  - a regression is more than 150 px differing at fuzz 2 %;
  - the lock scenario runs last.
- **No approved baselines exist.** `tests/visual/baselines/` is absent and `git ls-files` finds none. Every `just visual`
  run therefore fails with "no approved baseline" (`run.sh:135-137`), and no visual regression can fail a test
  (`docs/testing/visual.md:182-183`).
- **`tests/visual/matrix.sh`** writes the finish-matrix candidates to `.dev/visual/matrix/<scale>-<appearance>-<rt>/`. Its
  axes:
  - `--scales`, default `1 1.25 2`; any of the five accepted by `dev.lua` works;
  - `--appearances light dark`;
  - `--transparency normal|reduced|both`;
  - `--only`.

  Reduce Motion is always on. Increase Contrast, 1366 × 768 and motion frames are owner steps (`docs/testing/visual.md:193-195`).
- **Scenarios** (`tests/visual/scenarios/`, 20):
  - `appmenu`, `apps`, `audit-interact`, `audit-menus`
  - `controlcenter`, `controlcenter-detail`, `controlcenter-reopen`
  - `dock`, `files`, `lock`, `menubar`, `notificationcenter`, `ongoing-capsule`
  - `overview`, `overview-desktops`, `plateaus`
  - `search`, `settings`, `systemmenu`, `titlebar`
- **Surfaces without a scenario** (`docs/testing/visual.md:206-210`):
  - the desktop and widgets, the Switcher, the OSD, the capture toolbar, What's New
  - the Store, Activity, Memos, the Viewer and Capture
  - the portal panels and sheets, third-party apps, cursors, Software Update, boot and login
- **Other visual and nested scripts** in `tests/visual/`:
  - flows: `flow-files.sh`, `flow-inputsource.sh`, `flow-notifications.sh`, `flow-preview.sh`, `flow-quicksettings.sh`,
    `flow-search.sh`, `flow-settings.sh`, `flow-widgets.sh`
  - the Dock: 14 `dock-*` scripts
  - the wallpaper: 11 `wallpaper*` scripts
  - icon modes: 7 `icon-modes-*` scripts
  - accessibility: `a11y-lib.sh` (an AT-SPI bus on the nested private bus) and `a11y-find.py`
  - motion: `reduce-motion-compositor.sh`, `appear-once.sh`
  - contrast: `contrast.sh`

---

## 6. Prior audits and known limitations

Every item in this section is a **prior claim**. The next stages re-verify each one.

### 6.1 Audits

| Audit | Date, scope | Status (prior claim) |
|---|---|---|
| `docs/testing/ui-audit-2026-12-09.md` | rc11 (`e0ba161`), read from code, about 150 rows; 15 priorities plus 10 from the 2026-12-10 second pass (§ 10.7) | Remediated as lots A to G in rc13 (`rc13-notes:3`). Not verifiable from code (:945-947): blur and grain, the plugin, corners and shadows, hover, gestures, P1-P5, Orca, sounds, cursors, drag and drop, ISO, Plymouth |
| `docs/testing/ui-audit-2026-12-12.md` (in French) | rc13 (`64e4d5d`), about 75 findings, four root causes (§ 3, listed below) | § 9.1: 63 fixed, 8 not verified (C1, O8, O9, O11, O12, M3, K16, T10), 2 partial (O5, T9), 1 prepared (D5). § 9.2 lists what no audit has covered. § 9.3 lists the owner's ten on-screen checks |
| `docs/testing/finish-plan-2026-12-12.md` | milestones J0-J7 | "proposition, nothing started" (:3), stale against § 9.1 (M12). J7 requires P1, P2, P3 and P5 on the real session, plus C1, Q1 and Q3 (:179) |
| `docs/testing/f1-reference-gaps.md` | 2026-10-18 | History; F1 retired on 2026-12-02 |
| `docs/testing/user-reported-regressions.md` | URR-001 to URR-057 | 51 fixed in source, 2 open (URR-045, the share preview is white, high; URR-057, low), 2 accepted limitations (URR-028, URR-044), 1 not reproduced, 1 duplicate |
| `docs/design-system.md` § 16.3 | status dated 2026-12-09, updated 2026-12-12 | "No surface is declared finished yet" (:1460); the matrix captures were not made (:1456) |
| `grassfield-internal/docs/audits/` (private) | GF-AUDIT-001 `final-1.0/` (2026-10-23, code 0.4.0), `rc7-2026-11-08/`, topic audits of October and November | Historical. The final-1.0 verdict was written with C1 pending and nested-only evidence (`final-1.0/16-final-release-verdict.md:1-25`) |

The four root causes of the 2026-12-12 audit (§ 3):

- **C1.** The shell layers' blur rule blurs every pixel above 1 % alpha (`config/hypr/grassfield/windows.lua:142`,
  `ignore_alpha = 0.01`). Status: not verified, deferred.
- **C2.** At 1.25, hairlines were computed with a pixel ratio of 2. Fixed in #69, not verified on screen.
- **C3.** The blur is binary while the Mist fades.
- **C4.** Third-party apps do not have the grounds of Grassfield's apps.

The 2026-12-12 audit (§ 9.2) lists what no audit has covered:
- on-screen rendering;
- scales 1.5 and 1.75, and a window moving between a screen at 1 and one at 1.25;
- XWayland apps at a fractional scale;
- measured motion ("P3 was used by no audit");
- Orca, end-to-end keyboard use, colour-blindness simulation;
- preference combinations;
- extreme content;
- colour management;
- touch.

### 6.2 "Not verified" in the release notes (prior claims)

| Notes | Not verified |
|---|---|
| `1.0.0-rc10-notes.md:37-39` | Lock and compositor scenarios, P3, Orca, `just shot` captures, the Hyprland 0.57 build path, makepkg from the tag. Owner hardware lock gates L1, L2 and L4 (:20-23) |
| `1.0.0-rc11-notes.md:29-31` | A greetd boot, the greeter as the `greeter` user, logind reboot and power-off from the greeter, the splash, Hyprland 0.57, the full `just test` |
| `1.0.0-rc12-notes.md:29-33` | A real polkit update on Omarchy 4.6, Google Chrome, the full `just test`. `check-upstream` fails: no drift lock names Omarchy 4.6.0 |
| `1.0.0-rc13-notes.md:57-65` | Environment failures (6.3); deferred_early case 5, tiling `unload`, click_focus, toplevel_drag T2. Not run: C1, the security nested set, Orca, real printing, the full `just test` |
| `1.0.0-rc14-notes.md:56-58` | gate-frames (P3 and Q-57), gate-startup, gate-rss, C1, Orca, the real session. `just check-upstream` fails on this machine |

### 6.3 Recorded environment failures (prior claims)

| Item | Claim | Evidence |
|---|---|---|
| Hyprland 0.57.2 | The minimize test's event regex and Show Desktop's event order fail on 0.57.2 ("likely cause, not verified"); decorations and minimize show only these failures in rc14 | `rc13-notes:58-63`, `rc14-notes:34-36`, STATE:354 |
| ImageMagick 7.1.2 | `magick compare` refuses `/dev/fd` inputs, so `overview.sh` passes 31/32 and "live content" fails. It passes when recomputed from the saved frames | `rc13-notes:60`, `rc14-notes:38`; `tests/compositor/overview.sh:211,379` |
| `reload_locked` sleep-desync | 2 checks fail in the test only: `IdleModel.RESUME_FIRST_CHECK_MS` heals the desync 2 s after resume, before the test looks. The fix belongs in the test (R12) | `rc14-notes:39-42`; `tests/security/reload_locked.sh:38,720-724`; ADR-0041:604-605 |
| ongoing-capsule at 1.25 | The scenario's exact `x == itemX` meets a sub-device-pixel snap (1517 against 1517.5). The capture is right; the fix belongs in the scenario | `rc14-notes:42-44`; `tests/visual/scenarios/ongoing-capsule.sh:18` |
| decorations D9 | A compositor check not yet attributed; Hyprland 0.57.2 is the likely cause | `rc13-notes:62`; `tests/compositor/decorations.sh:29,228-253` |

---

## 7. Audit test plan for the next stages

### 7.1 This machine

Values read on 2026-12-13:

| Component | Value |
|---|---|
| GPU | Intel UHD Graphics (CometLake-H GT2), `lspci` 00:02.0 |
| CPU and memory | i5-10400H, 8 threads; 30 GiB |
| Panel | eDP-1 1920×1080 at 60 Hz, scale 1.25 |
| Kernel | 7.3.6-15-omarchy |
| Omarchy, Hyprland | omarchy 4.6.0-1, hyprland 0.57.2-12 |
| Shell toolkit | quickshell 0.3.2.r7.g2b4501a-15, qt6-base 6.12.1-1 |
| GTK | gtk3 3.24.52-2, gtk4 4.24.2-1, libadwaita 1.10.0-1 |
| Browser, graphics | chromium 159.0.8154.58-2, mesa 26.3.1-3 |
| Test tools | imagemagick 7.1.2.36-2, at-spi2-core 2.62.2-1 |
| Portals | xdg-desktop-portal 1.22.1, -gtk 1.15.3, -hyprland 1.5.0 |
| Login | greetd 0.10.3 |

- **Installed Grassfield is rc11** (`grassfield-desktop`, `grassfield-compositor`, `grassfield-icons`,
  `grassfield-wallpapers`, `grassfield-login-themes`, `grassfield-store`, `grassfield-hold` = 1.0.0rc11-1). Every
  real-session measurement measures rc11 until the owner installs rc14 (M14).
- **Not installed:** `orca`, `qt5-base`, `firefox`, `google-chrome`.

### 7.2 Ground rules for every stage

- Nested commands are run **bare** (outside the sandbox), never against the live session.
- Talk to the nested compositor only through `scripts/nestctl`.
- Start apps through `scripts/dev/isolated.sh` or `vs_spawn` (`tests/visual/lib.sh:203`), never directly: a process
  inherits `GRASSFIELD_SESSION=1` and would reach the owner's live shell.
- Run at most one nested session at a time.
- Run the long jobs (`matrix.sh`, soak, `just test`) in the background.
- Each stage first checks out `main` at the audited commit in its own worktree.

### 7.3 Visual quality and consistency (nested)

1. **Offline.**
   `just check-quick`, `just check-contrast`, `just check-literals`, `python3 -I tests/ci/ui_names.py`,
   `python3 -I tests/ci/icon_strokes.py`, then `just test` (or `scripts/dev/test.sh --layer headless` for
   `tst_pixelgrid`, `tst_glassclasses`, `tst_mist*` and `tst_textsizelayout`).
2. **Scales.** For each S in 1, 1.25, 1.5, 1.75 and 2:
   `just nested-down; scripts/dev/nested-up.sh --ref-scale S`, then the 20 scenarios with
   `tests/visual/run.sh --update --lang both`.
   - To limit the load, the full matrix can run one column at a time:
     `tests/visual/matrix.sh --scales "1 1.25 1.5 1.75 2" --appearances "light dark" --transparency both`.
   - That makes 5 × 2 × 2 = 20 combinations × 20 scenarios × 2 languages.
   - Start with `--only titlebar,menubar,dock`.
3. **Surfaces with no scenario.**
   - Drive them with `vs_ipc` and `scripts/dev/pointer.sh`, then `just shot NAME`: desktop and widgets, Switcher, OSD,
     capture toolbar, What's New, Store, Activity, Memos, Viewer, Capture, the portal panels, the print sheet,
     Software Update, cursors.
   - `tests/shell/greeter_nested.sh` and `scenarios/lock.sh` cover login and lock (R12: read-only observation).
4. **Resolutions.** The nested session emulates any mode on a headless output.
   - Add one with `scripts/nestctl output create headless GF-SMALL`, then a monitor rule at 1366×768, 2560×1600 or
     3840×2160.
   - The visual.md owner step names `hyprctl` through `nestctl`. Whether `keyword monitor` applies under the Lua config on
     0.57.2 is **not verified**; the fallback is a dev-only Lua include.
   - The shots exercise layout only. A headless 4K output measures neither scanout nor a real panel's performance.
5. **Emulated mixed DPI.** Two headless outputs at different scales (GF-REF at 1, a second at 1.25 or 2). Move a window
   and a menu across them to test the ratio change of the 2026-12-12 audit (§ 9.2). This is logical-only; real mixed-DPI
   monitors cannot be tested here.
6. **States.**
   - Reduce Transparency and appearance: through `VISUAL_*` in `vs_reset`.
   - Increase Contrast has no IPC (`visual.md:193`). Stage 2 must find a scripted route (the nested session's settings file
     under `.dev/config`) or drive Settings by pointer. **Not verified.**
   - French plus Text Size 1.3 plus Dense: the § 9.2 combinations.
   - The Mist phases: `qs ipc call wallpaper …` (design-system § 16.3).
7. **Live contrast.** `just contrast` (5 wallpapers × light/dark × transparency) and `just test-icons`.
8. **On-screen checks.** The 2026-12-12 audit § 8.1 commands: the pixel ratio, the blur rule with and without
   `gf-shell-blur`, double shadows, corners. These are exactly the "not verified" C1, C2, O4, O8, O9, O11 and O12.

### 7.4 Toolkit integration (nested)

**Apps installed for testing** (`pacman -Qi` "Required By", read-only):

| Toolkit | Apps |
|---|---|
| GTK 3 | gnome-disk-utility, gparted (needs root: observe only), system-config-printer, xournalpp, localsend (Flutter on GTK 3), aether (GTK 3 with webkit2gtk-4.1), spotify (CEF), qemu-ui-gtk, `x-d-p-gtk` dialogs |
| GTK 4 / libadwaita | papers, pinta, gliff, ghostty (libadwaita); grassfield-sanaga (GTK 4, WebKitGTK 6); hyprland-preview-share-picker (GTK 4) |
| Qt 6 Widgets | obs-studio, qt6-tools apps (designer, linguist, assistant, qdbusviewer), cmake-gui, fcitx5-configtool, pinentry-qt |
| Qt 6 Quick | Omarchy's omacut, omawrite, omacalc, omasnap, omaview, monologue, hype, folio, fantasi, flowtunes, signed; moonlight-qt |
| KDE Frameworks / KColorScheme | kdenlive (KXmlGui); KIO dialogs (kio, kded6) |
| Chromium-based | chromium 159; Omarchy web apps through `omarchy-launch-webapp` (Basecamp, HEY, WhatsApp, Discord, Zoom, YouTube, Google Maps and others in `~/.local/share/applications`) |
| Electron | obsidian (electron43) |
| Other | LibreOffice 26.8 (VCL on qt6 through `SAL_USE_VCLPLUGIN`), zed (GPUI, client-side decorations), android-studio (Java/Swing on XWayland: the fractional-scale gap of § 9.2), foot, mpv, grassfield-notes (egui) |
| Missing | No Qt 5 app (`qt5-base` absent); no Firefox; no Google Chrome |

**Plan:**

1. **Offline.** `python3 -I tests/ci/gtk_themes.py`, `python3 -I tests/ci/kde_colors.py`, `tests/integration/gtk_themes.sh`
   (Xvfb), `tests/integration/portal_settings.sh`, `tests/integration/qt_platform_theme.sh`.
2. **Nested decorations.** `tests/compositor/{chromium_frame,third_party_chrome,frameless_chrome,gtk_lights,decorations}.sh`.
3. **Per app, in the nested session at 1 and 1.25.**
   - Light, dark and HC.
   - Active and inactive window.
   - Accent change while the app is running.
   - Open/Save through the portal.
   - Cursor and font.
   - Then `just shot`.

   Precondition: the portal backends must answer on the nested private bus. Whether `nested-up.sh --session-bus` starts
   `grassfield-portal-settings` and `x-d-p` there is **not verified**; stage 3 checks it first.
4. **Real session, owner.** Chromium's tab strip and capsule (Q-43, `rc14-notes:52-53`) and a libadwaita app under the real
   blur.

### 7.5 Fluidity and performance

**In the nested session.** The verdicts are not gate verdicts: a headless output has no real vblank and shares the GPU with
the owner's session.

| Measurement | Command |
|---|---|
| Frames | `just gate-frames --nested all 20` |
| Frame tools | `tests/visual/presented-frames.sh`, `overview-frames.sh`, `dock-perf.sh`, `overview-cost.sh`, `icon-modes-perf.sh`, `folder-glyph-perf.sh`, `icon-modes-switch-memory.sh` |
| Memory | `just gate-rss --nested --baseline-mb 458`, unlocked and locked, with 1 and then 3 headless outputs and plug/unplug cycles (the 2026-12-01 proxy growth) |
| Soak | `tests/compositor/soak.sh 3600`, then the 8 h gate run in the background when the machine is free |
| Search latency | `scripts/gates/p4-search-latency.sh` |
| Restart | `scripts/gates/r1-restart.sh --nested` |
| Latency lines | `journalctl`-style reads of the nested log for "open->visible", "keystroke->results" and "shown/hidden" |
| Offline gates | `just coverage` (Q3) and `just check` (Q1) |

**Real session, owner only, after installing rc14:**
- `just gate-idle --real` (600 s)
- `just gate-rss --real --baseline-mb 458`
- `just gate-frames --real all` and `just gate-frames --real overview` (P3s at 99 %)
- `just gate-startup --boots 3` after three logins
- `scripts/gates/r1-restart.sh --journal`
- `grassfield-report`

The P3s scenarios for Sprout, desktop switch and resize do not exist (`gates.md:13`). Stage 4 should write them before the
owner runs them.

### 7.6 Hardware compatibility

| Area | What can be tested here |
|---|---|
| Emulated in nested | Output count, modes and scales; hotplug (`tests/visual/desktop-hotplug.sh`, `tests/shell/display_unplug_nested.sh`, `tests/visual/dock-displays.sh`, `tests/shell/overview_two_outputs.sh`, `tests/visual/main-display.sh`); a computer without a battery (Energy pane, `tests/visual/energy-pane.sh`) |
| Owner on this laptop | Suspend and resume, lid, the real panel at 1.25, touchpad gestures, an external monitor if one is plugged (lock gates L1, L2 and L4, `rc10-notes:20-23`) |
| **Cannot be tested here** | AMD and NVIDIA GPUs (the plugin's shaders, blur and grain cost, explicit sync); real mixed-DPI monitors; 4K and HiDPI panels and high refresh rates (P3 at 120/144 Hz is only tested offline, ADR-0006:116-118); low memory (this machine has 30 GiB; a cgroup cap around the nested session would be a proxy, not verified); touchscreen and tablet; HDR, wide gamut and ICC profiles; DDC brightness on external displays |

### 7.7 Real-world scenarios

- **Nested flows.**
  - `tests/visual/flow-*.sh` (8 flows) and `just smoke-nested`.
  - `tests/shell/{show_desktop_nested,share_picker_nested,uninstall_nested,anr_nested,app_energy_nested,deferred_early}.sh`.
  - `tests/integration/{global_menus,electron_menus,screencast_restore}.sh`.
  - `tests/apps/{activity_nested,files_dt10,files_sandbox}.sh`.
- **Extreme content** (2026-12-12 audit § 9.2):
  - hundreds of notifications (`tests/tools/mutate-notifications.sh`);
  - a full Dock at 1366 × 768;
  - a folder of 10,000 files;
  - very long names, in French.
- **Updates.** Software Update and the What's New first run on rc14 over rc11. Real packages are an owner step, and the
  helper is R12.

### 7.8 Accessibility

| Area | Commands and status |
|---|---|
| Contrast | `just check-contrast`, `just contrast`, `just test-icons` |
| Reduce Motion | `tests/visual/reduce-motion-compositor.sh`; the `motion.reducedMax` fades checked in frames |
| Screen reader | An AT-SPI inventory of every surface through `tests/visual/a11y-lib.sh` and `a11y-find.py` on the nested private bus: every control named, roles, focus order |
| Keyboard | Keyboard-only paths through `scripts/dev/keys.sh` (keysyms, e.g. `Control_L`); the focus ring visible in shots at 1 and 1.25 |
| Text Size 1.3 | `tst_textsizelayout`, plus shots |
| Colour-blindness | Simulation on the captures (ImageMagick colour matrices, offline) |
| **Owner only** | An Orca pass (R-8.2): `orca` is not installed, and installing it needs root |
| Increase Contrast | Needs the route of 7.3 step 6 |

### 7.9 Owner steps, batched

1. Install the rc14 packages on this machine; the real session runs rc11.
2. The real-session gates of 7.5.
3. The 2026-12-12 audit § 9.3 on-screen checks.
4. Chromium, Sanaga and libadwaita under the real blur at 1.25.
5. Orca (install it).
6. Lock gates L1, L2 and L4 on hardware.
7. Approval of the visual baselines (F1, § 16.2 steps 3-4).

---

## 8. Risk areas for the next stages, ranked

| # | Area | Evidence |
|---|---|---|
| 1 | **No visual regression protection, and no surface declared finished.** No approved baseline exists, so `just visual` cannot catch a regression, and no finish-matrix capture has been made | `tests/visual/baselines/` absent; `run.sh:135-137`; `docs/testing/visual.md:182-183`; `docs/design-system.md:1456,1460` |
| 2 | **Fluidity is unmeasured on the real session.** P3 has never run `--real`; the last nested P3 failed Overview close at 41.9-82.1 %; the P3s scenarios (Sprout, desktop switch, resize) are not written; P1, P5 and C1 are not verified. Every shell window renders on the GUI thread, so any JS stall costs frames on every surface; a 3-pass blur plus grain runs on an integrated GPU | ADR-0006:116-118; STATE:232; `gates.md:13`; `rc14-notes:56-57`; `shell/shell.qml:1`; `looknfeel.lua:74-77` |
| 3 | **The machine does not run the audited version.** rc11 is installed and the tree is rc14, so owner checks and real-session gates measure rc11 until rc14 is installed | `pacman -Q grassfield-desktop` = 1.0.0rc11-1; `/usr/share/grassfield/VERSION` |
| 4 | **Hyprland 0.57.2.** CI builds and tests only against 0.56.2. compat.md says 0.57.2 runtime is not verified. Several nested failures are blamed on 0.57.2 but not attributed (minimize regex, Show Desktop order, decorations D9, tiling unload) | `ci.yml:2-3`; `docs/compat.md:20`; `rc13-notes:58-63`; `rc14-notes:34-36` |
| 5 | **Fractional-scale sharpness.** ADR-0073 is still Proposed. A layer's pixel ratio at 1.25 is unverified on Hyprland. The ongoing-capsule scenario fails a sub-pixel snap at 1.25. C2 is not verified on screen. Scales 1.5 and 1.75 were never audited | `design-system.md` § 16.3 (Dock and window-chrome rows); `rc14-notes:42-44`; `ui-audit-2026-12-12.md` § 9.1, § 9.2 |
| 6 | **Highland Mist rendering.** The `gf-shell-blur` rule (`ignore_alpha = 0.01`) is the suspected source of ghost shadows and is deferred unverified (C1). The blur is binary while the Mist fades (C3). The grain shader's budget (< 1 ms at 2560 × 1600) has no recorded measurement | `config/hypr/grassfield/windows.lua:142`; `ui-audit-2026-12-12.md` § 3, § 9.1; `design-system.md` § 4.4 |
| 7 | **Third-party toolkits.** Qt 5 has no mechanism and no written limitation, yet the finish standard claims it. A libadwaita accent change needs a restart. A user's `gtk.css` blocks the theme. Bundled Qt loses the look. Third-party theming was verified only on Xvfb, "not yet on Hyprland or at 1.25". The Chromium frame (Q-43) is unchecked. Firefox, and XWayland apps at a fractional scale, are unverified | M8; `ADR-0035:3634`; `grassfield-portal-config:66`; `ADR-0054:86`; `design-system.md:1494`; `rc14-notes:52-53`; `windows.lua:48-49` |
| 8 | **Accessibility in real conditions.** Orca has never been run (rc10 to rc14) and is not installed. Increase Contrast has no IPC, so it is outside the automated matrix. A1 (keyboard) is partial | the release notes' "Not verified" sections; `pacman -Q orca` (absent); `visual.md:193`; STATE:238 |
| 9 | **Multi-output memory and hotplug.** The proxy shows 790-824 MB with three outputs (over P2's 608 MB, though measured on llvmpipe), growing with every plug cycle. P2 has not been re-measured since rc7 | `docs/testing/gates.md:52-70`; STATE:914-922; `rc14-notes:57` |
| 10 | **Session continuity, login and lock (R12).** ADR-0071 (greetd) is Proposed pending its R12 review. `greeter_nested` and `lock_palette_render` need a compositor and have not run. The lock surface is black until its screen is known. The `reload_locked` sleep-desync test fails. The lock gates on hardware are owner steps. Any finding here goes to the dedicated security review, not into an audit fix | `docs/decisions/ADR-0071-greetd-login-screen.md:3`; `design-system.md` § 16.3 (session and login rows); `rc14-notes:39-42`; `rc10-notes:20-23` |

Also worth a look: the documents have drifted from the code (M1 to M13). Trust the code, and correct a document in the
same change that touches its area.
