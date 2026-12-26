import QtQuick
import Grassfield.Ui

// General > Language & Region: "2 apps have a translation to install", with their names and Install… (docs/specs/store.md SR14b;
// audit 2, A6-17). On Arch Linux the translation of some apps (LibreOffice, Firefox) is a package of its own. The Store knows them
// (`grassfield-store --translations=<language>`, two reads of pacman) and installs them from its own sheet, which asks; asked again
// when the person comes back from it. No row while there is none, without the Store, or in a dev session.
SettingsRow {
    id: root

    required property var backend
    required property var system
    // The session's language: what the apps speak now, and what the Store installs for.
    readonly property string language: Qt.uiLanguage !== "" ? Qt.uiLanguage.replace("-", "_") : Qt.locale().name
    property var apps: []

    function ask(): void {
        if (root.system.dev || typeof root.system.queryWithin !== "function")
            return;
        root.system.queryWithin(["grassfield-store", "--translations=" + root.language], "language.translations", 60000);
    }

    // The Store's answer: {version: 1, apps: [name]}; anything else is no answer.
    function read(ok: bool, output: string): var {
        if (!ok)
            return [];
        try {
            const o = JSON.parse(output);
            return o.version === 1 && Array.isArray(o.apps) ? o.apps.filter(n => typeof n === "string" && n !== "").slice(0, 64) : [];
        } catch (e) {
            return [];
        }
    }

    objectName: "translationsRow"
    visible: root.apps.length > 0
    title: root.apps.length === 1 ? qsTr("1 app has a translation to install") : qsTr("%n apps have a translation to install", "", root.apps.length)
    subtitle: root.apps.join(", ")

    Component.onCompleted: root.ask()

    Connections {
        target: root.backend
        function onFinished(tag: string, ok: bool, output: string): void {
            if (tag === "language.translations")
                root.apps = root.read(ok, output);
        }
    }

    Connections {
        target: Qt.application
        function onStateChanged(): void {
            if (Qt.application.state === Qt.ApplicationActive)
                root.ask();
        }
    }

    Button {
        anchors.verticalCenter: parent.verticalCenter
        push: true
        text: qsTr("Install…")
        Accessible.name: qsTr("Install the translations…")
        onClicked: root.backend.launch("translations", ["grassfield-store", "--page=translations"])
    }
}
