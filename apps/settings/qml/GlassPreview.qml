pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import Grassfield.Ui

// The material row's picture of Settings > Appearance: the Grassfield artwork with three Mist controls along its top (a two-button
// pill, a round button, a search capsule) and a caption band along its bottom, then a slider between a tinted and a clear
// symbol. The controls show the Mist the shell's panels get at `transparency` (material.transparency): the artwork under them
// really blurred, their tint, grain, dew rim and matt edge those of a Material of the panel class (cahier des charges § 5.2;
// docs/design-system.md section 4). The slider runs from tinted (left, opaque) to clear (right, the most transparent), as Quick Settings' does:
// one setting, one direction, and more transparency is more to the right.
Item {
    id: root

    // material.transparency, 0 (opaque) to 1 (the most transparent).
    property real transparency: Tokens.materialDefaultTransparency

    // Opaque: Reduce Transparency, or the Opaque level of the Mist (docs/design-system.md section 4.2).
    readonly property bool opaque: Appearance.reduceTransparency || Appearance.mistLevel === "opaque"

    signal moved(real transparency)
    // The knob was let go: the host writes the last position now.
    signal released

    // The tint of the panel class (mist.classPanel*), as the shell draws it at this transparency over a backdrop it has not
    // measured (the worst case of its legibility floor), at the Mist's level; Opaque under Reduce Transparency or at that level.
    readonly property real tint: Appearance.mistAlpha("panel", root.opaque ? 0 : root.transparency, "", Qt.rect(0, 0, 0, 0))

    implicitWidth: Tokens.settingsGlassPreviewWidth
    implicitHeight: Tokens.settingsGlassSliderCenter - Tokens.settingsGlassPreviewTop + Tokens.controlSliderKnob

    component Glass: Material {
        mistClass: "panel"
        transparency: root.opaque ? 0 : root.transparency
        radius: height / 2
        shadowEnabled: false
    }

    Item {
        id: preview
        width: Tokens.settingsGlassPreviewWidth
        height: Tokens.settingsGlassPreviewHeight
        layer.enabled: true
        layer.effect: MultiEffect {
            maskEnabled: true
            // The mask's edge is smoothed, not cut at a threshold (audit 2, A2b-16: steps in the corners at 1.5).
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
            maskSource: previewMask
        }

        GrassfieldArtwork {
            id: artwork
            anchors.fill: parent
        }

        // The artwork blurred, seen only through the controls (a real blur of what lies under them).
        MultiEffect {
            anchors.fill: parent
            source: artwork
            blurEnabled: !root.opaque && Appearance.effects !== "reduced"
            blur: 1
            blurMax: Tokens.settingsGlassControlHeight
            maskEnabled: true
            // The mask's edge is smoothed, not cut at a threshold (audit 2, A2b-16: steps in the corners at 1.5).
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
            maskSource: controlsMask
        }

        Item {
            id: controlsMask
            anchors.fill: parent
            visible: false
            layer.enabled: true

            Rectangle {
                x: pill.x
                y: pill.y
                width: pill.width
                height: pill.height
                radius: height / 2
            }
            Rectangle {
                x: round.x
                y: round.y
                width: round.width
                height: round.height
                radius: height / 2
            }
            Rectangle {
                x: search.x
                y: search.y
                width: search.width
                height: search.height
                radius: height / 2
            }
        }

        Glass {
            id: pill
            x: Tokens.settingsGlassControlInset
            y: Tokens.settingsGlassControlInset
            width: Tokens.settingsGlassControlPillWidth
            height: Tokens.settingsGlassControlHeight

            Row {
                anchors.centerIn: parent
                spacing: Tokens.settingsGlassControlHeight - Tokens.menuIconSize

                Icon {
                    followsText: false
                    name: "plus"
                    size: Tokens.menuIconSize
                    color: Appearance.colors.text
                }
                Icon {
                    followsText: false
                    name: "list"
                    size: Tokens.menuIconSize
                    color: Appearance.colors.text
                }
            }
        }

        Glass {
            id: round
            x: pill.x + pill.width + Tokens.settingsGlassControlGap
            y: pill.y
            width: Tokens.settingsGlassControlHeight
            height: Tokens.settingsGlassControlHeight

            Icon {
                followsText: false
                anchors.centerIn: parent
                name: "overview"
                size: Tokens.menuIconSize
                color: Appearance.colors.text
            }
        }

        Glass {
            id: search
            x: preview.width - Tokens.settingsGlassControlInset - width
            y: pill.y
            width: Tokens.settingsGlassControlSearchWidth
            height: Tokens.settingsGlassControlHeight

            Row {
                x: Tokens.spacingMd
                anchors.verticalCenter: parent.verticalCenter
                spacing: Tokens.spacingSm

                Icon {
                    followsText: false
                    anchors.verticalCenter: parent.verticalCenter
                    name: "search"
                    size: Tokens.menuIconSize
                    color: Appearance.colors.textSecondary
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    textFormat: Text.PlainText
                    text: qsTr("Search")
                    color: Appearance.colors.textSecondary
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyBodySize
                }
            }
        }

        // The caption band.
        Rectangle {
            y: preview.height - height
            width: preview.width
            height: Tokens.settingsGlassCaptionHeight
            color: Appearance.withAlpha(Appearance.colors.windowBackground, Tokens.settingsGlassCaptionOpacity)

            ElidedText {
                textFormat: Text.PlainText
                x: Tokens.settingsGlassCaptionX
                y: Tokens.settingsGlassCaptionBaseline - baselineOffset
                width: parent.width - 2 * x
                text: qsTr("Welcome to Grassfield")
                color: Appearance.colors.text
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.settingsGlassCaptionSize
                font.weight: Tokens.typographyTitleWeight
            }
        }
    }

    Rectangle {
        id: previewMask
        visible: false
        layer.enabled: true
        width: preview.width
        height: preview.height
        radius: Tokens.settingsGlassPreviewRadius
    }

    // Tinted, the slider, clear, centred under the picture.
    Item {
        x: Math.round((preview.width - width) / 2 * 2) / 2
        y: Tokens.settingsGlassSliderCenter - Tokens.settingsGlassPreviewTop - height / 2
        width: 2 * (Tokens.settingsGlassSymbolWidth + Tokens.settingsGlassSymbolGap) + Tokens.settingsGlassSliderWidth
        height: Tokens.controlSliderKnob

        Icon {
            followsText: false
            id: tintedSymbol
            anchors.verticalCenter: parent.verticalCenter
            name: "glass-tinted"
            size: Tokens.settingsGlassSymbolWidth
            color: Appearance.windowSecondary
        }

        Slider {
            x: tintedSymbol.width + Tokens.settingsGlassSymbolGap
            anchors.verticalCenter: parent.verticalCenter
            width: Tokens.settingsGlassSliderWidth
            accessibleName: qsTr("Transparency")
            from: 0
            to: 1
            stepSize: 0.05
            ticks: 2
            value: root.transparency
            onMoved: v => root.moved(Math.round(v * 100) / 100)
            onReleased: root.released()
        }

        Icon {
            followsText: false
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            name: "glass-clear"
            size: Tokens.settingsGlassSymbolWidth
            color: Appearance.windowSecondary
        }
    }
}
