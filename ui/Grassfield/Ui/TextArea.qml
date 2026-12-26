import QtQuick
import QtQuick.Window

// A field of several lines: TextField's box (FieldFrame), text, selection and placeholder, as tall as what is typed from one line up to
// `maximumTextHeight`, then it scrolls. Return says `accepted()` and Shift+Return starts a line (a message); with `acceptsReturn` false
// Return starts a line too. Tab leaves it: it is one stop of its window, not a page of text. Input method, selection, clipboard and
// accessibility (EditableText, multi-line) are TextEdit's.
Item {
    id: root

    property alias text: input.text
    // The text item: its selection, cut(), copy(), paste(), undo().
    readonly property alias editor: input
    property string placeholderText: ""
    property string accessibleName: ""
    property real maximumTextHeight: 7 * Tokens.typographyBodyLineHeight
    property bool acceptsReturn: true
    // The window's device pixels per logical pixel (PixelGrid, ADR-0073).
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)

    signal accepted

    implicitWidth: Tokens.settingsPickerWidth
    implicitHeight: PixelGrid.snapUp(Math.min(input.implicitHeight, root.maximumTextHeight) + 2 * Tokens.spacingSm, root.pixelRatio)
    opacity: Appearance.dimsDisabled(root) ? Tokens.materialDisabledOpacity : 1

    FieldFrame {
        anchors.fill: parent
        pixelRatio: root.pixelRatio
        fieldRadius: Tokens.radiusGroup
        ringShown: input.activeFocus
    }

    Flickable {
        id: flick
        anchors.fill: parent
        anchors.margins: Tokens.spacingSm
        anchors.leftMargin: Tokens.spacingMd
        clip: true
        contentHeight: input.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height

        TextEdit {
            id: input
            objectName: "textArea"
            width: flick.width
            height: Math.max(implicitHeight, flick.height)
            // Never written to while hidden or disabled, by a key or by an assistive technology (TextField's rule).
            readOnly: !root.visible || !root.enabled
            activeFocusOnTab: true
            textFormat: TextEdit.PlainText
            wrapMode: TextEdit.Wrap
            selectByMouse: true
            // The selection survives the global menu taking the keyboard (Edit > Cut/Copy act on it).
            persistentSelection: true
            color: Appearance.colors.text
            selectionColor: Appearance.highlight
            selectedTextColor: Appearance.highlightText
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
            font.weight: Tokens.typographyMenuWeight
            Accessible.role: Accessible.EditableText
            Accessible.multiLine: true
            Accessible.name: root.accessibleName !== "" ? root.accessibleName : root.placeholderText
            Accessible.description: root.accessibleName !== "" ? root.placeholderText : ""

            onCursorRectangleChanged: {
                const r = input.cursorRectangle;
                if (r.y < flick.contentY)
                    flick.contentY = r.y;
                else if (r.y + r.height > flick.contentY + flick.height)
                    flick.contentY = r.y + r.height - flick.height;
            }
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
                    const next = input.nextItemInFocusChain(event.key === Qt.Key_Tab);
                    if (next)
                        next.forceActiveFocus(event.key === Qt.Key_Tab ? Qt.TabFocusReason : Qt.BacktabFocusReason);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    if (root.acceptsReturn && !(event.modifiers & Qt.ShiftModifier)) {
                        if (!event.isAutoRepeat)
                            root.accepted();
                    } else if (!input.readOnly) {
                        input.remove(input.selectionStart, input.selectionEnd);
                        input.insert(input.cursorPosition, "\n");
                    }
                    event.accepted = true;
                }
            }

            Text {
                visible: input.text === "" && input.preeditText === ""
                width: parent.width
                text: root.placeholderText
                textFormat: Text.PlainText
                elide: Text.ElideRight
                // TextField's placeholder colour.
                color: Appearance.windowSurface && !Appearance.increaseContrast ? Appearance.colors.fieldPlaceholder : Appearance.colors.textSecondary
                font: input.font
                Accessible.ignored: true
            }
        }
    }
}
