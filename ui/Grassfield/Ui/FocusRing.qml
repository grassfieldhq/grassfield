import QtQuick

// The one keyboard focus ring of every Grassfield control: Tokens.controlFocusOutline (3 px) outside the control's
// shape, Tokens.controlFocusGap (2 px) off it, the gap showing the surface (docs/design-system.md section 11), in the focus
// ring colour (accent, or the text colour where the accent does not hold 3:1 against the material).
// Put it inside a control and show it with `visible: root.visualFocus` (keyboard focus only: never after a click) or, for text fields, `root.activeFocus`; it fills the
// control and grows outwards, so the control's own geometry never changes. `shapeRadius` is the control's corner radius.
Rectangle {
    property real shapeRadius: Tokens.radiusControl
    // The ring's colour: the focus ring colour, or what a host on a backdrop of its own gives (the login screen's foot over the
    // lock face's Mist: the white of lock.focusRingOpacity, the lock face's one ring, 3:1 over any wallpaper).
    property color ringColor: Appearance.focusRingColor

    // How far the ring's outer edge is from the control's: the gap, then the ring.
    readonly property real outset: Tokens.controlFocusOutline + Tokens.controlFocusGap

    anchors.fill: parent
    anchors.margins: -outset
    // Concentric with the control's corner: the shape's outline offset by the outset.
    radius: shapeRadius + outset
    color: "transparent"
    border.width: Tokens.controlFocusOutline
    border.color: ringColor
    opacity: Tokens.controlFocusOutlineOpacity
    // Not a target of the pointer: the control under it keeps every click.
    enabled: false
    Accessible.ignored: true
}
