# Grassfield.Ui public API changelog

`ui/Grassfield/Ui/qmldir` lists the types that the shell and the apps import (`import Grassfield.Ui`). This file is its
changelog. It is append-only and machine-checked by `tests/ci/ui_api.py` (`just check-contracts`).

Rule: a type added to, renamed in or removed from the qmldir gets a line in the block below in the same commit.

- `add <Name> [singleton]`: the type is public. A rename is `remove <Old> -> <New>` plus `add <New>`.
- `remove <Name> [-> <Replacement>]`: the type is gone; the replacement, when there is one, must be public.
- Lines are never edited or deleted, only appended. A removed name is not added again under the same name.

The test fails when the set `add` minus `remove` differs from the qmldir (names and the `singleton` flag), when a
`remove` names a type that was never added, or when a replacement is not public. Why: Segmented became SegmentedControl
without a line and broke Settings' MousePage; a qmldir edit now cannot pass without this file.

```ui-api
add Tokens singleton
add Appearance singleton
add Material
add Icon
add NavChevron
add MenuItem
add MenuSeparator
add PopupMenu
add Slider
add Toggle
add Tooltip
add Button
add LinkText
add TextCursor
add JsonSafety
add SwatchRow
add TintedIcon
add IconEffect
add Accent
add IconModes
add FolderStyle
add FolderPlate singleton
add FolderEffect
add FolderIcon
add PointerSize
add PointerColors
add WallpaperConfig
add DisplayRole
add GrassfieldArtwork
add MenuPlace
add IconShape singleton
add IconTile
add IconShapePrewarm
add AutoAppearance
add NotificationPrefs
add DisplayName
add FocusRing
add ToolButton
add CheckBox
add RadioButton
add Switch
add TextField
add SearchField
add SpinBox
add SegmentedControl
add ComboBox
add ProgressBar
add ScrollBar
add Sheet
add FocusGuard
add ActivationKeys
add WindowActions
add WindowControls
add UnifiedToolbar
add SettingsContract
add MenuShortcut
add GlassTint
add RimmedCapsule
add SidebarPanel
add TileGlyph
add SoftwareUpdateLogic
add UninstallLogic
add DevicePicture
add KeyFocus
add MenuHeader
add Spinner
add ProgressRing
add MenuPopup
add TimeOfDay
add SoundEffects
add Glide
add DisplayScope
add HeadingFont singleton
add Heading
add MistGrain
add ClockText
add LockMist
add LockClock
add AccountPicture
add PasswordField
add LockMessage
add ShakeCue
add LockFace
add CloseGlyph
add ToolbarGroup
add DropRing
add StateMessage
add BatteryLogic
add AlertFrame
add AlertButtons
add AlertDetails
add SelectionRing
add SectionHeader
add Popover
add ElidedText
```

## Property changes of public types
Properties added to a public type (not machine-checked: the block above tracks types). Append-only, one line each.

- 2026-11-04 `SearchField.focusRing` (bool, default `true`): `false` draws no 3-px focus ring while the field has the focus,
  for a popover over a window that stays key (Emoji & Symbols, ADR-0045 OC-3). Existing users unchanged. Test:
  `tests/unit/tst_controlstext.qml` `test_searchFieldFocusRingOptOut`.

- 2026-12-02 `Material.mistClass` (string, default `""`), `Material.mist`, `Material.grainShown`, `Material.windowOrigin` and
  `Appearance.mistLevel`, `Appearance.mistClasses`, `Appearance.mistAlpha()`: Highland Mist (ADR-0068 lot 1; docs/specs/ui.md
  "Highland Mist"). Existing users unchanged (`""` keeps the glass). Test: `tests/unit/tst_mist.qml`.

