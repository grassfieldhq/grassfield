import QtQml
import Grassfield.Ui

// The built-in window layouts (docs/specs/tiling.md TL5, TL27; ADR-0036): their zones, the ones offered on each class of output and
// their names. One list for the capsule's layout menu, the Window menu, Search, the Layout Editor and the Layout Strip. The
// person's own layouts are in the settings (WindowLayouts.js); services/Layouts puts both together. Pure: no service, no
// compositor.
QtObject {
    // The zones of a layout of the catalogue (the tiling.layout* tokens: [x, y, w, h] in twelfths).
    readonly property var zones: ({
            "left-right": Tokens.tilingLayoutLeftRight,
            "right-left": Tokens.tilingLayoutRightLeft,
            "top-bottom": Tokens.tilingLayoutTopBottom,
            "bottom-top": Tokens.tilingLayoutBottomTop,
            "quarters": Tokens.tilingLayoutQuarters,
            "left-quarters": Tokens.tilingLayoutLeftQuarters,
            "right-quarters": Tokens.tilingLayoutRightQuarters,
            "top-quarters": Tokens.tilingLayoutTopQuarters,
            "bottom-quarters": Tokens.tilingLayoutBottomQuarters,
            "wide-left": Tokens.tilingLayoutWideLeft,
            "thirds": Tokens.tilingLayoutThirds,
            "wide-center": Tokens.tilingLayoutWideCenter,
            "four-columns": Tokens.tilingLayoutFourColumns,
            "stacked-thirds": Tokens.tilingLayoutStackedThirds
        })

    // The Layouts section of an output class (owner decision T1f, the tiling.class* tokens; WindowTiling.outputClass).
    readonly property var classes: ({
            "small": Tokens.tilingClassSmall,
            "large": Tokens.tilingClassLarge,
            "ultrawide": Tokens.tilingClassUltraWide,
            "portrait": Tokens.tilingClassPortrait
        })

    // Their names.
    readonly property var names: ({
            "left-right": qsTr("Left & Right"),
            "right-left": qsTr("Right & Left"),
            "top-bottom": qsTr("Top & Bottom"),
            "bottom-top": qsTr("Bottom & Top"),
            "quarters": qsTr("Quarters"),
            "left-quarters": qsTr("Left & Quarters"),
            "right-quarters": qsTr("Right & Quarters"),
            "top-quarters": qsTr("Top & Quarters"),
            "bottom-quarters": qsTr("Bottom & Quarters"),
            "wide-left": qsTr("Two Thirds & One Third"),
            "thirds": qsTr("Thirds"),
            "wide-center": qsTr("Quarter, Half & Quarter"),
            "four-columns": qsTr("Four Columns"),
            "stacked-thirds": qsTr("Stacked Thirds")
        })
}
