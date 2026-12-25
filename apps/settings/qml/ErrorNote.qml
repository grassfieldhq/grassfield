import QtQuick
import Grassfield.Ui

// One short note under a list when the last action failed (SystemService.errors), in the shared state form (StateMessage,
// leading: a sentence at the start of the column). The sentence is written: the Backend's reason is a translated clause for the
// kind of failure (UI audit 2026-12-09, section 10.6), never the tool's or the service's own words. Those are in the journal and
// behind Show Details (SystemService.details). A note that appears out of sight (a long list, a small window) brings itself into
// view (audit 2, A2a-08): the answer to a click is never below the window's edge.
StateMessage {
    id: root

    // The tag of the page's actions ("wifi.act"); the line shows what SystemService recorded for it.
    required property var system
    required property string tag
    readonly property string reason: root.system ? (root.system.errors[root.tag] ?? "") : ""

    // The page says this failure itself, beside what failed (Wi-Fi: under the network that was clicked).
    property bool elsewhere: false

    // The pane it stands in, scrolled so that the whole note shows (SettingsPage.reveal).
    function showItself(): void {
        let p = root.parent;
        while (p && !(p instanceof SettingsPage))
            p = p.parent;
        if (p && root.visible)
            (p as SettingsPage).reveal(root);
    }

    // Once the column has placed it.
    onVisibleChanged: if (root.visible)
        Qt.callLater(root.showItself)

    // A hidden note takes no room in the page's column (a height bound to the visibility loops through the wrapped text's
    // implicit height once the page is shown).
    visible: root.reason !== "" && !root.elsewhere
    x: Tokens.spacingMd
    width: parent ? parent.width - 2 * Tokens.spacingMd : implicitWidth
    leading: true
    alert: root.visible && !!root.system && root.reason !== root.system.busyMark
    text: root.reason === "-" ? qsTr("The action failed.") : root.system && root.reason === root.system.busyMark ? qsTr("Another change is still in progress. Try again when it is done.")
        : qsTr("The action failed: %1").arg(root.reason)
    details: root.system && root.reason !== "" ? ((root.system.details ?? {})[root.tag] ?? "") : ""
}
