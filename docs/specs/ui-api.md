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

## Compiled types of `Grassfield.I18n`
`Grassfield.Ui` is QML and JS only; the one compiled plugin the shell loads is `Grassfield.I18n` (`ui/i18n`), so a compiled
public type lives there. Not machine-checked (the block above tracks the qmldir). Append-only, one line each.

- 2026-11-24 `add TimeZones singleton` (`ui/i18n/timezones.h`): zones and cities from the system tzdata (`QTimeZone`, city
  table from `zone1970.tab`, read-only, parsed once, a missing file leaves the zones Qt lists), and DST-correct conversion of
  a wall time between zones. Invokables: `normalizeId`, `find`, `lookup`, `info`, `now`, `instant`, `convert`,
  `hasCityTable`. Test: `tests/unit/timezones/tst_timezones.cpp` (gtest). Command palette slice C3.
