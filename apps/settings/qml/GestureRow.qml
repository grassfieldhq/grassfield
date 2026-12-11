import QtQuick
import Grassfield.Ui

// A row of Mouse and Trackpad, on Settings' one row (SettingsRow): the title with its explanation under it and the control. The
// row under the pointer, or holding the keyboard focus, is highlighted across the group, and asks the pane to show its gesture on
// the device card (`showing`).
SettingsRow {
    id: root

    // The gesture the device card shows for this row (MouseTrackpad.GESTURES).
    property string gesture: ""
    readonly property bool first: root.Positioner.index <= 0
    readonly property bool last: root.Positioner.isLastItem
    readonly property bool active: hover.hovered || root.activeFocus

    signal showing(string gesture, bool on)

    onActiveChanged: root.showing(root.gesture, root.active)
    Accessible.description: root.subtitle

    // The pointer over the row, its controls included (a hover handler never blocks the items above it).
    Item {
        parent: root.background
        anchors.fill: parent

        HoverHandler {
            id: hover
        }
    }

    // The highlight: the group's corners where the row meets them (a taller rectangle, clipped to the row), under the content.
    Item {
        parent: root.background
        visible: root.active
        y: root.separator
        width: parent.width
        height: parent.height - root.separator
        clip: true

        Rectangle {
            y: root.first ? 0 : -Tokens.radiusGroup
            width: parent.width
            height: parent.height + (root.first ? 0 : Tokens.radiusGroup) + (root.last ? 0 : Tokens.radiusGroup)
            radius: Tokens.radiusGroup
            color: Appearance.withAlpha(Appearance.colors.text, Tokens.settingsGestureHoverOpacity)
        }
    }
}
