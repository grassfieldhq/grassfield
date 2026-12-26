.pragma library

// What a sheet says and offers for one of KIO's questions in Files (ADR-0035 D-12 a; docs/specs/system-dialogs.md
// section 9): `request` is FilesApp.prompts.current ({id, kind, ...}, src/kioprompts.cpp). Returns the sheet's texts and
// buttons, each button with the id the reply carries ({button: id}, KioPromptLogic maps it to KIO's answer):
// {title, message, confirmText, confirmId, destructive, showCancel, cancelText, cancelId, returnCancels, extras: [{id, text, destructive}],
// applyToAll}. Pure: tests/unit/tst_fileskiosheets.qml.

// "An older item named “X” already exists": the destination older or newer than the item moved or copied.
function age(request) {
    const src = request.srcModified ? new Date(request.srcModified).getTime() : NaN;
    const dest = request.destModified ? new Date(request.destModified).getTime() : NaN;
    if (isNaN(src) || isNaN(dest) || src === dest)
        return "";
    return dest < src ? "older" : "newer";
}

function conflict(request) {
    const name = request.name;
    if (request.resume)
        return resumable(request);
    const merge = request.merge === true;
    // Of a whole pasted folder, the question may be about one far below it: the folder is named.
    const folder = request.folder || "";
    let title;
    if (merge)
        title = folder !== "" ? qsTr("“%2” already has a folder named “%1”.").arg(name).arg(folder) : qsTr("A folder named “%1” already exists in this location.").arg(name);
    else
        title = folder !== "" ? qsTr("“%2” already has an item named “%1”.").arg(name).arg(folder) : qsTr("An item named “%1” already exists in this location.").arg(name);

    let message;
    if (merge && request.replace)
        message = request.mode === "move" ? qsTr("Do you want to merge it with the one you’re moving? Items with the same name are asked about one by one.") : qsTr("Do you want to merge it with the one you’re copying? Items with the same name are asked about one by one.");
    else if (!request.replace)
        message = qsTr("Do you want to keep both items?");
    else if (request.keepBoth)
        message = request.mode === "move" ? qsTr("Do you want to keep both, or replace it with the one you’re moving?") : qsTr("Do you want to keep both, or replace it with the one you’re copying?");
    else
        message = request.mode === "move" ? qsTr("Do you want to replace it with the one you’re moving?") : qsTr("Do you want to replace it with the one you’re copying?");
    // What Replace does to the one in the way: the Trash keeps it where there is one, and Undo puts it back.
    if (request.replace && !merge)
        message += " " + (request.kept === true ? qsTr("The replaced item goes to the Trash.") : qsTr("The replaced item can’t be recovered."));

    // The default button never loses anything (common rule 3; ADR-0035 Q18 as amended on 2026-12-24): Merge for a folder onto a
    // folder (the items inside are asked about one by one, by this rule), else Keep Both, else Skip. Replace stays one click away,
    // drawn as the destructive choice; where it is the only way on (one item, no other name possible), Return stops.
    const extras = [];
    let confirmText;
    let confirmId;
    let onlyReplace = false;
    if (merge && request.replace) {
        confirmText = qsTr("Merge");
        confirmId = "replace";
        if (request.keepBoth)
            extras.push({id: "keepBoth", text: qsTr("Keep Both")});
    } else if (request.replace && !request.keepBoth && !request.skip) {
        confirmText = qsTr("Replace");
        confirmId = "replace";
        onlyReplace = true;
    } else {
        confirmText = request.keepBoth ? qsTr("Keep Both") : qsTr("Skip");
        confirmId = request.keepBoth ? "keepBoth" : "skip";
        if (request.replace)
            extras.push({id: "replace", text: qsTr("Replace"), destructive: true});
    }
    if (request.skip && confirmId !== "skip")
        extras.push({id: "skip", text: qsTr("Skip")});
    return {
        title: title,
        message: message,
        confirmText: confirmText,
        confirmId: confirmId,
        destructive: onlyReplace,
        showCancel: true,
        cancelText: qsTr("Stop"),
        cancelId: "stop",
        returnCancels: onlyReplace,
        extras: extras,
        applyToAll: request.applyToAll === true,
        versions: merge ? [] : versions(request)
    };
}

