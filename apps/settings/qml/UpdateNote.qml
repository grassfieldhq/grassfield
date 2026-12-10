import QtQuick
import Grassfield.Ui

// A row of Updates' status group that says, in plain words, what only Omarchy's terminal can do for this update, with the
// button that opens it (owner decision Q-40; docs/specs/updates.md U43): the terminal is the exception the person chooses,
// never a step Update Now takes by itself. The shared state form (StateMessage, leading), at a row's inset: a symbol, one
// sentence, the line that says why, the one action, and Show Details for the programs' own text when there is some.
Item {
    id: root

    property alias text: message.text
    property alias detail: message.detail
    property alias actionText: message.actionText
    property alias glyph: message.glyph
    // What Show Details reveals ("" hides it), read by the host when the note appears.
    property alias details: message.details

    signal actionTriggered

    width: parent ? parent.width : implicitWidth
    implicitWidth: Tokens.settingsContentMaxWidth
    implicitHeight: message.implicitHeight + 2 * Tokens.spacingMd
    Accessible.role: Accessible.Grouping
    Accessible.name: message.text

    StateMessage {
        id: message
        objectName: "updateNote"
        x: Tokens.settingsRowInset
        y: Tokens.spacingMd
        width: Math.max(0, root.width - 2 * Tokens.settingsRowInset)
        leading: true
        alert: true
        color: Appearance.colors.text
        onActionTriggered: root.actionTriggered()
    }
}
