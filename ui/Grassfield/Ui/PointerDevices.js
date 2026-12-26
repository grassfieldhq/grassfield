.pragma library

// The pointing devices of a computer, from the kernel's list (/proc/bus/input/devices): Settings (which of Mouse and Trackpad it shows) and
// the shell (a trackpad that is off comes back when the last mouse goes: shell/services/Touchpad.qml). Pure; tests/unit/tst_mousetrackpad.qml.

// Linux input codes (linux/input-event-codes.h, linux/input.h).
const BTN_LEFT = 0x110;
const BTN_TOOL_PEN = 0x140;
const BTN_TOOL_FINGER = 0x145;
const REL_X = 0;
const REL_Y = 1;
const PROP_DIRECT = 1;
const PROP_POINTING_STICK = 5;
// Buses of a device one plugs in: USB, Bluetooth.
const PLUGGED_BUSES = ["0003", "0005"];

// Whether bit `n` is set in a kernel bitmap line ("e520 10000 0 0 0 0": 64-bit words, the most significant first). Read
// digit by digit: a word does not fit a JavaScript number.
function bit(words, n) {
    const word = words[words.length - 1 - Math.floor(n / 64)];
    if (word === undefined)
        return false;
    const digit = word[word.length - 1 - Math.floor((n % 64) / 4)];
    return digit !== undefined && ((parseInt(digit, 16) >> (n % 4)) & 1) === 1;
}

// {mouse, stick, touchpad}: whether a mouse is connected, whether the computer has a pointing stick and whether it has a touchpad (Settings
// shows Mouse only while a mouse is connected, Trackpad where there is one). From /proc/bus/input/devices, the pointers (a mouseN handler): a touchpad
// has a finger tool and no relative axes, and is neither a pen tablet nor a touch screen; a mouse has relative X and Y and a left
// button, is on USB or Bluetooth (the built-in ones are part of the computer) and is not a pointing stick, nor the mouse node
// of a touchpad (I2C and USB touchpads often have both, with the same identity).
function pointers(text) {
    const touchpads = [], mice = [];
    let stick = false;
    for (const block of String(text || "").split(/\n\s*\n/)) {
        const id = /^I: Bus=([0-9a-f]{4}) Vendor=([0-9a-f]{4}) Product=([0-9a-f]{4})/mi.exec(block);
        const handlers = /^H: Handlers=(.*)$/m.exec(block);
        if (!id || !handlers || !/\bmouse\d+\b/.test(handlers[1]))
            continue;
        const words = name => {
            const m = new RegExp("^B: " + name + "=([0-9a-f ]+)$", "mi").exec(block);
            return m ? m[1].trim().split(/\s+/) : [];
        };
        const key = words("KEY"), rel = words("REL"), prop = words("PROP");
        const identity = id[1] + ":" + id[2].toLowerCase() + ":" + id[3].toLowerCase();
        const relative = bit(rel, REL_X) && bit(rel, REL_Y);
        if (bit(key, BTN_TOOL_FINGER) && !relative && !bit(key, BTN_TOOL_PEN) && !bit(prop, PROP_DIRECT))
            touchpads.push(identity);
        else if (relative && bit(prop, PROP_POINTING_STICK))
            stick = true;
        else if (relative && bit(key, BTN_LEFT) && PLUGGED_BUSES.indexOf(id[1]) >= 0)
            mice.push(identity);
    }
    return {mouse: mice.some(m => touchpads.indexOf(m) < 0), stick: stick, touchpad: touchpads.length > 0};
}
