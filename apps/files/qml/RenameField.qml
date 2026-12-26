import QtQuick
import Grassfield.Ui

// Inline name editor. Opens with the name selected up to its extension (folders: the whole name).
// Commits only on an explicit action (audit F15): Return, Tab, or a click elsewhere in the window (the keyboard
// moves to another item of the window while it is active). Esc cancels. The window losing its activation (another app, a
// shell menu) commits nothing: the field stays, and has the keyboard again when the window comes back. A field taken out of
// the window (its row scrolled out of the view, the folder changed) cancels: a half-typed name is never committed.
// The field is the shared one (TextField: one fill, one height, control.fieldHeight, the focus ring outside it; UI audit of
// 2026-12-12, K5: it was a field of its own with the focus colour as its edge), centred in the row the view gives it, at the
// size of the name it edits.
Item {
    id: root

    property string originalName: ""
    property int baseLength: originalName.length
    // A name that was refused (already taken, not allowed): the field opens again on it with the cursor at its end, so it is
    // corrected, not typed again ("": a rename that starts).
    property string draft: ""
    property int horizontalAlignment: TextInput.AlignLeft
    property bool done: false

    signal committed(string name)
    signal canceled

    implicitHeight: Tokens.controlFieldHeight

    function finish(commit: bool): void {
        if (root.done)
            return;
        root.done = true;
        if (commit)
            root.committed(input.text);
        else
            root.canceled();
    }

    Timer {
        id: settle
        interval: 0
        onTriggered: {
            if (input.activeFocus || root.done)
                return;
            if (!input.Window.window || !root.visible || root.parent === null)
                root.finish(false); // out of the window
            else if (input.Window.active)
                root.finish(true); // the keyboard went to another item: a click elsewhere
            // else the window was deactivated: nothing ends, the keyboard comes back with it
        }
    }

    TextField {
        id: input
        objectName: "renameInput"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        horizontalAlignment: root.horizontalAlignment
        text: root.draft !== "" ? root.draft : root.originalName
        clip: true
        focus: true
        // The name keeps the size it is drawn at in the view.
        font.pixelSize: Tokens.filesIconLabelSize
        accessibleName: qsTr("Name")

        Component.onCompleted: {
            input.forceActiveFocus();
            if (root.draft !== "")
                input.cursorPosition = input.text.length;
            else
                input.select(0, Math.min(root.baseLength, input.text.length));
        }
        // Decided a turn later: a field taken out of the window loses the keyboard while it still names the window.
        onActiveFocusChanged: if (!input.activeFocus && !root.done) settle.restart()
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                root.finish(true);
                event.accepted = true;
            } else if (event.key === Qt.Key_Escape) {
                root.finish(false);
                event.accepted = true;
            } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
                root.finish(true);
                event.accepted = true;
            }
        }
    }
    // The field's ring, outside it: the field clips a long name, and its own ring with it (four specks were left at the corners).
    FocusRing {
        objectName: "renameRing"
        anchors.fill: input
        shapeRadius: input.fieldRadius
        visible: input.activeFocus && input.Window.active
    }
}
