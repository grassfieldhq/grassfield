import QtQuick
import Grassfield.Ui

// The question a new extension asks before a file is renamed (a setting of Files, `warnsExtension`): asked by the views and by the
// card. Return keeps the extension.
Sheet {
    id: root

    // FilesApp.extensionChange().
    property var change: ({from: "", to: "", kept: ""})
    // Told true when the extension is kept, false when the new one is used.
    property var answer: keep => {}
    readonly property bool gone: root.change.to === ""

    function ask(change: var, answer: var, back: Item): void {
        root.change = change;
        root.answer = answer;
        root.focusBack = back;
        root.open();
    }

    title: root.gone ? qsTr("Remove the Extension “.%1”?").arg(root.change.from) : qsTr("Change the Extension from “.%1” to “.%2”?").arg(root.change.from).arg(root.change.to)
    message: qsTr("The file’s content stays the same, but it may open with another application.")
    confirmText: root.gone ? qsTr("Remove") : qsTr("Use “.%1”").arg(root.change.to)
    cancelText: qsTr("Keep “.%1”").arg(root.change.from)
    returnCancels: true
    keepsKeyboard: true
    confirmHandler: () => {
        root.answer(false);
        return "";
    }
    onCanceled: root.answer(true)
}