// The two items a name is disputed between, with what tells them apart: when each was changed, and its size. The names of the
// dates are the list's. [] when nothing is known of either.
function versions(request) {
    const facts = (when, size) => [when || "", size || ""].filter(s => s !== "").join(" – ");
    const there = facts(request.destWhen, request.destSizeText);
    const coming = facts(request.srcWhen, request.srcSizeText);
    if (there === "" && coming === "")
        return [];
    const order = age(request); // of the one that is there
    const mark = (text, newer) => newer ? qsTr("%1 (newer)").arg(text) : text;
    return [
        {label: mark(qsTr("Already there"), order === "newer"), detail: there, icon: request.icon || ""},
        {label: mark(request.mode === "move" ? qsTr("The one you’re moving") : qsTr("The one you’re copying"), order === "older"), detail: coming, icon: request.icon || ""}
    ];
}

// Part of the item is already there: a copy that stopped part way (KIO's FileCopyJob asks Resume / Overwrite / Cancel).
function resumable(request) {
    const extras = [];
    if (request.replace)
        extras.push({id: "replace", text: qsTr("Start Over"), destructive: true});
    return {
        title: qsTr("Part of “%1” is already in this location.").arg(request.name),
        message: qsTr("An earlier copy of it stopped before the end. Do you want to resume it where it stopped?"),
        confirmText: qsTr("Resume"),
        confirmId: "resume",
        destructive: false,
        showCancel: true,
        cancelText: qsTr("Stop"),
        cancelId: "stop",
        returnCancels: false,
        extras: extras,
        applyToAll: request.applyToAll === true
    };
}

// An item the operation can't handle (KIO's SkipDialog): Try Again (or Rename, for characters the destination refuses),
// Stop, and Skip when there are other items; one item that can't be retried has OK only (it stops).
function skip(request) {
    const extras = [];
    let confirmText;
    let confirmId;
    let showCancel = true;
    let message = request.text || "";
    if (request.rename) {
        confirmText = qsTr("Rename");
        confirmId = "rename";
    } else if (request.retry) {
        confirmText = qsTr("Try Again");
        confirmId = "retry";
    } else if (request.skip) {
        confirmText = qsTr("Skip");
        confirmId = "skip";
    } else {
        confirmText = qsTr("OK");
        confirmId = "stop";
        showCancel = false;
    }
    if (request.skip && confirmId !== "skip")
        extras.push({id: "skip", text: qsTr("Skip")});
    if (request.details)
        extras.push({id: "details", text: qsTr("Show Details")});
    return {
        title: request.title ? request.title : qsTr("The operation can’t be completed."),
        message: message,
        confirmText: confirmText,
        confirmId: confirmId,
        destructive: false,
        showCancel: showCancel,
        cancelText: qsTr("Stop"),
        cancelId: "stop",
        returnCancels: false,
        extras: extras,
        applyToAll: request.applyToAll === true
    };
}

// A permanent deletion KIO asks about (Files asks for its own before it starts them).
function deletion(request) {
    const one = request.count === 1;
    const name = request.name;
    let title;
    let message = qsTr("You can’t undo this action.");
    let confirmText = qsTr("Delete");
    let destructive = true;
    switch (request.type) {
    case "emptyTrash":
        title = qsTr("Are you sure you want to permanently erase the items in the Trash?");
        confirmText = qsTr("Empty Trash");
        break;
    case "trash":
        title = one ? qsTr("Do you want to move “%1” to the Trash?").arg(name) : qsTr("Do you want to move these %n items to the Trash?", "", request.count);
        message = "";
        confirmText = qsTr("Move to Trash");
        destructive = false;
        break;
    case "trashFull":
        title = one ? qsTr("“%1” can’t be moved to the Trash because the Trash is full.").arg(name) : qsTr("These %n items can’t be moved to the Trash because the Trash is full.", "", request.count);
        message = one ? qsTr("Do you want to delete it immediately? You can’t undo this action.") : qsTr("Do you want to delete them immediately? You can’t undo this action.");
        break;
    case "noTrash":
        title = one ? qsTr("“%1” can’t be moved to the Trash.").arg(name) : qsTr("These %n items can’t be moved to the Trash.", "", request.count);
        message = one ? qsTr("Do you want to delete it immediately? You can’t undo this action.") : qsTr("Do you want to delete them immediately? You can’t undo this action.");
        break;
    default:
        title = one ? qsTr("Are you sure you want to delete “%1”?").arg(name) : qsTr("Are you sure you want to delete these %n items?", "", request.count);
        break;
    }
    return {
        title: title,
        message: message,
        confirmText: confirmText,
        confirmId: "delete",
        destructive: destructive,
        showCancel: true,
        cancelText: qsTr("Cancel"),
        cancelId: "cancel",
        // A deletion is never the default (common rule 3): Return cancels.
        returnCancels: destructive,
        extras: [],
        applyToAll: false
    };
}

