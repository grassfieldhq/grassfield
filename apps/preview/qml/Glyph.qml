import QtQuick
import Grassfield.Ui

// Line glyphs of the Preview toolbar and sidebar: Preview's own monochrome SVGs (24 x 24 grid, the regular weight 1.75 of
// R-4.9.2, 1.31 pt at the toolbar size, round caps and joins; tests/ci/icon_strokes.py), recoloured by the shared Icon.
// `kind` is the file name in icons/.
Icon {
    property string kind: "info"

    name: kind
    directory: Qt.resolvedUrl("icons/")
    size: Tokens.previewToolbarIconSize
}
