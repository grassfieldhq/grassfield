import QtQuick
import Grassfield.Ui

// A sheet that shows text to read or copy (spec SR19's Details: pacman's message and what to do; SR20's recovery of a
// lock pacman left; SR11's build script of an AUR package): a title, a message, then the text in a read-only, selectable
// box that scrolls, in the monospaced face (machine text: a program's output, commands, a script). One button, OK. A program's
// output opens at its end (`fromEnd`): that is where it says why it failed.
Sheet {
    id: root

    property string text: ""
    property bool fromEnd: false

    showCancel: false
    confirmText: qsTr("OK")

    function show(title: string, message: string, text: string, fromEnd: var): void {
        root.fromEnd = fromEnd === true;
        root.title = title;
        root.message = message;
        root.text = text;
        root.open();
    }

    Rectangle {
        width: parent.width
        visible: root.text !== ""
        height: Math.min(box.contentHeight + 2 * Tokens.spacingSm, Tokens.storeSheetListMaxRows * Tokens.storeSheetRowHeight)
        radius: Tokens.radiusControl
        color: Appearance.withAlpha(Appearance.colors.fill, Tokens.materialFillOpacity)

        Flickable {  // focus-ok: one text, no control
            id: view
            objectName: "textSheetView"
            anchors.fill: parent
            anchors.margins: Tokens.spacingSm
            contentWidth: width
            contentHeight: box.contentHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            // Until the person scrolls: the text is laid out over a few frames, and may still come.
            readonly property real end: Math.max(0, view.contentHeight - view.height)
            onEndChanged: if (!view.moving)
                view.contentY = root.fromEnd ? view.end : 0

            ScrollBar.vertical: ScrollBar {}

            TextEdit {
                id: box
                width: parent.width
                readOnly: true
                selectByMouse: true
                textFormat: TextEdit.PlainText
                text: root.text
                wrapMode: TextEdit.Wrap // whole words; a long path still breaks where it must
                color: Appearance.colors.text
                selectionColor: Appearance.highlight
                selectedTextColor: Appearance.highlightText
                font.family: Tokens.typographyMonoFamily
                font.pixelSize: Tokens.typographyCaptionSize
                Accessible.role: Accessible.EditableText
                Accessible.name: root.title
                Accessible.readOnly: true
            }
        }
    }
}
