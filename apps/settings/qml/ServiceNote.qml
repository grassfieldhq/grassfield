import QtQuick
import Grassfield.Ui

// What a pane says when the service or the device it is for is not there: the shared state form (StateMessage), at the start of the
// column and at the rows' inset, in every pane (audit of January 2027, VQ-023: it was also a footnote under an empty group and a
// line in a box).
StateMessage {
    x: Tokens.settingsRowInset
    width: parent ? parent.width - Tokens.settingsRowInset : implicitWidth
    leading: true
}
