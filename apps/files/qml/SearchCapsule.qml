import QtQuick
import Grassfield.Ui

// The search field of a Files toolbar: the shared search field (SearchField, `toolbar`: the toolbar group's flat capsule, its
// glyph, its clear button and its focus ring; UI audit of 2026-12-12, K5: it was a second search field of its own). Closed, it
// folds to a single-button group of the toolbar (toolbar.groupButtonWidth wide, the glyph centred); it opens while it has the
// focus or text (docs/design-system.md sections 12.8 and 12.9). The browser window's searches (ADR-0027: BrowserTab.setSearch
// shows a search location); the Open and Save panels' (FilePanel.qml) filters the shown folder. Escape clears the words first,
// as every search field, then gives the keyboard back to the view.
SearchField {
    id: root

    // The BrowserTab it searches (null: nothing to search).
    required property var tab

    // Open: it has the focus or text.
    readonly property bool expanded: root.activeFocus || root.text !== ""
    // Its width when open (the browser window widens it while a search is shown: FP-22).
    property real expandedWidth: Tokens.filesSearchWidth

    function focusField(): void {
        root.forceActiveFocus();
    }

    toolbar: true
    width: expanded ? root.expandedWidth : Tokens.toolbarGroupButtonWidth
    glyphInset: root.expanded ? Tokens.spacingSm : (Tokens.toolbarGroupButtonWidth - Tokens.menuIconSize) / 2
    placeholderText: root.expanded ? qsTr("Search") : ""
    text: root.tab ? root.tab.searchText : ""
    onTextEdited: root.tab.setSearch(root.text)
    // The clear button empties the search; the field follows the tab's words again.
    onCleared: {
        if (root.tab)
            root.tab.setSearch("");
        root.text = Qt.binding(() => root.tab ? root.tab.searchText : "");
    }
    Accessible.name: root.tab && root.tab.chooser ? qsTr("Search in this folder") : qsTr("Search")

    // A size that changes in place: the move curve (ADR-0039 step 20); at once under Reduce Motion (R-7.3).
    Behavior on width {
        enabled: !Appearance.reduceMotion
        NumberAnimation {
            duration: Appearance.duration(Tokens.motionNormal)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.curve
        }
    }

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) {
            // An empty field (the shared field clears the words on the first Escape): back to the view.
            root.tab.focusView();
            event.accepted = true;
        } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            if (!root.tab.chooser)
                root.tab.flushSearch();
            if (root.tab.activeFolder.count > 0 && root.tab.activeFolder.selectedCount === 0)
                root.tab.activeFolder.select(0, 0);
            root.tab.focusView();
            event.accepted = true;
        }
    }
}
