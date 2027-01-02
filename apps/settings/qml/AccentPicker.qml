pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// The accent colours of Settings > Appearance > Theme (docs/audits/settings-parity-2026-10-26.md § Appearance):
// one round swatch per accent, in its colour in the current appearance (the first, "Grassfield", the brand green: ADR-0040
// step 1c), the chosen one with its name under it. Each is the one swatch (Swatch, the one SwatchRow draws; UI audit of 2026-12-12, K12): the
// chosen colour in the selection ring, the pointer's on a halo of the hover ink, the keyboard focus a ring in the focus colour
// outside the selection ring. One focus stop: Left/Right (and Up/Down) move the choice. The box is the swatches with room for
// the ring; the name may reach past it.
FocusScope {
    id: root


    // The window's device pixels per logical pixel (PixelGrid, ADR-0073).
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    // [{color, name}], in the order of Accent.NAMES; the first one is Grassfield (the default).
    property var model: []
    property int currentIndex: -1
    property string accessibleName: ""

    signal chosen(int index)

    readonly property real ringPad: Tokens.settingsChoiceRingWidth + Tokens.settingsAccentRingGap
    // The room the swatches may span, the first one's left edge to the last one's right edge (0: no limit): in a narrow row
    // (fluid layout, R-8.5) the gap between swatches closes, never under spacing.xs.
    property real maxWidth: 0
    readonly property real naturalPitch: Tokens.settingsAccentSwatchSize + Tokens.settingsAccentSwatchGap
    readonly property real pitch: root.maxWidth > 0 && root.model.length > 1
        ? Math.max(Tokens.settingsAccentSwatchSize + Tokens.spacingXs, Math.min(root.naturalPitch, (root.maxWidth - Tokens.settingsAccentSwatchSize) / (root.model.length - 1)))
        : root.naturalPitch

    implicitWidth: root.model.length > 0 ? (root.model.length - 1) * root.pitch + Tokens.settingsAccentSwatchSize + 2 * root.ringPad : 0
    implicitHeight: root.ringPad + Tokens.settingsAccentSwatchSize + root.captionBaseline + Tokens.spacingXs
    // The name's baseline below the swatch: under both rings, the choice's and the keyboard's, whatever the text size.
    readonly property real captionBaseline: Math.max(Tokens.settingsAccentCaptionBaseline, Math.ceil(root.ringPad + PixelGrid.ringRoom(Tokens.controlFocusOutline, Tokens.controlFocusGap, root.pixelRatio) + PixelGrid.stroke(Tokens.appsBorderWidth, root.pixelRatio) + captionMetrics.capitalHeight))
    activeFocusOnTab: true
    // The set is a group; each swatch is its radio button, and the chosen one has the keyboard's focus for assistive technology.
    Accessible.role: Accessible.Grouping
    Accessible.name: root.accessibleName
    Accessible.description: root.currentIndex >= 0 && root.currentIndex < root.model.length ? root.model[root.currentIndex].name : ""
    Accessible.focusable: true

    FontMetrics {
        id: captionMetrics
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.settingsCaptionDetailSize
    }

    // The ring is the keyboard's: a click on a swatch draws none (docs/design-system.md section 11).
    KeyFocus {
        id: keyFocus
    }

    function step(direction: int): void {
        if (root.model.length === 0)
            return;
        const next = Math.max(0, Math.min(root.model.length - 1, (root.currentIndex < 0 ? 0 : root.currentIndex) + direction));
        if (next !== root.currentIndex)
            root.chosen(next);
    }

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Left || event.key === Qt.Key_Up) {
            root.step(-1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Right || event.key === Qt.Key_Down) {
            root.step(1);
            event.accepted = true;
        }
    }

    Repeater {
        model: root.model

        delegate: Swatch {
            id: swatch

            required property var modelData
            required property int index
            readonly property bool selected: swatch.index === root.currentIndex

            x: swatch.index * root.pitch
            y: 0
            room: root.ringPad
            size: Tokens.settingsAccentSwatchSize
            color: swatch.modelData.color
            chosen: swatch.selected
            hovered: swatchMouse.containsMouse
            focusShown: swatch.selected && keyFocus.active
            // The swatch's own vivid colour where it holds the focus ring's contrast on the window, else the accent.
            ringColor: Accent.focusRing(swatch.modelData.color, Appearance.windowFill, Appearance.colors.accent, Tokens.controlFocusRingMinContrast)
            pixelRatio: root.pixelRatio
            Accessible.role: Accessible.RadioButton
            Accessible.name: swatch.modelData.name
            Accessible.checkable: true
            Accessible.checked: swatch.selected
            Accessible.focusable: true
            Accessible.focused: swatch.selected && root.activeFocus
            Accessible.onPressAction: root.chosen(swatch.index)

            Text {
                visible: swatch.selected
                textFormat: Text.PlainText
                // Centred under its swatch, kept inside the picture row (the first and last names do not hang past it).
                x: Math.round(Math.max(root.ringPad - swatch.x, Math.min(root.width - root.ringPad - swatch.x - width, swatch.room + (swatch.size - width) / 2)))
                y: swatch.room + swatch.size + root.captionBaseline - baselineOffset
                text: swatch.modelData.name
                color: Appearance.windowSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.settingsCaptionDetailSize
            }

            MouseArea {
                id: swatchMouse
                anchors.fill: parent
                anchors.margins: swatch.room - Tokens.settingsAccentSwatchGap / 2
                hoverEnabled: true
                cursorShape: Qt.ArrowCursor
                onClicked: {
                    root.forceActiveFocus();
                    root.chosen(swatch.index);
                }
            }
        }
    }
}
