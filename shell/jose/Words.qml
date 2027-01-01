import QtQuick
import Grassfield.Ui

// A text of José's (docs/design-system.md section 12.30): plain, wrapped, never rich text. What she says is read as a page, so it is jose.textSize; the names and the notes of her panel are `small`.
Text {
    id: root

    property bool small: false
    property bool quiet: false
    property int size: root.small ? Tokens.typographyCalloutSize : Tokens.joseTextSize

    textFormat: Text.PlainText
    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
    lineHeightMode: Text.FixedHeight
    lineHeight: root.small ? Tokens.typographyCalloutLineHeight : Tokens.joseTextLineHeight
    color: root.quiet ? Appearance.colors.textSecondary : Appearance.colors.text
    font.family: Appearance.fontFamily
    font.pixelSize: root.size
    font.variableAxes: Appearance.axes(root.size)
    Accessible.role: Accessible.StaticText
    Accessible.name: text
}
