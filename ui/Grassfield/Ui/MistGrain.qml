pragma ComponentBehavior: Bound
import QtQuick

// The grain of Highland Mist (cahier des charges § 5.2 "Grain", R-5.2.1; docs/design-system.md sections 4.1 and 4.4; ADR-0068):
// one tile of fractal noise (textures/mist-grain.png, mist.grainTile px, ui/tools/gen-mist-grain.py) sampled once per pixel and
// laid in window coordinates (`origin`: where this item's top-left corner lies in its window), so it stays fixed to the screen
// while what is under it changes; it never animates. Inside the rounded shape of `radius`. One ShaderEffect, no layer
// (shaders/grain.frag).
//
// The host gives the grain's colour and strength (mist.grainLight / mist.grainDark at mist.grainStrengthLight / Dark) and hides
// it where the Mist has none (Opaque, Increase Contrast): Material gives its appearance's; the lock screen gives the dark Mist's,
// since it draws the dark palette whatever the appearance (ADR-0041 S4, tests/security/lock_palette.py). Nothing here reads the
// appearance.
ShaderEffect {
    id: root

    // Uniforms of shaders/grain.frag (their names match it).
    required property color grainColor
    required property real strength
    property point origin: Qt.point(0, 0)
    property real radius: 0
    readonly property size itemSize: Qt.size(root.width, root.height)
    readonly property real tile: Tokens.mistGrainTile
    readonly property Image grain: grainTile

    fragmentShader: Qt.resolvedUrl("shaders/grain.frag.qsb")

    Image {
        id: grainTile
        visible: false
        source: Qt.resolvedUrl("textures/mist-grain.png")
        smooth: false
    }
}
