import QtQuick
import Grassfield.Ui
import qs.services

// The computer's power button (docs/specs/shortcuts.md): what to do, Sleep first, as the Grassfield menu offers it. Nothing counts down
// and nothing happens without a choice: the button is easily pressed by mistake, and Shut Down is one click here, so it is never
// the default. Restart and Shut Down ask every application to close first (Power.endSession), as from the menu.
Dialog {
    id: root

    icon: "power"
    title: qsTr("What should the computer do?")

    onRejected: Popups.close()

    function run(action: string): void {
        Popups.close();
        if (action === "sleep")
            Power.sleepNow();
        else
            Power.run(action, {});
    }

    buttons: [
        Button {
            text: qsTr("Cancel")
            onClicked: Popups.close()
        },
        Button {
            text: qsTranslate("SystemMenu", "Shut Down")
            destructive: true
            onClicked: root.run("shutdown")
        },
        Button {
            text: qsTranslate("SystemMenu", "Restart")
            onClicked: root.run("restart")
        },
        Button {
            text: qsTranslate("SystemMenu", "Sleep")
            primary: true
            focus: true
            onClicked: root.run("sleep")
        }
    ]
}