- 2026-12-02 `WindowControls` is the capsule (ADR-0068 lot 2; docs/specs/ui.md "The capsule and the horizon line"): added `side`,
  `reserve`, `capsuleState`, `overControls(x, y)`, `closeButton`, `minimizeButton`, `zoomButton`; removed `closeLight`,
  `minimizeLight`, `zoomLight` and `overLights()` (their only users were the toolbar and the tests); `geometry` is
  `WindowActions.capsuleGeometry`'s. `WindowActions`: `capsuleGeometry`, `zoomOnRelease` added, `lightGeometry`, `lightIsGrey`,
  `glyphVisible` removed; `zoomGlyph` says "zoom" for the square. `UnifiedToolbar`: added `edges`, `holdsControls`,
  `controlsSide`, `contentEnd`, `horizonLine`; `onLights()` is `onControls()`. `Appearance.controlsSide` added. Apps with a
  sidebar set `edges` instead of `showControls: false` on the toolbar beside it. Tests: `tests/unit/tst_windowcontrols.qml`.

- 2026-12-02 `Material.surfaceVisible` (bool, default `true`): `false` draws nothing of the surface (shadow, fill, rims, edge,
  grain) and asks for no blur (`blurActive` false) while the content still shows: the Dock's horizon line form lays its tiles
  out in a shelf it does not draw (ADR-0068 lot 3, cahier des charges R-4.2.6). Material's edge is named `materialEdge`.
  Existing users unchanged. Tests: `tests/shell/dock_forms.sh`, `tests/unit/tst_mist.qml`.

