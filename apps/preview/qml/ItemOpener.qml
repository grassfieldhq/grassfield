import QtQuick
import Grassfield.Ui

// The button that opens an item with what opens it, through Files (PreviewApp.openItem, ADR-0083): its words, and its press. Glance opens
// nothing itself. For an item whose content does not show (ItemCard), and for an office document, whose pages show but which only its own
// application edits.
QtObject {
    id: root

    required property var backend
    required property int fileIndex
    // PreviewApp.inspect: action and mimeType (preview::Opener).
    property var info: ({})

    readonly property string application: root.info.action === "open" && root.info.mimeType ? root.backend.applicationFor(root.info.mimeType) : ""
    // An item no application opens is shown in Files, where one can be chosen.
    readonly property string action: root.info.action === "open" && root.info.mimeType && root.application === "" ? "show" : (root.info.action ?? "")
    readonly property string openText: root.action === "folder" ? qsTr("Open in Files")
        : root.action === "show" ? qsTr("Show in Files")
        : root.action === "open" ? (root.application !== "" ? qsTr("Open with %1").arg(DisplayName.text(root.application)) : qsTr("Open with Files")) : ""

    // Files did not start.
    property bool failed: false
    onInfoChanged: root.failed = false

    // Whether Files started.
    function open(): bool {
        root.failed = root.action !== "" && !root.backend.openItem(root.fileIndex, root.action);
        return root.action !== "" && !root.failed;
    }
}
