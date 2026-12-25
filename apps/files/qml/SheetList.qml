import QtQuick
import Grassfield.Ui

// A list inside a sheet (the new names of Rename Items, the processes of Used By…): files.sheetListRows rows at most, then it
// scrolls, with the wheel, or with the arrows once it has the keyboard. The delegate is files.goRowHeight tall and rowWidth wide.
Item {
    id: root

    property alias model: list.model
    property alias delegate: list.delegate
    property string accessibleName: ""
    // Beside the scroll bar when there is one.
    readonly property real rowWidth: list.width - (list.interactive ? Tokens.spacingMd : 0)

    height: Math.min(list.count, Tokens.filesSheetListRows) * Tokens.filesGoRowHeight

    FocusRing {
        visible: keys.active
        shapeRadius: Tokens.radiusSmall
    }
    KeyFocus {
        id: keys
        target: list
    }

    ListView {
        id: list
        anchors.fill: parent
        clip: true
        interactive: contentHeight > height
        activeFocusOnTab: interactive
        keyNavigationEnabled: false
        Keys.onUpPressed: contentY = Math.max(0, contentY - Tokens.filesGoRowHeight)
        Keys.onDownPressed: contentY = Math.min(contentHeight - height, contentY + Tokens.filesGoRowHeight)
        boundsBehavior: Flickable.StopAtBounds
        Accessible.role: Accessible.List
        Accessible.name: root.accessibleName

        ScrollBar.vertical: ScrollBar {}
    }
}
