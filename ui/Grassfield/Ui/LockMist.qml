import QtQuick

// Highland Mist of the lock class (cahier des charges § 6.8, § 5.2, R-4.4.1; docs/design-system.md sections 4, 5 and 12.16;
// ADR-0068 lot 6), the backdrop of the lock face, shared by the lock screen (shell/security/lock/LockView.qml) and the login
// screen (packaging/greetd/ui), ADR-0071's amendment of the shared lock face. Banded (two reliefs, ADR-0040 IQ-W4 A's bands): the
// near plane from the top down to `upperY` (the bottom of the date and clock) and from `lowerY` (the top of the account column)
// down, the far plane between them, each edge a lock.scrimFeather ramp on the far side, so that every text line lies on the near
// plane. Without room for the far plane (a short screen, a large text scale), the whole surface is the near plane. The tint is
// the dark Mist's (the lock face draws the dark palette whatever the appearance, ADR-0041 S4, tests/security/lock_palette.py);
// the level is the Mist's: Opaque at transparency 0 (Reduce Transparency: mist.levelOpaque, 0.97, over the face's own opaque
// backdrop, never the session), else the lock class's density at the level (the far plane) and, under the text, that density
// raised to lock.mistBandAlpha (the near plane); Increase Contrast raises both (Appearance.mistRaised). Neither host binds the
// transparency slider nor the Mist level: the face draws at their defaults, or Opaque under Reduce Transparency. No blur: the
// compositor draws nothing behind a session lock, and the login screen draws the same (the Reduced profile of § 5.2, tint and
// grain kept). Display only: nothing here reaches the field, its focus or its input. The host fades it (its opacity).
Item {
    id: root

    // The dark palette, read through Appearance so that the dev-only glyph mask of the contrast run reaches it too (outside dev it
    // is Tokens.colorDark).
    readonly property var colors: Appearance.darkColors
    // The bottom of the top text band and the top of the bottom one, in this item's coordinates.
    property real upperY: 0
    property real lowerY: height

    Rectangle {
        id: scrim
        anchors.fill: parent
        readonly property real transparency: Appearance.effectiveTransparency
        readonly property real density: Appearance.mistDensity("lock", scrim.transparency, true)
        readonly property real farAlpha: Appearance.mistRaised(scrim.density, scrim.transparency)
        readonly property real nearAlpha: Appearance.mistRaised(Math.max(Tokens.lockMistBandAlpha, scrim.density), scrim.transparency)
        readonly property color near: Appearance.withAlpha(root.colors.materialTint, scrim.nearAlpha)
        readonly property color far: Appearance.withAlpha(root.colors.materialTint, scrim.farAlpha)
        // The grain shows at the Mist levels, not at Opaque, not with Increase Contrast.
        readonly property bool grainShown: scrim.transparency > 0 && !Appearance.increaseContrast
        readonly property real upperEdge: root.upperY / Math.max(1, height)
        readonly property real lowerEdge: root.lowerY / Math.max(1, height)
        readonly property real feather: Tokens.lockScrimFeather / Math.max(1, height)
        readonly property bool banded: lowerEdge - upperEdge > 2 * feather
        gradient: Gradient {
            GradientStop {
                position: 0
                color: scrim.near
            }
            GradientStop {
                position: scrim.banded ? scrim.upperEdge : 0
                color: scrim.near
            }
            GradientStop {
                position: scrim.banded ? scrim.upperEdge + scrim.feather : 0
                color: scrim.banded ? scrim.far : scrim.near
            }
            GradientStop {
                position: scrim.banded ? scrim.lowerEdge - scrim.feather : 1
                color: scrim.banded ? scrim.far : scrim.near
            }
            GradientStop {
                position: scrim.banded ? scrim.lowerEdge : 1
                color: scrim.near
            }
            GradientStop {
                position: 1
                color: scrim.near
            }
        }

        // The Mist's grain over both planes, fixed to the screen (the surface fills its output: its window's origin is the
        // screen's), in the dark Mist's colour and strength; it fades with the Mist (a child of it).
        MistGrain {
            objectName: "lockMistGrain"
            anchors.fill: parent
            visible: scrim.grainShown
            grainColor: Tokens.mistGrainDark
            strength: Tokens.mistGrainStrengthDark
        }
    }
}
