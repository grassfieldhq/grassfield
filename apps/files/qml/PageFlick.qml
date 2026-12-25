import QtQuick
import Grassfield.Ui

// The scrolling page of Files' small windows (the cards, the settings): the wheel scrolls it, a drag does not, and the control
// that takes the keyboard comes into view with a margin round it (R-6.13.9: Tab went to controls below the window's edge).
Flickable {
    id: root

    readonly property Item focused: Window.activeFocusItem

    acceptedButtons: Qt.NoButton
    boundsBehavior: Flickable.StopAtBounds
    clip: true

    onFocusedChanged: {
        let up = root.focused;
        while (up && up !== root.contentItem)
            up = up.parent;
        if (!up)
            return;
        const top = root.focused.mapToItem(root.contentItem, 0, 0).y;
        const most = Math.max(0, root.contentHeight - root.height);
        root.contentY = Math.max(0, Math.min(most, Math.max(top + root.focused.height + Tokens.spacingLg - root.height,
                                                            Math.min(top - Tokens.spacingLg, root.contentY))));
    }
}
