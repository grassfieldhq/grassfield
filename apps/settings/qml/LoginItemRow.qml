import QtQuick
import Grassfield.Ui

// One login item in Settings > General > Login Items, on Settings' one row (SettingsRow): the app's icon, its name, where it
// comes from, a switch. A click selects the row (the list's − then acts on it); the selected row has the selection colours, as a
// table row. Privacy & Security's lists use it too, its saved selections without the switch (`showToggle`).
SettingsRow {
    id: root

    property bool toggleEnabled: true
    property bool showToggle: true

    signal switched(bool checked)

    useAppIcon: true
    activatable: true
    Accessible.role: Accessible.ListItem
    Accessible.selected: root.selected

    Toggle {
        id: itemSwitch
        visible: root.showToggle
        anchors.verticalCenter: parent.verticalCenter
        enabled: root.toggleEnabled
        accessibleName: root.title
        checked: root.checked
        onToggled: c => root.switched(c)

        // On the selected row the switch lies on its own colour: an edge in the row's text colour gives it its shape back (A2, 3:1).
        Rectangle {
            objectName: "selectedSwitchEdge"
            visible: root.selected
            anchors.fill: parent
            anchors.margins: -border.width
            radius: height / 2
            color: "transparent"
            border.width: PixelGrid.stroke(Tokens.controlBorderWidth, root.pixelRatio)
            border.color: Appearance.colors.selectionText
        }
    }
}
