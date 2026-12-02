pragma Singleton
import QtQuick

// Fraunces, the heading face of Grassfield (cahier des charges R-5.3.2, R-5.3.4; docs/design-system.md section 5; ADR-0069). The
// variable font ships inside this module (fonts/Fraunces-VF.ttf, SIL OFL 1.1, fonts/OFL.txt): every process that imports
// Grassfield.Ui loads it here, without a system-wide install. Its axes are tokens: weight `typography.headingWeight` (the clock
// `typography.clockWeight`), softness `typography.headingSoft`, wonky `typography.headingWonk` (off), and the optical size
// following the pixel size within the font's range. Headings only: never running text, menus, controls, tables, Search or the
// menu bar (R-5.3.2; Heading.qml is its one user).
QtObject {
    id: root

    property FontLoader loader: FontLoader {
        source: Qt.resolvedUrl("fonts/Fraunces-VF.ttf")
    }

    readonly property bool ready: loader.status === FontLoader.Ready
    // The family the loaded file registers ("Fraunces"), or the token's name until it has loaded.
    readonly property string family: ready ? loader.font.family : Tokens.typographyHeadingFamily

    // The axes of a heading at `pixelSize` with `weight`.
    function axes(pixelSize: real, weight: int): var {
        return {
            "wght": weight,
            "SOFT": Tokens.typographyHeadingSoft,
            "WONK": Tokens.typographyHeadingWonk,
            "opsz": Math.max(Tokens.typographyHeadingOpticalMin, Math.min(Tokens.typographyHeadingOpticalMax, pixelSize))
        };
    }
}
