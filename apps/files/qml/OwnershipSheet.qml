import QtQuick
import Grassfield.Ui

// Take Ownership… (docs/specs/files.md "Taking ownership", ADR-0092): whose the item is, where it really is, what changes with it, or why it can't be
// taken. The system then asks for an administrator; nothing is asked from here.
Sheet {
    id: root
    objectName: "ownershipSheet"
    required property var app
    // OwnershipChange: the item, pinned and looked at.
    property var change: null
    // The sheet is confirmed: `change` goes on by itself, and answers with its ended().
    signal begun(var change)

    readonly property string phase: root.change ? root.change.phase : ""
    readonly property bool ready: root.phase === "ready"

    // False when Files is already taking another item.
    function ask(url: url, back: Item): bool {
        root.change = root.app.takeOwnership(url);
        if (!root.change)
            return false;
        root.focusBack = back;
        root.open();
        return true;
    }

    function forget(): void {
        if (root.change)
            root.change.close();
        root.change = null;
    }

    title: qsTr("Take ownership of “%1”?").arg(root.change ? root.change.name : "")
    message: {
        if (!root.change || root.phase === "looking" && root.change.owner === "")
            return "";
        if (root.phase === "refused")
            return root.change.owner === "" ? "" : qsTr("It belongs to %1 and is in “%2”.").arg(DisplayName.text(root.change.owner)).arg(root.change.place);
        if (root.change.mine)
            return qsTr("The folder is yours. What belongs to someone else in it becomes yours and takes your group; permissions stay. The system asks for an administrator, and Undo can’t give it back.");
        return qsTr("It belongs to %1 and is in “%2”. It becomes yours and takes your group; its permissions stay. The system asks for an administrator, and Undo can’t give it back.").arg(DisplayName.text(root.change.owner)).arg(root.change.place);
    }
    // The next step is the system's question; and a longer label would be wider than the card.
    confirmText: qsTr("Continue")
    confirmEnabled: root.ready
    confirmHandler: () => {
        const change = root.change;
        change.begin();
        root.change = null;
        root.begun(change);
        return "";
    }
    onShownChanged: if (!root.shown)
        root.forget()
    Component.onDestruction: root.forget()

    Column {
        width: parent.width
        spacing: Tokens.spacingSm

        CheckBox {
            id: everything
            objectName: "ownershipEverything"
            visible: root.change !== null && root.change.folder && !root.change.mine
            text: qsTr("And everything in it")
            checked: root.change !== null && root.change.enclosed
            onToggled: {
                root.change.enclosed = everything.checked;
                everything.checked = Qt.binding(() => root.change !== null && root.change.enclosed);
            }
        }

        Row {
            visible: root.phase === "looking"
            spacing: Tokens.spacingSm

            Spinner {
                anchors.verticalCenter: parent.verticalCenter
                running: root.phase === "looking"
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: qsTr("Looking at what changes…")
                color: Appearance.windowSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyCaptionSize
            }
        }

        Text {
            objectName: "ownershipCount"
            visible: text !== ""
            width: parent.width
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyBodyLineHeight
            text: root.change ? root.change.countText : ""
            color: Appearance.colors.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
        }

        CardLock {
            objectName: "ownershipReason"
            visible: root.phase === "refused"
            width: parent.width
            reason: root.change ? root.change.reason : ""
        }

        Row {
            visible: root.ready && root.change.warning !== ""
            width: parent.width
            spacing: Tokens.spacingSm

            Icon {
                name: "exclamationmark-triangle"
                size: Tokens.menuIconSize
                color: Appearance.colors.text
            }
            Text {
                objectName: "ownershipWarning"
                width: parent.width - Tokens.menuIconSize - Tokens.spacingSm
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyBodyLineHeight
                text: root.change ? root.change.warning : ""
                color: Appearance.colors.text
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
            }
        }
    }
}
