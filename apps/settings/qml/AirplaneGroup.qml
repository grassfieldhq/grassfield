import QtQuick
import Grassfield.Ui

// Network > Airplane Mode (audit 2, A2b-26: it was in Quick Settings only, and no search found it). One switch with Quick Settings'
// tile: the shell turns the radios off and on again and keeps the state (shell/services/Connectivity.qml, airplane.json); this row
// asks it and shows what it kept. Not there on a computer without a radio (/sys/class/rfkill).
SettingsGroup {
    id: root

    required property var backend
    required property var system

    readonly property string stateFile: String(root.backend?.grassfieldStateDir ?? "") + "/airplane.json"
    property bool on: false
    // The state asked for while the shell has not answered.
    property var asked: null

    function readState(): void {
        let state = null;
        try {
            state = JSON.parse(root.backend.readText(root.stateFile).text);
        } catch (e) {
            state = null;
        }
        root.on = state !== null && typeof state === "object" && state.on === true;
        root.asked = null;
    }

    // The kernel numbers its radios from 0 and may leave gaps (an adapter plugged in again).
    function hasRadio(): bool {
        for (let n = 0; n < 32; n++) {
            if (root.backend.readText("/sys/class/rfkill/rfkill" + n + "/type").exists)
                return true;
        }
        return false;
    }

    function ask(on: bool): void {
        if (root.asked !== null)
            return;
        if (root.system.dev) {
            root.system.act("airplane mode", [], "airplane.act");
            return;
        }
        root.asked = on;
        root.backend.askShellAirplane(on, "airplane.act");
    }

    Component.onCompleted: {
        root.visible = root.hasRadio();
        if (!root.visible)
            return;
        root.backend.watch(root.stateFile);
        root.readState();
    }

    Connections {
        target: root.backend
        ignoreUnknownSignals: true

        function onFileChanged(path: string): void {
            if (path === root.stateFile)
                root.readState();
        }

        function onFinished(tag: string, ok: bool, output: string): void {
            if (tag === "airplane.act")
                root.readState();
        }
    }

    SettingsRow {
        place: "airplane"
        title: qsTr("Airplane Mode")
        symbol: "airplane"
        subtitle: qsTr("Turns Wi-Fi, Bluetooth and mobile data off. Turning it off brings back what was on.")

        Toggle {
            accessibleName: qsTr("Airplane Mode")
            checked: root.asked ?? root.on
            onToggled: c => root.ask(c)
        }
    }
}
