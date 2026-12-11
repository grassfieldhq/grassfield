import QtQuick

// The box of every text field (docs/design-system.md section 12.8): its fill, its fine edge and the keyboard focus ring outside
// it. TextField draws it as its background and PasswordField under its text input, so a name field and a password field side
// by side are one field style (UI audit of 2026-12-09, section 10.5: the secret sheet had two). The fill is the window paper in
// the light appearance with a fine edge, the text colour at Appearance.fillOpacity in the dark one; Increase Contrast always
// draws the edge. Display only: it holds no text and takes no input.
Rectangle {
    id: root

    // The field's corner (the control radius; SearchField's capsule, the lock face's radius 26).
    property real fieldRadius: Tokens.radiusControl
    // The fine edge, drawn in the light appearance; Increase Contrast draws it whatever this says unless `edgeShown` is false.
    property bool fieldBorder: !Appearance.dark
    // False: no edge at all, Increase Contrast included (the lock face's dark inset, which carries its own contrast).
    property bool edgeShown: true
    // The keyboard focus ring (FocusRing, outside the box) is shown.
    property bool ringShown: false
    // The field's fill: the window paper in the light appearance, the text colour at Appearance.fillOpacity in the dark one. A
    // field out of the shared form (no edge: the lock face's, which gives its own fill) reads no colour of the appearance here.
    readonly property color fieldFill: !root.edgeShown ? "transparent" : Appearance.dark ? Appearance.withAlpha(Appearance.colors.fill, Appearance.fillOpacity) : Appearance.colors.windowBackground

    radius: root.fieldRadius
    color: root.fieldFill
    border.width: root.edgeShown && (Appearance.increaseContrast || root.fieldBorder) ? Tokens.controlBorderWidth : 0
    // No colour of the appearance where no edge is drawn (the lock face's field: tests/security/lock_palette_render.sh).
    border.color: root.edgeShown ? Appearance.withAlpha(Appearance.colors.materialBorder, Tokens.materialBorderOpacity) : "transparent"

    FocusRing {
        shapeRadius: root.fieldRadius
        visible: root.ringShown
    }
}
