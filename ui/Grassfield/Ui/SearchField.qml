import QtQuick
import QtQuick.Templates as T

// The one search field (ADR-0039 step 14; UI audit of 2026-12-09, 5.7: one component): an app window's sidebar and toolbar
// (Settings, Activity, Files), the Apps panel and Search. A RimmedCapsule without an outline: a flat tinted field, or in a
// window's toolbar (`toolbar: true`) a toolbar group's flat capsule; toolbar.searchHeight tall, its glyph on its left (the search
// glyph, or the host's: Search's Clipboard view shows the clipboard) and a clear button on its right while there is text.
// Escape clears the text first (a second Escape propagates, so a window can close on it); `cleared()` reports it.
TextField {
    id: root

    signal cleared

    // In a window's toolbar: a toolbar group's capsule instead of the flat field.
    property bool toolbar: false
    // The symbol at the field's start: what is searched (Search's Clipboard view: "clipboard").
    property string glyph: "search"
    // The 3-px focus ring while the field has the focus (default, R-8.3). A host that shows the keyboard focus another way may
    // turn it off (Emoji & Characters shows it since the UI audit of 2026-12-09, 10.4). Search turns it off: its field keeps the
    // text focus the whole time Search is open, its caret marks it, and the zones the keys reach past it (the chips, More, Not
    // Now, Allow) move the shared ring themselves, so a ring on the field would stand beside theirs.
    property bool focusRing: true
    // Escape clears the text before anything else sees the key (default). A host whose Escape has nearer things to leave than the
    // text turns it off and clears the text itself: Search, where it first leaves a chip, a button of the detail view, the
    // detail view or the clipboard's preview.
    property bool escapeClears: true
    // In a toolbar, what names the field goes pale with its window, as the buttons beside it do (ToolButton.windowInactive; audit of January
    // 2027, VQ-027). What is typed does not.
    readonly property bool windowInactive: root.toolbar && root.Window.window !== null && !Appearance.looksKey(root.Window.window, root.Window.active)
    placeholderOpacity: root.windowInactive ? Appearance.inactiveTextOpacity : 1
    // The glyph's inset from the field's start: a field that folds to a single-button group while it is closed (Files'
    // toolbar search) centres it there.
    property real glyphInset: Tokens.spacingSm

    // Whole device pixels (26 is 32.5 at 1.25; PixelGrid, ADR-0073; UI audit of 2026-12-12, P9).
    implicitHeight: PixelGrid.snapUp(Tokens.toolbarSearchHeight, root.pixelRatio)
    fieldRadius: height / 2
    leftPadding: root.glyphInset + Tokens.menuIconSize + Tokens.spacingSm
    rightPadding: Tokens.spacingSm + (clearButton.visible ? Tokens.menuIconSize + Tokens.spacingSm : 0)
    placeholderText: qsTr("Search")
    inputMethodHints: Qt.ImhNoPredictiveText
    Accessible.searchEdit: true

    function clear(): void {
        if (root.text === "")
            return;
        root.text = "";
        root.cleared();
    }

    Keys.onEscapePressed: event => {
        // A hidden or disabled field does not act on Escape: it propagates (to the dialog around it).
        if (root.escapeClears && root.text !== "" && root.visible && root.enabled) {
            root.clear();
            event.accepted = true;
        } else {
            event.accepted = false;
        }
    }

    background: RimmedCapsule {
        field: !root.toolbar

        FocusRing {
            shapeRadius: root.fieldRadius
            visible: root.focusRing && root.activeFocus
        }
    }

    Icon {
        followsText: false
        objectName: "searchGlyph"
        name: root.glyph
        size: Tokens.menuIconSize
        color: Appearance.withAlpha(Appearance.colors.textSecondary, root.placeholderOpacity)
        x: root.glyphInset
        y: PixelGrid.snap((root.height - height) / 2, root.pixelRatio)
    }

    T.AbstractButton {
        id: clearButton
        objectName: "clearButton"
        visible: root.text !== "" && root.enabled
        width: Tokens.menuIconSize + Tokens.spacingSm
        height: parent.height
        anchors.right: parent.right
        focusPolicy: Qt.NoFocus
        hoverEnabled: true
        Accessible.role: Accessible.Button
        Accessible.name: qsTr("Clear search")
        onClicked: root.clear()

        contentItem: Item {
            CloseGlyph {
                anchors.centerIn: parent
                variant: "field"
                ink: clearButton.hovered ? Appearance.colors.text : Appearance.colors.textSecondary
            }
        }
    }
}
