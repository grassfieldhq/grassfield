pragma ComponentBehavior: Bound
import qs.platform
import qs.search
import qs.services
import QtQuick
import QtQuick.Templates as T
import QtQuick.Window
import Grassfield.Ui
import "Jose.js" as Logic

// José's panel (ADR-0123 D-1, ADR-0128, ADR-0127 D-2; docs/specs/jose.md section 2), under her symbol in the menu bar. Before anything is asked: a greeting, three ideas and her portrait, standing on the horizon over the field. Then the
// conversation: what was asked on the right, her answers on the left, her face at the head.
// No model, no service and no setting is in it (Q-193). It draws Jose.qml and decides nothing, so closing it folds it: an answer goes on without it. Past its tallest the conversation scrolls, and the question that is at the top.
FocusScope {
    id: root

    readonly property PanelMotion panelMotion: PanelMotion {
        enter: "none"
        fades: true
    }
    readonly property real pad: Tokens.josePadding
    readonly property var last: Jose.last
    // Nothing was said yet, and no passage of a file has to be read.
    readonly property bool home: root.last === null && Jose.chosenQuotes.length === 0
    readonly property bool listening: Jose.voice.phase === "listening"
    // Stop and Stop Reading have their own places, and Copy is a symbol.
    readonly property var buttons: (root.last?.actions ?? []).filter(a => !["stop", "quiet", "copy"].includes(a.id))
    readonly property bool copies: (root.last?.actions ?? []).some(a => a.id === "copy")
    // What Return presses while nothing is typed: a button that goes on with what was asked. Never one that takes something back, and never one that sends to somebody.
    readonly property var lead: !Jose.waiting && root.buttons.length > 0 && ["run", "send", "again", "ask", "settings", "join", "copyCommand", "give:file", "give:screen"].includes(root.buttons[0].id) ? root.buttons[0] : null
    // The tallest it may be on this display.
    readonly property real tallest: Math.min(Tokens.josePanelMaxHeight, (root.Window.height > 0 ? root.Window.height : Tokens.josePanelMaxHeight) - Tokens.menubarHeight - 2 * Tokens.panelPopupMargin)
    readonly property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    readonly property real footRoom: foot.implicitHeight > 0 ? foot.implicitHeight + Tokens.spacingMd : 0
    readonly property real footHeight: root.footRoom + line.height + bar.height
    readonly property real wanted: root.home ? Math.max(Tokens.joseWelcomeHeight, welcome.needed + root.footRoom) + line.height + bar.height
        : Math.min(root.tallest, Tokens.joseHeadHeight + said.implicitHeight + Tokens.spacingMd + root.footHeight)

    readonly property bool overflows: !root.home && Tokens.joseHeadHeight + said.implicitHeight + Tokens.spacingMd + root.footHeight > root.tallest

    // How far the conversation has come in, once the welcome is gone.
    readonly property real came: Math.max(0, 1 - 2 * welcome.stay)
    // From the welcome to a conversation it grows; a text that comes line by line is followed at once.
    property real shown: root.wanted
    Behavior on shown {
        enabled: root.moves && !Appearance.reduceMotion
        NumberAnimation {
            duration: Tokens.motionNormal
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Tokens.motionCurveEnter
        }
    }
    property bool moves: false
    onHomeChanged: {
        root.moves = Jose.open;
        settled.restart();
    }
    Timer {
        id: settled
        interval: Tokens.motionNormal
        onTriggered: root.moves = false
    }

    width: Tokens.josePanelWidth
    height: PixelGrid.snapUp(root.shown, root.pixelRatio)
    focus: true
    opacity: root.panelMotion.opacity
    Accessible.role: Accessible.Window
    Accessible.name: qsTr("José", "the name of the system's AI")

    // Esc closes the menu, the microphone or stops an answer, written or read aloud, first, then folds. While the dictation tool writes, it gives the words up, and the panel stays until the
    // tool has ended: folded, the words would go to the window behind.
    Keys.onEscapePressed: root.escaped()

    function escaped(): void {
        if (menu.active)
            root.closeMenu();
        else if (root.listening)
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
        Letter.moved();
        field.text = Jose.draft;
        root.typing();
        Qt.callLater(root.toLast);
    }

    function typing(): void {
        field.editor.cursorPosition = field.length;
        field.focusField(Qt.PopupFocusReason);
    }

    // Return: the field when something is typed, else the first button of the last exchange when it goes on with it.
    function enter(): void {
        // The dictation tool ends its text with a Return: that one is not the person's.
        if (Jose.voice.holdsReturn())
            return;
        if (field.text.trim() !== "")
            Jose.submit();
        else if (root.lead !== null)
            Jose.run(root.lead.id);
    }

    // The last exchange stays in view as it grows: from its question, or its end when it all fits. Not once the person moved the conversation, until the next question.
    property bool follows: true
    function toLast(): void {
        if (root.follows)
            talk.contentY = Math.max(0, Math.min(current.y, talk.contentHeight - talk.height));
    }

    function toPassages(): void {
        if (!passages.visible)
            return;
        root.follows = false;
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
            root.follows = true;
            Qt.callLater(root.toLast);
        }

        // What the file says about the words that are typed comes into view.
        function onChosenQuotesChanged(): void {
            Qt.callLater(root.toPassages);
        }

        function onAnswered(): void {
            face.nod();
        }
    }

    // What came, for an assistive technology: the wait, then the answer or the failure, once each.
    readonly property string state_: root.last !== null ? root.last.state + root.last.lead : ""
    onState_Changed: Qt.callLater(root.say)
    function say(): void {
        if (root.last === null || !Jose.open)
            return;
        const said = [root.last.lead, root.last.state === "waiting" ? "" : root.last.text, root.last.message].filter(t => t !== "").join(". ");
        if (said !== "")
            root.Accessible.announce(said);
    }

    // Swallows clicks on the panel itself (the Overlay closes on a click outside it).
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onPressed: root.closeMenu()
    }

    Popover {
        id: plate
        anchors.fill: parent
    }

    JoseDrop {
        id: drop
        anchors.fill: parent
        radius: plate.radius
    }

    // ---- before anything is asked ----------------------------------------------------------------------------------------------------------

    Welcome {
        id: welcome
        objectName: "joseWelcome"
        readonly property bool shown_: root.home
        width: parent.width
        height: line.y
        below: root.footRoom
        gives: drop
        still: root.listening
        doing: root.doing
        // It is gone before the conversation comes, in the time of one fade: together they were text on text (VQ-069). Back from a
        // conversation, which is cleared at once, it takes the whole fade.
        property real stay: root.home ? 1 : 0
        opacity: root.home ? stay : Math.max(0, 2 * stay - 1)
        visible: stay > 0
        enabled: root.home
        Behavior on stay {
            NumberAnimation {
                duration: Appearance.reduceMotion ? Tokens.motionReducedMax : Tokens.motionFast
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.curve
            }
        }
        onAsk: text => {
            Jose.draft = text;
            Jose.submit();
            root.typing();
        }
        onBegin: text => {
            Jose.draft = text;
            root.typing();
        }
        onCommand: (what, to) => Jose.command(what, to)
        onUseOffered: {
            Jose.useOffered();
            root.typing();
        }
    }

    // What the words say too (Q-192).
    readonly property string doing: drop.offered ? "offered" : root.listening ? "listening" : Jose.waiting ? "waiting" : ""

    // ---- her name, a new conversation, fold ------------------------------------------------------------------------------------------------

    Item {
        id: head
        width: parent.width
        height: Tokens.joseHeadHeight
        visible: !root.home
        opacity: root.came

        // Her face, and her name beside it (Q-195): José, whoever answers. Which model that is, and how to change it, are in Settings and never here (Q-193).
        JosePortrait {
            id: face
            objectName: "josePortrait"
            toward: drop.offered ? face.towards(root, drop.at) : Qt.point(0, 0)
            scarf: Settings.joseScarf
            x: root.pad
            doing: root.doing
            anchors.verticalCenter: parent.verticalCenter
        }

        Column {
            x: face.x + face.width + Tokens.spacingMd
            anchors.verticalCenter: parent.verticalCenter
            width: tools.x - Tokens.spacingSm - x

            Words {
                objectName: "joseTitle"
                text: qsTr("José", "the name of the system's AI")
                size: Tokens.typographyTitleSize
                lineHeight: Tokens.typographyTitleLineHeight
                font.weight: Tokens.typographyTitleWeight
                wrapMode: Text.NoWrap
                Accessible.role: Accessible.Heading
            }

            // What goes on, while something does.
            Words {
                id: doingWords
                objectName: "joseState"
                width: parent.width
                visible: text !== ""
                small: true
                quiet: true
                wrapMode: Text.NoWrap
                elide: Text.ElideRight
                text: root.voiceText !== "" && Jose.voice.phase !== "" ? root.voiceText : Jose.waiting ? root.last?.message ?? "" : ""
            }
        }

        Row {
            id: tools
            anchors.right: parent.right
            anchors.rightMargin: root.pad
            anchors.verticalCenter: parent.verticalCenter
            spacing: Tokens.spacingXs

            ToolButton {
                objectName: "joseNew"
                visible: root.last !== null
                iconName: "pencil"
                accessibleName: qsTr("New Conversation")
                onClicked: {
                    Jose.clear();
                    field.focusField(Qt.OtherFocusReason);
                }
            }

            ToolButton {
                objectName: "joseFold"
                iconName: "chevron-down"
                iconRotation: 180
                accessibleName: qsTr("Fold into the Menu Bar")
                onClicked: Popups.close()
            }
        }

        // Under it the conversation scrolls.
        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: PixelGrid.hairline(root.pixelRatio)
            visible: talk.contentY > 0
            color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
        }
    }

    // ---- what was said --------------------------------------------------------------------------------------------------------------------

    Flickable {
        id: talk
        objectName: "joseTalk"
        y: head.height
        width: root.width
        height: PixelGrid.snap(Math.max(0, root.height - y - root.footHeight - (root.overflows ? Tokens.spacingSm : 0)), root.pixelRatio)
        contentWidth: width
        contentHeight: said.implicitHeight + Tokens.spacingMd
        clip: true
        visible: !root.home
        opacity: root.came
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height
        onMovementStarted: root.follows = false
        // What slides under the pointer is not pressed by what was meant for something else.
        onContentYChanged: Letter.moved()
        onContentHeightChanged: {
            Letter.moved();
            Qt.callLater(root.toLast);
        }
        onHeightChanged: Qt.callLater(root.toLast)

        FocusInView {
            view: talk
        }

        Column {
            id: said
            x: root.pad + Tokens.spacingXs
            width: talk.width - 2 * x
            spacing: Tokens.spacingXl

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
            Column {
                id: passages
                objectName: "josePassages"
                width: said.width
                visible: Jose.chosenQuotes.length > 0
                spacing: Tokens.spacingMd

                Quotes {
                    width: parent.width
                    title: Jose.chosenTitle
                    quotes: Jose.chosenQuotes
                    path: Jose.given?.path ?? ""
                }

                Button {
                    objectName: "joseMore"
                    push: true
                    visible: Jose.chosen !== null && Jose.chosen.more
                    text: qsTr("Next Passages", "a button: shows the passages of a file that come after these for the same question")
                    onClicked: Jose.turn++
                }
            }
        }
    }

    ScrollBar {
        x: root.width - width
        y: talk.y
        height: talk.height
        visible: talk.visible
        orientation: Qt.Vertical
        flickable: talk
        onPressedChanged: if (pressed)
            root.follows = false
    }

    // More of it under the foot.
    Rectangle {
        y: talk.y + talk.height
        width: parent.width
        height: PixelGrid.hairline(root.pixelRatio)
        visible: root.overflows && root.footRoom > 0 && talk.contentY < talk.contentHeight - talk.height - 1
        color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
    }

    // ---- the foot: the buttons of the last answer, what goes with the next question ------------------------------------------------------------------------------------

    Column {
        id: foot
        x: root.pad + Tokens.spacingXs
        y: line.y - root.footRoom
        // Before her portrait, on the welcome.
        width: root.home ? Tokens.joseIdeasWidth : root.width - 2 * x
        spacing: Tokens.spacingSm

        // How the last question went, and what can be done with it: always in view, however long the text is.
        Words {
            objectName: "joseMessage"
            width: parent.width
            visible: text !== "" && !root.home
            text: root.last !== null && !Jose.waiting && root.last.message !== Jose.words.wrong ? root.last.message : ""
            small: true
            quiet: true
            // A failure is said as an alert (the words carry it, never a colour).
            Accessible.role: root.last !== null && root.last.state === "failed" ? Accessible.AlertMessage : Accessible.StaticText
        }

        Flow {
            width: parent.width
            visible: root.buttons.length > 0 && !root.home
            spacing: Tokens.spacingSm

            Repeater {
                model: root.buttons.length

                Outward {
                    required property int index
                    readonly property var entry: root.buttons[index] ?? null

                    objectName: "joseButton" + index
                    // A text that goes to a service.
                    outward: entry !== null && entry.id === "send"
                    byReturn: true
                    text: entry === null ? "" : Jose.copied && entry.id === Jose.copiedBy ? qsTranslate("JosePanel", "Copied") : entry.text
                    // What Return presses while nothing is typed.
                    primary: index === 0 && root.lead !== null && field.text.trim() === ""
                    // Where it would go may have closed since the answer.
                    ready: Clipboard.pasteReady || entry === null || (entry.id !== "paste" && entry.id !== "pasteCommand")
                    onClicked: if (entry !== null)
                        Jose.run(entry.id)
                }
            }
        }

        Row {
            visible: root.copies && !root.home
            spacing: Tokens.spacingXs

            ToolButton {
                objectName: "joseCopy"
                compact: true
                iconName: Jose.copied && Jose.copiedBy === "copy" ? "checkmark" : "copy"
                accessibleName: Jose.copied && Jose.copiedBy === "copy" ? qsTranslate("JosePanel", "Copied") : Jose.words.copy
                onClicked: Jose.run("copy")
            }

            ToolButton {
                objectName: "joseAloud"
                compact: true
                visible: Jose.canRead
                checked: Jose.speaking
                iconName: Jose.speaking ? "record-stop" : "speaker"
                accessibleName: Jose.speaking ? Jose.words.quiet : qsTr("Read Aloud", "a button: the answer is said by the voice of this computer")
                onClicked: Jose.speaking ? Jose.quiet() : Jose.readLast()
            }

            Words {
                objectName: "joseWrong"
                anchors.verticalCenter: parent.verticalCenter
                visible: text !== ""
                leftPadding: Tokens.spacingXs
                small: true
                quiet: true
                text: root.last !== null && root.last.message === Jose.words.wrong ? root.last.message : ""
            }
        }

        // What can be done with the whole of a text, without a word to type (on the welcome they are the ideas).
        Flow {
            objectName: "joseCommandsBelow"
            width: parent.width
            visible: !root.home && Jose.able && Jose.commands.length > 0 && field.text.trim() === ""
            spacing: Tokens.spacingSm

            Repeater {
                model: Jose.commands

                Button {
                    required property var modelData

                    objectName: "joseCommandBelow_" + modelData.what
                    push: true
                    text: modelData.title
                    enabled: !Jose.waiting
                    onClicked: Jose.command(modelData.what, modelData.to)
                }
            }
        }

        // A selection that was there before: beside the question only when the person says so.
        Button {
            objectName: "joseOfferedBelow"
            push: true
            visible: !root.home && Jose.offered !== null
            text: Jose.offered === null ? "" : qsTr("Use the Selected Text (%1)", "%1: how long, for example 52 words").arg(Jose.counted(Jose.offered.words))
            onClicked: {
                Jose.useOffered();
                field.focusField(Qt.OtherFocusReason);
            }
        }

        Rectangle {
            objectName: "joseGiven"
            width: parent.width
            height: givenRow.implicitHeight + 2 * Tokens.spacingXs
            visible: Jose.given !== null
            radius: Tokens.radiusControl
            color: Appearance.chipFill

            Row {
                id: givenRow
                x: Tokens.spacingSm
                y: Tokens.spacingXs
                width: parent.width - 2 * x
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
                    small: true
                    text: Jose.given === null ? "" : Jose.reading ? Logic.fill(qsTr("%1: %2", "%1: the name of a file; %2: what is done with it, for example Reading the file…"), [Jose.given.name, Jose.given.start]) : qsTr("%1 (%2): %3", "%1: what the text is, for example Selected text; %2: how long, for example 52 words; %3: its start")
                        .arg(Jose.given.name).arg(Jose.counted(Jose.given.words)).arg(Jose.given.start)
                    elide: Text.ElideRight
                    wrapMode: Text.NoWrap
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
        }

        Words {
            objectName: "joseGivenNote"
            width: parent.width
            visible: text !== ""
            small: true
            quiet: true
            // The person's own affairs, with nobody on this computer to read them.
            text: Jose.given === null || Models.looking ? "" : Jose.given.near === true && Jose.able ? qsTr("A password manager was in front just before: this text stays on this computer.")
                : Jose.given.near === true ? qsTr("A password manager was in front just before: this text stays on this computer, where José can’t answer for now. Take it away to ask something else.")
                : !Jose.able && Jose.given.kind === "own" ? qsTr("A memo or a message stays on this computer, where José can’t answer for now. Take it away to ask something else.")
                : Jose.chosenQuotes.length === 0 ? Jose.chosenTitle : ""
        }

        // Why holding the key did nothing.
        Words {
            id: voiceWords
            objectName: "joseVoice"
            width: parent.width
            visible: text !== ""
            small: true
            quiet: true
            text: Jose.voice.phase === "" ? root.voiceText : ""
        }

        Words {
            objectName: "joseNote"
            width: parent.width
            visible: text !== ""
            small: true
            quiet: true
            text: Jose.note
        }

        Item {
            width: parent.width
            // A sentence can be a question or something to do: Return does the likelier, the button is the other.
            readonly property bool chooses: Jose.acts && Jose.able && !Jose.waiting && !Jose.knows
            height: Math.max(place.height, chooses ? other.height : 0)
            visible: Jose.place !== "" || chooses

            // Only when what is typed leaves this computer.
            Row {
                id: place
                visible: Jose.place !== ""
                anchors.verticalCenter: parent.verticalCenter
                spacing: Tokens.spacingXs

                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    size: Tokens.controlToolIconCompactSize
                    name: "globe"
                    color: Appearance.colors.textSecondary
                }

                Words {
                    id: placeWords
                    objectName: "josePlace"
                    small: true
                    quiet: true
                    wrapMode: Text.NoWrap
                    text: Jose.place
                }
            }

            Button {
                id: other
                objectName: Jose.actsFirst ? "joseAsk" : "joseAct"
                anchors.right: parent.right
                push: true
                visible: parent.chooses
                text: Jose.actsFirst ? qsTr("Ask", "a button: puts the sentence to José as a question") : qsTr("Show Actions", "a button: what the sentence asks for is shown as a list, and nothing runs yet")
                onClicked: Jose.actsFirst ? Jose.ask() : Jose.act()
            }
        }

        // The hills have their own room under a conversation.
        Item {
            width: 1
            height: hills.level * Tokens.joseHillsHeight
            visible: !root.home && height > 0
        }
    }

    // What is said is written where the keyboard is: in her field, or in the text of a message that has it. Never on a button or in a menu, which a Space or a Return of it would press.
    onListeningChanged: {
        if (!root.listening)
            return;
        if (menu.active)
            root.closeMenu();
        else if ((root.Window.activeFocusItem as TextEdit) === null)
            field.focusField(Qt.OtherFocusReason);
    }

    // What the microphone does, by the person's own tool, or why it did nothing.
    readonly property string voiceText: Jose.voice.said
    onVoiceTextChanged: if (root.voiceText !== "")
        root.Accessible.announce(root.voiceText)

    Hills {
        id: hills
        objectName: "joseHills"
        y: line.y - height
        width: root.width
        up: root.listening
    }

    // ---- the horizon, and the field under it ------------------------------------------------------------------------------------------------

    Line {
        id: line
        y: bar.y - height
        width: root.width
        waiting: Jose.waiting || Jose.voice.phase === "writing"
        away: Jose.waiting && (root.last?.away === true || (root.last?.to ?? "") !== "")
        accessibleName: Jose.waiting && (root.last?.message ?? "") !== "" ? root.last.message : root.voiceText !== "" ? root.voiceText : qsTr("In progress")
    }

    Item {
        id: bar
        y: root.height - height
        width: root.width
        height: PixelGrid.snapUp(Math.max(Tokens.joseFieldHeight, field.implicitHeight + Tokens.spacingSm), root.pixelRatio)

        ToolButton {
            id: plus
            objectName: "josePlus"
            x: root.pad - Tokens.spacingXs
            anchors.bottom: parent.bottom
            anchors.bottomMargin: (Tokens.joseFieldHeight - height) / 2
            iconName: "plus"
            menuButton: true
            checked: menu.active
            accessibleName: qsTr("Give Something to José")
            onClicked: menu.active ? root.closeMenu() : menu.active = true
        }

        TextArea {
            id: field
            objectName: "joseField"
            x: plus.x + plus.width + Tokens.spacingXs
            width: round.x - Tokens.spacingSm - x
            anchors.bottom: parent.bottom
            anchors.bottomMargin: (Tokens.joseFieldHeight - Math.min(Tokens.joseFieldHeight, implicitHeight)) / 2
            bare: true
            textSize: Tokens.joseTextSize
            acceptsReturn: true
            maximumHeight: Tokens.joseFieldMaxHeight
            placeholderText: Jose.voice.phase !== "" ? root.voiceText : Jose.given !== null ? qsTr("Your question") : root.last === null ? qsTr("Ask, or say what to do") : qsTr("Ask something else")
            accessibleName: qsTr("Ask José")
            onTextChanged: {
                Jose.voice.wrote(field.text.length - Jose.draft.length);
                Jose.draft = field.text;
            }
            onAccepted: root.enter()
            // Backspace in the empty field takes the text away.
            onErasedEmpty: Jose.given = null
        }

        // The one disc of the panel: it sends, stops, or opens the microphone.
        T.AbstractButton {
            id: round
            objectName: "joseSend"

            readonly property string does: Jose.waiting ? "stop" : root.listening ? "hush" : field.text.trim() !== "" ? "send" : "speak"
            readonly property bool filled: round.does !== "speak"

            anchors.right: parent.right
            anchors.rightMargin: root.pad
            anchors.bottom: parent.bottom
            anchors.bottomMargin: (Tokens.joseFieldHeight - height) / 2
            implicitWidth: PixelGrid.snap(Tokens.joseSendSize, root.pixelRatio)
            implicitHeight: implicitWidth
            hoverEnabled: true
            focusPolicy: Qt.TabFocus
            enabled: round.does !== "send" || Jose.sends
            opacity: Appearance.dimsDisabled(round) ? Tokens.materialDisabledOpacity : 1
            text: ({stop: Jose.words.stop, hush: qsTr("Stop Listening"), send: qsTr("Send to José"), speak: qsTr("Speak to José")})[round.does]
            Accessible.role: Accessible.Button // button-ok: the one disc of the panel (docs/design-system.md 12.30)
            Accessible.name: round.text
            Accessible.onPressAction: if (round.enabled && round.visible)
                round.clicked()
            Keys.onPressed: event => {
                if (!ActivationKeys.activation(event.key))
                    return;
                event.accepted = true;
                if (round.enabled && round.visible && !event.isAutoRepeat)
                    round.clicked();
            }
            onClicked: {
                if (round.does === "stop")
                    Jose.stop();
                else if (round.does === "send")
                    root.enter();
                else
                    Jose.speak();
                field.focusField(Qt.OtherFocusReason);
            }

            background: Rectangle {
                radius: height / 2
                color: round.filled ? Appearance.colors.selection : "transparent"

                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
                    color: Appearance.withAlpha(Appearance.colors.hover, Tokens.materialHoverOpacity)
                    visible: round.hovered
                }
                FocusRing {
                    visible: round.visualFocus
                    shapeRadius: parent.radius
                }
            }

            contentItem: Item {
                Icon {
                    anchors.centerIn: parent
                    visible: round.does !== "stop" && round.does !== "hush"
                    size: Tokens.controlToolIconSize
                    rotation: round.does === "send" ? -90 : 0
                    name: round.does === "send" ? "arrow-right" : "microphone"
                    color: round.filled ? Appearance.colors.selectionText : Appearance.colors.text
                }
                Rectangle {
                    anchors.centerIn: parent
                    visible: round.does === "stop" || round.does === "hush"
                    width: Tokens.spacingMd
                    height: width
                    radius: Tokens.radiusSmall
                    color: Appearance.colors.selectionText
                }
            }

            Tooltip {
                x: round.width - width
                y: -height - Tokens.spacingSm
                text: round.text
                shown: round.hovered && !round.down
            }
        }
    }

    // ---- what can be given --------------------------------------------------------------------------------------------------------------------

    function closeMenu(): void {
        if (!menu.active)
            return;
        menu.active = false;
        field.focusField(Qt.OtherFocusReason);
    }

    Loader {
        id: menu
        objectName: "joseMenu"
        active: false
        x: root.pad - Tokens.spacingXs
        y: bar.y - height
        sourceComponent: PopupMenu {
            // Over the panel, which no blur softens: the opaque Mist.
            opaque: true
            bounds: root
            accessibleName: qsTr("Give Something to José")
            model: Jose.gives
            onActivated: item => {
                root.closeMenu();
                Jose.give(item.id);
            }
            onCloseRequested: root.closeMenu()
        }
        onLoaded: (item as Item).forceActiveFocus()
    }

    // ---- one question and its answer ------------------------------------------------------------------------------------------------------

    component Exchange: Column {
        id: one

        property var exchange: null
        // The last one: it can wait, and its message is with its buttons.
        property bool live: false

        spacing: Tokens.spacingMd

        // What was asked, on the right.
        Rectangle {
            anchors.right: parent.right
            width: Math.min(one.width * Tokens.joseBubbleShare, asked.implicitWidth + 2 * Tokens.spacingMd)
            height: asked.implicitHeight + 2 * Tokens.spacingSm
            radius: Tokens.radiusGroup
            color: Appearance.buttonFill

            Words {
                id: asked
                objectName: one.live ? "joseAsked" : ""
                x: Tokens.spacingMd
                y: Tokens.spacingSm
                // (its own width, not the bubble's, which follows it)
                width: Math.min(implicitWidth, one.width * Tokens.joseBubbleShare - 2 * Tokens.spacingMd)
                text: one.exchange?.asked ?? ""
                Accessible.role: Accessible.Heading
            }
        }

        Words {
            width: parent.width
            horizontalAlignment: Text.AlignRight
            visible: text !== ""
            small: true
            quiet: true
            text: (one.exchange?.given ?? null) !== null ? qsTr("With %1 (%2)", "%1: the text that went with a question, for example Selected text; %2: how long, for example 52 words").arg(one.exchange.given.name).arg(Jose.counted(one.exchange.given.words)) : ""
        }

        Answer {
            objectName: one.live ? "joseText" : ""
            width: parent.width
            exchange: one.exchange
            tellsAway: true
            onPressed: id => {
                if (one.live)
                    Jose.run(id);
            }
        }

        // The last one says it with its buttons, which do not scroll away (above the field).
        Words {
            width: parent.width
            visible: text !== ""
            small: true
            quiet: true
            text: one.exchange !== null && !one.live && one.exchange.message !== Jose.words.wrong ? one.exchange.message : ""
        }
    }
}
