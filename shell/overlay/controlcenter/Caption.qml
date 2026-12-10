import QtQuick
import Grassfield.Ui

// Secondary text of Quick Settings (plain text, see Label).
ElidedText {
    textFormat: Text.PlainText
    color: Appearance.colors.textSecondary
    font.family: Appearance.fontFamily
    font.pixelSize: Tokens.typographyCaptionSize
    font.weight: Tokens.typographyMenuWeight
}
