pragma ComponentBehavior: Bound
import qs.notifications
import qs.services
import QtQuick
import Grassfield.Ui
import "Jose.js" as Logic

// What José's panel shows before anything is asked (ADR-0127 D-2; docs/design-system.md section 12.30): a greeting, what there is today in a sentence, three ideas made by rule from what is there, and her portrait from the shoulders
// up, standing on the field. With a text beside the field, the ideas are what can be done with it. Nothing here comes from what was asked before.
Item {
    id: root

    property string doing: ""
    // Where a file is brought to her.
    property JoseDrop gives: null
    property bool still: false
    // What the foot of the panel needs over the field, before her portrait: the ideas stand over it.
    property real below: 0
    readonly property real needed: head.y + head.implicitHeight + Tokens.spacingLg + list.implicitHeight + list.anchors.bottomMargin
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)

    // An idea that is a whole sentence is asked; one that has to be ended goes to the field.
    signal ask(string text)
    signal begin(string text)
    signal command(string what, string to)
    signal useOffered

    function nod(): void {
        face.nod();
    }

    readonly property var words: ({
            join: qsTr("Join my next meeting"),
            missed: qsTr("What did I miss?"),
            day: qsTr("What’s my day like?"),
            timers: qsTr("How much time is left?"),
            dark: qsTr("Switch to dark mode"),
            weather: qsTr("What’s the weather like?")
        })
    // Those that are ended in the field, and what it then holds.
    readonly property var starts: ({
            remind: [qsTr("Remind me of something…"), qsTr("remind me tomorrow at 9 to ", "typed for the person, who ends it: a space at the end")],
            timer: [qsTr("Start a timer…"), qsTr("timer 10 minutes", "typed for the person, who can change it")]
        })
    readonly property var glyphs: ({join: "calendar", missed: "message", day: "sun", timers: "clock", dark: "moon", weather: "cloud-sun", remind: "bell", timer: "clock"})

    readonly property var ideas: {
        if (Jose.given !== null)
            return (Jose.able ? Jose.commands : []).slice(0, Logic.MAX_IDEAS + 1).map(c => ({id: "command", name: "joseCommand_" + c.what, text: c.title, icon: ({translate: "globe", explain: "lightbulb", summarize: "document", improve: "pencil"})[c.what] ?? "document", what: c.what, to: c.to}));
        const out = Jose.offered !== null ? [{id: "offered", name: "joseOffered", text: qsTr("Use the Selected Text (%1)", "%1: how long, for example 52 words").arg(Jose.counted(Jose.offered.words)), icon: "document"}] : [];
        const e = Agenda.meeting ?? Agenda.next;
        const all = Logic.ideas({
            meeting: e !== null && e.link !== "" && Agenda.joinable(e),
            missed: Notifications.history.filter(n => Notifications.missed[n.key] === true).length,
            events: Agenda.rest.length > 0,
            tasks: Tasks.pressing.length > 0,
            timers: Countdowns.items.length > 0,
            dark: Settings.dark,
            evening: Day.evening
        });
        return out.concat(all.map(i => ({id: i, name: "joseIdea_" + i, text: root.words[i] ?? root.starts[i][0], icon: root.glyphs[i]}))).slice(0, Logic.MAX_IDEAS);
    }

    // What there is today, in one sentence.
    readonly property string today: {
        const e = Agenda.meeting ?? Agenda.next;
        if (Jose.given !== null)
            return Jose.able ? qsTr("Ask something about this text, or choose:") : "";
        if (e !== null)
            return Logic.fill(qsTr("%1, %2", "what comes next in the calendar; its hours"), [Agenda.titleOf(e), Agenda.hoursText(e)]);
        if (Tasks.pressing.length > 0)
            return Tasks.pressing.length === 1 ? qsTr("One task for today: %1", "%1: the task").arg(Tasks.pressing[0].text) : qsTr("%n tasks for today", "", Tasks.pressing.length);
        return Agenda.present ? qsTr("Nothing is planned today.") : "";
    }

    implicitHeight: Tokens.joseWelcomeHeight

    JosePortrait {
        id: face
        objectName: "joseWelcomePortrait"
        scarf: Settings.joseScarf
        anchors.right: parent.right
        anchors.rightMargin: Tokens.spacingXs
        anchors.bottom: parent.bottom
        size: Tokens.josePortraitWelcomeSize
        cloth: false
        doing: root.doing
        toward: root.gives?.offered ? face.towards(root.gives, root.gives.at) : Qt.point(0, 0)
        visible: root.visible
    }

    Column {
        id: head
        x: Tokens.spacingXl
        y: Tokens.spacingXl
        width: parent.width - 2 * x
        spacing: Tokens.spacingXs

        Heading {
            objectName: "joseHello"
            width: parent.width
            text: Day.evening ? qsTr("Good evening") : Day.minutes < 12 * 60 ? qsTr("Good morning") : qsTr("Good afternoon")
        }

        Words {
            objectName: "joseToday"
            width: Tokens.joseIdeasWidth
            visible: text !== ""
            quiet: true
            maximumLineCount: 2
            elide: Text.ElideRight
            text: root.today
        }
    }

    Column {
        id: list
        objectName: Jose.given !== null ? "joseCommands" : "joseIdeas"
        x: Tokens.spacingMd
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Tokens.spacingMd + root.below
        width: Tokens.joseIdeasWidth
        visible: !root.still

        Repeater {
            model: root.ideas

            Idea {
                id: idea
                required property var modelData
                objectName: idea.modelData.name
                width: list.width
                text: idea.modelData.text
                iconName: idea.modelData.icon
                onClicked: {
                    if (idea.modelData.id === "command")
                        root.command(idea.modelData.what, idea.modelData.to);
                    else if (idea.modelData.id === "offered")
                        root.useOffered();
                    else if (root.starts[idea.modelData.id] !== undefined)
                        root.begin(root.starts[idea.modelData.id][1]);
                    else
                        root.ask(idea.text);
                }
            }
        }
    }
}
