import QtQuick

// The one form of every alert (docs/design-system.md sections 4.3, 7, 8 and 12.10; cahier des charges R-4.5.1, R-5.2.1, R-7.3;
// the UI audit of 2026-12-09, section 10.5): the system prompts (the polkit sheet, the secret sheets and their notices, the
// safe-mode alert) and the portal's permission alerts share it, whatever process draws them.
// - Shape: panel.alertWidth wide, radius.alert, Highland Mist of the panel class with an alert's elevation; its symbol, its
//   bold title and its text left-aligned panel.alertTextInset from the edges (the host puts them in `content`, from the top),
//   its footer (AlertButtons: capsules of one width, stacked with the default on top when they do not fit) spacing.lg from the
//   edges. Its place on the output (a little above the middle, panel.dialogRaise) is its window's.
// - An app window's alert (`paper`: the portal's permission alerts, opaque as every application window, ADR-0002): the Mist
//   of the panel class without blur over the window's paper (the Reduced profile, cahier § 5.2), the compositor's shadow.
//   `windowCut`: the alert fills its window and the compositor cuts its corner and draws its edge (a window rule rounds that
//   window to radius.alert): square paper and Mist, no matt edge of its own and no entrance of its own (the compositor's window
//   animation is the entrance: one owner per surface). A round alert in a window cut to the window radius left transparent
//   crescents between the alert and the compositor's shadow (UI audit of 2026-12-12, O4).
// - Entrance (section 8, Alert): it grows from motion.alertFrom while it fades in, in motion.normal on the enter curve, when it
//   is made and each time it shows again; under Reduce Motion it fades where it stands within motion.reducedMax. Display only:
//   no focus, key or click waits for it.
// What tells one alert from another is its content (the security process's symbol and title, its dimmed screen), never its
// frame.
FocusScope {
    id: root

    // The symbol, the title and the text, from the top (a Column of spacing.md).
    default property alias content: column.data
    // Under the text: the buttons (AlertButtons), or what takes their place.
    property alias footer: footerItem.data
    property bool paper: false
    // The window's corner is the alert's (see above): the frame draws square and edgeless.
    property bool windowCut: false
    property bool entrance: !windowCut

    readonly property Item surface: material
    readonly property real cornerRadius: Tokens.radiusAlert
    // The corner the frame draws: its own, or none when the window's corner cuts it.
    readonly property real drawnRadius: root.windowCut ? 0 : root.cornerRadius
    // The footer's inset from the edges, and the text's.
    readonly property real pad: Tokens.spacingLg
    readonly property real textInset: Tokens.panelAlertTextInset
    // The room a window leaves round the alert for its shadow.
    readonly property int shadowMargin: material.shadowMargin
    // The alert as drawn, in its parent's coordinates: grown about its centre while it enters. What a host's blur region takes, as
    // numbers: a region that follows an item hears neither the item's scale nor its parents' moves (VQ-063).
    readonly property rect drawn: Qt.rect(root.x + root.width * (1 - root.scale) / 2, root.y + root.height * (1 - root.scale) / 2, root.width * root.scale, root.height * root.scale)
    // The window's device pixels per logical pixel (PixelGrid, ADR-0073): the text's height has fractions, so the footer's place
    // and the frame's height are rounded up to whole device pixels (UI audit of 2026-12-12, P9).
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    readonly property real footerY: PixelGrid.snapUp(root.pad + column.implicitHeight + Tokens.spacingLg, root.pixelRatio)

    width: Tokens.panelAlertWidth
    height: PixelGrid.snapUp(footerItem.height > 0 ? root.footerY + footerItem.height + root.pad : root.pad + column.implicitHeight + root.pad, root.pixelRatio)

    // The window's paper under an app window's alert.
    Rectangle {
        visible: root.paper
        anchors.fill: parent
        radius: root.drawnRadius
        color: Appearance.colors.windowBackground
    }

    Material {
        id: material
        anchors.fill: parent
        radius: root.drawnRadius
        mistClass: "panel"
        elevation: "alert"
        shadowEnabled: !root.paper
        borderEnabled: !root.windowCut
    }

    Column {
        id: column
        x: root.textInset
        y: root.pad
        width: root.width - 2 * root.textInset
        spacing: Tokens.spacingMd
    }

    Item {
        id: footerItem
        x: root.pad
        y: root.footerY
        width: root.width - 2 * root.pad
        height: {
            let tallest = 0;
            for (let i = 0; i < footerItem.children.length; i++)
                tallest = Math.max(tallest, footerItem.children[i].y + footerItem.children[i].height);
            return tallest;
        }
    }

    // retarget-ok: it starts only as the alert becomes visible (made, or shown again by its window): nothing of it is on screen
    ParallelAnimation {
        id: entering

        NumberAnimation {
            target: root
            property: "scale"
            from: Appearance.reduceMotion ? 1 : Tokens.motionAlertFrom
            to: 1
            duration: Appearance.duration(Tokens.motionNormal)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.curveEnter
        }
        NumberAnimation {
            target: root
            property: "opacity"
            from: 0
            to: 1
            duration: Appearance.duration(Tokens.motionNormal)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.curveEnter
        }
    }

    // `height` is that of the content as it is now, without waiting for the next frame.
    function settle(): void {
        column.forceLayout();
    }

    // On creation, and each time it shows again (a notice kept in its window, shown when needed).
    function enter(): void {
        if (root.entrance && root.visible)
            entering.restart();
    }

    Component.onCompleted: root.enter()
    onVisibleChanged: if (root.visible)
        root.enter()
}
