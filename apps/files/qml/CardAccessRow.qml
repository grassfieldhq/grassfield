import QtQuick
import Grassfield.Ui

// One line of a card's Sharing & Permissions (InfoWindow, SharedInfoWindow): who, and what they may do. The group's name is a
// pop-up when the item can be given to another of the user's groups.
Item {
    id: root

    property string name: ""
    // The groups to choose from: a pop-up from two on.
    property var groups: []
    property string group: ""
    property bool editable: false
    // [{id, text}]: PermissionLogic::Access by number, "-1" for the items that differ.
    property var choices: []
    property int access: 0
    // What several items do not share.
    property string mixedText: ""

    signal groupPicked(string group)
    signal accessPicked(int access)

    height: privilege.implicitHeight
    // The Name column takes what the Privilege column leaves: it never runs under it, and a long name elides.
    readonly property real nameWidth: Math.max(0, root.width - privilege.width - Tokens.spacingSm)
    Accessible.role: Accessible.Row
    Accessible.name: DisplayName.text(root.name)

    // The group's own pop-up: the user's groups (the item can be given to any of them).
    ComboBox {
        id: groupChoice
        objectName: "groupChoice"
        visible: root.groups.length > 1
        // Inline, like the Privilege cell: the group's name as text with the up-down disc, at the Name
        // column's start, as wide as it needs up to the column's width.
        inline: true
        minimumWidth: 0
        width: Math.min(implicitWidth, root.nameWidth)
        anchors.verticalCenter: parent.verticalCenter
        accessibleName: qsTr("Group")
        model: !visible ? [] : (root.group === "" ? [{id: "", text: root.mixedText}] : []).concat(root.groups.map(g => ({id: g, text: g})))
        value: root.group
        onPicked: id => {
            if (id !== "")
                root.groupPicked(id);
        }
    }

    ElidedText {
        textFormat: Text.PlainText
        objectName: "nameText"
        visible: !groupChoice.visible
        width: root.nameWidth
        anchors.verticalCenter: parent.verticalCenter
        text: DisplayName.text(root.name)
        color: Appearance.colors.text
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyCaptionSize
    }

    ComboBox {
        id: privilege
        objectName: "privilege"
        // A table cell's pop-up (the Privilege column): the value as text and the up-down disc,
        // no bezel, so the Name column keeps room for a short name in every language.
        inline: true
        minimumWidth: Tokens.filesInfoPrivilegeMinWidth
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        enabled: root.editable
        accessibleName: qsTr("Privilege of %1").arg(DisplayName.text(root.name))
        model: root.choices
        value: String(root.access)
        onPicked: id => {
            if (id !== "-1")
                root.accessPicked(parseInt(id));
        }
    }
}
