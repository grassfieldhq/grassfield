# Grassfield 1.0 release-quality audit: 04, fluidity (Audit C)

Stage 4 of the release-quality audit: the static and offline half of the fluidity audit. It reads the shell, the shared
components and the compositor plugin for what can cost frames or wake the machine, classifies each item, and lists what only
frames can settle. Numbers measured on the live session are in `05-PERFORMANCE-AUDIT.md`; accessibility is in
`10-ACCESSIBILITY.md`; findings are GF-RQ-200 and later in `07-FINDINGS-REGISTER.md`. No product file changed.

- **Tree.** Branch `docs/release-quality-perf` over `main` `79600358b` (1.0.0-rc14). `file:line` refers to that tree.
- **Display.** The owner's panel was off for the whole stage; no frame was produced, so **no fluidity claim here is a
  measurement**. Everything that needs frames is NOT TESTED, with its command in `05-PERFORMANCE-AUDIT.md` § 6.
- **Scans.** Heuristic scripts, kept with the evidence (`.claude/integrator/evidence/release-quality/perf/tools/`):
  `timers.py` (every QML `Timer` block), `motion_scan.py` (every animation `duration`), `a11y_scan.py`. They over-report by design;
  each flagged item was then read by hand.
- **Classes.** **Confirmed issue** (evidence shows it), **risk** (a hypothesis that only a measurement can settle), **fine**
  (read and judged harmless, with the reason).

---

## 1. The architecture that decides fluidity

- **One GUI thread draws every shell surface.** `shell/shell.qml:1` sets `QSG_RENDER_LOOP=basic`: every window of the UI
  process (menu bars, Docks, wallpapers, desktop icons, panels, the Overview, on every output) renders on the GUI thread with one
  graphics context. It was chosen for memory and for first-frame time (`shell/shell.qml:2-9`: 970 → 790 MB on three outputs,
  first frame 37.5 ms instead of 76, on a llvmpipe bench). The cost: any JavaScript step on that thread delays the next frame of
  **every** surface on **every** output, and the surfaces of several outputs render one after the other. **Risk** (GF-RQ-203):
  P3 has never run on hardware, and the one known long step is still there (`AppsController.rebuildApps`, 321 ms measured on
  2026-11-10, ADR-0056:210-212; still one synchronous pass at `shell/apps/AppsController.qml:207-240`, run from
  `onListChanged` and `Component.onCompleted`, lines 364-366 and 441-445).
- **The security process keeps Qt's threaded loop** (`security.qml` is its own root, `shell/shell.qml:8-9`), so the lock is not
  stalled by the UI.
