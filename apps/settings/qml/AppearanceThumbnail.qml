pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import Grassfield.Ui

// One appearance thumbnail of Settings > Appearance (a small desktop: docs/audits/settings-parity-2026-10-26.md
// § Appearance): the Grassfield artwork with a menu bar strip, a menu at the top left whose selection is a bar in the accent,
// and a window at the bottom right with its three window buttons, running off the edges. `choice`: "light", "dark" or
// "auto" (light on the left half, dark on the right). The drawing's proportions are tokens (settings.appearanceThumb*).
Item {
    id: root


    // The window's device pixels per logical pixel (PixelGrid, ADR-0073).
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    property string choice: "light"

    component Desktop: Item {
        id: desktop

        property bool dark: false
        readonly property var colors: desktop.dark ? Tokens.colorDark : Tokens.colorLight

        // The Grassfield artwork in the appearance's own variant (ADR-0040 section 2, W-3: the dark one is drawn, not darkened).
        GrassfieldArtwork {
            anchors.fill: parent
            variant: WallpaperConfig.artworkVariantFor("grassfield", "automatic", desktop.dark, "")
        }

        // The menu bar.
        Rectangle {
            width: parent.width
            height: Math.round(parent.height * Tokens.settingsAppearanceThumbBarHeight)
            color: Appearance.withAlpha(desktop.colors.materialTint, Tokens.settingsAppearanceThumbMenuOpacity)
        }

        // A menu, its selected item a bar in the accent.
        Rectangle {
            x: Math.round(parent.width * Tokens.settingsAppearanceThumbMenuX)
            y: Math.round(parent.height * Tokens.settingsAppearanceThumbMenuY)
            width: Math.round(parent.width * Tokens.settingsAppearanceThumbMenuWidth)
            height: Math.round(parent.height * Tokens.settingsAppearanceThumbMenuHeight)
            radius: Math.round(parent.height * Tokens.settingsAppearanceThumbMenuRadius)
            color: Appearance.withAlpha(desktop.colors.materialTint, Tokens.settingsAppearanceThumbMenuOpacity)

            Rectangle {
                x: Math.round(parent.parent.width * Tokens.settingsAppearanceThumbSelectionInset)
                y: x
                width: parent.width - 2 * x
                height: Math.max(1, Math.round(parent.parent.height * Tokens.settingsAppearanceThumbSelectionHeight))
                radius: height / 2
                color: Appearance.colors.accent
            }
        }

        // A window, running off the right and bottom edges, with its capsule (cahier des charges R-4.1.3: one monochrome group).
        Rectangle {
            x: Math.round(parent.width * Tokens.settingsAppearanceThumbWindowX)
            y: Math.round(parent.height * Tokens.settingsAppearanceThumbWindowY)
            width: parent.width - x + radius
            height: parent.height - y + radius
            radius: Math.round(parent.height * Tokens.settingsAppearanceThumbWindowRadius)
            color: desktop.colors.windowBackground
        }

        Rectangle {
            objectName: "thumbCapsule"
            readonly property real part: Math.max(Tokens.settingsPictureMinimumPart, Math.round(desktop.width * Tokens.settingsAppearanceThumbLightSize))
            x: Math.round(desktop.width * Tokens.settingsAppearanceThumbLightX[0] - part / 2)
            y: Math.round(desktop.height * Tokens.settingsAppearanceThumbLightY - part / 2)
            width: Math.round(desktop.width * Tokens.settingsAppearanceThumbLightX[2] + part / 2) - x
            height: part
            radius: height / 2
            color: Appearance.withAlpha(desktop.colors.text, desktop.dark ? Tokens.windowCapsuleFillOpacityDark : Tokens.windowCapsuleFillOpacityLight)
            border.width: 1
            border.color: Appearance.withAlpha(desktop.colors.text, Tokens.windowCapsuleOutlineOpacity)
        }
    }

    Item {
        id: picture
        anchors.fill: parent
        layer.enabled: true
        layer.effect: MultiEffect {
            maskEnabled: true
            // The mask's edge is smoothed, not cut at a threshold (audit 2, A2b-16: steps in the corners at 1.5).
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
            maskSource: mask
        }

        Desktop {
            anchors.fill: parent
            dark: root.choice === "dark"
        }

        // Auto: the dark desktop on the right part.
        Item {
            visible: root.choice === "auto"
            x: Math.round(parent.width * Tokens.settingsAppearanceThumbAutoSplit)
            width: parent.width - x
            height: parent.height
            clip: true

            Desktop {
                x: -parent.x
                width: picture.width
                height: picture.height
                dark: true
            }
        }
    }

    Rectangle {
        id: mask
        visible: false
        layer.enabled: true
        width: root.width
        height: root.height
        radius: Tokens.settingsAppearanceThumbRadius
    }

    // The edge of a thumbnail that is not chosen (the chosen one has its accent ring).
    Rectangle {
        anchors.fill: parent
        radius: Tokens.settingsAppearanceThumbRadius
        color: "transparent"
        border.width: PixelGrid.stroke(Tokens.appsBorderWidth, root.pixelRatio)
        border.color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
    }
}
