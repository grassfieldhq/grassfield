pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import Grassfield.Ui

// What a view says when it has nothing to show, is loading, failed, misses a service or is offline: one component for every
// surface (UI audit 2026-12-09, section 10.6; docs/design-system.md section 12, States). From the top: an optional symbolic
// glyph (the shared Spinner in its place while `busy`), one sentence in sentence case at body size in the secondary colour of
// its surface, an optional detail line, then an optional action button and, after a failure, Show Details, which reveals the
// tool's or the service's own text (`details`, selectable). That text is never the sentence: the host writes the sentence
// for the kind of failure and puts the raw text in the journal first.
// Centred in its parent by default (an empty list, a view that loads); `leading` sets it at the start of a column with no
// padding of its own (a note under a list, a line in a menu or a panel).
// An empty view or a first launch may show a small Highlands scene above the sentence instead of the glyph (`scene`, owner
// decision Q-55; StateScene): decorative, so the sentence still says everything.
Item {
    id: root

    // The one sentence, in sentence case ("No notifications", "Searching for networks…", "This computer is offline.").
    property string text: ""
    // An optional second line: what to do, or why (callout size).
    property string detail: ""
    // A symbol of the shared set (Icon), "" for none. Hidden while busy.
    property string glyph: ""
    // The illustration slot (owner decision Q-55): "folder" (an empty folder), "search" (no result), "feed" (the Feed has nothing
    // new), "memo" (the first memo), "" for none. It stands where the glyph would and wins over it; hidden while busy, in a
    // leading message and in a column narrower than the picture (the glyph shows then).
    property string scene: ""
    // The height the message has, for a scene that shows only where the whole message fits with it (a memo's small window, a larger
    // text size): the words come first. -1: the scene always shows.
    property real sceneRoom: -1
    // The scene's dark form follows the appearance; a surface that stays light in both (a memo's paper) sets false.
    property bool sceneDark: Appearance.dark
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

    // The window's device pixels per logical pixel (PixelGrid, ADR-0073): the column and the scene sit on whole device pixels.
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)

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
        x: root.leading ? 0 : PixelGrid.snap((root.width - width) / 2, root.pixelRatio)
        y: root.leading ? 0 : PixelGrid.snap(Math.max(root.padding, (root.height - height) / 2), root.pixelRatio)
        width: root.columnWidth
        spacing: Tokens.stateMessageGap

        StateScene {
            id: illustration
            objectName: "stateScene"
            kind: root.scene
            dark: root.sceneDark
            pixelRatio: root.pixelRatio
            // Only in a centred message whose column has room for the whole picture (a narrow column of Files keeps the glyph).
            visible: !root.busy && illustration.known && !root.leading && root.columnWidth >= illustration.implicitWidth
                && (root.sceneRoom < 0 || illustration.implicitHeight + sentence.implicitHeight + (detailLine.visible ? detailLine.implicitHeight + column.spacing : 0)
                    + column.spacing + 2 * root.padding <= root.sceneRoom)
            x: root.leading ? 0 : PixelGrid.snap((parent.width - width) / 2, root.pixelRatio)
        }

        Item {
            visible: root.busy || (root.glyph !== "" && !illustration.visible)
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
                visible: !root.busy && root.glyph !== "" && !illustration.visible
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
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyBodyLineHeight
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
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyCalloutLineHeight
            horizontalAlignment: sentence.horizontalAlignment
            text: root.detail
            color: root.color
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCalloutSize
            Accessible.ignored: true
        }

        Row {
            // From the texts, never from the buttons' own `visible`: a child of a hidden Row reads false, so a message made hidden, or
            // whose action or details came later, would never show its buttons.
            visible: root.actionText !== "" || root.details !== ""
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
