pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "Details.js" as Details

// The detail view of Search (ADR-0067 P11, ADR-0094 slice 1; docs/specs/command-palette.md section 3.7): the text a row opened,
// beside the results, where the Clipboard view's preview stands. From the top: the level's title and the line that says where the
// text comes from, the horizon line while nothing has come yet (Q-53), the text, always plain (PV-8), a sentence of Grassfield's
// own under it, and the level's buttons. It draws one level of Details.js and decides nothing: the field keeps the text focus and
// its keys come from Search (`scrollBy`, `ringed`); a pressed button says its action's id.
Item {
    id: root

    // The level shown (Details.js), null for none.
    property var level: null
    // What draws the answer, when it is José's (shell/jose/InSearch.qml): in the place of the text, which is then what is copied and said. Her portrait stands beside the title.
    property Component answer: null
    property string scarf: ""
    readonly property bool joses: root.answer !== null
    // The button the keyboard ring is on, -1 for none.
    property int ringed: -1
    // "Copied" stands on the copy button for a moment.
    property bool copied: false
    // The space the view may take: it grows with its text from `minHeight` to `maxHeight`, then the text scrolls.
    property real minHeight: 0
    property real maxHeight: Infinity
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)

    readonly property bool waiting: root.level !== null && root.level.state === "waiting"
    readonly property bool failed: root.level !== null && root.level.state === "failed"
    readonly property var actions: root.level !== null ? root.level.actions : []
    // Of its own, so that a change of the level's other fields does not read it again.
    readonly property string picture: root.level !== null ? root.level.picture : ""

    readonly property real headEnd: root.joses ? Math.max(portrait.y + portrait.height, head.y + head.height) : head.y + head.height
    readonly property var quotes: root.level !== null ? root.level.quotes : []
    // Other passages for another question: from the first one. Under an answer they come once it is written, and nothing moves.
    onQuotesChanged: if (root.level !== null && root.level.text === "")
        flick.contentY = 0

    signal actionTriggered(id: string)

    // An action of Details.keyAction that moves the text.
    function scrollBy(action: string): void {
        flick.contentY = Details.scrollTo(action, flick.contentY, flick.height, flick.contentHeight, Tokens.typographyBodyLineHeight);
    }

    implicitHeight: PixelGrid.snapUp(Math.max(root.minHeight, Math.min(root.maxHeight, flick.y + content.implicitHeight + foot.space)), root.pixelRatio)
    Accessible.role: Accessible.Pane
    Accessible.name: root.level !== null ? root.level.title : ""

    // Another level opens at its start.
    readonly property string levelId: root.level !== null ? root.level.id : ""
    onLevelIdChanged: {
        flick.contentY = 0;
        root.say();
    }

    // The field keeps the focus, so an assistive technology is told what came: the wait's words, then the text or the failure,
    // when a level opens and when its state changes (never at each piece of a text that grows).
    readonly property string levelState: root.level !== null ? root.level.state : ""
    readonly property string spoken: {
        if (root.level === null)
            return "";
        const said = root.level.state === "done" && root.level.text !== "" ? root.level.text : root.level.message !== "" ? root.level.message : root.level.quotesTitle;
        return said === "" ? root.level.title : root.level.title + ". " + said;
    }
    onLevelStateChanged: {
        root.say();
        if (root.joses && root.levelState === "done")
            portrait.nod();
    }
    onCopiedChanged: if (root.copied)
        root.Accessible.announce(qsTranslate("DetailPane", "Copied"))

    function say(): void {
        Qt.callLater(root.sayNow);
    }

    function sayNow(): void {
        if (root.visible && root.spoken !== "")
            root.Accessible.announce(root.spoken);
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
    }

    Material {
        mistClass: "overlay"
        anchors.fill: parent
        radius: Tokens.searchPanelRadius
    }

    JosePortrait {
        id: portrait
        objectName: "detailPortrait"
        x: Tokens.searchFieldInset
        y: Tokens.searchFieldInset
        visible: root.joses
        scarf: root.scarf
        doing: root.waiting ? "waiting" : ""
        pixelRatio: root.pixelRatio
    }

    Column {
        id: head
        x: Tokens.searchFieldInset + (root.joses ? portrait.width + Tokens.spacingMd : 0)
        y: root.joses ? PixelGrid.snap(portrait.y + (portrait.height - height) / 2, root.pixelRatio) : Tokens.searchFieldInset
        width: root.width - x - Tokens.searchFieldInset
        spacing: Tokens.spacingXs

        ElidedText {
            objectName: "detailTitle"
            width: parent.width
            text: root.level !== null ? root.level.title : ""
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyBodyLineHeight
            maximumLineCount: 2
            color: Appearance.colors.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyHeadlineSize
            font.weight: Tokens.typographyTitleWeight
            font.variableAxes: Appearance.axes(Tokens.typographyHeadlineSize)
            Accessible.role: Accessible.Heading
            Accessible.name: text
        }

        ElidedText {
            objectName: "detailSubtitle"
            width: parent.width
            visible: text !== ""
            text: root.level !== null ? root.level.subtitle : ""
            textFormat: Text.PlainText
            maximumLineCount: 1
            color: Appearance.colors.textSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCalloutSize
            font.variableAxes: Appearance.axes(Tokens.typographyCalloutSize)
            Accessible.role: Accessible.StaticText
            Accessible.name: text
        }
    }

    // The wait: the horizon line (Q-53), never alone: the message under it says what is waited for.
    HorizonProgress {
        id: line
        objectName: "detailLine"
        x: Tokens.searchFieldInset
        y: PixelGrid.snap(root.headEnd + Tokens.spacingSm, root.pixelRatio)
        width: root.width - 2 * Tokens.searchFieldInset
        visible: root.waiting
        indeterminate: root.waiting
        accessibleName: root.level !== null && root.level.message !== "" ? root.level.message : qsTr("In progress")
    }

    Flickable {  // focus-ok: what is said of a result, no control
        id: flick
        objectName: "detailFlick"
        x: Tokens.searchFieldInset
        y: PixelGrid.snap(root.headEnd + 2 * Tokens.spacingSm + Tokens.horizonThickness, root.pixelRatio)
        width: line.width
        height: Math.max(0, root.height - y - foot.space)
        contentWidth: width
        contentHeight: content.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height

        Column {
            id: content
            width: flick.width
            spacing: Tokens.spacingMd

            // As large as its own pixels, and never more than what the view shows at once with the message under it: the whole of it is seen.
            Image {
                objectName: "detailPicture"
                readonly property real room: Math.max(0, root.maxHeight - flick.y - foot.space - (message.visible ? message.height + content.spacing : 0))
                width: implicitHeight > 0 ? Math.min(implicitWidth / root.pixelRatio, parent.width, room * implicitWidth / implicitHeight) : 0
                height: implicitWidth > 0 ? width * implicitHeight / implicitWidth : 0
                visible: root.picture !== ""
                source: root.picture !== "" ? "data:image/png;base64," + root.picture : ""
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                cache: false
                Accessible.role: Accessible.Graphic
                Accessible.name: root.level !== null ? root.level.title : ""
            }

            Loader {
                objectName: "detailAnswer"
                width: parent.width
                active: root.joses && root.level !== null && !root.waiting
                visible: active
                sourceComponent: root.answer
            }

            Text {
                id: body
                objectName: "detailText"
                width: parent.width
                visible: text !== ""
                // (as it comes, José's too: the one form stands there once it is whole)
                text: root.level === null || root.joses && !root.waiting ? "" : root.level.text
                textFormat: Text.PlainText
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyBodyLineHeight
                color: Appearance.colors.text
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
                font.variableAxes: Appearance.axes(Tokens.typographyBodySize)
                Accessible.role: Accessible.StaticText
                Accessible.name: text
            }

            Text {
                id: message
                objectName: "detailMessage"
                width: parent.width
                visible: text !== ""
                text: root.level !== null ? root.level.message : ""
                textFormat: Text.PlainText
                wrapMode: Text.WordWrap
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyBodyLineHeight
                color: Appearance.colors.textSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
                font.variableAxes: Appearance.axes(Tokens.typographyBodySize)
                // A failure is said as an alert (the words carry it, never a colour).
                Accessible.role: root.failed ? Accessible.AlertMessage : Accessible.StaticText
                Accessible.name: text
            }

            Text {
                objectName: "detailQuotesTitle"
                width: parent.width
                visible: text !== ""
                text: root.level !== null ? root.level.quotesTitle : ""
                textFormat: Text.PlainText
                wrapMode: Text.WordWrap
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyBodyLineHeight
                color: Appearance.colors.textSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
                font.variableAxes: Appearance.axes(Tokens.typographyBodySize)
                Accessible.role: Accessible.StaticText
                Accessible.name: text
            }

            // The passages of a file: where each one is, then its words, plain as every text here.
            Repeater {
                model: root.quotes

                Column {
                    id: quote

                    required property var modelData
                    required property int index

                    objectName: "detailQuote" + index
                    width: content.width
                    spacing: Tokens.spacingXs
                    Accessible.role: Accessible.StaticText
                    Accessible.name: quote.modelData.head + ". " + quote.modelData.text

                    Text {
                        width: parent.width
                        text: quote.modelData.head
                        textFormat: Text.PlainText
                        wrapMode: Text.WordWrap
                        lineHeightMode: Text.FixedHeight
                        lineHeight: Tokens.typographyCalloutLineHeight
                        color: Appearance.colors.textSecondary
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyCalloutSize
                        font.weight: Tokens.typographyTitleWeight
                        font.variableAxes: Appearance.axes(Tokens.typographyCalloutSize)
                        Accessible.ignored: true
                    }

                    Text {
                        width: parent.width
                        text: quote.modelData.text
                        textFormat: Text.PlainText
                        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                        lineHeightMode: Text.FixedHeight
                        lineHeight: Tokens.typographyBodyLineHeight
                        color: Appearance.colors.text
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyBodySize
                        font.variableAxes: Appearance.axes(Tokens.typographyBodySize)
                        Accessible.ignored: true
                    }
                }
            }
        }
    }

    ScrollBar {
        x: root.width - width
        y: flick.y
        height: flick.height
        orientation: Qt.Vertical
        flickable: flick
    }

    // On one line at the end of the view; on two when it is too narrow for them (a small screen at a large scale).
    Flow {
        id: foot
        // The room the buttons take under the text, their margins with them.
        readonly property real space: root.actions.length > 0 ? height + Tokens.spacingMd + Tokens.searchFieldInset : Tokens.searchFieldInset

        readonly property real oneLine: {
            let w = 0;
            for (let i = 0; i < buttons.count; i++)
                w += (i > 0 ? spacing : 0) + (buttons.itemAt(i)?.implicitWidth ?? 0);
            return w;
        }

        visible: root.actions.length > 0
        width: Math.min(oneLine, root.width - 2 * Tokens.searchFieldInset)
        x: root.width - Tokens.searchFieldInset - width
        y: root.height - Tokens.searchFieldInset - height
        spacing: Tokens.spacingSm

        Repeater {
            id: buttons
            model: root.actions.length

            // The field keeps the focus: the keyboard ring is Search's (R-8.3), as on the clipboard prompt's buttons.
            Button {
                id: button

                required property int index
                readonly property var entry: root.actions[index] ?? null

                objectName: "detailAction" + index
                text: entry === null ? "" : (root.copied && entry.id === "copy" ? qsTranslate("DetailPane", "Copied") : entry.text)
                primary: index === 0 && !root.waiting // the one Return presses
                focusPolicy: Qt.NoFocus
                Accessible.focused: ring.visible
                onClicked: if (entry !== null)
                    root.actionTriggered(entry.id)

                FocusRing {
                    id: ring
                    shapeRadius: button.shapeRadius
                    visible: root.ringed === button.index
                }
            }
        }
    }
}
