pragma ComponentBehavior: Bound
import qs.platform
import qs.search
import qs.services
import QtQuick
import QtQuick.Window
import Grassfield.Ui

// José's panel (ADR-0123 D-1, ADR-0126; docs/specs/jose.md), under her symbol in the menu bar: her portrait and her name, who answers, what was said, the text that goes with the question, the field. It draws
// Jose.qml and decides nothing, so closing it folds it: an answer goes on without it. It grows downwards; past its tallest it scrolls, and the question that was just asked
// is at the top.
FocusScope {
    id: root

    readonly property PanelMotion panelMotion: PanelMotion {
        enter: "none"
        fades: true
    }
    readonly property real pad: Tokens.josePadding
    readonly property var last: Jose.last
    readonly property var buttons: root.last !== null ? root.last.actions : []
    // The tallest it may be on this display.
    readonly property real tallest: Math.min(Tokens.josePanelMaxHeight, (root.Window.height > 0 ? root.Window.height : Tokens.josePanelMaxHeight) - Tokens.menubarHeight - 2 * Tokens.panelPopupMargin)
    readonly property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)

    width: Tokens.josePanelWidth
    height: PixelGrid.snapUp(talk.y + talk.height + (talk.height > 0 ? Tokens.spacingMd : 0) + foot.implicitHeight + root.pad, root.pixelRatio)
    focus: true
    opacity: root.panelMotion.opacity
    Accessible.role: Accessible.Window
    Accessible.name: qsTr("José", "the name of the system's AI")

    // Esc closes the microphone or stops an answer, written or read aloud, first, then folds. While the dictation tool writes, it gives the words up, and the panel stays until the
    // tool has ended: folded, the words would go to the window behind.
    Keys.onEscapePressed: root.escaped()

    function escaped(): void {
        if (Jose.voice.phase === "listening")
            Jose.voice.stop();
        else if (Jose.voice.phase === "writing")
            Jose.voice.cancel();
        else if (Jose.waiting)
            Jose.stop();
        else if (Jose.speaking)
            Jose.quiet();
        else
            Popups.close();
    }

    Component.onCompleted: {
        field.text = Jose.draft;
        field.editor.cursorPosition = field.length;
        field.focusField(Qt.PopupFocusReason);
        Qt.callLater(root.toLast);
    }

    function counted(words: int): string {
        return words === 1 ? qsTr("1 word") : qsTr("%n words", "", words);
    }

    // Return: the field when something is typed, else the first button of the last exchange.
    function enter(): void {
        // The dictation tool ends its text with a Return: that one is not the person's.
        if (Jose.voice.holdsReturn())
            return;
        if (field.text.trim() !== "")
            Jose.submit();
        else if (root.buttons.length > 0 && !Jose.waiting)
            Jose.run(root.buttons[0].id);
    }

    function toLast(): void {
        talk.contentY = Math.max(0, Math.min(current.y, talk.contentHeight - talk.height));
    }

    function toPassages(): void {
        if (passages.visible)
            talk.contentY = Math.max(0, Math.min(passages.y, talk.contentHeight - talk.height));
    }

    // The notification banners come under the panel.
    Binding {
        target: Popups
        property: "panelFoot"
        value: Popups.anchorY + root.height
        when: Jose.open
        restoreMode: Binding.RestoreValue
    }

    Connections {
        target: Jose

        // Sent, or put there by another part of the shell.
        function onDraftChanged(): void {
            if (field.text !== Jose.draft) {
                field.text = Jose.draft;
                field.editor.cursorPosition = field.length;
            }
        }

        function onPastChanged(): void {
            Qt.callLater(root.toLast);
        }

        // What the file says about the words that are typed comes into view.
        function onChosenQuotesChanged(): void {
            Qt.callLater(root.toPassages);
        }
    }

    // What came, for an assistive technology: the wait, then the answer or the failure, once each.
    readonly property string state_: root.last !== null ? root.last.state : ""
    onState_Changed: Qt.callLater(root.say)
    function say(): void {
        if (root.last === null || !Jose.open)
            return;
        const said = [root.last.state === "waiting" ? "" : root.last.text, root.last.message].filter(t => t !== "").join(". ");
        if (said !== "")
            root.Accessible.announce(said);
    }

    // Swallows clicks on the panel itself (the Overlay closes on a click outside it).
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
    }

    Popover {
        anchors.fill: parent
    }

    // ---- who answers, a new conversation, fold --------------------------------------------------------------------------------------------

    Item {
        id: head
        x: root.pad
        y: root.pad
        width: root.width - 2 * root.pad
        height: Math.max(face.height, who.height, tools.height)

        // Her face, and her name beside it (Q-191): José, whatever model answers, which the line under the name says.
        JosePortrait {
            id: face
            objectName: "josePortrait"
            // What the line under the conversation says in words (Q-192).
            doing: Jose.voice.phase === "listening" ? "listening" : Jose.waiting ? "waiting" : ""
            anchors.verticalCenter: parent.verticalCenter

            Connections {
                target: Jose
                function onAnswered() {
                    face.nod();
                }
            }
        }

        Column {
            id: named
            x: face.width + Tokens.spacingMd
            anchors.verticalCenter: parent.verticalCenter
            width: who.visible ? title.implicitWidth : tools.x - Tokens.spacingSm - x

            Words {
                id: title
                objectName: "joseTitle"
                text: qsTr("José", "the name of the system's AI")
                size: Tokens.typographyTitleSize
                lineHeight: Tokens.typographyTitleLineHeight
                font.weight: Tokens.typographyTitleWeight
                wrapMode: Text.NoWrap
                Accessible.role: Accessible.Heading
            }

            Words {
                objectName: "joseName"
                visible: !who.visible && text !== ""
                width: parent.width
                text: Jose.able ? Jose.choices[0].name : ""
                size: Tokens.typographyCalloutSize
                lineHeight: Tokens.typographyCalloutLineHeight
                color: Appearance.colors.textSecondary
                elide: Text.ElideRight
                wrapMode: Text.NoWrap
            }
        }

        SegmentedControl {
            id: who
            objectName: "joseWho"
            x: named.x + named.width + Tokens.spacingLg
            anchors.verticalCenter: parent.verticalCenter
            // One service alone is a choice too, until it is made.
            visible: Jose.choices.length > 1 || Jose.unchosen
            enabled: !Jose.waiting
            width: Math.min(implicitWidth, tools.x - Tokens.spacingSm - x)
            model: Jose.choices.map(c => ({id: c.id, text: c.name}))
            value: Jose.to
            accessibleName: qsTr("Who answers")
            onPicked: id => Jose.choose(id)
        }

        Row {
            id: tools
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Tokens.spacingXs

            ToolButton {
                objectName: "joseNew"
                compact: true
                visible: root.last !== null
                iconName: "plus"
                accessibleName: qsTr("New Conversation")
                onClicked: {
                    Jose.clear();
                    field.focusField(Qt.OtherFocusReason);
                }
            }

            ToolButton {
                objectName: "joseFold"
                compact: true
                iconName: "chevron-down"
                iconRotation: 180
                accessibleName: qsTr("Fold into the Menu Bar")
                onClicked: Popups.close()
            }
        }
    }

    // ---- what was said --------------------------------------------------------------------------------------------------------------------

    Flickable {
        id: talk
        objectName: "joseTalk"
        x: root.pad
        y: head.y + head.height + Tokens.spacingMd
        width: root.width - 2 * root.pad
        height: PixelGrid.snap(Math.max(0, Math.min(contentHeight, root.tallest - head.y - head.height - foot.implicitHeight - 2 * Tokens.spacingMd - root.pad)), root.pixelRatio)
        contentWidth: width
        contentHeight: said.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height

        Column {
            id: said
            width: talk.width
            spacing: Tokens.spacingLg

            Repeater {
                model: Jose.past

                Exchange {
                    required property var modelData
                    width: said.width
                    exchange: modelData
                }
            }

            Exchange {
                id: current
                objectName: "joseLast"
                width: said.width
                visible: root.last !== null
                exchange: root.last
                live: true
            }

            // The passages of the file that go with the question that is typed.
            Quotes {
                id: passages
                objectName: "josePassages"
                width: said.width
                visible: Jose.chosenQuotes.length > 0
                title: Jose.chosenTitle
                quotes: Jose.chosenQuotes

                Button {
                    objectName: "joseMore"
                    visible: Jose.chosen !== null && Jose.chosen.more
                    text: qsTr("Next Passages", "a button: shows the passages of a file that come after these for the same question")
                    onClicked: Jose.turn++
                }
            }

            // Nobody to ask: why, and where to change it.
            Words {
                objectName: "joseNobody"
                width: said.width
                visible: root.last === null && !Jose.able && !Jose.unchosen
                color: Appearance.colors.textSecondary
                text: Models.looking ? qsTr("Looking for a model on this computer…")
                    : qsTr("José needs a model to answer: one of Ollama on this computer, or your account at Claude or Codex. Nothing is sent until you choose one.")
            }
        }
    }

    ScrollBar {
        x: root.width - width
        y: talk.y
        height: talk.height
        orientation: Qt.Vertical
        flickable: talk
    }

    // ---- the last question's buttons, the text that goes with the next one, the field ------------------------------------------------------------------------------------

    Column {
        id: foot
        x: root.pad
        y: root.height - root.pad - height
        width: root.width - 2 * root.pad
        spacing: Tokens.spacingMd

        // How the last question goes on or ended, and what can be done with it: always in view, however long the text is.
        Words {
            objectName: "joseMessage"
            width: parent.width
            visible: text !== ""
            text: root.last !== null ? root.last.message : ""
            color: Appearance.colors.textSecondary
            // A failure is said as an alert (the words carry it, never a colour).
            Accessible.role: root.last !== null && root.last.state === "failed" ? Accessible.AlertMessage : Accessible.StaticText
        }

        Flow {
            width: parent.width
            visible: root.buttons.length > 0
            spacing: Tokens.spacingSm

            Repeater {
                model: root.buttons.length

                Button {
                    required property int index
                    readonly property var entry: root.buttons[index] ?? null

                    objectName: "joseButton" + index
                    text: entry === null ? "" : Jose.copied && entry.id === Jose.copiedBy ? qsTr("Copied") : entry.text
                    // What Return presses while nothing is typed.
                    primary: index === 0 && !Jose.waiting && field.text.trim() === ""
                    // Where it would go may have closed since the answer.
                    enabled: Clipboard.pasteReady || entry === null || (entry.id !== "paste" && entry.id !== "pasteCommand")
                    onClicked: if (entry !== null)
                        Jose.run(entry.id)
                }
            }
        }

        Row {
            objectName: "joseGiven"
            width: parent.width
            visible: Jose.given !== null
            spacing: Tokens.spacingSm

            Icon {
                id: givenIcon
                size: Tokens.controlToolIconCompactSize
                anchors.verticalCenter: parent.verticalCenter
                name: "document"
            }

            Words {
                width: parent.width - givenIcon.width - dropGiven.width - 2 * parent.spacing
                anchors.verticalCenter: parent.verticalCenter
                text: Jose.given === null ? "" : Jose.reading ? qsTr("%1: %2", "%1: the name of a file; %2: what is done with it, for example Reading the file…").arg(Jose.given.name).arg(Jose.given.start) : qsTr("%1 (%2): %3", "the text that goes with the question; %1: where it comes from, for example Selected text; %2: how long, for example 52 words; %3: its start")
                    .arg(Jose.given.name).arg(root.counted(Jose.given.words)).arg(Jose.given.start)
                elide: Text.ElideRight
                wrapMode: Text.NoWrap
                color: Appearance.colors.textSecondary
            }

            ToolButton {
                id: dropGiven
                objectName: "joseDropGiven"
                compact: true
                anchors.verticalCenter: parent.verticalCenter
                iconName: "close-glyph"
                accessibleName: qsTr("Don’t Use This Text")
                onClicked: {
                    Jose.given = null;
                    field.focusField(Qt.OtherFocusReason);
                }
            }
        }

        Words {
            objectName: "joseGivenNote"
            width: parent.width
            visible: text !== ""
            size: Tokens.typographyCalloutSize
            lineHeight: Tokens.typographyCalloutLineHeight
            color: Appearance.colors.textSecondary
            // The person's own affairs, with nobody on this computer to read them.
            text: Jose.given === null || Models.looking ? "" : Jose.given.near === true && Jose.able ? qsTr("A password manager was in front just before: this text goes only to a model of this computer.")
                : Jose.given.near === true ? qsTr("A password manager was in front just before: this text goes only to a model of this computer, and there is none now. Take it away to ask something else.")
                : !Jose.able && Jose.given.kind === "own" ? qsTr("A memo or a message goes only to a model of this computer, and there is none now. Take it away to ask something else.")
                : Jose.chosenQuotes.length === 0 ? Jose.chosenTitle : ""
        }

        // What can be done with the whole of it, without a word to type.
        Flow {
            objectName: "joseCommands"
            width: parent.width
            visible: Jose.able && Jose.commands.length > 0 && field.text.trim() === ""
            spacing: Tokens.spacingSm

            Repeater {
                model: Jose.commands

                Button {
                    required property var modelData

                    objectName: "joseCommand_" + modelData.what
                    text: modelData.title
                    enabled: !Jose.waiting
                    onClicked: Jose.command(modelData.what, modelData.to)
                }
            }
        }

        // A selection that was there before: beside the question only when the person says so.
        Button {
            objectName: "joseOffered"
            visible: Jose.offered !== null
            text: Jose.offered === null ? "" : qsTr("Use the Selected Text (%1)", "%1: how long, for example 52 words").arg(root.counted(Jose.offered.words))
            onClicked: {
                Jose.useOffered();
                field.focusField(Qt.OtherFocusReason);
            }
        }

        Button {
            objectName: "joseLookThrough"
            visible: Jose.looksThrough
            text: qsTr("Look Through My Things")
            Accessible.description: Jose.places
            onClicked: {
                Jose.lookThrough();
                field.focusField(Qt.OtherFocusReason);
            }
        }

        TextArea {
            id: field
            objectName: "joseField"
            width: parent.width
            acceptsReturn: true
            enabled: Jose.able || Jose.unchosen || Models.looking || Jose.given !== null
            maximumHeight: Tokens.joseFieldMaxHeight
            placeholderText: root.last === null ? qsTr("Ask José, or say what to do") : qsTr("Ask something else")
            accessibleName: qsTr("Ask José")
            onTextChanged: {
                Jose.voice.wrote(field.text.length - Jose.draft.length);
                Jose.draft = field.text;
            }
            onAccepted: root.enter()
            // Backspace in the empty field takes the text away.
            onErasedEmpty: Jose.given = null
        }

        // The microphone is open, by the person's own tool: the line runs over the words that say so (Q-53).
        HorizonProgress {
            objectName: "joseVoiceLine"
            width: parent.width
            visible: Jose.voice.phase !== ""
            indeterminate: visible
            accessibleName: voiceWords.text
        }

        Words {
            id: voiceWords
            objectName: "joseVoice"
            width: parent.width
            visible: text !== ""
            text: ({listening: qsTr("Listening. Let go of the keys to stop."), writing: qsTr("Writing what was said…")})[Jose.voice.phase]
                ?? ({off: qsTr("To speak to José, turn on Dictation in Settings > Keyboard."), none: qsTr("To speak to José, install a dictation tool: Settings > Keyboard says how."), failed: qsTr("The dictation tool did not start.")})[Jose.voice.why] ?? ""
            color: Appearance.colors.textSecondary
            onTextChanged: if (voiceWords.text !== "")
                voiceWords.Accessible.announce(voiceWords.text)
        }

        Words {
            objectName: "joseNote"
            width: parent.width
            visible: text !== ""
            text: Jose.note
            color: Appearance.colors.textSecondary
        }

        Item {
            width: parent.width
            height: Math.max(where.height, go.height)

            Words {
                id: where
                objectName: "joseWhere"
                anchors.verticalCenter: parent.verticalCenter
                width: go.x - Tokens.spacingSm
                size: Tokens.typographyCalloutSize
                lineHeight: Tokens.typographyCalloutLineHeight
                color: Appearance.colors.textSecondary
                text: Jose.unchosen ? qsTr("No model of this computer answers now. Nothing goes to a service until you choose it above.") : !Jose.able ? "" : Jose.turns.length === 0 ? Jose.place
                    : qsTr("%1. %2", "%1: where the question goes; %2: what goes with it").arg(Jose.place).arg(Jose.turns.length === 1 ? qsTr("The question before and its answer go with this one") : qsTr("%n earlier questions and their answers go with this one", "", Jose.turns.length))
            }

            Row {
                id: go
                anchors.right: parent.right
                spacing: Tokens.spacingSm

                Button {
                    objectName: "joseSettings"
                    visible: !Jose.able && !Jose.unchosen && !Models.looking
                    text: qsTr("Open Settings…")
                    onClicked: {
                        Popups.close();
                        SettingsApp.openSection("jose");
                    }
                }

                Button {
                    objectName: "joseAsk"
                    visible: Jose.able
                    enabled: Jose.asks && !Jose.waiting && !Jose.reading && Jose.chosen?.how !== "none"
                    primary: enabled && !Jose.actsFirst
                    text: qsTr("Ask", "a button: puts the sentence to the model as a question")
                    onClicked: Jose.ask()
                }

                Button {
                    objectName: "joseAct"
                    visible: Jose.acts
                    enabled: !Jose.waiting
                    primary: enabled && Jose.actsFirst
                    text: qsTr("Show Actions", "a button: what the sentence asks for is shown as a list, and nothing runs yet")
                    onClicked: Jose.act()
                }
            }
        }
    }

    // ---- one question and its answer ------------------------------------------------------------------------------------------------------

    component Words: Text {
        id: words

        property int size: Tokens.typographyBodySize

        textFormat: Text.PlainText
        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
        lineHeightMode: Text.FixedHeight
        lineHeight: Tokens.typographyBodyLineHeight
        color: Appearance.colors.text
        font.family: Appearance.fontFamily
        font.pixelSize: words.size
        font.variableAxes: Appearance.axes(words.size)
        Accessible.role: Accessible.StaticText
        Accessible.name: text
    }

    component Quotes: Column {
        id: group

        property string title: ""
        property var quotes: []

        spacing: Tokens.spacingSm

        Words {
            width: parent.width
            text: group.title
            color: Appearance.colors.textSecondary
        }

        Repeater {
            model: group.quotes

            Column {
                id: quote

                required property var modelData

                width: group.width
                spacing: Tokens.spacingXs

                Words {
                    width: parent.width
                    text: quote.modelData.head
                    size: Tokens.typographyCalloutSize
                    lineHeight: Tokens.typographyCalloutLineHeight
                    font.weight: Tokens.typographyTitleWeight
                    color: Appearance.colors.textSecondary
                }

                Words {
                    width: parent.width
                    text: quote.modelData.text
                }
            }
        }
    }

    component Exchange: Column {
        id: one

        property var exchange: null
        // The last one: it can wait, and its message is with its buttons.
        property bool live: false
        readonly property bool waits: one.exchange !== null && one.exchange.state === "waiting"

        spacing: Tokens.spacingSm

        Words {
            objectName: one.live ? "joseAsked" : ""
            width: parent.width
            text: one.exchange !== null ? one.exchange.asked : ""
            size: Tokens.typographyHeadlineSize
            font.weight: Tokens.typographyTitleWeight
            Accessible.role: Accessible.Heading
        }

        Words {
            width: parent.width
            visible: text !== ""
            text: one.exchange !== null && one.exchange.given !== null ? qsTr("With %1 (%2)", "%1: the text that went with a question, for example Selected text; %2: how long, for example 52 words")
                .arg(one.exchange.given.name).arg(root.counted(one.exchange.given.words)) : ""
            color: Appearance.colors.textSecondary
            size: Tokens.typographyCalloutSize
            lineHeight: Tokens.typographyCalloutLineHeight
        }

        // The wait: the horizon line (Q-53), and the words under it say what is waited for.
        HorizonProgress {
            objectName: one.live ? "joseLine" : ""
            width: parent.width
            visible: one.waits
            indeterminate: one.waits
            accessibleName: one.exchange !== null && one.exchange.message !== "" ? one.exchange.message : qsTr("In progress")
        }

        Words {
            objectName: one.live ? "joseText" : ""
            width: parent.width
            visible: text !== ""
            text: one.exchange !== null ? one.exchange.text : ""
        }

        // The passages of a file that it cites.
        Quotes {
            objectName: one.live ? "joseCited" : ""
            width: parent.width
            visible: quotes.length > 0
            title: one.exchange?.quotesTitle ?? ""
            quotes: one.exchange?.quotes ?? []
        }

        // The last one says it with its buttons, which do not scroll away (above the field).
        Words {
            width: parent.width
            visible: text !== ""
            text: one.exchange !== null && !one.live ? one.exchange.message : ""
            color: Appearance.colors.textSecondary
        }
    }
}
