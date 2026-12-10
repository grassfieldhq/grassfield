import QtQuick
import QtQuick.Window
import Grassfield.Ui

// The head of Le Fil / The Feed (cahier des charges § 6.7: the title line is redrawn, R-4.8.5; docs/design-system.md sections 5,
// 4.3 and 12.11): one Mist plate of the notification class across the column, there whenever the Feed is open. On it:
//  * the Feed's name, "The Feed" (fr « Le Fil »), in Fraunces, the small heading (R-5.3.2: the Feed's own title);
//  * Calm's switch: Calm (R-4.8.5; Q-42: the one mode, the former Quiet merged into it): banners are held back but critical
//    ones and those of its allowed apps, the Feed keeps collecting. Its glyph, its name written beside it and the switch;
//  * Clear All, a round x, while there are notifications (`clearShown`).
// Its text sits on its own Mist, so it holds A2 over any wallpaper at every Mist level: no ink is read from the backdrop.
// The host (Feed.qml) binds `calm` and `clearShown`, answers `calmToggled` and `clearAllRequested`, registers `plate` as a
// blur surface and gives `backdropRect` (the head at rest). Keyboard: the switch, then Clear All, are the Feed's first Tab stops
// (NotificationList.headTarget and clearTarget, CenterLogic.headStep).
Item {
    id: root

    // Calm is on (calm.on).
    property bool calm: false
    // There is something to clear: Clear All shows.
    property bool clearShown: false
    // The area of the output the plate's Mist is judged over (the head at rest, not where the sliding column is).
    property alias backdropRect: headPlate.backdropRect
    readonly property alias plate: headPlate
    readonly property alias calmSwitch: calmToggle
    readonly property alias clearAllButton: clearAll

    signal calmToggled(bool on)
    signal clearAllRequested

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

    // "The Feed" (lexicon, R-4.8.5: Centre de notifications -> Le Fil), the small heading in Fraunces. Too long for its room (a
    // translation, Text Size), it ends in an ellipsis and keeps its whole text as its accessible name (Heading, R-8.5).
    Heading {
        id: headTitle
        objectName: "headTitle"
        role: "small"
        x: Tokens.spacingMd
        anchors.verticalCenter: parent.verticalCenter
        width: headControls.x - x - Tokens.spacingSm
        text: qsTr("The Feed")
    }

    Row {
        id: headControls
        x: parent.width - width - Tokens.spacingMd
        anchors.verticalCenter: parent.verticalCenter
        spacing: Tokens.spacingSm

        Icon {
            anchors.verticalCenter: parent.verticalCenter
            size: Tokens.menuIconSize
            name: "moon"
        }

        Text {
            id: calmLabel
            objectName: "calmLabel"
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

        Item {
            id: clearAll
            objectName: "clearAllButton"

            anchors.verticalCenter: parent.verticalCenter
            visible: root.clearShown
            width: Tokens.notificationTitleCloseSize
            height: width
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: qsTr("Clear All")
            Accessible.focusable: true
            Accessible.onPressAction: if (root.clearShown)
                root.clearAllRequested()
            Keys.onPressed: event => {
                if (ActivationKeys.activation(event.key)) {
                    if (root.clearShown)
                        root.clearAllRequested();
                    event.accepted = true;
                }
            }

            FocusGuard {}

            KeyFocus {
                id: clearAllFocus
            }

            FocusRing {
                shapeRadius: width / 2
                visible: clearAllFocus.active
            }

            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: Appearance.withAlpha(Appearance.colors.materialTint, Appearance.fixedMistAlpha(Tokens.notificationCloseTintOpacity))
                // One device pixel at every scale.
                border.width: 1 / Math.max(1, Screen.devicePixelRatio)
                border.color: Appearance.withAlpha(Appearance.colors.materialBorder, Tokens.materialBorderOpacity * Tokens.notificationCloseBorderScale)
            }

            // Pressed: the shared pressed fill over the disk.
            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: Appearance.withAlpha(Appearance.colors.hover, Tokens.controlPressedOpacity)
                visible: clearAllArea.pressed
            }

            CloseGlyph {

                anchors.centerIn: parent

            }

            MouseArea {
                id: clearAllArea
                anchors.centerIn: parent
                // The click target reaches density.minHit around the symbol (R-5.4.3).
                width: Math.max(parent.width, Tokens.densityMinHit)
                height: Math.max(parent.height, Tokens.densityMinHit)
                cursorShape: Qt.ArrowCursor
                onClicked: root.clearAllRequested()
            }
        }
    }
}
