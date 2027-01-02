pragma ComponentBehavior: Bound
import qs.platform
import qs.lib
import qs.widgets
import qs.services
import QtQuick
import QtQuick.Window
import Quickshell
import Quickshell.Wayland
import Grassfield.Ui
import "CenterLogic.js" as CenterLogic

// Le Fil / The Feed (N7; cahier des charges § 6.7, R-4.8.5, R-7.7; docs/design-system.md sections 4.3, 8 and 12.11): the history
// of the notifications, a column at the right of the screen under the menu bar, opened from the clock, Super+Ctrl+H or IPC. Every
// surface in it is Highland Mist of the notification class. From the top:
//  * the head: one Mist plate with the name "The Feed" (the small heading: the Feed's own title, R-5.3.2), Calm's
//    switch (Calm, the one mode: calm.on) and, while there are notifications, Clear All;
//  * the cards, grouped by app, newest first. A group of two or more that is not opened shows its newest card only, and on that
//    card a line "N more" (the group's Show All); opened, its first card carries the group's header (app name, Counter, Show
//    Less, Clear All) and every card follows. A card shows a round x at its top-left corner on hover or focus. A clear takes
//    effect in the model at once (history, "No notifications", persistence); the column only animates it: the removed cards
//    slide out to the right while they fade and the cards below glide up, so closing the column mid-animation never loses a
//    clear. A card that arrives while the column is open slides in and fades in;
//  * the widgets placed there, then a footer of an Edit Widgets pill (gallery overlay, docs/specs/widgets.md) and a close
//    circle, centred one spacing.lg below the last card.
// The column comes in from the screen's right edge over motion.panel on the panel curve (R-7.7) and leaves back towards it over
// motion.normal on the exit curve (PanelMotion; docs/design-system.md section 8): closed, it takes no input and no keys at once,
// and stays loaded and mapped until its exit ends; opened again meanwhile, it comes back from where it is. Under Reduce Motion
// nothing slides: it fades in and out where it stands and the cards only fade (Appearance.duration caps the fades at
// motion.reducedMax). The compositor adds no fade of its own (windows.lua, gf-panels-no-anim). Every
// card and plate is its own surface with its own blur region (registered by the card, see addSurface). Esc or a click outside
// the cards closes.
//
// The window exists per screen but its content (a Loader) only while the Feed is open on that screen or leaving it, so a closed
// Feed costs nothing. Rows come from the keyed Notifications.centerModel (displayed rows only, ordered by group; the first row of a group
// draws its header), so new notifications never rebuild the list.
// Keyboard: Tab moves in visual order (tabStep): Calm, Clear All, the cards and their controls, the widgets, Edit Widgets, the
// close circle. Return opens the row's default action, Delete or Backspace clears the row and moves focus to the next card (the
// previous one when it was the last).
Variants {
    id: root

    model: Screens.list

    // Quickshell qmltypes mark PanelWindow uncreatable (metadata quirk); suppress just this warning.
    // qmllint disable uncreatable-type
    PanelWindow {
        // qmllint enable uncreatable-type
        id: win

        required property ShellScreen modelData

        readonly property bool open: Notifications.centerOpen && Notifications.centerScreen === (modelData ? modelData.name : "")
        // The column's way in and out (CenterContent.panelMotion), while it is loaded.
        readonly property PanelMotion panelMotion: (content.item as CenterContent)?.panelMotion ?? null
        // The column is kept loaded: from the turn it opens until its exit has ended. A state of its own, set by handlers, not
        // read from panelMotion.presence: that comes from content.item, which the Loader's `active` (kept) decides, so reading it
        // here made a binding loop. Opened, it holds before the close, so it already holds in the turn it closes.
        property bool kept: false
        // Closed here, the column still playing its exit.
        readonly property bool leaving: !open && kept
        // Closed with no column loaded (it failed to load while open): no exit will come, so nothing keeps the window mapped.
        onOpenChanged: {
            if (open)
                kept = true;
            else if (content.item === null)
                kept = false;
        }
        Component.onCompleted: if (open)
            kept = true

        Connections {
            target: win.panelMotion

            function onFinished(): void {
                if (!win.open)
                    win.kept = false;
            }
        }

        screen: modelData
        // Mapped a moment longer than it holds the keyboard: a layer destroyed while Exclusive leaves the compositor with no
        // keyboard focus. Mapped too while the column plays its exit.
        visible: release.mapped || leaving
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        WlrLayershell.namespace: "grassfield-notification-center"
        // Everything except the menu bar strip receives input while open (the clock toggles the panel); nothing once it
        // closed: the surface stays mapped a moment for the keyboard release, and a click in that moment belongs to the
        // window under it.
        // qmllint disable missing-type
        mask: win.open ? openMask : passThrough
        // The blur follows the column out to its edge; under Reduce Motion (a fade) it goes as the fade starts (PanelMotion.blurred).
        BackgroundEffect.blurRegion: Appearance.effectiveTransparency > 0 && (win.open || (win.leaving && win.panelMotion !== null && win.panelMotion.blurred)) && content.item ? blur : null
        // qmllint enable missing-type

        Region {
            id: blur
            regions: content.item ? (content.item as CenterContent).regionList : []
        }

        Region {
            id: openMask
            width: win.width
            height: win.height

            Region {
                width: win.width
                height: Tokens.menubarHeight
                intersection: Intersection.Subtract
            }
        }

        Region {
            id: passThrough
        }

        // The screen zoom follows the keyboard here.
        ZoomFollow {
            screen: win.modelData
        }

        KeyboardRelease {
            id: release
            shown: win.open
        }

        // A popup (menus, Control Center) takes over.
        Connections {
            target: Popups

            function onKindChanged(): void {
                if (Popups.active)
                    Notifications.closeCenter();
            }
        }

        // Every input handler of the center is in CenterContent, which stays loaded through the column's exit: a press the
        // compositor delivered before the empty mask landed (late whenever the GUI thread was busy) is swallowed here, never
        // handled by a card that is leaving.
        Loader {
            id: content
            anchors.fill: parent
            active: win.open || win.kept
            // A column that failed to load, or is gone, has no exit to wait for: nothing keeps the window mapped for it.
            onStatusChanged: if (status === Loader.Error && !win.open)
                win.kept = false
            onItemChanged: if (item === null && !win.open)
                win.kept = false
            sourceComponent: CenterContent {}
        }

        MouseArea {
            anchors.fill: parent
            z: 1000
            visible: !win.open
            acceptedButtons: Qt.AllButtons
        }

        // Mist pill of the footer.
        component Pill: Item {
            id: pill

            // The CenterContent that owns the blur regions.
            required property var surfaceHost
            property string text: ""
            // The area its Mist is judged over (the column at rest): the pill moves with the column's slide, which its
            // Material does not see, so a measured rect would be the one of the column's first, off-screen frame (audit B-13).
            property alias backdropRect: pillSurface.backdropRect

            signal clicked

            implicitWidth: Math.max(Tokens.notificationCenterPillWidth, pillButton.implicitWidth + Tokens.spacingSm)
            implicitHeight: Tokens.notificationCenterPillHeight

            Material {
                id: pillSurface
                mistClass: "notification"
                anchors.fill: parent
                radius: height / 2
                shadowEnabled: false
                Component.onCompleted: pill.surfaceHost.addSurface(pillSurface, false, Math.floor(height / 2), null)
            }

            // The shared icon button with a caption, round, on the pill's Mist (UI audit of 2026-12-12, K3); it acts only while the
            // pill is shown and enabled, by key or by assistive technology too (ToolButton.activate, R12).
            ToolButton {
                id: pillButton
                anchors.fill: parent
                capsule: true
                dimsWithWindow: false
                text: pill.text
                tint: Appearance.colors.textSecondary
                onClicked: pill.clicked()
            }
        }

        component CenterContent: Item {
            id: hostItem

            readonly property Item panel: panelItem
            // The column's surface holds the keyboard (the compositor sent it the focus after the Exclusive layer
            // mapped, which is a moment later than the open): reported for the test status line.
            readonly property bool keyboardHeld: Window.active
            // Per output: the name of the output whose content holds it (Notifications.centerKeyboardScreen).
            onKeyboardHeldChanged: hostItem.report(keyboardHeld)
            Component.onDestruction: hostItem.report(false)
            function report(held: bool): void {
                const name = (win.modelData ? win.modelData.name : "");
                if (held)
                    Notifications.centerKeyboardScreen = name;
                else if (Notifications.centerKeyboardScreen === name)
                    Notifications.centerKeyboardScreen = "";
            }
            // One blur region per Mist surface (the head, cards, widgets, footer).
            readonly property var regionList: regions.instances
            // The column's way in and out: in from the right edge as it is made, out back towards it when the Feed closes here.
            readonly property PanelMotion panelMotion: PanelMotion {
                enter: "panel"
                shown: win.open
            }
            // Registered Mist surfaces: {id, item, clip (inside the list viewport), radius, fader (the card whose
            // opacity the blur follows, or null)}. Destroyed items read as null and are dropped a little after a row
            // left, and when a surface registers. Every record carries a unique id: Variants ignores (and warns
            // about) equal values, which dead records ({item: null, ...}) otherwise are.
            property var surfaces: []
            property int surfaceSeq: 0
            // Anything that moves or resizes a surface without changing its own geometry (list.motionTick counts the
            // frames of a card sliding or of the column reflowing).
            readonly property real tick: list.contentY + list.contentHeight + list.count + list.height + panelItem.x + panelItem.y + list.motionTick + gallery.x + gallery.y + (gallery.item ? 1 : 0)
            // The app the pointer is over (group controls), and how many hover handlers of each app are active.
            property string hoverApp: ""
            property var hoverCounts: ({})

            Timer {
                id: hoverRelease
                interval: Appearance.duration(Tokens.motionFast)
                onTriggered: {
                    if (!CenterLogic.isHovered(hostItem.hoverCounts, hostItem.hoverApp))
                        hostItem.hoverApp = "";
                }
            }

            // Drops the records of destroyed cards (their slide-out has ended).
            Timer {
                id: pruneSurfaces
                interval: 2 * Appearance.duration(Tokens.motionNormal) + 1
                onTriggered: hostItem.surfaces = hostItem.surfaces.filter(r => r.item)
            }

            // A pointer on a card of an app group (the card or the x on its corner), or leaving it (a short grace
            // covers the gap between two cards). Counted per hover handler: the x sticks out of the card, so the pointer
            // can enter the x before it leaves the card or the other way round.
            function hoverCard(app: string, over: bool): void {
                hoverCounts = CenterLogic.hoverStep(hoverCounts, app, over);
                if (over) {
                    hoverRelease.stop();
                    hoverApp = app;
                } else if (hoverApp === app && !CenterLogic.isHovered(hoverCounts, app)) {
                    hoverRelease.restart();
                }
            }

            // Where the list's viewport is in the window, read once per tick for every clipped surface (each region mapped
            // it again, every frame of a motion: audit note on the Center's regions).
            readonly property point viewport: {
                void hostItem.tick;
                return list.mapToItem(null, 0, 0);
            }

            function addSurface(item: Item, clip: bool, radius: real, fader: Item): void {
                surfaceSeq++;
                surfaces = surfaces.filter(r => r.item).concat([{id: surfaceSeq, item: item, clip: clip, radius: radius, fader: fader}]);
            }

            // Rectangle of a surface in window coordinates, cut to the list viewport for rows (left and right too: a card
            // sliding out stops at the column edge) and shrunk about its centre as its card fades, so the blur never
            // outlives the Mist.
            function rectOf(rec: var): rect {
                const it = rec.item as Item;
                if (!it)
                    return Qt.rect(0, 0, 0, 0);
                // A card that has faded out has no Mist left: nothing to map.
                const fade = rec.fader as Item;
                if (fade && fade.opacity <= 0)
                    return Qt.rect(0, 0, 0, 0);
                const p = it.mapToItem(null, 0, 0);
                let left = p.x;
                let right = p.x + it.width;
                let top = p.y;
                let bottom = p.y + it.height;
                if (rec.clip) {
                    const v = hostItem.viewport;
                    left = Math.max(left, v.x);
                    right = Math.min(right, v.x + list.width);
                    top = Math.max(top, v.y);
                    bottom = Math.min(bottom, v.y + list.height);
                }
                const w = Math.max(0, right - left);
                const h = Math.max(0, bottom - top);
                const fader = rec.fader as Item;
                const f = fader ? Math.max(0, Math.min(1, fader.opacity)) : 1;
                return Qt.rect(left + w * (1 - f) / 2, top + h * (1 - f) / 2, w * f, h * f);
            }

            function overSurface(x: real, y: real): bool {
                for (const rec of surfaces) {
                    const r = rectOf(rec);
                    if (x >= r.x && x < r.x + r.width && y >= r.y && y < r.y + r.height)
                        return true;
                }
                return false;
            }

            Component.onCompleted: {
                panelItem.forceActiveFocus();
                glideStart.restart();
                hostItem.takeGalleryRequest();
            }

            // Edit Widgets… on the desktop (Notifications.openWidgetGallery): the gallery opens with the column.
            function takeGalleryRequest(): void {
                if (!Notifications.galleryWanted)
                    return;
                Notifications.galleryWanted = false;
                panelItem.galleryFromDesktop = true;
                panelItem.galleryOpen = true;
            }

            Connections {
                target: Notifications

                function onGalleryWantedChanged(): void {
                    hostItem.takeGalleryRequest();
                }
            }

            // The footer glides with the cards only once the column has slid in: its first layout (the list growing from
            // nothing) is not a motion.
            Timer {
                id: glideStart
                interval: Appearance.duration(Tokens.motionNormal)
                onTriggered: panelItem.glide = true
            }

            Variants {
                id: regions
                model: hostItem.surfaces

                Region {
                    id: region

                    required property var modelData
                    readonly property rect box: {
                        void hostItem.tick;
                        return hostItem.rectOf(region.modelData);
                    }

                    x: Math.round(box.x)
                    y: Math.round(box.y)
                    width: Math.round(box.width)
                    height: Math.round(box.height)
                    radius: region.modelData.radius
                }
            }

            // A click outside every card closes; a click on a card or the head does not.
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
                onPressed: mouse => {
                    if (!hostItem.overSurface(mouse.x, mouse.y))
                        Notifications.closeCenter();
                }
            }

            FocusScope {
                id: panelItem

                // Widgets: the gallery overlay, the context menu of a placed widget and the Weather widget's Edit Location…
                // popover (ADR-0045 OC-14), which opens where the menu was.
                property bool galleryOpen: false
                // The gallery was opened from the desktop's menu, not from the button below.
                property bool galleryFromDesktop: false
                property var menuEntry: null
                property var editEntry: null
                property real menuX: 0
                property real menuY: 0
                property Item menuReturn: null
                // Room round the cards for what stands out of them, which the list would cut (the list is that much larger; the cards keep
                // their place): the keyboard's ring on every side, and left of them and over them the x of a card, out of its top-left
                // corner, with the ring round that x.
                readonly property int ringRoom: Math.ceil(PixelGrid.ringRoom(Tokens.controlFocusOutline, Tokens.controlFocusGap, PixelGrid.ratio(Window.window, Screen.devicePixelRatio)))
                readonly property int gutter: Math.ceil(Tokens.notificationCloseSize / 3) + panelItem.ringRoom

                function openWidgetMenu(tile: Item, x: real, y: real, entry: var): void {
                    const p = tile.mapToItem(panelItem, x, y);
                    menuX = p.x;
                    menuY = p.y;
                    menuReturn = tile;
                    menuEntry = entry;
                }

                // The popover a widget asked for (WidgetBase.editorRequested).
                function openWidgetEditor(tile: Item, kind: string, subject: var, x: real, y: real): void {
                    const p = tile.mapToItem(panelItem, x, y);
                    menuX = p.x;
                    menuY = p.y;
                    menuReturn = tile;
                    editEntry = {kind: kind, subject: subject};
                }

                function closeWidgetMenu(): void {
                    menuEntry = null;
                    editEntry = null;
                    if (menuReturn)
                        menuReturn.forceActiveFocus();
                    else
                        panelItem.forceActiveFocus();
                }

                function applyWidgetMenu(action: string): void {
                    const entry = menuEntry;
                    if (entry && action === "weather:location") {
                        editEntry = {kind: "location", subject: entry};
                        menuEntry = null;
                        return;
                    }
                    menuEntry = null;
                    panelItem.forceActiveFocus();
                    if (!entry)
                        return;
                    if (action === "remove")
                        Widgets.remove(entry.uid);
                    else if (action.startsWith("size:"))
                        Widgets.setSize(entry.uid, action.substring(5));
                    else if (action === "move:up")
                        Widgets.stepCenter(entry.uid, -1);
                    else if (action === "move:down")
                        Widgets.stepCenter(entry.uid, 1);
                }

                // Only the slide animates: the column comes in from the screen's right edge and leaves towards it (cahier des
                // charges R-7.7; hostItem.panelMotion). The column's place follows the window at once: the window can still be
                // 0 wide when the column is created, and animating x then swept the column across the whole screen from the
                // left (owner, real session 2026-10-22). Under Reduce Motion the column fades in and out at its place instead
                // (R-7.3; ADR-0039 step 5).
                readonly property real slideOffset: hostItem.panelMotion.away * (width + Tokens.notificationCenterInset)
                property bool glide: false
                // The column at rest on the output (the window covers it): every card's Mist is judged over this area, wherever
                // the list scrolls it (G-3 per surface).
                readonly property rect restRect: Qt.rect(hostItem.width - width - Tokens.notificationCenterInset, y, width, height)
                x: hostItem.width - width - Tokens.notificationCenterInset + slideOffset
                y: Tokens.menubarHeight + Tokens.notificationCenterInset
                width: Tokens.notificationCenterWidth
                height: hostItem.height - y - Tokens.notificationCenterInset
                Accessible.role: Accessible.Window
                Accessible.name: qsTr("The Feed")
                Keys.onEscapePressed: Notifications.closeCenter()

                // Tab and Shift+Tab reach every card in visual order (ListView.tabStep). A shortcut, because Qt moves the
                // focus along its own chain as soon as the focused item leaves the key unhandled, before any parent
                // sees it. Off while the widget gallery, a widget menu or the location popover has the keyboard.
                Shortcut {
                    sequence: "Tab"
                    enabled: win.open && !panelItem.galleryOpen && panelItem.menuEntry === null && panelItem.editEntry === null
                    onActivated: list.tabStep(true)
                }

                Shortcut {
                    sequences: ["Shift+Tab", "Backtab"]
                    enabled: win.open && !panelItem.galleryOpen && panelItem.menuEntry === null && panelItem.editEntry === null
                    onActivated: list.tabStep(false)
                }

                // Ctrl+Z takes the last clear back, as the head's Undo.
                Shortcut {
                    sequences: [StandardKey.Undo]
                    enabled: win.open && Notifications.canUndoClear && !panelItem.galleryOpen && panelItem.menuEntry === null && panelItem.editEntry === null
                    onActivated: Notifications.undoClear()
                }

                opacity: hostItem.panelMotion.opacity

                // The head (docs/design-system.md 12.11, FeedHead.qml): one Mist plate across the column, always there while the
                // Feed is open: the name, Calm's switch and Clear All.
                FeedHead {
                    id: head
                    objectName: "feedHead"
                    width: parent.width
                    calm: Notifications.calm
                    clearShown: list.count > 0
                    undoShown: Notifications.canUndoClear
                    // Over the head at rest, not where the sliding column was when the plate was made.
                    backdropRect: Qt.rect(panelItem.restRect.x, panelItem.restRect.y, panelItem.width, head.height)
                    onCalmToggled: on => Notifications.setCalm(on)
                    onClearAllRequested: Notifications.clearAll()
                    onUndoRequested: Notifications.undoClear()
                    Component.onCompleted: hostItem.addSurface(head.plate, false, Tokens.radiusBanner, null)
                }

                // The day in short (R-6.19.10), when there is something of the person's to tell.
                FeedDay {
                    id: day
                    objectName: "feedDay"
                    y: head.height + Tokens.notificationBannerGap
                    width: parent.width
                    active: win.open
                    backdropRect: Qt.rect(panelItem.restRect.x, panelItem.restRect.y + day.y, panelItem.width, day.height)
                    onEditorRequested: (kind, subject, x, y) => panelItem.openWidgetEditor(day, kind, subject, x, y)
                    Component.onCompleted: hostItem.addSurface(day.plate, false, Tokens.radiusBanner, null)
                }

                // The clock's card: timers and reminders.
                FeedCountdowns {
                    id: countdowns
                    objectName: "feedCountdowns"
                    y: day.y + (day.visible ? day.height + Tokens.notificationBannerGap : 0)
                    width: parent.width
                    backdropRect: Qt.rect(panelItem.restRect.x, panelItem.restRect.y + countdowns.y, panelItem.width, countdowns.height)
                    transform: Translate {
                        y: countdownsGlide.value
                    }
                    Component.onCompleted: hostItem.addSurface(countdowns.plate, false, Tokens.radiusBanner, null)
                }

                PlaceGlide {
                    id: countdownsGlide
                    at: countdowns.y
                    moves: panelItem.glide && !list.still
                    duration: list.moveDuration
                    onValueChanged: list.bumpTick()
                }

                PlaceGlide {
                    id: listGlide
                    at: list.y
                    moves: panelItem.glide && !list.still
                    duration: list.moveDuration
                    onValueChanged: list.bumpTick()
                }

                PlaceGlide {
                    id: footerGlide
                    at: widgetsFooter.y
                    moves: panelItem.glide && !list.still
                    duration: list.moveDuration
                    onValueChanged: list.bumpTick()
                }

                NotificationList {
                    id: list
                    x: -panelItem.gutter
                    y: countdowns.y + countdowns.height + Tokens.notificationBannerGap - panelItem.gutter
                    width: parent.width + panelItem.gutter + panelItem.ringRoom
                    host: hostItem
                    panel: panelItem
                    editTarget: editPill
                    closeTarget: closeDisk
                    headTarget: head.calmSwitch
                    clearTarget: head.clearAllButton
                    undoTarget: head.undoButton
                    dayCard: day
                    dayTarget: day.firstStop
                    dayLast: day.lastStop
                    timersCard: countdowns
                    timersTarget: countdowns.field
                    timersLast: countdowns.lastStop
                    // All the room of the column. Its height does not follow its content, which cut at the new end what was still on
                    // its way up (VQ-066). Only the part its cards fill takes the pointer: a click below the last one closes. The footer sits
                    // one spacing.lg below them, or at the bottom of the column when they fill it.
                    bottomReserve: widgetsFooter.height + Tokens.spacingLg
                    height: Math.max(0, parent.height - y - bottomReserve)
                    readonly property real filled: Math.min(contentHeight + topMargin, height)
                    containmentMask: QtObject {
                        function contains(point: point): bool {
                            return point.x >= 0 && point.x < list.width - panelItem.ringRoom && point.y >= 0 && point.y < list.filled;
                        }
                    }
                    footer: widgetsArea
                    transform: Translate {
                        y: listGlide.value
                    }
                    onCountChanged: pruneSurfaces.restart()
                }

                // Widgets: the footer of the list, so they scroll with the notifications. Each is a Mist tile.
                Component {
                    id: widgetsArea

                    Column {
                        id: area

                        width: list.width
                        leftPadding: panelItem.gutter
                        topPadding: Widgets.center.length > 0 ? Tokens.spacingMd : 0
                        bottomPadding: Widgets.center.length > 0 ? panelItem.ringRoom : 0
                        onYChanged: list.bumpTick()
                        // The widgets glide with the cards above them: they jumped to their place while the cards were on their way, and the
                        // button under them went over them (VQ-066).
                        transform: Translate {
                            y: areaGlide.value
                        }

                        PlaceGlide {
                            id: areaGlide
                            at: area.y
                            moves: panelItem.glide && !list.still
                            duration: list.moveDuration
                            onValueChanged: list.bumpTick()
                        }

                        Flow {
                            width: parent.width - panelItem.gutter - panelItem.ringRoom
                            spacing: Tokens.widgetGap

                            Repeater {
                                model: Widgets.center

                                delegate: WidgetHost {
                                    id: tile

                                    required property var modelData

                                    entry: modelData
                                    cell: (list.width - panelItem.gutter - panelItem.ringRoom - Tokens.widgetGap) / 2
                                    shadowed: false
                                    // The column at rest, wherever the list scrolls the tile (audit B-13, as the cards).
                                    backdropRect: panelItem.restRect
                                    onMenuRequested: (x, y) => panelItem.openWidgetMenu(tile, x, y, modelData)
                                    onEditorRequested: (kind, subject, x, y) => panelItem.openWidgetEditor(tile, kind, subject, x, y)
                                    onRemoveRequested: {
                                        Widgets.remove(modelData.uid);
                                        panelItem.forceActiveFocus();
                                    }
                                    Component.onCompleted: hostItem.addSurface(tile, true, Tokens.widgetRadius, null)
                                    onActiveFocusChanged: {
                                        if (!activeFocus)
                                            return;
                                        const top = tile.mapToItem(list.contentItem, 0, 0).y - panelItem.ringRoom;
                                        const bottom = top + tile.height + 2 * panelItem.ringRoom;
                                        if (top < list.contentY)
                                            list.contentY = top;
                                        else if (bottom > list.contentY + list.height)
                                            list.contentY = bottom - list.height;
                                    }
                                }
                            }
                        }
                    }
                }

                // Footer: Edit Widgets and the close circle, centred under the column, one spacing.lg below
                // the last card. No Clear All here: it lives on the group headers.
                Row {
                    id: widgetsFooter
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: Math.min(list.y + list.filled + Tokens.spacingLg, parent.height - height)
                    height: Tokens.notificationCenterCloseDisk
                    spacing: Tokens.spacingSm
                    onYChanged: list.bumpTick()

                    // Glides with the cards and the widgets when the column shrinks or grows.
                    transform: Translate {
                        y: footerGlide.value
                    }

                    Pill {
                        id: editPill
                        surfaceHost: hostItem
                        backdropRect: panelItem.restRect
                        anchors.verticalCenter: parent.verticalCenter
                        text: qsTr("Edit Widgets")
                        onClicked: {
                            panelItem.galleryFromDesktop = false;
                            panelItem.galleryOpen = true;
                        }
                    }

                    // Close: the footer's Mist disc with the shared compact icon button on it, round, the one close symbol
                    // (UI audit of 2026-12-12, K3 and K14).
                    Item {
                        id: closeDisk
                        width: Tokens.notificationCenterCloseDisk
                        height: width

                        Material {
                            id: closeSurface
                            mistClass: "notification"
                            anchors.fill: parent
                            radius: width / 2
                            shadowEnabled: false
                            // The column at rest (audit B-13, as the footer pill).
                            backdropRect: panelItem.restRect
                            Component.onCompleted: hostItem.addSurface(closeSurface, false, Math.floor(width / 2), null)
                        }

                        ToolButton {
                            anchors.fill: parent
                            compact: true
                            capsule: true
                            dimsWithWindow: false
                            iconName: "close-glyph"
                            accessibleName: qsTr("Close")
                            onClicked: Notifications.closeCenter()
                        }
                    }
                }

                // Widget context menu (sizes, Remove Widget) at the click or the focused tile.
                MouseArea {
                    anchors.fill: parent
                    visible: panelItem.menuEntry !== null || panelItem.editEntry !== null
                    acceptedButtons: Qt.AllButtons
                    onPressed: panelItem.closeWidgetMenu()
                }

                // A widget's popover where the click was, or the Weather widget's Edit Location… where its menu was, on its own blur region.
                Loader {
                    id: widgetEditor
                    property var held: null
                    active: panelItem.editEntry !== null
                    onActiveChanged: if (active)
                        held = panelItem.editEntry
                    x: Math.max(Tokens.spacingSm, Math.min(panelItem.menuX, panelItem.width - width - Tokens.spacingSm))
                    y: Math.max(Tokens.spacingSm, Math.min(panelItem.menuY, panelItem.height - height - Tokens.spacingSm))
                    sourceComponent: WidgetEditor {
                        edit: panelItem.editEntry ?? widgetEditor.held
                        onClosed: panelItem.closeWidgetMenu()
                        Component.onCompleted: {
                            hostItem.addSurface(surface, false, Tokens.radiusPopover, null);
                            forceActiveFocus();
                        }
                    }
                }

                Loader {
                    id: widgetMenu
                    active: panelItem.menuEntry !== null
                    x: Math.max(Tokens.spacingSm, Math.min(panelItem.menuX, panelItem.width - width - Tokens.spacingSm))
                    y: Math.max(Tokens.spacingSm, Math.min(panelItem.menuY, panelItem.height - height - Tokens.spacingSm))
                    sourceComponent: WidgetMenu {
                        entry: panelItem.menuEntry
                        moves: {
                            const at = Widgets.center.findIndex(e => e.uid === panelItem.menuEntry.uid);
                            return {up: at > 0, down: at >= 0 && at < Widgets.center.length - 1};
                        }
                        onChoose: action => panelItem.applyWidgetMenu(action)
                        onCloseRequested: panelItem.closeWidgetMenu()
                        Component.onCompleted: forceActiveFocus()
                    }
                }
            }

            // Widget gallery: a Mist panel at the bottom left (docs/specs/widgets.md), over the desktop and clear of the Dock; its own
            // blur region.
            Loader {
                id: gallery

                readonly property string screenName: win.modelData ? win.modelData.name : ""
                readonly property var dock: Compositor.dockScreenName === "" || Compositor.dockScreenName === screenName ? Settings.dockFootprintFor(screenName, false) : ({
                        left: 0,
                        right: 0,
                        bottom: 0
                    })
                readonly property var rect: CenterLogic.galleryRect(hostItem.width, hostItem.height, {
                    menubar: Tokens.menubarHeight,
                    inset: Tokens.notificationCenterInset,
                    insetLeft: Tokens.widgetGalleryInsetLeft,
                    width: Tokens.widgetGalleryWidth,
                    maxHeight: Tokens.widgetGalleryMaxHeight,
                    fraction: Tokens.widgetGalleryHeightFraction
                }, dock)

                x: rect.x
                y: rect.y
                width: rect.width
                height: rect.height
                active: panelItem.galleryOpen
                sourceComponent: WidgetGallery {
                    screenName: (win.modelData ? win.modelData.name : "")
                    surfaceHost: hostItem
                    fromDesktop: panelItem.galleryFromDesktop
                    onClosed: {
                        panelItem.galleryOpen = false;
                        panelItem.forceActiveFocus();
                    }
                    Component.onCompleted: forceActiveFocus()
                }
            }
        }
    }
}
