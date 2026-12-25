import QtQuick
import QtQuick.Window
import Grassfield.Ui
import qs.services

// The list of a sheet (Mise en place): a well with its hairline, as many rows as it is given before it scrolls, the shared ring round
// it while the list has the keyboard. The rows, the keys and the current row are the host's.
Rectangle {
    id: root

    property alias list: view
    property alias model: view.model
    property alias delegate: view.delegate
    property string accessibleName: ""
    property int rows: 1
    property real rowHeight: Tokens.menuItemHeight

    height: root.rows * root.rowHeight + 2 * Tokens.spacingXs
    radius: Tokens.radiusControl
    color: Appearance.dark ? Appearance.withAlpha(Appearance.colors.fill, Tokens.materialFillOpacity / 2) : Appearance.lightWellFill
    border.width: PixelGrid.hairline(PixelGrid.ratio(Window.window, Screen.devicePixelRatio))
    border.color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)

    KeyFocus {
        id: listFocus
        target: view
        pointer: Popups.openedByPointer
    }

    FocusRing {
        visible: listFocus.active
    }

    ListView {
        id: view
        boundsBehavior: Flickable.StopAtBounds
        anchors.fill: parent
        anchors.margins: Tokens.spacingXs
        clip: true
        activeFocusOnTab: true
        Accessible.role: Accessible.List
        Accessible.name: root.accessibleName
    }
}
