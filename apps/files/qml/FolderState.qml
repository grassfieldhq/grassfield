import QtQuick
import Grassfield.Ui

// What a folder view shows when it has no item, in the shared state form (StateMessage; UI audit 2026-12-09, section 10.6): a
// search that found nothing ("No results"), a folder that could not be listed (FolderModel.error, a written sentence for the
// kind of failure, KIO's own text behind Show Details: FolderModel.errorDetail), or an empty folder. One component for the list,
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

    glyph: root.searching ? "search" : root.failed ? "exclamationmark-triangle" : "folder"
    alert: root.failed
    text: root.searching ? qsTr("No results") : root.failed ? root.modelError : qsTr("This folder is empty.")
    details: root.failed ? (root.model.errorDetail ?? "") : ""
}
