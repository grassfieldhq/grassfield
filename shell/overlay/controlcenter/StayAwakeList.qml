pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import qs.services
import qs.overlay.controlcenter

// Expanded Stay Awake section (R-6.14.8, ADR-0079 section 3.4): how long it lasts; the one in force is checked and says when it
// ends. Picking one turns Stay Awake on for that long from now; the switch in the detail's header turns it off.
Column {
    id: root

    width: parent ? parent.width : implicitWidth
    spacing: Tokens.spacingXs

    Repeater {
        model: [
            {id: "halfHour", text: qsTr("30 Minutes")},
            {id: "hour", text: qsTr("1 Hour")},
            {id: "twoHours", text: qsTr("2 Hours")},
            {id: "always", text: qsTr("Until Turned Off")}
        ]

        delegate: ListRow {
            required property var modelData

            width: root.width
            text: modelData.text
            selected: StayAwake.choice === modelData.id
            trailing: selected && StayAwake.until > 0 ? StayAwake.stateText : ""
            onActivated: StayAwake.start(modelData.id)
        }
    }

    // What it does and what ends it, in words: the session stays open meanwhile.
    Caption {
        x: Tokens.spacingSm
        width: root.width - 2 * Tokens.spacingSm
        wrapMode: Text.WordWrap
        text: Battery.present ? qsTr("The display stays on and does not lock by itself. Locking the screen or a low battery ends it.") : qsTr("The display stays on and does not lock by itself. Locking the screen ends it.")
    }
}
