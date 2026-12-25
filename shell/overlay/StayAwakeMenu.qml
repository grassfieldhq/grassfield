import QtQuick
import Grassfield.Ui
import qs.services

// Stay Awake's menu in the menu bar (R-6.14.8, ADR-0079 section 3.4): it says that it is on and until when, and turns it off.
PopupMenu {
    id: root

    accessibleName: qsTr("Stay Awake")
    currentIndex: -1

    model: [
        {id: "title", text: qsTr("Stay Awake"), header: true},
        {id: "state", text: StayAwake.stateText, enabled: false},
        {id: "separator", separator: true},
        {id: "off", text: qsTr("Turn Off")}
    ]

    onCloseRequested: Popups.close()
    onMenuStepRequested: direction => Popups.stepMenu(direction)
    onActivated: item => {
        Popups.close();
        if (item.id === "off")
            StayAwake.stop("turned off");
    }
}
