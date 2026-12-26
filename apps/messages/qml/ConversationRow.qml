import QtQuick
import Grassfield.Ui

// A conversation in the list: with whom, when, and its last words on two lines. Unread: its name in bold and a short upright line of
// the horizon's weight at its start (never a dot).
SidebarRow {
    id: root

    // {thread, title, text, time, read} (messagelogic.h threadRows).
    required property var row

    signal clicked

    hovered: mouse.containsMouse
    Accessible.ignored: false
    Accessible.role: Accessible.ListItem
    Accessible.name: (root.row.read ? qsTr("%1, %2") : qsTr("%1, %2, unread")).arg(root.row.title).arg(root.row.time)
    Accessible.description: root.row.text
    Accessible.selectable: true
    Accessible.selected: root.selected
    Accessible.onPressAction: root.clicked()

    Rectangle {
        objectName: "unreadMark"
        visible: !root.row.read
        x: (Tokens.spacingMd - width) / 2
        anchors.verticalCenter: title.verticalCenter
        width: PixelGrid.stroke(Tokens.horizonThickness, PixelGrid.ratio(root.Window.window, Screen.devicePixelRatio))
        height: Tokens.messagesUnreadMark
        radius: width / 2
        color: root.accented ? root.textColor : Appearance.colors.accentLine
    }

    Text {
        id: time
        textFormat: Text.PlainText
        anchors.right: parent.right
        anchors.rightMargin: Tokens.spacingSm
        anchors.baseline: title.baseline
        text: root.row.time
        color: root.secondaryColor
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyCaptionSize
        font.weight: Tokens.typographySmallWeight
    }

    ElidedText {
        id: title
        anchors.left: parent.left
        anchors.leftMargin: Tokens.spacingMd
        anchors.right: time.left
        anchors.rightMargin: Tokens.spacingSm
        // The name over its two lines, or its one, in the middle of the row.
        y: Math.round((root.height - height - words.height) / 2)
        host: root
        hostHovered: root.hovered
        text: root.row.title
        textFormat: Text.PlainText
        maximumLineCount: 1
        color: root.textColor
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyBodySize
        font.weight: root.row.read ? Tokens.typographyMenuWeight : Tokens.typographyTitleWeight
    }

    Text {
        id: words
        anchors.left: title.left
        anchors.right: parent.right
        anchors.rightMargin: Tokens.spacingSm
        anchors.top: title.bottom
        text: root.row.text
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        maximumLineCount: 2
        elide: Text.ElideRight
        lineHeightMode: Text.FixedHeight
        lineHeight: Tokens.typographyCaptionLineHeight
        color: root.secondaryColor
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyCaptionSize
        font.weight: Tokens.typographySmallWeight
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.clicked()
    }
}
