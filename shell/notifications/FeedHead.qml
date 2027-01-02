import QtQuick
import QtQuick.Window
import Grassfield.Ui

// The head of Le Fil / The Feed (cahier des charges § 6.7: the title line is redrawn, R-4.8.5; docs/design-system.md sections 5,
// 4.3 and 12.11): one Mist plate of the notification class across the column, there whenever the Feed is open. On it:
//  * the Feed's name, "The Feed" (fr « Le Fil »), the small heading (R-5.3.2: the Feed's own title);
//  * Calm's switch: Calm (R-4.8.5; Q-42: the one mode, the former Quiet merged into it): banners are held back but critical
//    ones and those of its allowed apps, the Feed keeps collecting. Its glyph, its name written beside it and the switch;
//  * Clear All, a round x, while there are notifications (`clearShown`);
//  * Undo, a word on a capsule beside the name, for a while after a clear (`undoShown`): one wrong click never loses the thread.
// Its text sits on its own Mist, so it holds A2 over any wallpaper at every Mist level: no ink is read from the backdrop.
// The host (Feed.qml) binds `calm` and `clearShown`, answers `calmToggled` and `clearAllRequested`, registers `plate` as a
// blur surface and gives `backdropRect` (the head at rest). Keyboard: the switch, then Clear All, are the Feed's first Tab stops
// (NotificationList.undoTarget, headTarget and clearTarget, CenterLogic.headStep).
Item {
    id: root

    // Calm is on (calm.on).
    property bool calm: false
    // There is something to clear: Clear All shows.
    property bool clearShown: false
    // What was cleared can still come back: Undo shows.
    property bool undoShown: false
    // The area of the output the plate's Mist is judged over (the head at rest, not where the sliding column is).
    property alias backdropRect: headPlate.backdropRect
    readonly property alias plate: headPlate
    readonly property alias calmSwitch: calmToggle
    readonly property alias clearAllButton: clearAll
    readonly property alias undoButton: undo

    signal calmToggled(bool on)
    signal clearAllRequested
    signal undoRequested

    // The name of the switch leaves before the Feed's own name is cut: the moon and the switch stay, and the switch keeps its
    // accessible name (audit of January 2027, VQ-005: "The Fe…" beside Undo).
    readonly property real controlsWidth: moon.width + calmLabel.implicitWidth + calmToggle.width + 2 * Tokens.spacingSm
        + (root.clearShown ? clearAllBadge.width + Tokens.spacingSm : 0)
    readonly property bool calmNamed: headTitle.implicitWidth + (root.undoShown ? undo.width + Tokens.spacingSm : 0) + Tokens.spacingSm + root.controlsWidth <= root.width - 2 * Tokens.spacingMd

    implicitHeight: Math.max(Tokens.notificationHeadHeight, headTitle.implicitHeight + 2 * Tokens.spacingSm)
    height: implicitHeight

    Material {
        id: headPlate
        objectName: "headPlate"
        mistClass: "notification"
        anchors.fill: parent
        radius: Tokens.radiusBanner
        shadowEnabled: false
    }

    // "The Feed" (lexicon, R-4.8.5: Centre de notifications -> Le Fil), the small heading. Too long for its room (a
    // translation, Text Size), it ends in an ellipsis and keeps its whole text as its accessible name (Heading, R-8.5).
    Heading {
        id: headTitle
        objectName: "headTitle"
        role: "small"
        x: Tokens.spacingMd
        anchors.verticalCenter: parent.verticalCenter
        width: (undo.visible ? undo.x : headControls.x) - x - Tokens.spacingSm
        text: qsTr("The Feed")
    }

    Button {
        id: undo
        objectName: "undoButton"
        visible: root.undoShown
        push: true // a capsule, as every other button of the Feed (visual audit of January 2027, VQ-033)
        x: headControls.x - width - Tokens.spacingSm
        anchors.verticalCenter: parent.verticalCenter
        text: qsTr("Undo")
        onClicked: {
            const held = undo.activeFocus;
            root.undoRequested();
            // The keyboard follows what it did: back on Clear All.
            if (held && clearAll.visible)
                clearAll.forceActiveFocus(Qt.TabFocusReason);
        }
    }

    Row {
        id: headControls
        x: parent.width - width - Tokens.spacingMd
        anchors.verticalCenter: parent.verticalCenter
        spacing: Tokens.spacingSm

        Icon {
            id: moon
            anchors.verticalCenter: parent.verticalCenter
            size: Tokens.menuIconSize
            name: "moon"
        }

        Text {
            id: calmLabel
            objectName: "calmLabel"
            visible: root.calmNamed
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("Calm")
            textFormat: Text.PlainText
            color: Appearance.colors.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
            font.weight: Tokens.typographyMenuWeight
        }

        Toggle {
            id: calmToggle
            objectName: "calmSwitch"
            anchors.verticalCenter: parent.verticalCenter
            checked: root.calm
            accessibleName: qsTr("Calm")
            onToggled: value => root.calmToggled(value)
        }

        // Clear All: the head's tinted badge with the shared compact icon button on it, round, the one close symbol (UI audit of
        // 2026-12-12, K3 and K14). It acts only while shown, by key or by assistive technology too (ToolButton.activate).
        Item {
            id: clearAllBadge
            anchors.verticalCenter: parent.verticalCenter
            visible: root.clearShown
            width: Tokens.notificationTitleCloseSize
            height: width

            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: Appearance.withAlpha(Appearance.mistTintOn(Screen.name, Appearance.dark), Appearance.fixedMistAlpha(Tokens.notificationCloseTintOpacity))
                // One device pixel at every scale.
                border.width: PixelGrid.hairline(PixelGrid.ratio(Window.window, Screen.devicePixelRatio))
                border.color: Appearance.withAlpha(Appearance.colors.materialBorder, Tokens.materialBorderOpacity * Tokens.notificationCloseBorderScale)
            }

            ToolButton {
                id: clearAll
                objectName: "clearAllButton"
                anchors.fill: parent
                compact: true
                capsule: true
                dimsWithWindow: false
                iconName: "close-glyph"
                accessibleName: qsTr("Clear All")
                onClicked: {
                    const held = clearAll.activeFocus;
                    root.clearAllRequested();
                    if (held && undo.visible)
                        undo.forceActiveFocus(Qt.TabFocusReason);
                }
            }
        }
    }
}
