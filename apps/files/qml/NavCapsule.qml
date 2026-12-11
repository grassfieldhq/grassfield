import QtQuick
import Grassfield.Ui

// Back and forward of a Files toolbar, the browser window's and the Open and Save panels' (FilePanel.qml): the toolbar's one
// group with its divider, as Settings' and the Store's (ToolbarGroup; docs/design-system.md section 12.9).
ToolbarGroup {
    id: root

    // The BrowserTab it moves (null: both disabled).
    required property var tab

    dividers: true
    Accessible.role: Accessible.Grouping
    Accessible.name: qsTr("Navigation")

    ToolButton {
        capsule: true
        navigation: "back"
        enabled: root.tab !== null && root.tab.canBack
        accessibleName: qsTr("Back")
        onClicked: root.tab.back()
    }

    ToolButton {
        capsule: true
        navigation: "forward"
        enabled: root.tab !== null && root.tab.canForward
        accessibleName: qsTr("Forward")
        onClicked: root.tab.forward()
    }
}
