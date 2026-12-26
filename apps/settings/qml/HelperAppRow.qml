import QtQuick
import Grassfield.Ui
import "General.js" as General

// A row that leads to an app made for what Grassfield has none of its own for (General.js HELPER_APPS): it opens the app when it is there,
// its page in the Store when it is not. `missingText` says what the app does and what there is without it; `installedText` what it is for.
SettingsRow {
    id: root

    required property var backend
    required property var system
    // A key of HELPER_APPS.
    required property string app
    // The app's name, as it calls itself.
    required property string appName
    property string installedText: ""
    property string missingText: ""
    property bool installed: root.look()

    function look(): bool {
        return root.backend?.hasCommand?.(General.HELPER_APPS[root.app].program) ?? false;
    }

    subtitle: root.installed ? root.installedText : root.missingText

    Button {
        push: true
        text: root.installed ? qsTr("Open") : qsTr("See in the Store")
        Accessible.name: root.installed ? qsTr("Open %1").arg(root.appName) : qsTr("See %1 in the Store").arg(root.appName)
        onClicked: root.system.launch("open " + root.app, General.helperArgv(root.app, root.installed))
    }

    // Back from the Store.
    ActiveAgain {
        onReturned: root.installed = root.look()
    }
}
