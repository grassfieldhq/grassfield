pragma ComponentBehavior: Bound
import qs.platform
import qs.lib
import qs.platform.shortcuts
import qs.services
import QtQuick
import Quickshell
import Quickshell.Wayland
import Grassfield.Ui
import "Tiers.js" as Tiers
import "../platform/StagesState.js" as StagesState

// Plateaus (cahier des charges section 6.5 and R-4.8.2; docs/design-system.md 12.14; docs/specs/stages.md "Shell side"). The
// window groups other than the current one stand on plates of Highland Mist staged in tiers: the most recent group on the
// front tier, the lowest and largest, each tier behind it raised and a little smaller, each plate with its group's icon and
// name. The current group is in front of them all: its windows at their real places. The compositor plugin owns the groups
// (its gfc/1 feature keeps the name "stages") and draws each group's live windows into the tile of its tier, in the window
// layer; this surface (namespace grassfield-stages, which the plugin checks; Top layer) is transparent over the tiles, draws
// the plates under them (Tier.qml) and takes the pointer: a click brings a group forward (Shift merges it), a drag moves a
// group's front window into another group or into the current one. The tiers stay on the left of the output because the
// plugin slides hidden thumbnails out to the left and takes a window dropped by its titlebar left of the tiles (contract 5 and
// 6; no protocol change). With SUPER+ALT+P the plateaus of the focused output take the keyboard (`stages keyboard`).
// Nothing exists without the plugin's `stages-available`, the user's switch and the plugin's flag (StagesLink.active).
Scope {
    id: root

    FontMetrics {
        id: nameFont
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyCalloutSize
    }

    // The plate's height: its token, taller when Text size makes the name taller (cahier des charges R-8.5).
    readonly property int plateHeight: Math.max(Tokens.plateausPlateHeight, Math.ceil(nameFont.height) + 2 * Tokens.spacingXs)
    readonly property var metrics: ({
            tileWidth: Tokens.plateausTileWidth,
            tileHeight: Tokens.plateausTileHeight,
            tierScale: Tokens.plateausTierScale,
            minTierScale: Tokens.plateausMinTierScale,
            tierGap: Tokens.spacingLg,
            treadDepth: Tokens.plateausTreadDepth,
            plateHeight: root.plateHeight,
            platePad: Tokens.spacingSm,
            edgeMargin: Tokens.spacingMd,
            maxTiers: Tokens.plateausMaxTiers,
            revealZone: Tokens.plateausRevealZone,
            labelRoom: Tokens.plateausLabelRoom,
            ringRoom: 2 * (Tokens.selectionRingWidth + Tokens.selectionRingGap) // whole device pixels at any scale
        })
    // The plugin moves the thumbnails over motion.slow on the standard curve; under Reduce Motion they snap (0 ms) while the
    // plates fade (Tier.qml, the tiers layer below).
    readonly property int durationMs: Appearance.reduceMotion ? 0 : Tokens.motionSlow
    readonly property var curve: Tokens.motionCurveStandard.slice(0, 4)

    // Per output: the pointer (at the edge) or the keyboard revealed the tiers while a window overlaps them.
    property var revealed: ({})
    // The output whose whole area another surface draws on (shell.qml: the Layout Editor), "" for none: its tiers go meanwhile. The
    // editor's zones are Mist, and the plates showed through them (VQ-047).
    property string coveredScreen: ""

    // The plateaus of `keyboardScreen` have the keyboard (R-8.3): until Escape, a group brought forward or the lock; and, so that
    // the keyboard of the whole session is never held by tiers nobody is looking at (the stability audit of 2026-12-30, ST-V05),
    // until a press anywhere else (the window's KeyboardGrab), another surface that takes the keyboard (FocusReturn.surfaceOpened)
    // or `keyboardIdleMs` without a key.
    property bool keyboardMode: false
    property string keyboardScreen: ""
    readonly property int keyboardIdleMs: 60000

    onKeyboardModeChanged: {
        if (keyboardMode)
            keyboardIdle.restart();
        else
            keyboardIdle.stop();
    }

    // A key was used in keyboard mode: the time without a key starts again.
    function keyboardUsed(): void {
        if (keyboardMode)
            keyboardIdle.restart();
    }

    Timer {
        id: keyboardIdle
        interval: root.keyboardIdleMs
        onTriggered: root.leaveKeyboardMode()
    }

    // Another surface takes the keyboard (Search, a menu, the Overview).
    Connections {
        target: FocusReturn

        function onSurfaceOpened(name: string): void {
            root.leaveKeyboardMode();
        }
    }

    function setRevealed(name: string, value: bool): void {
        if (!!revealed[name] === value)
            return;
        const next = Object.assign({}, revealed);
        next[name] = value;
        revealed = next;
    }

    function insets(screenName: string): var {
        const dock = Settings.dockFootprintFor(screenName, false);
        return {left: dock.left, top: Tokens.menubarHeight, bottom: dock.bottom};
    }

    // The groups of an output other than the current one.
    function groupCount(name: string): int {
        return StagesState.stripStages(StagesLink.monitorState(name)).length;
    }

    // Geometry of the tiers of a screen (layout coordinates), for the number of groups it stages now. A screen being torn down
    // (a display unplugged) reads as null for a moment: it gets an empty geometry, not an error.
    function geometryOf(screen: var): var {
        const scr = screen ? screen : ({name: "", x: 0, y: 0, width: 0, height: 0});
        const ins = insets(scr.name);
        const availH = scr.height - ins.top - Tokens.spacingMd - Math.max(ins.bottom, Tokens.spacingMd);
        const groups = groupCount(scr.name);
        const tiles = Tiers.tileCount(groups, availH, metrics);
        return Tiers.geometry(scr, ins, tiles, metrics, Tiers.moreCount(groups, tiles));
    }

    function isShown(screen: var): bool {
        if (!screen)
            return false;
        const mon = StagesLink.monitorState(screen.name);
        return Tiers.shown(StagesLink.on, groupCount(screen.name), !!mon && mon.overlap, !!revealed[screen.name], screen.name === root.coveredScreen);
    }

    // What the plugin is asked for: the tiles of every output (all in one request, the update replaces them).
    function tilesRequest(): var {
        const out = [];
        for (let i = 0; i < Screens.list.length; i++) {
            const s = Screens.list[i];
            out.push({monitor: s.name, hidden: !isShown(s), tiles: geometryOf(s).tiles});
        }
        return out;
    }

    // A group's name from its apps' names, front first: "Files", "Files and Terminal", "Files and 2 more".
    function groupName(names: var): string {
        const p = Tiers.nameParts(names);
        if (p.first === "")
            return qsTr("Plateau");
        if (p.more === 0)
            return p.first;
        if (p.more === 1)
            return qsTr("%1 and %2").arg(p.first).arg(p.second);
        return qsTr("%1 and %n more", "", p.more).arg(p.first);
    }

    function bringForward(monitor: var, slot: int, shift: bool): void {
        StagesLink.send(Tiers.clickRequest(monitor, slot, shift));
    }

    // Every window of every group: the Overview, on the display of the line pressed.
    function showAll(): void {
        root.leaveKeyboardMode();
        Shortcuts.deliver({target: "overview", fn: "open", args: []});
    }

    function enterKeyboardMode(): void {
        // Nothing takes the keyboard over the lock screen (GF-116).
        if (SessionState.refuses("plateaus keyboard") || SessionState.refusesUnderSheet("plateaus keyboard"))
            return;
        const name = Compositor.focusedScreenName;
        if (!StagesLink.active || name === "" || root.groupCount(name) === 0)
            return;
        root.keyboardScreen = name;
        root.keyboardMode = true;
        root.setRevealed(name, true);
    }

    function leaveKeyboardMode(): void {
        root.keyboardMode = false;
    }

    // Changes only when something the plugin must know changes (tiles, hidden, timing): events alone never resend.
    readonly property string signature: JSON.stringify([StagesLink.active, root.durationMs, tilesRequest()])
    onSignatureChanged: {
        retries = 0;
        schedule();
    }

    property int retries: 0
    // The last request sent, as text; "" when the plugin must have it whatever it was (Tiers.worthSending).
    property string sent: ""

    function schedule(): void {
        if (StagesLink.active)
            debounce.restart();
    }

    function send(): void {
        if (!StagesLink.active)
            return;
        const request = Tiers.onRequest(tilesRequest(), durationMs, curve);
        const next = JSON.stringify(request);
        if (!Tiers.worthSending(StagesLink.state !== null, root.sent, next))
            return;
        if (StagesLink.send(request))
            root.sent = next;
    }

    // Quiet time before sending, which also lets the surface's new input region reach the compositor before `op:on` asks
    // the plugin to check it (docs/specs/stages.md ST17).
    Timer {
        id: debounce
        interval: Tokens.plateausResendDebounceMs
        onTriggered: root.send()
    }

    Timer {
        id: retryTimer
        interval: Tokens.plateausRetryMs
        onTriggered: root.send()
    }

    Connections {
        target: StagesLink

        // After each capabilities event with `stages` and after a plugin reload (contract 7).
        function onResumed(): void {
            root.retries = 0;
            root.sent = "";
            root.schedule();
        }

        // `no-strip` (the surface was not mapped yet) and `interrupted` (it went away or the outputs changed).
        function onResendNeeded(reason: string): void {
            // After the quick ones, a slow one (as for the state, StagesState): a surface that maps late is not left without its strip.
            root.sent = "";
            const quick = root.retries < Tokens.plateausRetryMax;
            if (quick)
                root.retries++;
            retryTimer.interval = quick ? Tokens.plateausRetryMs : StagesState.retrySlowMs;
            retryTimer.restart();
        }

        // SUPER+ALT+P (`qs ipc call stages keyboard`).
        function onKeyboardRequested(): void {
            root.enterKeyboardMode();
        }

        function onActiveChanged(): void {
            root.sent = "";
            if (!StagesLink.active)
                root.leaveKeyboardMode();
        }
    }

    Connections {
        target: SessionState

        function onLockedChanged(): void {
            if (SessionState.locked)
                root.leaveKeyboardMode();
        }

        // A security sheet that may hold the keyboard comes: the Plateaus give it back.
        function onSecurityKeyboardChanged(): void {
            if (SessionState.securityKeyboard)
                root.leaveKeyboardMode();
        }
    }

    Component.onCompleted: schedule()

    Variants {
        model: Screens.list

        // Quickshell qmltypes mark PanelWindow uncreatable (metadata quirk); suppress just this warning.
        // qmllint disable uncreatable-type
        PanelWindow {
            // qmllint enable uncreatable-type
            id: win

            required property ShellScreen modelData
            // The output's name, taken once: modelData is already null when a removed output destroys the window, and the state
            // change that comes with it still runs the handlers below (audit A-16).
            property string screenName: ""
            Component.onCompleted: screenName = modelData ? modelData.name : ""

            readonly property var geo: root.geometryOf(modelData)
            readonly property var monitorState: modelData ? StagesLink.monitorState(modelData.name) : null
            readonly property bool shown: root.isShown(modelData)
            readonly property bool revealedNow: modelData ? !!root.revealed[modelData.name] : false
            readonly property bool holdsKeyboard: root.keyboardMode && win.screenName !== "" && win.screenName === root.keyboardScreen
            // Tiers with a group: slots 0..presentCount-1 (the plugin gives the groups their slots in order).
            readonly property int groups: StagesState.stripStages(win.monitorState).length
            readonly property int presentCount: Math.min(win.groups, win.geo.tiles.length)
            // The groups without a tier: the line over the last one says how many (S1-28).
            readonly property int moreCount: Tiers.moreCount(win.groups, win.geo.tiles.length)
            // Where the surface lies on its output (output px).
            readonly property real originX: modelData ? geo.surface.x - modelData.x : 0
            readonly property real originY: modelData ? geo.surface.y - modelData.y : 0
            // Tier being dragged (-1 none) and the pointer in surface coordinates while it is.
            property int dragSlot: -1
            property point dragPoint: Qt.point(0, 0)
            readonly property var dropOver: dragSlot >= 0 ? Tiers.dropTarget(dragPoint.x, dragPoint.y, geo) : ({kind: "none"})
            readonly property bool dragging: dragSlot >= 0
            // Tiers under the pointer (each tier's own hover: hover over a tier may not reach the box below it).
            property int tierHovers: 0
            readonly property bool pointerOver: boxHover.hovered || tierHovers > 0

            function focusTier(index: int): void {
                // Every key that moves between the tiers comes here.
                root.keyboardUsed();
                if (index >= win.presentCount) {
                    if (more.visible)
                        more.forceActiveFocus();
                    return;
                }
                const t = tierRepeater.itemAt(index) as Tier;
                if (t && t.present)
                    t.forceActiveFocus();
            }

            screen: modelData
            visible: StagesLink.active
            anchors {
                top: true
                left: true
            }
            // qmllint disable unqualified unresolved-type
            margins.top: win.originY
            margins.left: win.originX
            // qmllint enable unqualified unresolved-type
            implicitWidth: geo.surface.w
            implicitHeight: geo.surface.h
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            mask: shown ? boxRegion : edgeRegion
            WlrLayershell.layer: WlrLayer.Top
            // The keyboard only while the plateaus have it (the plugin defers a group's focus until the layer lets go, ST23).
            // OnDemand with the focus grab below: Hyprland drops every grab as a layer turns Exclusive.
            WlrLayershell.keyboardFocus: win.holdsKeyboard ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
            WlrLayershell.namespace: "grassfield-stages"

            Region {
                id: boxRegion
                item: boxItem
            }

            // While these plateaus have the keyboard, a press anywhere else ends keyboard mode and goes where it was aimed (the
            // compositor's focus grab; a press on a tier is the tier's as before).
            KeyboardGrab {
                windows: [win]
                active: win.holdsKeyboard
                onCleared: root.leaveKeyboardMode()
            }

            Region {
                id: edgeRegion
                item: edgeItem
            }

            // The pointer left the revealed tiers: they hide again after the grace time; at the left edge they come back.
            onShownChanged: {
                if (!shown)
                    grace.stop();
            }
            onMonitorStateChanged: {
                if ((!monitorState || !monitorState.overlap) && win.screenName !== "" && !win.holdsKeyboard)
                    root.setRevealed(win.screenName, false);
            }
            onPointerOverChanged: {
                if (pointerOver)
                    grace.stop();
                else if (win.revealedNow && !win.dragging && !win.holdsKeyboard)
                    grace.restart();
            }
            onHoldsKeyboardChanged: {
                if (holdsKeyboard) {
                    Qt.callLater(() => {
                        if (win.presentCount > 0)
                            win.focusTier(0);
                        else
                            root.leaveKeyboardMode(); // nothing to take the focus: give the keyboard back at once
                    });
                } else if (!win.pointerOver && win.screenName !== "") {
                    root.setRevealed(win.screenName, false);
                }
            }
            onPresentCountChanged: {
                if (win.holdsKeyboard && win.presentCount === 0)
                    root.leaveKeyboardMode();
            }

            Timer {
                id: dwell
                interval: Tokens.plateausRevealDwell
                onTriggered: root.setRevealed(win.screenName, true)
            }

            Timer {
                id: grace
                interval: Tokens.plateausHideGrace
                onTriggered: root.setRevealed(win.screenName, false)
            }

            Item {
                id: edgeItem
                visible: Tiers.edgeActive(StagesLink.on, win.shown)
                x: win.geo.edge.x
                y: win.geo.edge.y
                width: win.geo.edge.w
                height: win.geo.edge.h

                HoverHandler {
                    id: edgeHover
                    onHoveredChanged: {
                        const mon = win.monitorState;
                        if (hovered && mon && mon.overlap && root.groupCount(win.screenName) > 0)
                            dwell.restart();
                        else
                            dwell.stop();
                    }
                }
            }

            Item {
                id: boxItem
                x: win.geo.box.x
                y: win.geo.box.y
                width: win.geo.box.w
                height: win.geo.box.h

                HoverHandler {
                    id: boxHover
                }
            }

            // A change of the tier count can take the dragged tier's group away: the drag ends here (else its ghost stays and
            // no other drag can start).
            // 0 while the tiers are hidden: a drag in progress ends with them (its release must not move a window into a group
            // the person no longer sees).
            readonly property int tierCount: shown ? geo.tiles.length : 0
            onTierCountChanged: dragSlot = -1

            FocusScope {
                id: scope
                anchors.fill: parent
                focus: true
                Accessible.role: Accessible.Grouping
                Accessible.name: qsTr("Plateaus")
                Keys.onEscapePressed: root.leaveKeyboardMode()
                // A key no tier takes still says that someone is at the keyboard.
                Keys.onPressed: root.keyboardUsed()

                // The tiers, which slide out to the left with the plugin's thumbnails when they hide (motion.slow, standard
                // curve) and fade; under Reduce Motion they stay where they are and only fade (at most motion.reducedMax).
                Item {
                    id: tiersLayer
                    width: parent.width
                    height: parent.height
                    x: win.shown ? 0 : win.geo.hideShift
                    opacity: win.shown ? 1 : 0
                    // Visible at once when shown (the keyboard focuses the front tier before the fade's first frame).
                    visible: win.shown || opacity > 0

                    Behavior on x {
                        enabled: !Appearance.reduceMotion
                        NumberAnimation {
                            duration: Tokens.motionSlow
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Appearance.curve
                        }
                    }

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Appearance.duration(Tokens.motionSlow)
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Appearance.curve
                        }
                    }

                    // One tier per slot, made once (a tier's group changes, the tier stays): slot 0 is the front tier.
                    Repeater {
                        id: tierRepeater
                        model: Tokens.plateausMaxTiers

                        Tier {
                            id: tier

                            required property int index
                            readonly property var place: index < win.geo.tiers.length ? win.geo.tiers[index] : null
                            readonly property var group: index < win.geo.tiers.length ? StagesState.stageAtSlot(win.monitorState, index) : null
                            readonly property var apps: Tiers.appIds(group, a => StagesLink.appIdOf(a, Compositor.topologyRevision))
                            readonly property var entry: apps.length > 0 ? Apps.lookup(apps[0]) : null
                            readonly property int count: group ? group.windows.length : 0
                            property point pressAt: Qt.point(0, 0)
                            // The press became a drag (also when the drag was ended under it): its release is no click.
                            property bool moved: false

                            outline: place ? place.outline : ({x: 0, y: 0, w: 0, h: 0})
                            tile: place ? place.tile : ({x: 0, y: 0, w: 0, h: 0})
                            tread: place ? place.tread : ({x: 0, y: 0, w: 0, h: 0})
                            plate: place ? place.plate : ({x: 0, y: 0, w: 0, h: 0})
                            present: place !== null && group !== null
                            groupId: group ? group.id : -1
                            name: root.groupName(apps.map(a => Apps.nameFor(a)))
                            description: qsTr("%1, plateau %2 of %3").arg(count === 1 ? qsTr("1 window") : qsTr("%n windows", "", count)).arg(index + 1).arg(win.presentCount)
                            iconSource: ThemeIcons.appIcon(tier.entry ? tier.entry.icon : "", "application-x-executable")
                            keyboard: win.holdsKeyboard
                            dropTarget: win.dropOver.kind === "tier" && win.dropOver.slot === index && win.dragSlot !== index
                            dragActive: win.dragging
                            backdrop: Qt.rect(win.originX + plate.x, win.originY + plate.y, plate.w, plate.h)
                            space: win.contentItem

                            onHoveredChanged: win.tierHovers += hovered ? 1 : -1
                            onActivated: shift => {
                                root.bringForward(win.monitorState, tier.index, shift);
                                root.leaveKeyboardMode();
                            }
                            onStepRequested: step => win.focusTier(Tiers.keyStep(tier.index, step, win.presentCount + (win.moreCount > 0 && step !== "stay" ? 1 : 0)))
                            onPressedAt: p => {
                                tier.pressAt = p;
                                tier.moved = false;
                            }
                            onMovedTo: p => {
                                if (!tier.moved && Math.hypot(p.x - tier.pressAt.x, p.y - tier.pressAt.y) >= Tokens.plateausDragThreshold) {
                                    tier.moved = true;
                                    if (win.dragSlot < 0)
                                        win.dragSlot = tier.index;
                                }
                                if (win.dragSlot === tier.index)
                                    win.dragPoint = p;
                            }
                            onReleasedAt: (p, shift, inside) => {
                                if (win.dragSlot === tier.index) {
                                    const target = Tiers.dropTarget(win.dragPoint.x, win.dragPoint.y, win.geo);
                                    win.dragSlot = -1;
                                    StagesLink.send(Tiers.dropRequest(win.monitorState, tier.index, target));
                                } else if (inside && !tier.moved) {
                                    root.bringForward(win.monitorState, tier.index, shift);
                                }
                                root.leaveKeyboardMode();
                            }
                            onCanceled: win.dragSlot = -1
                        }
                    }

                    // "and N more": the groups that have no tier on this display, on a plate of its own over the last one. A click, Return or
                    // Space shows them all in the Overview.
                    Material {
                        id: more
                        mistClass: "panel"

                        readonly property var place: win.geo.more ?? ({x: 0, y: 0, w: 0, h: 0})

                        objectName: "moreGroups"
                        visible: win.geo.more !== null && win.moreCount > 0
                        x: more.place.x
                        y: more.place.y
                        width: more.place.w
                        height: more.place.h
                        radius: Tokens.radiusControl
                        shadowEnabled: false
                        backdropRect: Qt.rect(win.originX + more.x, win.originY + more.y, more.width, more.height)
                        activeFocusOnTab: true
                        Accessible.role: Accessible.Button // button-ok: a plateau's line, on the plate of a tier
                        Accessible.name: moreText.text
                        Accessible.description: qsTr("Shows every window in the Overview")
                        Accessible.focusable: true
                        Accessible.onPressAction: root.showAll()
                        Keys.onReturnPressed: root.showAll()
                        Keys.onEnterPressed: root.showAll()
                        Keys.onSpacePressed: root.showAll()
                        Keys.onDownPressed: win.focusTier(win.presentCount - 1)
                        Keys.onPressed: event => {
                            if (event.key === Qt.Key_Home) {
                                win.focusTier(0);
                                event.accepted = true;
                            }
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: more.radius
                            color: Appearance.withAlpha(Appearance.colors.hover, Tokens.materialHoverOpacity)
                            visible: moreMouse.containsMouse && !win.dragging
                        }

                        ElidedText {
                            id: moreText
                            anchors.centerIn: parent
                            width: Math.min(implicitWidth, more.width - 2 * Tokens.spacingSm)
                            text: qsTr("and %n more", "", win.moreCount)
                            textFormat: Text.PlainText
                            maximumLineCount: 1
                            color: Appearance.colors.text
                            font.family: Appearance.fontFamily
                            font.pixelSize: Tokens.typographyCalloutSize
                        }

                        SelectionRing {
                            visible: more.activeFocus && win.holdsKeyboard
                            shapeRadius: more.radius
                        }

                        MouseArea {
                            id: moreMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onContainsMouseChanged: win.tierHovers += containsMouse ? 1 : -1
                            onClicked: root.showAll()
                        }
                    }
                }

                // The dragged tier's ghost follows the pointer inside the surface (the thumbnail stays where the plugin draws
                // it), with the group's app icon on it.
                Material {
                    id: ghost

                    readonly property var apps: Tiers.appIds(StagesState.stageAtSlot(win.monitorState, win.dragSlot), a => StagesLink.appIdOf(a, Compositor.topologyRevision))
                    readonly property var entry: apps.length > 0 ? Apps.lookup(apps[0]) : null

                    mistClass: "panel"
                    visible: win.dragSlot >= 0
                    x: win.dragPoint.x - width / 2
                    y: win.dragPoint.y - height / 2
                    width: Tokens.plateausGhostSize
                    height: Tokens.plateausGhostSize
                    radius: Tokens.radiusControl
                    shadowEnabled: false
                    opacity: Tokens.plateausDragOpacity
                    enabled: false

                    TintedIcon {
                        anchors.centerIn: parent
                        size: Tokens.plateausGhostIconSize
                        source: ThemeIcons.appIcon(ghost.entry ? ghost.entry.icon : "", "application-x-executable")
                        asynchronous: true
                    }
                }
            }
        }
    }
}
