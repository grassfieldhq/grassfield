.pragma library

// What a failed operation of the shell says (UI audit 2026-12-09, section 10.6: Empty Trash, Night Light and a Bluetooth
// connection failed in silence). One notice for every such failure, posted by Failures.qml through the Feed's own path
// (Notifications.postInternal; the banner follows Calm): a title that says what did not happen, in sentence case without a full
// stop, a body that says what to do, as a sentence, and the Settings pane that explains more ("" for none; a click opens it).
// Written sentences only: the tool's exit status or message goes to the journal (Failures.report's `detail`), never here.
// Pure: tests/unit/tst_failurenotice.qml.

// {title, body, section, repair} for `kind`, or null for a kind it does not know. `subject`: what the failure is about (a device's
// name), plain text, shown between curly quotes.
function notice(kind, subject) {
    const name = String(subject || "");
    switch (kind) {
    case "desktopUndo":
        return {
            title: name !== "" ? qsTr("“%1” could not be put back").arg(name) : qsTr("The last change could not be undone"),
            body: qsTr("Its name is in use again, or it is no longer in the Trash. Nothing was changed."),
            section: ""
        };
    // Files dropped on a folder of the Dock (FolderCopies); `subject` the one that failed, "" for several.
    case "dockCopy":
        return {
            title: name !== "" ? qsTr("“%1” could not be copied").arg(name) : qsTr("Some items could not be copied"),
            body: qsTr("The folder may be full, or you may not be allowed to change it. Nothing was replaced."),
            section: ""
        };
    case "trash":
        return {title: qsTr("The Trash could not be emptied"), body: qsTr("Nothing was deleted. Try again, or empty it from Files."), section: ""};
    case "nightLight":
        return {title: qsTr("Night Light could not be changed"), body: qsTr("The screen’s colours stay as they were. Try again in a moment."), section: ""};
    case "bluetoothConnect":
        return {
            title: name !== "" ? qsTr("“%1” could not be connected").arg(name) : qsTr("The device could not be connected"),
            body: qsTr("Make sure it is on and nearby, then try again. Bluetooth Settings can pair it again."),
            section: "bluetooth"
        };
    case "bluetoothDisconnect":
        return {
            title: name !== "" ? qsTr("“%1” could not be disconnected").arg(name) : qsTr("The device could not be disconnected"),
            body: qsTr("Try again, or turn the device off."),
            section: "bluetooth"
        };
    // Urgent: it shows during Calm. The click runs the repair ("lock": Omarchy's own set-up of the lock's authentication).
    case "lock":
        return {
            title: qsTr("The screen is not locked"),
            body: qsTr("The system file that checks your password is missing, so the lock could not be opened again. Click to repair it, then lock again."),
            section: "",
            repair: "lock"
        };
    }
    return null;
}
