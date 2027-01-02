import QtQuick

// Highland Mist of the lock class (cahier des charges § 6.8, § 5.2, R-4.4.1; docs/design-system.md sections 4, 5 and 12.16;
// ADR-0068 lot 6), the backdrop of the lock face, shared by the lock screen (shell/security/lock/LockView.qml) and the login
// screen (packaging/greetd/ui), ADR-0071's amendment of the shared lock face. Banded (two reliefs, ADR-0040 IQ-W4 A's bands): the
// near plane from the top down to `upperY` (the bottom of the date and clock) and from `lowerY` (the top of the account column)
// down, thinning between them to the far plane, which it reaches half way: a ramp over the whole clear part, eased at both ends, so
// that no edge shows (audit of 2026-12-24, D9: ramps of 48 px drew two dark bands across the day's sky). Every text line lies on
// the near plane. Without room for the ramps (lock.scrimFeather each: a short screen, a large text scale), the whole surface is the near plane. The tint is
// the dark Mist's, its hour's over the Grassfield hills (`variant`) (the lock face draws the dark palette whatever the appearance, ADR-0041 S4, tests/security/lock_palette.py);
// the level is the Mist's: Opaque at transparency 0 (Reduce Transparency: mist.levelOpaque, over the face's own opaque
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
    // The artwork behind, in Grassfield's variant form ("evening.dark"), "" for any other picture: the Mist takes its hour's tint (owner
    // decision Q-52, ADR-0075), by the gates of every Mist (MistPhase.open), always the dark one.
    property string variant: ""
    readonly property string phase: root.variant.split(".")[0]
    readonly property color tint: MistPhase.open(MistPhase.valid(root.phase), Appearance.effectiveTransparency, Appearance.increaseContrast)
        ? MistPhase.colours(root.phase, Tokens).dark : root.colors.materialTint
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
        readonly property color near: Appearance.withAlpha(root.tint, scrim.nearAlpha)
        readonly property color far: Appearance.withAlpha(root.tint, scrim.farAlpha)
        // The grain shows at the Mist levels, not at Opaque, not with Increase Contrast.
        readonly property bool grainShown: scrim.transparency > 0 && !Appearance.increaseContrast
        readonly property real upperEdge: root.upperY / Math.max(1, height)
        readonly property real lowerEdge: root.lowerY / Math.max(1, height)
        // The least ramp; there is a far plane only with room for two of them. The ramps then take the whole clear part.
        readonly property real feather: Tokens.lockScrimFeather / Math.max(1, height)
        readonly property bool banded: lowerEdge - upperEdge > 2 * feather
        readonly property real reach: (lowerEdge - upperEdge) / 2

        // The Mist at the share t of a ramp (0 the near plane, 1 the far one): a smooth step, level at both ends.
        function ramp(t: real): color {
            return Appearance.withAlpha(root.tint, scrim.nearAlpha + (scrim.farAlpha - scrim.nearAlpha) * t * t * (3 - 2 * t));
        }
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
                position: scrim.banded ? scrim.upperEdge + scrim.reach * 0.25 : 0
                color: scrim.banded ? scrim.ramp(0.25) : scrim.near
            }
            GradientStop {
                position: scrim.banded ? scrim.upperEdge + scrim.reach * 0.5 : 0
                color: scrim.banded ? scrim.ramp(0.5) : scrim.near
            }
            GradientStop {
                position: scrim.banded ? scrim.upperEdge + scrim.reach * 0.75 : 0
                color: scrim.banded ? scrim.ramp(0.75) : scrim.near
            }
            GradientStop {
                position: scrim.banded ? scrim.upperEdge + scrim.reach : 0
                color: scrim.banded ? scrim.far : scrim.near
            }
            GradientStop {
                position: scrim.banded ? scrim.lowerEdge - scrim.reach * 0.75 : 1
                color: scrim.banded ? scrim.ramp(0.75) : scrim.near
            }
            GradientStop {
                position: scrim.banded ? scrim.lowerEdge - scrim.reach * 0.5 : 1
                color: scrim.banded ? scrim.ramp(0.5) : scrim.near
            }
            GradientStop {
                position: scrim.banded ? scrim.lowerEdge - scrim.reach * 0.25 : 1
                color: scrim.banded ? scrim.ramp(0.25) : scrim.near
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
