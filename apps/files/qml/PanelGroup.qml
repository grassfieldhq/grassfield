import QtQuick
import Grassfield.Ui

// A group of rows (PanelRow) in the portal's sheets, the form of Settings' groups (apps/settings/qml/SettingsGroup.qml): its caption, the one
// section header (SectionHeader), on the sheet (none for a group whose rows name it), then its rows on the group fill (radius.group),
// Increase Contrast outlining it. The host hides a group none of whose rows is shown (`visible`), and each row (`visible`); a row's
// height never reads its visibility. The print sheet (PrintSheet.qml) and the Save panel (FilePanel.qml) draw it.
Column {
    id: group

    property string caption: ""
    default property alias rows: rowList.data

    width: parent ? parent.width : 0
    Accessible.role: Accessible.Grouping
    Accessible.name: group.caption

    // Grassfield.Ui's one section header (docs/design-system.md section 12.21), at the rows' inset, on the Mist itself:
    // the material's text colour (its default). Its own gap to the group stands in for the column's spacing.
    SectionHeader {
        objectName: "printGroupHeader"
        width: group.width
        visible: group.caption !== ""
        inset: Tokens.filesPrintRowInset
        text: group.caption
    }

    Item {
        width: group.width
        height: rowList.implicitHeight

        Rectangle {
            anchors.fill: parent
            radius: Tokens.radiusGroup
            color: Appearance.colors.groupFill
            border.width: Appearance.increaseContrast ? Tokens.controlBorderWidth : 0
            border.color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
        }

        Column {
            id: rowList
            width: parent.width
        }
    }
}
