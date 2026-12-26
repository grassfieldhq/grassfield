.pragma library

// The keys that activate a control (press a button, toggle a box, open a pop-up). One list for every control, so that a hidden
// or disabled control that still holds the focus swallows exactly the keys the Qt templates would act on: a key missing
// from one control's own list (Qt.Key_Select was) lets the template click it.
// `activation(key)` is true for Space, Return, Enter and Select; `navigation(key)` for the arrows a group or a list moves by.

var ACTIVATION = [0x20, 0x01000004, 0x01000005, 0x01010000]; // Space, Return, Enter, Select (Qt.Key_*)
var ARROWS = [0x01000012, 0x01000013, 0x01000014, 0x01000015]; // Left, Up, Right, Down

function activation(key) {
    return ACTIVATION.indexOf(key) >= 0;
}

// Return and Enter are the default button's of the surface around a check box, a radio button or a switch, never theirs (Space is;
// docs/specs/system-dialogs.md, common rule 3). The platform theme of a real session lists them among the keys that press a
// button, so a Qt template would take them: the control takes the key first (true: it did) and hands it to the nearest ancestor
// that answers its surface's keys, `handleKey(key, autoRepeat)` returning true when it took it (Sheet, the dialogs).
// `otherwise`: called when no surface did (Toggle flips itself on a page; nothing when left out).
function handReturn(control, event, otherwise) {
    if (event.key !== 0x01000004 && event.key !== 0x01000005)
        return false;
    event.accepted = true;
    for (let p = control.parent; p; p = p.parent) {
        if (typeof p.handleKey === "function" && p.handleKey(event.key, event.isAutoRepeat))
            return true;
    }
    if (otherwise)
        otherwise();
    return true;
}

// Keys a hidden or disabled control never swallows, whatever it holds: Tab and Backtab move the focus on, Escape reaches the
// dialog around it (the keyboard is never trapped).
var PROPAGATING = [0x01000001, 0x01000002, 0x01000000]; // Tab, Backtab, Escape

function propagates(key) {
    return PROPAGATING.indexOf(key) >= 0;
}

function navigation(key) {
    return ARROWS.indexOf(key) >= 0;
}
