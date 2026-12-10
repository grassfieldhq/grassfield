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
    property bool entrance: true

    readonly property Item surface: material
    readonly property real cornerRadius: Tokens.radiusAlert
    // The footer's inset from the edges, and the text's.
    readonly property real pad: Tokens.spacingLg
    readonly property real textInset: Tokens.panelAlertTextInset
    // The room a window leaves round the alert for its shadow.
    readonly property int shadowMargin: material.shadowMargin

    width: Tokens.panelAlertWidth
    height: root.pad + column.implicitHeight + (footerItem.height > 0 ? Tokens.spacingLg + footerItem.height : 0) + root.pad

    // The window's paper under an app window's alert.
    Rectangle {
        visible: root.paper
        anchors.fill: parent
        radius: root.cornerRadius
        color: Appearance.colors.windowBackground
    }

    Material {
        id: material
        anchors.fill: parent
        radius: root.cornerRadius
        mistClass: "panel"
        elevation: "alert"
        shadowEnabled: !root.paper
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
        y: root.pad + column.implicitHeight + Tokens.spacingLg
        width: root.width - 2 * root.pad
        height: {
            let tallest = 0;
            for (let i = 0; i < footerItem.children.length; i++)
                tallest = Math.max(tallest, footerItem.children[i].y + footerItem.children[i].height);
            return tallest;
        }
    }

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

    // On creation, and each time it shows again (a notice kept in its window, shown when needed).
    function enter(): void {
        if (root.entrance && root.visible)
            entering.restart();
    }

    Component.onCompleted: root.enter()
    onVisibleChanged: if (root.visible)
        root.enter()
}
