import QtQuick
import QtQuick.Templates as T
import Grassfield.Ui
import "MenuNav.js" as MenuNav

// A pull-down or context menu of an app window (ADR-0039 step 24: the Store's, Settings' (…) button's and Activity Monitor's
// one host): Grassfield's PopupMenu in a popup of the window, closed by Esc or a click outside, the keyboard in the menu while
// it is open. `items`: [{id, text, enabled?, checked?, destructive?, separator?}] as PopupMenu takes them; choosing one emits
// chosen(id). openAt(x, y): its top-left corner in its parent's coordinates. The focus goes back to `focusBack` when it
// closes.
T.Popup {
    id: root

    property var items: []
    property string accessibleName: ""
    property Item focusBack: null
    // Opened from the keyboard (Space, Return, a key on its button): its first row is selected, as the shell's menus do. Opened
    // with the pointer, no row is (UI audit of 2026-12-12, K9: the first row lit up under a click). The host sets it before
    // openAt; it goes back to false when the menu closes.
    property bool byKeyboard: false

    signal chosen(string id)

    function openAt(px: real, py: real): void {
        if (root.items.length === 0)
            return;
        root.x = px;
        root.y = py;
        root.open();
    }

    width: menu.width
    height: menu.height
    padding: 0
    // Inside the window whatever it was opened at.
    margins: Tokens.spacingSm
    closePolicy: T.Popup.CloseOnEscape | T.Popup.CloseOnPressOutside
    background: Item {}

    onAboutToShow: {
        menu.model = root.items;
        menu.measure();
        menu.currentIndex = root.byKeyboard ? MenuNav.first(root.items) : -1;
    }
    onOpened: menu.forceActiveFocus()
    // The focus goes back as the menu was opened: from the keyboard, with the keyboard's reason, so the button shows its ring
    // again; with the pointer, without it.
    onClosed: {
        const keyboard = root.byKeyboard;
        root.byKeyboard = false;
        if (root.focusBack && root.focusBack.visible)
            root.focusBack.forceActiveFocus(keyboard ? Qt.TabFocusReason : Qt.OtherFocusReason);
        // The popup has already given the focus back by then, without a reason: a control (its visualFocus) takes the keyboard's.
        const control = root.focusBack as T.Control;
        if (keyboard && control && control.activeFocus)
            control.focusReason = Qt.TabFocusReason;
    }

    // A Popup resizes its content item, which would replace the menu's own size bindings: the menu sits in a plain Item.
    contentItem: Item {
        implicitWidth: menu.width
        implicitHeight: menu.height

        PopupMenu {
            id: menu
            accessibleName: root.accessibleName
            // The window: submenus stay in it, and a menu taller than it scrolls.
            bounds: root.parent ? T.Overlay.overlay : null
            onActivated: item => {
                root.close();
                root.chosen(item.id);
            }
            onCloseRequested: root.close()
        }
    }
}
