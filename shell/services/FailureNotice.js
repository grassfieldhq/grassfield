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
    // The desktop's own operations (audit of 2026-12-25, S1-13: they failed without a word).
    case "desktopTrash":
        return {
            title: name !== "" ? qsTr("“%1” could not be moved to the Trash").arg(name) : qsTr("The items could not be moved to the Trash"),
            body: qsTr("It is still where it was. It may belong to someone else, or its disk may have no Trash."),
            section: ""
        };
    case "desktopMove":
    case "desktopCopy":
        return {
            title: kind === "desktopMove" ? (name !== "" ? qsTr("“%1” could not be moved").arg(name) : qsTr("Some items could not be moved"))
                : (name !== "" ? qsTr("“%1” could not be copied").arg(name) : qsTr("Some items could not be copied")),
            body: qsTr("The disk may be full, or an item of that name is already there. Nothing was replaced."),
            section: ""
        };
    case "desktopFolder":
        return {title: qsTr("The folder could not be created"), body: qsTr("The disk may be full, or the desktop’s folder may not be yours to change."), section: ""};
    case "desktopLink":
        return {title: qsTr("No link to “%1” could be made").arg(name), body: qsTr("The disk may be full, or it may not take links."), section: ""};
    case "desktopArchive":
        return {title: name !== "" ? qsTr("“%1” could not be compressed").arg(name) : qsTr("The items could not be compressed"), body: qsTr("The disk may be full, or an item may not be yours to read."), section: ""};
    case "desktopPaste":
        return {title: qsTr("What you copied could not be pasted"), body: qsTr("Copy it again, then paste it while its app is still open."), section: ""};
    case "desktopOpen":
        return {title: qsTr("“%1” could not be opened").arg(name), body: qsTr("No app may be set for it. Right-click it and choose Open With."), section: ""};
    case "driveEject":
        return {title: qsTr("“%1” can’t be taken out yet").arg(name), body: qsTr("One of its files is still in use. Close the app that uses it, then eject it again."), section: ""};
    // Emoji & Characters (audit A4-41): no window took the glyph.
    case "emoji":
        return {title: qsTr("“%1” could not be inserted").arg(name), body: qsTr("The app did not take it. Click where you type, then choose it again."), section: ""};
    // Files dropped on a folder of the Dock (FolderCopies); `subject` the one that failed, "" for several.
    case "dockCopy":
        return {
            title: name !== "" ? qsTr("“%1” could not be copied").arg(name) : qsTr("Some items could not be copied"),
            body: qsTr("The folder may be full, or you may not be allowed to change it. Nothing was replaced."),
            section: ""
        };
    case "hibernate":
        return {title: qsTr("The computer could not hibernate"), body: qsTr("Nothing was lost. Close a few large apps and try again, or choose Sleep."), section: ""};
    // What was let go on the Dock, the desktop or the menu bar could not be read: its app did not say in time which files they are.
    case "dropUnread":
        return {title: qsTr("The file could not be dropped"), body: qsTr("It is still where it was. Drag it again."), section: ""};
    // What was let go is no file of this computer (a web address, a picture of a page).
    case "dropElsewhere":
        return {title: qsTr("Only files on this computer can be dropped here"), body: qsTr("Save it first, then drag the file."), section: ""};
    // Several files let go on José before it was known how many they are.
    case "dropMany":
        return {title: qsTr("José takes one file at a time"), body: qsTr("Drop only the one you want to ask about."), section: ""};
    // Files let go on an app's tile before their types were known; `subject` the app.
    case "dropRefused":
        return {title: qsTr("“%1” does not open files of this kind").arg(name), body: qsTr("Nothing was changed. In Files, right-click one and choose Open With."), section: ""};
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
    // The session's temporary folder (memory) is full: said by ShellHealth, once while it lasts (stability audit of 2026-12-30, ST-C02).
    case "noRoom":
        return {title: qsTr("No room left for the session’s temporary files"), body: qsTr("Some apps may stop working. Quit the apps you do not need, or restart the computer."), section: ""};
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
