import QtQuick
import Grassfield.Ui

// Displays > Input source: asked before an external display changes its input (R-6.14.7, ADR-0079 section 3), since this
// computer's picture leaves the screen, and maybe the only one. Return cancels: the way back is on the display itself.
Sheet {
    id: root

    property string output: ""
    property string code: ""

    signal change(string output, string code)

    message: qsTr("The picture of this computer leaves this display. To see it again, choose this computer’s input with the display’s own buttons.")
    confirmText: qsTr("Change Input")
    returnCancels: true

    // `display` is the name the page shows, `input` the name of the input chosen.
    function openFor(output: string, display: string, code: string, input: string): void {
        root.output = output;
        root.code = code;
        root.title = qsTr("Change “%1” to %2?").arg(display).arg(input);
        root.open();
    }

    onAccepted: root.change(root.output, root.code)
}
