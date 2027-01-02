pragma ComponentBehavior: Bound
import qs.platform
import qs.jose
import qs.lib
import qs.menubar
import qs.services
import QtQuick
import QtQuick.Window
import Quickshell
import Quickshell.Wayland
import Grassfield.Ui
import "../platform/WindowTiling.js" as WindowTiling
import "../services/PopupKinds.js" as PopupKinds

// Host of every popup (menus, status menus, Quick Settings, dialogs): one transparent
// layer-shell window per screen, mapped only while a popup is open on that screen. It takes
// exclusive keyboard focus, closes on a click outside and hands the menu bar strip to that output's
// bar so the user can switch menus by hover or click (the global menu bar's habit, cahier des charges § 6.1). Content is
// declared in Popups (kind, anchor, payload).
// Leaving (docs/design-system.md section 8; the shell owns it, the compositor adds no fade: windows.lua gf-overlay-no-anim):
//  * a panel (Quick Settings, the Now Playing and ongoing popovers, Emoji & Characters) runs its own exit (PanelMotion); opened
//    again on this output during the exit, the same panel comes back from where it is;
//  * a menu, a status menu or a dialog fades out over motion.fast on the standard curve (Popups.leavingKind keeps its kind and
//    payload); any popup opening ends that fade at once and opens with no wait, the same menu again included (a new instance);
// meanwhile the surface stays mapped and the popup loaded and drawn in its place, while the keyboard and the input already go
// (`engaged` follows `open`; a press is swallowed).
// Entering (owner decision Q-54): a menu, a status menu, a Dock menu, a Dock folder's panel and the tiling popover sprout from
// their source (Popups' payload `source`: the title, the status item, the tile, the zoom light), drawn and taking input from the
// first frame; with no source they fade in; under Reduce Motion a fade within motion.reducedMax (Grassfield.Ui's SproutScale).
// Walking the bar from one menu to the next swaps them at once: only a popup that opens on a closed overlay sprouts.
Variants {
    id: root

    model: Screens.list

    // Quickshell qmltypes mark PanelWindow uncreatable (metadata quirk); suppress just this warning.
    // qmllint disable uncreatable-type
    PanelWindow {
        // qmllint enable uncreatable-type
        id: win

        required property ShellScreen modelData

        readonly property bool open: Popups.openOn(modelData ? modelData.name : "")
        // A popup is loaded and shown here. Only then does this surface hold the keyboard and take the output's input: whatever
        // leaves `open` true with no popup (a stale value, an unknown kind), the mapped surface lets every key and click through
        // (integrator, from an owner report on #56: the overlay mapped with no popup held Exclusive keyboard focus over the
        // whole output, and the session looked stuck in full screen). The mapping itself follows `open`: tied to the popup's
        // item, the surface mapped while that item was created and resized the window under the popup's x and y bindings (a
        // binding loop, integrator nested pass of 12e3dd3).
        readonly property bool hasPopup: open && holder.item !== null
        // The same, held steady while the Loader swaps one popup for another (Left/Right in a menu: system -> app -> ...). The
        // old item is destroyed before the new one exists, so `hasPopup` is false for that instant, and each change of the
        // keyboard mode or of the input mask is committed to the compositor at once: Exclusive -> None -> Exclusive handed
        // the keys back to the focused window (Hyprland gives the focus back when an Exclusive layer drops to None) and the
        // walk stopped after one step (R7-FUN-08 / GF-002). A kind the Overlay draws keeps the keyboard and the input
        // through the swap; a Loader in error does not (an empty overlay never holds the keys).
        readonly property bool engaged: PopupKinds.holdsKeyboard(open, Popups.kind, holder.status === Loader.Error)

        // The last kind open here, kept after it closed (the panel playing its exit is that kind).
        property string lastKind: ""
        Binding on lastKind {
            when: win.open
            value: Popups.kind
            restoreMode: Binding.RestoreNone
        }
        // The loaded panel's way in and out (a kind that has one), else null.
        readonly property PanelMotion panelMotion: (holder.item as QuickSettings)?.panelMotion ?? (holder.item as NowPlayingPopover)?.panelMotion ?? (holder.item as AgentUsagePopover)?.panelMotion ?? (holder.item as SystemStatsPopover)?.panelMotion ?? (holder.item as WorldClockPopover)?.panelMotion ?? (holder.item as JosePanel)?.panelMotion ?? (holder.item as OngoingPopover)?.panelMotion ?? (holder.item as EmojiPanel)?.panelMotion ?? null
        // A panel is the popup open here, loaded: set when it is, kept until its exit has ended. A state of its own, not read
        // from panelMotion.presence: that comes from holder.item, which the Loader's `active` decides, so reading it made a
        // binding loop (panelLeaving -> leaving -> active -> item -> panelMotion). Set before the popup closes, so it already
        // holds in the turn it closes.
        property bool panelKept: false
        // Closed here, its panel still leaving.
        readonly property bool panelLeaving: !open && panelKept
        function syncPanelKept(): void {
            if (win.open)
                win.panelKept = win.panelMotion !== null;
        }
        onOpenChanged: {
            syncPanelKept();
            if (!open)
                win.lastPointer = null;
        }
        onPanelMotionChanged: syncPanelKept()
        // A popup already open when the shell starts.
        Component.onCompleted: syncPanelKept()

        Connections {
            target: win.panelMotion

            function onFinished(): void {
                if (!win.open)
                    win.panelKept = false;
            }
        }
        // Closed here, a menu, a status menu or a dialog fading out (Popups.leavingKind, set in the turn it closes).
        readonly property bool menuLeaving: !open && Popups.leavingKind !== "" && Popups.leavingScreen === (modelData ? modelData.name : "")
        readonly property bool leaving: panelLeaving || menuLeaving
        // The kind drawn here: the open popup's, or the leaving one's.
        readonly property string drawnKind: open ? Popups.kind : panelLeaving ? lastKind : menuLeaving ? Popups.leavingKind : ""

        // The fade of a closing menu, status menu or dialog: 1 to 0 over motion.fast on the standard curve ("Menus: instant;
        // 120 ms fade out"; under Reduce Motion the same, already within motion.reducedMax). It ends the leaving popup.
        property real menuFade: 1
        onMenuLeavingChanged: {
            if (menuLeaving) {
                menuFade = 1;
                menuFadeOut.restart();
            } else {
                menuFadeOut.stop();
                menuFade = 1;
            }
        }

        NumberAnimation {
            id: menuFadeOut

            target: win
            property: "menuFade"
            // From the value on screen (ADR-0059; a menu is whole, 1, when it starts to leave: set just above).
            to: 0
            duration: Appearance.duration(Tokens.motionFast)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.curve
            onFinished: {
                if (win.menuLeaving)
                    Popups.leaveDone();
            }
        }

        // The panel leaves when its popup closes here, and comes back if it opens again during the exit.
        Binding {
            target: win.panelMotion
            property: "shown"
            value: win.open
            when: win.panelMotion !== null
            restoreMode: Binding.RestoreNone
        }

        // A left press on the tiling popover's green light is the light's (ADR-0036 D64): released over it, the light's action
        // runs; released elsewhere, the popover closes. The click-outside area and the menu bar strip share it (in a Split View
        // a member's titlebar starts at the output's top, under the strip: integrator review of 7096305, MAJOR 1).
        property bool pressedOnGreen: false

        function greenPress(x: real, y: real, button: int): bool {
            const popover = holder.item as TilingPopover;
            win.pressedOnGreen = win.hasPopup && popover !== null && button === Qt.LeftButton && popover.onLight(x, y);
            return win.pressedOnGreen;
        }

        function greenRelease(x: real, y: real, alt: bool): void {
            if (!win.pressedOnGreen)
                return;
            win.pressedOnGreen = false;
            const popover = holder.item as TilingPopover;
            if (popover && popover.onLight(x, y))
                popover.greenClick(alt);
            else
                Popups.close();
        }

        function greenCancel(): void {
            if (win.pressedOnGreen)
                Popups.close();
            win.pressedOnGreen = false;
        }

        screen: modelData
        // Mapped a moment longer than it holds the keyboard: a layer destroyed while Exclusive leaves the compositor with no
        // keyboard focus. Mapped too while a popup plays its exit, and for a moment after it (leaveHold).
        visible: release.mapped || leaveHold.mapped
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: engaged && !Popups.pointerHeld && !Popups.dragOut ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        WlrLayershell.namespace: "grassfield-overlay"
        // The whole output receives input while a popup is open (the bar strip is handed to the bar, below); nothing once
        // it closed: the surface stays mapped a moment for the keyboard release, and a click in that moment belongs to the
        // window under it.
        // qmllint disable missing-type
        mask: win.engaged && !Popups.pointerHeld && !Popups.dragOut ? openMask : passThrough
        // Quick Settings is one Mist panel (cahier des charges § 6.7) that moves in its place: its region is the panel's own, so the
        // blur follows it while it comes in from the edge (R-7.7). Everything else is one surface (a Dock stack too: its
        // Mist panel, R-4.2.3). A leaving panel keeps its blur while it slides to its edge (PanelMotion.blurred). A surface that fades
        // (an alert coming in, a menu going) has its blur while it is at least half drawn (owner decision Q-47; UI audit of
        // 2026-12-12, C3): it switches in mid-fade, never as the fade starts.
        BackgroundEffect.blurRegion: Appearance.effectiveTransparency > 0 && (((win.open || win.menuLeaving) && Appearance.blurShown(holder.opacity))
            || (win.panelLeaving && win.panelMotion !== null && win.panelMotion.blurred)) ? (win.drawnKind === "controlcenter" ? quickSettingsRegion : blurRegion) : null
        // qmllint enable missing-type

        // The whole output, the menu bar strip included: the strip is handed to the bar below (Popups.bars). Leaving it out
        // left a press there with no surface at all when the pointer had not moved since the popup opened (Hyprland takes
        // the pointer from the bar when this Exclusive layer maps and enters it only where it takes input).
        Region {
            id: openMask
            width: win.width
            height: win.height
        }

        Region {
            id: passThrough
        }

        KeyboardRelease {
            id: release
            shown: win.open
        }

        // The exit's end unloads the popup and, with `release` already spent (the fade lasts as long as its hold), would unmap
        // the surface in the same turn: Quickshell then destroys the window with the popup's scene graph nodes still queued for
        // deletion, and a live capture in it (the tiling suggestions' and the share picker's ScreencopyView) is torn down after the
        // window's GL context: SIGSEGV in QSGNode::destroy (1.0.0-rc13 nested pass, tests/compositor/tiling.sh). The surface stays
        // mapped, empty and click-through, one more hold: a render pass frees the nodes first, as when a popup closes with no exit.
        KeyboardRelease {
            id: leaveHold
            shown: win.leaving
        }

        // Mapped anew for each popup: drawn again once its scale is known (RepaintOnResize).
        RepaintOnResize {}

        // The screen zoom follows the keyboard here, the bar's own ring included (BarNav draws nothing).
        ZoomFollow {
            screen: win.modelData
            follows: !Popups.openedByPointer
            place: {
                const button = Popups.kind === "barnav" ? Popups.data.button ?? null : null;
                const p = button ? button.mapToItem(null, 0, 0) : null;
                return p ? {x: p.x, y: p.y, w: button.width, h: button.height} : null;
            }
        }

        // Whether the compositor gave this window the keyboard (read by the dev hook `menubar keyboardHolder`).
        Item {
            id: keyboardProbe
        }

        Binding {
            target: Popups
            property: "overlayHasKeyboard"
            value: keyboardProbe.Window.active
            when: win.open
        }

        // While mapped or open: `open` is computed again when it disagrees with Popups (a value left stale by a binding loop would keep
        // this surface over every click and key; integrator PASS on 8316ed2).
        Timer {
            interval: 1000
            repeat: true
            running: win.visible || win.open
            onTriggered: {
                if (Popups.verify())
                    Popups.verifyOpen(win.open, win.modelData ? win.modelData.name : "");
                if (win.open && !win.hasPopup)
                    console.warn("grassfield: overlay on \"" + (win.modelData ? win.modelData.name : "") + "\": open with no popup (kind \"" + Popups.kind
                                 + "\"): the keyboard and the output's input are let through");
                // (mapped while `open`: the check runs then; the surface takes nothing without a popup)
            }
        }

        // Closed but still mapped (the hold): a press the compositor delivered before the empty mask landed (late whenever
        // the GUI thread was busy) is swallowed here, never handled by the menu item under it.
        MouseArea {
            anchors.fill: parent
            z: 1000
            visible: !win.hasPopup
            acceptedButtons: Qt.AllButtons
        }

        // Key focus returns to the window active when the popup opened (FocusReturn); one call per window, idempotent.
        Connections {
            target: Popups

            function onActiveChanged(): void {
                if (Popups.active)
                    FocusReturn.opened("popup");
                else
                    FocusReturn.closed("popup", true);
            }
        }

        // Press, drag, release: the bar (or the strip below) holds the pointer while the button is down and reports it
        // (Popups.trackPointer / releasePointer); the open menu highlights the row under it and runs it on release.
        Connections {
            target: Popups

            function onPointerTracked(screen: string, x: real, y: real): void {
                const menu = holder.item as PopupMenu;
                if (win.open && menu && screen === (win.modelData ? win.modelData.name : ""))
                    menu.trackPointer(x, y);
            }

            function onPointerReleased(screen: string, x: real, y: real): void {
                const menu = holder.item as PopupMenu;
                if (win.open && menu && screen === (win.modelData ? win.modelData.name : ""))
                    menu.releasePointer(x, y);
            }
        }

        // The place as numbers, never `item: panel`: a Region that follows an item hears the item's own geometry only, and under Reduce
        // Motion the panel does not move in its holder. From the second opening on, the holder is placed after the region was first
        // read (the window is mapped anew and has no width yet): the blur stayed at the screen's left edge, and the desktop's icons
        // were read through the panel (audit of January 2027, VQ-063). BannerStack's cards and the Feed do the same.
        Region {
            id: quickSettingsRegion
            readonly property Item panel: (holder.item as QuickSettings)?.surfaces[0] ?? null
            x: panel ? Math.round(holder.x + panel.x) : 0
            y: panel ? Math.round(holder.y + panel.y) : 0
            width: panel ? Math.round(panel.width) : 0
            height: panel ? Math.round(panel.height) : 0
            radius: Tokens.radiusPanel
        }

        Region {
            id: blurRegion
            // The holder as drawn: an alert grows from motion.alertFrom about its centre, and a Region that follows an item ignores
            // the item's scale, which left a frosted rim round the growing alert (UI audit of 2026-12-12, O6; DesktopWidgets does
            // the same for a lifted tile). The holder's parent fills the window: its coordinates are the window's.
            // A popup that sprouts grows about its source's point (Q-54): the region follows the drawn box (SproutPath.drawnRect).
            x: holder.drawn.x
            y: holder.drawn.y
            width: holder.drawn.w
            height: holder.drawn.h
            // A dialog states the corner it draws (an alert's radius.alert, a sheet's radius.sheet: Force Quit, an app's About):
            // the blur takes it, so its corners are the glass's own (ADR-0039 step 4, G2; PopupKinds.blurCorner).
            radius: PopupKinds.blurCorner(win.drawnKind, (holder.item as Dialog)?.cornerRadius, Tokens) * holder.scale * sprout.grow

            // A menu's open submenu (Move & Resize, an app's own submenus, the tiling popover's Full Screen ›) is blurred too, and
            // its own open submenu.
            Region {
                item: (holder.item as PopupMenu)?.submenuItem ?? (holder.item as TilingPopover)?.submenuItem ?? null
                radius: Tokens.radiusMenu

                Region {
                    item: ((holder.item as PopupMenu)?.submenuItem as PopupMenu)?.submenuItem ?? null
                    radius: Tokens.radiusMenu
                }
            }

            // A popover's tail beside its body (Grassfield.Ui's Popover, docs/design-system.md section 12.10: the host's blur
            // region takes `radius` and the tail): the In Progress popover's, pointing up at its bar item, and those of the Dock's menu
            // and folder panel, pointing at their tile.
            Region {
                regions: tailRegions.instances
            }
        }

        // That tail's triangle, step by step (Popover.tailSteps): its box blurred what stands on both sides of the tip (VQ-076).
        Variants {
            id: tailRegions
            model: (holder.item as OngoingPopover)?.tailSteps ?? (holder.item as DockMenu)?.tailSteps ?? (holder.item as StackPopup)?.tailSteps ?? []

            Region {
                required property var modelData

                item: modelData
            }
        }

        // The pointer anywhere on the output, for a popup that closes when the pointer stays away from it (the tiling popover
        // opened by the hover, TL22). Passive: it takes nothing from the areas below.
        HoverHandler {
            onPointChanged: {
                const popover = holder.item as TilingPopover;
                const at = point.position;
                if (win.open && popover)
                    popover.pointerAt(at.x, at.y);
                // The menu bar strip hears of a pointer that moved, never of one that rests on a title: the swap of one menu for
                // another reports it again, and the title under it took the menu back from Left and Right (audit of 2026-12-25).
                const moved = PopupKinds.pointerMoved(win.lastPointer, at.x, at.y, Popups.openedByPointer);
                win.lastPointer = {x: at.x, y: at.y};
                if (win.open && moved)
                    strip.pointerAt(at.x, at.y);
            }
        }

        // Where the pointer was last on this surface; null until it is reported there since a popup opened.
        property var lastPointer: null

        // Click outside closes. Right and middle buttons too. A left click on the tiling popover's green light is the light's
        // (greenPress).
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onPressed: mouse => {
                if (!win.greenPress(mouse.x, mouse.y, mouse.button))
                    Popups.close();
            }
            onReleased: mouse => win.greenRelease(mouse.x, mouse.y, (mouse.modifiers & Qt.AltModifier) !== 0)
            onCanceled: win.greenCancel()
        }

        // The menu bar strip while a popup is open: Hyprland sends the pointer to this Exclusive layer, not to the bar under
        // it (a press at the Window title landed here), so the strip goes to that output's bar (Popups.bars) while the bar is
        // in view: moving onto another title or status item switches menus, a click on the open title closes it, a click on
        // another opens it. With the bar away (full screen, a Split View Desktop) the strip is any click outside, the tiling
        // popover's green light included (WindowTiling.stripPress).
        Item {
            id: strip

            readonly property var bar: Popups.bars[(win.modelData ? win.modelData.name : "")] ?? null
            readonly property bool barInView: bar !== null && bar.away !== true

            width: win.width
            height: Tokens.menubarHeight
            visible: win.hasPopup

            // The pointer moved over the strip (the output's own hover handler, above): it switches menus here, and what opens is
            // the pointer's (Popups.openedByPointer).
            function pointerAt(x: real, y: real): void {
                if (strip.visible && strip.barInView && y < strip.height)
                    Popups.withPointer(true, () => strip.bar.trackAt(x));
            }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
                onPressed: mouse => {
                    const popover = holder.item as TilingPopover;
                    const onLight = mouse.button === Qt.LeftButton && popover !== null && popover.onLight(mouse.x, mouse.y);
                    switch (WindowTiling.stripPress(strip.barInView, onLight)) {
                    case "bar":
                        Popups.withPointer(true, () => strip.bar.pressAt(mouse.x, mouse.button === Qt.RightButton ? "right" : mouse.button === Qt.MiddleButton ? "middle" : "left"));
                        break;
                    case "green":
                        win.greenPress(mouse.x, mouse.y, mouse.button);
                        break;
                    default:
                        Popups.close();
                    }
                }
                // Held, the pointer stays with this strip when it moves down onto the menu: relay it (press, drag, release).
                onPositionChanged: mouse => {
                    if (pressed && mouse.buttons === Qt.LeftButton && !win.pressedOnGreen)
                        Popups.trackPointer((win.modelData ? win.modelData.name : ""), mouse.x, mouse.y);
                }
                onReleased: mouse => {
                    if (win.pressedOnGreen)
                        win.greenRelease(mouse.x, mouse.y, (mouse.modifiers & Qt.AltModifier) !== 0);
                    else if (mouse.button === Qt.LeftButton)
                        Popups.releasePointer((win.modelData ? win.modelData.name : ""), mouse.x, mouse.y);
                }
                onCanceled: win.greenCancel()
            }
        }

        // Swallows clicks on the popup itself so they do not reach the click-outside area.
        MouseArea {
            x: holder.x
            y: holder.y
            width: holder.width
            height: holder.height
            acceptedButtons: Qt.AllButtons
        }

        Loader {
            id: holder

            readonly property real margin: Tokens.panelPopupMargin
            readonly property bool ccPlaced: win.drawnKind === "controlcenter"
            readonly property real wantedX: {
                // Quick Settings hangs under the menu bar at a fixed inset from the screen's right edge, the edge it comes in from
                // (cahier des charges R-7.7; quicksettings.edgeMargin, quicksettings.topGap).
                if (ccPlaced)
                    return win.width - width - Tokens.quicksettingsEdgeMargin;
                switch (Popups.align) {
                case "right":
                    return Popups.anchorX - width;
                case "above":
                    return Popups.anchorX - width / 2;
                case "rightOf":
                    return Popups.anchorX;
                case "leftOf":
                    return Popups.anchorX - width;
                case "center":
                    return (win.width - width) / 2;
                case "zone":
                    return Popups.anchorX + ((Popups.data.width ?? width) - width) / 2;
                }
                return Popups.anchorX;
            }
            readonly property real wantedY: {
                if (ccPlaced)
                    return Tokens.menubarHeight + Tokens.quicksettingsTopGap;
                switch (Popups.align) {
                case "above":
                    return Popups.anchorY - height;
                case "below":
                    // A gap from the light, or above it when the output has no room below (TL22), or when its opener says so (`over`).
                    if (Popups.data.over === true || Popups.anchorY + Tokens.spacingXs + height + margin > win.height && Popups.data.flipY !== undefined)
                        return Popups.data.flipY - Tokens.spacingXs - height;
                    return Popups.anchorY + Tokens.spacingXs;
                case "rightOf":
                case "leftOf":
                    return Popups.anchorY - height / 2;
                case "center":
                    return PopupKinds.centredTop({output: win.height, popup: height, raise: Tokens.panelDialogRaise, bar: Tokens.menubarHeight, margin: margin});
                case "zone":
                    return Popups.anchorY + ((Popups.data.height ?? height) - height) / 2;
                }
                return Popups.anchorY;
            }

            // On whole device pixels (UI audit 2026-11-05 U36: centring on an anchor and the dialog raise put popups on half
            // pixels at 1.25, their text and rims soft).
            // The window's ratio (PixelGrid, ADR-0073): the screen's is 2 on a 1.25 output, which put the U36 fix on a half-pixel grid.
            readonly property real dpr: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)

            // Where it is while open; a leaving panel stays where it was (another popup opening elsewhere moves the anchor).
            readonly property point placed: Qt.point(PixelGrid.snap(Math.max(margin, Math.min(win.width - width - margin, wantedX)), dpr), PixelGrid.snap(PopupKinds.keptTop({
                    wanted: wantedY,
                    output: win.height,
                    popup: height,
                    free: Popups.align === "center" || Popups.data.flipY !== undefined,
                    bar: Tokens.menubarHeight,
                    margin: margin
                }), dpr))
            property point heldPlace: Qt.point(0, 0)
            Binding on heldPlace {
                when: win.open
                value: holder.placed
                restoreMode: Binding.RestoreNone
            }

            active: win.open || win.leaving
            // A panel that failed to load, or is gone, has no exit to wait for: nothing keeps the window mapped for it.
            onStatusChanged: if (status === Loader.Error && !win.open)
                win.panelKept = false
            x: win.open ? placed.x : heldPlace.x
            y: win.open ? placed.y : heldPlace.y
            opacity: (item && !(win.open && Popups.dragOut) ? 1 : 0) * win.menuFade * sprout.ink

            // Sprout from the source (owner decision Q-54; docs/design-system.md section 8): the payload's `source`, in output
            // coordinates, as the holder's own; null without one (the popup then fades in).
            readonly property var sproutSource: {
                const s = Popups.data.source;
                if (!PopupKinds.sprouts(win.drawnKind) || !SproutPath.hasSource(s))
                    return null;
                return {x: s.x - holder.x, y: s.y - holder.y, w: s.w, h: s.h};
            }
            transform: SproutScale {
                id: sprout
                box: Qt.rect(0, 0, holder.width, holder.height)
                source: holder.sproutSource
            }
            // The holder as drawn (window coordinates): grown about its source while it sprouts, about its centre while an alert
            // enters.
            readonly property var drawn: holder.scale !== 1 ? {x: holder.x + holder.width * (1 - holder.scale) / 2, y: holder.y + holder.height * (1 - holder.scale) / 2, w: holder.width * holder.scale, h: holder.height * holder.scale} : SproutPath.drawnRect({x: holder.x, y: holder.y, w: holder.width, h: holder.height}, sprout.at, sprout.grow)
            // A popup that opens on this output while none was drawn sprouts once its item exists. A swap while open (the bar
            // walked from one menu to the next: the old item goes before the new one exists) shows at once.
            property bool swapping: false
            onItemChanged: {
                if (item === null) {
                    // A panel that failed to load, or is gone, has no exit to wait for: nothing keeps the window mapped for it.
                    if (!win.open) {
                        win.panelKept = false;
                        holder.swapping = false;
                        sprout.settle();
                    } else {
                        holder.swapping = true;
                    }
                    return;
                }
                if (win.open && !holder.swapping && PopupKinds.sprouts(Popups.kind))
                    sprout.play();
                else
                    sprout.settle();
                holder.swapping = false;
            }
            // A centred dialog (About, Force Quit, a confirmation) is an alert: it grows from motion.alertFrom (96 %) while it fades
            // in, in motion.normal on the enter curve (docs/design-system.md section 8, Alert; the UI audit of 2026-12-09, T5: it
            // only faded in 120 ms). Under Reduce Motion it fades where it stands within motion.reducedMax.
            readonly property bool alertEntrance: Popups.align === "center" && !Appearance.reduceMotion
            scale: alertEntrance && !item ? Tokens.motionAlertFrom : 1

            // Menus and the menu bar's popovers are drawn from their first frame and sprout from their source (owner decision Q-54;
            // R-7.7: menus are instant; SproutScale above); Quick Settings runs its own entrance; an alert grows from its centre.
            Behavior on opacity {
                // The alert's fade in; its fade out is the menus' (menuFade), drawn as it comes.
                enabled: Popups.align === "center" && !win.menuLeaving

                NumberAnimation {
                    duration: Appearance.duration(Tokens.motionNormal)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Appearance.curveEnter
                }
            }

            Behavior on scale {
                enabled: holder.alertEntrance

                NumberAnimation {
                    duration: Appearance.duration(Tokens.motionNormal)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Appearance.curveEnter
                }
            }

            sourceComponent: {
                switch (win.drawnKind) {
                case "system":
                    return systemMenu;
                case "app":
                case "appfile":
                case "appwindow":
                    return appMenu;
                case "appbridge":
                    return bridgeMenu;
                case "tray":
                    return trayMenu;
                case "nowplaying":
                    return nowPlayingPopover;
                case "agentusage":
                    return agentUsagePopover;
                case "worldclock":
                    return worldClockPopover;
                case "jose":
                    return josePanel;
                case "josebeside":
                    return joseBeside;
                case "systemstats":
                    return systemStatsPopover;
                case "ongoing":
                    return ongoingPopover;
                case "volume":
                    return volumeMenu;
                case "network":
                    return networkMenu;
                case "battery":
                    return batteryMenu;
                case "screenshare":
                    return screenShareMenu;
                case "inputuse":
                    return inputUseMenu;
                case "statusmore":
                    return statusMoreMenu;
                case "stayawake":
                    return stayAwakeMenu;

                case "input":
                    return inputMenu;
                case "controlcenter":
                    return quickSettings;
                case "dock":
                    return dockMenu;
                case "dockstack":
                    return stackPopup;
                case "forcequit":
                    return forceQuit;
                case "shortcuts":
                    return shortcutsPanel;
                case "help":
                    return helpPanel;
                case "sharePicker":
                    return sharePicker;
                case "resume":
                    return resumePanel;
                case "wirelessDisplay":
                    return wirelessDisplay;
                case "agentRequest":
                    return agentRequest;
                case "phoneCamera":
                    return phoneCamera;
                case "confirm":
                    return confirmDialog;
                case "power":
                    return powerDialog;
                case "appabout":
                    return appAbout;
                case "notice":
                    return noticeDialog;
                case "windowsets":
                    return windowSets;
                case "windowsetsave":
                    return windowSetSave;
                case "tiling":
                    return tilingPopover;
                case "tilingSuggest":
                    return tilingSuggestions;
                case "emoji":
                    return emojiPanel;
                case "barnav":
                    return barNav;
                }
                return null;
            }

            onLoaded: {
                // A menu's submenus open inside the screen: to the left of the menu when there is no room on the right.
                const menu = item as PopupMenu;
                if (menu) {
                    menu.bounds = win.contentItem;
                    // A long menu (an application's, a window list) scrolls under the menu bar instead of covering it.
                    menu.maximumHeight = Qt.binding(() => win.height - Tokens.menubarHeight - 2 * holder.margin);
                }
                (item as Item).forceActiveFocus();
            }
        }

        Component {
            id: systemMenu
            SystemMenu {}
        }

        // The keyboard shortcuts of the session (Super+/, the Grassfield menu).
        Component {
            id: shortcutsPanel
            ShortcutsPanel {}
        }

        // The guide (the Grassfield menu, Search).
        Component {
            id: helpPanel
            HelpPanel {}
        }

        // The menu bar's keyboard mode with no menu open: a key holder, nothing drawn (the bar draws the focus ring).
        Component {
            id: barNav
            BarNav {}
        }

        Component {
            id: appMenu
            AppMenu {}
        }

        // An application's own menu (T1/T2, qs.menubar BridgeMenu).
        Component {
            id: bridgeMenu
            BridgeMenu {}
        }

        // A status item's own menu (StatusNotifierItem, DBusMenu).
        Component {
            id: trayMenu
            TrayMenu {}
        }

        // The Now Playing status item's popover: the Quick Settings module on its own.
        Component {
            id: nowPlayingPopover
            NowPlayingPopover {}
        }

        // The Agent Usage status item's popover: the agents' limit meters and token summary.
        Component {
            id: agentUsagePopover
            AgentUsagePopover {}
        }

        // The World Clock status item's popover: your city and your other cities, their time, daylight and weather.
        Component {
            id: josePanel
            JosePanel {}
        }

        // José beside a selected text (ADR-0127 D-7), at the pointer or where an app's capsule was.
        Component {
            id: joseBeside
            Beside {}
        }

        Component {
            id: worldClockPopover
            WorldClockPopover {}
        }

        // The System Stats status item's popover: the processor, graphics, memory, network and disks, with their graphs.
        Component {
            id: systemStatsPopover
            SystemStatsPopover {}
        }

        // An ongoing activity's popover (ADR-0052): what an app published, drawn by the shell.
        Component {
            id: ongoingPopover
            OngoingPopover {}
        }

        Component {
            id: volumeMenu
            VolumeMenu {}
        }

        Component {
            id: networkMenu
            NetworkMenu {}
        }

        Component {
            id: batteryMenu
            BatteryMenu {}
        }

        Component {
            id: screenShareMenu
            ScreenShareMenu {}
        }

        // Who uses the microphone and the camera now.
        Component {
            id: inputUseMenu
            InputUseMenu {}
        }

        // The status items the bar has no room for.
        Component {
            id: statusMoreMenu
            StatusMoreMenu {}
        }

        Component {
            id: stayAwakeMenu
            StayAwakeMenu {}
        }

        Component {
            id: inputMenu
            InputMenu {}
        }

        Component {
            id: quickSettings
            QuickSettings {}
        }

        // Quick Settings is made once in the background a few seconds after start, never shown, and let go: its types (the
        // tiles, the controls, the Mist) are compiled then, so the first click on the menu bar item only makes the instance
        // (it was built on the click, compilation included; audit note). On the first output only.
        Timer {
            id: prewarmDelay
            interval: 4000
            running: Screens.list.length > 0 && win.modelData === Screens.list[0]
            onTriggered: prewarm.active = true
        }

        Loader {
            id: prewarm
            active: false
            asynchronous: true
            visible: false
            sourceComponent: quickSettings
            onLoaded: Qt.callLater(() => prewarm.active = false)
        }

        Component {
            id: dockMenu
            DockMenu {}
        }

        Component {
            id: stackPopup
            StackPopup {}
        }

        Component {
            id: forceQuit
            ForceQuitPanel {}
        }

        Component {
            id: resumePanel
            ResumePanel {}
        }

        Component {
            id: wirelessDisplay
            WirelessDisplayPanel {}
        }

        Component {
            id: phoneCamera
            PhoneCameraPanel {}
        }

        Component {
            id: sharePicker
            SharePickerPanel {}
        }

        Component {
            id: agentRequest
            AgentRequestPanel {}
        }

        Component {
            id: confirmDialog
            ConfirmDialog {}
        }

        // The computer's power button.
        Component {
            id: powerDialog
            PowerDialog {}
        }

        Component {
            id: appAbout
            AppAboutPanel {}
        }

        Component {
            id: windowSets
            WindowSetsPanel {}
        }

        Component {
            id: windowSetSave
            WindowSetSavePanel {}
        }

        Component {
            id: noticeDialog
            NoticeDialog {}
        }

        // The tiling popover of a window's zoom light (docs/specs/tiling.md TL22-TL26).
        Component {
            id: tilingPopover
            TilingPopover {}
        }

        // The tiling suggestions in an empty zone of a layout (docs/specs/tiling.md TL28).
        Component {
            id: tilingSuggestions
            TilingSuggestions {}
        }

        // Emoji & Characters at the pointer (owner decision Q-25; ADR-0045 OC-3, docs/specs/clipboard.md ES-2).
        Component {
            id: emojiPanel
            EmojiPanel {}
        }
    }
}
