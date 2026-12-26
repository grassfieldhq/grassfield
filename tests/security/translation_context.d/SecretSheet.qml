pragma Translator: "SecretSheet"
import QtQuick

// A sentence of the real SecretSheet.qml (the context of a sentence is its file's name), in a binding and in a function, as the files of
// the security process write them.
QtObject {
    readonly property string bound: qsTr("Password strength: none")

    function sentence(): string {
        return [qsTr("Password strength: none"), qsTr("Password strength: weak")][0];
    }
}
