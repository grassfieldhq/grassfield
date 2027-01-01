import QtQuick
import Grassfield.Ui

// A button whose press reaches somebody else: a message that leaves, a call, a text for a service (ADR-0127 D-8; docs/specs/jose.md section 11). A click leaves the keyboard where it was; a Space among
// typed letters is a word's, not a press; and nothing presses it while the dictation tool listens or writes, whose words could land on it.
Button {
    id: root

    // It does reach somebody: a row of a card has one button for everything (Card.qml).
    property bool outward: true
    property bool ready: true
    // Return presses it too.
    property bool byReturn: false
    property bool armed: true

    push: true
    focusPolicy: root.outward ? Qt.TabFocus : Qt.StrongFocus
    enabled: root.ready && (!root.outward || Jose.voice.phase === "")
    onActiveFocusChanged: root.armed = true
    Keys.onSpacePressed: event => event.accepted = root.outward && (!root.armed || Jose.voice.holdsReturn())
    Keys.onReturnPressed: event => event.accepted = root.refusesReturn()
    Keys.onEnterPressed: event => event.accepted = root.refusesReturn()
    Keys.onPressed: event => {
        if (/[^\x00-\x20\x7f]/.test(event.text))
            root.armed = false;
    }

    function refusesReturn(): bool {
        return root.outward && (!root.byReturn || Jose.voice.holdsReturn());
    }
}