- **On-demand surfaces.** Search, Overview, Apps, the OSD and the switcher window are built on first use and destroyed 30 s
  after the last (`shell/shell.qml:652-662`, `LazyLoader { activeAsync: … }` at 668-790; ADR-0056 amendment 2). The first use
  after the linger pays the build (prior claim, llvmpipe: Overview chrome's first frame 74-107 ms after the request). **Risk**
  for the P3s Overview gesture at 99 % when the Overview was not used for 30 s: NOT TESTED.
- **Startup.** The menu bar and Dock wait for the wallpaper's first frame (`shell/services/Entrance.qml:7-14`; `Usable.qml:8`).
  On the real journal that wait is 2.4 to 2.6 s of an 11.6 to 16.7 s start (GF-RQ-200, `05` § 5).

## 2. Timers and polling

`timers.py`: **316** `Timer` blocks in `shell/` and `ui/Grassfield/` (tests excluded), **46** with `repeat: true`. Most
one-shot timers are debounces, linger and retry delays. The repeating ones, by whether they run at idle:

| file:line | Interval | Runs when | Class |
|---|---|---|---|
| `shell/services/LockClient.qml:173-179` | 250 ms | always (UI process, `root.path !== ""`) | **risk** (idle wake-ups, GF-RQ-202): a stale-check of the security process's heartbeat on monotonic time; deliberate (the comment at 171-172: not `SystemClock`, which spins in the DST hour) |
| `shell/security/lock/RealTimer.qml:79-85` | 250 ms per running `RealTimer` | the lock heartbeat (`LockPublisher.qml:99-104`, `running: root.ready`) always; the idle lock's delay while armed (`Idle.qml:201, 428, 474`) | **risk** (GF-RQ-202): one 4 Hz wake per running deadline in the security process, with the displays off too |
| `shell/services/ShellHealth.qml:90-99` | 3 s (`ProcessHealth.js:85`) | always in a session | fine in cost (an atomic write of one line to the runtime dir), counted in the idle wake-ups |
| `shell/services/ShellHealth.qml:108-112` | 300 s | always | fine: spawns `process-health.sh` (seen live, `05` § 4.2) |
| `shell/notifications/Notifications.qml:1474` | 30 s | always | fine |
| `shell/security/safemode/SafeMode.qml:130-136` | 60 s idle (`LOOK_IDLE_MS`), shorter in a burst | always (`running: true`) | fine but costs a process each minute (`timeout … systemctl --user show`, lines 122-124) in the security process |
| `shell/security/idle/SleepInhibitor.qml:254` | 60 s | always (not in dev) | fine |
| `shell/services/Settings.qml:393` | to the next minute | appearance "auto" only | fine |
| `shell/platform/MenuBridge.qml:107` | `Tokens.ongoingTickMs` | while an ongoing item ticks | fine |
| `shell/widgets/SystemSampler.qml:42` | `Tokens.widgetSampleMs` | while a widget uses it (`root.users > 0`) | fine (gated) |
| `shell/overview/OverviewWindow.qml:1265` | `Tokens.overviewBalancedIntervalMs` | Overview shown, balanced profile, v1 thumbnails only | fine (gated) |
| `ui/Grassfield/Ui/GrassfieldArtwork.qml:36-40` | 100 ms (`wallpaper.movingFrameMs`) | the moving artwork while it plays: lock screen and saver only, held while the displays are off (`shell/security/lock/Lock.qml:808`) | fine (gated; steps, never every frame) |
| `shell/saver/SaverView.qml:63` | `saverDriftFrameMs` (100 ms) | saver drifting, not under Reduce Motion (`SaverView.qml:32`) | fine |
| `shell/overlay/Overlay.qml:235`, `shell/services/Popups.qml:309` | 1 s | while a panel or popup is open | fine |
| `shell/services/CaptureState.qml:152` | 250 ms | countdown or recording only | fine |
| `shell/security/polkit/AuthAgent.qml:175` | 200 ms | while a held sheet is watched | fine (R12 area; recorded only) |
| `shell/store/SettingsStore.qml:1272` | `pollInterval` | only when the watch failed (`lastSignature === "!"`) | fine |
| `shell/desktop/WallpaperVideo.qml:131` | 1 s, at most 15 tries | a video that should play and does not | fine |

Not found: no `Timer` polls Hyprland, the file system or D-Bus at idle. The video wallpaper pauses when locked, fullscreen,
under Reduce Motion, on the reduced profile, on battery (by default) and settles when idle
(`ui/Grassfield/Ui/WallpaperConfig.js:588-602`): **fine**.

Live cross-check (`05` § 4.2): the UI shell 7.3 context switches/s and the security process 8.9/s at idle with the displays off,
0.29 % and 0.35 % of one core. The 4 Hz wakers above account for most of it (attribution with `perf` or powertop: NOT TESTED).

## 3. Processes on hot paths

`Process {` blocks: 138 in 57 files; `Quickshell.execDetached`: 28 call sites. The largest holders are setup and actions
(`shell/desktop/DesktopFiles.qml` 10, `shell/services/Apps.qml` 9, `shell/notifications/Notifications.qml` 6). Read for hot paths:

| Path | file:line | Class |
|---|---|---|
| Search's file results: `localsearch`, then `plocate`, per query after a 100 ms debounce | `shell/search/Search.qml:488-505` | fine (debounced, one per query, out of process) |
| File types of paths dragged over the Dock: one `file-types.sh` at a time, 32 paths a batch, cached | `shell/services/Apps.qml:374-399` | fine |
| Desktop icon metadata: one `stat` over all new names | `shell/desktop/DesktopFiles.qml:357` | fine |
| Notifications: image copy, history quarantine, `busctl` probe | `shell/notifications/Notifications.qml:1188-1198, 1391-1393, 1600-1601` | fine (per event or at start) |
| Idle spawns seen live in 180 s: only `process-health.sh` (300 s period) | `05` § 4.2 | fine |
| Long-lived children: `inotifywait` (apps), `gio monitor` (Trash), `rfkill event`, the clipboard helper; `gdbus monitor` × 2 and `systemd-inhibit` in the security process | live process tree | fine (event-driven) |

No process is spawned per frame, per pointer motion or per keystroke without a debounce.

## 4. Synchronous I/O on the GUI thread

`FileView { blockLoading: true }` or `blockWrites: true` appears 18 times (`grep -rn "block\(Loading\|Writes\|AllReads\): true" shell ui`).
Each reads or writes a small file in the runtime directory or a state file: the lock state (`LockClient.qml:118-135`, a one-line
tmpfs file, read on change and at most every 2.5 s), `SessionConfig.qml:112`, `SystemInfo.qml:22`, `Brightness.qml:581`,
`Displays.qml:341`, `KeyWindow.qml:71`, and in the security process `Lock.qml:1019-1067`, `Idle.qml:449-468`,
`LockPublisher.qml:65-86`, `LogindSession.qml:265`, `SheetHost.qml:66`. **Fine**: tmpfs or small files, on purpose (a lock state
must be read before the next decision). A slow `$HOME` (network home, a failing disk) would stall the GUI thread on the
state-file ones: **risk, low**, NOT TESTED.

## 5. Loaders and asynchronous creation

- 52 `Loader`/`LazyLoader` blocks; the shell's heavy surfaces use `LazyLoader { activeAsync: … }` (`shell/shell.qml:668-790`).
  **Fine.**
- `asynchronous: true` on 48 `Image` items (icons, thumbnails, wallpaper `WallpaperSlot.qml:73`, notification pictures). **Fine.**
- **Desktop icons are not bounded** (`shell/desktop/IconsView.qml:713-720`: a `Repeater` over every placed entry of the
  desktop folder, `shell/desktop/DesktopFiles.qml:489-513` lists all of it). Thousands of files on the desktop create thousands
  of `DesktopIcon` delegates, each with an asynchronous thumbnail and, for a white label, one `MultiEffect` layer
  (`DesktopIcon.qml:250-261`). **Risk** (GF-RQ-205): creation on the GUI thread, memory; NOT TESTED (the 2026-12-12 audit's
  "folder of 10,000 files" scenario, `00-INVENTORY.md` § 7.7).
- `ListView`/`GridView`: 11, one with `reuseItems` (`grep -rn reuseItems`). They virtualise delegates anyway; reuse matters for
  fast scrolling of Apps (`shell/apps/AppsGrid.qml:7`, pool warmed per ADR-0056) and the Emoji panel. **Fine**, scroll frames
  NOT TESTED.
- `Repeater` over unbounded models: menus (`ui/Grassfield/Ui/PopupMenu.qml:398`, every item of a menu instantiated; an
  application's bridged menu with hundreds of entries builds them all on open), the Overview's windows (bounded by windows),
  the tray. **Risk, low**: NOT TESTED.

## 6. layer.enabled, ShaderEffect and Mist costs

- `layer.enabled` appears 27 times; most are bound to a state (`Dock.qml:2336` while a tile is pressed; `MiniDesktop.qml:55`
  while visible; `DesktopWidgets.qml:301` while dimmed; `SearchPanel.qml:1054` image rows; `OverviewWindow.qml:1230` v1
  thumbnails only). Always-on layers: the menu bar's buttons over a bare bar (`shell/menubar/BarButton.qml:121`, six instances,
  `MenuBar.qml:1506-1635`), each white desktop icon label (`DesktopIcon.qml:254`; reduced from three nested layers, audit A-12),
  the lock view (`LockView.qml:298-357`, R12, recorded only). **Fine** (static content re-rendered only on change; the bar's
  clock changes once a minute).
- Shaders: one per symbol (`ui/Grassfield/Ui/Icon.qml:53`, sampling its own texture, no offscreen pass), the Mist shadow
  (`Material.qml:132`), the grain (`MistGrain.qml:16`, one `ShaderEffect`, no layer), `IconEffect.qml:8`. **Risk**: the grain's
  budget (< 1 ms at 2560 × 1600, `docs/design-system.md` § 4.4) has no recorded measurement on this GPU (inventory risk 6).
  NOT TESTED.
- Compositor blur for every shell layer: `gf-shell-blur` (`config/hypr/grassfield/windows.lua:142`, `blur = true,
  ignore_alpha = 0.01`), with `size` 18 and `passes` 3 in the base config (`looknfeel.lua:74-87`, `xray = false`) and the shell
  pushing size 36, passes 3 in the light appearance at runtime (live journal: `grassfield-shell: push blur size 36 passes 3`,
  `shell/platform/Compositor.qml:551-556`). The menu bar and Dock are blurred layers on every frame that damages them or what
  lies under them (a video, a scrolling window behind the Dock). **Risk** for an integrated GPU (inventory risk 6): the cost per
  frame on UHD 630 at 1.25 is NOT TESTED (`tests/visual/overview-cost.sh`, `dock-perf.sh` with the display on).

## 7. Binding loops and runtime warnings

- `tests/ci/qml_warnings.py` over the 24 h live journal of both Quickshell processes (rc11, 735 lines): exit 0, no binding
  loop, TypeError or ReferenceError in product code.
- The same over the 18 headless accessibility and motion tests of this stage: exit 0.
- Stage 2 ran it over its 18 headless design tests: exit 0 (`09-TEST-RESULTS.md` § 2.2).
- **Fine** within that coverage; the nested flows (the surfaces opened and used) were not run in this stage.

## 8. The compositor plugin's per-frame paths

Read by a delegated read-only review of `compositor/src/` (no build, no run), with the two notable items re-read here.
Bottom line: **nothing keeps the GPU awake at idle**. No function hook and no `registerCallbackDynamic`; event-bus listeners,
decorations, transformers and `CEventLoopTimer`s only. The only `scheduleFrame` is `Tiling.cpp:1862`, during a shared-edge drag.
Every damage loop (Overview, Plateaus, minimize, shadow crossfade) is bounded by a track duration (`core/Motion.hpp:72`,
`WindowShadow.cpp:210`).

| Hook | file:line | Frequency | Class |
|---|---|---|---|
| pointer motion → top clamp, tiling edge, titlebar hover | `main.cpp:129`; `TopClamp.cpp:154`, `Tiling.cpp:3024`, `Titlebar.cpp:1630` | every motion | fine: O(windows), no allocation; damages only the bars that change (`Titlebar.cpp:696-703`) |
| render stage → revealed titlebars | `main.cpp:199`, `Titlebar.cpp:1855` | every stage, every monitor | fine |
| titlebar decoration draw | `Titlebar.cpp:1024` | per window, every frame | fine: about 10-13 pass elements per bar; glyph and title textures cached |
| **elided title re-render** | `Titlebar.cpp:1168-1196` | each frame the bar's width changes while the title does not fit | **risk** (GF-RQ-206): a Pango layout, raster and upload per frame during an animated or interactive resize of a window whose title is elided; the code says so (1168-1172) |
| window rim | `WindowRim.cpp:121` | per window, dark appearance | fine |
| window shadow | `WindowShadow.cpp:174`, `HyprCompat.hpp:838-875` | per window, every frame | low risk: the custom pass element declares no bounding box or opaque region and disables the scissor, relying on Hyprland's shadow scissoring per damage rect (not checked for 0.57) |
| capture privacy `render.pre` | `CapturePrivacy.cpp:120`, `beforeFrame` 81, `outputCopyFBState` 51 | every frame, every monitor, always on | low risk: a lookup per frame; damages only on a capture edge |
| frame probe | `FrameProbe.cpp:131, 149, 209-210` | every frame | fine: a lock check and a clock read; the 1 ms beat runs only after `grassfield-frames-start`, 60 s at most, stops when locked |
| minimize | `Minimize.cpp:651-657` | every frame | fine: early return with no animation |
| Overview `tick`/`onRenderPre` | `Overview.cpp:264, 303, 468-469` | every frame | fine while closed |
| **Plateaus transforms** | `Stages.cpp:356, 1598, 1822-1823`; `WindowTransform.cpp:183, 246-248` | every frame Hyprland renders on a monitor with Plateaus on | **risk** (GF-RQ-206): strip windows keep their transformers while Plateaus is on; each is rendered offscreen into a cached monitor-sized buffer every frame the monitor renders, unless 0.57 skips transformers outside the damage (not determinable from the headers); more than two blurred outputs fall back to a pool buffer with a whole-monitor clear per window per frame (`WindowTransform.cpp:228-244`) |
| xdg commit watch | `ClientChrome.cpp:475, 530` | every commit of every window | fine: O(windows) |
| timers | DesktopFocus 50 ms retry (`:262`, ends 1 s after unlock), Plateaus announce 10 ms (50 tries, `Stages.cpp:1437`), watchdogs (`Overview.cpp:235`, `Stages.cpp:789`, `Minimize.cpp:424`) | event-driven | fine: bounded or re-armed only while animating |

## 9. Animations and Reduce Motion

`motion_scan.py` over every `duration:` inside an animation in `shell/` and `ui/Grassfield/` (151):
- 112 go through `Appearance.duration(…)`, which caps each at `motion.reducedMax` under Reduce Motion
  (`ui/Grassfield/Ui/Appearance.qml:451-453`);
- 6 name Reduce Motion in their own `enabled`/`running`;
- 32 take a duration computed elsewhere in the same file; each was read: the banner and Feed list durations are
  `Appearance.duration(…)` properties (`BannerStack.qml:209-210`, `NotificationList.qml:166-167`), the exit cover's too
  (`ExitCover.qml:25`); the Dock's attention veil and launch pulse, and the ongoing capsule's pulse, do not run under Reduce
  Motion (`Dock.qml:1981, 2575`, `OngoingCapsule.qml:444`); the Dock's dissolve plans its own reduced form
  (`DockDissolve.qml:22`); Sprout and the shake take a reduced form (`SproutScale.qml:20`, `ShakeCue.qml:22`); the
  saver drift stops (`SaverView.qml:32`); `HorizonProgress.qml` fills a functional wait (spring-loaded delay), not motion;
- 1 never names Reduce Motion in its file: `shell/desktop/WallpaperVideo.qml:181-190`, the video wallpaper's 2 s rate settle;
  the policy pauses video under Reduce Motion before it can play (`WallpaperConfig.js:593-594`). **Fine.**

Every duration is a token (`just check-literals`' `motion_curves` lint passed in stage 2, 145 animations). The headless tests
`tst_reducemotion` (6/6), `tst_motionroles` (15/15), `tst_panelmotion` (13/13), `tst_overviewmotion` (9/9) and `tst_sprout`
(15/15) pass (stage 2; `tst_reducemotion` again in this stage). **Fine** statically. On screen (that a Reduce Motion fade is at most 100 ms in frames,
`tests/visual/reduce-motion-compositor.sh`): NOT TESTED.

## 10. Summary

| Area | Confirmed issues | Risks | Fine |
|---|---|---|---|
| Architecture | | one GUI thread for every surface (GF-RQ-203); cold surface after 30 s | security process threaded |
| Timers | | 4 Hz wakers in both processes; security idle CPU above the UI's (GF-RQ-202) | 40 of 46 repeating timers gated |
| Processes | | | no per-frame or per-keystroke spawn |
| Synchronous I/O | | slow home directory | tmpfs state files |
| Loaders, delegates | | unbounded desktop icons (GF-RQ-205); large menus | heavy surfaces lazy and async |
| Effects | | blur 36×3 and grain on an integrated GPU, unmeasured | layers bound to state |
| Binding loops | | | none in 24 h live and in tests |
| Plugin | | elided title re-render; Plateaus transforms (GF-RQ-206) | nothing animates at idle |
| Motion | | | every animation has a Reduce Motion form |
| Startup | P5 FAIL on the real journal (GF-RQ-200) | | |
