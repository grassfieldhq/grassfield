import QtQuick
import QtQuick.Shapes
import Grassfield.Ui

// The pointer arrow of the Grassfield cursor theme in the chosen outline and fill colours: a live preview next to the colour
// wells. The same arrow and rim as the theme (cursor.arrowPath on the cursor.grid of 32 units, stroked cursor.rim wide with
// round joins in the outline colour, the fill on top: branding/cursors/src/arrow.svg.in). `lowContrast` (the pane's warning)
// adds it to the accessible description.
Item {
    id: root

    property string outlineColor: PointerColors.DEFAULT_OUTLINE
    property string fillColor: PointerColors.DEFAULT_FILL
    property bool lowContrast: false
    // Edge of the drawing grid of the cursor sources.
    readonly property real grid: Tokens.cursorGrid
    readonly property string arrow: Tokens.cursorArrowPath

    implicitWidth: Tokens.settingsPointerPreviewSize
    implicitHeight: Tokens.settingsPointerPreviewSize
    Accessible.role: Accessible.Graphic
    Accessible.name: qsTr("Pointer preview")
    Accessible.description: root.lowContrast ? qsTr("Outline %1, fill %2, hard to tell apart").arg(root.outlineColor).arg(root.fillColor)
        : qsTr("Outline %1, fill %2").arg(root.outlineColor).arg(root.fillColor)

    Rectangle {
        anchors.fill: parent
        radius: Tokens.radiusControl
        color: Appearance.withAlpha(Appearance.colors.fill, Appearance.fillOpacity)
    }

    Shape {
        width: root.grid
        height: root.grid
        scale: root.width / root.grid
        transformOrigin: Item.TopLeft
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            fillColor: root.outlineColor
            strokeColor: root.outlineColor
            strokeWidth: Tokens.cursorRim
            joinStyle: ShapePath.RoundJoin
            PathSvg {
                path: root.arrow
            }
        }

        ShapePath {
            fillColor: root.fillColor
            strokeColor: "transparent"
            strokeWidth: -1
            PathSvg {
                path: root.arrow
            }
        }
    }
}
