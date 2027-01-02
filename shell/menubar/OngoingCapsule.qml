pragma ComponentBehavior: Bound
import qs.platform
import qs.notifications
import qs.overlay.ongoing
import qs.services
import QtQuick
import Quickshell
import Quickshell.Wayland
import Grassfield.Ui
import "../platform/Ongoing.js" as OngoingLogic

// The In Progress capsule (ADR-0074 and its amendment 3, owner decisions Q-51 and Q-191; docs/specs/menubar.md "The In Progress capsule";
// docs/design-system.md section 12.5): what goes on falls from its own place in the menu bar as a drop of Highland Mist and hangs
// ongoing.capsuleGap under the bar. Small, it is one row: the publishing app's icon, the title, the time or the percent (a check when done,
// the word when stopped), and the progress as a horizon line along its lower edge. It comes at a moment (the bar's moment queue), when a
// key or a cable changed something, or while the pointer rests on the item. A click makes it large: what the activity says and lets do
// (OngoingDetails), or the track that plays (NowPlayingDetails), and beside it, as a small drop, the other activity that goes on; a click
// on that one swaps the two. A phone's call that rings has Decline and Answer at its end (CN-12), and stays while it rings. Never centred,
// never black, never a pill: the menus' corner (radius.menu), a panel's when it is large.
//
// It is a popup of the bar's own surface (part of the bar, not a second layer under it: ADR-0074, Consequences), without a
// grab: it never takes the keyboard. The popup reaches from the bar's top so the menu shadow round the capsule is never cut
// along the bar (UI audit of 2026-12-12, O10), and takes input only on the capsule and the gap above it (mask), so the bar's
// items and the windows under the shadow keep every click.
//
// Motion (docs/design-system.md section 8, the drop; Grassfield.Ui's DropPath and DropMist): it comes away from under its item in
// motion.dropOut and gathers back into it in motion.dropIn; from one size to the other it flows in motion.dropOut. Reduce Motion: a fade in
// place within motion.reducedMax. Low Power Mode: the same way, without the neck. The blur follows the capsule (UI audit O6).
// qmllint disable uncreatable-type
PopupWindow {
    // qmllint enable uncreatable-type
    id: root

    // The bar this capsule belongs to (MenuBar's PanelWindow): ongoingItems (the items it draws, an ended activity's lingering
    // one included, redacted while locked), ongoingNow, ongoingButton(id), ongoingText-like helpers and its width.
    required property var bar
    // What the bar wants shown: {id, outcome, large} (outcome null on hover), or null. The bar applies the gates.
    property var wanted: null
    // Cut at once, no fold: a menu or popover of the bar opens (nothing moves under the pointer during a click), the session
    // locks, a window goes full screen.
    property bool suppressed: false

    // What is drawn, kept through the fold: {id, outcome, large, item} (item: the last state seen, for an activity that went), and its id
    // apart (the live item is looked up by it, so keeping the last state does not loop back).
    property var drawn: null
    property string drawnId: ""
    property bool folding: false
    // While it folds (or is about to: what is wanted moved on), the moment it folds from, so the bar keeps an ended activity's
    // item until the capsule is back in it.
    readonly property var foldingMoment: root.drawn && (root.folding || !root.wanted || root.wanted.id !== root.drawn.id) ? root.drawn : null
    // The pointer rests on the capsule (or the gap above it): a moment is held, a hover capsule stays.
    readonly property bool hovered: hoverZone.hovered && root.visible && !root.folding

    // While it shows, the times count their seconds (MenuBridge.watchOngoing).
    readonly property bool watching: root.visible
    // While it shows the track, where it stands is asked every second (Media.watch).
    readonly property bool followsTrack: root.visible && root.drawnId === OngoingLogic.MUSIC
    onFollowsTrackChanged: Media.watch(root.followsTrack)
    onWatchingChanged: MenuBridge.watchOngoing(root.watching)
    Component.onDestruction: {
        if (root.watching)
            MenuBridge.watchOngoing(false);
        if (root.followsTrack)
            Media.watch(false);
    }

    // The bar could not find the item (crowded out, more than ongoing.barMax): the capsule has no place to grow from.
    signal noPlace(string id)
    // A click on the small capsule: the bar makes it large (or folds an ended activity's moment). A click on the drop beside it: the bar
    // opens that one.
    signal clicked(string id)
    // Files are dragged over it, or were dropped on it: the bar takes them (HeldFiles).
    readonly property bool dragOver: dropZone.containsDrag
    // Files dragged over it or over its bar would land in it.
    property bool dropTarget: false
    signal filesDropped(var drop)
    // A button of the large capsule ended what it shows.
    signal finished
    // Decline or Answer.
    signal acted(string id, string action)

    // The item as it is now (its time, its progress), else as it was last seen.
    readonly property var liveItem: {
        if (root.drawnId === "")
            return null;
        return root.bar.capsuleItem(root.drawnId);
    }
    readonly property bool large: root.drawn !== null && root.drawn.large === true
    // A call that rings no more keeps its row while its capsule folds: no button turns into something else under the pointer.
    readonly property bool ringOver: root.drawn !== null && OngoingLogic.rings(root.drawn.item) && !OngoingLogic.rings(root.liveItem)
    readonly property var item: root.ringOver ? root.drawn.item : root.liveItem ?? (root.drawn ? root.drawn.item : null)
    readonly property var buttons: root.item ? OngoingLogic.capsuleButtons(root.item) : []
    readonly property string outcome: root.drawn && root.drawn.outcome ? root.drawn.outcome : ""
    readonly property bool redacted: root.item !== null && root.item.redacted === true
    // Nothing of an app to draw: the locked session, or the shell's own entry (MenuBridge.showOwn). The kind's symbol then.
    readonly property bool unnamed: root.redacted || root.item !== null && root.item.own === true
    readonly property var entry: root.item && !root.redacted && root.item.app !== "" ? Apps.lookup(root.item.app) : null
    readonly property string appName: root.item && !root.redacted && root.item.app !== "" ? Apps.nameFor(root.item.app) : ""
    readonly property string title: root.item && !root.redacted && root.item.title !== "" ? root.item.title : qsTr("In Progress")
    readonly property var trailing: root.item ? OngoingLogic.trailingOf(root.item, root.outcome, root.bar.ongoingNow) : ({kind: "none"})
    readonly property var line: root.item ? OngoingLogic.lineOf(root.item, root.outcome, root.bar.ongoingNow) : ({kind: "none"})
    readonly property string trailingText: root.textOf(root.trailing)
    // What a screen reader hears once when a moment comes forward (ADR-0074 P5), and the capsule's name.
    readonly property string spoken: {
        const what = root.appName !== "" ? qsTr("%1: %2").arg(root.appName).arg(root.title) : root.title;
        if (root.outcome === "done")
            return qsTr("%1, done").arg(what);
        if (root.outcome === "stopped")
            return qsTr("%1, stopped").arg(what);
        if (root.outcome === "incoming")
            return qsTr("%1, incoming call").arg(what);
        if (OngoingLogic.isMessage(root.drawnId) && root.trailingText !== "")
            return qsTr("%1, %2").arg(what).arg(root.trailingText);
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
    // What a key changes keeps one width while its number changes.
    readonly property real smallWidth: PixelGrid.snapUp(OngoingLogic.capsuleWidth(root.contentWidth, OngoingLogic.isMessage(root.drawnId) ? Tokens.ongoingMessageWidth : root.anchorWidth, root.buttons.length > 0 ? Tokens.ongoingCallCapsuleMaxWidth : Tokens.ongoingCapsuleMaxWidth), root.ratio)
    readonly property real pagePad: Tokens.quicksettingsPadding
    readonly property real capsuleWidth: root.large ? Tokens.ongoingPopoverWidth : root.smallWidth
    readonly property real capsuleHeight: root.large ? Math.ceil(page.implicitHeight + 2 * root.pagePad) : Tokens.ongoingCapsuleHeight
    readonly property real capsuleX: PixelGrid.snap(OngoingLogic.capsuleX(root.anchorX, root.capsuleWidth, root.bar.width, Tokens.menubarInsetLeft, Tokens.menubarInsetRight), root.ratio)
    readonly property real capsuleTop: Tokens.menubarHeight + Tokens.ongoingCapsuleGap
    // The capsule at rest, on the display; the one it flows from while it changes size or activity; and the small drop beside it.
    readonly property var rest: ({x: root.capsuleX, y: root.capsuleTop, w: root.capsuleWidth, h: root.capsuleHeight, r: root.large ? Tokens.radiusPopover : Tokens.ongoingCapsuleRadius})
    property var from: null
    readonly property var target: DropPath.between(root.from, root.rest, root.flow, Tokens.motionCurveDropGrow)
    readonly property var second: OngoingLogic.besideOf(root.bar.capsuleItems, root.drawnId)
    readonly property var other: root.large && !root.folding ? root.second : null
    // Kept while the drop beside goes back.
    property var otherDrawn: null
    readonly property string otherText: root.textOf(root.otherDrawn || root.second ? OngoingLogic.trailingOf(root.otherDrawn ?? root.second, "", root.bar.ongoingNow) : null)
    readonly property var otherRest: root.besideBox(root.rest.x, root.rest.w)
    function besideBox(x: real, w0: real): var {
        const w = PixelGrid.snapUp(2 * root.pad + Tokens.ongoingCapsuleIconSize + (root.otherText !== "" ? root.gap + otherMetrics.advanceWidth : 0), root.ratio);
        const left = x - Tokens.spacingSm - w;
        return {x: left >= Tokens.menubarInsetLeft ? left : x + w0 + Tokens.spacingSm, y: root.capsuleTop, w: w, h: Tokens.ongoingCapsuleHeight, r: Tokens.ongoingCapsuleRadius};
    }
    // The popup holds all of them on their way, and their shadow. It has room for the large capsule from the start, as tall as it is
    // wide: a popup that moves or grows while it is drawn shows for a frame at two places, or stretched over the bar.
    readonly property var frame: {
        const wide = PixelGrid.snap(OngoingLogic.capsuleX(root.anchorX, Tokens.ongoingPopoverWidth, root.bar.width, Tokens.menubarInsetLeft, Tokens.menubarInsetRight), root.ratio);
        const room = {x: wide, w: Tokens.ongoingPopoverWidth, h: Tokens.ongoingPopoverWidth};
        const all = [root.rest, room].concat(root.from ? [root.from] : [], root.otherDrawn || root.second ? [root.otherRest, root.besideBox(room.x, room.w)] : []);
        const x = Math.min(...all.map(b => b.x));
        return OngoingLogic.frame(x, Math.max(...all.map(b => b.x + b.w)) - x, root.capsuleTop, Math.max(...all.map(b => b.h)) + DropPath.FALL, root.bar.width, material.shadowMargin, root.ratio);
    }

    // The motion's values: the drop's place on its way (0 under the bar, 1 at rest), the flow from one size to the other, the way of the
    // drop beside it, and the fade that takes their place under Reduce Motion.
    property real place: 1
    property real flow: 1
    property real aside: 0
    property real fade: 0
    readonly property bool still: root.place >= 1 && root.flow >= 1
    readonly property var curves: ({rise: Tokens.motionCurveDropRise, grow: Tokens.motionCurveDropGrow})
    readonly property var shape: DropPath.shapeAt(root.inPopup(root.target), {x: root.anchorX + root.anchorWidth / 2 - root.frame.left, y: Tokens.menubarHeight}, root.place, root.curves, !Battery.lowPower, false)
    readonly property var asideShape: {
        if (!root.otherDrawn || root.aside <= 0)
            return null;
        const body = root.shape.body;
        const to = root.inPopup(root.otherRest);
        const out = Math.min(DropPath.SEED, body.w / 2);
        return DropPath.shapeAt(to, {x: to.x < body.x ? body.x + out : body.x + body.w - out, y: to.y + to.h / 2}, root.aside, root.curves, !Battery.lowPower, true);
    }
    // Small or large: how much of the row shows (the rest is the large capsule's), as the drop flows from one to the other.
    property real rowShare: root.large ? 0 : 1
    Behavior on rowShare {
        enabled: root.visible && !root.folding && root.place > 0

        NumberAnimation {
            duration: Appearance.duration(Tokens.motionNormal)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.curve
        }
    }
    // What the capsule says shows once it has its shape.
    readonly property real ink: root.shape.ink * root.fade
    function inPopup(b: var): var {
        return {x: b.x - root.frame.left, y: b.y, w: b.w, h: b.h, r: b.r};
    }
    function textOf(t: var): string {
        return !t ? "" : t.kind === "time" ? t.text : t.kind === "percent" ? qsTr("%1%").arg(t.value) : t.kind === "minutes" ? Countdowns.minutesText(t.value) : t.kind === "word" ? qsTranslate("OngoingCapsule", "Stopped") : "";
    }

    // Another size, or another activity: the capsule flows from what it was. A width that only follows its words changes at once, as the
    // place of its item does.
    property string restKey: ""
    property var restBefore: null
    onRestChanged: {
        const key = root.drawnId + (root.large ? " large " + Math.round(root.capsuleHeight) : "");
        const turned = root.visible && !root.folding && root.restKey !== "" && key !== root.restKey && root.restBefore;
        root.restKey = root.drawnId === "" ? "" : key;
        if (turned && !Appearance.reduceMotion && root.place >= 1) {
            root.from = root.flow < 1 ? DropPath.between(root.from, root.restBefore, root.flow, Tokens.motionCurveDropGrow) : root.restBefore;
            flowAnimation.restart();
        }
        root.restBefore = root.rest;
    }
    onOtherChanged: {
        if (root.other) {
            const swap = root.otherDrawn && root.otherDrawn.id !== root.other.id;
            root.otherDrawn = root.other;
            if (swap || root.aside <= 0 || asideOut.running) {
                asideOut.stop();
                asideIn.restart();
            }
        } else if (root.otherDrawn) {
            asideIn.stop();
            asideOut.restart();
        }
    }

    // qmllint disable missing-type incompatible-type
    anchor.window: root.bar
    anchor.rect: Qt.rect(Math.min(root.frame.left, Math.max(0, root.bar.width - 1)), 0, 1, 1)
    anchor.edges: Edges.Top | Edges.Left
    anchor.gravity: Edges.Bottom | Edges.Right
    anchor.adjustment: PopupAdjustment.None
    // Input on the capsule and the gap above it only: the pointer goes from the item down onto it without leaving it.
    mask: Region {
        item: hoverZone

        Region {
            item: root.asideShape ? asideZone : null
        }
    }
    BackgroundEffect.blurRegion: Appearance.effectiveTransparency > 0 && root.visible && Appearance.blurShown(root.fade) && root.place > 0 ? blurRegion : null
    // qmllint enable missing-type incompatible-type
    implicitWidth: root.frame.width
    implicitHeight: root.frame.height
    color: "transparent"
    visible: false

    // qmllint disable missing-type
    Region {
        id: blurRegion
        x: root.shape.body.x
        y: root.shape.body.y
        width: root.shape.body.w
        height: root.shape.body.h
        radius: root.shape.body.r

        Region {
            x: root.asideShape ? root.asideShape.body.x : 0
            y: root.asideShape ? root.asideShape.body.y : 0
            width: root.asideShape ? root.asideShape.body.w : 0
            height: root.asideShape ? root.asideShape.body.h : 0
            radius: root.asideShape ? root.asideShape.body.r : 0
        }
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
            if ((w.outcome ?? null) !== (root.drawn.outcome ?? null) || root.large !== (w.large === true) || root.ringOver) {
                root.drawn = {id: w.id, outcome: w.outcome, large: w.large === true, item: root.liveItem ?? root.drawn.item};
                root.reanchor();
            }
            return;
        }
        // From the large capsule of one activity to that of the other: it flows from one's place to the other's.
        if (root.large && w && w.large === true && root.bar.ongoingButton(w.id)) {
            root.anchorItem = null;
            root.drawn = {id: w.id, outcome: w.outcome, large: true, item: root.bar.capsuleItem(w.id)};
            root.drawnId = w.id;
            root.reanchor();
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
        root.from = null;
        root.flow = 1;
        root.restKey = "";
        root.drawn = {id: w.id, outcome: w.outcome, large: w.large === true, item: root.bar.capsuleItem(w.id)};
        // drawnId first: reanchor() reads nothing while it is empty, and the capsule must take this item's place as it
        // appears, not the previous capsule's (or 0 for the session's first).
        root.drawnId = w.id;
        root.reanchor();
        foldAnimation.stop();
        root.place = Appearance.reduceMotion ? 1 : 0;
        root.fade = 0;
        root.visible = true;
        dropAnimation.restart();
        // A moment is said once to assistive technologies, politely, from the item it comes from (ADR-0074 P5); the capsule
        // takes no focus.
        if (w.outcome)
            button.Accessible.announce(root.spoken);
    }

    // Reads the item's place again: its delegate may have been rebuilt, so it is looked up by the activity's id. Not once the capsule goes
    // back: it goes to where it came from. An answered call's item says more than one that rings, so it grows to the left, and the
    // capsule jumped with it before it folded (VQ-073).
    function reanchor(): void {
        if (root.drawnId === "" || root.folding || root.ringOver || root.rangOver())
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
        dropAnimation.stop();
        root.folding = true;
        foldAnimation.restart();
    }

    function cut(): void {
        dropAnimation.stop();
        foldAnimation.stop();
        flowAnimation.stop();
        asideIn.stop();
        asideOut.stop();
        root.visible = false;
        root.folding = false;
        root.drawn = null;
        root.drawnId = "";
        root.fade = 0;
        root.aside = 0;
        root.otherDrawn = null;
        root.anchorItem = null;
    }

    // As `ringOver`, which may be told after the item has moved.
    function rangOver(): bool {
        return root.drawn !== null && OngoingLogic.rings(root.drawn.item) && !OngoingLogic.rings(root.bar.capsuleItem(root.drawnId));
    }

    // The last state of a live activity, kept for its fold when it goes.
    onLiveItemChanged: {
        if (root.rangOver()) {
            Qt.callLater(root.sync);
            return;
        }
        if (root.liveItem && root.drawn && !root.folding)
            root.drawn = {id: root.drawn.id, outcome: root.drawn.outcome, large: root.large, item: root.liveItem};
    }

    ParallelAnimation {
        id: dropAnimation

        // The way out is even: its curves are in the shape (DropPath.shapeAt).
        NumberAnimation {
            target: root
            property: "place"
            to: 1
            duration: Appearance.reduceMotion ? 0 : Tokens.motionDropOut
            easing.type: Easing.Linear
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
            property: "place"
            to: Appearance.reduceMotion ? 1 : 0
            duration: Appearance.reduceMotion ? 0 : Tokens.motionDropIn
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Tokens.motionCurveDropIn
        }
        // A drop goes whole: it is its place that takes it away.
        NumberAnimation {
            target: root
            property: "fade"
            to: Appearance.reduceMotion ? 0 : 1
            duration: Appearance.duration(Tokens.motionDropIn)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.curveExit
        }
        NumberAnimation {
            target: root
            property: "aside"
            to: 0
            duration: Appearance.reduceMotion ? 0 : Tokens.motionDropIn / 2
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Tokens.motionCurveDropIn
        }

        onFinished: {
            root.visible = false;
            root.folding = false;
            root.drawn = null;
            root.drawnId = "";
            root.otherDrawn = null;
            root.anchorItem = null;
            root.from = null;
            Qt.callLater(root.sync);
        }
    }

    // Even too: DropPath.between holds its curve.
    // retarget-ok: a share of the way, not a place: started again on its way, it leaves from the shape on screen (root.from)
    NumberAnimation {
        id: flowAnimation
        target: root
        property: "flow"
        from: 0
        to: 1
        duration: Tokens.motionDropOut
        easing.type: Easing.Linear
        onFinished: root.from = null
    }

    // The drop beside leaves the large one, not the bar: it waits for the large one to be in its place.
    SequentialAnimation {
        id: asideIn

        ScriptAction {
            script: root.aside = 0
        }
        PauseAnimation {
            duration: Appearance.reduceMotion || root.place >= 1 ? 0 : Tokens.motionDropOut
        }
        NumberAnimation {
            target: root
            property: "aside"
            to: 1
            duration: Appearance.reduceMotion ? 0 : Tokens.motionDropOut
            easing.type: Easing.Linear
        }
    }

    NumberAnimation {
        id: asideOut
        target: root
        property: "aside"
        to: 0
        duration: Appearance.reduceMotion ? 0 : Tokens.motionDropIn
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Tokens.motionCurveDropIn
        onFinished: root.otherDrawn = null
    }

    // The capsule and the gap above it: where it takes the pointer.
    Item {
        id: hoverZone
        x: root.capsuleX - root.frame.left
        y: Tokens.menubarHeight
        width: root.capsuleWidth
        height: Tokens.ongoingCapsuleGap + root.capsuleHeight

        DropArea {
            id: dropZone
            anchors.fill: parent
            keys: ["text/uri-list"]
            onDropped: drop => root.filesDropped(drop)
        }

        HoverHandler {
            id: hoverZoneHover
        }
        readonly property bool hovered: hoverZoneHover.hovered || bodyHover.hovered || asideHover.hovered
    }

    // The tint of all of it, in one shape.
    DropMist {
        anchors.fill: parent
        opacity: root.fade
        shape: root.shape
        beside: root.asideShape
        ceiling: Tokens.menubarHeight
        color: material.fillColor
        hairline: material.hairline
        edge: material.borderEnabled ? "transparent" : Appearance.withAlpha(material.mistEdgeColor, material.mistEdgeOpacity)
    }

    Item {
        id: body
        objectName: "ongoingCapsule"

        // The window's device pixels per logical pixel (PixelGrid, ADR-0073).
        // The bar's, on the same output: this window's own is only known once it shows, and a size that changes as it comes left it
        // undrawn at 1.25 (seen under sway).
        property real pixelRatio: PixelGrid.ratio(root.bar, Screen.devicePixelRatio)

        x: root.shape.body.x
        y: root.shape.body.y
        width: root.shape.body.w
        height: root.shape.body.h
        opacity: root.fade
        // A file or a button of the large capsule takes the hover from what lies behind it: this one hears it as their parent.
        HoverHandler {
            id: bodyHover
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
            // The tint is DropMist's, which draws it with the neck; the edge and the rim are here once nothing hangs from the bar.
            fillEnabled: false
            borderEnabled: root.shape.necks.length === 0 && root.shape.foot.r <= 0 && (root.asideShape === null || root.asideShape.necks.length === 0)
            highlightEnabled: borderEnabled
            radius: root.shape.body.r
            backdropRect: Qt.rect(root.capsuleX, root.capsuleTop, root.capsuleWidth, root.capsuleHeight)
        }
        // Once it has its shape: a ring that grows with the drop would be a second outline.
        DropRing {
            objectName: "ongoingCapsuleDropRing"
            active: root.dropTarget && root.still
            shapeRadius: root.shape.body.r
        }

        // Small: the row, over the capsule's whole width. As the drop takes its shape or gathers, the row keeps the width it has at rest and is
        // cut at the drop's sides: its words lost their end while they faded (VQ-073).
        Item {
            anchors.fill: parent
            clip: root.place < 1

            Item {
                id: row
                objectName: "ongoingCapsuleRow"
                anchors.horizontalCenter: parent.horizontalCenter
                width: root.place < 1 ? root.target.w : parent.width
                height: parent.height
                opacity: root.ink * root.rowShare
                visible: !root.large || root.rowShare > 0
                enabled: !root.large

                // The row: the app's icon, the title, the time or the percent (a check when done, the word when stopped).
                TintedIcon {
                    id: appIcon
                    x: root.pad
                    y: PixelGrid.snap((row.height - height) / 2, body.pixelRatio)
                    width: Tokens.ongoingCapsuleIconSize
                    height: Tokens.ongoingCapsuleIconSize
                    size: Tokens.ongoingCapsuleIconSize
                    visible: !root.unnamed
                    source: root.unnamed || !root.item ? "" : ThemeIcons.appIcon(root.entry ? root.entry.icon : root.item.app, "application-x-executable")
                    asynchronous: true
                    fallback: "app"
                    fallbackLabel: root.appName
                }

                // Locked (a defence in depth: the bar is not shown over the lock): the kind's symbol instead of the app's icon.
                Icon {
                    x: root.pad
                    y: PixelGrid.snap((row.height - height) / 2, body.pixelRatio)
                    visible: root.unnamed
                    size: Tokens.ongoingCapsuleIconSize
                    color: Appearance.colors.text
                    name: OngoingLogic.glyphOf(root.item)
                }

                ElidedText {
                    id: titleText
                    objectName: "ongoingCapsuleTitle"
                    x: appIcon.x + Tokens.ongoingCapsuleIconSize + root.gap
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(0, row.width - x - root.pad - (root.endWidth > 0 ? root.gap + root.endWidth : 0))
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
                    readonly property real run: Math.max(0, row.width - 2 * Tokens.ongoingCapsuleRadius)
                    readonly property real share: root.line.kind === "fill" ? root.line.value : root.line.kind === "pulse" ? 1 : 0
                    readonly property bool pulsing: root.line.kind === "pulse" && !Appearance.reduceMotion
                    readonly property real restOpacity: root.line.kind === "pulse" ? Tokens.dockLaunchingOpacity : 1
                    visible: root.line.kind !== "none" && width > 0
                    x: Tokens.ongoingCapsuleRadius
                    height: PixelGrid.stroke(Tokens.ongoingCapsuleLineThickness, body.pixelRatio)
                    y: row.height - height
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
            }
        }

        // Large: what the activity says and lets do, or the track. It takes its place as the drop has it.
        Item {
            anchors.fill: parent
            clip: root.flow < 1
            opacity: root.ink * (1 - root.rowShare)
            visible: root.large && opacity > 0

            Loader {
                id: page
                objectName: "ongoingCapsulePage"
                x: root.pagePad
                y: root.pagePad
                active: root.large
                sourceComponent: root.drawnId === OngoingLogic.MUSIC ? musicPage : activityPage
            }
        }

        Component {
            id: musicPage

            NowPlayingDetails {
                width: Tokens.ongoingPopoverWidth - 2 * root.pagePad
                enabled: !root.folding
                onFinished: root.finished()
            }
        }

        Component {
            id: activityPage

            OngoingDetails {
                width: Tokens.ongoingPopoverWidth - 2 * root.pagePad
                enabled: !root.folding
                activityId: root.drawnId
                onFinished: root.finished()
            }
        }

        // A click on the small capsule makes it large; large, it holds its own buttons.
        TapHandler {
            longPressThreshold: 0
            enabled: !root.folding && !root.large
            onTapped: {
                if (root.drawn)
                    root.clicked(root.drawn.id);
            }
        }
    }

    // The small drop beside the large capsule: the other activity's symbol and its time. A click swaps the two.
    Item {
        id: asideZone
        objectName: "ongoingCapsuleBeside"
        readonly property var box: root.asideShape ? root.asideShape.body : ({x: 0, y: 0, w: 0, h: 0, r: 0})
        x: box.x
        y: box.y
        width: box.w
        height: box.h
        visible: root.asideShape !== null
        opacity: root.fade * (root.asideShape ? root.asideShape.ink : 0)
        Accessible.role: Accessible.Button // button-ok: the small drop beside, a whole capsule drawn by DropMist
        Accessible.name: root.otherDrawn ? root.bar.ongoingName(root.otherDrawn) : ""
        Accessible.onPressAction: root.clicked(root.otherDrawn.id)

        // Its Mist's edge at rest, as the large capsule's (which is its Material's own).
        Rectangle {
            anchors.fill: parent
            visible: material.borderEnabled
            radius: Tokens.ongoingCapsuleRadius
            color: "transparent"
            border.width: material.hairline
            border.color: Appearance.withAlpha(material.mistEdgeColor, material.mistEdgeOpacity)
        }

        Icon {
            x: root.pad
            anchors.verticalCenter: parent.verticalCenter
            size: Tokens.ongoingCapsuleIconSize
            color: Appearance.colors.text
            name: OngoingLogic.glyphOf(root.otherDrawn)
        }

        Text {
            anchors.right: parent.right
            anchors.rightMargin: root.pad
            anchors.verticalCenter: parent.verticalCenter
            visible: root.otherText !== ""
            textFormat: Text.PlainText
            text: root.otherText
            color: Appearance.colors.text
            font: trailingLabel.font
        }

        HoverHandler {
            id: asideHover
        }
        TapHandler {
            longPressThreshold: 0
            enabled: !root.folding && root.otherDrawn !== null
            onTapped: root.clicked(root.otherDrawn.id)
        }
    }

    TextMetrics {
        id: otherMetrics
        text: root.otherText.replace(/[0-9]/g, "0")
        font: trailingLabel.font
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
