import QtQuick
import Grassfield.Ui

// Line glyphs of the Screenshot toolbar: the app's own monochrome SVGs (24 x 24 grid, the regular weight 1.75 of R-4.9.2,
// round caps and joins; tests/ci/icon_strokes.py), recoloured by the shared Icon. `kind` is the file name in icons/.
Icon {
    property string kind: "fit"

    name: kind
    directory: Qt.resolvedUrl("icons/")
    size: Tokens.screenshotToolbarIconSize
}
