import QtQuick

// The password being typed at the lock is one, whatever the display (docs/specs/security.md, "Several displays"; visual audit of January
// 2027, VQ-060). Each display's lock surface has its own field, and the compositor gives the keyboard to the surface under the pointer: once
// the pointer had crossed over, Return acted on an empty field, or sent the end of a password alone. What is typed follows the keyboard.
//
// It holds the view, never the text: the text goes from one field to the next in one step (PasswordField.moveTo), and one field alone
// holds it. Nothing here submits, clears an attempt, locks or unlocks.
QtObject {
    id: root

    // The view the keyboard was last in: the only one whose field can hold something.
    property var view: null

    // The keyboard came to this view (LockView).
    function keyboardIn(view: var): void {
        const before = root.view;
        root.view = view;
        if (before !== null && before !== view)
            before.handTyped(view);
    }

    // The view goes away with its display.
    function gone(view: var): void {
        if (root.view === view)
            root.view = null;
    }
}
