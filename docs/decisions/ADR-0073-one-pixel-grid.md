# ADR-0073: One device pixel grid for the shell and the apps

Status: Accepted as built (shipped in 1.0.0-rc15; 2026-12-26, by the lead's delegation, to be confirmed by the owner). Before: Proposed · Date: 2026-12-12 · Decider: owner (the finish request of 12 December: "des traits nets à 1 et à 1,25", and
"il faut aussi auditer en 200 %"), design by the UI engineer · Related: ADR-0024 (the pixel grid at scale 1), ADR-0039 (rule 6:
tokens only), ADR-0068, `docs/testing/ui-audit-2026-12-12.md` (C2, P1 to P11, K10) · Number: 0073 (the next free number:
`docs/decisions/` ends at ADR-0072; renumber at merge if another change took it)

## Context

A line is sharp when it covers whole device pixels and starts on one. Grassfield computes its hairlines, seams and snapped
positions in QML, and the third UI audit (2026-12-12, C2) found:

- 58 reads of `Screen.devicePixelRatio` in 54 files, 5 reads of the window's ratio, and 27 to 29 local definitions of
  `hairline` or `seam` in three formulas, with no shared function;
- on Wayland, `Screen.devicePixelRatio` is wl_output's integer scale: **2 on a 1.25 output** (`shell/platform/Compositor.qml`,
  `apps/screenshot/qml/ZoomView.qml`, `docs/specs/system-dialogs.md` all note it), while a window that uses fractional scaling
  (wp_fractional_scale_v1, which Qt 6.12's Wayland client uses for every surface) is drawn at 1.25. A hairline of
  `1 / Screen.devicePixelRatio` is then 0.5 logical px, 0.625 device px: the whole Highland Mist's edge and rim are pale or
  uneven at 1.25, and every snapped position snaps to a half-pixel grid that is not the device's;
- `tests/unit/tst_pixelgrid.qml` runs at scale 1 only, so none of this can fail a test.

Qt 6.12 exposes the window's ratio as a notifying property (`QQuickWindow.devicePixelRatio`, `devicePixelRatioChanged`,
checked in `/usr/lib/qt6/qml/QtQuick/plugins.qmltypes`), so a binding follows a window moved to another output.

## Decision

1. **One function module**, `Grassfield.Ui/PixelGrid.js` (public, `docs/specs/ui-api.md`): `ratio(window, fallback)`,
   `hairline(r)`, `stroke(width, r)`, `devicePixels(v, r)`, `snap(v, r)`, `snapDown`, `snapUp`, `strokeCentre(v, width, r)` (a pixel's centre for an
   odd stroke, an edge for an even one), `wholeRatio(r)` and `onGrid(v, r)`. Pure functions, no state, no new dependency.
2. **The ratio is the window's.** A component binds
   `property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)`; the screen's ratio is only the
   fallback before the item is in a window (a Window object passes itself: `PixelGrid.ratio(root, …)`; the `Window` attached
   property exists only on items). This is right in both outcomes of the live check (audit section 8, item 1): if a
   window reports 2 at 1.25 it gives what the screen's did; if it reports 1.25 it gives the real pixel. The property is not
   read-only: a host whose window cannot report the output's scale sets it.
3. **Shell layers.** If the live check shows a layer surface's window at 2 on a 1.25 output (Quickshell not using fractional
   scaling for layers), the shell sets `pixelRatio` on its layers' components from `Compositor.outputScale(screen.name)`, the
   output's real scale, in one place per layer (`shell/platform`), and this ADR is amended with the result. Until then nothing
   in the shell reads `Compositor.outputScale` for pixels.
4. **What is snapped.** Hairlines and seams are `hairline(r)`; a border or stroke a token gives in logical pixels is
   `stroke(width, r)` (one device pixel at least); a position computed inside a component (a centred plate, a tail, a check
   box's label) is `snap(…, r)`. A component keeps its own geometry whole relative to its origin; the host puts that origin on
   the grid (a window's content starts on it). Shared sizes that are not whole at 1.25 (`control.fieldHeight` 22 = 27.5 device
   px) are snapped where the component declares them, so a row or a column of components stays on the grid.
5. **The grain** is sampled at a whole ratio (`wholeRatio`): one texel per device pixel under 1.5, two from 1.5 to 2, so a
   nearest-sampled texel always covers whole device pixels (the audit's 4 px lattice and 2 × 2 blocks at 1.25 go). At 1.25
   the grain is a quarter finer than the 140 px tile at 1x; at 2 it has the tile's size.
6. **Icons** are decoded at the window's ratio (rounded up), not at a fixed 2x: a 20 px symbol is a 25 px raster at 1.25.
7. **Enforced.** `tests/ci/pixel_grid.py` (in `just check-literals`) fails on `Screen.devicePixelRatio` anywhere in the QML of
   `ui/`, `shell/` and `apps/` except as `PixelGrid.ratio`'s fallback, and on a local hairline formula
   (`1 / Math.max(1, …)`, `Math.round(… * …devicePixelRatio) / …`). `tst_pixelgrid` runs at 1, 1.25 and 2
   (`QT_SCALE_FACTOR`, `scripts/dev/test.sh`), walks Rectangle, Image, MultiEffect, ShaderEffect, Shape and Text (Text: its
   baseline row, the only axis Grassfield's light hinting snaps), includes items at opacity 0 that fade in, and checks device
   positions and sizes.

## Consequences

- No new dependency, service, language or directory. `Grassfield.Ui` gains one public type.
- At 1x nothing moves (every function is the identity on whole logical values); half-pixel tokens snapped at their use
  (`menubar.statusItemPadding` 8.5, `files.groupButtonWidth` 46.5) land on a whole pixel at 1x too.
- At 1.25 hairlines are one device pixel (0.8 logical) instead of 0.625, positions inside components snap to the device grid,
  and sizes declared by components are whole device pixels. At 2 every function agrees with the old `Screen` formulas.
- Offscreen tests cannot reproduce the screen/window mismatch (`QT_SCALE_FACTOR` gives both the same ratio): the static check
  of decision 7 is what keeps the mismatch from coming back. The live check of the audit, section 8, item 1, is owed by the
  owner (`tests/visual/probes/pixel-ratio-app.qml`, `pixel-ratio-layer.qml`).
- The plugin's titlebar already rounds in device pixels (`compositor/src/Titlebar.cpp`); its line and capsule edge are aligned
  with this rule in the plugin part of this change (P6, P7).
