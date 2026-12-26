pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import qs.agent
import qs.services

// The request before an agent's first change (ADR-0094 D-5, docs/specs/act.md section 3), popup kind "agentRequest": what will happen, in the
// words of the command, who asks, by its own word, and three answers. Don't Allow is the default, and what Esc, another popup in its place, a
// click outside and 30 s without an answer mean (Agreement.qml). Return and Space press the button that has the focus: Don't Allow, until
// the person moves it.
Dialog {
    id: root

    // Kept through the fade, when the request itself is over.
    property var asked: null
    readonly property bool listOnly: root.asked !== null && root.asked.step === null
    // False until Tokens.panelAlertArmMs after the panel showed, or after the last key pressed meanwhile, as the access alert: keys typed for
    // another window when it appears neither answer nor move the focus. Esc always refuses.
    property bool armed: false

    // Whether nothing answers yet; a key or a click then starts the time again.
    function unarmed(): bool {
        if (root.armed)
            return false;
        arm.restart();
        return true;
    }

    component Choice: Button {
        id: choice

        required property string answer
        required property Item next
        required property Item previous

        function move(event: var, to: Item): void {
            if (!root.unarmed())
                to.forceActiveFocus(Qt.TabFocusReason);
            event.accepted = true;
        }

        Keys.onTabPressed: event => choice.move(event, choice.next)
        Keys.onBacktabPressed: event => choice.move(event, choice.previous)
        onClicked: {
            if (!root.unarmed())
                Agreement.answer(choice.answer);
        }
    }

    icon: "wrench"
    title: root.asked !== null ? root.asked.title : ""
    message: root.asked === null ? "" : (root.listOnly ? qsTr("%1 asks for this list: the app and the display of each window, never its title.") : qsTr("%1 asks for this change.")).arg(Agreement.who(root.asked.channel.name)) + "\n\n" + qsTr("Allowed until it ends, it can also list your windows, move them, and change the appearance, the sound, the media, Calm and Night Light, without asking again.")

    Component.onCompleted: root.asked = Agreement.current === null ? null : {
        title: Agreement.current.title,
        step: Agreement.current.step,
        channel: {
            name: Agreement.current.channel.name
        }
    }
    onRejected: Agreement.answer("no")
    Keys.onPressed: root.unarmed()

    Timer {
        id: arm
        interval: Tokens.panelAlertArmMs
        running: true
        onTriggered: root.armed = true
    }

    // The last is the default, on top when they are stacked.
    buttons: [
        Choice {
            id: session
            answer: "session"
            text: qsTr("Allow Until It Ends")
            next: deny
            previous: once
        },
        Choice {
            id: once
            answer: "once"
            text: qsTr("Allow Once")
            next: session
            previous: deny
        },
        Choice {
            id: deny
            answer: "no"
            text: qsTr("Don't Allow")
            primary: true
            focus: true
            next: once
            previous: session
        }
    ]
}
