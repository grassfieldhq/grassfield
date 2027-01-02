import QtQuick
import Grassfield.Ui

// A long text to read in a sheet, whole and as it is (About > Licences, Privacy & Security > What Grassfield Sends and Keeps): plain,
// scrolled with the wheel, the arrows and the page keys, and it can be selected and copied. Another text starts at its top.
Rectangle {
    id: root

    property alias text: words.wanted
    required property string accessibleName

    height: Tokens.settingsPickerListHeight
    radius: Tokens.radiusGroup
    color: Appearance.colors.groupFill

    Flickable {  // focus-ok: one text, no control
        id: scroller
        anchors.fill: parent
        anchors.margins: Tokens.spacingSm
        contentWidth: width
        contentHeight: words.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}

        TextEdit {
            id: words
            // The file's text; "" while there is none.
            property string wanted: ""
            objectName: "plainText"
            width: scroller.width
            readOnly: true
            selectByMouse: true
            textFormat: TextEdit.PlainText
            wrapMode: TextEdit.Wrap
            text: words.wanted !== "" ? words.wanted : qsTr("This file is not installed on this computer.")
            onTextChanged: scroller.contentY = 0
            color: Appearance.colors.text
            selectionColor: Appearance.highlight
            selectedTextColor: Appearance.highlightText
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCaptionSize
            activeFocusOnTab: true
            Accessible.role: Accessible.EditableText
            Accessible.readOnly: true
            Accessible.name: root.accessibleName
            // The arrows and the page keys scroll the text.
            Keys.onPressed: event => {
                const step = event.key === Qt.Key_PageDown ? scroller.height : event.key === Qt.Key_PageUp ? -scroller.height
                    : event.key === Qt.Key_Down ? Tokens.typographyBodyLineHeight : event.key === Qt.Key_Up ? -Tokens.typographyBodyLineHeight : 0;
                if (step === 0)
                    return;
                scroller.contentY = Math.max(0, Math.min(scroller.contentHeight - scroller.height, scroller.contentY + step));
                event.accepted = true;
            }
        }
    }
}
