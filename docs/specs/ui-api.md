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
add ClockHours
add CloseGlyph
add ToolbarGroup
add DropRing
add StateMessage
add BatteryLogic
add AlertFrame
add AppVolumeRow
add AlertButtons
add AlertDetails
add AlertSymbol
add SelectionRing
add SectionHeader
add Popover
add TextFace singleton
remove HeadingFont -> TextFace
add ElidedText
add PixelGrid
add SidebarRow
add Swatch
add IconDecodePrewarm
add TypeAhead
add HorizonProgress
add HorizonPager
add SproutScale
add SproutPath
add HistoryGraph
add MistPhase
add Bindings
add ShortcutList
add TextMenu
add SearchIndex
add PointerDevices
add InputMethods
add OwnShortcuts
add GrassfieldMark
add TextArea
add AnswerGuard
add SidebarHeader
add SaidCapsule
add TerminalJobs
add ProfileRules
add WorkGroupRules
add QrCode
add JosePortrait
add Scarves
add JoseCapsule
add JoseSelection
add ArtworkLogic
add DropPath
add DropMist
add FocusInView
add GrassfieldHills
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
  `ClockText`: the clock role (Grassfield Sans 96/400, Text Size applied) with the face's tabular digits (R-5.3.4),
  `text`, `color` (required), `pixelSize`, `fitWidth`, `drawnSize`, `axes`. No existing user changes. `Material.glassClass`, `Appearance.glassAlpha()`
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

- 2026-12-26 `SearchField.escapeClears` (bool, default `true`): `false` leaves Escape to the host with the text untouched. Search sets
  it: Esc on a chip, in the detail view or in the clipboard's preview cleared the text before Search saw the key. Test:
  `tests/unit/tst_controlstext.qml`.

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
- 2026-12-13 `CheckBox.tipEnabled` (default true): passed to its label's ElidedText; off where the label is another program's
  text (the secret sheet's choice), so no tooltip draws it above the window (R12 review of rc14).
- 2026-12-12 `UnifiedToolbar.horizonLine` removed with the key window's horizon line (owner decision Q-44, R-4.1.8 as
  amended); its only other user was Files' panel. Tests: `tests/unit/tst_windowcontrols.qml`.

