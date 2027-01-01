import qs.services
import QtQuick
import Grassfield.Ui

// Battery status menu: the charge and the state, in the words Quick Settings, the widget and Settings use (Battery,
// BatteryLogic: one wording, one duration), the power that goes into it while it charges (Q-173), then Low Power Mode, what a low
// battery asks for, and the battery's settings, as every status menu ends.
PopupMenu {
    id: root

    accessibleName: qsTr("Battery")
    currentIndex: -1

    model: Battery.present ? [{id: "level", text: qsTr("Battery: %1").arg(Battery.percentText), enabled: false},
        ...Battery.stateLines.map((line, i) => ({id: "state" + i, text: line, enabled: false})),
        {separator: true},
        {id: "lowpower", text: qsTranslate("BatteryMenu", "Low Power Mode"), checked: Battery.lowPower},
        {separator: true},
        {id: "settings", text: qsTr("Battery Settings…")}
    ] : []

    onCloseRequested: Popups.close()
    onMenuStepRequested: direction => Popups.stepMenu(direction)
    onActivated: item => {
        Popups.close();
        if (item.id === "lowpower")
            Battery.setLowPower(!Battery.lowPower);
        else if (item.id === "settings")
            SettingsApp.openSection("battery");
    }
}
