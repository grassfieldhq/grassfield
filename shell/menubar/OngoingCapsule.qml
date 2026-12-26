pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Grassfield.Ui
import qs.services
import "../platform/Ongoing.js" as OngoingLogic

// The In Progress capsule (ADR-0074, owner decision Q-51; docs/specs/menubar.md "The In Progress capsule"; docs/design-system.md
// section 12.5): an ongoing activity's item grows downward from its own place in the menu bar into one row of Highland Mist
// hanging ongoing.capsuleGap under the bar: the publishing app's icon, the title, the time or the percent (a check when done,
// the word when stopped), and the progress as a horizon line along its lower edge. It comes at a moment (the bar's moment queue)
// or while the pointer rests on the item; a click opens the activity's popover. A phone's call that rings has Decline and Answer
// at its end (CN-12), and stays while it rings. Never centred, never black, never a pill: the
// menus' corner (radius.menu).
//
// It is a popup of the bar's own surface (part of the bar, not a second layer under it: ADR-0074, Consequences), without a
// grab: it never takes the keyboard. The popup reaches from the bar's top so the menu shadow round the capsule is never cut
// along the bar (UI audit of 2026-12-12, O10), and takes input only on the capsule and the gap above it (mask), so the bar's
// items and the windows under the shadow keep every click.
//
// Motion (docs/design-system.md section 8): the Sprout gesture from the item (motion.sproutFrom about the bar's lower edge under
// the item's centre, motion.curveSprout, motion.sproutDuration; the tint in motion.fast); it folds back into the item in
// motion.normal on motion.curveExit. Reduce Motion: a fade in place within motion.reducedMax, no scale (R-7.3). The blur follows
// the scale (UI audit O6) and shows from half the fade, in and out (owner decision Q-47).
// qmllint disable uncreatable-type
PopupWindow {
    // qmllint enable uncreatable-type
    id: root

    // The bar this capsule belongs to (MenuBar's PanelWindow): ongoingItems (the items it draws, an ended activity's lingering
    // one included, redacted while locked), ongoingNow, ongoingButton(id), ongoingText-like helpers and its width.
    required property var bar
    // What the bar wants shown: {id, outcome} (outcome null on hover), or null. The bar applies the gates.
    property var wanted: null
    // Cut at once, no fold: a menu or popover of the bar opens (nothing moves under the pointer during a click), the session
    // locks, a window goes full screen.
    property bool suppressed: false

    // What is drawn, kept through the fold: {id, outcome, item} (item: the last state seen, for an activity that went), and its id
    // apart (the live item is looked up by it, so keeping the last state does not loop back).
    property var drawn: null
    property string drawnId: ""
    property bool folding: false
    // While it folds (or is about to: what is wanted moved on), the moment it folds from, so the bar keeps an ended activity's
    // item until the capsule is back in it.
    readonly property var foldingMoment: root.drawn && (root.folding || !root.wanted || root.wanted.id !== root.drawn.id) ? root.drawn : null
    // The pointer rests on the capsule (or the gap above it): a moment is held, a hover capsule stays.
    readonly property bool hovered: hoverZone.hovered && root.visible && !root.folding

    // The bar could not find the item (crowded out, more than ongoing.barMax): the capsule has no place to grow from.
    signal noPlace(string id)
    // A click on the capsule: the bar opens the activity's popover (or folds an ended activity's moment).
    signal clicked(string id)
    // Decline or Answer.
    signal acted(string id, string action)

    // The item as it is now (its time, its progress), else as it was last seen.
    readonly property var liveItem: {
        if (root.drawnId === "")
            return null;
        const list = root.bar.ongoingItems;
        for (let i = 0; i < list.length; i++) {
            if (list[i].id === root.drawnId)
                return list[i];
        }
        return null;
    }
    // A call that rings no more keeps its row while its capsule folds: no button turns into something else under the pointer.
    readonly property bool ringOver: root.drawn !== null && OngoingLogic.rings(root.drawn.item) && !OngoingLogic.rings(root.liveItem)
    readonly property var item: root.ringOver ? root.drawn.item : root.liveItem ?? (root.drawn ? root.drawn.item : null)
    readonly property var buttons: root.item ? OngoingLogic.capsuleButtons(root.item) : []
    readonly property string outcome: root.drawn && root.drawn.outcome ? root.drawn.outcome : ""
    readonly property bool redacted: root.item !== null && root.item.redacted === true
    readonly property var entry: root.item && !root.redacted && root.item.app !== "" ? Apps.lookup(root.item.app) : null
    readonly property string appName: root.item && !root.redacted && root.item.app !== "" ? Apps.nameFor(root.item.app) : ""
    readonly property string title: root.item && !root.redacted && root.item.title !== "" ? root.item.title : qsTr("In Progress")
    readonly property var trailing: root.item ? OngoingLogic.trailingOf(root.item, root.outcome, root.bar.ongoingNow) : ({kind: "none"})
    readonly property var line: root.item ? OngoingLogic.lineOf(root.item, root.outcome, root.bar.ongoingNow) : ({kind: "none"})
    readonly property string trailingText: root.trailing.kind === "time" ? root.trailing.text : root.trailing.kind === "percent" ? qsTr("%1%").arg(root.trailing.value)
        : root.trailing.kind === "word" ? qsTr("Stopped") : ""
    // What a screen reader hears once when a moment comes forward (ADR-0074 P5), and the capsule's name.
    readonly property string spoken: {
        const what = root.appName !== "" ? qsTr("%1: %2").arg(root.appName).arg(root.title) : root.title;
        if (root.outcome === "done")
            return qsTr("%1, done").arg(what);
        if (root.outcome === "stopped")
            return qsTr("%1, stopped").arg(what);
        if (root.outcome === "incoming")
            return qsTr("%1, incoming call").arg(what);
        return what;
    }

    // ---- geometry (ADR-0074 P4), on the device grid (ADR-0073) ----

    // The item's place in the bar, taken when the capsule comes and again whenever the item moves or is rebuilt (its word
    // changes as the activity ends, and the items to its right come and go): the capsule hangs from the item and follows it.
    property real anchorX: 0
    property real anchorWidth: 0
    property Item anchorItem: null
    readonly property real ratio: body.pixelRatio
    readonly property real pad: Tokens.spacingMd
    readonly property real gap: Tokens.spacingSm
    // The trailing text's room at its widest digits (tabular figures): the capsule keeps its width while the seconds change.
    readonly property real trailingWidth: root.trailing.kind === "check" ? check.implicitWidth : root.trailingText !== "" ? trailingMetrics.advanceWidth : 0
    readonly property real endWidth: root.buttons.length > 0 ? buttonRow.implicitWidth : root.trailingWidth
    readonly property real contentWidth: 2 * root.pad + Tokens.ongoingCapsuleIconSize + root.gap + titleMetrics.advanceWidth + (root.endWidth > 0 ? root.gap + root.endWidth : 0)
    readonly property real capsuleWidth: PixelGrid.snapUp(OngoingLogic.capsuleWidth(root.contentWidth, root.anchorWidth, root.buttons.length > 0 ? Tokens.ongoingCallCapsuleMaxWidth : Tokens.ongoingCapsuleMaxWidth), root.ratio)
    readonly property real capsuleX: PixelGrid.snap(OngoingLogic.capsuleX(root.anchorX, root.capsuleWidth, root.bar.width, Tokens.menubarInsetLeft, Tokens.menubarInsetRight), root.ratio)
    readonly property real capsuleTop: Tokens.menubarHeight + Tokens.ongoingCapsuleGap
    readonly property var frame: OngoingLogic.frame(root.capsuleX, root.capsuleWidth, root.capsuleTop, Tokens.ongoingCapsuleHeight, root.bar.width, material.shadowMargin, root.ratio)
    readonly property var origin: OngoingLogic.sproutOrigin(root.anchorX, root.anchorWidth, root.capsuleX, root.capsuleWidth, Tokens.ongoingCapsuleGap)

    // The motion's two values: the capsule's scale about its origin and its fade.
    property real grow: 1
    property real fade: 0
    readonly property var drawnRect: OngoingLogic.scaledRect(body.x, body.y, body.width, body.height, root.origin, root.grow)

    // qmllint disable missing-type incompatible-type
    anchor.window: root.bar
    anchor.rect: Qt.rect(Math.min(root.frame.left, Math.max(0, root.bar.width - 1)), 0, 1, 1)
    anchor.edges: Edges.Top | Edges.Left
    anchor.gravity: Edges.Bottom | Edges.Right
    anchor.adjustment: PopupAdjustment.None
    // Input on the capsule and the gap above it only: the pointer goes from the item down onto it without leaving it.
    mask: Region {
        item: hoverZone
    }
    BackgroundEffect.blurRegion: Appearance.effectiveTransparency > 0 && root.visible && Appearance.blurShown(root.fade) ? blurRegion : null
    // qmllint enable missing-type incompatible-type
    implicitWidth: root.frame.width
    implicitHeight: root.frame.height
    color: "transparent"
    visible: false

    // qmllint disable missing-type
    Region {
        id: blurRegion
        x: root.drawnRect.x
        y: root.drawnRect.y
        width: root.drawnRect.width
        height: root.drawnRect.height
        radius: Tokens.ongoingCapsuleRadius * root.grow
    }
    // qmllint enable missing-type

    onWantedChanged: Qt.callLater(root.sync)
    onSuppressedChanged: {
        if (root.suppressed)
            root.cut();
        else
            Qt.callLater(root.sync);
    }

    // Brings what is drawn in line with what is wanted: the same activity keeps its capsule (its word may change); another one,
    // or none, folds it first, then the next comes.
    function sync(): void {
        if (root.suppressed)
            return;
        const w = root.wanted;
        if (root.folding)
            return; // the fold's end syncs again
        if (root.drawn && w && w.id === root.drawn.id) {
            if ((w.outcome ?? null) !== (root.drawn.outcome ?? null) || root.ringOver)
                root.drawn = {id: w.id, outcome: w.outcome, item: root.liveItem ?? root.drawn.item};
            return;
        }
        if (root.drawn) {
            root.foldBack();
            return;
        }
        if (w)
            root.sprout(w);
    }

    function sprout(w: var): void {
        const button = root.bar.ongoingButton(w.id);
        if (!button || !button.visible) {
            root.noPlace(w.id);
            return;
        }
        root.anchorItem = button;
        let item = null;
        for (const it of root.bar.ongoingItems) {
            if (it.id === w.id)
                item = it;
        }
        root.drawn = {id: w.id, outcome: w.outcome, item: item};
        // drawnId first: reanchor() reads nothing while it is empty, and the capsule must take this item's place as it
        // appears, not the previous capsule's (or 0 for the session's first).
        root.drawnId = w.id;
        root.reanchor();
        foldAnimation.stop();
        root.grow = Appearance.reduceMotion ? 1 : Tokens.motionSproutFrom;
        root.fade = 0;
        root.visible = true;
        sproutAnimation.restart();
        // A moment is said once to assistive technologies, politely, from the item it comes from (ADR-0074 P5); the capsule
        // takes no focus.
        if (w.outcome)
            button.Accessible.announce(root.spoken);
    }

    // Reads the item's place again: its delegate may have been rebuilt, so it is looked up by the activity's id.
    function reanchor(): void {
        if (root.drawnId === "")
            return;
        const button = root.bar.ongoingButton(root.drawnId);
        if (!button)
            return; // the item has gone: the capsule keeps its last place while it folds
        if (button !== root.anchorItem)
            root.anchorItem = button;
        const x = button.mapToItem(null, 0, 0).x;
        if (x !== root.anchorX)
            root.anchorX = x;
        if (button.width !== root.anchorWidth)
            root.anchorWidth = button.width;
    }

    // The item moves (its own place, or its row's) or its delegate is rebuilt with the bar's list of items.
    Connections {
        target: root.anchorItem
        function onXChanged(): void {
            root.reanchor();
        }
        function onWidthChanged(): void {
            root.reanchor();
        }
    }
    Connections {
        target: root.anchorItem ? root.anchorItem.parent : null
        function onXChanged(): void {
            root.reanchor();
        }
        function onWidthChanged(): void {
            root.reanchor();
        }
    }
    Connections {
        target: root.visible ? root.bar : null
        function onOngoingItemsChanged(): void {
            Qt.callLater(root.reanchor);
        }
    }

    function foldBack(): void {
        sproutAnimation.stop();
        root.folding = true;
        foldAnimation.restart();
    }

    function cut(): void {
        sproutAnimation.stop();
        foldAnimation.stop();
        root.visible = false;
        root.folding = false;
        root.drawn = null;
        root.drawnId = "";
        root.fade = 0;
        root.anchorItem = null;
    }

    // The last state of a live activity, kept for its fold when it goes.
    onLiveItemChanged: {
        // Read here: `ringOver` itself may be told after this.
        if (root.drawn && OngoingLogic.rings(root.drawn.item) && !OngoingLogic.rings(root.liveItem)) {
            Qt.callLater(root.sync);
            return;
        }
        if (root.liveItem && root.drawn && !root.folding)
            root.drawn = {id: root.drawn.id, outcome: root.drawn.outcome, item: root.liveItem};
    }

    ParallelAnimation {
        id: sproutAnimation

        NumberAnimation {
            target: root
            property: "grow"
            to: 1
            duration: Appearance.reduceMotion ? 0 : Tokens.motionSproutDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Tokens.motionCurveSprout
        }
        NumberAnimation {
            target: root
            property: "fade"
            to: 1
            duration: Appearance.duration(Tokens.motionFast)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.curveEnter
        }
    }

    ParallelAnimation {
        id: foldAnimation

        NumberAnimation {
            target: root
            property: "grow"
            to: Appearance.reduceMotion ? 1 : Tokens.motionSproutFrom
            duration: Appearance.reduceMotion ? 0 : Tokens.motionNormal
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.curveExit
        }
        NumberAnimation {
            target: root
            property: "fade"
            to: 0
            duration: Appearance.duration(Tokens.motionNormal)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.curveExit
        }

        onFinished: {
            root.visible = false;
            root.folding = false;
            root.drawn = null;
            root.drawnId = "";
            root.anchorItem = null;
            Qt.callLater(root.sync);
        }
    }

    // The capsule and the gap above it: where it takes the pointer.
    Item {
        id: hoverZone
        x: root.frame.capsuleX
        y: Tokens.menubarHeight
        width: root.capsuleWidth
        height: Tokens.ongoingCapsuleGap + Tokens.ongoingCapsuleHeight

        HoverHandler {
            id: hoverZoneHover
        }
        readonly property bool hovered: hoverZoneHover.hovered
    }

    Item {
        id: body
        objectName: "ongoingCapsule"

        // The window's device pixels per logical pixel (PixelGrid, ADR-0073).
        // The bar's, on the same output: this window's own is only known once it shows, and a size that changes as it comes left it
        // undrawn at 1.25 (seen under sway).
        property real pixelRatio: PixelGrid.ratio(root.bar, Screen.devicePixelRatio)

        x: root.frame.capsuleX
        y: root.capsuleTop
        width: root.capsuleWidth
        height: Tokens.ongoingCapsuleHeight
        opacity: root.fade
        transform: Scale {
            origin.x: root.origin.x
            origin.y: root.origin.y
            xScale: root.grow
            yScale: root.grow
        }
        // Named for assistive technologies, never focused (nothing is stolen from the window that has the keyboard).
        Accessible.role: Accessible.StaticText
        Accessible.name: root.spoken
        Accessible.focusable: false

        // Highland Mist of the menu class (docs/design-system.md section 4.3) at the menu's elevation, with its dew rim and matt edge
        // (doubled under Increase Contrast, opaque under Reduce Transparency: Material), at the menus' corner.
        Material {
            id: material
            anchors.fill: parent
            mistClass: "menu"
            radius: Tokens.ongoingCapsuleRadius
            backdropRect: Qt.rect(root.capsuleX, root.capsuleTop, root.capsuleWidth, Tokens.ongoingCapsuleHeight)
        }

        // The row: the app's icon, the title, the time or the percent (a check when done, the word when stopped).
        TintedIcon {
            id: appIcon
            x: root.pad
            y: PixelGrid.snap((body.height - height) / 2, body.pixelRatio)
            width: Tokens.ongoingCapsuleIconSize
            height: Tokens.ongoingCapsuleIconSize
            size: Tokens.ongoingCapsuleIconSize
            visible: !root.redacted
            source: root.redacted || !root.item ? "" : ThemeIcons.appIcon(root.entry ? root.entry.icon : root.item.app, "application-x-executable")
            asynchronous: true
            fallback: "app"
            fallbackLabel: root.appName
        }

        // Locked (a defence in depth: the bar is not shown over the lock): the kind's symbol instead of the app's icon.
        Icon {
            x: root.pad
            y: PixelGrid.snap((body.height - height) / 2, body.pixelRatio)
            visible: root.redacted
            size: Tokens.ongoingCapsuleIconSize
            color: Appearance.colors.text
            name: root.item ? OngoingLogic.symbolOf(root.item.kind) : ""
        }

        ElidedText {
            id: titleText
            objectName: "ongoingCapsuleTitle"
            x: appIcon.x + Tokens.ongoingCapsuleIconSize + root.gap
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, body.width - x - root.pad - (root.endWidth > 0 ? root.gap + root.endWidth : 0))
            host: hoverZone
            hostHovered: hoverZoneHover.hovered
            textFormat: Text.PlainText
            text: root.title
            color: Appearance.colors.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyMenuSize
            font.weight: Tokens.typographyTitleWeight
        }

        Text {
            id: trailingLabel
            objectName: "ongoingCapsuleTrailing"
            anchors.right: parent.right
            anchors.rightMargin: root.pad
            anchors.verticalCenter: parent.verticalCenter
            width: root.trailingWidth
            horizontalAlignment: Text.AlignRight
            visible: root.trailingText !== "" && root.buttons.length === 0
            textFormat: Text.PlainText
            text: root.trailingText
            color: Appearance.colors.textSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyMenuSize
            font.weight: Tokens.typographyMenuWeight
            // Tabular figures: the width stays while the digits change.
            font.features: {
                "tnum": 1
            }
        }

        // Done: a check symbol, a shape besides any colour (R-8.4).
        Icon {
            id: check
            objectName: "ongoingCapsuleCheck"
            anchors.right: parent.right
            anchors.rightMargin: root.pad
            anchors.verticalCenter: parent.verticalCenter
            visible: root.trailing.kind === "check"
            size: Tokens.menubarIconSize
            color: Appearance.colors.text
            name: "checkmark"
        }

        // The horizon line along the lower edge, on its straight run between the corners: its length the progress, in the horizon
        // line's colour where it holds 3:1 on the Mist, else the text colour (as every line and ring on the Mist: Accent.focusRing).
        // An activity that tells no amount: pale and pulsing as the Dock's launching line, still under Reduce Motion.
        // (Drawn here with the tokens; Grassfield.Ui's shared horizon progress, when it lands, can take its place.)
        Rectangle {
            id: horizon
            objectName: "ongoingCapsuleLine"
            readonly property real run: Math.max(0, body.width - 2 * Tokens.ongoingCapsuleRadius)
            readonly property real share: root.line.kind === "fill" ? root.line.value : root.line.kind === "pulse" ? 1 : 0
            readonly property bool pulsing: root.line.kind === "pulse" && !Appearance.reduceMotion
            readonly property real restOpacity: root.line.kind === "pulse" ? Tokens.dockLaunchingOpacity : 1
            visible: root.line.kind !== "none" && width > 0
            x: Tokens.ongoingCapsuleRadius
            height: PixelGrid.stroke(Tokens.ongoingCapsuleLineThickness, body.pixelRatio)
            y: body.height - height
            width: PixelGrid.snap(horizon.run * horizon.share, body.pixelRatio)
            radius: height / 2
            color: Accent.focusRing(Appearance.colors.accentLine, Appearance.colors.materialTint, Appearance.colors.text, Tokens.controlFocusRingMinContrast)
            opacity: horizon.restOpacity

            SequentialAnimation on opacity {
                running: horizon.pulsing && horizon.visible && root.visible
                loops: Animation.Infinite
                onStopped: horizon.opacity = Qt.binding(() => horizon.restOpacity)

                NumberAnimation {
                    from: Tokens.dockLaunchingOpacity
                    to: Tokens.dockLaunchingPulseLow
                    duration: Tokens.dockLaunchingPulseMs / 2
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Tokens.motionCurveStandard
                }
                NumberAnimation {
                    from: Tokens.dockLaunchingPulseLow
                    to: Tokens.dockLaunchingOpacity
                    duration: Tokens.dockLaunchingPulseMs / 2
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Tokens.motionCurveStandard
                }
            }
        }

        // Decline and Answer of a call that rings, in the popover's order.
        Row {
            id: buttonRow
            objectName: "ongoingCapsuleButtons"
            anchors.right: parent.right
            anchors.rightMargin: root.pad
            anchors.verticalCenter: parent.verticalCenter
            spacing: root.gap
            visible: root.buttons.length > 0
            enabled: !root.folding && !root.ringOver

            Repeater {
                model: root.buttons

                delegate: Button {
                    required property var modelData

                    objectName: "ongoingCapsule-" + modelData.id
                    push: true
                    primary: modelData.id === "answer"
                    destructive: modelData.id === "decline"
                    text: modelData.label
                    onClicked: root.acted(root.drawnId, modelData.id)
                }
            }
        }

        // No other button in the capsule (ADR-0074 P1): a click opens the activity's popover.
        TapHandler {
            enabled: !root.folding
            onTapped: {
                if (root.drawn)
                    root.clicked(root.drawn.id);
            }
        }
    }

    // The title's room and the trailing text's at its widest digits.
    TextMetrics {
        id: titleMetrics
        text: root.title
        font: titleText.font
    }

    TextMetrics {
        id: trailingMetrics
        text: root.trailingText.replace(/[0-9]/g, "0")
        font: trailingLabel.font
    }
}
