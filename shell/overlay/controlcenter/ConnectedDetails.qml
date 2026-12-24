import QtQuick
import Grassfield.Ui

// What is known of the network or the device in use, under its list (docs/specs/controlcenter.md, CC1 and CC2): its name, one
// line of facts, and the one way to end the connection from here, a button that says so. A click on a row in use opens and closes
// it; it never disconnects by itself (usage audit of 2026-12-24, U11).
Column {
    id: root

    property string name: ""
    // One line: how it is connected, the signal, the security, the battery.
    property string facts: ""
    // A sentence over the facts and a button for it ("" for none): the network's sign-in page.
    property string notice: ""
    property string noticeAction: ""

    signal disconnectRequested
    signal noticeRequested

    spacing: Tokens.spacingXs
    leftPadding: Tokens.spacingSm
    rightPadding: Tokens.spacingSm
    topPadding: Tokens.spacingXs
    bottomPadding: Tokens.spacingXs
    Accessible.role: Accessible.Grouping
    Accessible.name: qsTr("Details of %1").arg(root.name)

    Label {
        width: root.width - root.leftPadding - root.rightPadding
        text: root.name
    }

    Caption {
        width: root.width - root.leftPadding - root.rightPadding
        visible: root.notice !== ""
        text: root.notice
        wrapMode: Text.Wrap
        elide: Text.ElideNone
        color: Appearance.colors.text
    }

    Caption {
        width: root.width - root.leftPadding - root.rightPadding
        visible: root.facts !== ""
        text: root.facts
        wrapMode: Text.Wrap
        elide: Text.ElideNone
    }

    // Two buttons in one line, in two when the words are long (French).
    Flow {
        width: root.width - root.leftPadding - root.rightPadding
        spacing: Tokens.spacingSm

        Button {
            objectName: "detailsNotice"
            visible: root.noticeAction !== ""
            push: true
            text: root.noticeAction
            onClicked: root.noticeRequested()
        }

        Button {
            objectName: "detailsDisconnect"
            push: true
            text: qsTr("Disconnect")
            Accessible.name: qsTr("Disconnect %1").arg(root.name)
            onClicked: root.disconnectRequested()
        }
    }
}
