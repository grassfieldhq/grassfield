import QtQuick
import Grassfield.Ui

// Body text of Quick Settings. Always plain text: strings may come from the network or devices. It elides past the width its
// caller gives it from its tile or row (UI audit 2026-12-09 § 10.2, R-8.5): a caller that sets none lets it run at its own width.
Text {
    textFormat: Text.PlainText
    elide: Text.ElideRight
    color: Appearance.colors.text
    font.family: Appearance.fontFamily
    font.pixelSize: Tokens.typographyBodySize
    font.weight: Tokens.typographyMenuWeight
}
