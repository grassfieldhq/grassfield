pragma ComponentBehavior: Bound
import QtQuick

// A group of toolbar buttons, one for every app (Files, Settings, the Store, Preview, Screenshot, Activity): the flat capsule
// of the toolbar's one grammar (RimmedCapsule, toolbar.capsule tall, aligned with the window capsule) around a row of its
// buttons, each toolbar.groupButtonWidth x toolbar.groupButton with its plate nested toolbar.buttonInset inside the group on
// every side (concentric: the group has no padding of its own), as the window capsule's buttons sit in theirs (docs/design-system.md section 12.9; the UI audit of 2026-12-09, section 8.2: Preview and
// Screenshot each had their own copy, Files, Settings and the Store their own back and forward capsules).
// Two neighbouring buttons are parted by the group's divider, except beside a selected one, whose pill parts them.
RimmedCapsule {
    id: root

    default property alias buttons: row.data
    property bool dividers: true
    // Where the dividers stand, in the row: between two shown buttons, neither of them checked.
    readonly property var dividerXs: {
        const xs = [];
        let previous = null;
        for (let i = 0; i < row.children.length; i++) {
            const item = row.children[i];
            if (!item.visible || item.width <= 0 || !("buttonSize" in item))
                continue;
            if (previous !== null && !previous.checked && !item.checked)
                xs.push(item.x);
            previous = item;
        }
        return xs;
    }

    implicitWidth: row.implicitWidth
    implicitHeight: Tokens.toolbarCapsule
    width: implicitWidth
    height: implicitHeight
    fillOpacity: Tokens.toolbarCapsuleFillOpacity

    // Every button of the group takes the group's size and nests its plate.
    function sizeButtons(): void {
        for (let i = 0; i < row.children.length; i++) {
            const button = row.children[i];
            if ("buttonSize" in button) {
                button["buttonSize"] = Tokens.toolbarGroupButton;
                button["buttonWidth"] = Tokens.toolbarGroupButtonWidth;
            }
            if ("plateInset" in button)
                button["plateInset"] = Tokens.toolbarButtonInset;
        }
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 0
        onChildrenChanged: root.sizeButtons()
        Component.onCompleted: root.sizeButtons()
    }

    Repeater {
        model: root.dividers ? root.dividerXs : []
        delegate: Rectangle {
            id: divider
            required property real modelData
            objectName: "groupDivider"
            x: row.x + divider.modelData - divider.width / 2
            anchors.verticalCenter: parent.verticalCenter
            width: root.hairline
            height: Tokens.toolbarDividerHeight
            color: Appearance.withAlpha(Appearance.colors.shadow, Tokens.toolbarDividerOpacity)
        }
    }
}