- 2026-12-02 Highland Mist on every surface, the glass retired (ADR-0068 lot 4; cahier des charges R-4.4.1, R-5.2.1; docs/specs/ui.md
  "Highland Mist"). `Material`: every surface names its `mistClass`; added `elevation` ("menu", "alert", "notification" or "",
  default by class: docs/design-system.md section 7), `shadowBlur`, `shadowOffsetY`, `shadowOpacity`; `tintAlphaOverride` now
  applies to Mist (raised by Increase Contrast, Opaque under Reduce Transparency: the menu bar's band); `highlightEnabled` is the
  dew rim; removed `highlightOpacity`, `borderOpacity`, `borderColor` and `baseTintAlpha` (the glass's; the only outside reader,
  the capture thumbnail, takes `mistEdgeColor` and `mistEdgeOpacity`). `glassClass` and a Material with no class stay only for
  shell/security's glass until its security review (lot 6, R12). `Appearance`: added `backdropUnder()`, `mistDensity()`,
  `mistFloor()`, `mistTint()`, `mistRaised()`, `fixedMistAlpha()`, `mistBand()`; `mistClasses` entries carry `legible` instead of
  a glass class; `barBand()` returns the Mist band; removed `glassTargets`, `glassAlphaOver()`, `glassBand()`, `fixedGlassAlpha()`,
  `fixedTintAlpha()`; `glassAlpha()` and `frosted()` stay for lot 6 only. `GlassTint`: added `legibleFloor()`; `bandAlpha()` takes
  the least alpha (the bar class's density) instead of a glass target and slider; `targetAlpha()` and `alpha()` stay for lot 6
  only. `MenuItem`: the highlight is the accent with `accentText` (section 12.6). `SidebarPanel`: the sidebar edge to edge in Mist
  (the host fills its slot; added `contentSide`; no corner, rim or shadow). Users in shell/, apps/ and ui/ moved in the same change.
  Tests: `tests/unit/tst_glassclasses.qml`, `tst_glasstint.qml`, `tst_mist.qml`, `tst_materialshadow.qml`, `tst_popupmenu.qml`,
  `tst_previewviewer.qml`, `tst_filessidebar.qml`, `tests/visual/test_contrast_tokens.py`.

- 2026-12-02 `MistGrain` and `ClockText` added (ADR-0068 lot 6; docs/specs/ui.md "Highland Mist" and "Headings"). `MistGrain`: the
  Mist's grain alone (the ShaderEffect `Material` drew inline, moved out unchanged: `grainColor` and `strength` required, `origin`,
  `radius`, `itemSize`, `tile`, `grain`), palette-free so that the lock screen, which draws the dark palette whatever the appearance,
  lays the dark Mist's grain over its own Mist; `Material`'s grain is a `MistGrain` named `mistGrain`, its uniforms unchanged.
  `ClockText`: the clock role of the heading face (Fraunces 96/400, Text Size applied) with digits in cells of one width (R-5.3.4),
  `text`, `color` (required), `pixelSize`, `axes`, `cell`. No existing user changes. `Material.glassClass`, `Appearance.glassAlpha()`
  and `frosted()`, `GlassTint.targetAlpha()` and `alpha()` have no user left (shell/security moved to Mist in lot 6); they go with
  the glass tokens. Tests: `tests/unit/tst_clocktext.qml`, `tst_mist.qml`, `tst_glassclasses.qml`, `tests/security/tst_lockmist.qml`,
  `tests/security/lock_palette.py`.

- 2026-12-03 The glass retired (ADR-0068, after lot 6 moved its last users to Mist; cahier des charges R-4.4.1, R-5.2.1;
  docs/specs/ui.md items 3 and 3b). `Material`: removed `glassClass`; `mistClass` defaults to `"panel"` (was `""`, the glass),
  and a name the class table does not know, an empty one included, draws as the panel class; `mist` is always `true`; the
  specular rim items and the glass's dark edge are gone (the edge is Mist's matt edge, the dew rim follows `highlightEnabled`
  alone). `Appearance`: removed `glassAlpha()` and `frosted()` (`tintAlpha()` stays: the slider's curve under `mistDensity()`).
  `GlassTint`: removed `targetAlpha()` and `alpha()` (the file keeps its name: `tests/security/lock_palette_render.sh` mutates it
  by name). Tokens retired: `glass.menu`, `glass.contrastFrost`, `material.highlightOpacity`, `material.highlightOpacityLight`,
  `material.edgeOpacityDark` (`material.borderOpacity` stays: the controls read it). No user changes: every Material of shell/,
  apps/ and ui/ names its class. Tests: `tests/unit/tst_glassclasses.qml`, `tst_mist.qml`, `tst_glasstint.qml`,
  `tst_materialshadow.qml`, `tst_tokens.qml`, `tst_pixelgrid.qml`, `tst_glassrects.qml`, `tst_sheetbuttons.qml`,
  `tests/visual/test_token_provenance.py`.

- 2026-12-03 `MistGrain`: removed `origin`, added `dpr` (read-only, the screen's device pixel ratio): the grain is laid in
  window coordinates from the fragment's position (`gl_FragCoord`), so a surface that moves no longer drags its grain a
  frame behind (ADR-0068 lot 4 review; docs/specs/ui.md "Highland Mist"). `Material.windowOrigin` stays (the blur region
  reads it). Only user: `Material`. Test: `tests/unit/tst_mist.qml` `test_theGrainIsLaidInWindowCoordinates`.

- 2026-12-09 The shared lock face (ADR-0071, its amendment; cahier des charges § 6.8, R-7.3; docs/design-system.md sections 8 and
  12.16): the presentation the lock screen (shell/security/lock) and the login screen (packaging/greetd/ui) both draw, in one
  place. `PasswordField` moved here from `qs.security` unchanged (same text discipline: `submit()` copies the text once, empties
  the field, hands the copy over; same properties), with two words added: `busyText` (default "Checking…") and `submitName` (the
  return arrow's accessible name, default "Unlock"); its users (the lock, the polkit and secret sheets) are unchanged.
  `LockMist`: Highland Mist of the lock class in two reliefs with its grain, as the lock drew it since lot 6 (`upperY`, `lowerY`:
  the two text bands' edges). `LockClock`: the date (region order) and the clock (`ClockText`), `date` and `textColor` given by
  the host. `AccountPicture`:
  the picture or the initials disc (`name`, `source`, `textColor`, `fillColor`). `LockMessage`: the line under the field
  (`message`, the Caps Lock hint from `capsLock`, `wrapWidth`, `textColor`; size `lock.messageSize`). `ShakeCue`: the
  wrong-password shake of `target`, or under Reduce Motion a fade of `fadeTarget` within `motion.reducedMax` (`restart()`).
  `LockFace` (JS): `initials`, `capsLockFromKey`, `clockFormat`, `datePattern`, moved from `shell/security/LockMachine.js`
  (unchanged). All palette-free but `PasswordField`'s five colour defaults
  (`tests/security/lock_palette.py`). Tests: `tests/security/tst_lockmachine.qml`, `tst_lockmist.qml`, `tst_passwordfield.qml`,
  `tests/security/lock_palette.py`, `tests/visual/test_contrast_tokens.py`, `tests/ci/greeter_ui.py`.

- 2026-12-09 `FocusRing.ringColor` and `Button.focusRingColor` (color, default `Appearance.focusRingColor`): the ring's colour, for
  a control on a backdrop of its own (the login screen's foot over the lock face's Mist gives the white of
  `lock.focusRingOpacity`, 3.48:1 where the accent ring falls to 2.06:1; ADR-0071). Existing users unchanged (the default is the
  former binding). Test: `tests/visual/test_contrast_tokens.py` `test_login_screen_draws_the_lock_face` and the role "login
  screen foot buttons' focus ring".

- 2026-12-09 `ToolButton.closeVariant` (string, default `"regular"`): with `iconName: "close-glyph"` the button draws the one
  close symbol, `CloseGlyph` (R-4.9.2), instead of the icon file, at that variant ("regular" or "field"). Existing users of
  `close-glyph` now draw the capsule's cross. Test: `tests/unit/tst_closeglyph.qml`.

- 2026-12-09 `ClockText.pixelSize` (int, default `typography.clockSize`; was read-only) and `ClockText.fitWidth` (real, default
  0): a smaller clock (the Feed's widget, the screen saver) and a width it shrinks to fit, never under `typography.bodySize`.
  Existing users unchanged. Test: `tests/unit/tst_clocktext.qml` `test_aSmallerSizeFitsAWidth`.

- 2026-12-09 `ToolButton.plateInset` (real, default `0`): how far inside the button its hover, pressed and checked plate is
  drawn; `ToolbarGroup` sets `toolbar.buttonInset` so the plate is nested in the group. Existing users unchanged. Test:
  `tests/unit/tst_toolbargroup.qml`.

- 2026-12-09 `ToolButton.buttonWidth` (real, default `buttonSize`): the button's width without a caption; `ToolbarGroup`
  sets `toolbar.groupButtonWidth`. Existing users unchanged. Test: `tests/unit/tst_toolbargroup.qml`.

- 2026-12-09 `ToolbarGroup.dividers` (bool, default `true`): the group's divider between two shown buttons, neither of
  them checked (docs/design-system.md section 12.9). Test: `tests/unit/tst_toolbargroup.qml`.

- 2026-12-09 `UnifiedToolbar.emptyDoubleClicked` (signal): a double-click on the toolbar's empty space, before
  `doubleClickAction` runs; a memo (`doubleClickAction: "none"`) collapses on it (ADR-0051 D-5). Existing users unchanged.
  Test: `tests/unit/tst_memos.qml`.

- 2026-12-10 `SearchField.focusRing`: false only for a host that shows the focus another way; no shipped field sets it any more
  (Emoji & Characters shows the ring since the UI audit of 2026-12-09, 10.4).

- 2026-12-10 `SoundEffects.js`: `DURATION_MS`, `gapFor(name)`, `held`, `dataHome`, `bellLink`, `bellLinkArgvs`, the
  `notification` event and an optional `file` argument to `allowed` (audit 10.3; Q-27, Q-28, Q-38). Test:
  `tests/unit/tst_soundslogic.qml`, `tst_soundpalette.qml`.

- 2026-12-10 `Tooltip.maxWidth` (real, default 0 = unbounded): past it the tooltip's text elides; the accessible name keeps the
  whole text. The Dock sets `dock.tooltipMaxWidth`. Existing users unchanged. Test: `tests/unit/tst_dock*.qml`.

- 2026-12-10 `Spinner`: `angle` (readonly real, the arc's turn) added, `step` removed; `color` is now the arc's colour (the
  selection colour by default; the Weather widget passes its ink). The horizon arc replaces the spokes (audit 10.3). Test:
  `tests/unit/tst_reducemotion.qml`.

- 2026-12-10 `PointerColors.js`: `STILL_SUFFIX`, `plainTheme`, `variant`, `isCustom`, `stillStampPath`, `parseStamps`,
  `luminance`, `contrast`, `lowContrast`, `ratioFloor`, `ratioText` added; `themeFor` gains a `still` argument (the Reduce
  Motion twin). Test: `tests/unit/tst_pointercolors.qml`.

- 2026-12-10 `SearchField.glyph` (string, default "search"): the symbol at the field's start (the Clipboard view passes its
  own). Search's panel now sets `SearchField.focusRing: false` (the panel's row is the focus; the reason is in SearchField's
  comment), which amends the line above that says no shipped field does. `UninstallLogic.jiggleAngle()` removed (the delete
  mode stands still). Test: `tests/unit/tst_shellforms.qml`.

- 2026-12-10 `ToolButton` takes the focus by Tab (`focusPolicy: Qt.TabFocus`, was `Qt.NoFocus`): every toolbar button is in
  the Tab chain, a click still does not take the focus (audit T6). `FocusRing` gains `outset` (readonly real,
  `control.focusOutline` + `control.focusGap`): the ring stands 2 px off the shape. Tests: `tst_controlsbuttons`,
  `tst_filesfinish`, `tst_settingswallpaper`.

- 2026-12-10 `Slider.pressed` (readonly bool). `Appearance.mistLevel` also takes "opaque" (the `material.level` setting), and
  `effectiveTransparency` is 0 at Opaque, as under Reduce Transparency. `DevicePicture`'s implicit size is the Displays
  picture's. Tests: `tst_settingsdisplays`, `tst_settingsappearance`.

- 2026-12-10 `SoftwareUpdateLogic`: `logTail(text, max)` and `sizeParts(bytes)` added; `runView` gains `op`, `reason`, `need`,
  `step`, `cancellable`; `view` gains `downloadSize`, `grassfieldSize`, `omarchySize` (Q-40). Tests:
  `tests/unit/tst_softwareupdate.qml`, `tst_settingssoftwareupdate.qml`.

- 2026-12-10 `LockClock.hours` ("auto", "12" or "24": the menu bar's setting on the lock; the greeter keeps "auto");
  `AccountPicture.loginName` (string) and read-only `shownName` (the full name, else the login name; initials from it).
  Tests: `tst_clocktext`, `tst_accountpicker`, `tst_lockmachine`.

- 2026-12-10 `Material.grainHeld` (bool), read-only `grainColor`, `grainStrength` (the grain stays still while a sheet
  slides); `NotificationPrefs.problemNames`, `normalizeNames`, `allowedIn`, `withAllowed` (Calm's allowed apps);
  `SettingsContract.MOVED`, `rawAt`, `storedVia` (a key moved by a decision loads from its old name). Tests:
  `tst_sheetbuttons`, `tst_calmmode`, `tst_settingscontract`.

- 2026-12-10 add ElidedText: a Text that elides and, only while cut, shows its whole text in the shared Tooltip on hover or
  keyboard focus of its host (`host`, `hostFocused`, `hostHovered`, `tipEnabled`, `tipDelay`, `tipShown`); accessible name
  whole; R-8.5; `tests/unit/tst_elidedtext.qml`.
- 2026-12-10 `SectionHeader.baselineOffset`: the title's first baseline, for hosts that place a caption on a baseline; the title now wraps instead of eliding (R-8.5).
- 2026-12-12 `UnifiedToolbar.horizonLine` removed with the key window's horizon line (owner decision Q-44, R-4.1.8 as
  amended); its only other user was Files' panel. Tests: `tests/unit/tst_windowcontrols.qml`.

## Compiled types of `Grassfield.I18n`
`Grassfield.Ui` is QML and JS only; the one compiled plugin the shell loads is `Grassfield.I18n` (`ui/i18n`), so a compiled
public type lives there. Not machine-checked (the block above tracks the qmldir). Append-only, one line each.

- 2026-11-24 `add TimeZones singleton` (`ui/i18n/timezones.h`): zones and cities from the system tzdata (`QTimeZone`, city
  table from `zone1970.tab`, read-only, parsed once, a missing file leaves the zones Qt lists), and DST-correct conversion of
  a wall time between zones. Invokables: `normalizeId`, `find`, `lookup`, `info`, `now`, `instant`, `convert`,
  `hasCityTable`. Test: `tests/unit/timezones/tst_timezones.cpp` (gtest). Command palette slice C3.