// A message box of a KIO worker: its text, its buttons. Esc gives Cancel, or the secondary action where there is no
// Cancel (KMessageBox's two-action questions).
function message(request) {
    const extras = [];
    let cancelText = qsTr("Cancel");
    let cancelId = "cancel";
    let showCancel = true;
    if (request.okOnly) {
        showCancel = false;
    } else if (request.cancel) {
        if (request.secondary)
            extras.push({id: "secondary", text: request.secondary});
    } else if (request.secondary) {
        cancelText = request.secondary;
        cancelId = "secondary";
    } else {
        showCancel = false;
    }
    if (request.details)
        extras.push({id: "details", text: qsTr("Show Details")});
    return {
        title: request.title || request.text,
        message: request.title ? request.text : "",
        confirmText: request.okOnly ? qsTr("OK") : (request.primary || qsTr("Continue")),
        confirmId: request.okOnly ? "ok" : "primary",
        destructive: request.warning === true && !request.okOnly,
        showCancel: showCancel,
        cancelText: cancelText,
        cancelId: cancelId,
        // A warning's action is never the default (common rule 3; KDE's own box defaults to Cancel): Return gives Cancel,
        // or the secondary action where there is no Cancel (an sftp host key that changed: "Connect Anyway" is not Return).
        returnCancels: request.warning === true && !request.okOnly && showCancel,
        extras: extras,
        applyToAll: false
    };
}

// A server whose certificate KIO's worker can't verify: Cancel is the default (Return and Esc); Continue accepts it for
// 30 minutes (KIO's "Current Session only"), or for good when "Always trust" (shown with the certificate) is ticked.
function certificate(request) {
    return {
        title: qsTr("Files can’t verify the identity of the server “%1”.").arg(request.host),
        message: qsTr("Its certificate isn’t valid: someone could be pretending to be “%1” to read what you send. Do you want to connect anyway?").arg(request.host),
        confirmText: qsTr("Continue"),
        confirmId: "continue",
        destructive: false,
        showCancel: true,
        cancelText: qsTr("Cancel"),
        cancelId: "cancel",
        returnCancels: true,
        extras: [{id: "certificate", text: qsTr("Show Certificate")}],
        applyToAll: false
    };
}

function notice(request) {
    return {
        title: request.title,
        message: request.text,
        confirmText: qsTr("OK"),
        confirmId: "ok",
        destructive: false,
        showCancel: false,
        cancelText: qsTr("Cancel"),
        cancelId: "ok",
        returnCancels: false,
        extras: request.details ? [{id: "details", text: qsTr("Show Details")}] : [],
        applyToAll: false
    };
}

// Files' own questions about the Trash and about Undo: one thing to agree to, or Cancel.
function agree(title, message, button, id, destructive) {
    return {
        title: title,
        message: message,
        confirmText: button,
        confirmId: id,
        destructive: destructive,
        showCancel: true,
        cancelText: qsTr("Cancel"),
        cancelId: "cancel",
        returnCancels: destructive,
        extras: [],
        applyToAll: false
    };
}

// Put Back, and the folder it was in is gone.
function folderGone(request) {
    const one = request.count === 1;
    return agree(qsTr("The folder “%1” isn’t there any more.").arg(request.folder),
                 one ? qsTr("“%1” was in this folder, in “%2”. Make the folder again and put it back there?").arg(request.name).arg(request.inside)
                     : qsTr("These items were in this folder, in “%1”. Make the folder again and put them back there?").arg(request.inside),
                 qsTr("Make the Folder"), "make", false);
}

// A double click on a document of the Trash.
function inTrash(request) {
    const one = request.count === 1;
    const title = one ? qsTr("“%1” is in the Trash.").arg(request.name) : qsTr("These %n items are in the Trash.", "", request.count);
    const message = request.folder ? qsTr("Its folder “%1” is in the Trash too. Put the folder back in its place to open the document?").arg(request.folder)
                                   : one ? qsTr("Put it back in its place to open it? What you change in the Trash is erased with it.")
                                         : qsTr("Put them back in their places to open them? What you change in the Trash is erased with it.");
    return agree(title, message, qsTr("Put Back and Open"), "open", false);
}

