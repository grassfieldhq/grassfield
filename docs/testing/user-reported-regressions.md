# User-reported regressions

The ledger of failures that people using Grassfield reported (the owner, beta testers), ADR-0053 D-5. One entry per reported
failure, under a stable ID that never changes and is never reused: `URR-NNN` (three digits, in the order the reports arrive).
Commits, tests and STATE.md cite the ID.

**A source fix is not a shipped fix.** An entry stays open until a released version carries the fix and the reporter's case
was verified on that version. "Fixed on main" is a status, not the end.

How to fill an entry:
- Reported: the date, who (a role, never a name: "owner", "beta tester"), and the version they ran (`Grassfield version` of
  their diagnostic report, `grassfield-report`; never "latest").
- Reproduction: the steps that show the failure, on which hardware or setup, and how often. Attach nothing private here:
  the report itself stays with the person or in the private channel it came through.
- Cause: what was wrong, with the commit that introduced it when known.
- Fix: the commit(s) and the test that now fails without the fix (a regression test is required; name its file).
- Verification: how the fix was seen to work (the test, and the reporter's own check on the shipped version when possible),
  with the evidence reference (gate run report, screenshot, log line).
- First shipped version: the first released version (`VERSION` of a published package) that carries the fix; empty until
  then.
- Severity (1.0 threshold): `blocker` (data loss, a session that cannot be used, a security failure), `high` (a main
  function broken, or a frequent visible failure), `medium` (a workaround exists) or `low` (cosmetic, or a request where
  nothing is broken), judged by the impact on the person and counted against the owner's 1.0 threshold of 2026-11-08 (no
  blocker and no high-severity defect open).
- Status: `open` (reported, not fixed) · `fixed in source` (merged; not released, or released but not yet verified
  by the reporter, the first shipped version then filled) · `shipped` (released, verified) ·
  `accepted limitation (owner, DATE)` (the owner decided on DATE to ship with it as a known limit) · `not reproduced`
  (closed without a fix, with the reason) · `duplicate of URR-NNN`.

**From the source to the person's computer.** On 26 December 2026 no entry is `shipped`: seven release candidates carry most of the fixes below, but
nobody noted a check of the case on the version it reached. Entries whose first shipped version is filled wait for that check on rc16; the others
wait for rc16 itself, then for the check. The owner's list of what to look at is the Summary, `high` first.

## Entries

Template:

```markdown
### URR-001: <one line: what the reporter saw>
- Status: open
- Severity (1.0 threshold): <blocker | high | medium | low>
- Reported: YYYY-MM-DD, <role>, Grassfield <version> (diagnostic report: yes/no)
- Reproduction: <steps; setup; frequency>
- Cause: <what was wrong; introduced by <commit> if known>
- Fix: <commit(s)>; regression test: <file>
- Verification: <how, evidence reference>
- First shipped version: <version, or empty>
```

Seeded on 2026-11-08 from the owner's reports of 2026-11-02 to 2026-11-07 (1.0.0rc1-16 to 1.0.0-rc6).
Earlier reports are not entered.
Versions written `1.0.0rc1-N` are local test packages; 1.0.0-rc2 to 1.0.0-rc7 are published on the beta channel.
A fix is in a version when its merge commit is an ancestor of the tag:
`git merge-base --is-ancestor <commit> v<version>`.
By 2026-11-08 the owner had verified no fix on a published version, so no entry is `shipped` yet.
None of these reports came with a diagnostic report.

