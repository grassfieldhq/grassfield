import QtQuick
import Grassfield.Ui

// What a folder view shows when it has no item, in the shared state form (StateMessage; UI audit 2026-12-09, section 10.6): a
// search that found nothing ("No results"), with what it could not look at under it, a folder that could not be listed (FolderModel.error, a written sentence for the
// kind of failure, KIO's own text behind Show Details: FolderModel.errorDetail), or an empty folder. The empty folder and the
// search without a result show their scene (owner decision Q-55) where the view has room for it. One component for the list,
// icon, gallery and column views, so they say it the same way.
StateMessage {
    id: root

    // The view's tab (its search text) and its FolderModel; either may be null while the view is built.
    property var tab: null
    property var model: null
    // The tab whose view takes the keyboard back after Try Again: `tab`, unless the view does not give it (a column).
    property var keyboard: root.tab

    // A model or tab without these properties (a view still being built, a test's stand-in) reads as none: never undefined.
    readonly property string modelError: root.model !== null ? (root.model.error ?? "") : ""
    readonly property bool searching: (root.tab !== null && (root.tab.searchText ?? "") !== "") || (root.model !== null && root.model.isFileSearch === true && root.modelError === "")
    readonly property bool failed: !root.searching && root.modelError !== ""

    glyph: root.searching ? "search" : root.failed ? "exclamationmark-triangle" : "folder"
    // An empty folder and a search with no result show their Highlands scene (owner decision Q-55); a failure keeps its symbol.
    scene: root.searching ? "search" : root.failed ? "" : "folder"
    alert: root.failed
    text: root.searching ? (root.model && root.model.searchUnanswered ? qsTr("The contents of files can’t be searched here.") : qsTr("No results")) : root.failed ? root.modelError : qsTr("This folder is empty.")
    detail: root.searching && root.model ? (root.model.searchLack ?? "") : ""
    details: root.failed ? (root.model.errorDetail ?? "") : ""
    // A server, a phone or a disk may answer the next time (FolderModel.errorRetries).
    actionText: root.failed && root.model.errorRetries === true ? qsTr("Try Again") : ""
    onActionTriggered: {
        root.model.reload();
        // The button goes: the keyboard is in the items that come.
        if (root.keyboard)
            root.keyboard.focusView();
    }
}
