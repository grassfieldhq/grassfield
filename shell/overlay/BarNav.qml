import QtQuick
import qs.services

// The menu bar's keyboard mode with no menu open (popup kind "barnav"; R-8.3, docs/specs/menubar.md 2a): the bar never holds
// the keyboard, so the overlay holds it for the bar and draws nothing here; the bar draws the focus ring on the item
// (BarButton.navFocused, Popups.data.button). Left/Right (and Tab, Shift+Tab) move along every item of the bar, wrapping;
// Down, Return and Space open the item's menu or act; Esc folds a moment's In Progress capsule if one is shown, else leaves.
// The item's own name is this holder's accessible name, so a screen reader announces each item as the ring reaches it.
Item {
    id: root

    readonly property var bar: Popups.bars[Popups.screenName] ?? null
    readonly property var button: Popups.data.button ?? null
    // What a screen reader says as the ring reaches an item: the item's own name.
    readonly property string spokenName: root.button ? root.button.accessibleName : ""

    width: 0
    height: 0
    focus: true
    Accessible.role: Accessible.Button  // button-ok: the menu bar's keyboard proxy, named for each item it reaches
    Accessible.name: root.spokenName
    Accessible.focusable: true
    Accessible.focused: root.activeFocus
    Accessible.onPressAction: root.activate()

    // The item went away under the ring (a status item hidden, the output removed): nothing is left to act on. The item also goes
    // when Down, Return or Space opens its menu (Popups takes the menu's payload before its kind): what is open a turn later is
    // that menu, which stays (audit of 2026-12-25: it was closed at once, so Quick Settings never opened from the keyboard).
    onButtonChanged: {
        if (!root.button || !root.bar)
            Qt.callLater(Popups.closeLostRing);
    }

    function activate(): void {
        if (root.bar)
            root.bar.activateFocused();
        else
            Popups.close();
    }

    Keys.onPressed: event => {
        switch (event.key) {
        case Qt.Key_Left:
        case Qt.Key_Backtab:
            Popups.stepMenu(-1);
            break;
        case Qt.Key_Right:
            Popups.stepMenu(1);
            break;
        case Qt.Key_Tab:
            Popups.stepMenu((event.modifiers & Qt.ShiftModifier) ? -1 : 1);
            break;
        case Qt.Key_Down:
        case Qt.Key_Return:
        case Qt.Key_Enter:
        case Qt.Key_Space:
            root.activate();
            break;
        case Qt.Key_Escape:
            // A moment's In Progress capsule shown under the bar folds first (ADR-0074 P5); the next Esc leaves the bar.
            if (!(root.bar && root.bar.foldCapsule && root.bar.foldCapsule()))
                Popups.close();
            break;
        default:
            return;
        }
        event.accepted = true;
    }
}
