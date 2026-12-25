import QtQuick
import QtQuick.Templates as T

// Check box (QtQuick.Templates CheckBox): a 16-pt box, accent when checked (check mark) or partially checked (minus,
// `tristate`), with the caption (`text`) on its right. The box toggles itself when clicked or on Space; `toggled()` and
// `checkStateChanged` report it. Return and Enter do not toggle: they press the default button of the sheet
// around it (ActivationKeys.handReturn).
T.CheckBox {
    id: root

    property string accessibleName: ""
    // The label's tooltip when it is cut (R-8.5). Off where the label is another program's text (the secret sheet's choice,
    // R12 review of rc14): the tooltip is drawn above the window, outside the caller's frame.
    property bool tipEnabled: true
    // Checked: the accent only while the window looks key, inside an app window (Appearance.accentShown, UI audit 2026-11-05 U17).
    readonly property bool keyLook: Appearance.accentShown(root.Window.window, root.Window.active)
    // Not key, a checked box keeps its plain look and its mark takes the text colour.
    readonly property bool accentFill: root.checkState !== Qt.Unchecked && root.keyLook

    // Whole pixels, so that the next control in a row stays on the pixel grid.
    implicitWidth: PixelGrid.snapUp(Math.max(implicitBackgroundWidth + leftInset + rightInset, implicitContentWidth + leftPadding + rightPadding), root.pixelRatio)
    implicitHeight: Math.max(Tokens.controlButtonHeight, implicitContentHeight + topPadding + bottomPadding)
    // Whole device pixels: the measured gap (5.5) would start the label between two pixels at scale 1 (it stays 5.5 at 2x).
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    leftPadding: PixelGrid.snap(Tokens.controlCheckBoxSize + Tokens.controlCheckBoxGap, root.pixelRatio)
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    Accessible.role: Accessible.CheckBox
    Accessible.name: root.accessibleName !== "" ? root.accessibleName : root.text
    // A hidden or disabled control ignores every activation path, assistive technology included.
    Accessible.onPressAction: if (root.visible && root.enabled)
        root.click()
    Accessible.onToggleAction: if (root.visible && root.enabled)
        root.click()

    // A hidden or disabled control that still holds the focus ignores its activation keys.
    Keys.onPressed: event => {
        if (!root.visible || !root.enabled) {
            if (ActivationKeys.activation(event.key))
                event.accepted = true;
            return;
        }
        // Return is the default button's of the sheet around it, never the box's.
        ActivationKeys.handReturn(root, event, null);
    }

    FocusGuard {}

    indicator: Rectangle {
        x: 0
        y: PixelGrid.snap((root.height - height) / 2, root.pixelRatio)
        width: PixelGrid.snap(Tokens.controlCheckBoxSize, root.pixelRatio)
        height: PixelGrid.snap(Tokens.controlCheckBoxSize, root.pixelRatio)
        radius: Tokens.controlCheckRadius
        color: root.accentFill ? Appearance.colors.selection : Appearance.withAlpha(Appearance.colors.fill, Appearance.fillOpacity)
        border.width: Appearance.increaseContrast || !root.accentFill ? PixelGrid.stroke(Tokens.controlBorderWidth, root.pixelRatio) : 0
        // Without the accent's fill the edge is all that says there is something to tick: 3:1 on every surface (A2, control.offEdgeOpacity).
        border.color: Appearance.withAlpha(Appearance.colors.materialBorder, root.accentFill ? Tokens.materialBorderOpacity : Tokens.controlOffEdgeOpacity)
        opacity: Appearance.dimsDisabled(root) ? Tokens.materialDisabledOpacity : 1

        Behavior on color {
            // Not while the appearance changes: the control changes with its window, in one frame (UI audit of 2026-12-12, M1).
            enabled: !Appearance.switching
            ColorAnimation {
                duration: Appearance.duration(Tokens.motionFast)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.curve
            }
        }

        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: Appearance.withAlpha(Appearance.colors.hover, root.down ? Tokens.controlPressedOpacity : Tokens.materialHoverOpacity)
            visible: root.enabled && (root.hovered || root.down)
        }

        Icon {
            followsText: false
            // Whole device pixels with the parity of the box, so the mark centres on the grid (PixelGrid, ADR-0073).
            readonly property int boxPixels: Math.round(parent.width * root.pixelRatio)
            readonly property int markPixels: Math.round((parent.width - 2 * Tokens.controlCheckMarkInset) * root.pixelRatio)
            x: (boxPixels - devicePixels) / 2 / root.pixelRatio
            y: x
            name: root.checkState === Qt.PartiallyChecked ? "minimize-glyph" : "checkmark"
            size: (markPixels - (boxPixels - markPixels) % 2) / root.pixelRatio
            color: root.accentFill ? Appearance.colors.selectionText : Appearance.colors.text
            visible: root.checkState !== Qt.Unchecked
        }

        FocusRing {
            shapeRadius: Tokens.controlCheckRadius
            visible: root.visualFocus
        }
    }

    contentItem: ElidedText {
        tipEnabled: root.tipEnabled
        textFormat: Text.PlainText
        verticalAlignment: Text.AlignVCenter
        text: root.text
        opacity: Appearance.dimsDisabled(root) ? Tokens.materialDisabledOpacity : 1
        color: Appearance.colors.text
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyMenuSize
        font.weight: Tokens.typographyMenuWeight
    }
}