### URR-001: The secret sheets never appeared: grassfield-prompter failed at every start
- Status: fixed in source
- Severity (1.0 threshold): high
- Reported: 2026-11-02, owner (L2 check on the owner's laptop), Grassfield 1.0.0rc1-16 (diagnostic report: no)
- Reproduction: log in; `grassfield-prompter` and `grassfield-secrets-handover` fail with status 218/CAPABILITIES; every
  start.
- Cause:
  - Both user units set `CapabilityBoundingSet=` without an option that gives them a user namespace.
  - A user manager cannot drop a bounding set outside a user namespace, so neither unit started.
  - No secret sheet (network passwords, keyring, Bluetooth pairing) could appear.
- Fix: d3a1fbc4 (merge 6bb39e55); regression test: tests/shell/session_services.sh
- Verification: tests: tests/shell/session_services.sh; the prompter registered on the owner's laptop with 1.0.0rc1-21
  (journal, read-only); reporter's check pending
- First shipped version: 1.0.0-rc2

### URR-002: Settings' sidebar kept its scroll bar visible while nothing moved
- Status: fixed in source
- Severity (1.0 threshold): low
- Reported: 2026-11-02, owner, Grassfield 1.0.0rc1-16 (diagnostic report: no)
- Reproduction: open Settings; the sidebar's scroll bar stays at half opacity over a still view; always.
- Cause: the shared ScrollBar kept its thumb at opacity 0.5 while the view was still.
- Fix: 0e2cd87b (merge 46dcae04); regression test: tests/unit/tst_controlsmisc.qml
- Verification: tests: tests/unit/tst_controlsmisc.qml; reporter's check pending
- First shipped version: 1.0.0-rc2

### URR-003: Preview's window title started under the traffic lights
- Status: fixed in source
- Severity (1.0 threshold): low
- Reported: 2026-11-02, owner, Grassfield 1.0.0rc1-16 (diagnostic report: no)
- Reproduction: open one picture in Preview (no sidebar toggle in the toolbar); the title starts under the lights.
- Cause: the title made room for the traffic lights only through the sidebar toggle.
- Fix: 4a967b80 (merge 2b7a00b3); regression test: tests/unit/tst_previewviewer.qml
- Verification: tests: tests/unit/tst_previewviewer.qml; reporter's check pending
- First shipped version: 1.0.0-rc2

### URR-004: Tinted Dock icons showed a coloured tile inside a pale plate at 125 % scale
- Status: fixed in source
- Severity (1.0 threshold): low
- Reported: 2026-11-02, owner, Grassfield 1.0.0rc1-16 (diagnostic report: no)
- Reproduction: tinted icons, a display at scale 1.25; the Dock's icons show a coloured tile inside a pale plate;
  always.
- Cause: `Canvas.drawImage("image://icon/…")` paints at about half size on a fractional output, so the tile check read
  the icon as no tile and drew a plate around it.
- Fix: 84a6f7d1, f8f60d40 (merge f48059e1); regression test: tests/unit/tst_icontile.qml, tests/shell/icontile_hidpi.sh
- Verification: tests: tests/unit/tst_icontile.qml, tests/shell/icontile_hidpi.sh; reporter's check pending
- First shipped version: 1.0.0-rc2

### URR-005: Every photograph in Settings > Wallpaper said "This path can't be used"
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-11-03, owner, Grassfield 1.0.0rc1-18 (diagnostic report: no)
- Reproduction: Settings > Wallpaper, choose any photograph file; the pane refuses it; always.
- Cause:
  - `WallpaperFeed.startPrepare` had typed string parameters, and the file callers passed the path alone.
  - The missing fit arrived as the text "undefined", which the preparation refused as an invalid path.
- Fix: fc54a82f (merge 10785ffd); regression test: tests/unit/tst_wallpaper.qml
- Verification: tests: tests/unit/tst_wallpaper.qml; reporter's check pending
- First shipped version: 1.0.0-rc2

### URR-006: A right-click on the desktop of a second display opened no menu
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-11-04, owner, Grassfield 1.0.0rc1-22 (diagnostic report: no)
- Reproduction: desktop PC with several displays; right-click the empty desktop of a display without icons; nothing
  opens.
- Cause: only the display with the desktop icons had a desktop surface.
- Fix: 4cedab88, 6c6f00ac (merge d640ef3a), then 5768c43c (no display name read after an unplug); regression test:
  tests/unit/tst_desktopicons.qml, tests/unit/tst_iconmenu.qml, tests/visual/desktop-menu-displays.sh
- Verification: tests: tests/unit/tst_desktopicons.qml, tests/unit/tst_iconmenu.qml,
  tests/visual/desktop-menu-displays.sh; reporter's check pending
- First shipped version: 1.0.0-rc3

### URR-007: Desktop icons were hidden under the wallpaper on a display plugged in later
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-11-04, owner, Grassfield 1.0.0rc1-22 (diagnostic report: no)
- Reproduction: desktop PC; plug a display in while the session runs; the wallpaper covers the desktop icons drawn
  there.
- Cause: the icons and the wallpaper share a layer; on a display plugged in later the wallpaper mapped after the icons.
- Fix: c5b944ee, 0d7cf8bc (merge d640ef3a): layer rules stack the icons above the wallpaper; regression test:
  tests/visual/desktop-hotplug.sh
- Verification: tests: tests/visual/desktop-hotplug.sh (nested, hot-plugged displays at 1.25); reporter's check pending
- First shipped version: 1.0.0-rc3

### URR-008: A video opened in Preview did not start playing
- Status: fixed in source
- Severity (1.0 threshold): low
- Reported: 2026-11-04, owner, Grassfield 1.0.0rc1-22 (diagnostic report: no)
- Reproduction: open a video in the Preview window; it stays stopped until Play is pressed; always.
- Cause: autoplay was set for Glance only, not for the Preview window.
- Fix: 30c84114 (merge d640ef3a); regression test: tests/unit/tst_previewviewer.qml
- Verification: tests: tests/unit/tst_previewviewer.qml; reporter's check pending
- First shipped version: 1.0.0-rc3

### URR-009: A request for "magnetism" (snapping) of windows and desktop icons
- Status: not reproduced
- Severity (1.0 threshold): low
- Reported: 2026-11-04, owner, Grassfield 1.0.0rc1-22 (diagnostic report: no)
- Reproduction: none recorded.
- Cause: icon snapping and window snapping are on by default; the owner was asked which setting was meant; no answer is
  recorded.
- Fix: none
- Verification: none
- First shipped version:

### URR-010: Files did not list the computer's other disks and partitions
- Status: fixed in source
- Severity (1.0 threshold): high
- Reported: 2026-11-04, owner, Grassfield 1.0.0rc1-22 (diagnostic report: no)
- Reproduction: desktop PC with several internal disks; Files' sidebar does not show them; Files cannot open or mount
  them.
- Cause: Locations did not list the internal drives and partitions that udisks2 knows.
- Fix: ad50b788 (merge d05f0ca9): every openable filesystem, system and hidden partitions left out, mounted on click;
  regression test: tests/unit/files/tst_volumelogic.cpp, tests/unit/files/tst_diskprobe.cpp
- Verification: tests: tests/unit/files/tst_volumelogic.cpp, tests/unit/files/tst_diskprobe.cpp; reporter's check
  pending
- First shipped version: 1.0.0-rc3

### URR-011: The mouse's Back and Forward buttons did nothing in Files
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-11-04, owner, Grassfield 1.0.0rc1-22 (diagnostic report: no)
- Reproduction: desktop PC with an external mouse; press its Back or Forward button in a Files window; nothing happens.
- Cause: Files handled neither the mouse's Back and Forward buttons nor the XF86Back and XF86Forward keys.
- Fix: 0016304f (merge d05f0ca9); regression test: tests/unit/tst_fileshistorybuttons.qml
- Verification: tests: tests/unit/tst_fileshistorybuttons.qml; reporter's check pending
- First shipped version: 1.0.0-rc3

### URR-012: Items could not be dragged out of Files' Columns view
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-11-04, owner, Grassfield 1.0.0rc1-22 (diagnostic report: no)
- Reproduction: Files in Columns view; drag an item to another folder or app; no drag starts; always.
- Cause: the Columns view had drop targets but no drag source.
- Fix: 6513fc90, 1621d2f1 (merge 3684e39b); regression test: tests/unit/tst_filescolumns.qml
- Verification: tests: tests/unit/tst_filescolumns.qml; 10 Esc-cancelled drags in nested at 1.25 (merge 3684e39b);
  reporter's check pending
- First shipped version: 1.0.0-rc3

### URR-013: The Copy window showed no progress for a paste
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-11-04, owner, Grassfield 1.0.0rc1-22 (diagnostic report: no)
- Reproduction: copy large items and paste them in Files; the Copy window shows no amounts or time left.
- Cause: KIO's PasteJob forwards no amounts, and the Copy window followed it instead of the copy job it runs.
- Fix: 27065257, 7a954de8 (merge 3684e39b); regression test: tests/unit/files/tst_fileops.cpp,
  tests/unit/files/tst_filelogic.cpp
- Verification: tests: tests/unit/files/tst_fileops.cpp, tests/unit/files/tst_filelogic.cpp; reporter's check pending
- First shipped version: 1.0.0-rc3

### URR-014: No way to choose the main display
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-11-04, owner, Grassfield 1.0.0rc1-22 (diagnostic report: no)
- Reproduction: desktop PC with several displays; nothing chooses the display that holds the Dock, the desktop icons and
  the banners.
- Cause:
  - 1.0.0rc1-22 had no main display: the Dock started on the focused display, the icons went to the first display and
    the banners to the focused one (ADR-0044).
  - After the first fix (1.0.0-rc3), the main display's "Use as" pop-up offered only "Main display", sat below the
    resolution and brightness, and Arrange… could not move the menu bar (URR-023).
- Fix:
  - 73c1f742, 00f65ee4, 7c936255, 28fdbfbb (merge b590e54e, ADR-0044): "Use as" per display; the Dock, icons and banners
    on the main display.
  - 0874f165 (PR #10, merge f85396e8, ADR-0044 A-2): "Use as" first on every display with both choices; the menu bar
    dragged to another display in Arrange….
  - regression test: tests/unit/tst_displayrole.qml, tests/unit/tst_settingsdisplays.qml,
    tests/unit/tst_dockgeometry.qml
- Verification: tests: tests/unit/tst_displayrole.qml, tests/unit/tst_settingsdisplays.qml,
  tests/unit/tst_dockgeometry.qml; the reporter's check failed on 1.0.0-rc6 (URR-023); reporter's check on 1.0.0-rc7
  pending
- First shipped version: 1.0.0-rc7 (1.0.0-rc3 carried the first fix, which did not reach the reporter's case)

### URR-015: No way to set a wallpaper per display
- Status: fixed in source
- Severity (1.0 threshold): low
- Reported: 2026-11-04, owner, Grassfield 1.0.0rc1-22 (diagnostic report: no)
- Reproduction: desktop PC with several displays; Settings > Wallpaper applies one picture to every display.
- Cause: the Wallpaper pane had no display choice.
- Fix: 7c936255 (merge b590e54e): the pane's display pop-up,
  `grassfield-settings --section=wallpaper --display=<output>`, and the desktop's Change Wallpaper… opening on the
  display right-clicked; regression test: tests/unit/settings/tst_settingsinstance.cpp, tests/visual/main-display.sh
- Verification: tests: tests/unit/settings/tst_settingsinstance.cpp, tests/visual/main-display.sh (nested, two outputs
  at 1.25); reporter's check pending
- First shipped version: 1.0.0-rc3

### URR-016: No Input menu, and Ctrl+Space did not switch every keyboard's layout
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-11-04, owner, Grassfield 1.0.0rc1-22 (diagnostic report: no)
- Reproduction: desktop PC with two keyboard layouts; the menu bar shows no input source; Ctrl+Space switches only the
  keyboard being typed on.
- Cause:
  - Ctrl+Space came from the xkb option `grp:ctrl_space_toggle`, which switches only the keyboard being typed on.
  - The menu bar had no Input menu.
- Fix: 24b5cd7d, 086bc32e, c2859937 (merge cc6a2ee3): the Input menu, Ctrl+Space and Ctrl+Option+Space for every
  keyboard, also at the lock screen; regression test: tests/unit/tst_inputsource.qml, tests/shell/bindings_forward.sh
- Verification: tests: tests/unit/tst_inputsource.qml, tests/shell/bindings_forward.sh; reporter's check pending
- First shipped version: 1.0.0-rc3

### URR-017: A click on the frontmost app's Dock tile did nothing (request: minimize the app)
- Status: fixed in source
- Severity (1.0 threshold): low
- Reported: 2026-11-04, owner, Grassfield 1.0.0rc1-22 (diagnostic report: no)
- Reproduction: click the Dock tile of the app in front; nothing happens, as on macOS.
- Cause: none; a request for a behaviour macOS does not have.
- Fix: merge c7fd9237: the click minimizes the app's windows on this Desktop into its Dock icon (a Desktop & Dock
  setting, on by default); regression test: tests/unit/tst_docklaunch.qml
- Verification: tests: tests/unit/tst_docklaunch.qml; reporter's check pending
- First shipped version: 1.0.0-rc3

### URR-018: GTK header bars showed no traffic lights, and Firefox showed two title bars
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-11-04, owner (with a screenshot), Grassfield 1.0.0rc1-22 (diagnostic report: no)
- Reproduction: open a GTK app with a header bar; its title buttons are not traffic lights; Firefox shows the plugin's
  title bar above its own.
- Cause:
  - The generated GTK themes did not draw the title buttons as traffic lights.
  - Firefox was not in the client-chrome list, so the plugin added its title bar.
- Fix: d9169e35, f172ecc5, 5de071d9 (merge 265be724); regression test: tests/ci/gtk_themes.py,
  tests/compositor/gtk_lights.sh, tests/shell/client_chrome_rules.sh
- Verification: tests: tests/ci/gtk_themes.py, tests/compositor/gtk_lights.sh, tests/shell/client_chrome_rules.sh;
  Firefox's own buttons not verified (accepted as a known limit by the owner on 2026-11-08); reporter's check pending
- First shipped version: 1.0.0-rc3

### URR-019: No Energy settings on a computer without a battery
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-11-04, owner, Grassfield 1.0.0rc1-22 (diagnostic report: no)
- Reproduction: desktop PC without a battery; Settings has no way to set the power mode or to keep the computer awake.
- Cause:
  - Settings had no Energy pane without a battery, and nothing offered power-profiles-daemon's modes.
  - What looked like sleep was most likely the displays turning off and the session locking (ADR-0010 amendment of
    2026-11-04).
- Fix: ff698700, fc94b11f, cbe96629, 71e62a15 (merge 3f920ee7); regression test: tests/unit/tst_settingspower.qml,
  tests/security/tst_idlemodel.qml
- Verification: tests: tests/unit/tst_settingspower.qml, tests/security/tst_idlemodel.qml; reporter's check pending
- First shipped version: 1.0.0-rc3

### URR-020: No way to uninstall an app
- Status: fixed in source
- Severity (1.0 threshold): high
- Reported: 2026-11-04, owner, Grassfield 1.0.0rc1-22 (diagnostic report: no)
- Reproduction: try to remove an installed app from the launcher or Files; nothing offers it.
- Cause:
  - The Store could remove apps, but the launcher and Files offered no way to reach it (ADR-0046).
  - The Store helper's deny list kept Omarchy's optional preinstalls.
- Fix: 65b8e012, 0280df31, 36084bba, 266545b3 (merge 4bbb77d7, ADR-0046); regression test: tests/unit/tst_uninstall.qml,
  tests/unit/store/tst_removal.cpp, tests/shell/store_helper_e2e.sh
- Verification: tests: tests/unit/tst_uninstall.qml, tests/unit/store/tst_removal.cpp, tests/shell/store_helper_e2e.sh;
  reporter's check pending
- First shipped version: 1.0.0-rc3

### URR-021: External displays sometimes stayed black after sleep until replugged
- Status: fixed in source
- Severity (1.0 threshold): high
- Reported: 2026-11-07, owner, Grassfield 1.0.0-rc6 (diagnostic report: no)
- Reproduction: desktop PC with several displays; sleep, then wake; some external displays stay black; sometimes.
- Cause:
  - A monitor probed while asleep answers without video modes; Hyprland 0.56.2 brings it up at 0x0 and stops after three
    retries.
  - Omarchy's session recovers it (omarchy-hyprland-monitor-watch); Grassfield's autostart did not port that recovery.
- Fix: 70dea8b0 (PR #10, merge f85396e8): the shell reloads the configuration while a display has no mode (after 3 s,
  doubling, at most 60 s); regression test: tests/shell/displays_modeless.sh, tests/unit/tst_displaysfile.qml
  - 2026-12 stability audit (2.1 to 2.3): the reload never recovered it (Hyprland 0.56.2 skips a monitor recorded as
    configured; the test passed only through its fake). That display's rule is now applied again alone (the compositor
    plugin's forced re-apply, else a DPMS cycle of that display), the security process checks every "on", display added and
    resume and re-applies what did not come back (docs/specs/security.md "Display power-off").
  - not fixed: a display listed on at its size whose commit failed is not seen (docs/specs/settings.md).
- Verification: tests: tests/shell/displays_modeless.sh, tests/security/display_check.sh, tests/unit/tst_displaysfile.qml,
  tests/unit/tst_monitorrecovery.qml; reporter's check pending
- First shipped version: 1.0.0-rc7

### URR-022: Waking from sleep was very slow
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-11-07, owner, Grassfield 1.0.0-rc6 (diagnostic report: no)
- Reproduction: desktop PC with several displays; wake from sleep; the displays light late; the time was not measured.
- Cause: the displays that the lock screen turned off before sleep stayed off after the resume until a second input; the
  key that wakes the computer is usually consumed by the wake (supported by the code, not measured).
- Fix: c94e3195, 44412d23 (PR #10, merge f85396e8): a resume lights the lock screen after 1.5 s, display only;
  regression test: tests/security/tst_idlemodel.qml, tests/security/lock_privacy.sh
- Verification: tests: tests/security/tst_idlemodel.qml, tests/security/lock_privacy.sh (nested, display-off case);
  reporter's check pending
- First shipped version: 1.0.0-rc7

### URR-023: No way to set the main display (reported again on 1.0.0-rc6)
- Status: duplicate of URR-014
- Severity (1.0 threshold): medium
- Reported: 2026-11-07, owner, Grassfield 1.0.0-rc6 (diagnostic report: no)
- Reproduction: desktop PC with several displays; Settings > Displays shows the main display, whose "Use as" pop-up
  holds only "Main display".
- Cause: see URR-014.
- Fix: 0874f165 (PR #10, merge f85396e8); see URR-014.
- Verification: see URR-014.
- First shipped version: 1.0.0-rc7

### URR-024: The scale set in Settings was not applied (stayed at 120 % while set to 100 %)
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-11-07, owner, Grassfield 1.0.0-rc6 (diagnostic report: no)
- Reproduction: development laptop with a 1920x1080 panel at about 144 ppi; Settings > Displays offers no 100 %; the
  display stays at scale 1.25.
- Cause:
  - The scale choices spanned around Hyprland's default scale, 1.5 for this panel, so the most space offered was 1.25.
  - The native resolution (100 %) was never a choice, and the 1.25 kept earlier stayed.
- Fix: e0a6e922, ea078123 (PR #10, merge f85396e8): a display below 150 ppi always offers its native resolution;
  regression test: tests/unit/tst_settingsdisplays.qml
- Verification: tests: tests/unit/tst_settingsdisplays.qml; reporter's check pending
- First shipped version: 1.0.0-rc7

### URR-025: A zoomed window moved to a smaller display overflowed it
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-11-07, owner, Grassfield 1.0.0-rc6 (diagnostic report: no)
- Reproduction: two displays of different sizes; move a filled window to a Desktop of the smaller display; it keeps its
  size and overflows.
- Cause: a window moved to another display's Desktop kept its size; Hyprland bottom-aligned it inside the display.
- Fix: 5e60cf5a, a2a4ea79 (PR #15, merge 23ffea7b): a window that lands on another display fits its work area;
  regression test: compositor/tests/TilingTest.cpp, tests/compositor/display_fit.sh
- Verification: tests: compositor/tests/TilingTest.cpp, tests/compositor/display_fit.sh; reporter's check pending
- First shipped version: 1.0.0-rc7

### URR-026: Dragging a window to the top of the screen to fill it was slow
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-11-07, owner, Grassfield 1.0.0-rc6 (diagnostic report: no)
- Reproduction: drag a window by its title bar up to the menu bar; the window trails the pointer and the fill waits.
- Cause:
  - Each step of the plugin's title bar drag restarted Hyprland's 300 ms move animation.
  - The menu bar waited for the 250 ms preview delay of the side edges.
- Fix: fb211a61, 970eda33 (PR #15, merge 23ffea7b); regression test: compositor/tests/TilingTest.cpp,
  tests/compositor/tiling.sh
- Verification: tests: compositor/tests/TilingTest.cpp, tests/compositor/tiling.sh; reporter's check pending
- First shipped version: 1.0.0-rc7

### URR-027: A window could still end up with its title bar under the menu bar
- Status: fixed in source
- Severity (1.0 threshold): high
- Reported: 2026-11-07, owner, Grassfield 1.0.0-rc6 (diagnostic report: no); reported before on 2026-10-25
- Reproduction: move a large window to a Desktop of another display (Overview, a key) or drop it there by its title bar;
  its title bar sits under the menu bar.
- Cause:
  - Hyprland bottom-aligned a window moved to another display, which put its title bar under the menu bar.
  - Windows placed while the shell's menu bar was away stayed under it when it came back.
- Fix: 5e60cf5a, 346d3037 (PR #15, merge 23ffea7b); regression test: tests/compositor/display_fit.sh
  - not fixed: during Hyprland's own drags (an app's move request, Super+drag) the window passes under the menu bar and
    moves down at the release (docs/specs/compositor.md).
- Verification: tests: tests/compositor/display_fit.sh; reporter's check pending
- First shipped version: 1.0.0-rc7

### URR-028: Chromium, Google Chrome and Firefox showed no traffic lights by default
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-11-07, owner, Grassfield 1.0.0-rc6 (diagnostic report: no)
- Reproduction: open Chromium or Google Chrome in the Grassfield session; the window buttons are not traffic lights.
- Cause:
  - Omarchy's theme switcher writes the machine policy BrowserThemeColor, and its colour theme replaces the GTK
    appearance's window buttons in every profile.
  - Chromium gives new profiles its GTK appearance only on desktops it knows as GNOME-like.
- Fix: cee4a69e, 64debeef (PR #15, merge 23ffea7b) installed zz-grassfield-gtk.json machine-wide: replaced on
  2026-11-08 (owner decisions R7-OMA-01 and R7-FUN-04) by the session-only browser stand-in
  packaging/session-bin/chromium: a new profile is created in the GTK appearance, Omarchy's color.json is hidden from
  the browser in a private mount namespace, nothing is installed in /etc; fb34adcb adds Google Chrome to the
  client-chrome list; regression tests: tests/shell/browser_session.sh, tests/shell/client_chrome_rules.sh
- Verification: tests: tests/shell/browser_session.sh (logic; runtime NOT VERIFIED in the Claude sandbox), the lights
  on screen: tests/compositor/gtk_lights.sh (nested); Firefox not verified (accepted as a known limit by the owner
  on 2026-11-08); reporter's check pending
- First shipped version: 1.0.0-rc7

### URR-029: Chrome with "Use system title bar" lacks window buttons
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-11-07, owner, Grassfield 1.0.0-rc6 (diagnostic report: no); this case of URR-028 was found in the
  review of PR #15
- Reproduction: in Chromium or Google Chrome, turn on "Use system title bar"; the window shows no title bar buttons.
- Cause: the browsers stay in the client-chrome list, so the plugin draws no title bar; with that option the browser
  draws none either.
- Fix: accepted for 1.0 by the owner on 2026-11-08, corrected since: the session's launcher turns the option off in every profile while
  Chromium is closed (owner decision Q-43 and its amendment OD-4), and a window opened without it gets the plugin's title bar (ADR-0015)
- Verification: tests/shell/client_chrome_rules.sh; the reporter's check waits for rc16
- First shipped version: 1.0.0-rc14

### URR-030: Tiling did not react to dragging a tab of Chrome's title bar
- Status: fixed in source
- Severity (1.0 threshold): medium; the owner decided on 2026-11-08 that it is fixed before 1.0
- Reported: 2026-11-07, owner, Grassfield 1.0.0-rc6 (diagnostic report: no)
- Reproduction: Chromium or Google Chrome; drag a tab (also the only one) to a screen edge or the menu bar; nothing
  tiles, and the tab comes off into a window that does not follow the pointer.
- Cause: a tab drag is Chromium's own drag and drop, which moves the window a tab carries only through
  `xdg_toplevel_drag_v1` (preferred) or `zcr_extended_drag_v1` (`wayland_window_drag_controller.cc`); Hyprland 0.56.2 has
  neither, and Chromium has no fallback.
- Fix: the plugin serves `xdg_toplevel_drag_manager_v1` v1 (ADR-0036 amendment 2026-11-08, docs/specs/compositor.md FR58
  and "Toplevel drag (xdg_toplevel_drag_v1)"; branch feat/toplevel-drag): the torn-off window follows the pointer, is never
  the drag's target (the tab drops back into another window's tab strip), shows the tiling preview, and tiles at the
  release; Escape only removes the preview. Without the plugin Chromium behaves as before.
- Verification: unit `ToplevelDrag.*` PASS (2026-11-08); nested `tests/compositor/toplevel_drag.sh` (fixture client and a
  Chromium case) pending the integrator's run on Hyprland 0.56.2
- First shipped version: 1.0.0-rc8

### URR-031: Telegram and the ArtCraft suite showed two title bars
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-11-07, owner, Grassfield 1.0.0-rc6 (diagnostic report: no)
- Reproduction: open Telegram; the plugin's title bar shows above the app's own.
- Cause: the client-chrome tag came only from a per-app session rule, which named neither Telegram (a Qt frameless
  window) nor the ArtCraft apps.
- Fix: 7734d209, 07d132a9 (PR #15, merge 23ffea7b): the plugin reads the decoration the client negotiated (P9);
  regression test: compositor/tests/ClientChromeTest.cpp, tests/compositor/decorations.sh
- Verification: tests: compositor/tests/ClientChromeTest.cpp, tests/compositor/decorations.sh; the ArtCraft suite not
  verified (its app ids are unknown); reporter's check pending
- First shipped version: 1.0.0-rc7

### URR-032: A Qt frameless window that draws nothing has no title bar
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-11-07, owner, Grassfield 1.0.0-rc6 (diagnostic report: no); this case follows from the fix of URR-031
  and was found in the review of PR #15
- Reproduction: a Qt app shows a frameless window that draws no bar of its own; the window has no title bar and no
  traffic lights.
- Cause: P9 reads a client that bound a decoration manager and holds no decoration object (Qt's frameless window) as one
  that draws its own bar, so the plugin draws none.
- Fix: PR #33 (merge 3ce031e1; c36220a3, 74e35ae6, 364b812d, c495bd85): the plugin reads a window as drawing its own
  bar only when it has a frame of its own (a window geometry inside its surface), decided at the first buffer and kept
  for the window's life (ADR-0015 amendment 2026-11-08); a frameless window that draws nothing keeps the plugin's title
  bar. Regression tests: unit `ClientChromeDecoration.AFramelessWindowThatDrawsNothingKeepsThePluginsTitlebar`
  (compositor/tests/ClientChromeTest.cpp), nested `tests/compositor/frameless_chrome.sh` (F1, F6).
- Verification: on the v1.0.0-rc8 tree (987c6b4e), 2026-11-14, nested with the plugin built from that tree:
  `tests/compositor/frameless_chrome.sh` PASS, F1 to F6 (output GF-REF at scale 1; scale 1.25 not re-run that day); the
  capture shows the plugin's bar and lights on the bare frameless window. The owner's check on a real Qt app with
  1.0.0-rc8 is still to come.
- First shipped version: 1.0.0-rc8

### URR-033: The translucent menu bar was nearly opaque on some displays
- Status: fixed in source
- Severity (1.0 threshold): low
- Reported: 2026-11-07, owner, Grassfield 1.0.0-rc6 (diagnostic report: no)
- Reproduction: "Show menu bar background" on, several displays; the band is glass over a display without windows and
  nearly opaque over one with a window.
- Cause: the band's backdrop was known only on displays that show no window; every display with a window fell to the
  worst-case alpha (0.82 dark, 0.79 light) instead of 0.65.
- Fix: 9859d0e9 (PR #13, merge bf68eaad); regression test: tests/unit/tst_glasstint.qml,
  tests/unit/tst_barbandwiring.qml
- Verification: tests: tests/unit/tst_glasstint.qml, tests/unit/tst_barbandwiring.qml; reporter's check pending
- First shipped version: 1.0.0-rc7

### URR-034: Settings > Wallpaper did not show which display a choice changes
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-11-07, owner, Grassfield 1.0.0-rc6 (diagnostic report: no)
- Reproduction: several displays; choose a wallpaper; the preview does not change and nothing names the displays it
  changes; the owner right-clicked each desktop to check.
- Cause:
  - Under All Displays the preview showed the last display's status, possibly a display with its own wallpaper.
  - The preview waited seconds for the shell's picture, and the line under the picker named no display.
- Fix: 32120c29 (PR #13, merge bf68eaad); regression test: tests/unit/tst_settingswallpaper.qml
- Verification: tests: tests/unit/tst_settingswallpaper.qml; reporter's check pending
- First shipped version: 1.0.0-rc7

### URR-035: Quit apps stayed in the Dock, and no setting seemed to control it
- Status: fixed in source
- Severity (1.0 threshold): low
- Reported: 2026-11-07, owner, Grassfield 1.0.0-rc6 (diagnostic report: no)
- Reproduction: quit an app that is not kept in the Dock; it stays in the Dock's recent section.
- Cause: the control exists (Desktop & Dock > "Show recent apps in Dock"), but its title did not say what it controls.
- Fix: 66043990 (PR #13, merge bf68eaad): one line under the switch says it; regression test:
  tests/unit/tst_settingsdesktop.qml
- Verification: tests: tests/unit/tst_settingsdesktop.qml; reporter's check pending
- First shipped version: 1.0.0-rc7

### URR-036: Screenshots were saved to the Desktop
- Status: fixed in source
- Severity (1.0 threshold): low
- Reported: 2026-11-07, owner, Grassfield 1.0.0-rc6 (diagnostic report: no)
- Reproduction: take a screenshot with Super+Shift+3 or 4; the file lands on the Desktop; always.
- Cause: the capture helper and the toolbar defaulted to the Desktop, and the keys always used the helper's default.
- Fix: 6a1bbafb, f9bb160f, 0b32798e (PR #13, merge bf68eaad): screenshots go to Pictures > Screenshots (named in the
  session's language) and recordings to Videos; explicit choices are kept; regression test:
  tests/unit/tst_capturemodel.qml, tests/shell/capture.sh
- Verification: tests: tests/unit/tst_capturemodel.qml, tests/shell/capture.sh; reporter's check pending
- First shipped version: 1.0.0-rc7

### URR-037: Super+Shift+3, 4 and 5 did nothing on the numeric keypad
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-11-07, owner, Grassfield 1.0.0-rc6 (diagnostic report: no)
- Reproduction: press Super+Shift with the keypad's 3, 4 or 5; nothing happens; always.
- Cause: the shortcuts were bound to the top row's keycodes only.
- Fix: 4795fadf (PR #13, merge bf68eaad): the keypad's keycodes bound to the same actions; regression test:
  tests/shell/session_services.sh
- Verification: tests: tests/shell/session_services.sh; reporter's check pending
- First shipped version: 1.0.0-rc7

### URR-038: No menu bar item for the capture toolbar (request)
- Status: fixed in source
- Severity (1.0 threshold): low
- Reported: 2026-11-07, owner, Grassfield 1.0.0-rc6 (diagnostic report: no)
- Reproduction: the capture toolbar opens only with Super+Shift+5; the menu bar cannot keep it.
- Cause: none; a request (macOS lets the Screen Capture control join the menu bar).
- Fix: 6bc2aa4c, 10aeb49d, e134ded6, 4e222ec3 (PR #13, merge bf68eaad): Settings > Menu Bar > Screen Capture, off by
  default; regression test: tests/unit/tst_settingsmenubar.qml, tests/unit/tst_statuslogic.qml
- Verification: tests: tests/unit/tst_settingsmenubar.qml, tests/unit/tst_statuslogic.qml; reporter's check pending
- First shipped version: 1.0.0-rc7

### URR-039: No way to pin a folder in Files' sidebar
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-11-07, owner, Grassfield 1.0.0-rc6 (diagnostic report: no)
- Reproduction: right-click a folder, or drag it to the sidebar's Favorites; nothing adds it.
- Cause: Favorites were a fixed list, and only tags and saved searches had a sidebar menu.
- Fix: d17282a8, a0301046, bbadd3fb (PR #14, merge d007c54c): Add to Sidebar (menu, Ctrl+Super+T), drag in and out,
  Remove from Sidebar; regression test: tests/unit/tst_filessidebar.qml, tests/unit/files/tst_navlogic.cpp,
  tests/unit/files/tst_folderchooser.cpp
- Verification: tests: tests/unit/tst_filessidebar.qml, tests/unit/files/tst_navlogic.cpp,
  tests/unit/files/tst_folderchooser.cpp; reporter's check pending
- First shipped version: 1.0.0-rc7

### URR-040: Files' Columns view selection sometimes went back to the previous folder
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-11-07, owner, Grassfield 1.0.0-rc6 (diagnostic report: no)
- Reproduction: Columns view; select folders, go Back or use the sidebar, then press an arrow key; the selection jumps
  to a previous folder; sometimes.
- Cause (three, each reproduced by a test):
  - a navigation flag stayed set after a click that left the location unchanged;
  - a column still listing kept its wish for the old folder, which then joined the selection;
  - a right-clicked folder was selected without the next column following it.
- Fix: cc8b5218 (PR #14, merge d007c54c); regression test: tests/unit/tst_filescolumns.qml,
  tests/unit/files/tst_folderchooser.cpp
- Verification: tests: tests/unit/tst_filescolumns.qml, tests/unit/files/tst_folderchooser.cpp; reporter's check pending
- First shipped version: 1.0.0-rc7

### URR-041: Context menus grew too wide for a long file name
- Status: fixed in source
- Severity (1.0 threshold): low
- Reported: 2026-11-07, owner, Grassfield 1.0.0-rc6 (diagnostic report: no)
- Reproduction: right-click a file with a long name; the menu grows wide.
- Cause: an item menu measured its whole label with the name; the UI audit's cap (400 pt) only kept it on the screen.
- Fix: 45ef9c25 (PR #14, merge d007c54c): names shortened in their middle to 160 pt (menu.nameMaxWidth); regression
  test: tests/unit/tst_popupmenu.qml
- Verification: tests: tests/unit/tst_popupmenu.qml; reporter's check pending
- First shipped version: 1.0.0-rc7

### URR-042: Files had no Cut (request)
- Status: fixed in source
- Severity (1.0 threshold): low
- Reported: 2026-11-07, owner, Grassfield 1.0.0-rc6 (diagnostic report: no)
- Reproduction: select items in Files and press Ctrl+X; nothing happens; Edit has no Cut.
- Cause: none; Files followed the Finder, which has no Cut (decision F-6); the owner's request wins over it (F-18).
- Fix:
  - dccf16c1, 771cbddc (PR #14, merge d007c54c): Cut and Ctrl+X, Esc cancels a cut, Move Item Here as Paste's Option
    item.
  - 14e83602, ab54725c, 19c15505 (PR #12, merge 062bd25a): the desktop's Paste Item moves cut files and never replaces
    one.
  - regression test: tests/unit/files/tst_folderchooser.cpp, tests/unit/tst_filesbrowser.qml,
    tests/shell/desktop_clipboard_probe.sh
- Verification: tests: tests/unit/files/tst_folderchooser.cpp, tests/unit/tst_filesbrowser.qml,
  tests/shell/desktop_clipboard_probe.sh; reporter's check pending
- First shipped version: 1.0.0-rc7

### URR-043: No default app choice per file type, and Grassfield's apps came second
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-11-07, owner, Grassfield 1.0.0-rc6 (diagnostic report: no)
- Reproduction: open a picture or a PDF document from Files; another app opens it; Get Info > Change All… does not make
  Grassfield's app the default.
- Cause:
  - Change All… wrote the shared mimeapps.list, where Omarchy's defaults stay first for both sessions.
  - Open With neither marked nor set the default, and nothing made Grassfield's apps the session's defaults.
- Fix: c5dac3f3, 771cbddc, bbadd3fb (PR #14, merge d007c54c): grassfield-mimeapps.list for the Grassfield session,
  seeded only where it has no entry; Open With lists the default first; regression test:
  tests/unit/files/tst_applications.cpp, tests/unit/files/tst_folderchooser.cpp
- Verification: tests: tests/unit/files/tst_applications.cpp, tests/unit/files/tst_folderchooser.cpp; reporter's check
  pending
- First shipped version: 1.0.0-rc7

### URR-044: The screen-share picker showed several times per share
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-11-07, owner, Grassfield 1.0.0-rc6 (diagnostic report: no)
- Reproduction: Chromium or Google Chrome, Google Meet > Present > Entire screen; the picker shows again before the
  share starts; every share.
- Cause:
  - Chromium's WebRTC capturer captures twice for one share, the second time with the first one's restore token.
  - xdph 1.4.1 issues that token only when the picker's answer has "Remember this choice" ticked.
  - Grassfield's picker opens with that box unticked (owner decision Q14).
- Fix: the picker answers with the token when the app asks to keep the choice only while it runs, whatever the box says
  (docs/specs/system-dialogs.md SP10); regression test: tests/unit/tst_sharepicker.qml. Before it, 92b3cf0b built another
  fix behind `SharePickerPanel.followAllowToken`, which stays false: the owner declined it on 2026-11-08, and accepted the
  limitation until then
- Verification: 2026-12-26, Chromium 159 in a virtual machine, a page that calls getDisplayMedia: one picker for one share,
  a new picker for "choose another screen", nothing kept in the permission store; reporter's check pending
- First shipped version:

### URR-045: Google Meet's screen-sharing preview was white
- Status: fixed in source
- Severity (1.0 threshold): high
- Reported: 2026-11-07, owner, Grassfield 1.0.0-rc6 (diagnostic report: no)
- Reproduction: Chromium or Google Chrome, Google Meet > Present > Entire screen; Meet's preview shows white.
- Cause: reproduced on 2026-12-26 with Chromium 159 in a virtual machine (no graphics card, no Meet account: a page that calls
  getDisplayMedia, as Meet does). The page's stream starts as soon as Share is pressed in the browser, while the second picker
  of URR-044 waits: the stream has no picture until that second answer, and the page shows its background.
- Fix: that of URR-044: with one choice the page has the picture at once
- Verification: tests/unit/tst_sharepicker.qml, and the same page in the virtual machine after the fix (pictures within
  seconds, none blank). Not seen: Google Meet itself, and a capture through a graphics card. The reporter's check, on the
  computer where it was white:
  1. Open Google Meet in Chrome or Chromium, start a meeting alone, then Present now > Your entire screen.
  2. Choose the screen in "Share Your Screen", press Share, then press Share in the browser.
  3. Expected: "Share Your Screen" does not come back, and Meet shows the screen within 2 seconds.
  4. Stop, then do it again with A window.
  5. If the preview is still white: leave it so, run `grassfield-report` in Terminal, and send the file with the browser's
     name and version.
- First shipped version:

### URR-046: Some Open and Save windows showed the GTK file chooser instead of Grassfield's panel
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-11-07, owner, Grassfield 1.0.0-rc6 (diagnostic report: no)
- Reproduction: open or save a file from a Qt app; GTK 3's file chooser shows instead of the Files panel.
- Cause (audit b6446747):
  - Qt apps under the session's gtk3 platform theme open GTK 3's chooser in their own process (owner decision Q3).
  - LibreOffice's GTK plugin does the same.
  - Chromium and Electron apps whose first portal call came while the portal frontend was starting never retry
    (URR-047).
- Fix: PR #25 (merge 8b04383c, ADR-0054): a grassfield Qt platform-theme plugin sends Qt apps' Open and Save to the
  portal, and LibreOffice runs its Qt 6 plugin; the late portal start is URR-047 (PR #20). Regression tests:
  `tests/shell/qt_platform_theme.sh`, `tests/integration/qt_platform_theme.sh`.
- Verification: GTK 3 and GTK 4 apps, Chromium, Electron, Firefox and Flatpaks reach the panel (audit b6446747). On the
  v1.0.0-rc8 tree (987c6b4e), 2026-11-14: `tests/integration/qt_platform_theme.sh` exit 0, no failure; its section C
  (the Wayland integration, nested) was skipped in that run. The owner's check with a Qt app and LibreOffice on
  1.0.0-rc8 is still to come.
- First shipped version: 1.0.0-rc8

### URR-047: The portal frontend took about 26 s to start at login
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-11-07, owner, Grassfield 1.0.0-rc6 (diagnostic report: no), as one cause of URR-046; the integrator
  first measured the slow start on 2026-10-28 with 1.0.0rc1-4
- Reproduction: log in; xdg-desktop-portal is ready about 26 s later; an app that asks a portal meanwhile waits or falls
  back to its own dialog; every login.
- Cause (found 2026-11-08): the menu bridge's `org.freedesktop.ScreenSaver` object drops D-Bus calls without a reply; a
  call left without a reply waits for D-Bus's 25 s default timeout.
- Fix: PR #20 (merge d908ae7c, ADR-0041 I-4): the menu bridge answers every D-Bus call on its objects (GetAll with an
  empty dictionary, UnknownProperty, UnknownInterface, UnknownMethod). Regression test:
  `tests/integration/portal_screensaver.sh` (the real xdg-desktop-portal and xdg-desktop-portal-gtk on a private bus).
- Verification: on the v1.0.0-rc8 tree (987c6b4e), 2026-11-14: `tests/integration/portal_screensaver.sh` exit 0, 12
  checks PASS; with an owner that drops the call the frontend takes 20 s or more to own its name, with the bridge built
  from that tree it owns it in 0.4 s. The owner's check at a real login with 1.0.0-rc8 is still to come.
- First shipped version: 1.0.0-rc8

### URR-048: Text could not be copied or pasted in Grassfield Notes
- Status: fixed in source
- Severity (1.0 threshold): high
- Reported: 2026-11-22, owner, Grassfield 1.0.0-rc9 (diagnostic report: no), three displays (eDP-1 at 125 % and two
  external displays)
- Reproduction: Grassfield Notes, select text in a note, copy, paste (in Notes or into another app); nothing is pasted. The owner
  also asks for an audit of Notes' editing against the best note apps.
- Cause: the system clipboard did not reach the editor, and Command+C/V/X/A/Z chords were not forwarded to applications.
- Fix: merge 2979632a (Command+C/V/X/A/Z reach applications) and grassfield-notes PR #9 (0fcc1fd: the system clipboard and the editing audit), pinned in grassfield-packages PR #24 and the vendored entry (4ca3490d).
- Verification: integration branch integ/rc9-feedback 80be2154, 2026-11-24: `just check` exit 0, the full `just test` run with only environment/load failures, each re-run alone (see docs/STATE.md); on-screen check by the owner pending
- First shipped version:

### URR-049: Preview did not show Markdown (.md) files
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-11-22, owner, Grassfield 1.0.0-rc9 (diagnostic report: no), three displays (eDP-1 at 125 % and two
  external displays)
- Reproduction: open a .md file in Preview (or press Space on it in Files); its content is not shown.
- Cause: Preview had no Markdown view: a .md file was not shown rendered.
- Fix: merge 0a49392e (Markdown files show rendered in Preview; review fixes 5cfc8433, fe10f8b7).
- Verification: integration branch integ/rc9-feedback 80be2154, 2026-11-24: `just check` exit 0, the full `just test` run with only environment/load failures, each re-run alone (see docs/STATE.md); on-screen check by the owner pending
- First shipped version:

### URR-050: The Preview window could not be moved
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-11-22, owner, Grassfield 1.0.0-rc9 (diagnostic report: no), three displays (eDP-1 at 125 % and two
  external displays)
- Reproduction: open a file in Preview and drag its title bar; the window does not move.
- Cause: the Glance window's header was not a move area, so the window could not be dragged.
- Fix: merge 0a49392e (the Glance moves by its header; a toolbar button never moves a window).
- Verification: integration branch integ/rc9-feedback 80be2154, 2026-11-24: `just check` exit 0, the full `just test` run with only environment/load failures, each re-run alone (see docs/STATE.md); on-screen check by the owner pending
- First shipped version:

### URR-051: Dock settings applied to one display only
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-11-22, owner, Grassfield 1.0.0-rc9 (diagnostic report: no), three displays (eDP-1 at 125 % and two
  external displays)
- Reproduction: with three displays, Settings > Desktop & Dock > turn on hiding the Dock; it hides only on the display where the
  pointer is. Request: choose whether a setting applies to this display or to all displays, for every such setting.
- Cause: the Dock and its settings were one global surface on one display; the other displays had none.
- Fix: merge 62d87134 (a Dock and its glass on every display; Dock, menu bar and screen-corner settings for All Displays or one display).
- Verification: integration branch integ/rc9-feedback 80be2154, 2026-11-24: `just check` exit 0, the full `just test` run with only environment/load failures, each re-run alone (see docs/STATE.md); on-screen check by the owner pending
- First shipped version:

### URR-052: The Dock's translucency was not the same on every display
- Status: fixed in source
- Severity (1.0 threshold): low
- Reported: 2026-11-22, owner, Grassfield 1.0.0-rc9 (diagnostic report: no), three displays (eDP-1 at 125 % and two
  external displays)
- Reproduction: three displays at different scales; the Dock's glass looks right on one display and not on the others.
- Cause: the Dock's glass (blur and tint) existed for one display only.
- Fix: merge 62d87134 (one glass per display's Dock, same translucency everywhere).
- Verification: integration branch integ/rc9-feedback 80be2154, 2026-11-24: `just check` exit 0, the full `just test` run with only environment/load failures, each re-run alone (see docs/STATE.md); on-screen check by the owner pending
- First shipped version:

### URR-053: No central place to choose the default app per file type (request)
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-11-22, owner, Grassfield 1.0.0-rc9 (diagnostic report: no), three displays (eDP-1 at 125 % and two
  external displays)
- Reproduction: install an Office-type app (WordCraft) and try to make it the default for Word documents; there is no setting for
  the default app per format (follow-up of URR-043, Get Info > Change All…).
- Cause: a request: there was no Default Apps setting.
- Fix: merge 65960a6f (Settings > Default Apps per kind of file).
- Verification: integration branch integ/rc9-feedback 80be2154, 2026-11-24: `just check` exit 0, the full `just test` run with only environment/load failures, each re-run alone (see docs/STATE.md); on-screen check by the owner pending
- First shipped version:

### URR-054: The Trash view refreshed late after Empty Trash
- Status: fixed in source
- Severity (1.0 threshold): low
- Reported: 2026-11-22, owner, Grassfield 1.0.0-rc9 (diagnostic report: no), three displays (eDP-1 at 125 % and two
  external displays)
- Reproduction: Files > Trash > Empty Trash; the items stay shown for a while before the view empties; sometimes.
- Cause: Files' Trash listing was not told of Empty Trash and kept its old rows until a later refresh.
- Fix: merge 65960a6f (the Trash view follows Empty Trash). The stability audit of 2026-11-30 (bug 3) found four more
  causes, fixed in source since: the Dock opened `trash:///`, a listing KIO never told; KIO's 3-minute cache gave an
  old listing back (nothing invalidated it without kded6); a folder shown inside the Trash kept its rows; the sidebar read
  KIO's record, which gio never updates. Regression test: tests/unit/files/tst_trashlisting.cpp (the rows shown and KIO's
  cache after changes made outside Files, on a private session bus).
- Verification: integration branch integ/rc9-feedback 80be2154, 2026-11-24: `just check` exit 0, the full `just test` run with only environment/load failures, each re-run alone (see docs/STATE.md); on-screen check by the owner pending
- First shipped version:

### URR-055: No way to choose the default terminal (request)
- Status: fixed in source
- Severity (1.0 threshold): low
- Reported: 2026-11-22, owner, Grassfield 1.0.0-rc9 (diagnostic report: no), three displays (eDP-1 at 125 % and two
  external displays)
- Reproduction: look for a setting to choose which terminal app opens; there is none.
- Cause: a request: the terminal was fixed by Omarchy's default.
- Fix: merge 65960a6f (the default terminal).
- Verification: integration branch integ/rc9-feedback 80be2154, 2026-11-24: `just check` exit 0, the full `just test` run with only environment/load failures, each re-run alone (see docs/STATE.md); on-screen check by the owner pending
- First shipped version:

### URR-056: Opening a terminal at a folder in Files went through Services (request)
- Status: fixed in source
- Severity (1.0 threshold): low
- Reported: 2026-11-22, owner, Grassfield 1.0.0-rc9 (diagnostic report: no), three displays (eDP-1 at 125 % and two
  external displays)
- Reproduction: Files, a folder: opening a terminal there needs the Services menu; the owner asks for a direct way.
- Cause: a request: Files had no New Terminal at Folder command.
- Fix: merge 65960a6f (Files > New Terminal at Folder).
- Verification: integration branch integ/rc9-feedback 80be2154, 2026-11-24: `just check` exit 0, the full `just test` run with only environment/load failures, each re-run alone (see docs/STATE.md); on-screen check by the owner pending
- First shipped version:

### URR-057: The capture tools lack a full screenshot suite (request)
- Status: fixed in source
- Severity (1.0 threshold): low
- Reported: 2026-11-22, owner, Grassfield 1.0.0-rc9 (diagnostic report: no), three displays (eDP-1 at 125 % and two
  external displays)
- Reproduction: the owner asks for capture tools as rich as the best third-party screenshot apps on macOS: capture overlay after
  each shot, annotation, OCR, scrolling capture, recording, pinning, history.
- Cause: a request: the tools took a picture and saved it, nothing more
- Fix: ADR-0066: the floating thumbnail, the editor, text read in a picture, scrolling capture, recording with the sound
  (docs/specs/capture-suite.md). Pinning a picture on the screen and a history are not built
- Verification: tests/unit/screenshot, tests/shell/capture.sh; the reporter's check waits for rc16
- First shipped version: 1.0.0-rc10

### URR-058: A right click on an app in Apps started the delete mode instead of a menu
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-12-13, contributor, in pull request 100, on the `main` of that week (between 1.0.0-rc13 and rc15; diagnostic report: no)
- Reproduction and cause: written in the pull request
- Fix: beb4f23f6 (a menu on every app; the delete mode keeps the long press and Alt); regression test: tests/unit/tst_appsarrangement.qml
- Verification: the test; the reporter's check waits for rc16
- First shipped version:

### URR-059: About named another system than the one Grassfield runs on
- Status: fixed in source
- Severity (1.0 threshold): low
- Reported: 2026-12-13, contributor, in pull request 101, on the `main` of that week (between 1.0.0-rc13 and rc15; diagnostic report: no)
- Reproduction and cause: written in the pull request
- Fix: 99d71ec3d, d5f16c652; regression test: tests/unit/tst_settingsstore.qml
- Verification: the test; the reporter's check waits for rc16
- First shipped version:

### URR-060: The welcome text of the first memo was cut
- Status: fixed in source
- Severity (1.0 threshold): low
- Reported: 2026-12-14, contributor or maintainer, in pull request 104, on the `main` of that week (between 1.0.0-rc13 and rc15; diagnostic report: no)
- Reproduction and cause: written in the pull request
- Fix: a5e41d56e (the words first, the picture takes the room that is left), not the request's own way; regression test: tests/unit/tst_memos.qml
- Verification: the test; the reporter's check waits for rc16
- First shipped version: 1.0.0-rc15

### URR-061: The picture of a window took what covered it
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-12-16, contributor, in pull request 111, on the `main` of that week (between 1.0.0-rc13 and rc15; diagnostic report: no)
- Reproduction and cause: written in the pull request
- Fix: 306e52971 (the picture comes from the window itself); regression test: tests/shell/capture.sh
- Verification: the test; the reporter's check waits for rc16
- First shipped version:

### URR-062: The dictation key did nothing
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-12-16, contributor, in pull request 112, on the `main` of that week (between 1.0.0-rc13 and rc15; diagnostic report: no)
- Reproduction and cause: written in the pull request
- Fix: b30cdf2aa; regression test: tests/shell/exec_rules_prefix.sh
- Verification: the test; the reporter's check waits for rc16
- First shipped version:

### URR-063: The Overview showed empty places when a window of the desktop was maximized
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-12-17, contributor, in pull request 113, on the `main` of that week (between 1.0.0-rc13 and rc15; diagnostic report: no)
- Reproduction and cause: written in the pull request
- Fix: d8ae93edb; regression test: compositor/tests/OverviewTest.cpp
- Verification: the test; the reporter's check waits for rc16
- First shipped version:

### URR-064: An emoji was not inserted in Chromium
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-12-17, contributor, in pull request 114, on the `main` of that week (between 1.0.0-rc13 and rc15; diagnostic report: no)
- Reproduction and cause: written in the pull request
- Fix: af2bd76c5, 0a2f4a239 (one paste, then the former copy comes back; ADR-0034); regression test: tests/shell/clipboard_helper.sh
- Verification: the test; the reporter's check waits for rc16
- First shipped version:

### URR-065: Quick Settings and Now Playing closed when the pointer crossed another item of the bar
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-12-17, contributor, in pull request 117, on the `main` of that week (between 1.0.0-rc13 and rc15; diagnostic report: no)
- Reproduction and cause: written in the pull request
- Fix: 7baf81eaa; regression test: tests/unit/tst_statuslogic.qml
- Verification: the test; the reporter's check waits for rc16
- First shipped version:

### URR-066: Firefox from Snap opened its first window tiny and lost its own zoom
- Status: fixed in source
- Severity (1.0 threshold): low
- Reported: 2026-12-17, contributor, in pull request 118, on the `main` of that week (between 1.0.0-rc13 and rc15; diagnostic report: no)
- Reproduction and cause: written in the pull request
- Fix: 832ed114b; regression test: tests/shell/app_rules.sh
- Verification: the test; the reporter's check waits for rc16
- First shipped version:

### URR-067: Settings started Omarchy's security setups under names Omarchy 4.6 no longer has
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-12-17, contributor, in pull request 120, on the `main` of that week (between 1.0.0-rc13 and rc15; diagnostic report: no)
- Reproduction and cause: written in the pull request
- Fix: b25c6e736; regression test: tests/unit/tst_settingssetups.qml
- Verification: the test; the reporter's check waits for rc16
- First shipped version:

### URR-068: A line under the title bar of other people's apps cut the window in two
- Status: fixed in source
- Severity (1.0 threshold): low
- Reported: 2026-12-17, contributor, in pull request 121, on the `main` of that week (between 1.0.0-rc13 and rc15; diagnostic report: no)
- Reproduction and cause: written in the pull request
- Fix: 95fe258b2; regression test: compositor/tests/TitlebarLayoutTest.cpp
- Verification: the test; the reporter's check waits for rc16
- First shipped version:

### URR-069: Search opened the row under a pointer that had not moved
- Status: fixed in source
- Severity (1.0 threshold): high
- Reported: 2026-12-17, contributor, in pull request 122, on the `main` of that week (between 1.0.0-rc13 and rc15; diagnostic report: no)
- Reproduction and cause: written in the pull request
- Fix: 4c583fcfb; regression test: tests/unit/tst_searchpointer.qml
- Verification: the test; the reporter's check waits for rc16
- First shipped version:

### URR-070: A Dock that hides itself stayed out after an app was removed from it
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-12-18, contributor, in pull request 123, on the `main` of that week (between 1.0.0-rc13 and rc15; diagnostic report: no)
- Reproduction and cause: written in the pull request
- Fix: d98ef000d; regression test: tests/unit/tst_dockpresshold.qml
- Verification: the test; the reporter's check waits for rc16
- First shipped version:

### URR-071: Claude Desktop showed two title bars
- Status: fixed in source
- Severity (1.0 threshold): low
- Reported: 2026-12-18, contributor, in pull request 124, on the `main` of that week (between 1.0.0-rc13 and rc15; diagnostic report: no)
- Reproduction and cause: written in the pull request
- Fix: 5f1e15c02, then 8faae7564 for every app of that engine; regression test: tests/shell/client_chrome_rules.sh
- Verification: the test; the reporter's check waits for rc16
- First shipped version:

### URR-072: A dark tray icon was almost invisible on a dark bar
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-12-19, contributor, in pull request 127, on the `main` of that week (between 1.0.0-rc13 and rc15; diagnostic report: no)
- Reproduction and cause: written in the pull request
- Fix: 9a792e686; regression test: tests/unit/tst_statuslogic.qml
- Verification: the test; the reporter's check waits for rc16
- First shipped version:

### URR-073: The weather came in the wrong unit when the language and the units differ
- Status: fixed in source
- Severity (1.0 threshold): low
- Reported: 2026-12-19, contributor, in pull request 130, on the `main` of that week (between 1.0.0-rc13 and rc15; diagnostic report: no)
- Reproduction and cause: written in the pull request
- Fix: 81c6c75ff; regression test: tests/unit/tst_weather.qml
- Verification: the test; the reporter's check waits for rc16
- First shipped version:

### URR-074: A new window grew from its own centre and stretched slow apps
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-12-19, contributor, in pull request 131, on the `main` of that week (between 1.0.0-rc13 and rc15; diagnostic report: no)
- Reproduction and cause: written in the pull request
- Fix: 313adbe47 (it fades in at its size, owner decision Q-54); regression test: tests/unit/tst_minimized.qml
- Verification: the test; the reporter's check waits for rc16
- First shipped version:

### URR-075: A floating window stayed over a full-screen one after switching back
- Status: fixed in source
- Severity (1.0 threshold): medium
- Reported: 2026-12-20, contributor, in pull request 133, on the `main` of that week (between 1.0.0-rc13 and rc15; diagnostic report: no)
- Reproduction and cause: written in the pull request
- Fix: 02aa80450; regression test: tests/compositor/window_stacking.sh
- Verification: the test; the reporter's check waits for rc16
- First shipped version:

### Requests of December that are not failures

Pull requests 100 to 137 also bring ideas. They are not defects, and each waits for a decision on its own: the mark « Horizon » (98), a camera pointer while
choosing a window (110), a switch for middle-click paste (115), agents in the menu bar (116), a smaller margin before the mark (119), a processor graph in the bar
(125), a window that grows out of its Dock tile (132), the Overview's windows that follow the fingers (137), and the next Hyprland after 0.57 (135). The menu on
the Dock's separator (95) is older. The world clock (126) is taken with its author and off at first.

### The second audit (25 December 2026)

Its 514 findings are not reports of a person, so they have no URR number: they are in `ui-audit-2026-12-25.md`, each with its state.

## Summary

| ID | Title | Severity | Status |
|----|-------|----------|--------|
| URR-001 | The secret sheets never appeared: grassfield-prompter failed at every start | high | fixed in source |
| URR-002 | Settings' sidebar kept its scroll bar visible while nothing moved | low | fixed in source |
| URR-003 | Preview's window title started under the traffic lights | low | fixed in source |
| URR-004 | Tinted Dock icons showed a coloured tile inside a pale plate at 125 % scale | low | fixed in source |
| URR-005 | Every photograph in Settings > Wallpaper said "This path can't be used" | medium | fixed in source |
| URR-006 | A right-click on the desktop of a second display opened no menu | medium | fixed in source |
| URR-007 | Desktop icons were hidden under the wallpaper on a display plugged in later | medium | fixed in source |
| URR-008 | A video opened in Preview did not start playing | low | fixed in source |
| URR-009 | A request for "magnetism" (snapping) of windows and desktop icons | low | not reproduced |
| URR-010 | Files did not list the computer's other disks and partitions | high | fixed in source |
| URR-011 | The mouse's Back and Forward buttons did nothing in Files | medium | fixed in source |
| URR-012 | Items could not be dragged out of Files' Columns view | medium | fixed in source |
| URR-013 | The Copy window showed no progress for a paste | medium | fixed in source |
| URR-014 | No way to choose the main display | medium | fixed in source |
| URR-015 | No way to set a wallpaper per display | low | fixed in source |
| URR-016 | No Input menu, and Ctrl+Space did not switch every keyboard's layout | medium | fixed in source |
| URR-017 | A click on the frontmost app's Dock tile did nothing (request: minimize the app) | low | fixed in source |
| URR-018 | GTK header bars showed no traffic lights, and Firefox showed two title bars | medium | fixed in source |
| URR-019 | No Energy settings on a computer without a battery | medium | fixed in source |
| URR-020 | No way to uninstall an app | high | fixed in source |
| URR-021 | External displays sometimes stayed black after sleep until replugged | high | fixed in source |
| URR-022 | Waking from sleep was very slow | medium | fixed in source |
| URR-023 | No way to set the main display (reported again on 1.0.0-rc6) | medium | duplicate of URR-014 |
| URR-024 | The scale set in Settings was not applied (stayed at 120 % while set to 100 %) | medium | fixed in source |
| URR-025 | A zoomed window moved to a smaller display overflowed it | medium | fixed in source |
| URR-026 | Dragging a window to the top of the screen to fill it was slow | medium | fixed in source |
| URR-027 | A window could still end up with its title bar under the menu bar | high | fixed in source |
| URR-028 | Chromium, Google Chrome and Firefox showed no traffic lights by default | medium | fixed in source |
| URR-029 | Chrome with "Use system title bar" lacks window buttons | medium | fixed in source |
| URR-030 | Tiling did not react to dragging a tab of Chrome's title bar | medium | fixed in source |
| URR-031 | Telegram and the ArtCraft suite showed two title bars | medium | fixed in source |
| URR-032 | A Qt frameless window that draws nothing has no title bar | medium | fixed in source |
| URR-033 | The translucent menu bar was nearly opaque on some displays | low | fixed in source |
| URR-034 | Settings > Wallpaper did not show which display a choice changes | medium | fixed in source |
| URR-035 | Quit apps stayed in the Dock, and no setting seemed to control it | low | fixed in source |
| URR-036 | Screenshots were saved to the Desktop | low | fixed in source |
| URR-037 | Super+Shift+3, 4 and 5 did nothing on the numeric keypad | medium | fixed in source |
| URR-038 | No menu bar item for the capture toolbar (request) | low | fixed in source |
| URR-039 | No way to pin a folder in Files' sidebar | medium | fixed in source |
| URR-040 | Files' Columns view selection sometimes went back to the previous folder | medium | fixed in source |
| URR-041 | Context menus grew too wide for a long file name | low | fixed in source |
| URR-042 | Files had no Cut (request) | low | fixed in source |
| URR-043 | No default app choice per file type, and Grassfield's apps came second | medium | fixed in source |
| URR-044 | The screen-share picker showed several times per share | medium | fixed in source |
| URR-045 | Google Meet's screen-sharing preview was white | high | fixed in source |
| URR-046 | Some Open and Save windows showed the GTK file chooser instead of Grassfield's panel | medium | fixed in source |
| URR-047 | The portal frontend took about 26 s to start at login | medium | fixed in source |
| URR-048 | Text could not be copied or pasted in Grassfield Notes | high | fixed in source |
| URR-049 | Preview did not show Markdown (.md) files | medium | fixed in source |
| URR-050 | The Preview window could not be moved | medium | fixed in source |
| URR-051 | Dock settings applied to one display only | medium | fixed in source |
| URR-052 | The Dock's translucency was not the same on every display | low | fixed in source |
| URR-053 | No central place to choose the default app per file type (request) | medium | fixed in source |
| URR-054 | The Trash view refreshed late after Empty Trash | low | fixed in source |
| URR-055 | No way to choose the default terminal (request) | low | fixed in source |
| URR-056 | Opening a terminal at a folder in Files went through Services (request) | low | fixed in source |
| URR-057 | The capture tools lack a full screenshot suite (request) | low | fixed in source |
| URR-058 | A right click on an app in Apps started the delete mode instead of a menu | medium | fixed in source |
| URR-059 | About named another system than the one Grassfield runs on | low | fixed in source |
| URR-060 | The welcome text of the first memo was cut | low | fixed in source |
| URR-061 | The picture of a window took what covered it | medium | fixed in source |
| URR-062 | The dictation key did nothing | medium | fixed in source |
| URR-063 | The Overview showed empty places when a window of the desktop was maximized | medium | fixed in source |
| URR-064 | An emoji was not inserted in Chromium | medium | fixed in source |
| URR-065 | Quick Settings and Now Playing closed when the pointer crossed another item of the bar | medium | fixed in source |
| URR-066 | Firefox from Snap opened its first window tiny and lost its own zoom | low | fixed in source |
| URR-067 | Settings started Omarchy's security setups under names Omarchy 4.6 no longer has | medium | fixed in source |
| URR-068 | A line under the title bar of other people's apps cut the window in two | low | fixed in source |
| URR-069 | Search opened the row under a pointer that had not moved | high | fixed in source |
| URR-070 | A Dock that hides itself stayed out after an app was removed from it | medium | fixed in source |
| URR-071 | Claude Desktop showed two title bars | low | fixed in source |
| URR-072 | A dark tray icon was almost invisible on a dark bar | medium | fixed in source |
| URR-073 | The weather came in the wrong unit when the language and the units differ | low | fixed in source |
| URR-074 | A new window grew from its own centre and stretched slow apps | medium | fixed in source |
| URR-075 | A floating window stayed over a full-screen one after switching back | medium | fixed in source |
