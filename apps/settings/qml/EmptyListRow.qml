import QtQuick
import Grassfield.Ui

// What an empty list says inside its group ("No VPN configurations", "No paired devices"): the shared state form (StateMessage,
// UI audit 2026-12-09, section 10.6), centred, in the window's secondary colour, at least settings.emptyListHeight tall, with no
// padding of its own (the group gives the room; a sentence of two lines keeps a little from the edges). One style for every empty list of Settings (ADR-0039 step 15).
StateMessage {
    width: parent ? parent.width : implicitWidth
    height: Math.max(Tokens.settingsEmptyListHeight, implicitHeight + 2 * Tokens.spacingXs)
    padding: 0
}
