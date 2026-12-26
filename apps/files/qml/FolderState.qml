import QtQuick
import Grassfield.Ui

// What a folder view shows when it has no item, in the shared state form (StateMessage; UI audit 2026-12-09, section 10.6): a
// search that found nothing ("No results"), a folder that could not be listed (FolderModel.error, a written sentence for the
// kind of failure, KIO's own text behind Show Details: FolderModel.errorDetail), or an empty folder. The empty folder and the
// search without a result show their scene (owner decision Q-55) where the view has room for it. One component for the list,
// icon, gallery and column views, so they say it the same way.
StateMessage {
    id: root

    // The view's tab (its search text) and its FolderModel; either may be null while the view is built.
    property var tab: null
    property var model: null

    // A model or tab without these properties (a view still being built, a test's stand-in) reads as none: never undefined.
    readonly property string modelError: root.model !== null ? (root.model.error ?? "") : ""
    readonly property bool searching: (root.tab !== null && (root.tab.searchText ?? "") !== "") || (root.model !== null && root.model.isFileSearch === true && root.modelError === "")
    readonly property bool failed: !root.searching && root.modelError !== ""

    // A search that asks for nothing yet (New Smart Folder), and one of the contents of documents that nothing could answer: the index
    // it needs is offered here (DocumentIndex).
    readonly property bool blank: root.model !== null && root.model.searchBlank === true
    readonly property bool unread: root.searching && root.model !== null && root.model.searchContentsUnavailable === true
    readonly property var index: root.tab !== null && root.tab.app ? (root.tab.app.documentIndex ?? null) : null
    readonly property bool reading: root.index !== null && root.index.reading === true
    readonly property bool installing: root.index !== null && root.index.busy === true

    glyph: root.searching ? "search" : root.failed ? "exclamationmark-triangle" : "folder"
    // An empty folder and a search with no result show their Highlands scene (owner decision Q-55); a failure keeps its symbol.
    scene: root.searching ? "search" : root.failed ? "" : "folder"
    alert: root.failed
    text: root.blank ? qsTr("What are you looking for?") : root.unread ? (root.installing ? qsTr("Turning on document search…") : qsTr("Words inside documents can’t be searched yet.")) : root.searching ? qsTr("No results") : root.failed ? root.modelError : qsTr("This folder is empty.")
    details: root.failed ? (root.model.errorDetail ?? "") : ""
    detail: root.blank ? qsTr("Type a word, or choose a rule above.")
        : root.unread ? (root.index !== null && root.index.problem !== "" ? root.index.problem : qsTr("Your documents have to be read once for that. It happens on this computer, and nothing is sent."))
        : root.searching && root.reading ? qsTr("Your documents are being read for the first time. Search again in a few minutes.") : ""
    // A server, a phone or a disk may answer the next time (FolderModel.errorRetries).
    readonly property bool retries: root.failed && root.model.errorRetries === true
    actionText: root.retries ? qsTr("Try Again") : root.unread && root.index !== null && !root.installing ? qsTr("Turn On Document Search…") : ""
    onActionTriggered: {
        if (!root.retries) {
            root.index.turnOn();
            return;
        }
        root.model.reload();
        // The button goes: the keyboard is in the items that come.
        if (root.tab && root.tab.focusView)
            root.tab.focusView();
    }

    // Installed: the same search again.
    Connections {
        target: root.unread ? root.index : null
        function onChanged(): void {
            if (root.reading && !root.installing)
                root.model.reload();
        }
    }
}
