import QtQuick
import QtQuick.Window

// A text field of several lines (docs/design-system.md section 12.8): TextField's box (FieldFrame), its colours, selection, pointer,
// placeholder and focus ring. It grows with what it holds from `minimumHeight` (a line at least) to `maximumHeight`, then
// scrolls, the text cursor always in sight. Tab goes to the next control: it is one stop of its window, not a page of text.
// Return adds a line and Ctrl+Return says `accepted()`; with `acceptsReturn` (a message) Return says it, and Shift+Return adds the line.
// What becomes of the text is the owner's, and `fieldFocused` says when the keyboard leaves. Input method, selection, clipboard and
// accessibility (EditableText, multi-line) are TextEdit's.
Item {
    id: root

    property alias text: edit.text
    property alias length: edit.length
    property bool readOnly: false
    property bool acceptsReturn: false
    property string placeholderText: ""
    property string accessibleName: ""
    property string accessibleDescription: ""
    // In small text, for a card.
    property bool small: false
    // Without the box and the ring: the field of a surface whose whole foot it is, as Search's (its caret says where the keys go).
    property bool bare: false
    // The text's size, px: the small or the body size, unless a host reads as a page.
    property int textSize: root.small ? Tokens.typographyCaptionSize : Tokens.typographyBodySize
    property real minimumHeight: Tokens.controlFieldHeight
    property real maximumHeight: Infinity
    // The window's device pixels per logical pixel (PixelGrid, ADR-0073).
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    readonly property bool fieldFocused: edit.activeFocus
    // The text itself, for its cursor and selection, cut(), copy(), paste(), undo().
    readonly property alias editor: edit
    // Between the box and the text, above and below it.
    readonly property real verticalMargin: root.small ? Tokens.spacingXs : Tokens.spacingSm

    signal accepted
    // Backspace while it is empty: the owner may take away what stands beside the text.
    signal erasedEmpty

    function focusField(reason: int): void {
        edit.forceActiveFocus(reason);
    }

    implicitWidth: Tokens.settingsPickerWidth
    implicitHeight: PixelGrid.snapUp(Math.max(root.minimumHeight, Math.min(root.maximumHeight, edit.implicitHeight + 2 * root.verticalMargin)), root.pixelRatio)
    opacity: Appearance.dimsDisabled(root) ? Tokens.materialDisabledOpacity : 1

    FieldFrame {
        anchors.fill: parent
        visible: !root.bare
        pixelRatio: root.pixelRatio
        fieldRadius: root.small ? Tokens.radiusControl : Tokens.radiusGroup
        ringShown: edit.activeFocus && !root.bare
    }

    Flickable {
        id: flick
        anchors.fill: parent
        anchors.topMargin: root.verticalMargin
        anchors.bottomMargin: root.verticalMargin
        anchors.leftMargin: root.small ? Tokens.spacingSm : Tokens.spacingMd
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
            // A bare field is a bar: one line stands in its middle.
            verticalAlignment: root.bare ? TextEdit.AlignVCenter : TextEdit.AlignTop
            textFormat: TextEdit.PlainText
            wrapMode: TextEdit.Wrap
            // Read-only while hidden or disabled too, as TextField: the accessibility text write is refused with the keys.
            readOnly: root.readOnly || !root.visible || !root.enabled
            activeFocusOnTab: root.enabled
            selectByMouse: true
            // The selection survives the global menu taking the keyboard (Edit > Cut/Copy act on it).
            persistentSelection: true
            color: Appearance.colors.text
            selectionColor: Appearance.highlight
            selectedTextColor: Appearance.highlightText
            font.family: Appearance.fontFamily
            font.pixelSize: root.textSize
            font.weight: Tokens.typographyMenuWeight
            Accessible.role: Accessible.EditableText
            Accessible.multiLine: true
            Accessible.readOnly: edit.readOnly
            Accessible.name: root.accessibleName !== "" ? root.accessibleName : root.placeholderText
            Accessible.description: root.accessibleDescription !== "" ? root.accessibleDescription : root.accessibleName !== "" ? root.placeholderText : ""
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
                if (event.key === Qt.Key_Backspace && edit.text === "" && edit.preeditText === "" && !event.isAutoRepeat && !edit.readOnly)
                    root.erasedEmpty();
                if (event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter)
                    return;
                if (root.acceptsReturn ? !(event.modifiers & Qt.ShiftModifier) : (event.modifiers & Qt.ControlModifier)) {
                    event.accepted = true;
                    if (!event.isAutoRepeat)
                        root.accepted();
                } else if (event.modifiers & Qt.ShiftModifier) {
                    // TextEdit would make it a line separator.
                    event.accepted = true;
                    if (!edit.readOnly) {
                        edit.remove(edit.selectionStart, edit.selectionEnd);
                        edit.insert(edit.cursorPosition, "\n");
                    }
                }
            }

            Text {
                visible: edit.text === "" && edit.preeditText === "" && root.placeholderText !== ""
                width: parent.width
                anchors.verticalCenter: root.bare ? parent.verticalCenter : undefined
                text: root.placeholderText
                textFormat: Text.PlainText
                elide: Text.ElideRight
                // TextField's placeholder colour.
                color: Appearance.windowSurface && !Appearance.increaseContrast ? Appearance.colors.fieldPlaceholder : Appearance.colors.textSecondary
                font: edit.font
                Accessible.ignored: true
            }

            TextCursor {}
        }
    }
}
