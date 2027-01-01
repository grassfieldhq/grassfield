pragma ComponentBehavior: Bound
import QtQuick

// The selection of an application's window, with José's capsule beside it (ADR-0127 D-7, docs/specs/jose.md section 13). Laid over the window's content, it follows what is selected in the text that
// has the keys, else the `text` its host names where the selection is not in a text editor (a PDF, a picture): there the capsule stands at the pointer. Nothing of the selection leaves the application before a
// button is pressed: `asked` says which one, and the host hands it to the shell, which draws the answer in the same place.
// It is there only while José can answer (Appearance.joseBeside, which the shell says), and while the window has the keys. A selection that changes, a page that scrolls or a window that is
// left takes it away.
Item {
    id: root

    // A selection that is not in a text editor.
    property string text: ""
    // What can be written in is corrected, the rest is explained.
    readonly property TextEdit focused: root.Window.activeFocusItem as TextEdit
    readonly property TextEdit editor: root.focused !== null && root.focused.selectedText !== "" ? root.focused : null
    readonly property bool writes: root.editor !== null && !root.editor.readOnly && root.editor.enabled
    // (TextEdit ends its lines with signs of its own)
    readonly property string selected: String(root.editor?.selectedText ?? root.text).replace(/[\u2028\u2029]/g, "\n")
    readonly property bool wanted: Appearance.joseBeside !== "" && root.Window.active && root.visible && root.enabled && root.words.test(root.selected)
    // Two letters side by side: a number or a sign has nothing to be told of.
    readonly property var words: /[^\s0-9!-\/:-@\[-`{-~]{2}/
    // The selection is made, and it is not one she was sent away from.
    property bool settled: false
    property bool gone: false
    readonly property bool shown: root.wanted && root.settled && !root.gone
    // There is a language to translate it to: the person's, or English. Nothing for an English text on a computer in English.
    readonly property bool foreign: !Qt.locale().name.startsWith("en") || !/\b(the|and|of|is|to|you)\b/i.test(root.selected)
    // The top of the selected text: where the answer goes when there is no room under it.
    property real textTop: 0
    readonly property alias capsule: plate

    // `what`: "correct", "soften", "explain" or "translate"; `x`, `y`: the corner of the capsule in the window, `top`: the top of the selected text there.
    signal asked(string what, string text, real x, real y, real top, bool writes)

    function dismiss(): void {
        root.gone = true;
    }

    onSelectedChanged: {
        root.settled = false;
        root.gone = false;
        if (root.selected !== "")
            rest.restart();
        else
            rest.stop();
    }
    onWidthChanged: root.dismiss()
    onHeightChanged: root.dismiss()
    onWantedChanged: if (!root.wanted && root.settled)
        root.dismiss()

    Timer {
        id: rest
        interval: Tokens.joseBesideRestMs
        onTriggered: {
            root.place();
            root.settled = true;
            if (root.shown)
                plate.portrait.greet();
        }
    }

    // Under the selection, over it when there is no room, and inside the window in any case.
    function place(): void {
        const gap = Tokens.spacingSm, w = plate.width, h = plate.height;
        let from = null, to = null;
        if (root.editor !== null) {
            const at = position => root.editor.mapToItem(root, root.editor.positionToRectangle(position));
            from = at(root.editor.selectionStart);
            to = at(root.editor.selectionEnd);
        } else {
            const p = pointer.point.position;
            from = to = Qt.rect(p.x, p.y - Tokens.joseTextLineHeight / 2, 0, Tokens.joseTextLineHeight);
        }
        const middle = Math.abs(from.y - to.y) < 1 ? (from.x + to.x) / 2 : to.x;
        const under = to.y + to.height + gap, over = from.y - gap - h;
        root.textTop = Math.max(0, from.y);
        plate.x = Math.round(Math.max(gap, Math.min(root.width - w - gap, middle - w / 2)));
        plate.y = Math.round(Math.max(gap, Math.min(root.height - h - gap, under + h + gap <= root.height || over < gap ? under : over)));
    }

    HoverHandler {
        id: pointer
    }

    WheelHandler {
        enabled: root.shown
        blocking: false
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: root.dismiss()
    }

    Popover {
        objectName: "joseSelectionGround"
        anchors.fill: plate
        visible: plate.visible
        opacity: plate.opacity
        paper: true
    }

    JoseCapsule {
        id: plate
        objectName: "joseSelectionCapsule"
        width: implicitWidth
        height: implicitHeight
        visible: root.shown
        keys: false
        scarf: Appearance.joseBeside
        actions: root.writes ? [{id: "correct", text: qsTr("Correct", "a button of José: the mistakes of the selected text")}, {id: "soften", text: qsTr("Softer", "a button of José: the selected text in a warmer and more polite way")}]
            : [{id: "explain", text: qsTr("Explain", "a button of José: the selected text in plain words")}].concat(root.foreign ? [{id: "translate", text: qsTr("Translate", "a button of José: the selected text")}] : [])
        onPressed: id => {
            const at = plate.mapToItem(null, 0, 0), top = root.mapToItem(null, 0, root.textTop);
            const text = root.selected, writes = root.writes;
            root.dismiss();
            root.asked(id, text, at.x, at.y, top.y, writes);
        }
    }
}
