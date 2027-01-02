pragma Singleton
import QtQuick
import Quickshell
import Grassfield.Ui
import "FailureNotice.js" as FailureNotice

// The shell's one failure notice (UI audit 2026-12-09, section 10.6: a failed operation is said, never silent). A service whose
// operation failed calls report(kind, subject, detail): the detail (an exit status, a tool's message) goes to the journal, and
// `reported` carries the written notice (FailureNotice.js), which shell.qml posts to the Feed with Notifications.postInternal
// (postInternalAction when a Settings pane explains more). The services cannot import the Feed (it imports them).
Singleton {
    id: root

    // A written notice: what did not happen, what to do, and the Settings section a click opens ("" for none).
    // `repair`: what a click runs instead ("lock"), "" for nothing; such a notice is urgent (it shows during Calm).
    signal reported(string title, string body, string section, string repair)

    // `kind`: "trash", "nightLight", "bluetoothConnect", "bluetoothDisconnect", "emoji", "dropUnread", "lock", … (FailureNotice.notice). `subject`: the device's
    // name, or "". `detail`: what the journal gets (English, a developer's words), never shown.
    function report(kind: string, subject: string, detail: string): void {
        console.warn("grassfield-shell: " + kind + " failed" + (subject !== "" ? " (" + subject + ")" : "") + (detail !== "" ? ": " + detail : ""));
        // A name comes from outside (a file, a device, a network): nothing in it may reorder the sentence.
        const n = FailureNotice.notice(kind, DisplayName.text(subject));
        if (n === null)
            return;
        root.reported(n.title, n.body, n.section, n.repair ?? "");
    }
}