// Undo of a copy that replaced an item nothing kept (a server, a disk without room).
function undoLoses(request) {
    const one = request.count === 1;
    return agree(one ? qsTr("Undo can’t bring back the “%1” that was replaced.").arg(request.name) : qsTr("Undo can’t bring back the %n items that were replaced.", "", request.count),
                 qsTr("It would only delete the copy, and nothing would be left of either one."), qsTr("Delete the Copy"), "undo", true);
}

// A document whose type has no application (KIO's Open With question; ADR-0035 5c-3): Finder's alert. Choose Application…
// (the default) opens the Choose Application panel; Search the Store (Finder's App Store button, offered when Grassfield
// Store is there: request.store) opens the Store on the apps that open this type; Cancel and Esc open nothing.
function noApplication(request) {
    return {
        title: qsTr("There is no application set to open the document “%1”.").arg(request.name),
        message: request.store ? qsTr("Search Grassfield Store for an app that opens it, or choose an application on this computer.")
                               : qsTr("Choose an application on this computer to open it."),
        confirmText: qsTr("Choose Application…"),
        confirmId: "choose",
        destructive: false,
        showCancel: true,
        cancelText: qsTr("Cancel"),
        cancelId: "cancel",
        returnCancels: false,
        extras: request.store ? [{id: "store", text: qsTr("Search the Store")}] : [],
        applyToAll: false
    };
}

// The Gatekeeper sheet before Files runs a program for the first time (FilesApp::requestRun, Open With > Terminal; ADR-0011
// amendment 2026-11-08), or before an application opens a downloaded program or script (Open With, FilesApp::openWithChecked):
// request {name, what: "app"|"script", downloaded, host, allowRun, copy, handler, nameUntrusted}. Where it came from (the host
// a browser recorded), that its name may not show what it is (right-to-left text or a bidi mark, written out by DisplayName),
// what Open does (allow it to run, copy it to the Applications folder, open it with that application). Return and Esc cancel:
// running is never the default answer.
function openProgram(request) {
    const name = request.name;
    const script = request.what === "script";
    const handler = request.handler || "";
    let title;
    if (handler !== "" && script)
        title = request.downloaded ? qsTr("“%1” is a script downloaded from the Internet. Are you sure you want to open it with %2?").arg(name).arg(handler)
                                   : qsTr("Are you sure you want to open “%1” with %2?").arg(name).arg(handler);
    else if (handler !== "")
        title = request.downloaded ? qsTr("“%1” is an app downloaded from the Internet. Are you sure you want to open it with %2?").arg(name).arg(handler)
                                   : qsTr("Are you sure you want to open “%1” with %2?").arg(name).arg(handler);
    else if (script)
        title = request.downloaded ? qsTr("“%1” is a script downloaded from the Internet. Are you sure you want to run it in Terminal?").arg(name)
                                   : qsTr("Are you sure you want to run “%1” in Terminal?").arg(name);
    else
        title = request.downloaded ? qsTr("“%1” is an app downloaded from the Internet. Are you sure you want to open it?").arg(name)
                                   : qsTr("Are you sure you want to open “%1”?").arg(name);
    const lines = [];
    if (request.downloaded && request.host)
        lines.push(script ? qsTr("This script was downloaded from %1.").arg(request.host) : qsTr("This app was downloaded from %1.").arg(request.host));
    if (request.nameUntrusted)
        lines.push(qsTr("Its name contains right-to-left text, which can change the way it is shown: it may not be what its name suggests."));
    if (request.copy)
        lines.push(qsTr("It can’t run from this location: it will be copied to your Applications folder and opened from there."));
    else if (request.allowRun)
        lines.push(qsTr("Opening it allows it to run on this computer."));
    return {
        title: title,
        message: lines.join(" "),
        confirmText: handler !== "" ? qsTr("Open with %1").arg(handler) : request.copy ? qsTr("Copy and Open") : script ? qsTr("Run") : qsTr("Open"),
        confirmId: "open",
        destructive: false,
        showCancel: true,
        cancelText: qsTr("Cancel"),
        cancelId: "cancel",
        returnCancels: true,
        extras: [],
        applyToAll: false
    };
}

