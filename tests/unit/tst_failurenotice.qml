import QtQuick
import QtTest
import "../../shell/services/FailureNotice.js" as FailureNotice

// The shell's failure notice (UI audit 2026-12-09, section 10.6; docs/specs/ui.md, States): a failed Empty Trash, Night Light
// or Bluetooth connection is said in the Feed, in written words: a title without a full stop, a body of whole sentences, never a
// tool's name or exit status, and the Settings pane a click opens when one explains.
TestCase {
    name: "FailureNotice"

    function test_everyKindIsWritten() {
        for (const kind of ["trash", "nightLight", "bluetoothConnect", "bluetoothDisconnect", "lock", "desktopUndo", "dockCopy", "hibernate", "noRoom", "dropUnread", "dropElsewhere", "dropMany", "dropRefused"]) {
            const n = FailureNotice.notice(kind, "");
            verify(n !== null, kind);
            verify(n.title !== "" && !n.title.endsWith("."), kind + ": a title without a full stop");
            verify(n.title[0] === n.title[0].toUpperCase(), kind + ": sentence case");
            verify(n.body.endsWith("."), kind + ": the body is whole sentences");
            const words = String(n.title) + " " + String(n.body);
            for (const jargon of ["ktrash", "hyprsunset", "grassfield-nightshift", "BlueZ", "bluez", "exit", "rfkill", "D-Bus", "PAM", "omarchy-apply-lock"])
                verify(words.indexOf(jargon) < 0, kind + ": no tool or protocol name: " + jargon);
            verify(words.indexOf("'") < 0, kind + ": typographic apostrophes");
        }
    }

    function test_theDeviceIsNamedAndSettingsExplains() {
        const n = FailureNotice.notice("bluetoothConnect", "Headphones");
        compare(n.title, "“Headphones” could not be connected");
        compare(n.section, "bluetooth", "a click opens Bluetooth Settings");
        compare(FailureNotice.notice("bluetoothDisconnect", "Mouse").title, "“Mouse” could not be disconnected");
        compare(FailureNotice.notice("trash", "").section, "", "no pane to open");
    }

    // Audit of 2026-12-24, T6: a lock that could not close is said, and a click repairs it. Only this notice runs something.
    function test_theLockIsRepairedByAClick() {
        compare(FailureNotice.notice("lock", "").repair, "lock");
        for (const kind of ["trash", "nightLight", "bluetoothConnect"])
            verify(FailureNotice.notice(kind, "").repair === undefined, kind);
    }

    function test_anUnknownKindSaysNothing() {
        compare(FailureNotice.notice("nope", "x"), null);
    }
}
