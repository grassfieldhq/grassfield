import QtQuick
import Grassfield.Ui

// The shared appearance from the backend (grassfield.json, read only), as every app (Memos' Theme.qml), and the colours of the
// panes: the design's own for the appearance in use, or a theme file's (docs/specs/terminal.md TM11). The app's appearance follows the
// ground: a dark theme chosen for Light makes the whole app dark, so its bars are of one piece with the text.
Item {
    id: root

    required property var backend
    readonly property var given: root.backend.appearance
    readonly property var settings: root.backend.settings.values
    readonly property string themeFile: root.settings[root.given.dark ? "colors.dark" : "colors.light"] || ""
    readonly property var own: ({
            foreground: Appearance.colors.text,
            background: Appearance.colors.windowBackground,
            cursor: Appearance.colors.accentLine,
            cursorText: Appearance.colors.windowBackground,
            selection: Appearance.highlight,
            selectedText: Appearance.highlightText,
            ansi: Appearance.dark ? Tokens.terminalDarkAnsi : Tokens.terminalLightAnsi,
            dark: Appearance.dark
        })
    // The colours in use, by the names of `own`.
    property var colors: root.own

    visible: false
    onOwnChanged: root.apply()
    onThemeFileChanged: root.apply()
    Component.onCompleted: root.apply()

    function apply(): void {
        root.colors = root.backend.setColors(root.own, root.themeFile);
    }

    Binding {
        target: Appearance
        property: "dark"
        value: root.backend.isDark(root.themeFile, root.given.dark)
    }
    Binding {
        target: Appearance
        property: "windowSurface"
        value: true
    }
    Binding {
        target: Appearance
        property: "reduceTransparency"
        value: root.given.reduceTransparency
    }
    Binding {
        target: Appearance
        property: "transparency"
        value: 0
    }
    Binding {
        target: Appearance
        property: "reduceMotion"
        value: root.given.reduceMotion
    }
    Binding {
        target: Appearance
        property: "increaseContrast"
        value: root.given.increaseContrast
    }
    Binding {
        target: Appearance
        property: "textScale"
        value: root.given.textScale
    }
    // Density (cahier des charges R-5.4): the bars and the rows; the text of the panes keeps its size and its margin.
    Binding {
        target: Appearance
        property: "density"
        value: root.given.density
    }
    // The side of the capsule (windows.controlsSide; cahier des charges R-4.1.5).
    Binding {
        target: Appearance
        property: "controlsSide"
        value: root.given.controlsSide
    }
    Binding {
        target: Appearance
        property: "accentSetting"
        value: root.given.accentColor
    }
    Binding {
        target: Appearance
        property: "highlightSetting"
        value: root.given.accentHighlight
    }
    Binding {
        target: Appearance
        property: "shortcutStyle"
        value: root.given.shortcutStyle
    }
}
