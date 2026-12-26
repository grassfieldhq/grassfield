import QtQuick

// A text field of several lines (docs/design-system.md section 12.8): TextField's box (FieldFrame), its colours, selection,
// pointer and focus ring, in small text. It grows with what it holds from minimumHeight to maximumHeight, then scrolls, the text
// cursor always in sight. Return adds a line and Tab goes to the next control, as in every field. What becomes of the text is the
// owner's: `accepted` is Ctrl+Return, and `fieldFocused` says when the keyboard leaves.
Item {
    id: root

    property alias text: edit.text
    property alias length: edit.length
    property bool readOnly: false
    property string accessibleName: ""
    property string accessibleDescription: ""
    property real minimumHeight: Tokens.controlFieldHeight
    property real maximumHeight: Infinity
    readonly property bool fieldFocused: edit.activeFocus
    // The text itself, for its cursor and selection.
    readonly property alias editor: edit

    // Ctrl+Return.
    signal accepted

    function focusField(reason: int): void {
        edit.forceActiveFocus(reason);
    }

    implicitWidth: edit.implicitWidth + 2 * Tokens.spacingSm
    implicitHeight: Math.max(root.minimumHeight, Math.min(root.maximumHeight, edit.implicitHeight + 2 * Tokens.spacingXs))
    opacity: Appearance.dimsDisabled(root) ? Tokens.materialDisabledOpacity : 1

    FieldFrame {
        anchors.fill: parent
        ringShown: edit.activeFocus
    }

    Flickable {
        id: flick
        anchors.fill: parent
        anchors.topMargin: Tokens.spacingXs
        anchors.bottomMargin: Tokens.spacingXs
        anchors.leftMargin: Tokens.spacingSm
        anchors.rightMargin: Tokens.spacingSm
        contentWidth: width
        contentHeight: edit.height
        boundsBehavior: Flickable.StopAtBounds
        // A drag selects text; the wheel scrolls.
        acceptedButtons: Qt.NoButton
        clip: true

        function show(place: rect): void {
            if (place.y < flick.contentY)
                flick.contentY = place.y;
            else if (place.y + place.height > flick.contentY + flick.height)
                flick.contentY = place.y + place.height - flick.height;
        }

        TextEdit {
            id: edit
            objectName: "textAreaEdit"
            width: flick.width
            height: Math.max(implicitHeight, flick.height)
            textFormat: TextEdit.PlainText
            wrapMode: TextEdit.Wrap
            // Read-only while hidden or disabled too, as TextField: the accessibility text write is refused with the keys.
            readOnly: root.readOnly || !root.visible || !root.enabled
            activeFocusOnTab: root.enabled
            selectByMouse: true
            persistentSelection: true
            color: Appearance.colors.text
            selectionColor: Appearance.highlight
            selectedTextColor: Appearance.highlightText
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCaptionSize
            Accessible.role: Accessible.EditableText
            Accessible.multiLine: true
            Accessible.readOnly: edit.readOnly
            Accessible.name: root.accessibleName
            Accessible.description: root.accessibleDescription
            onCursorRectangleChanged: flick.show(cursorRectangle)

            function leave(event: var, forward: bool): void {
                const next = edit.nextItemInFocusChain(forward);
                event.accepted = next !== null;
                if (next)
                    next.forceActiveFocus(forward ? Qt.TabFocusReason : Qt.BacktabFocusReason);
            }
            Keys.onTabPressed: event => edit.leave(event, !(event.modifiers & Qt.ShiftModifier))
            Keys.onBacktabPressed: event => edit.leave(event, false)
            Keys.onPressed: event => {
                if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && (event.modifiers & Qt.ControlModifier)) {
                    event.accepted = true;
                    root.accepted();
                }
            }

            TextCursor {}
        }
    }
}
