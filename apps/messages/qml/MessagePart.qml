import QtQuick
import Grassfield.Ui

// A file of a message: the small picture the phone sent with it, or a plate that says what it is. A click asks the phone for it whole and
// opens it in the Viewer; a file that is no picture, film or sound stays on the phone and says so.
Item {
    id: root

    // {part, file, kind, picture}
    required property var part
    property real most: Tokens.messagesPictureSide
    property bool fetching: false

    signal opened

    readonly property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    readonly property bool openable: root.part.kind !== "other"
    readonly property bool pictured: thumb.status === Image.Ready && thumb.implicitWidth > 0
    readonly property string word: root.part.kind === "image" ? qsTr("Picture") : root.part.kind === "video" ? qsTr("Video")
        : root.part.kind === "audio" ? qsTr("Sound") : qsTr("A file that stays on the phone")

    width: root.pictured ? thumb.width : plate.implicitWidth
    height: root.pictured ? thumb.height : plate.implicitHeight
    activeFocusOnTab: root.openable
    Accessible.role: root.openable ? Accessible.Button : Accessible.StaticText // button-ok: a picture or the plate of a file, not a control
    Accessible.name: root.fetching ? qsTr("%1, on its way from the phone").arg(root.word) : root.word
    Accessible.onPressAction: root.open()

    function open(): void {
        if (root.openable && !root.fetching)
            root.opened();
    }

    Keys.onPressed: event => {
        if (ActivationKeys.activation(event.key)) {
            root.open();
            event.accepted = true;
        }
    }

    KeyFocus {
        id: keyFocus
    }

    Image {
        id: thumb
        objectName: "thumbnail"
        // Twice its shown size at most: a phone's thumbnail is small, and a large one is not decoded whole.
        sourceSize: Qt.size(2 * root.most, 2 * root.most)
        readonly property real fit: implicitWidth > 0 ? Math.min(1, root.most / Math.max(implicitWidth, implicitHeight)) : 0
        width: Math.round(implicitWidth * fit)
        height: Math.round(implicitHeight * fit)
        visible: root.pictured
        source: root.part.picture
        fillMode: Image.PreserveAspectFit
        opacity: root.fetching ? Tokens.materialDisabledOpacity : 1
    }

    Rectangle {
        id: plate
        objectName: "filePlate"
        visible: !root.pictured
        implicitWidth: line.implicitWidth + 2 * Tokens.spacingMd
        implicitHeight: line.implicitHeight + 2 * Tokens.spacingSm
        radius: Tokens.radiusGroup
        color: Appearance.colors.groupFill
        border.width: Appearance.increaseContrast ? PixelGrid.stroke(Tokens.controlBorderWidth, root.pixelRatio) : 0
        border.color: Appearance.withAlpha(Appearance.colors.materialBorder, Tokens.materialBorderOpacity)

        Row {
            id: line
            anchors.centerIn: parent
            spacing: Tokens.spacingSm

            Icon {
                anchors.verticalCenter: parent.verticalCenter
                visible: !root.fetching
                name: root.part.kind === "image" ? "wallpaper" : root.part.kind === "video" ? "film" : root.part.kind === "audio" ? "speaker" : "document"
                size: Tokens.menuIconSize
                color: Appearance.windowSecondary
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                leftPadding: root.fetching ? Tokens.menuIconSize + Tokens.spacingSm : 0
                text: root.word
                textFormat: Text.PlainText
                color: Appearance.colors.text
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
                font.weight: Tokens.typographyMenuWeight
            }
        }
    }

    Spinner {
        visible: root.fetching
        x: root.pictured ? (parent.width - width) / 2 : Tokens.spacingMd
        anchors.verticalCenter: parent.verticalCenter
        width: Tokens.menuIconSize
        height: width
    }

    FocusRing {
        shapeRadius: root.pictured ? 0 : Tokens.radiusGroup
        visible: keyFocus.active
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.openable && !root.fetching
        cursorShape: root.openable ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.open()
    }
}
