import QtQuick

// A cell's wish for its row's thumbnail (FolderModel.requestPreview): asked once when the cell is made or taken again from the
// view's pool (reuseItems), dropped when it goes to the pool or away before the thumbnail was started. In the pool a cell is hidden
// but kept; taken again, its required properties are already the new row's when `reused` comes, so it asks then (not again for the
// changes of canPreview while it is filled).
QtObject {
    id: root

    required property var model
    required property int row
    required property url url
    required property bool canPreview
    property bool pooled: false
    // The size thumbnails are made at: another one (the icons made larger) asks again.
    readonly property int size: root.model && root.model.previewSize !== undefined ? root.model.previewSize : 0
    // Not before the cell is complete: its roles are set one by one as it is made, canPreview possibly before the row (every
    // cell asked row 0's thumbnail as well as its own).
    property bool completed: false

    function ask(): void {
        if (root.completed && !root.pooled && root.canPreview && root.model)
            root.model.requestPreview(root.row, false);
    }

    function enterPool(): void {
        root.pooled = true;
        if (root.model)
            root.model.cancelPreview(root.url, false);
    }

    function leavePool(): void {
        root.pooled = false;
        root.ask();
    }

    onCanPreviewChanged: root.ask()
    onSizeChanged: root.ask()
    Component.onCompleted: {
        root.completed = true;
        root.ask();
    }
    // Scrolled away before its thumbnail was started: the request goes (a pooled cell did when it went in).
    Component.onDestruction: if (root.model && !root.pooled) root.model.cancelPreview(root.url, false)
}
