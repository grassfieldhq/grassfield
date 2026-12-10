import QtQuick
import QtQuick.Effects
import "LockFace.js" as Face

// The account's picture on the lock face, else its initials on a disc (cahier des charges § 6.8; docs/design-system.md section
// 12.16), shared by the lock screen (shell/security/lock/LockView.qml) and the login screen (packaging/greetd/ui), ADR-0071's
// amendment of the shared lock face. lock.avatarSize, a circle; the initials (LockFace.initials) at lock.initialsSize.
// Display only and palette-free: the host gives the name, the picture's URL ("" for the initials: the login screen's account has
// no picture it may read) and the two colours (the lock face is the dark palette whatever the appearance, ADR-0041 S4,
// tests/security/lock_palette.py).
Item {
    id: root

    property string name: ""
    // The account's login name: the initials and the accessible name come from it when `name` is empty (an account without a
    // full name, UI audit 2026-12-09, 5.9).
    property string loginName: ""
    readonly property string shownName: Face.accountName(root.name, root.loginName)
    // file:// URL of a picture already decoded by the host, or "" for the initials. The Image's options are the lock's preload's
    // (Lock.qml's avatarPreload: no sourceSize, PreserveAspectCrop, asynchronous, cached), so the pixmap cache gives it at once.
    property string source: ""
    property color textColor: Tokens.colorDark.text
    property color fillColor: Tokens.colorDark.fill

    width: Tokens.lockAvatarSize
    height: Tokens.lockAvatarSize
    Accessible.role: Accessible.Graphic
    Accessible.name: qsTr("Picture of %1").arg(root.shownName)

    Rectangle {
        id: disc
        anchors.fill: parent
        radius: width / 2
        color: root.fillColor
        visible: picture.status !== Image.Ready

        Text {
            textFormat: Text.PlainText
            anchors.centerIn: parent
            text: Face.initials(root.shownName)
            color: root.textColor
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.lockInitialsSize
            font.weight: Tokens.lockNameWeight
        }
    }

    Image {
        id: picture
        anchors.fill: parent
        visible: false
        // Decoded already (the lock's avatarPreload, same options: the pixmap cache key must match): no sourceSize, the
        // picture is the shell's own copy of at most 256 x 256 pixels (services/image-copy.py).
        source: root.source
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
    }

    Rectangle {
        id: circleMask
        anchors.fill: parent
        radius: width / 2
        visible: false
        layer.enabled: true
    }

    MultiEffect {
        anchors.fill: parent
        source: picture
        visible: picture.status === Image.Ready
        maskEnabled: true
        maskSource: circleMask
        autoPaddingEnabled: false
    }
}
