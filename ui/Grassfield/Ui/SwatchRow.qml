pragma ComponentBehavior: Bound
import QtQuick

// The one row of colour swatches (UI audit of 2026-12-12, K12: three swatch rings for one role, and a hover drawn as the
// selection): the colour tags of Grassfield Files and the menus' tag rows, the colour well's presets, Screenshot's colours.
// Every swatch is Grassfield.Ui's Swatch, which Settings' accent picker draws too, so a swatch has one form everywhere:
// - the chosen colour of a choice (`exclusive`: one value, a radio group) wears the one selection ring (SelectionRing) outside
//   its disc, concentric with it; in a row of tags (not exclusive) each swatch shows its state (0 off, 1 some, 2 on) with a mark
//   on the disc, the check or the dash;
// - the pointer's swatch, and the menu's keyboard cursor in a tag row, lie on a halo of the hover ink (a fill, never a ring), at
//   once under the pointer and fading out when it goes (owner decision Q-46);
// - the keyboard's swatch, while the row has the focus from the keyboard, wears the focus ring (FocusRing) outside it.
// A caption under the row names the marked swatch (`captionShown`); when the row is disabled it shows `caption` (the reason).
// model: [{color, name, state}]. chosen(index) on a click, or on Return/Space for the current swatch.
// Keyboard (when it has the focus itself; PopupMenu drives currentIndex for its swatch rows): Left/Right move.
FocusScope {
    id: root


    // The window's device pixels per logical pixel (PixelGrid, ADR-0073).
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    property var model: []
    property int currentIndex: -1
    property int hoveredIndex: -1
    // Shown when nothing is hovered or current; when disabled, the reason.
    property string caption: ""
    property string accessibleName: ""
    // One value (a radio group: the chosen colour, state 2, wears the selection ring), or tags with their states.
    property bool exclusive: false
    // The disc's diameter.
    property real swatchSize: Tokens.menuSwatchSize
    // The caption under the row (a tool bar's row of colours has none).
    property bool captionShown: true
    // The room round each disc: the selection ring's in a choice, the halo's in a row of tags.
    readonly property real ringRoom: root.exclusive ? PixelGrid.stroke(Tokens.selectionRingWidth, root.pixelRatio) + PixelGrid.stroke(Tokens.selectionRingGap, root.pixelRatio) : Tokens.menuSwatchRing

    signal chosen(int index)
    // The pointer entered a swatch (a host menu moves its keyboard cursor there).
    signal hoveredSwatch(int index)

    readonly property int markedIndex: root.hoveredIndex >= 0 ? root.hoveredIndex : root.currentIndex
    readonly property string captionText: !root.enabled || root.markedIndex < 0 || root.markedIndex >= root.model.length ? root.caption : root.model[root.markedIndex].name

    implicitWidth: Math.max(row.implicitWidth, root.captionShown ? label.implicitWidth : 0) + 2 * Tokens.menuItemPadding
    implicitHeight: root.captionShown ? row.implicitHeight + label.implicitHeight + 3 * Tokens.spacingXs : row.implicitHeight + 2 * Tokens.spacingXs
    Accessible.role: root.exclusive ? Accessible.RadioButton : Accessible.Grouping
    Accessible.name: root.accessibleName
    Accessible.description: root.enabled ? "" : root.caption

    // The row takes the focus: the ring starts on the chosen swatch (state 2), else on the first one, so the focus is
    // always visible (a custom colour selects no swatch).
    onActiveFocusChanged: {
        if (!root.activeFocus || !root.enabled || root.currentIndex >= 0 || root.model.length === 0)
            return;
        let start = 0;
        for (let i = 0; i < root.model.length; i++) {
            if ((root.model[i].state ?? 0) === 2) {
                start = i;
                break;
            }
        }
        root.currentIndex = start;
    }

    Keys.onPressed: event => {
        const n = root.model.length;
        // A hidden or disabled row picks nothing; the activation keys and the arrows it still holds the focus for are swallowed
        // (Tab, Backtab and Escape are not).
        if (!root.visible || !root.enabled) {
            event.accepted = ActivationKeys.activation(event.key) || ActivationKeys.navigation(event.key);
            return;
        }
        if (n === 0)
            return;
        if (event.key === Qt.Key_Left) {
            root.currentIndex = root.currentIndex <= 0 ? n - 1 : root.currentIndex - 1;
            event.accepted = true;
        } else if (event.key === Qt.Key_Right) {
            root.currentIndex = (root.currentIndex + 1) % n;
            event.accepted = true;
        } else if (ActivationKeys.activation(event.key) && root.currentIndex >= 0) {
            root.chosen(root.currentIndex);
            event.accepted = true;
        }
    }

    FocusGuard {}

    // The keyboard's focus, not a pointer's (the focus ring is for the keyboard only).
    KeyFocus {
        id: keyFocus
    }

    Row {
        id: row
        x: Tokens.menuItemPadding
        y: Tokens.spacingXs
        spacing: Tokens.menuSwatchGap

        Repeater {
            model: root.model

            delegate: Swatch {
                id: swatch

                required property var modelData
                required property int index

                objectName: "swatch_" + (swatch.modelData.id ?? swatch.index)
                color: swatch.modelData.color
                size: root.swatchSize
                room: root.ringRoom
                mark: root.exclusive ? 0 : (swatch.modelData.state ?? 0)
                chosen: root.exclusive && (swatch.modelData.state ?? 0) === 2
                hovered: root.enabled && root.markedIndex === swatch.index
                focusShown: root.enabled && keyFocus.active && root.currentIndex === swatch.index
                dimmed: !root.enabled
                pixelRatio: root.pixelRatio
                Accessible.role: root.exclusive ? Accessible.RadioButton : Accessible.CheckBox
                Accessible.name: swatch.modelData.name
                Accessible.checkable: true
                Accessible.checked: (swatch.modelData.state ?? 0) === 2
                // The keyboard stays on the row (or on the menu around it): the swatch the keys reached is said through this state.
                Accessible.focusable: true
                Accessible.focused: root.enabled && root.currentIndex === swatch.index
                Accessible.onPressAction: if (root.enabled) root.chosen(swatch.index)

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: root.enabled
                    onEntered: {
                        root.hoveredIndex = swatch.index;
                        root.hoveredSwatch(swatch.index);
                    }
                    onExited: {
                        if (root.hoveredIndex === swatch.index)
                            root.hoveredIndex = -1;
                    }
                    onClicked: root.chosen(swatch.index)
                }
            }
        }
    }

    ElidedText {
        id: label
        visible: root.captionShown
        textFormat: Text.PlainText
        x: Tokens.menuItemPadding
        y: row.y + row.height + Tokens.spacingXs
        width: root.width - 2 * Tokens.menuItemPadding
        text: root.captionText
        color: Appearance.colors.textSecondary
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyCaptionSize
        font.letterSpacing: Appearance.tracking(Tokens.typographyCaptionSize)
    }
}
