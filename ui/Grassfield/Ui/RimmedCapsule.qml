pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window

// A capsule of an app window's chrome: the toolbar's groups (back / forward, the view group, a search capsule, a tool group)
// and the sidebar's search field, in every app (Settings, the Store, Files, Preview, Activity, Screenshot). Grassfield's
// toolbar has one grammar (docs/design-system.md section 12.9; the UI audit of 2026-12-09, section 8.2: six apps drew six
// toolbars, Files' capsules lifted by a shadow were another system's glass toolbar): a group is a flat capsule of the window
// capsule's family, white at `toolbar.capsuleFillOpacity` (the dark appearance: `toolbar.capsuleFillOpacityDark`) with a
// hairline in the text colour at `toolbar.capsuleRimOpacity`, as tall as the window capsule so the two align along the
// toolbar; no shadow, no lift, no blur.
//  - a field (`field: true`, the sidebar search) is a flat tinted fill with no hairline.
// Increase Contrast draws the control outline of every shared control.
Rectangle {
    id: root

    // A field is the sidebar's flat tinted search field; everything else is a toolbar group.
    property bool field: false
    property real fillOpacity: root.field ? Tokens.toolbarFieldFillOpacity : Tokens.toolbarCapsuleFillOpacity
    readonly property real hairline: 1 / Math.max(1, Screen.devicePixelRatio)
    readonly property real fillAlpha: root.field ? (Appearance.dark ? Tokens.toolbarFieldFillOpacityDark : root.fillOpacity)
        : (Appearance.dark ? Tokens.toolbarCapsuleFillOpacityDark : root.fillOpacity)
    // Kept for hosts that reserve room round a capsule: a flat capsule needs none.
    readonly property int shadowMargin: 0

    radius: height / 2
    // A field tints the window with the text colour; a group is white (the knob colour) in both appearances.
    color: Appearance.withAlpha(root.field ? Appearance.colors.text : Appearance.colors.knob, root.fillAlpha)
    border.width: Appearance.increaseContrast ? Tokens.controlBorderWidth : (root.field ? 0 : root.hairline)
    border.color: Appearance.increaseContrast ? Appearance.withAlpha(Appearance.colors.materialBorder, Tokens.materialBorderOpacity)
                                              : Appearance.withAlpha(Appearance.colors.text, Tokens.toolbarCapsuleRimOpacity)
}
