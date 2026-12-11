import QtQuick
import Grassfield.Ui

// One printer of the Printers group, on Settings' one row (SettingsRow, navigation): its picture in the leading column, its name,
// a status line with its dot (the state's colour beside the words) and a chevron; a click, Space or Return opens its sheet.
SettingsRow {
    id: root

    property string status: ""

    navigation: true
    subtitle: root.status
    dotColor: Appearance.colors.statusOn
    leadingWidth: Tokens.settingsRowPictureSize
    accessibleDetail: root.status

    leading: PrinterPicture {
        width: Tokens.settingsRowPictureSize
        height: Math.round(Tokens.settingsRowPictureSize * Tokens.settingsPrinterPictureHeight / Tokens.settingsPrinterPictureWidth)
    }
}
