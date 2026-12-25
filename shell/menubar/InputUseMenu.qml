import QtQuick
import Grassfield.Ui
import qs.services

// The menu of the microphone and camera indicator (popup kind "inputuse"; docs/specs/menubar.md 7b): who listens and who looks, by
// the name the person knows. Stopping belongs to the program, as for a shared screen (ScreenShareMenu).
PopupMenu {
    id: root

    function rows(title: string, icon: string, names: var): var {
        return names.length === 0 ? [] : [{text: title, header: true}].concat(names.map(n => ({text: n, iconName: icon, enabled: false})));
    }

    accessibleName: qsTr("Microphone and Camera")
    currentIndex: -1
    model: root.rows(qsTr("Microphone in use"), "microphone", InputUse.microphone).concat(root.rows(qsTr("Camera in use"), "camera", InputUse.camera), [
        {
            separator: true
        },
        {
            text: qsTr("To stop, use the app that listens or films."),
            enabled: false
        }
    ])

    onCloseRequested: Popups.close()
    onMenuStepRequested: direction => Popups.stepMenu(direction)
    onActivated: Popups.close()
}