- 2026-12-12 `PixelGrid` (ADR-0073) and `pixelRatio` (real, default `PixelGrid.ratio(Window.window, Screen.devicePixelRatio)`,
  the window's device pixels per logical pixel; a host may set it) on `Material`, `RimmedCapsule`, `Popover`, `PopupMenu`,
  `MenuItem`, `MenuSeparator`, `Button`, `CheckBox`, `RadioButton`, `ComboBox`, `Switch`, `Toggle`, `Slider`, `SpinBox`,
  `ProgressBar`, `SegmentedControl`, `ToolButton`, `Tooltip`, `FieldFrame`, `SwatchRow`, `SidebarPanel`, `FocusRing`,
  `SelectionRing`, `DropRing`, `WindowControls`, `CapsuleButton`, `Icon`, `MistGrain`; `WindowGlyph.dpr` is no longer read-only.
  Added `Icon.devicePixels`, `Icon.drawnSize` (the icon's implicit size is now its drawn size, whole device pixels),
  `FocusRing.ringWidth`, `SelectionRing.ringWidth`, `DropRing.ringWidth`, `WindowGlyph.drawnStroke`, `PopupMenu.padding`;
  `Icon.size` is a real (was an int). Existing users unchanged at scale 1. Tests: `tests/unit/tst_pixelgrid.qml` (at 1, 1.25
  and 2), `tests/ci/pixel_grid.py`.

- 2026-12-12 `AlertFrame.windowCut` (bool, default `false`) and `AlertFrame.drawnRadius`: an alert that fills its window, whose
  corner the compositor cuts to radius.alert and edges (the portal's permission alerts): the frame draws square, without a matt
  edge or an entrance of its own (UI audit of 2026-12-12, O4). Existing users unchanged. Test: `tests/unit/tst_accessalert.qml`.

- 2026-12-12 `ScrollBar.windowCorner` (bool, default `false`) and `ScrollBar.cornerPadding`: a bar along a window's rounded
  bottom-right corner stops `control.scrollbarCornerClearance` short of it (Settings' panes, the Store's pages, Preview's picture;
  UI audit of 2026-12-12, O7). Existing users unchanged. Test: `tests/unit/tst_controlsmisc.qml`.

- 2026-12-12 `MenuPopup.byKeyboard` (bool, default `false`): opened from the keyboard, the menu selects its first row; opened
  with the pointer, none (UI audit of 2026-12-12, K9). Existing users unchanged but for the first row no longer lit under a
  click. Test: `tests/unit/tst_menupopup.qml`.
- 2026-12-12 `Material.fillEnabled` (bool, default `true`): `false` leaves the tint fill to a host that draws it in a shape of
  its own, the shadow, grain and rim kept. `Popover.outline` (the one Shape of the body and its tail), `Popover.hasTail`,
  `Popover.tailWidth`, `Popover.tailHeight`, `Popover.tailStart` (the tail's size and place on the device grid) and
  `Popover.outlinePath(inset, topOnly)`; `Popover.tail` is now the tail's box (an Item), no longer a Shape; the host's blur region takes
  `Popover.tailSteps`, the tail's triangle in rows of one pixel (VQ-076) (UI audit of 2026-12-12, P11). Existing users unchanged. Test: `tests/unit/tst_popover.qml`
  (`test_noRowIsTintedTwice` reads the device pixels back).
- 2026-12-12 `pixelRatio` on `TextField` (and so `SearchField`), `AlertFrame`, `AlertButtons`, `Sheet` and
  `UnifiedToolbar`; `AlertFrame.footerY`. Their heights and their rows' places are whole device pixels (UI audit of
  2026-12-12, P9); unchanged at scale 1 and 2. Test: `tests/unit/tst_pixelgrid.qml` (a scene per shared surface).

- 2026-12-12 `SidebarRow` added: the selection plate of a sidebar or list row (UI audit of 2026-12-12, K1; docs/design-system.md
  section 12.9): `selected`, `hovered`, `keyboardFocus`, `keyLook` (default `Appearance.looksKey` of its window), read-only
  `accented`, `textColor`, `symbolColor`, `secondaryColor`; the accent while the window is key, `inactiveSelection` while it is
  not, `sidebar.rowHeight`, `radius.highlight`. Adopted by Files', the Store's, Settings' and Activity's sidebars and Preview's
  thumbnails. Test: `tests/unit/tst_sidebarrow.qml`.

- 2026-12-12 `Swatch` added and `SwatchRow` moved onto it: one colour swatch (UI audit of 2026-12-12, K12): `color`, `size`,
  `room`, `mark`, `chosen`, `hovered`, `focusShown`, `dimmed`, `ringColor`, `pixelRatio`; the chosen colour of a choice in
  SelectionRing, the pointer's on a halo of the hover ink (never a ring), the keyboard's focus ring. `SwatchRow` adds
  `exclusive` (bool, default `false`: a choice of one, state 2 ringed instead of checked), `swatchSize` (default
  `menu.swatchSize`), `captionShown` (default `true`), read-only `ringRoom`; its hover and menu cursor are the halo (they were
  the ring), its keyboard swatch the focus ring. Settings' accent picker draws `Swatch`, Screenshot's colours and the colour
  well's presets are exclusive rows. Test: `tests/unit/tst_controlsbuttons.qml` (`SwatchRow`).

- 2026-12-12 `SearchField.glyphInset` (real, default `spacing.sm`): the glyph's inset from the field's start; Files' toolbar
  search, which folds to a single-button group while closed, centres it there (UI audit of 2026-12-12, K5). Existing users
  unchanged. Test: `tests/unit/tst_filesfinish.qml`.

- 2026-12-12 `ToolButton.compact` (bool, default `false`: the 24 box and 16 symbol instead of 28 and 20), `ToolButton.menuButton`
  (bool, default `false`: role ButtonMenu), `ToolButton.dimsWithWindow` (bool, default `true`: false on a surface with no key
  state), `Button.labelWeight` (int, default `typography.menuWeight`): the hand-made buttons move onto the shared ones (UI audit
  of 2026-12-12, K3, K14). Existing users unchanged. Tests: `tests/unit/tst_tokens.qml`, `tests/unit/tst_storefinish.qml`,
  `tests/ci/buttons.py`.

- 2026-12-12 `StateMessage.scene` (string, default `""`: "folder", "search", "feed" or "memo"), `StateMessage.sceneDark`
  (bool, default `Appearance.dark`) and `StateMessage.pixelRatio`: the illustration slot of owner decision Q-55, drawn by the
  internal `StateScene` (`internal StateScene StateScene.qml`, not public); the message's column now snaps to the device grid.
  Existing users unchanged at scale 1. Test: `tests/unit/tst_statemessage.qml`.

- 2026-12-12 `MenuPopup`: opened from the keyboard (`byKeyboard`), it gives the focus back to `focusBack` with the keyboard's
  reason, so a shared control shows its ring again. Test: `tests/unit/tst_settingssystem.qml`.

- 2026-12-12 `add IconDecodePrewarm`: decodes app icons ahead of their panels' first opening (Apps, the Switcher, Search), after
  the session is usable, one at a time, capped per panel (UI audit of 2026-12-12, M8; docs/specs/ui.md, "Icons decoded ahead").
  Test: `tests/unit/tst_icondecodeprewarm.qml`.

- 2026-12-12 `add TypeAhead` (JS): type to select, the one helper of the menus (`PopupMenu`), the lists and Files (`extend`,
  `accepts`, `find`; reset delay `control.typeAheadResetMs`). Test: `tests/unit/tst_typeahead.qml`.
- 2026-12-12 `PopupMenu`: type to select (the first letters select a row) and submenu aim (a pointer on its way to the open
  submenu does not give the highlight to the rows it crosses; `MenuNav.aimsAtSubmenu`, `menu.submenuAimMs`); new signal
  `pointerArrived`, new read-only `MenuItem.pointer`. Existing users unchanged. Test: `tests/unit/tst_popupmenu.qml`.

- 2026-12-12 add HorizonProgress (owner decision Q-53; docs/design-system.md section 12.22): the horizon line as progress,
  `value` (0 to 1), `indeterminate`, `waiting` with `waitDuration` (default `drop.springDelay`), `color` (default
  `colors.accentLine`), `thickness`, `accessibleName`, `pixelRatio`; read-only `sweeping`, `drawnThickness`, `lineWidth`,
  `filled`, `fillWidth`. Add HorizonPager: pages as dashes, `count`, `current`, `label`, `vertical`, `restColor`, `shownColor`,
  `pixelRatio`, signal `picked(index)` (the Store's `CarouselPager` is now one). `ProgressBar` draws a HorizonProgress as its
  `contentItem` (no background); its API is unchanged. `Slider` with a knob draws the horizon line as its track: `fillColor`
  defaults to `colors.accentLine` while key, `knobOutlined` is always `false`, `trackHeight` is the knobless track's only.
  Tests: `tests/unit/tst_horizonprogress.qml` (at 1, 1.25 and 2), `tst_pixelgrid`, `tst_controlsmisc`, `tst_onfill`.

- 2026-12-12 add SproutScale and SproutPath (owner decision Q-54; docs/design-system.md section 8): `SproutScale` is a `Scale`
  transform with `box`, `source` ({x, y, w, h} in the item's coordinates, or null), read-only `form` ("sprout", "fade" or
  "reduced"), `at`, `running`, `grow`, `ink` (the host's opacity), `play()`, `settle()`; `SproutPath` is its pure geometry
  (`hasSource`, `form`, `origin`, `drawnRect`, `startScale`, `fadeDuration`, `scaleAt`). Used by the shell's Overlay. Test:
  `tests/unit/tst_sprout.qml`.

- 2026-12-18 add HistoryGraph (the System Stats status item, docs/specs/menubar.md item 6): a line graph of `values` (oldest
  first) over `maximum`, the newest at the right edge and `capacity` samples (default `stats.historySamples`) across the
  width, stroked in `color` (default `colors.text`) at `stats.graphStroke` over a fill at `fillOpacity` (default
  `stats.barGraphFillOpacity`); read-only `points`, `inset`. Decorative for the screen reader: its caller says the value.
  Test: `tests/unit/tst_historygraph.qml`.

- 2026-12-12 `MistPhase` (ADR-0075, owner decision Q-52: the Mist follows the time of day) and on `Appearance`: `dayPhase`
  (string, default `""`), `mistPhased` (`{output: true}`, default `{}`), `mistPhaseNow` (the glided `{light, dark, shadow}`),
  `mistPhaseShown(output)`, `mistTintOn(output, darkTone)`, `shadowOn(output)`; `mistFloor()` and `mistTint()` take an optional
  tint, `mistBand()` and `barBand()` an optional output (their result carries `tint`) and an optional `dims`
  (2026-12-29; false: the bar never dims, a single display); their result carries `hover`, the ink of the open title's capsule. `Material.tintColor` defaults to
  `Appearance.mistTintOn(screenName, Appearance.dark)` and its shadow to `Appearance.shadowOn(screenName)`. Existing users
  unchanged while the host sets neither (the apps). Test: `tests/unit/tst_mistphase.qml`.
- 2026-12-15 `MenuItem`: a disabled row reports pointer moves through `hovered` and never `clicked`; `PopupMenu.hoverRow`
  treats a disabled row like the gap between rows, and `PopupMenu` keeps a press on itself (disabled rows, separators,
  headers, padding) so it never reaches the host's click-outside area (PR #99). Existing users unchanged (the volume
  menu's rows are never disabled). Test: `tests/unit/tst_popupmenu.qml`.

- 2026-12-24 `add SearchIndex` (JS; usage audit of 2026-12-24, T3): the one vocabulary and matcher of the searches that find a
  setting. `pages()` (every page of Grassfield Settings: id, group or parent, title, icon, keywords, `also`), `available(list,
  {battery, mouse, trackpad})`, `known(id)`, `fold(text)`, `score(entry, query, typos)`, `match(entries, query)`,
  `matchPages(list, query)`, `typoWord(word, typed)`, `asksForAction(query)`. Used by Settings' sidebar and the shell's Search.
  Test: `tests/unit/tst_searchindex.qml`.

- 2027-01-02 `add AlertSymbol` (an `Icon` of `panel.alertIconGlyph`; docs/design-system.md section 12.10, VQ-059): the symbol at the head of
  every alert, whose drawing begins where the title does. Test: `tests/unit/tst_alertframe.qml`.
- 2027-01-02 `PasswordField.moveTo(field)` (says whether something moved) and `PasswordField.receive(text)`: what is typed goes on in another field of the same question (the
  lock's on another display, VQ-060), in one step; nothing moves to a field that takes no key. Nothing else calls them. Test:
  `tests/security/lock_displays.sh`.
- 2026-12-25 `ActivationKeys.handReturn(control, event, otherwise)`: a check box, a radio button and a switch give Return and Enter to
  the nearest ancestor that has `handleKey(key: int, autoRepeat: bool): bool` (`Sheet` had it already; a dialog of its own adds
  one). `CheckBox`, `RadioButton` and `Switch` take the two keys and do nothing with them outside a sheet; `Toggle` still flips on
  a page. `Sheet`: Tab goes round its controls. `MenuItem` and `SwatchRow` report `Accessible.focused`. `PasswordField`: a Tab
  stop (`activeFocusOnTab`), read-only `keyboardHere`; it reports `Accessible.focused` while its text input has the keyboard (2027-01-02, VQ-057). Tests: `tests/unit/tst_sheetbuttons.qml`, `tst_popupmenu.qml`,
  `tests/security/tst_passwordfield.qml`.

- 2026-12-25 `Slider.levelColor` (read-only: a knobless level's colour), `Tooltip.maxLines` (int, default 1), `TypeAhead.stepping(buffer)`
  and `TypeAhead.fold(text)` (its matches ignore accents), `Toggle.offEdge` (read-only). `MenuItem.pointer` is up to date in the
  `hovered` it comes with. Internal: `HitRoom` (`HoverInk` was, until 2027-01-02). Tests: `tests/unit/tst_offcontrols.qml`, `tst_qsfocus.qml`,
  `tst_elidedtext.qml`, `tst_typeahead.qml`, `tst_popupmenu.qml`.

- 2026-12-25 `PasswordField.keyFilter` (function(event): bool or null, default null: a host's first look at a key, true when it took it;
  the lock's waking key) and `PasswordField.type(letter)` (a letter pressed on another control of the host goes to the field; control
  characters are ignored). `LockMessage.hint` (string, default "": a line that is not an error, under the message and the Caps Lock hint;
  the fingerprint reader). Tests: `tests/security/tst_passwordfield.qml`, `tst_lockmachine.qml`.

- 2026-12-14 add GrassfieldMark (ADR-0040, "Horizon"): the Grassfield mark drawn so that its horizon line is on whole device
  pixels at every size and scale: the hills from a hills-only SVG (`mark/grassfield-mark-hills*.svg`, written by
  `branding/brandkit-proposal/build-horizon.py`) decoded at whole device pixels, the line a rounded Rectangle whose top and
  thickness are whole device pixels, a mist gap of at least one device pixel, the ink moved onto the window's device grid
  wherever the host puts the mark (it watches its ancestors' moves and re-parenting up to the window's root, so a
  mark built before its page is placed, a Loader's item in a Settings row, follows the page's later moves). Properties: `size` (the mark's logical width), `color`
  (default `Appearance.glyphTint`), `followsText` (default `false`: Text Size as a symbol, `Appearance.symbolSize`),
  `accessibleName` (default `""`: ignored by assistive technology), `version` (`"auto"` by default: the full version from a
  drawn width of `mark.fullFrom`, the optical one below; `"optical"` or `"full"` force one: About forces the optical one, its
  size following Text Size across `mark.fullFrom`), `pixelRatio`; read-only `isGrassfieldMark`, `scaledSize`, `full`, `widthPixels`, `hillsPixels`, `gapPixels`,
  `linePixels`, `heightPixels`, `lineItem`, `hillsItem`; `align()`. The mark's places draw it (`tests/ci/mark_places.py`);
  Search's About result keeps `Icon` (its results name a symbol). Test: `tests/unit/tst_grassfieldmark.qml` (at 1, 1.25, 1.5
  and 2).
- 2026-12-26 add TextArea (docs/specs/files.md "Comments"; ADR-0103 lot C6; `docs/specs/ui.md`, Text fields): a text field of several
  lines, the form of `TextField`: `text`, `length`, `readOnly`, `placeholderText`, `accessibleName`, `accessibleDescription`, `editor`
  (its TextEdit, read-only alias), `fieldFocused`, `focusField(reason)`, `small` (small text, for a card), `pixelRatio`. It grows from
  `minimumHeight` to `maximumHeight`, then scrolls; Tab goes to the next control. `accepted()` is Ctrl+Return, Return adds a line; with
  `acceptsReturn` (default false; a message) Return is `accepted()` and Shift+Return adds the line. Users: the comment of a card in
  Files, the message of Messages, the question of José. Test: `tests/unit/tst_controlstext.qml`.
- 2026-12-30 `TextArea.erasedEmpty()` (signal): Backspace in the empty field. José takes off the text that stands beside the question (`docs/specs/jose.md` section 6). Test: `tests/shell/jose_key.sh`.

- 2026-12-26 `Sheet.panelWidth` (real, default `control.sheetWidth`): a sheet that shows steps side by side asks for more; it still narrows
  with its window. Test: `tests/unit/tst_connectapp.qml`.

- 2026-12-27 add AnswerGuard (docs/specs/system-dialogs.md, common rule 3; ADR-0035, amendment of 2026-12-27): which keys and clicks answer
  a question that comes by itself. `armMs` (default `panel.alertArmMs`), `active` (default true; false for a panel that starts it itself),
  `armed` (read it), `start()`, `stop()`, `early()`, `answers()`, `chooses()` (a choice, which answers nothing by itself), `refuses(event)`,
  `moved()`, `reached(control)`, signal `strayed()`. It moved from `shell/overlay`. `Sheet.guard` (AnswerGuard, default null) and
  `Sheet.counts()`: a sheet that follows it; its confirm and extra buttons then wait, Cancel and Esc do not. Users: the permission alert and
  Files' questions before a program runs, the Terminal's clipboard question, the shell's request of an agent and screen-sharing picker.
  Tests: `tests/unit/tst_accessalert.qml`, `tst_fileskiosheets.qml`, `tst_terminalwindow.qml`; `tests/shell/agent_request`,
  `share_picker_panel`.
- 2026-12-27 `SidebarHeader` added: the header over a sidebar's group of rows (docs/design-system.md section 12.9): `text`; in capitals
  on screen, in its own case for a screen reader. Used by Files' and the Store's sidebars; Files drew it in sentence case, against
  section 12.9 (ADR-0107). `SaidCapsule` added, moved from the Viewer: `text` ("" hides it) and `maximumWidth`; the Viewer and the Store.
  Tests: `tests/unit/tst_sidebarheader.qml`, `tst_glassclasses.qml`.
- 2026-12-29 `TerminalJobs` added, moved from the shell's overlay: what closing a terminal would stop (`stoppedByClosing`, `running`), for the
  Terminal and for the question before the session ends (`docs/specs/terminal.md` TM4). Test: `tests/unit/tst_terminaljobs.qml`.

## Compiled types of `Grassfield.I18n`
`Grassfield.Ui` is QML and JS only; the one compiled plugin the shell loads at its start is `Grassfield.I18n` (`ui/i18n`), so a compiled
public type lives there. (`Grassfield.Drawing`, `ui/drawing`, is Draw on Screen's own and loaded on its first use:
`docs/specs/capture-suite.md` § 3.5.) Not machine-checked (the block above tracks the qmldir). Append-only, one line each.

- 2026-11-24 `add TimeZones singleton` (`ui/i18n/timezones.h`): zones and cities from the system tzdata (`QTimeZone`, city
  table from `zone1970.tab`, read-only, parsed once, a missing file leaves the zones Qt lists), and DST-correct conversion of
  a wall time between zones. Invokables: `normalizeId`, `find`, `lookup`, `info`, `now`, `instant`, `convert`,
  `hasCityTable`. Test: `tests/unit/timezones/tst_timezones.cpp` (gtest). Command palette slice C3.

- 2026-12-30 `add ProfileRules` and `add WorkGroupRules` (JS; ADR-0115, docs/specs/profiles.md): the rules of the profiles and of the work groups, shared by the shell and Settings: names and
  symbols, which profile holds, what it changes and gives back; the group of an app, the desktop of a group. Tests: `tests/unit/tst_profiles.qml`, `tests/unit/tst_workgroups.qml`.
- 2026-12-30 `add QrCode` (ADR-0119, docs/specs/phone-camera.md): a QR code on its card, from Settings, for the shell too. `code` is `{size, rows}`, `room` the width there is, `accessibleName` what it opens; `QrRuns.js`
  joins the modules of a row and stays inside the module.
- 2026-12-31 `add JosePortrait` (ADR-0128, docs/design-system.md section 12.30): the portrait of the system's AI, for the shell and Settings. `size` in px, `jose.portraitMinSize` at least; `accessibleName`, empty where her name stands beside it; `ready` once
  it is drawn. `cloth`, her ground, follows `size`; `doing` is "listening", "waiting" or ""; `greet()` and `nod()` are gestures that end by themselves (Q-192). Tests: `tests/unit/tst_joseportrait.qml`, `tests/unit/tst_settingsjose.qml`.
- 2027-01-02 `add GrassfieldHills` and `GrassfieldArtwork.pictured`, `.asPicture`, `.drawn`, `.moved`, `.hour`, `.seenOn(w, h, bar)` (ADR-0131, docs/specs/desktop.md "The hills"): the Grassfield artwork's hills are pictures.
  `GrassfieldHills` shows one (`variant`, `active`, `moving`, `motionMs`, `playing`; `failed`, `movingNow`); which file, where it stands on an output and how light it is there are `Hills.js`, which is not public; `pictured: false` keeps the files out of memory
  (the drawing shows), `seenOn` is what the menu bar and the glass go by. Tests: `tests/unit/tst_hills.qml`, `tests/unit/tst_artwork.qml`.
- 2027-01-01 `add ArtworkLogic` (`Artwork.js`; not `Artwork`, which is the cover art of Now Playing; ADR-0127, docs/design-system.md section 12.30): the scenes' drawing rules and colours, for the day's landscape and the hills of José's panel. `scenePalette(Tokens, dark, increaseContrast)` is what the shell takes from it. Test:
  `tests/shell/jose_panel`.
- 2027-01-01 `TextArea.bare` (bool) and `TextArea.textSize` (int, px; docs/design-system.md section 12.30): the field without its box and its ring, its one line in the middle, for a surface whose whole foot it is; and the size
  of its text where a host reads as a page. José's panel uses both. Test: `tests/shell/jose_panel`.
- 2027-01-01 `JosePortrait.scarf` (string, `jose.scarf` of the settings) and `add Scarves` (JS; ADR-0127 D-10, docs/design-system.md section 12.30): the six colours of her headscarf, their names and their order; pink for anything else. Tests:
  `tests/unit/tst_joseportrait.qml`, `tests/unit/tst_josekept.qml`.
- 2027-01-01 `add JoseCapsule`, `add JoseSelection` and `Appearance.joseBeside` (string; ADR-0127 D-7, docs/specs/jose.md section 13): José beside a selected text. `JoseCapsule` is her portrait and a few buttons in a line (`actions`
  [{id, text}], `current`, `doing`, `keys`, `pressed(id)`), on the ground its host draws; `JoseSelection` lies over a window's content, follows the text that has the keys (or `text`, which its host names) and says `asked(what, text, x, y, top, writes)`.
  `Appearance.joseBeside` is the colour of her headscarf while she can come, "" otherwise. Tests: `tests/unit/tst_joseselection.qml`, `tests/shell/jose_beside.sh`.
- 2027-01-01 `JosePortrait.toward` (point) and `JosePortrait.towards(item, at)`, for the state `offered` of `doing` (ADR-0127 D-9, docs/design-system.md section 12.30): where a file is held over her panel, from her face; her eyes and her head follow it. Test: `tests/unit/tst_joseportrait.qml`.
- 2026-12-31 `add DropPath` and `add DropMist` (ADR-0126, docs/specs/ui.md): the drop of the "In progress" capsule. `DropPath` (JS) is its pure geometry: `shapeAt()` gives the body, the foot and the necks at a place of its way,
  `between()` the capsule on its way from one size to another; `DropMist` draws that shape in one tint of Highland Mist. Test: `tests/unit/tst_droppath.qml`.
- 2027-01-02 `add FocusInView` (VQ-074, docs/design-system.md section 11): inside a `Flickable`, `view: <its id>`: what takes the keyboard comes into that view, whole, `margin` (`spacing.lg`) from its edges; of a list or a grid
  that keeps the focus itself (`currentItem`), the current item. Nothing moves while a button is down. `tests/ci/focus_in_view.py` asks it, or a reason, of every `Flickable`. Test: `tests/unit/tst_focusinview.qml`.
- 2027-01-02 `PixelGrid.ringRoom(line, gap, r)` (VQ-075, docs/design-system.md section 11): how far the focus ring reaches from its control, its gap included, in whole device pixels: the room a view that clips leaves round what it
  holds. Test: `tests/unit/tst_wholerings.qml`.

- 2027-01-02 (VQ-096) `HoverInk` is public: `hovered`, `pressed` (bool, default false), `ink` (color, default the hover neutral), a Rectangle that fills its parent, with the radius it is
  given: the one form of a hover's ink and of a press's over a plain shape (Q-46). `HoverFade` (a Behavior, `HoverFade on opacity {}`): the same
  time for what a hover shows that is not ink, over an opacity of 1 or 0. Tests: `tests/unit/tst_hoverrule.qml`, `tests/ci/hover_rule.py`.
