pragma ComponentBehavior: Bound
import qs.platform
import qs.lib
import qs.services
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Grassfield.Ui
import "ClientChrome.js" as ClientChrome
import "Layout.js" as Layout
import "V2.js" as V2
import "Motion.js" as Motion
import "../lib/PointerGate.js" as PointerGate
import "DesktopRow.js" as DesktopRow
import "../dock/Geometry.js" as DockGeometry
import "../platform/WindowTiling.js" as WindowTiling

// Overview surface, one per screen: a full-screen layer-shell overlay below the menu bar with a
// Spaces bar on top and the windows of the output's current workspace laid out.
// v1 (thumbnail mode): a dimmed, blurred backdrop and live thumbnails (ScreencopyView of the toplevel).
// v2 (`!controller.thumbnailMode`): this surface is the transparent chrome of the compositor's overview
// (namespace grassfield-overview, Overlay, keyboard Exclusive on every output while open): the dim is OverviewBackdrop on the Bottom
// layer, the real windows are transformed by the compositor, and the per-window items below are only the hit areas
// (surface + titlebar band), the selection outline, the drag ghost and the label anchor.
//
// Spaces tiles (v1): window count and app icons, no capture of the workspace.
// Zoom: thumbnails interpolate from the real window rectangle to the layout rectangle.
// Reduce Motion: geometry does not move, everything crossfades in at most motionReducedMax.
Variants {
    id: root

    required property var controller

    model: Screens.list

    // Quickshell qmltypes mark PanelWindow uncreatable (metadata quirk); suppress just this warning.
    // qmllint disable uncreatable-type
    PanelWindow {
        // qmllint enable uncreatable-type
        id: win

        required property ShellScreen modelData

        readonly property string screenName: modelData ? modelData.name : ""
        readonly property bool shown: root.controller.open
        readonly property bool v2: !root.controller.thumbnailMode
        // Every chrome is Exclusive while open (Hyprland sends pointer input to Exclusive layers only); when the close
        // starts the non-holders drop to None, then the holder (V2.keyboardPlan). The focus itself comes from the
        // compositor plugin (`overview-focus`) or, without it, from the controller's checked retry.
        readonly property bool holdsKeyboard: root.controller.keyboardPlan[screenName] === "exclusive"

        // 0 = windows at their real place, 1 = fully laid out. While a swipe drives the Overview, the fingers' progress
        // (Overview.gesture, CIO-01). Linear in time: each element eases on its own (Motion.elementProgress).
        property real progress: shown && root.controller.gesture.progress >= 0 ? root.controller.gesture.progress : (shown ? 1 : 0)
        // The opening (cahier des charges R-7.7; docs/design-system.md section 8): the desktops row comes down, the windows glide
        // to their places one after another (motion.overviewStagger apart, in reading order), the minimized strip rises; each over
        // motion.overviewOpen on the enter curve, the whole within overview.openCeiling. While the stage is "open" (an open, or a
        // swipe that holds it) the staggered timeline applies; a close plays every element together over motion.overviewOpen.
        // Reduce Motion: nothing moves, the surface fades in and out within motion.reducedMax.
        readonly property bool staggered: root.controller.stage === "open"
        readonly property var motionSpec: ({
                stagger: Tokens.motionOverviewStagger,
                duration: Tokens.motionOverviewOpen,
                ceiling: Tokens.overviewOpenCeiling,
                curve: Tokens.motionCurveEnter
            })
        readonly property int windowCount: winKeys.length
        // How long the opening of this output's windows lasts, in ms.
        readonly property real openTimeline: Motion.timeline(windowCount, Tokens.motionOverviewStagger, Tokens.motionOverviewOpen, Tokens.overviewOpenCeiling)
        // The windows' places in reading order (the stagger's order).
        readonly property var staggerRanks: Motion.ranks(V2.readingOrder(placement.rects))
        // The desktops row and the minimized strip move with the first window.
        readonly property real rowProgress: Appearance.reduceMotion ? 1 : Motion.elementProgress(progress, staggered, 0, windowCount, motionSpec)
        // The strip rises from as far below as it is tall.
        readonly property real stripShift: (1 - rowProgress) * stripReserve

        // Windows of the current workspace and the Spaces of this output, kept while the
        // closing animation runs. Reactive on Hyprland data and on window/workspace events.
        readonly property var liveWins: shown ? Compositor.windowsOn(screenName, Compositor.topologyRevision) : null
        readonly property var liveSpaces: shown ? Compositor.spacesOn(screenName, Compositor.topologyRevision) : null
        property var wins: []
        property var spaces: []
        property var winKeys: []
        property var byKey: ({})

        // Selection: window address ("" none, or a window of another output) or, in Spaces mode on this output, the tile
        // index (windows mode = -1). The state lives in the controller (one selection across outputs: the keyboard
        // reaches whichever chrome Hyprland picked, so the keys cannot depend on the output they arrive on).
        readonly property string selected: byKey[root.controller.selected] ? root.controller.selected : ""
        // The window the ring and the name belong to: the selected one (hover, keys) or, until the user has chosen, the window
        // that was active when the overview opened (the frontmost window is the one the eye lands on).
        readonly property string marked: selected !== "" ? selected : (byKey[root.controller.previousAddress] ? root.controller.previousAddress : "")
        // Where the marked window's name is drawn (the names it would cover step aside).
        property var markedName: null
        readonly property int spaceFocus: root.controller.spaceScreen === screenName ? root.controller.spaceFocus : -1
        readonly property int minFocus: root.controller.minScreen === screenName ? root.controller.minFocus : -1
        // Drag state.
        property string dragKey: ""
        property point dragPoint: Qt.point(0, 0)
        property int dropIndex: -1

        readonly property real barBottom: Tokens.overviewBarHeight

        // Minimized windows (O7; cahier des charges § 6.4: a separate row below a divider, smaller than the open windows): the ones the shell
        // minimized, on the output that has the Dock (the tiles of the Dock are there). Kept while the close animation runs.
        readonly property bool hasMinimized: Compositor.dockScreenName === "" || Compositor.dockScreenName === screenName
        readonly property var liveMinimized: shown ? (hasMinimized ? Compositor.minimized : []) : null
        property var minimizedItems: []
        // Test hook data: the capture sizes of the minimized tiles by window address (see statusData).
        property var captureInfo: ({})
        readonly property var tileSpec: ({
                w: Tokens.overviewMinimizedWidth,
                h: Tokens.overviewMinimizedHeight,
                label: Tokens.overviewMinimizedLabelHeight,
                gap: Tokens.overviewMinimizedGap,
                pad: Tokens.overviewMinimizedPad
            })
        readonly property real stripReserve: Layout.stripHeight(minimizedItems.length, tileSpec)
        onLiveMinimizedChanged: {
            if (liveMinimized)
                minimizedItems = Layout.capStrip(liveMinimized, Tokens.overviewMinimizedMax);
        }
        // Free region in this window's coordinates (the overlay starts below the menu bar). Taken
        // from the screen, never from the window size, which is 0 until the compositor configures
        // the layer surface.
        // The Dock's area (when it takes space) is reserved, as is the menu bar's (the surface starts below it).
        // Only the output that has the Dock (it is on one output at a time).
        readonly property var dockInsets: Compositor.dockScreenName === "" || Compositor.dockScreenName === screenName ? Settings.dockFootprintFor(screenName, true) : ({left: 0, right: 0, bottom: 0})
        readonly property int dockReserve: dockInsets.bottom
        readonly property var area: Layout.freeArea({
            w: modelData ? modelData.width : 0,
            h: modelData ? modelData.height : 0
        }, {
            menubar: Tokens.menubarHeight,
            barBottom: barBottom,
            margin: Tokens.overviewAreaMargin,
            label: Tokens.overviewLabelHeight,
            dock: dockReserve,
            dockLeft: dockInsets.left,
            dockRight: dockInsets.right,
            strip: stripReserve
        })
        // The strip's tiles and divider, in this window's coordinates (the window starts below the menu bar).
        readonly property var strip: Layout.stripRects(minimizedItems.length, {
            x: Tokens.overviewAreaMargin + dockInsets.left,
            w: (modelData ? modelData.width : 0) - 2 * Tokens.overviewAreaMargin - dockInsets.left - dockInsets.right,
            bottom: (modelData ? modelData.height : 0) - Tokens.menubarHeight - Tokens.overviewAreaMargin - dockReserve
        }, tileSpec)
        // Layout of `wins`, recomputed only when the inputs change (see relayout()).
        property var placement: ({
                scale: Tokens.overviewMaxScale,
                rects: []
            })
        property string layoutSignature: ""

        // The titlebar band of a window: the plugin's strip, or none for a window that draws its own chrome while the plugin
        // advertises that it steps aside (ClientChrome.js; the tag is Hyprland's, set by the session rule gf-client-chrome),
        // nor for a Split View window whose titlebar the plugin keeps away (tiling step 6e, ADR-0036 D73).
        function bandOf(w: var): real {
            const away = !!w && WindowTiling.splitTitleAway(TilingLink.splits, w.address, Compositor.splitTitlesAway);
            return ClientChrome.band(w, Capabilities.has(ClientChrome.FEATURE), Tokens.overviewWindowTitlebarHeight, away);
        }

        // Window rectangles in this window's coordinates, laid out when the window ids, rects or
        // the area actually changed (toplevel refreshes re-deliver identical data).
        function relayout(): void {
            const a = area;
            if (!(a.w > 1 && a.h > 1))
                return;
            // v2: the layout includes the titlebar band the compositor draws above each window (none above a window that
            // draws its own chrome, ADR-0015).
            const input = wins.map(w => V2.layoutInput(w.address, w.x, w.y - Tokens.menubarHeight, w.w, w.h, v2 ? bandOf(w) : 0));
            const sig = Layout.signature(input, a);
            if (sig === layoutSignature)
                return;
            layoutSignature = sig;
            placement = Layout.layout(input, a, {
                maxScale: Tokens.overviewMaxScale,
                gap: Layout.labelAwareGap(Tokens.overviewMinGap, Tokens.overviewLabelHeight, Tokens.spacingSm)
            });
        }
        onAreaChanged: relayout()
        onV2Changed: {
            layoutSignature = "";
            relayout();
        }
        onPlacementChanged: root.controller.layoutChanged()

        // Where the compositor is asked to draw each window's surface (layout coordinates, Shell contract 3).
        // `stagger`: the opening's request, where each window starts motion.overviewStagger after the one before it in reading
        // order (its delayMs, Motion.delay: the chrome's own timeline, within overview.openCeiling); the plugin glides them one
        // after another (docs/design-system.md section 8). A retarget while open sends no delay.
        function v2Rects(stagger: bool): var {
            const out = [];
            for (const w of wins) {
                const r = placedMap[w.address];
                if (!r || w.fullscreen)
                    continue;
                const s = V2.surfaceRect(r, w.w, bandOf(w), modelData.x, modelData.y, Tokens.menubarHeight);
                const rect = {
                    address: w.address,
                    x: s.x,
                    y: s.y,
                    w: s.w,
                    h: s.h
                };
                if (stagger)
                    rect.delayMs = Motion.delay(staggerRanks[w.address] ?? 0, Tokens.motionOverviewStagger, Tokens.motionOverviewOpen, Tokens.overviewOpenCeiling);
                out.push(rect);
            }
            return out;
        }
        readonly property var placedMap: {
            const m = {};
            for (const r of placement.rects)
                m[r.id] = r;
            return m;
        }
        // The desktops, then the two round buttons at the right edge: Mise en place (`sets`, R-6.14.9) and "+".
        readonly property var tiles: spaces.concat([
            {
                sets: true,
                id: 0
            },
            {
                plus: true,
                id: 0
            }
        ])
        // The tiles by their key (the workspace id as text, "sets" and "plus" for the buttons): the row's delegates find their desktop here.
        readonly property var tileByKey: {
            const m = {};
            for (const t of tiles)
                m[win.keyOf(t)] = t;
            return m;
        }
        function keyOf(tile: var): string {
            return tile.plus ? "plus" : tile.sets ? "sets" : String(tile.id);
        }
        // The keyboard is on a desktop's name rather than its miniature (Overview.spaceRow).
        readonly property bool nameRow: root.controller.spaceRow === "name"
        // The selection ring (the keyboard's place, a drop target, the chosen window) in the horizon line's colour where it holds
        // 3.5:1 on the Mist, else the text colour (docs/design-system.md sections 11 and 12.13; DesktopRow.ringColor).
        readonly property color ringColor: DesktopRow.ringColor(Appearance.colors.accentLine, Appearance.colors.materialTint, Appearance.colors.text, Tokens.controlFocusRingMinContrast)
        // Where the pointer was last seen over a window, in the surface; null until it is seen after the Overview opens (PointerGate.js).
        property var pointerAt: null

        function pointerMoved(item: Item, x: real, y: real): bool {
            const at = item.mapToItem(win.contentItem, x, y);
            const moved = PointerGate.moved(win.pointerAt, at.x, at.y);
            win.pointerAt = {x: at.x, y: at.y};
            return moved;
        }

        Connections {
            target: root.controller

            function onOpenChanged(): void {
                win.pointerAt = null;
            }
        }

        // The ring of a window, over the dimmed wallpaper (DesktopRow.windowRing): one line, or two where the picture is too varied for one.
        readonly property var windowRing: DesktopRow.windowRing(Appearance.colors.accentLine,
            Backdrop.wallpaperUnder(screenName, Qt.rect(0, Tokens.menubarHeight, modelData ? modelData.width : 0, modelData ? modelData.height - Tokens.menubarHeight : 0)),
            Appearance.effectiveTransparency > 0 ? Tokens.overviewBackdropOpacity : Tokens.overviewBackdropOpacityOpaque, Tokens.colorBrand.surface, Tokens.colorBrand.forest, Tokens.controlFocusRingMinContrast)
        // Renaming in place (cahier des charges § 6.4): the desktop whose name field is open (its workspace id, 0 for none) and the
        // text it holds, kept here so that a refresh of the row never loses it.
        property int renamingId: 0
        property string renameText: ""
        // The desktop made with + grows into place and opens its name field once it shows (docs/design-system.md section 8).
        property int grownId: 0
        property int pendingRenameId: 0
        // The miniatures shrink to fit the band: the centred row keeps a gap clear of the buttons at the right edge (the same room on
        // the left keeps it centred), width, height and gap scaled together (UI audit 2026-11-05 U14).
        readonly property real tileRoom: (modelData ? modelData.width : 0) - 2 * (2 * Tokens.overviewAddSize + Tokens.spacingSm + Tokens.overviewAddEdgeInset + Tokens.overviewTileGap)
        readonly property real tileFullRow: spaces.length * Tokens.overviewTileWidth + Math.max(0, spaces.length - 1) * Tokens.overviewTileGap
        readonly property real tileScale: tileFullRow > tileRoom && tileFullRow > 0 ? Math.max(0, tileRoom) / tileFullRow : 1
        readonly property real tileW: Tokens.overviewTileWidth * tileScale
        readonly property real tileH: Tokens.overviewTileHeight * tileScale
        readonly property real tileGap: Tokens.overviewTileGap * tileScale
        // The wallpaper this output's desktop shows, under every Desktop miniature (U29).
        readonly property var wallpaper: WallpaperState.lockBackdrop(screenName)
        // One device pixel: the borders and rules stay crisp at a fractional scale (UI audit 2026-11-05, LOW). The ratio is the
        // window's (its devicePixelRatio, PixelGrid, ADR-0073): the ShellScreen's is 2 on a 1.25 output (UI audit of 2026-12-12, C2).
        readonly property real hairline: PixelGrid.hairline(PixelGrid.ratio(win, modelData ? modelData.devicePixelRatio : 1))

        screen: modelData
        // Mapped only while open or animating, as the backdrop (stability audit 2026-11-30, 4.1). It was kept mapped between
        // opens (transparent, no input) so that an open did not pay for a new surface and its first frame; but a mapped
        // full-screen chrome per output held its own graphics context, swap chain and atlases for good (81 MB on one output,
        // 166 MB on three, measured on the audit's bench), a blur pass of the compositor under any update below it (the
        // namespace's layer rule) and no direct scan-out of a full-screen window. Measured cost of the new surface: the
        // chrome's first frame 76 ms after show() instead of 17.5 (median of 10, llvmpipe, which compiles every new
        // context's shaders in software; a GPU context is created in a few ms). The v2 open waits for this chrome to hold
        // the keyboard either way (chromeWait, 600 ms), and the controller and the window items stay loaded between opens.
        readonly property bool active: shown || progress > 0.001
        visible: active
        // Input only while the stage is "open": from the moment a close starts (the "releasing" stage, which `shown` still
        // counts as open, then the close animation, however long a busy GUI thread stretches them) a click belongs to the
        // window under it, as when any other full-screen surface closed (R13 finding M1 on 0f3adf7).
        readonly property bool takesInput: root.controller.stage === "open"
        mask: takesInput ? null : emptyMask
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        // Thumbnails over a full-screen window (the plugin refuses its live windows there): the menu bar is away, so the surface
        // takes its strip too, or the top of the real window would show above the desktops row.
        readonly property bool coversBar: !v2 && Compositor.fullscreenOn(screenName, Compositor.topologyRevision)
        // qmllint disable unqualified unresolved-type
        margins.top: win.coversBar ? 0 : Tokens.menubarHeight
        // qmllint enable unqualified unresolved-type
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: holdsKeyboard ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        WlrLayershell.namespace: "grassfield-overview"
        // qmllint disable missing-type
        // The full-screen blur is re-computed by the compositor every frame while the surface
        // animates (swap up to 1 s); it is applied only once the zoom-in has finished and dropped
        // when the zoom-out starts. The dim animates on its own meanwhile.
        BackgroundEffect.blurRegion: Appearance.effectiveTransparency > 0 && shown && progress >= 1 ? (v2 ? bandBlur : blur) : null
        // qmllint enable missing-type

        Region {
            id: emptyMask
        }

        Region {
            id: blur
            item: backdrop
        }

        // v2: the backdrop is its own surface, so the chrome only blurs behind the Desktops band.
        Region {
            id: bandBlur
            item: band
        }

        Behavior on progress {
            id: progressBehavior

            NumberAnimation {
                // Each step of a swipe is drawn as it comes; the rest of the way animates from there: the opening's timeline
                // towards 1, motion.overviewOpen back to 0 (Reduce Motion: at most motion.reducedMax). Linear: every element eases
                // on its own.
                duration: root.controller.gesture.active ? 0 : Appearance.duration(progressBehavior.targetValue >= 1 ? win.openTimeline : Tokens.motionOverviewOpen)
                easing.type: Easing.Linear
            }
        }

        onLiveWinsChanged: {
            if (!liveWins)
                return;
            wins = liveWins;
            relayout();
            const keys = liveWins.map(w => w.address);
            if (keys.join(",") !== winKeys.join(",")) {
                // The window items are keyed by address (winModel): a window arriving or leaving creates or destroys only its
                // own item, the others glide to their new places. A dragged window that left takes its item and its drag
                // with it (no release or cancel comes): the drag ends here, else hover selection and the title stay off.
                if (dragKey !== "" && keys.indexOf(dragKey) < 0) {
                    dragKey = "";
                    dropIndex = -1;
                }
                winKeys = keys;
            }
            const map = {};
            for (const w of liveWins)
                map[w.address] = w;
            byKey = map;
        }

        onLiveSpacesChanged: {
            if (!liveSpaces)
                return;
            spaces = liveSpaces;
            // The desktop whose name field is open went: the field goes with it and the keyboard comes back to the Overview.
            if (renamingId > 0 && !spaces.some(d => d.id === renamingId))
                cancelRename();
        }

        onShownChanged: {
            if (shown) {
                dragKey = "";
                renamingId = 0;
                pendingRenameId = 0;
                grownId = 0;
                keys.forceActiveFocus();
            } else if (renamingId > 0) {
                // The Overview closes with a name field open: the name it holds is kept.
                commitRename(renameText);
            }
        }

        onHoldsKeyboardChanged: {
            if (holdsKeyboard)
                keys.forceActiveFocus();
        }

        // ---- Actions ----

        // A tile of the minimized strip chosen: the overview closes, then the window is restored and focused.
        function activateMinimized(index: int): void {
            const rec = minimizedItems[index];
            if (rec)
                root.controller.closeAnd({
                    kind: "minimized",
                    toplevel: rec.toplevel
                });
        }

        function activateWindow(key: string): void {
            const info = byKey[key];
            if (info)
                root.controller.closeAnd({
                    kind: "window",
                    address: info.address
                });
            else
                root.controller.closeAnd(null);
        }

        // The window's layouts (TL26): the Overview closes on the window, then the popover of its zoom button opens, for every window, also
        // one that draws its own bar (audit of 2026-12-25, A11-17).
        function arrangeWindow(key: string): void {
            const info = byKey[key];
            if (info && Compositor.canTileHover)
                root.controller.closeAnd({
                    kind: "window",
                    address: info.address,
                    layouts: true
                });
        }

        // Esc / backdrop: closes without a choice; the controller returns to the window that was active at open. An open name
        // field keeps its name first.
        function closeKeepingSpace(): void {
            commitOpenRename();
            root.controller.closeAnd(null);
        }

        function switchSpace(id: int): void {
            root.controller.closeAnd({
                kind: "space",
                id: id
            });
        }

        function addSpace(): void {
            // v2: the compositor ends its overview on a Space switch; the chrome stays on the new, empty Space.
            root.controller.switchingSpace = true;
            const id = Compositor.nextSpaceId();
            root.controller.stayOnSpace = id;
            // The new desktop grows into place and its name field opens (docs/design-system.md section 8, New desktop).
            commitOpenRename();
            grownId = id;
            pendingRenameId = id;
            Compositor.focusSpace(id);
        }

        // ---- Renaming in place (cahier des charges § 6.4; Desktops.rename) ----

        // The desktop of a tile, null for a button or no tile.
        function desktopAt(index: int): var {
            const t = tiles[index];
            return t && t.id > 0 ? t : null;
        }

        function desktopById(id: int): var {
            return spaces.find(s => s.id === id) ?? null;
        }

        // Whether the tile at `index` has a name to edit (a desktop that is not a Split View desktop).
        function canRenameAt(index: int): bool {
            return Desktops.renamable(desktopAt(index));
        }

        function startRename(index: int): void {
            const d = desktopAt(index);
            if (d)
                startRenameId(d.id);
        }

        // Opens the name field of desktop `id`, holding its current name selected (typing replaces it).
        function startRenameId(id: int): void {
            pendingRenameId = 0;
            const d = desktopById(id);
            if (!Desktops.renamable(d) || !root.controller.open || root.controller.stage !== "open")
                return;
            if (renamingId > 0 && renamingId !== id)
                commitRename(renameText);
            renameText = Desktops.labelOf(d);
            renamingId = id;
        }

        // Keeps `text` as the desktop's name (nothing or its default label gives the default back) and gives the keyboard back to
        // the Overview.
        function commitRename(text: string): void {
            const id = renamingId;
            if (id <= 0)
                return;
            renamingId = 0;
            const d = desktopById(id);
            if (d)
                Desktops.rename(d, text);
            if (shown)
                keys.forceActiveFocus();
        }

        // Esc: the name stays as it was.
        function cancelRename(): void {
            renamingId = 0;
            if (shown)
                keys.forceActiveFocus();
        }

        // A click elsewhere in the Overview keeps an open field's name first.
        function commitOpenRename(): void {
            if (renamingId > 0)
                commitRename(renameText);
        }

        function activateTile(index: int): void {
            const tile = tiles[index];
            if (!tile)
                return;
            if (tile.plus)
                addSpace();
            else if (tile.sets)
                root.controller.closeForSets(screenName);
            else
                switchSpace(tile.id);
        }

        // Removes the empty named desktop of a tile (Desktops.removable); nothing for any other. The keyboard goes to its neighbour.
        function removeDesktop(index: int): void {
            const d = desktopAt(index);
            if (!d || !Desktops.removable(d))
                return;
            if (win.spaceFocus === index && index > 0)
                root.controller.spaceFocus = index - 1;
            Desktops.remove(d);
        }

        // Tile index under a point in window coordinates, -1 for none.
        function tileIndexAt(point: point): int {
            for (let i = 0; i < tileRepeater.count; i++) {
                const item = tileRepeater.itemAt(i);
                if (!item)
                    continue;
                const p = item.mapFromItem(contentRoot, point.x, point.y);
                if (p.x >= 0 && p.y >= 0 && p.x <= item.width && p.y <= item.height)
                    return i;
            }
            return -1;
        }

        // A drop of window `key` on Desktop tile `index` moves it: not on a button, the Desktop shown, a Split View Desktop, nor for a
        // member of one (WindowTiling.dropAllowed, ADR-0036 D72).
        function dropAllowed(key: string, index: int): bool {
            const info = win.byKey[key];
            const tile = win.tiles[index];
            return !!info && !!tile && tile.id > 0 && !tile.active && WindowTiling.dropAllowed(TilingLink.splits, info.address, tile.id);
        }

        function dropWindow(key: string, index: int): void {
            if (win.dropAllowed(key, index))
                Compositor.moveGroupToSpace(win.byKey[key].address, win.tiles[index].id); // with its tile group (TL29)
        }

        // Overview.dropProbe's share (a dev-session test hook; the follow-up of #78: the drop rule had no test past
        // WindowTiling.dropAllowed): window `address` dropped on Desktop `spaceId` through this output's own drop path. "" when
        // this output's Overview shows neither; else "moved" or "refused" (dropAllowed), dropWindow having run either way.
        function probeDrop(address: string, spaceId: int): string {
            const key = Object.keys(win.byKey).find(k => WindowTiling.hexAddress(k) === WindowTiling.hexAddress(address)) ?? "";
            const index = win.tiles.findIndex(t => t.id > 0 && t.id === spaceId);
            if (key === "" || index < 0)
                return "";
            const allowed = win.dropAllowed(key, index);
            win.dropWindow(key, index);
            return allowed ? "moved" : "refused";
        }

        // Used by the controller's arrow-key navigation: the window next to `key` in a direction on this output ("" none).
        function neighborOf(key: string, dir: string): string {
            const rects = placement.rects;
            const at = rects.findIndex(r => r.id === key);
            if (at < 0)
                return "";
            const next = Layout.neighbor(rects, at, dir);
            return next >= 0 ? rects[next].id : "";
        }

        // Size of the laid-out area (the window below the menu bar) and the position (0..1) of a window's centre across
        // `dir`'s axis: what the next output's entry window is chosen from.
        function areaSize(): var {
            return {
                w: Math.max(1, modelData.width),
                h: Math.max(1, modelData.height - Tokens.menubarHeight)
            };
        }

        function crossFraction(key: string, dir: string): real {
            const r = placedMap[key];
            if (!r)
                return 0.5;
            const a = areaSize();
            return (dir === "left" || dir === "right") ? (r.y + r.h / 2) / a.h : (r.x + r.w / 2) / a.w;
        }

        function entryFor(dir: string, crossFrac: real): string {
            return V2.entryWindow(placement.rects, dir, crossFrac, areaSize());
        }

        function activeTileIndex(): int {
            return Math.max(0, spaces.findIndex(s => s.active));
        }

        // Test hook: the Desktop tiles (the Desktops, then the two buttons) as laid out now, in OUTPUT coordinates (the window starts
        // below the menu bar): [{id, plus, sets, active, x, y, w, h}]. Tests click these, never a copy of the layout constants.
        function tileRects(): var {
            const out = [];
            for (let i = 0; i < tileRepeater.count; i++) {
                const item = tileRepeater.itemAt(i) as Item;
                if (!item)
                    continue;
                const p = item.mapToItem(contentRoot, 0, 0);
                const t = tiles[i];
                out.push({
                    id: t.id,
                    plus: t.plus === true,
                    sets: t.sets === true,
                    active: t.active === true,
                    x: Math.round(p.x),
                    y: Math.round(p.y + Tokens.menubarHeight),
                    w: Math.round(item.width),
                    h: Math.round(item.height)
                });
            }
            return out;
        }

        function statusData(): var {
            return {
                name: screenName,
                minimized: minimizedItems.map((m, i) => ({
                            address: m.address,
                            appId: m.appId,
                            title: m.title,
                            capture: captureInfo[m.address] ?? null,
                            rect: strip.rects[i] ? {
                                x: Math.round(strip.rects[i].x),
                                y: Math.round(strip.rects[i].y + Tokens.menubarHeight),
                                w: Math.round(strip.rects[i].w),
                                h: Math.round(strip.rects[i].h)
                            } : null
                        })),
                minFocus: minFocus,
                tileRects: tileRects(),
                v2: v2,
                v2Rects: v2 ? v2Rects(false) : [],
                width: width,
                height: height,
                progress: progress,
                scale: placement.scale,
                selected: selected,
                marked: marked,
                spaceFocus: spaceFocus,
                windows: wins.map(w => ({
                            address: w.address,
                            appId: w.appId,
                            title: w.title,
                            real: {
                                x: w.x,
                                y: w.y - Tokens.menubarHeight,
                                w: w.w,
                                h: w.h
                            },
                            rect: placedMap[w.address] ? {
                                x: placedMap[w.address].x,
                                y: placedMap[w.address].y,
                                w: placedMap[w.address].w,
                                h: placedMap[w.address].h
                            } : null
                        })),
                spaceRow: root.controller.spaceRow,
                renaming: renamingId,
                spaces: spaces.map(s => ({
                            id: s.id,
                            name: s.name,
                            label: Desktops.labelOf(s),
                            named: Desktops.named(s),
                            active: s.active,
                            windowCount: s.windowCount
                        }))
            };
        }

        Item {
            id: contentRoot
            anchors.fill: parent
            anchors.topMargin: win.coversBar ? Tokens.menubarHeight : 0
            visible: win.active
            Accessible.role: Accessible.Pane
            Accessible.name: qsTr("Overview")

            // The chrome holds the keyboard (wl_keyboard enter): the compositor accepts the layout from now on.
            readonly property bool chromeActive: Window.active
            onChromeActiveChanged: root.controller.onChromeChanged(win.screenName, chromeActive)

            // Closing (releasing, then the animation): a press the compositor still delivered here, before the empty mask
            // landed (late whenever the GUI thread was busy), is swallowed, never choosing the thumbnail under it. It never
            // stands between a click and a window: once the empty mask landed no press reaches this surface.
            MouseArea {
                anchors.fill: parent
                z: 1000
                visible: !win.takesInput
                acceptedButtons: Qt.AllButtons
            }

            // v1's backdrop: the output's wallpaper at its own place, as v2 shows it behind the live windows. The real windows are
            // still on screen under this surface: with nothing over them they stood, sharp, between the thumbnails (audit of
            // 2026-12-24, D6). Only while the thumbnails are the mode, made at the first such opening.
            Loader {
                anchors.fill: parent
                anchors.topMargin: -Tokens.menubarHeight
                active: win.active && !win.v2
                opacity: win.progress

                sourceComponent: MiniDesktop {
                    wallpaper: win.wallpaper
                    screenW: win.modelData ? win.modelData.width : 0
                    screenH: win.modelData ? win.modelData.height : 0

                    // Under a wallpaper this shell cannot draw (none recorded yet), the plain ground still covers the windows.
                    Rectangle {
                        anchors.fill: parent
                        z: -1
                        color: Appearance.colors.windowBackground
                    }
                }
            }

            // The dim (v1; v2 draws it on its own Bottom-layer surface, this one is transparent but still takes the click). A
            // click on it closes Overview.
            Rectangle {
                id: backdrop
                anchors.fill: parent
                anchors.topMargin: win.coversBar ? -Tokens.menubarHeight : 0
                color: win.v2 ? "transparent" : Appearance.withAlpha(Appearance.colors.shadow, Appearance.effectiveTransparency > 0 ? Tokens.overviewBackdropOpacity : Tokens.overviewBackdropOpacityOpaque)
                opacity: win.progress

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.AllButtons
                    onPressed: {
                        win.closeKeepingSpace();
                    }
                }
            }

            // Keyboard: arrows move the selection, Return focuses, Tab cycles the Spaces bar, Esc closes.
            Item {
                id: keys
                focus: true
                Accessible.ignored: true

                Keys.onPressed: event => {
                    // Not open (releasing or closed): run nothing and let the key through.
                    if (!V2.keysEnabled(root.controller.stage)) {
                        event.accepted = false;
                        return;
                    }
                    const c = root.controller;
                    event.accepted = true;
                    switch (event.key) {
                    case Qt.Key_Escape:
                        // Release-then-act as for the other actions: staying on a Space just
                        // created with "+" instead of returning to the previous one.
                        win.closeKeepingSpace();
                        break;
                    case Qt.Key_Return:
                    case Qt.Key_Enter:
                        c.activateSelection();
                        break;
                    case Qt.Key_Tab:
                        c.cycle((event.modifiers & Qt.ShiftModifier) ? -1 : 1);
                        break;
                    case Qt.Key_Backtab:
                        c.cycle(-1);
                        break;
                    case Qt.Key_Left:
                        c.arrow("left");
                        break;
                    case Qt.Key_Right:
                        c.arrow("right");
                        break;
                    case Qt.Key_Down:
                        c.arrow("down");
                        break;
                    case Qt.Key_Up:
                        c.arrow("up");
                        break;
                    case Qt.Key_Menu:
                        // As the other button on the selected window.
                        win.arrangeWindow(c.selected);
                        break;
                    case Qt.Key_Delete:
                    case Qt.Key_Backspace:
                        // Only on an empty named desktop (its miniature or its name): else the key does nothing.
                        win.removeDesktop(win.spaceFocus);
                        break;
                    default:
                        event.accepted = false;
                    }
                }
            }

            // The row of named desktops (cahier des charges § 6.4; docs/design-system.md section 12.13): a full-width band of Mist
            // across the top with a hairline under it, the desktops' miniatures centred with their names under them, the round
            // add button at the right edge. The current desktop wears the horizon line along its top edge (R-4.1.8's line, as the
            // active window does); the keyboard's place and a drop target take the selection ring. A name is renamed in place:
            // double click on it, or Return on it from the keyboard (the name stop under each miniature).
            Item {
                id: bar
                width: win.width
                height: Tokens.overviewBarHeight
                // It comes down from above the screen's edge as the Overview opens (R-7.7); under Reduce Motion it fades.
                y: -(1 - win.rowProgress) * height
                opacity: Appearance.reduceMotion ? win.progress : win.rowProgress
                Accessible.role: Accessible.List
                Accessible.name: qsTr("Named Desktops")

                // The band: the Overview's Mist, the overlay class (docs/design-system.md sections 4.3 and 12.13). No dew rim along
                // the screen's top edge; the hairline under it is its edge.
                Material {
                    id: band
                    mistClass: "overlay"
                    anchors.fill: parent
                    radius: 0
                    shadowEnabled: false
                    highlightEnabled: false
                    borderEnabled: false

                    Rectangle {
                        anchors.bottom: parent.bottom
                        width: parent.width
                        height: win.hairline
                        color: Appearance.withAlpha(Appearance.colors.materialBorder, Tokens.materialSeparatorOpacity)
                    }

                    // The band is not a click-through: a click on it is not "outside the windows".
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.AllButtons
                        onPressed: win.commitOpenRename()
                    }
                }

                // Keyed by desktop (its workspace id; "sets" and "plus" for the buttons): a desktop that comes or goes adds or removes its
                // own tile, the others keep theirs (and an open rename field) and glide to their new places.
                Repeater {
                    id: tileRepeater
                    model: ScriptModel {
                        values: win.tiles.map(t => ({
                                    key: win.keyOf(t)
                                }))
                        objectProp: "key"
                    }

                    delegate: Item {
                        id: tile

                        required property var modelData
                        required property int index

                        readonly property string key: modelData.key
                        readonly property var desk: win.tileByKey[key] ?? ({id: 0, windows: []})
                        // One of the two round buttons, not a desktop.
                        readonly property bool isButton: key === "plus" || key === "sets"
                        readonly property bool dropTarget: win.dragKey !== "" && win.dropIndex === index && win.dropAllowed(win.dragKey, index)
                        // The keyboard on the miniature, or on the name under it (Overview.spaceRow).
                        readonly property bool focused: win.spaceFocus === index && !win.nameRow
                        readonly property bool nameFocused: win.spaceFocus === index && win.nameRow
                        readonly property bool renaming: !isButton && desk.id === win.renamingId && win.renamingId > 0
                        readonly property int count: win.spaces.length
                        readonly property real rowWidth: count * win.tileW + Math.max(0, count - 1) * win.tileGap

                        // Miniatures centred on the band (shrunk to fit it, win.tileScale); the buttons are round 32 buttons at the
                        // right edge, "+" the last.
                        width: isButton ? Tokens.overviewAddSize : win.tileW
                        height: isButton ? Tokens.overviewAddSize : win.tileH + Tokens.overviewTileLabelGap + Tokens.overviewTileLabelHeight
                        x: isButton ? win.width - Tokens.overviewAddSize - Tokens.overviewAddEdgeInset - (key === "sets" ? Tokens.overviewAddSize + Tokens.spacingSm : 0) : (win.width - rowWidth) / 2 + index * (win.tileW + win.tileGap)
                        y: isButton ? Tokens.overviewBarTopMargin + (win.tileH - Tokens.overviewAddSize) / 2 : Tokens.overviewBarTopMargin
                        // A desktop added or removed while the Overview is open: the others move aside (docs/design-system.md
                        // section 8, New desktop: motion.normal on the panel curve); never during the opening, never under Reduce Motion.
                        Behavior on x {
                            enabled: win.progress >= 1 && !Appearance.reduceMotion
                            NumberAnimation {
                                duration: Appearance.duration(Tokens.motionNormal)
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Appearance.curvePanel
                            }
                        }
                        // The desktop made with + grows from overview.newDesktopScale to its size (section 8); under Reduce Motion it
                        // appears.
                        property real grow: 1
                        transform: Scale {
                            origin.x: tile.width / 2
                            origin.y: win.tileH / 2
                            xScale: tile.grow
                            yScale: tile.grow
                        }
                        NumberAnimation {
                            id: growAnim
                            target: tile
                            property: "grow"
                            to: 1
                            duration: Appearance.duration(Tokens.motionNormal)
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Appearance.curvePanel
                        }
                        // The desktop's id from the key (the tile map may not have it yet in the turn that creates the tile).
                        readonly property int deskId: isButton ? 0 : Number(key)
                        Component.onCompleted: {
                            if (tile.deskId > 0 && tile.deskId === win.grownId) {
                                win.grownId = 0;
                                if (!Appearance.reduceMotion) {
                                    tile.grow = Tokens.overviewNewDesktopScale;
                                    growAnim.start();
                                }
                            }
                            if (tile.deskId > 0 && tile.deskId === win.pendingRenameId) {
                                const id = tile.deskId;
                                Qt.callLater(() => win.startRenameId(id));
                            }
                        }

                        // What the desktop is called: its own name, "Desktop N" by its position, or its pair's apps (Desktops.labelOf).
                        readonly property string tileLabel: isButton ? "" : Desktops.labelOf(desk)
                        Accessible.role: Accessible.Button  // button-ok: a desktop's tile in the strip
                        Accessible.name: key === "plus" ? qsTr("Add Desktop") : key === "sets" ? qsTr("Mise en Place") : tileLabel
                        Accessible.description: !isButton && desk.active ? qsTr("Current desktop") : ""
                        Accessible.focused: tile.focused

                        Accessible.onPressAction: win.activateTile(index)

                        Rectangle {
                            id: face
                            height: tile.isButton ? Tokens.overviewAddSize : win.tileH
                            width: tile.isButton ? Tokens.overviewAddSize : win.tileW
                            radius: tile.isButton ? height / 2 : Tokens.overviewThumbRadius
                            // A button is a bare symbol at rest, a light circle under the pointer or the keyboard; a miniature the
                            // material's fill, under its picture, and the shared hover ink over it (a drop target wears the drop ring).
                            color: tile.isButton ? "transparent" : Appearance.withAlpha(Appearance.colors.fill, Tokens.materialFillOpacity)
                            border.width: tile.isButton ? 0 : win.hairline
                            border.color: Appearance.withAlpha(Appearance.colors.materialBorder, Tokens.materialBorderOpacity)

                            Rectangle {
                                objectName: "buttonLight"
                                anchors.fill: parent
                                radius: parent.radius
                                visible: opacity > 0
                                color: Appearance.withAlpha(Appearance.colors.knob, Appearance.dark ? Tokens.overviewAddFillOpacityDark : Tokens.overviewAddFillOpacity)
                                border.width: win.hairline
                                border.color: face.border.color
                                opacity: tile.isButton && (tileMouse.containsMouse || tile.focused) ? 1 : 0
                                HoverFade on opacity {}
                            }

                            // The selection ring outside the miniature, so the picture keeps its size: the keyboard's place, in the
                            // horizon line's colour (win.ringColor). A drop target wears the one drop ring (DropRing).
                            SelectionRing {
                                objectName: "desktopRing"
                                shapeRadius: parent.radius
                                visible: tile.focused && !tile.dropTarget
                                ringColor: win.ringColor
                            }

                            DropRing {
                                active: tile.dropTarget
                                shapeRadius: parent.radius
                            }

                            // A real miniature of the desktop: its windows at their place, captured, not a grey tile with icons.
                            MiniDesktop {
                                visible: !tile.isButton
                                anchors.fill: parent
                                anchors.margins: face.border.width
                                windows: tile.isButton ? [] : (tile.desk.windows ?? [])
                                screenW: tile.isButton ? 0 : (tile.desk.screenW ?? 0)
                                screenH: tile.isButton ? 0 : (tile.desk.screenH ?? 0)
                                capture: !tile.desk.active
                                wallpaper: win.wallpaper
                                radius: face.radius - face.border.width
                            }

                            // Over the picture, which hid the plate's own hover (VQ-096).
                            HoverInk {
                                objectName: "miniatureHover"
                                radius: parent.radius
                                hovered: !tile.isButton && tileMouse.containsMouse
                                pressed: !tile.isButton && tileMouse.pressed
                            }

                            // The current desktop's horizon line: window.activeLineHeight of colors.accentLine along the top edge, clipped
                            // by the corners (R-4.1.8, docs/design-system.md section 12.2). It never animates.
                            Item {
                                objectName: "desktopHorizon"
                                visible: !tile.isButton && tile.desk.active === true
                                width: face.width
                                height: Tokens.windowActiveLineHeight
                                clip: true

                                Rectangle {
                                    width: face.width
                                    height: face.height
                                    radius: face.radius
                                    color: Appearance.colors.accentLine
                                }
                            }

                            Icon {
                                visible: tile.isButton
                                anchors.centerIn: parent
                                size: Tokens.overviewAddGlyphSize
                                name: tile.key === "sets" ? "arrange" : "plus"
                                color: Appearance.colors.text
                            }
                        }

                        MouseArea {
                            id: tileMouse
                            width: face.width
                            height: face.height
                            hoverEnabled: true
                            onClicked: {
                                win.commitOpenRename();
                                win.activateTile(tile.index);
                            }
                        }

                        // An empty named desktop can be removed (any other empty one goes by itself): the round x on the miniature's
                        // corner, under the pointer or with the keyboard on it, where Delete does the same (Desktops.removable).
                        Item {
                            id: removeDisc
                            objectName: "desktopRemove"
                            readonly property bool offered: !tile.isButton && !tile.renaming && Desktops.removable(tile.desk)
                            x: -width / 3
                            y: -height / 3
                            z: 2
                            width: Tokens.notificationCloseSize
                            height: width
                            visible: opacity > 0
                            opacity: offered && (tileMouse.containsMouse || removeHover.hovered || tile.focused) ? 1 : 0
                            HoverFade on opacity {}

                            Rectangle {
                                anchors.fill: parent
                                radius: width / 2
                                color: Appearance.withAlpha(Appearance.mistTintOn(win.screenName, Appearance.dark), Appearance.fixedMistAlpha(Tokens.notificationCloseTintOpacity))
                                border.width: win.hairline
                                border.color: Appearance.withAlpha(Appearance.colors.materialBorder, Tokens.materialBorderOpacity * Tokens.notificationCloseBorderScale)
                            }

                            HoverHandler {
                                id: removeHover
                            }

                            ToolButton {
                                anchors.fill: parent
                                compact: true
                                capsule: true
                                dimsWithWindow: false
                                focusPolicy: Qt.NoFocus
                                iconName: "close-glyph"
                                accessibleName: qsTranslate("OverviewWindow", "Remove %1").arg(tile.tileLabel)
                                onClicked: win.removeDesktop(tile.index)
                            }
                        }

                        Tooltip {
                            // Under its button, inside the display.
                            x: Math.min((face.width - width) / 2, win.width - tile.x - width - Tokens.spacingXs)
                            y: face.height + Tokens.spacingXs
                            z: 10
                            text: tile.isButton ? tile.Accessible.name : ""
                            shown: tile.isButton && tileMouse.containsMouse

                        }

                        // The name under the miniature (13; the current desktop's in the title weight, a second cue besides the
                        // line). Elided when too long, the full name in a tooltip (R-8.5).
                        Item {
                            id: nameBox
                            visible: !tile.isButton
                            anchors.top: face.bottom
                            anchors.topMargin: Tokens.overviewTileLabelGap
                            width: parent.width
                            height: Tokens.overviewTileLabelHeight

                            ElidedText {
                                id: nameText
                                // Its own tooltip (desktopNameTip, under the name area) shows the whole name.
                                tipEnabled: false
                                objectName: "desktopName"
                                visible: !tile.renaming
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(implicitWidth, parent.width)
                                horizontalAlignment: Text.AlignHCenter
                                text: tile.tileLabel
                                textFormat: Text.PlainText
                                color: Appearance.colors.text
                                font.family: Appearance.fontFamily
                                font.pixelSize: Tokens.typographyBodySize
                                font.weight: tile.desk.active === true ? Tokens.typographyTitleWeight : Tokens.typographySmallWeight
                            }

                            // The keyboard on the name (Down from the miniature): the ring around it, round a control-cornered box
                            // a little wider than the name; Return renames.
                            Item {
                                anchors.centerIn: nameText
                                width: nameText.width + 2 * Tokens.spacingXs
                                height: parent.height

                                SelectionRing {
                                    objectName: "desktopNameRing"
                                    visible: tile.nameFocused && !tile.renaming
                                    shapeRadius: Tokens.radiusControl
                                    ringColor: win.ringColor
                                }
                            }

                            // Double click renames; a single click goes to the desktop, as a click on its miniature does, once the
                            // double click's time has passed.
                            MouseArea {
                                id: nameMouse
                                anchors.fill: parent
                                enabled: !tile.renaming
                                hoverEnabled: true
                                onClicked: {
                                    win.commitOpenRename();
                                    nameClick.restart();
                                }
                                onDoubleClicked: {
                                    nameClick.stop();
                                    win.startRename(tile.index);
                                }
                            }

                            Timer {
                                id: nameClick
                                interval: Application.styleHints.mouseDoubleClickInterval
                                onTriggered: win.activateTile(tile.index)
                            }

                            Accessible.role: Accessible.Button  // button-ok: a desktop's name under its tile (rename)
                            Accessible.name: qsTr("Rename %1").arg(tile.tileLabel)
                            Accessible.ignored: tile.isButton || !Desktops.renamable(tile.desk)
                            Accessible.focused: tile.nameFocused

                            Accessible.onPressAction: win.startRename(tile.index)

                            Tooltip {
                                objectName: "desktopNameTip"
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: parent.height + Tokens.spacingXs
                                z: 10
                                text: tile.tileLabel
                                shown: nameMouse.containsMouse && nameText.truncated && !tile.renaming
                            }

                            // The rename field (cahier des charges § 6.4: renamable in place): Return or leaving the field keeps the
                            // name, Esc keeps the old one, nothing gives the default back (Desktops.rename).
                            // The shared field (TextField: one fill, one height, control.fieldHeight, the focus ring outside it; UI
                            // audit of 2026-12-12, K5: it was a field of its own edged in the ring colour), centred on the name.
                            TextField {
                                id: nameField
                                objectName: "desktopNameField"
                                visible: tile.renaming
                                anchors.centerIn: parent
                                width: parent.width
                                enabled: tile.renaming
                                horizontalAlignment: TextInput.AlignHCenter
                                clip: true
                                accessibleName: qsTr("Desktop name")
                                // At most overview.desktopNameMax characters counted as DesktopNames.clean counts them, in code points
                                // (maximumLength counts UTF-16 units: a name of emoji stopped at half the limit).
                                onTextEdited: {
                                    const points = [...text];
                                    if (points.length > Tokens.overviewDesktopNameMax) {
                                        const at = cursorPosition;
                                        text = points.slice(0, Tokens.overviewDesktopNameMax).join("");
                                        cursorPosition = Math.min(at, text.length);
                                    }
                                    win.renameText = text;
                                }
                                Keys.onReturnPressed: event => {
                                    event.accepted = true;
                                    win.commitRename(text);
                                }
                                Keys.onEnterPressed: event => {
                                    event.accepted = true;
                                    win.commitRename(text);
                                }
                                Keys.onEscapePressed: event => {
                                    event.accepted = true;
                                    win.cancelRename();
                                }
                                Keys.onTabPressed: event => {
                                    event.accepted = true;
                                    win.commitRename(text);
                                }
                                Keys.onBacktabPressed: event => {
                                    event.accepted = true;
                                    win.commitRename(text);
                                }
                                // Leaving the field another way (a click elsewhere, the Overview closing) keeps what it holds.
                                onActiveFocusChanged: {
                                    if (!activeFocus && tile.renaming)
                                        win.commitRename(text);
                                }
                            }
                        }

                        onRenamingChanged: {
                            if (renaming)
                                Qt.callLater(tile.focusField);
                        }

                        function focusField(): void {
                            if (!tile.renaming)
                                return;
                            nameField.text = win.renameText;
                            nameField.selectAll();
                            nameField.forceActiveFocus();
                        }
                    }
                }
            }

            // Window thumbnails (v1) or hit areas of the transformed real windows (v2). Keyed by window address (audit A-06): a
            // window opening or closing while Overview is open adds or removes its own item only; the others keep their item,
            // their capture and a drag in progress, and glide to the new layout (the tx/ty/tw/th Behaviors).
            Repeater {
                model: ScriptModel {
                    id: winModel
                    values: win.winKeys.map(k => ({
                                address: k
                            }))
                    objectProp: "address"
                }

                delegate: Item {
                    id: thumb

                    required property var modelData
                    readonly property string key: modelData.address

                    readonly property var info: win.byKey[key]
                    readonly property var target: win.placedMap[key]
                    readonly property bool valid: info !== undefined && target !== undefined
                    readonly property bool isSelected: win.marked === key && win.spaceFocus < 0 && win.minFocus < 0
                    readonly property bool dragging: win.dragKey === key

                    // Layout rectangle, animated when the layout changes while open.
                    property real tx: target ? target.x : 0
                    property real ty: target ? target.y : 0
                    property real tw: target ? target.w : 1
                    property real th: target ? target.h : 1
                    property real ox: 0
                    property real oy: 0

                    readonly property real realX: info ? info.x : 0
                    readonly property real realY: info ? info.y - Tokens.menubarHeight : 0
                    readonly property real realW: info ? info.w : 1
                    readonly property real realH: info ? info.h : 1

                    readonly property bool v2: win.v2
                    // Where this window is between its real place (0) and its place in the layout (1): it starts its glide after the
                    // ones before it in reading order (Motion.elementProgress); under Reduce Motion it does not move.
                    readonly property real zoom: Appearance.reduceMotion ? 1 : Motion.elementProgress(win.progress, win.staggered, win.staggerRanks[key] ?? 0, win.windowCount, win.motionSpec)
                    visible: valid
                    // v2: the compositor animates the real window; the item sits at its final rectangle.
                    x: v2 ? tx + ox : realX + (tx - realX) * zoom + ox
                    y: v2 ? ty + oy : realY + (ty - realY) * zoom + oy
                    width: v2 ? Math.max(1, tw) : Math.max(1, realW + (tw - realW) * zoom)
                    height: v2 ? Math.max(1, th) : Math.max(1, realH + (th - realH) * zoom)
                    z: dragging ? 100 : (isSelected ? 2 : 1)
                    opacity: (dragging ? Tokens.overviewDragOpacity : 1) * (Appearance.reduceMotion ? win.progress : 1) * appear
                    // A window that opens while Overview is open fades in at its place while the others make room.
                    property real appear: 1
                    Component.onCompleted: {
                        if (win.progress >= 1 && !Appearance.reduceMotion) {
                            appear = 0;
                            appearAnim.start();
                        }
                    }
                    NumberAnimation {
                        id: appearAnim
                        target: thumb
                        property: "appear"
                        to: 1
                        duration: Appearance.duration(Tokens.motionNormal)
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Appearance.curveEnter
                    }
                    Accessible.role: Accessible.Button  // button-ok: a window's thumbnail
                    Accessible.name: info ? (info.title !== "" ? info.title : Apps.nameFor(info.appId)) : ""
                    Accessible.description: info && info.title !== "" ? Apps.nameFor(info.appId) : ""
                    // The keyboard stays on the Overview: a screen reader says the window the arrows reach from this (R-8.2).
                    Accessible.focused: isSelected
                    Accessible.onPressAction: win.activateWindow(key)

                    // The tiles re-lay out and settle back after a drag; under Reduce Motion they jump (ADR-0039 step 5).
                    Behavior on tx {
                        enabled: win.progress >= 1 && !Appearance.reduceMotion
                        NumberAnimation {
                            duration: Appearance.duration(Tokens.motionNormal)
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Appearance.curve
                        }
                    }
                    Behavior on ty {
                        enabled: win.progress >= 1 && !Appearance.reduceMotion
                        NumberAnimation {
                            duration: Appearance.duration(Tokens.motionNormal)
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Appearance.curve
                        }
                    }
                    Behavior on tw {
                        enabled: win.progress >= 1 && !Appearance.reduceMotion
                        NumberAnimation {
                            duration: Appearance.duration(Tokens.motionNormal)
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Appearance.curve
                        }
                    }
                    Behavior on th {
                        enabled: win.progress >= 1 && !Appearance.reduceMotion
                        NumberAnimation {
                            duration: Appearance.duration(Tokens.motionNormal)
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Appearance.curve
                        }
                    }
                    Behavior on ox {
                        enabled: !thumb.dragging && !Appearance.reduceMotion
                        NumberAnimation {
                            duration: Appearance.duration(Tokens.motionFast)
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Appearance.curve
                        }
                    }
                    Behavior on oy {
                        enabled: !thumb.dragging && !Appearance.reduceMotion
                        NumberAnimation {
                            duration: Appearance.duration(Tokens.motionFast)
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Appearance.curve
                        }
                    }

                    // The live content at a fixed size, scaled to the item (audit A-11): the zoom changes the
                    // scale only, so the two offscreen layers (mask, clipper) are allocated once, not on every frame of the open and
                    // close animation. The radius is the token as drawn, whatever the scale.
                    Item {
                        id: content
                        objectName: "thumbContent"
                        visible: !thumb.v2
                        // The larger of the two ends of the zoom (the real window, its place in the layout): scaled down, never up.
                        width: Math.max(1, thumb.tw, thumb.realW)
                        height: Math.max(1, thumb.th, thumb.realH)
                        transform: Scale {
                            xScale: thumb.width / content.width
                            yScale: thumb.height / content.height
                        }

                        // Rounded mask for the live content.
                        Rectangle {
                            id: maskShape
                            anchors.fill: parent
                            radius: Tokens.overviewThumbRadius * content.width / Math.max(1, thumb.width)
                            visible: false
                            layer.enabled: !thumb.v2
                        }

                        Item {
                            id: clipper
                            anchors.fill: parent
                            layer.enabled: !thumb.v2
                            layer.effect: MultiEffect {
                                maskEnabled: true
                                maskSource: maskShape
                            }

                            Rectangle {
                                anchors.fill: parent
                                color: Appearance.withAlpha(Appearance.colors.materialTint, 1)
                            }

                            ScreencopyView {
                                id: view
                                anchors.fill: parent
                                captureSource: thumb.info && !thumb.v2 ? thumb.info.toplevel : null
                                live: root.controller.profile === "full"
                                paintCursor: false
                                // A single frame can only be requested once the capture context knows
                                // the buffer size (sourceSize); earlier calls warn "Cannot capture frame".
                                readonly property bool ready: captureSource !== null && sourceSize.width > 0 && sourceSize.height > 0
                                property bool snapshotTaken: false
                                function snapshot(): void {
                                    if (!live && ready && !snapshotTaken) {
                                        snapshotTaken = true;
                                        captureFrame();
                                    }
                                }
                                onReadyChanged: snapshot()
                                onLiveChanged: snapshot()
                                onCaptureSourceChanged: snapshotTaken = false
                            }
                        }
                    }

                    // Balanced profile: one captured frame every balancedIntervalMs.
                    Timer {
                        interval: Tokens.overviewBalancedIntervalMs
                        repeat: true
                        running: root.controller.profile === "balanced" && win.shown && thumb.visible && view.ready && !thumb.v2
                        onTriggered: {
                            view.captureFrame();
                        }
                    }

                    // v2: the dragged window stays where the compositor draws it; this ghost follows the pointer.
                    Rectangle {
                        anchors.fill: parent
                        radius: Tokens.overviewThumbRadius
                        color: Appearance.withAlpha(Appearance.colors.accent, Tokens.materialFillOpacity)
                        border.width: Tokens.overviewSelectionWidth // ring-ok: the dragged window's ghost, a filled shape whose edge is part of it
                        border.color: Appearance.colors.accent
                        visible: thumb.v2 && thumb.dragging
                    }

                    // Selection / hover outline: one ring outside the window, the desktops' gap clear of it (UI audit 2026-11-05, LOW:
                    // one ring model for the windows and the desktops), in the horizon line's colour where it shows on the wallpaper
                    // (win.windowRing), with a second line round it where no colour shows on the whole picture.
                    SelectionRing {
                        objectName: "windowRing"
                        shapeRadius: Tokens.overviewThumbRadius
                        ringColor: win.windowRing.ring
                        edgeColor: win.windowRing.edge ?? "transparent"
                        visible: thumb.isSelected
                    }

                    MouseArea {
                        id: thumbMouse
                        property point pressAt: Qt.point(0, 0)
                        property bool moved: false

                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        // The pointer chooses when it moves, not a window that comes under it at rest: opened with the keyboard, the
                        // Overview keeps the window in use (audit of 2026-12-25, A3-35; the Switcher's SW6).
                        onEntered: {
                            if (win.pointerMoved(thumbMouse, mouseX, mouseY) && win.dragKey === "")
                                root.controller.hoverSelect(thumb.key);
                        }
                        onPressed: mouse => {
                            pressAt = mapToItem(contentRoot, mouse.x, mouse.y);
                            moved = false;
                        }
                        onPositionChanged: mouse => {
                            if (!pressed) {
                                if (win.pointerMoved(thumbMouse, mouse.x, mouse.y) && win.dragKey === "" && root.controller.selected !== thumb.key)
                                    root.controller.hoverSelect(thumb.key);
                                return;
                            }
                            if (!(mouse.buttons & Qt.LeftButton))
                                return;
                            const p = mapToItem(contentRoot, mouse.x, mouse.y);
                            const dx = p.x - pressAt.x;
                            const dy = p.y - pressAt.y;
                            if (!moved && Math.hypot(dx, dy) > Tokens.overviewDragThreshold) {
                                moved = true;
                                win.dragKey = thumb.key;
                            }
                            if (moved) {
                                thumb.ox = dx;
                                thumb.oy = dy;
                                win.dragPoint = p;
                                win.dropIndex = win.tileIndexAt(p);
                            }
                        }
                        onReleased: mouse => {
                            if (!moved && mouse.button === Qt.RightButton) {
                                win.arrangeWindow(thumb.key);
                                return;
                            }
                            if (!moved) {
                                win.activateWindow(thumb.key);
                                return;
                            }
                            const index = win.tileIndexAt(mapToItem(contentRoot, mouse.x, mouse.y));
                            const key = thumb.key;
                            win.dragKey = "";
                            win.dropIndex = -1;
                            thumb.ox = 0;
                            thumb.oy = 0;
                            if (index >= 0)
                                win.dropWindow(key, index);
                        }
                        onCanceled: {
                            win.dragKey = "";
                            win.dropIndex = -1;
                            thumb.ox = 0;
                            thumb.oy = 0;
                        }
                    }
                }
            }

            // Minimized windows (O7; cahier des charges § 6.4): a hairline divider and a row of smaller tiles below the open windows.
            // Clicking one (or Return on it) closes the overview and restores that window. The strip rises into place as the
            // Overview opens (R-7.7); under Reduce Motion it fades.
            Rectangle {
                visible: win.minimizedItems.length > 0
                x: win.strip.rects.length > 0 ? win.strip.rects[0].x : 0
                y: win.strip.dividerY + win.stripShift
                width: win.strip.rects.length > 0 ? win.strip.rects[win.strip.rects.length - 1].x + win.strip.rects[win.strip.rects.length - 1].w - x : 0
                height: win.hairline
                opacity: Appearance.reduceMotion ? win.progress : win.rowProgress
                color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
                Accessible.ignored: true
            }

            Repeater {
                    model: win.minimizedItems

                delegate: Item {
                    id: mini

                    required property var modelData
                    required property int index

                    readonly property var box: win.strip.rects[index] ? win.strip.rects[index] : ({x: 0, y: 0, w: 1, h: 1})
                    readonly property var entry: Apps.lookup(modelData.appId)
                    readonly property string name: modelData.title !== "" ? modelData.title : Apps.nameFor(modelData.appId)
                    readonly property bool focused: win.minFocus === index
                    readonly property bool live: root.controller.profile === "full"
                    readonly property var capture: miniView.capture
                    onCaptureChanged: {
                        const all = Object.assign({}, win.captureInfo);
                        all[mini.modelData.address] = capture;
                        win.captureInfo = all;
                    }

                    x: box.x
                    y: box.y + win.stripShift
                    width: box.w
                    height: box.h + Tokens.overviewMinimizedLabelHeight
                    opacity: Appearance.reduceMotion ? win.progress : win.rowProgress
                    Accessible.role: Accessible.Button  // button-ok: a minimized window's thumbnail
                    Accessible.name: qsTr("%1, minimized").arg(name)
                    Accessible.focused: focused
                    Accessible.onPressAction: win.activateMinimized(index)

                    Rectangle {
                        id: plate
                        width: mini.width
                        height: mini.box.h
                        radius: Tokens.overviewThumbRadius
                        // The panel's fill at rest; the neutral selection of an item on glass for the keyboard's (ADR-0039 step
                        // 12, G6), the hover ink under the pointer: the two read apart (UI audit of 2026-12-12, K2: the hover was
                        // the keyboard's selection). The hover shows at once and fades out in motion.fast (owner decision Q-46).
                        color: mini.focused ? Appearance.withAlpha(Appearance.colors.hover, Tokens.materialSelectionOpacity)
                            : Appearance.withAlpha(Appearance.colors.fill, Tokens.materialFillOpacity)

                        Rectangle {
                            objectName: "minimizedHover"
                            anchors.fill: parent
                            radius: parent.radius
                            color: Appearance.withAlpha(Appearance.colors.hover, Tokens.materialHoverOpacity)
                            opacity: miniMouse.containsMouse && !mini.focused ? 1 : 0

                            Behavior on opacity {
                                id: miniHoverFade
                                NumberAnimation {
                                    duration: miniHoverFade.targetValue > 0 ? 0 : Appearance.duration(Tokens.motionFast)
                                    easing.type: Easing.BezierSpline
                                    easing.bezierCurve: Appearance.curve
                                }
                            }
                        }
                        border.width: win.hairline
                        border.color: Appearance.withAlpha(Appearance.colors.materialBorder, Tokens.materialBorderOpacity)

                        ScreencopyView {
                            // Fit inside the plate keeping the aspect ratio; live only in the full profile (a still icon otherwise).
                            readonly property real ratio: implicitWidth > 0 && implicitHeight > 0 ? implicitWidth / implicitHeight : 1
                            readonly property real room: Math.max(1, parent.width - 2 * Tokens.spacingXs)
                            readonly property real roomH: Math.max(1, parent.height - 2 * Tokens.spacingXs)
                            visible: mini.live && hasContent
                            width: ratio >= room / roomH ? room : roomH * ratio
                            height: ratio >= room / roomH ? room / ratio : roomH
                            anchors.centerIn: parent
                            id: miniView
                            // A minimized window does not change: ONE frame is captured, not a live stream (a capture per frame of up to
                            // Tokens.overviewMinimizedMax windows at full resolution was the cost). `constraintSize` is the
                            // tile size for what it limits (the size Quickshell reports for the view; whether the compositor is
                            // asked for a smaller buffer is measured by `overview status` -> minimized[].capture in a nested run).
                            constraintSize: Qt.size(Math.ceil(parent.width), Math.ceil(parent.height))
                            captureSource: mini.live && win.shown ? mini.modelData.toplevel : null
                            live: false
                            paintCursor: false
                            readonly property bool ready: captureSource !== null && sourceSize.width > 0 && sourceSize.height > 0
                            onReadyChanged: if (ready)
                                captureFrame()
                            // Test hook data: what was asked and what came.
                            readonly property var capture: ({
                                    source: [sourceSize.width, sourceSize.height],
                                    implicit: [Math.round(implicitWidth), Math.round(implicitHeight)],
                                    constraint: [Math.round(constraintSize.width), Math.round(constraintSize.height)]
                                })
                        }

                        TintedIcon {
                            anchors.centerIn: parent
                            size: Math.round(parent.height * Tokens.dockMinimizedBadgeScale * 1.5)
                            source: ThemeIcons.appIcon(mini.entry ? mini.entry.icon : mini.modelData.appId, "application-x-executable")
                            asynchronous: true
                        }

                        // The keyboard's: the one selection ring on the plate's own edge, inside it, so the strip's thumbnails keep
                        // their pitch (O7) and neighbours are never covered; the pointer's has the hover ink alone.
                        SelectionRing {
                            objectName: "minimizedRing"
                            inside: true
                            shapeRadius: plate.radius
                            ringColor: win.ringColor
                            visible: mini.focused
                        }
                    }

                    ElidedText {
                        anchors.top: plate.bottom
                        anchors.topMargin: Tokens.spacingXs
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: mini.name
                        textFormat: Text.PlainText
                        color: Appearance.colors.text
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyCaptionSize
                        font.weight: mini.focused ? Tokens.typographyMenuWeight : Tokens.typographySmallWeight
                    }

                    MouseArea {
                        id: miniMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton
                        onClicked: win.activateMinimized(mini.index)
                    }
                }
            }

            // Every window wears its app's icon and name under it (cahier des charges section 6.4; docs/design-system.md section 12.13), no
            // wider than the window, so two neighbours never meet. The marked one (hover, keys) says its title instead, which tells two
            // windows of one app apart, as wide as it needs; a name it would cover steps aside.
            // On a plate in the menu class, as a tooltip (docs/design-system.md section 4.3: the densest class that carries text).
            Repeater {
                model: winModel

                delegate: Material {
                    id: label

                    required property var modelData
                    readonly property string key: modelData.address
                    readonly property bool isMarked: win.marked === label.key && win.spaceFocus < 0
                    readonly property var info: win.byKey[label.key]
                    readonly property var rect: win.placedMap[label.key]
                    readonly property var entry: info ? Apps.lookup(info.appId) : null
                    readonly property string appName: info ? Apps.nameFor(info.appId) : ""
                    readonly property string title: isMarked && info && info.title !== "" ? info.title : appName
                    readonly property real maxWidth: isMarked || !rect ? Tokens.overviewLabelMaxWidth : Math.min(Tokens.overviewLabelMaxWidth, rect.w)

                    objectName: "windowName"
                    mistClass: "menu"
                    visible: info !== undefined && rect !== undefined && box !== null && win.dragKey === ""
                        && (isMarked || win.markedName === null || !win.byKey[win.marked] || win.spaceFocus >= 0 || !Layout.intersects(box, win.markedName))
                    opacity: win.progress >= 1 ? 1 : 0
                    radius: Tokens.overviewLabelHeight / 2
                    shadowEnabled: false
                    width: Math.min(maxWidth, labelRow.implicitWidth + 2 * Tokens.spacingMd)
                    height: Tokens.overviewLabelHeight
                    // Never over another window's rectangle (Layout.labelRect).
                    // The rectangle's index in the placement: placedMap and placement change in one step, but a binding can read one before
                    // the other is re-evaluated (-1 then: no label for that turn, not a TypeError).
                    readonly property int at: rect ? win.placement.rects.indexOf(rect) : -1
                    readonly property var box: at >= 0 ? Layout.labelRect(win.placement.rects, at, width, height, Tokens.spacingSm, {
                        w: win.width,
                        h: win.height
                    }) : null
                    x: box ? box.x : 0
                    y: box ? box.y : 0
                    z: isMarked ? 51 : 50
                    // The window's own button says both (its name, and the app as its description).
                    Accessible.ignored: true

                    Binding {
                        when: label.isMarked && label.box !== null
                        target: win
                        property: "markedName"
                        value: label.box
                        restoreMode: Binding.RestoreNone
                    }

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Appearance.duration(Tokens.motionFast)
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Appearance.curve
                        }
                    }

                    Row {
                        id: labelRow
                        anchors.centerIn: parent
                        spacing: Tokens.spacingSm

                        TintedIcon {
                            size: Tokens.overviewLabelIconSize
                            anchors.verticalCenter: parent.verticalCenter
                            source: ThemeIcons.appIcon(label.entry ? label.entry.icon : "", "application-x-executable")
                            asynchronous: true
                        }

                        ElidedText {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(implicitWidth, Math.max(0, label.maxWidth - 2 * Tokens.spacingMd - Tokens.overviewLabelIconSize - Tokens.spacingSm))
                            text: label.title
                            textFormat: Text.PlainText
                            color: Appearance.colors.text
                            font.family: Appearance.fontFamily
                            font.pixelSize: Tokens.typographyBodySize
                            font.weight: Tokens.typographyMenuWeight
                        }
                    }
                }
            }
        }
    }
}
