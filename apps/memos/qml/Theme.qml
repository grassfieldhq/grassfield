import QtQuick
import Grassfield.Ui

// Feeds the shared appearance from the backend (grassfield.json, read only), as every app (Preview's Theme.qml). A memo is
// paper, light in both appearances (`paper`): its window controls, focus ring, selection and alert buttons take the light
// appearance so they read on it (A2); the app's other windows follow the setting.
Item {
    id: root

    required property var backend
    property bool paper: false

    visible: false

    Binding {
        target: Appearance
        property: "dark"
        value: root.backend.dark && !root.paper
    }

    Binding {
        target: Appearance
        property: "reduceTransparency"
        value: root.backend.reduceTransparency === true
    }

    Binding {
        target: Appearance
        property: "transparency"
        value: 0
    }

    Binding {
        target: Appearance
        property: "reduceMotion"
        value: root.backend.reduceMotion
    }

    Binding {
        target: Appearance
        property: "increaseContrast"
        value: root.backend.increaseContrast
    }

    Binding {
        target: Appearance
        property: "textScale"
        value: root.backend.textScale
    }

    // Density (cahier des charges R-5.4): spacing, rows, bars and icons; text keeps its size.
    Binding {
        target: Appearance
        property: "density"
        value: root.backend.density || "comfort"
    }
    // The side of the capsule (windows.controlsSide; cahier des charges R-4.1.5).
    Binding {
        target: Appearance
        property: "controlsSide"
        value: root.backend.controlsSide || "left"
    }

    Binding {
        target: Appearance
        property: "windowSurface"
        value: true
    }

    Binding {
        target: Appearance
        property: "accentSetting"
        value: root.backend.accentColor
    }

    Binding {
        target: Appearance
        property: "highlightSetting"
        value: root.backend.accentHighlight
    }

    Binding {
        target: Appearance
        property: "shortcutStyle"
        value: root.backend.shortcutStyle
    }
}
