import QtQuick
import Grassfield.Ui

// A notice in place of a view (nothing to show, a file too large, a kind it cannot show, a failure, a document loading), in the
// shared state form (StateMessage; UI audit 2026-12-09, section 10.6): `title` is its first line (the file's name, or what
// happened), `text` the line under it; `busy` puts the shared Spinner above them; `details` is a tool's own text (a decoder's,
// the media framework's) behind Show Details, never one of the lines.
Item {
    id: root

    property string title: ""
    property string text: ""
    property bool busy: false
    property bool alert: false
    property string details: ""

    Accessible.role: message.Accessible.role
    Accessible.name: message.Accessible.name

    StateMessage {
        id: message
        anchors.fill: parent
        busy: root.busy
        alert: root.alert
        text: root.title !== "" ? root.title : root.text
        detail: root.title !== "" ? root.text : ""
        details: root.details
    }
}
