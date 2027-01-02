pragma ComponentBehavior: Bound
import qs.platform
import qs.lib
import qs.services
import QtQuick
import Grassfield.Ui

// José by the Dock (ADR-0127 D-9; docs/specs/jose.md section 14, docs/design-system.md section 12.30): while her key is held the horizon of the Dock rises into hills, she stands on it, and what she
// hears is written beside her mouth. She says what she did there, or goes on in her panel. RiseWindow.qml is the surface; this draws Jose.qml and decides nothing.
FocusScope {
    id: root

    // How far the line she stands on is from the foot of the display: the top of the Dock, 0 where there is none.
    property real base: 0
    // The surface is needed: she is there, or still going.
    readonly property bool present: Jose.rises || Jose.riseGuards || root.level > 0
    // Where her words are, for the surface: what takes the pointer, and what is blurred.
    readonly property Item plate: bubble
    readonly property rect drawn: {
        const s = bubble.scale, o = bubble.transformOrigin === Item.BottomRight ? {x: bubble.width, y: bubble.height} : {x: 0, y: 0};
        const r = SproutPath.drawnRect({x: bubble.x, y: bubble.y, w: bubble.width, h: bubble.height}, o, s);
        return Qt.rect(r.x, r.y, r.w, r.h);
    }
    readonly property bool blurred: Appearance.blurShown(root.level)

    // Kept while she goes down.
    property var exchange: null
    // How long her answer stays (a property: a test waits less).
    property int stayMs: Tokens.joseRiseMs
    property bool done: false
    // (not in the turn it is built: she would be there without having come)
    property bool built: false
    readonly property bool up: root.built && (Jose.rises || Jose.riseGuards)
    readonly property bool listening: root.up && Jose.voice.phase === "listening"
    readonly property bool waiting: root.done && root.exchange?.state === "waiting"
    readonly property var buttons: root.done ? (root.exchange?.actions ?? []).filter(a => !["stop", "quiet", "copy"].includes(a.id)) : []
    readonly property real pad: Tokens.josePadding
    readonly property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    readonly property real ground: root.height - root.base

    property real level: root.up ? 1 : 0
    Behavior on level {
        NumberAnimation {
            duration: Appearance.duration(Tokens.motionPanel)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.reduceMotion ? Tokens.motionCurveStandard : Tokens.motionCurveEnter
        }
    }

    Component.onCompleted: {
        root.follow();
        Qt.callLater(() => root.built = true);
    }

    function follow(): void {
        if (!Jose.rises)
            return;
        root.done = Jose.riseDone;
        root.exchange = Jose.riseAnswered ? Jose.last : null;
        if (!root.done)
            field.forceActiveFocus();
    }

    Connections {
        target: Jose

        function onRisesChanged(): void {
            root.follow();
        }
        function onRiseDoneChanged(): void {
            root.follow();
        }
        function onRiseAnsweredChanged(): void {
            root.follow();
        }
        function onRiseGuardsChanged(): void {
            if (Jose.riseGuards)
                deaf.forceActiveFocus();
        }
        function onLastChanged(): void {
            root.follow();
        }
    }

    // Her answer, once it is whole.
    readonly property string told: !root.done ? "" : root.exchange === null ? nothing.text : root.waiting ? "" : [root.exchange.lead, root.exchange.text, root.exchange.message].filter(t => t !== "").join(" ")
    onToldChanged: {
        if (root.told === "")
            return;
        root.Accessible.announce(root.told);
        if (root.exchange !== null)
            portrait.nod();
        stay.restart();
    }

    // She goes by herself once it was read; the pointer over it holds her.
    Timer {
        id: stay
        interval: root.stayMs
        running: root.up && root.done && !root.waiting && !hover.hovered
        onTriggered: Jose.sink()
    }

    implicitWidth: Tokens.joseRiseWidth + bust.width + 2 * Tokens.spacingXl
    implicitHeight: root.base + Tokens.joseRiseLift + Tokens.joseRiseMaxHeight + Tokens.spacingXl
    Accessible.role: Accessible.Window
    Accessible.name: qsTr("José", "the name of the system's AI")
    Keys.onEscapePressed: Jose.giveUp()

    // Everywhere else, while the keyboard is hers: a press there sends her away. The compositor gives her surface the presses on the other displays too, at a place outside it
    // (compositor/src/core/DeferredFocus.hpp, PressContext): so this is as large as all of them around.
    MouseArea {
        objectName: "riseElsewhere"
        parent: root.parent
        anchors.fill: parent
        anchors.margins: -Screens.list.reduce((s, d) => s + d.width + d.height, 0)
        z: -1
        enabled: Jose.riseHolds && !(Jose.rises && Jose.riseDone)
        acceptedButtons: Qt.AllButtons
        onPressed: Jose.giveUp()
    }

    // It has the keys that nobody is to have: those of a dictation that is not wanted any more, or a Return after it.
    Item {
        id: deaf
        objectName: "riseDeaf"
        Keys.onPressed: event => event.accepted = event.key !== Qt.Key_Escape
    }

    // ---- the hills, and her on them --------------------------------------------------------------------------------------------------------------

    Item {
        id: bust
        objectName: "riseBust"
        x: root.width - Tokens.spacingXl - width
        y: root.ground - height
        width: portrait.width
        height: PixelGrid.snap(Tokens.joseRiseHeight, root.pixelRatio)
        // She comes from behind the line.
        clip: true
        opacity: Appearance.reduceMotion ? root.level : 1
        visible: root.level > 0

        JosePortrait {
            id: portrait
            y: Appearance.reduceMotion ? 0 : (1 - root.level) * parent.height
            size: Tokens.joseRiseHeight
            cloth: false
            scarf: Settings.joseScarf
            doing: root.listening ? "listening" : root.waiting ? "waiting" : ""
        }
    }

    Hills {
        id: hills
        objectName: "riseHills"
        y: root.ground - height
        width: root.width
        up: root.listening
    }

    Line {
        objectName: "riseLine"
        x: Tokens.spacingXl
        y: root.ground - height
        width: root.width - 2 * x
        opacity: root.level
        waiting: root.up && !root.done && Jose.voice.phase === "writing" || root.waiting
        away: root.waiting && root.exchange?.away === true
        accessibleName: root.waiting && root.exchange !== null ? root.exchange.message : Jose.voice.said !== "" ? Jose.voice.said : qsTr("In progress")
    }

    // ---- what she hears, and what she says ----------------------------------------------------------------------------------------------------------

    Item {
        id: bubble
        objectName: "riseBubble"
        x: PixelGrid.snap(bust.x - width - Tokens.spacingXs, root.pixelRatio)
        y: PixelGrid.snap(root.ground - Tokens.joseRiseLift - height, root.pixelRatio)
        width: Tokens.joseRiseWidth
        height: PixelGrid.snapUp(root.done ? said.height + foot.room + 2 * root.pad : hears.height + 2 * root.pad, root.pixelRatio)
        opacity: root.level
        // From her mouth.
        transformOrigin: Item.BottomRight
        scale: Appearance.reduceMotion ? 1 : Tokens.motionSproutFrom + (1 - Tokens.motionSproutFrom) * root.level
        visible: root.level > 0

        Popover {
            anchors.fill: parent
        }

        HoverHandler {
            id: hover
        }

        // (a press beside her words is not one elsewhere)
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }

        // What is heard, as the dictation tool writes it: it can be put right before Return.
        Column {
            id: hears
            x: root.pad
            y: root.pad
            width: parent.width - 2 * root.pad
            visible: !root.done
            spacing: Tokens.spacingSm

            TextArea {
                id: field
                objectName: "riseField"
                // Its text in line with what stands under it, and with her answer.
                x: -Tokens.spacingMd
                width: parent.width + 2 * Tokens.spacingMd
                bare: true
                textSize: Tokens.joseTextSize
                acceptsReturn: true
                maximumHeight: Tokens.joseFieldMaxHeight
                placeholderText: Jose.voice.phase === "writing" ? Jose.voice.said : qsTr("Speak: José is listening.")
                accessibleName: qsTr("Ask José")
                onTextChanged: {
                    if (root.done || !Jose.rises)
                        return;
                    Jose.voice.wrote(field.text.length - Jose.draft.length);
                    Jose.draft = field.text;
                }
                onAccepted: Jose.riseEnter()
            }

            // Not read by a rule: it waits for the person, who sees where it goes.
            Item {
                objectName: "riseAsks"
                width: parent.width
                height: go.height
                visible: Jose.riseHeard && !root.done

                Words {
                    anchors.verticalCenter: parent.verticalCenter
                    width: go.x - Tokens.spacingSm
                    small: true
                    quiet: true
                    text: Jose.place !== "" ? Jose.place : qsTr("Press Return to ask José")
                    elide: Text.ElideRight
                    wrapMode: Text.NoWrap
                }
                Button {
                    id: go
                    objectName: "riseGo"
                    anchors.right: parent.right
                    push: true
                    primary: true
                    text: Jose.actsFirst ? qsTr("Show Actions", "a button: what the sentence asks for is shown as a list, and nothing is done yet") : qsTr("Ask", "a button: puts the sentence to José as a question")
                    onClicked: Jose.riseEnter()
                }
            }
        }

        Connections {
            target: Jose

            function onDraftChanged(): void {
                if (!root.done && field.text !== Jose.draft)
                    field.text = Jose.draft;
            }
            // Empty for the next time.
            function onRisesChanged(): void {
                if (Jose.rises)
                    field.text = Jose.draft;
            }
        }

        Flickable {
            id: said
            x: root.pad
            y: root.pad
            width: parent.width - 2 * root.pad
            height: Math.min(contentHeight, Tokens.joseRiseMaxHeight - 2 * root.pad - foot.room)
            visible: root.done
            contentHeight: answer.visible ? answer.implicitHeight : nothing.implicitHeight
            interactive: contentHeight > height
            clip: interactive
            boundsBehavior: Flickable.StopAtBounds

            FocusInView {
                view: said
            }

            Answer {
                id: answer
                objectName: "riseAnswer"
                width: parent.width
                visible: root.exchange !== null
                exchange: root.exchange
                tellsAway: true
                onPressed: id => Jose.run(id)
            }

            Words {
                id: nothing
                objectName: "riseNothing"
                width: parent.width
                visible: root.exchange === null
                quiet: true
                text: Jose.voice.said !== "" ? Jose.voice.said : qsTr("Nothing was heard.")
            }
        }

        Row {
            id: foot
            readonly property real room: foot.visible ? foot.height + Tokens.spacingMd : 0
            x: root.pad
            y: said.y + said.height + Tokens.spacingMd
            visible: root.done && (root.buttons.length > 0 || message.text !== "")
            spacing: Tokens.spacingSm

            Repeater {
                model: root.buttons

                Button {
                    required property var modelData
                    objectName: "rise_" + modelData.id
                    push: true
                    text: modelData.text
                    onClicked: Jose.run(modelData.id)
                }
            }

            Words {
                id: message
                objectName: "riseMessage"
                anchors.verticalCenter: parent?.verticalCenter
                visible: text !== ""
                small: true
                quiet: true
                text: root.exchange?.message ?? ""
            }
        }

        ToolButton {
            objectName: "riseMore"
            anchors.right: parent.right
            anchors.rightMargin: root.pad - Tokens.spacingXs
            y: foot.visible ? foot.y + (foot.height - height) / 2 : root.pad - Tokens.spacingXs
            visible: root.done && root.exchange !== null
            iconName: "chevron-right"
            accessibleName: qsTr("Go On in José’s Panel")
            onClicked: Jose.show()
        }
    }
}
