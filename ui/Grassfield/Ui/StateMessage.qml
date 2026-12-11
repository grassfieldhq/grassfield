pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// What a view says when it has nothing to show, is loading, failed, misses a service or is offline: one component for every
// surface (UI audit 2026-12-09, section 10.6; docs/design-system.md section 12, States). From the top: an optional symbolic
// glyph (the shared Spinner in its place while `busy`), one sentence in sentence case at body size in the secondary colour of
// its surface, an optional detail line, then an optional action button and, after a failure, Show Details, which reveals the
// tool's or the service's own text (`details`, selectable). That text is never the sentence: the host writes the sentence
// for the kind of failure and puts the raw text in the journal first.
// Centred in its parent by default (an empty list, a view that loads); `leading` sets it at the start of a column with no
// padding of its own (a note under a list, a line in a menu or a panel).
Item {
    id: root

    // The one sentence, in sentence case ("No notifications", "Searching for networks…", "This computer is offline.").
    property string text: ""
    // An optional second line: what to do, or why (callout size).
    property string detail: ""
    // A symbol of the shared set (Icon), "" for none. Hidden while busy.
    property string glyph: ""
    // Something is under way: the shared Spinner stands where the glyph would.
    property bool busy: false
    // The label of the one action ("Wi-Fi Settings…", "Try Again"), "" for none; `actionTriggered` when pressed.
    property string actionText: ""
    // The raw text behind Show Details (a tool's stderr, a KIO message): "" hides the disclosure.
    property string details: ""
    // A failure: announced as an alert to assistive technologies.
    property bool alert: false
    // At the start of a column, without padding (see above).
    property bool leading: false
    // The sentence's and the glyph's colour: the window's secondary text in an app, the material's in the shell. A surface that
    // is always dark (the Apps panel, the weather's sky) passes its own.
    property color color: Appearance.windowSecondary
    // Show Details is open.
    property bool detailsShown: false

    signal actionTriggered

    // Round the message: none for a leading one; a row that has its own height (an empty list inside a group) sets 0.
    property real padding: root.leading ? 0 : Tokens.stateMessagePadding
    readonly property real columnWidth: root.leading ? Math.max(0, root.width) : Math.max(0, Math.min(root.width - 2 * root.padding, Tokens.stateMessageMaxWidth))

    // A new message closes the details of the last one.
    onDetailsChanged: root.detailsShown = false

    implicitWidth: Math.min(Tokens.stateMessageMaxWidth, Math.max(sentence.implicitWidth, detailLine.visible ? detailLine.implicitWidth : 0)) + 2 * root.padding
    implicitHeight: column.implicitHeight + 2 * root.padding
    Accessible.role: root.alert ? Accessible.AlertMessage : (root.busy ? Accessible.ProgressBar : Accessible.StaticText)
    Accessible.name: root.detail !== "" ? root.text + " " + root.detail : root.text

    Column {
        id: column
        x: root.leading ? 0 : Math.round((root.width - width) / 2)
        y: root.leading ? 0 : Math.round(Math.max(root.padding, (root.height - height) / 2))
        width: root.columnWidth
        spacing: Tokens.stateMessageGap

        Item {
            visible: root.busy || root.glyph !== ""
            width: parent.width
            height: Tokens.stateMessageGlyphSize

            Spinner {
                x: root.leading ? 0 : Math.round((parent.width - width) / 2)
                anchors.verticalCenter: parent.verticalCenter
                visible: root.busy
                running: root.busy
                color: root.color
                Accessible.ignored: true
            }

            Icon {
                x: root.leading ? 0 : Math.round((parent.width - width) / 2)
                visible: !root.busy && root.glyph !== ""
                size: Tokens.stateMessageGlyphSize
                name: root.glyph
                color: root.color
            }
        }

        Text {
            id: sentence
            objectName: "stateSentence"
            width: parent.width
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            horizontalAlignment: root.leading ? Text.AlignLeft : Text.AlignHCenter
            text: root.text
            color: root.color
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
            Accessible.ignored: true
        }

        Text {
            id: detailLine
            objectName: "stateDetail"
            visible: root.detail !== ""
            width: parent.width
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            horizontalAlignment: sentence.horizontalAlignment
            text: root.detail
            color: root.color
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCalloutSize
            Accessible.ignored: true
        }

        Row {
            visible: action.visible || disclose.visible
            x: root.leading ? 0 : Math.round((parent.width - width) / 2)
            spacing: Tokens.stateMessageGap

            Button {
                id: action
                objectName: "stateAction"
                visible: root.actionText !== ""
                text: root.actionText
                onClicked: root.actionTriggered()
            }

            Button {
                id: disclose
                objectName: "stateDisclose"
                visible: root.details !== ""
                text: root.detailsShown ? qsTr("Hide Details") : qsTr("Show Details")
                Accessible.description: qsTr("The message the system gave, as it gave it")
                onClicked: root.detailsShown = !root.detailsShown
            }
        }

        // The raw text, selectable so it can be copied into a report; read-only, plain text, never a link.
        TextEdit {
            objectName: "stateDetails"
            visible: root.detailsShown && root.details !== ""
            width: parent.width
            readOnly: true
            selectByMouse: true
            textFormat: TextEdit.PlainText
            wrapMode: TextEdit.Wrap
            text: root.details
            color: root.color
            selectionColor: Appearance.highlight
            selectedTextColor: Appearance.highlightText
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCaptionSize
            activeFocusOnTab: true
            Accessible.role: Accessible.EditableText
            Accessible.readOnly: true
            Accessible.name: qsTr("Details")
        }
    }
}
