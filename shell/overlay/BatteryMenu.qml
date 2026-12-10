import QtQuick
import Grassfield.Ui
import qs.services

// Battery status menu: the charge and the state, in the words Quick Settings, the widget and Settings use (Battery,
// BatteryLogic: one wording, one duration).
PopupMenu {
    id: root

    accessibleName: qsTr("Battery")
    currentIndex: -1

    model: Battery.present ? [
        {id: "level", text: qsTr("Battery: %1").arg(Battery.percentText), enabled: false},
        {id: "detail", text: Battery.stateText, enabled: false}
    ] : []

    onCloseRequested: Popups.close()
    onMenuStepRequested: direction => Popups.stepMenu(direction)
    onActivated: Popups.close()
}