// A Windows or Java program (FilesApp::explainForeign, Open With): request {name, platform: "windows"|"java", handler, downloaded,
// host, nameUntrusted}.
// It never runs by opening; when an application on this computer opens it (Wine or Bottles, Java), "Open with …" runs it, and
// Return and Esc cancel. Without one, the sheet only explains (OK).
function foreignProgram(request) {
    const windows = request.platform === "windows";
    const name = request.name;
    const handler = request.handler || "";
    const lines = [];
    if (handler !== "")
        lines.push(windows ? qsTr("%1 can open “%2”. Open it only if you trust where it came from.").arg(handler).arg(name)
                           : qsTr("Java can open “%1”. Open it only if you trust where it came from.").arg(name));
    else
        lines.push(windows ? qsTr("“%1” can’t be opened on this computer.").arg(name)
                           : qsTr("Java isn’t installed on this computer, so “%1” can’t be opened.").arg(name));
    if (request.downloaded && request.host)
        lines.push(qsTr("This file was downloaded from %1.").arg(request.host));
    if (request.nameUntrusted)
        lines.push(qsTr("Its name contains right-to-left text, which can change the way it is shown: it may not be what its name suggests."));
    return {
        title: windows ? qsTr("This file is a program for Windows; it doesn’t work directly on Linux.") : qsTr("This file is a Java program."),
        message: lines.join(" "),
        confirmText: handler !== "" ? qsTr("Open with %1").arg(handler) : qsTr("OK"),
        confirmId: handler !== "" ? "open" : "ok",
        destructive: false,
        showCancel: handler !== "",
        cancelText: qsTr("Cancel"),
        cancelId: handler !== "" ? "cancel" : "ok",
        returnCancels: handler !== "",
        extras: [],
        applyToAll: false
    };
}

// A disk image or installer of another system's app (.dmg, .pkg; FilesApp::explainForeign): request {name, store}. Nothing here
// runs it; Search the Store (when Grassfield Store is there) looks for an app for this computer under the file's name.
function foreignApp(request) {
    return {
        title: qsTr("This file contains an app made for another operating system, which can’t work on Linux."),
        message: request.store ? qsTr("Look in the Store for an app for Linux that does the same thing.")
                               : qsTr("Look for a version of “%1” made for Linux.").arg(request.name),
        confirmText: qsTr("OK"),
        confirmId: "ok",
        destructive: false,
        showCancel: false,
        cancelText: qsTr("Cancel"),
        cancelId: "ok",
        returnCancels: false,
        extras: request.store ? [{id: "store", text: qsTr("Search the Store")}] : [],
        applyToAll: false
    };
}

// The sheet for `request`, or null for none (no question, or a kind this version doesn't know: it stops the operation).
function sheet(request) {
    if (!request || request.id === undefined)
        return null;
    switch (request.kind) {
    case "conflict":
        return conflict(request);
    case "skip":
        return skip(request);
    case "delete":
        return deletion(request);
    case "message":
        return message(request);
    case "certificate":
        return certificate(request);
    case "notice":
        return notice(request);
    case "folderGone":
        return folderGone(request);
    case "inTrash":
        return inTrash(request);
    case "undoLoses":
        return undoLoses(request);
    case "noApplication":
        return noApplication(request);
    case "openProgram":
        return openProgram(request);
    case "foreignProgram":
        return foreignProgram(request);
    case "foreignApp":
        return foreignApp(request);
    }
    return null;
}

// The certificate chain's lines for the sheet's details: per certificate, who it names, who issued it, its validity, its
// fingerprint and the problems found. `formatDate` formats a date for the user (FilesApp's locale).
function chainLines(chain, formatDate) {
    const lines = [];
    for (let i = 0; i < (chain || []).length; ++i) {
        const c = chain[i];
        if (i > 0)
            lines.push("");
        if (c.readable) {
            lines.push(c.subject !== "" ? c.subject : qsTr("Unnamed certificate"));
            lines.push(qsTr("Issued by: %1").arg(c.issuer));
            lines.push(qsTr("Valid from %1 to %2").arg(formatDate(c.validFrom)).arg(formatDate(c.validUntil)));
            lines.push(qsTr("SHA-256: %1").arg(c.sha256));
        } else {
            lines.push(qsTr("A certificate that can’t be read"));
        }
        for (const p of c.problems || [])
            lines.push("• " + p);
    }
    return lines;
}
