pragma ComponentBehavior: Bound
import qs.platform
import qs.lib
import qs.store
import qs.services
import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import Grassfield.Ui
import "IconsLogic.js" as Logic
import "../dock/DockModel.js" as DockModel // layering-exception: GF-087

// The desktop folder as a model (one instance, owned by DesktopIcons), the persisted icon slots, and every file operation of the desktop
// icons (docs/specs/desktop.md). Nothing here touches a file unless a function below is called by an
// explicit user action; every operation is one argv (gio / cp / wl-copy), never a shell string.
// Folder: $GRASSFIELD_DESKTOP_DIR, else (dev) <state>/desktop-sandbox so a dev shell never reads the
// real desktop, else `xdg-user-dir DESKTOP`, else ~/Desktop.
// Slots: desktop-icons.json in $GRASSFIELD_STATE_HOME (dev) or $XDG_STATE_HOME/grassfield, mode 0600
// in a 0700 directory, written atomically, keyed by file name; names that no longer exist are pruned.
Scope {
    id: root

    readonly property string home: Quickshell.env("HOME")
    readonly property string stateDir: Mode.stateDir
    readonly property string positionsPath: stateDir + "/desktop-icons.json"

    // Resolved desktop folder ("" until known).
    property string dir: ""
    // [{name, path, isDir, size, modified}] in name order, "" entries never.
    property var entries: []
    readonly property var names: entries.map(e => e.name)
    // The memory sticks and external drives in use (IconsLogic.withMount): [{key, path, label, device}]; their icons stand beside the
    // files', under their mount point as a name (IconsLogic.isVolume). No file operation of the desktop acts on them.
    property var volumes: []
    readonly property var shownVolumes: Settings.desktopShowVolumes ? volumes : []
    // {name: {col, row}}; the view assigns slots, the singleton persists them.
    property var positions: ({})
    property bool positionsLoaded: false
    // The first complete listing of the resolved folder is in `entries` (never true for the placeholder folder or a listing
    // still running); false again while the folder changes.
    property bool entriesListed: false
    onDirChanged: entriesListed = false
    // A name to select and rename as soon as it shows up (after New Folder).
    property string pendingRename: ""
    // Names with an operation in flight: never pruned meanwhile.
    property var busy: []
    // New Folder passes over at most this many names that turn out to exist.
    readonly property int newFolderRetries: 3
    property var releasing: []

    signal renameWanted(string name)
    // New Folder could not create the folder (no rename will follow).
    signal newFolderFailed
    // An accepted rename that the file system refused (the view shows it inline).
    signal renameFailed(string name, string reason)

    // ---- desktop folder ------------------------------------------------------------------------

    function resolve(): void {
        const override = Mode.devValue("DESKTOP_DIR");
        if (override) {
            settle(Logic.desktopDir(override, "", home));
            return;
        }
        if (Mode.dev) {
            // Never the real desktop in a development session.
            settle(stateDir + "/desktop-sandbox");
            return;
        }
        xdg.running = true;
    }

    // The folder is made before it is listed: the folder model never reads again one that was not there (audit of 2026-12-25: on a new
    // account ~/Desktop does not exist, so a new folder on the desktop was made and never shown). One that cannot be made is listed
    // all the same (nothing shows, as before).
    function settle(path: string): void {
        folderMaker.target = path;
        folderMaker.command = ["mkdir", "-p", "--", path];
        folderMaker.running = true;
    }

    Process {
        id: folderMaker
        property string target: ""
        onRunningChanged: {
            if (!running && folderMaker.target !== "")
                root.dir = folderMaker.target;
        }
    }

    // The folder went away while the session runs (deleted, renamed) and was made again, by the desktop's own New Folder among others:
    // the model must be told. Asked when a name the desktop made did not show up (releaseTimer); the icons stay meanwhile (rebuild).
    property bool rereading: false
    function reread(): void {
        root.rereading = true;
        Qt.callLater(() => root.rereading = false);
    }

    function path(name: string): string {
        return dir + "/" + name;
    }

    // ---- operations (explicit user actions only) -------------------------------------------------

    // `env`: extra environment of the process (the isolated app homes of a dev session for "open").
    function run(argv: var, label: string, done: var, env: var): void {
        const p = runner.createObject(root, {
            command: argv,
            label: label,
            done: done ? done : null,
            environment: env ? env : ({})
        }) as Process;
        p.running = true;
    }

    function markBusy(name: string): void {
        busy = busy.concat([name]);
    }

    // The name stays protected from pruning until the folder model has had time to report the file.
    function unmarkBusy(name: string): void {
        releasing = releasing.concat([name]);
        releaseTimer.restart();
    }

    // ---- undo (audit of 2026-12-24: a rename or a Move to Trash on the desktop could not be taken back) ----
    // The last changes made here that can be taken back (IconsLogic.recorded), for Ctrl+Z and the desktop's menu; in memory, each once it
    // succeeded. An undo is never recorded itself.
    readonly property int undoMax: 20
    property var changes: []
    readonly property var lastChange: changes.length > 0 ? changes[changes.length - 1] : null

    function record(change: var): void {
        changes = Logic.recorded(changes, change, undoMax);
    }

    // Takes the last change back: the old name again, the items out of the Trash, or what was made to the Trash. Nothing is ever
    // replaced: a name taken since refuses it, and the person is told.
    function undo(): void {
        const change = lastChange;
        if (change === null)
            return;
        changes = changes.slice(0, -1);
        if (change.kind === "rename") {
            if (takenNames().indexOf(change.to) < 0 || renameTo(change.to, change.from, false) !== "")
                Failures.report("desktopUndo", change.from, "the name is taken or the item is gone");
        } else if (change.kind === "move") {
            // Each item goes back where it was, never over one that took its name since.
            transfer(change.items.map(m => ({from: m.to, to: m.from})), true, (made, refused) => {
                if (refused.length > 0)
                    Failures.report("desktopUndo", Logic.baseName(refused[0].to), "move back failed for " + refused.length);
            });
        } else if (change.kind === "trash") {
            const cmd = (Mode.devValue("FILES_CMD") || "grassfield-files").split(" ").filter(w => w !== "");
            run(cmd.concat(["--put-back", "--"]).concat(change.paths), "put back", ok => {
                Trash.refresh();
                if (!ok)
                    Failures.report("desktopUndo", Logic.baseName(change.paths[0]), "put back failed");
            }, Apps.openEnvironment());
        } else if (change.kind === "made") {
            moveToTrash(change.names.filter(n => takenNames().indexOf(n) >= 0).map(n => path(n)), false);
        }
    }

    // Move files to the trash. `paths` are absolute. A real session runs Files' own operation (`grassfield-files --trash`,
    // ADR-0022): KIO's trash, which keeps KIO's record of the Trash and tells the open Trash windows at once (gio trash did
    // neither; audit 2026-11-30, 3.2). In a dev session the trash is the isolated one under .dev/apps-home (XDG_DATA_HOME of
    // Apps.openEnvironment(), where the Dock's dev Trash looks), never the owner's (ADR-0011): gio trash there, as the dev
    // build of Files keeps its own isolated homes.
    function trash(paths: var): void {
        moveToTrash(paths, true);
    }

    function moveToTrash(paths: var, undoable: bool): void {
        const list = paths.filter(p => typeof p === "string" && p.startsWith("/"));
        if (list.length === 0)
            return;
        const argv = Mode.dev ? ["gio", "trash", "--"] : ["grassfield-files", "--trash", "--"];
        run(argv.concat(list), "trash", ok => {
            if (!ok)
                Failures.report("desktopTrash", list.length === 1 ? Logic.baseName(list[0]) : "", "the Trash refused " + list.length + " item(s)");
            else if (undoable)
                record({kind: "trash", paths: list});
            Trash.refresh();
        }, Apps.openEnvironment());
    }

    // Copies or moves (`move`) each {from, to} of `items` (absolute paths), never over an item that is there (--update=none-fail) nor
    // into a folder of that name; then done(the items made, the items refused).
    function transfer(items: var, move: bool, done: var): void {
        const made = [];
        const refused = [];
        const argv = move ? ["mv", "--update=none-fail", "--no-target-directory", "--"] : ["cp", "-a", "--update=none-fail", "--no-target-directory", "--"];
        for (const item of items) {
            run(argv.concat([item.from, item.to]), move ? "move" : "copy", ok => {
                (ok ? made : refused).push(item);
                if (made.length + refused.length === items.length)
                    done(made, refused);
            });
        }
    }

    // What a copy or a move did: one change for Undo, one notice for what it could not do.
    function settleTransfer(made: var, refused: var, move: bool): void {
        if (made.length > 0 && move)
            record({kind: "move", items: made});
        if (refused.length > 0)
            Failures.report(move ? "desktopMove" : "desktopCopy", refused.length === 1 ? Logic.baseName(refused[0].from) : "", refused.length + " item(s) refused");
    }

    // Returns "" when started, else the validation reason (see IconsLogic.validateName). Never overwrites: a name held by
    // an operation still running counts as taken (takenNames), and one the listing does not show (a hidden file, a file
    // made since the last listing) makes the command fail instead, as in importPaths.
    function rename(name: string, next: string): string {
        return renameTo(name, next, true);
    }

    function renameTo(name: string, next: string, undoable: bool): string {
        const why = Logic.validateName(next, name, takenNames());
        if (why !== "")
            return why;
        positions = Logic.renamed(positions, name, next);
        scheduleSave();
        markBusy(next);
        // mv with --update=none-fail and --no-target-directory never replaces an existing name nor moves into a folder of
        // that name (gio move does both); the paths are absolute and follow "--", so a name starting with "-" is no option.
        run(["mv", "--update=none-fail", "--no-target-directory", "--", path(name), path(next)], "rename", ok => {
            if (!ok) {
                positions = Logic.renamed(positions, next, name);
                renameFailed(name, "failed");
            } else if (undoable) {
                record({kind: "rename", from: name, to: next});
            }
            unmarkBusy(next);
            scheduleSave();
        });
        return "";
    }

    // Create "untitled folder" (numbered when taken) and ask the view to rename it. The listing can lag behind the
    // folder (a second New Folder before the first is listed, a folder made elsewhere): names still busy count as
    // taken, and a name that turns out to exist is passed over for the next number (bounded).
    function newFolder(): void {
        createFolder(names.concat(busy), 0);
    }

    function createFolder(taken: var, attempt: int): void {
        const name = Logic.uniqueName(qsTr("untitled folder"), taken);
        pendingRename = name;
        markBusy(name);
        run(["gio", "mkdir", "-p", path(name)], "mkdir", ok => {
            unmarkBusy(name);
            if (ok) {
                record({kind: "made", what: "folder", names: [name]});
                return;
            }
            if (attempt < root.newFolderRetries) {
                createFolder(taken.concat([name]), attempt + 1);
                return;
            }
            pendingRename = "";
            Failures.report("desktopFolder", "", "mkdir failed");
            newFolderFailed();
        });
    }

    // Copy (or move, with `move`) files into the desktop folder under unclaimed names; never overwrites. A name is
    // unclaimed when neither a listed item nor a copy or move still running holds it (takenNames); a hidden file the
    // listing does not show makes the command fail instead (--update=none-fail), and the source
    // stays. What could not be copied or moved is said (Failures). `onMoved(name)` runs for each move that succeeded. Returns the names the files will have.
    function importPaths(paths: var, move: bool, onMoved: var): var {
        const taken = takenNames();
        const added = [];
        const items = [];
        for (const raw of paths) {
            if (typeof raw !== "string")
                continue;
            // An absolute path without "." or ".." segments (a clipboard's "/a/b/.." would move a into the desktop's
            // parent), trailing slashes dropped.
            const src = raw.replace(/\/+$/, "");
            if (!src.startsWith("/") || src.split("/").some(part => part === "." || part === ".."))
                continue;
            if (Logic.dirName(src) === dir)
                continue;
            if (src === dir || dir.startsWith(src + "/"))
                continue;
            const name = Logic.uniqueName(Logic.baseName(src), taken);
            taken.push(name);
            added.push(name);
            markBusy(name);
            items.push({from: src, to: path(name)});
        }
        // mv moves folders across file systems and, with --update=none-fail and --no-target-directory, never replaces
        // an existing name nor moves into a folder of that name (gio move does both); cp -a copies folders.
        transfer(items, move, (made, refused) => {
            items.forEach(m => unmarkBusy(Logic.baseName(m.to)));
            const names = made.map(m => Logic.baseName(m.to));
            if (made.length > 0 && !move)
                record({kind: "made", what: "paste", names: names});
            settleTransfer(made, refused, move);
            if (onMoved)
                names.forEach(n => onMoved(n));
        });
        return added;
    }

    // Copy (or move, with `move`) files into the desktop folder `folder` (a drop on a folder icon; audit 10.6): each one
    // under its own name inside it, never over an item of that name: when the folder already has one, the person is asked whether to
    // keep both (the new one numbered). A source that is the folder itself, or holds it, is skipped. Returns how many were taken.
    function importInto(folder: string, paths: var, move: bool): int {
        if (!isDir(folder))
            return 0;
        const target = path(folder);
        const items = [];
        for (const raw of paths) {
            if (typeof raw !== "string")
                continue;
            const src = raw.replace(/\/+$/, "");
            if (!src.startsWith("/") || src.split("/").some(part => part === "." || part === ".."))
                continue;
            if (src === target || target.startsWith(src + "/") || Logic.dirName(src) === target)
                continue;
            items.push({from: src, to: target + "/" + Logic.baseName(src)});
        }
        if (items.length === 0)
            return 0;
        // The names the folder holds, hidden ones included; a list that could not be read leaves every item to the command's own guard.
        const lister = listing.createObject(root, {
            command: ["find", target + "/", "-mindepth", "1", "-maxdepth", "1", "-printf", "%f\\0"],
            done: held => {
                const clash = items.filter(m => Logic.taken(held, Logic.baseName(m.to)));
                const free = items.filter(m => clash.indexOf(m) < 0);
                const go = list => transfer(list, move, (made, refused) => settleTransfer(made, refused, move));
                if (free.length > 0)
                    go(free);
                if (clash.length === 0)
                    return;
                const names = held.concat(free.map(m => Logic.baseName(m.to)));
                root.clashed = () => go(clash.map(m => {
                    const name = Logic.uniqueName(Logic.baseName(m.to), names);
                    names.push(name);
                    return {from: m.from, to: target + "/" + name};
                }));
                Popups.confirm(clash.length === 1 ? qsTr("“%1” already has an item named “%2”").arg(folder).arg(DisplayName.text(Logic.baseName(clash[0].to)))
                    : qsTr("“%1” already has items with %n of these names", "", clash.length).arg(folder),
                    qsTr("Nothing is replaced. With Keep Both, a number is added to the new name."), qsTr("Keep Both"), "desktopkeepboth", {}, false);
            }
        }) as Process;
        lister.running = true;
        return items.length;
    }

    // What Keep Both runs (importInto), asked by the confirmation (DesktopState.confirmed, Power.run).
    property var clashed: null

    Connections {
        target: DesktopState

        function onConfirmed(action: string): void {
            if (action === "desktopkeepboth") {
                const go = root.clashed;
                root.clashed = null;
                if (go)
                    go();
            } else if (action === "desktoplauncher") {
                root.startAsked();
            }
        }

        // Files of the desktop dropped on the Dock's Trash: the desktop's own move, so that Undo takes it back.
        function onTrashRequested(paths: var): void {
            root.trash(paths);
        }
    }

    Component {
        id: listing

        Process {
            id: lister
            property var done: null
            stdout: StdioCollector {
                onStreamFinished: {
                    const done = lister.done;
                    lister.destroy();
                    done(text.split("\0").filter(n => n !== ""));
                }
            }
        }
    }

    // Open a file with its default application, a drive in Files. A launcher (.desktop) that runs what an installed app runs starts that
    // app; any other is shown to the person with the command it runs before its first start, and again when it changed
    // (IconsLogic.launcherVerdict); one that starts nothing opens as text.
    function open(name: string): void {
        if (Logic.isVolume(name)) {
            Apps.whenScopeKnown(() => root.run(Apps.scoped(Apps.folderAware(["gio", "open", name])), "open", null, Apps.openEnvironment()));
            return;
        }
        const p = path(name);
        if (Logic.isLauncher(name)) {
            (launcherRead.createObject(root, {name: name}) as Process).running = true;
            return;
        }
        Apps.whenScopeKnown(() => root.run(Apps.scoped(Apps.folderAware(["gio", "open", p])), "open", ok => {
                if (!ok)
                    Failures.report("desktopOpen", name, "gio open failed");
            }, Apps.openEnvironment()));
        follow(name);
    }

    // ---- launchers (.desktop files on the desktop) ----
    // One reading of the file (IconsLogic.parseLauncher) gives what is drawn, what the question shows and what is started: the words of the
    // command, started as they were shown, never the file handed to another program that would read it again.
    // What the person allowed (IconsLogic.launcherKey), in desktop-launchers.json beside the slots, at most launcherMax.
    readonly property int launcherMax: 200
    property var allowedLaunchers: []
    // That file was read, or there is none: the desktop draws its launchers after it (DesktopIcon).
    property bool launchersRead: false
    // The launcher being asked about: {name, launcher}.
    property var askedLauncher: null

    function parsedLauncher(name: string, text: string): var {
        return Logic.parseLauncher(text, {locale: Qt.locale().name, path: path(name), home: home});
    }

    // How a launcher is drawn, {label, icon}: as the installed app it stands for, or as it says when the person allowed it. Any other is a
    // file like the others: its own name, and the icon of a program (`icon` "" for one that starts nothing: its type's).
    function launcherLook(name: string, text: string): var {
        const launcher = parsedLauncher(name, text);
        const entry = Apps.lookup(Logic.splitExt(name).base);
        switch (Logic.launcherVerdict(launcher, entry ? entry.execString : "", allowedLaunchers)) {
        case "app":
            return {label: entry.name !== "" ? entry.name : name, icon: entry.icon !== "" ? entry.icon : Logic.PROGRAM_ICON};
        case "start":
            return {label: launcher.name !== "" ? launcher.name : name, icon: launcher.icon !== "" ? launcher.icon : Logic.PROGRAM_ICON};
        case "ask":
            return {label: name, icon: Logic.PROGRAM_ICON};
        }
        return {label: name, icon: ""};
    }

    Component {
        id: launcherRead

        Process {
            id: reader
            property string name: ""
            command: ["python3", "-I", Quickshell.shellPath("desktop/read-launcher.py"), root.path(reader.name)]
            stdout: StdioCollector {
                onStreamFinished: {
                    const name = reader.name;
                    reader.destroy();
                    root.openLauncher(name, text);
                }
            }
        }
    }

    // `read`: the answer of read-launcher.py, {text, downloaded, site}; "" for a file it does not read (too long, not a regular file).
    function openLauncher(name: string, read: string): void {
        if (read === "") {
            openAsText(path(name));
            return;
        }
        const file = JSON.parse(read);
        const launcher = parsedLauncher(name, file.text);
        const entry = Apps.lookup(Logic.splitExt(name).base);
        switch (Logic.launcherVerdict(launcher, entry ? entry.execString : "", allowedLaunchers)) {
        case "app":
            Apps.launch(entry);
            break;
        case "start":
            startLauncher(name, launcher);
            break;
        case "ask":
            askedLauncher = {name: name, launcher: launcher};
            Popups.confirm(qsTr("Open “%1”?").arg(DisplayName.text(name)), launcherQuestion(launcher, file).join("\n\n"), qsTranslate("DesktopFiles", "Open"), "desktoplauncher", {}, true);
            break;
        default:
            openAsText(path(name));
        }
    }

    function launcherQuestion(launcher: var, file: var): var {
        const command = Logic.commandText(launcher.command, DisplayName.text);
        const lines = [launcher.terminal ? qsTr("This shortcut starts a program in the Terminal: %1").arg(command) : qsTr("This shortcut starts a program: %1").arg(command)];
        if (launcher.folder !== "")
            lines.push(qsTr("The program works in the folder “%1”.").arg(DisplayName.text(launcher.folder)));
        // The browsers' mark on what they download, which Files keeps on what an archive held: said as Files says it.
        if (file.site !== "")
            lines.push(qsTr("This file was downloaded from %1.").arg(file.site));
        else if (file.downloaded)
            lines.push(qsTr("This file was downloaded from the Internet."));
        return lines.concat([qsTr("Open it only if you know where it comes from. You are asked once.")]);
    }

    // The person said yes: remembered, and what they were shown is started, whatever became of the file meanwhile.
    function startAsked(): void {
        const asked = askedLauncher;
        askedLauncher = null;
        if (asked === null)
            return;
        const key = Logic.launcherKey(asked.launcher);
        allowedLaunchers = allowedLaunchers.filter(k => k !== key).concat([key]).slice(-launcherMax);
        launcherFile.write(JSON.stringify({version: 2, allowed: allowedLaunchers}, null, 2) + "\n");
        startLauncher(asked.name, asked.launcher);
    }

    function startLauncher(name: string, launcher: var): void {
        run(["sh", "-c", "command -v -- \"$1\" > /dev/null", "sh", launcher.command[0]], "find a launcher's program", found => {
            if (found)
                Apps.startDetached((launcher.terminal ? ["xdg-terminal-exec"] : []).concat(launcher.command), launcher.folder !== "" ? launcher.folder : home);
            else
                Failures.report("desktopOpen", name, "the program the launcher names is not there");
        });
    }

    StateFile {
        id: launcherFile
        onLoaded: {
            try {
                const doc = JSON.parse(launcherFile.text());
                if (doc.version === 2 && Array.isArray(doc.allowed))
                    root.allowedLaunchers = doc.allowed.filter(k => typeof k === "string").slice(-root.launcherMax);
            } catch (e) {
                root.allowedLaunchers = [];
            }
            root.launchersRead = true;
        }
        onLoadFailed: root.launchersRead = true
    }

    // The window that is already open and shows the file comes forward with the keyboard (IconsLogic.followStep). A new window needs
    // nothing: it gets the keyboard as it opens, and the desktop without it ends the following.
    property var following: null
    function follow(name: string): void {
        following = Logic.extension(name) === "" ? null : {
            name: name,
            steps: 0,
            lost: 0,
            found: false
        };
    }

    Timer {
        interval: Logic.FOLLOW_STEP_MS
        repeat: true
        running: root.following !== null
        onTriggered: {
            const windows = (Compositor.toplevels ? Compositor.toplevels.values : []).filter(t => !Compositor.isMinimized(t));
            const at = Logic.titleIndexFor(windows.map(t => t.title), root.following.name);
            const step = Logic.followStep(root.following, DesktopState.holdsKeyboard, at);
            root.following = step.action === "wait" || step.action === "letGo" ? step.state : null;
            if (step.action === "letGo")
                DesktopState.letGoRequested();
            else if (step.action === "show")
                Compositor.focusWindow(Compositor.addressOf(windows[at]));
        }
    }

    function openAsText(p: string): void {
        textEditor.target = p;
        textEditor.running = true;
    }

    // Copy file URIs to the clipboard (text/uri-list).
    function copy(paths: var): void {
        if (paths.length === 0)
            return;
        run(["wl-copy", "--type", "text/uri-list", Logic.uriList(paths)], "copy to clipboard", null);
    }

    // Files on the clipboard (local paths of a text/uri-list), read when the desktop menu opens (refreshClipboard).
    property var clipboardPaths: []
    // The clipboard's files were cut (Files' Cut, or another file manager's): Paste moves them (IconsLogic.parseClipboardProbe).
    property bool clipboardCut: false
    // The clipboard's uri list as it was read (IconsLogic.parseClipboardProbe): emptied after a move only if unchanged.
    property string clipboardUriText: ""
    // A clipboard with no files but a picture or a text ("image", "text", else ""): Paste makes a file of it.
    property string clipboardContent: ""
    // Ctrl+V: paste as soon as the clipboard has been read.
    property bool pasteAfterRead: false

    function refreshClipboard(): void {
        checkListing();
        if (clipboardProbe.running)
            return;
        clipboardProbe.running = true;
    }

    function pasteFromClipboard(): void {
        pasteAfterRead = true;
        refreshClipboard();
    }

    // Paste Item(s): copies of the clipboard's files on the desktop, under unclaimed names (never overwrites); an item
    // that already lives on the desktop gets a "copy" next to it, so nothing is replaced. Cut items are moved here instead, as
    // Files' Paste moves them, and the cut is forgotten once one of them has moved; the clipboard is emptied then only if
    // it still holds that very list (anything copied while a slow move ran stays). An item already on the desktop stays
    // where it is; a cut where nothing moved keeps the clipboard.
    function paste(): var {
        if (clipboardContent !== "")
            return pasteContent(clipboardContent);
        if (clipboardCut) {
            let forgotten = false;
            const expected = clipboardUriText;
            return importPaths(clipboardPaths, true, () => {
                if (forgotten)
                    return;
                forgotten = true;
                clipboardCut = false;
                clipboardPaths = [];
                clipboardUriText = "";
                if (expected !== "")
                    (clipboardCheck.createObject(root, {expected: expected}) as Process).running = true;
            });
        }
        const here = clipboardPaths.filter(p => Logic.dirName(p) === dir).map(p => Logic.baseName(p)).filter(n => names.indexOf(n) >= 0);
        return importPaths(clipboardPaths, false, null).concat(duplicate(here));
    }

    // Paste of a picture or a text copied in an app (audit of 2026-12-25: nothing happened, and nothing said so): a new file on the
    // desktop, named after what it is, its name ready to be typed over. `set -C`: never over an item that is there.
    function pasteContent(kind: string): var {
        const name = Logic.uniqueName(kind === "image" ? qsTr("Pasted picture") + ".png" : qsTr("Pasted text") + ".txt", takenNames());
        markBusy(name);
        pendingRename = name;
        run(["sh", "-c", "set -C; umask 077; if [ \"$2\" = image ]; then exec wl-paste --no-newline --type image/png > \"$1\"; fi; exec wl-paste --no-newline --type text > \"$1\"",
            "sh", path(name), kind], "paste", ok => {
            unmarkBusy(name);
            if (ok) {
                record({kind: "made", what: "paste", names: [name]});
                return;
            }
            pendingRename = "";
            Failures.report("desktopPaste", "", "wl-paste or the write failed");
        });
        return [name];
    }

    // Get Info: Grassfield Files' Get Info window of each path (one card for a file wherever it is shown). A dev session runs the dev build
    // (GRASSFIELD_FILES_CMD) with the isolated environment.
    function showInfo(paths: var): void {
        const list = paths.filter(p => typeof p === "string" && p.startsWith("/"));
        if (list.length === 0)
            return;
        const cmd = (Mode.devValue("FILES_CMD") || "grassfield-files").split(" ").filter(w => w !== "");
        const argv = cmd.concat(["--info", "--"]).concat(list);
        Apps.whenScopeKnown(() => Quickshell.execDetached({
                "command": Apps.scoped(argv),
                "environment": Apps.launchEnvironment()
            }));
    }

    // The names a new item may not take: listed ones and those of operations still in flight.
    function takenNames(): var {
        return names.concat(busy);
    }

    // The folders among the items ({name: true}): a desktop grouped by kind asks this of every item (GF-RQ-205).
    readonly property var folderNames: {
        const out = {};
        for (const e of entries) {
            if (e.isDir)
                Logic.put(out, e.name, true);
        }
        return out;
    }

    function isDir(name: string): bool {
        return Logic.placed(folderNames, name);
    }

    // Duplicate: "Report copy.pdf" next to each item (cp -a, never overwrites).
    function duplicate(itemNames: var): var {
        const taken = takenNames();
        const added = [];
        for (const name of itemNames) {
            // The words of Files' own Duplicate and Make Link, in the person's language: the name stays on the disk.
            const copy = Logic.copyName(name, taken, isDir(name), qsTr("copy"));
            taken.push(copy);
            added.push(copy);
            markBusy(copy);
            run(["cp", "-a", "--update=none-fail", "--no-target-directory", "--", path(name), path(copy)], "duplicate", ok => {
                unmarkBusy(copy);
                if (ok)
                    record({kind: "made", what: "copy", names: [copy]});
                else
                    Failures.report("desktopCopy", name, "duplicate failed");
            });
        }
        return added;
    }

    // Make Link: "Report.pdf link", a symbolic link to the item (cahier R-4.8.5: Alias -> Lien / Link).
    function makeAlias(itemNames: var): var {
        const taken = takenNames();
        const added = [];
        for (const name of itemNames) {
            const alias = Logic.aliasName(name, taken, qsTr("%1 link"));
            taken.push(alias);
            added.push(alias);
            markBusy(alias);
            run(["ln", "-s", "--", path(name), path(alias)], "make alias", ok => {
                unmarkBusy(alias);
                if (ok)
                    record({kind: "made", what: "link", names: [alias]});
                else
                    Failures.report("desktopLink", name, "ln failed");
            });
        }
        return added;
    }

    // Compress: one zip archive of the items ("Report.pdf.zip", or "Archive.zip" for several), named after what it holds. Names are
    // given as ./name so that none is read as an option.
    function compress(itemNames: var): string {
        if (itemNames.length === 0)
            return "";
        const archive = Logic.archiveName(itemNames, takenNames(), qsTr("Archive.zip"));
        markBusy(archive);
        run(["bsdtar", "-a", "-cf", path(archive), "-C", dir].concat(itemNames.map(n => "./" + n)), "compress", ok => {
            unmarkBusy(archive);
            if (ok)
                record({kind: "made", what: "archive", names: [archive]});
            else
                Failures.report("desktopArchive", itemNames.length === 1 ? itemNames[0] : "", "bsdtar failed");
        });
        return archive;
    }

    // The creation date of every item ({name: seconds}), read when the kept order is by it (IconsView.readCreated).
    property var created: ({})
    function readCreated(): void {
        readMeta(meta => {
            const out = {};
            for (const n of Object.keys(meta))
                Logic.put(out, n, meta[n].created);
            created = out;
        });
    }

    // Clean Up By: the metadata of every item ({name: {isDir, size, modified, created}}), then `done(meta)`.
    property var statDone: null

    function readMeta(done: var): void {
        if (statProbe.running || dir === "")
            return;
        statDone = done;
        statProbe.command = ["stat", "-c", "%F|%s|%Y|%W|%n", "--"].concat(names.map(n => path(n)));
        statProbe.running = true;
    }

    // Open With ▸ of the selection: the apps that open every selected item, the default handler first (read when the
    // icon menu opens). `openWithResolved` keeps the real types for the launch. One lookup at a time: a newer selection
    // waits (only the latest) and an older answer is dropped, never shown for another selection.
    // openWithReady is false while the answer for the last selection is on its way: the menu shows the row all the same, waiting.
    property var openWithApps: []
    property bool openWithReady: true
    property var openWithPaths: []
    property var openWithResolved: ({})
    property var openWithPending: null

    function resolveOpenWith(paths: var): void {
        openWithApps = [];
        openWithPaths = [];
        openWithReady = paths.length === 0 || paths.length > 32;
        if (openWithReady)
            return;
        if (typeProbe.running || defaultProbe.running) {
            openWithPending = paths.slice();
            return;
        }
        startOpenWith(paths);
    }

    function startOpenWith(paths: var): void {
        openWithPaths = paths.slice();
        openWithResolved = {};
        typeProbe.command = ["timeout", "10", "sh", Quickshell.shellPath("dock/file-types.sh")].concat(openWithPaths);
        typeProbe.running = true;
    }

    // The lookup of openWithPaths ended (defaultId: the default handler's entry id, "" when unknown); a newer request
    // made meanwhile replaces it.
    function finishOpenWith(defaultId: string): void {
        if (openWithPending !== null) {
            const next = openWithPending;
            openWithPending = null;
            startOpenWith(next);
            return;
        }
        openWithApps = Apps.appsFor(openWithPaths, openWithResolved, defaultId);
        openWithReady = true;
    }

    // Opens `paths` with the app chosen in Open With ▸ (the Dock's launch path: field codes, isolated environment). Only
    // the selection the list was made for: anything else would open files the user did not pick.
    function openWith(appId: string, paths: var): void {
        const entry = Apps.lookup(appId);
        if (!entry || paths.join("\n") !== openWithPaths.join("\n"))
            return;
        Apps.openWith(entry, paths, openWithResolved);
        if (paths.length === 1)
            follow(paths[0].slice(paths[0].lastIndexOf("/") + 1));
    }

    Process {
        id: typeProbe
        stdout: StdioCollector {
            onStreamFinished: {
                if (root.openWithPending !== null) {
                    root.finishOpenWith("");
                    return;
                }
                root.openWithResolved = DockModel.parseResolved(root.openWithPaths, text);
                const first = root.openWithResolved[root.openWithPaths[0]];
                if (first && first !== "-") {
                    defaultProbe.command = ["xdg-mime", "query", "default", first];
                    defaultProbe.running = true;
                } else {
                    root.finishOpenWith("");
                }
            }
        }
    }

    Process {
        id: defaultProbe
        stdout: StdioCollector {
            onStreamFinished: root.finishOpenWith(text.trim().replace(/\.desktop$/, ""))
        }
    }

    Process {
        id: clipboardProbe
        // The files of a text/uri-list offer; without one, whether there is a picture or a text to make a file of ("image", "text": the
        // content itself is read at the paste). The first line says whether
        // the files were cut: KDE's application/x-kde-cutselection is "1", or GNOME's x-special/gnome-copied-files
        // starts with "cut" (Files writes both next to the list, as Dolphin and Nautilus write theirs).
        command: ["sh", "-c", "t=$(wl-paste --list-types 2>/dev/null) || exit 0\n"
            + "if ! printf '%s\\n' \"$t\" | grep -qx text/uri-list; then\n"
            + "  if printf '%s\\n' \"$t\" | grep -qx image/png; then echo image; elif printf '%s\\n' \"$t\" | grep -qE '^(text/plain|UTF8_STRING)'; then echo text; fi\n"
            + "  exit 0\nfi\n"
            + "cut=0\n"
            + "if printf '%s\\n' \"$t\" | grep -qx application/x-kde-cutselection; then\n"
            + "  [ \"$(wl-paste --no-newline --type application/x-kde-cutselection 2>/dev/null)\" = 1 ] && cut=1\n"
            + "elif printf '%s\\n' \"$t\" | grep -qx x-special/gnome-copied-files; then\n"
            + "  [ \"$(wl-paste --no-newline --type x-special/gnome-copied-files 2>/dev/null | head -n 1)\" = cut ] && cut=1\n"
            + "fi\n"
            + "echo cut=$cut\n"
            + "wl-paste --no-newline --type text/uri-list 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                const probe = Logic.parseClipboardProbe(text);
                root.clipboardPaths = probe.paths;
                root.clipboardCut = probe.cut && probe.paths.length > 0;
                root.clipboardUriText = probe.uriText;
                root.clipboardContent = probe.content;
                if (root.pasteAfterRead) {
                    root.pasteAfterRead = false;
                    root.paste();
                }
            }
        }
    }

    Process {
        id: statProbe
        stdout: StdioCollector {
            onStreamFinished: {
                const done = root.statDone;
                root.statDone = null;
                if (done)
                    done(Logic.parseStat(text));
            }
        }
    }

    // ---- drives (audit of 2026-12-25: a memory stick was nowhere on the desktop) ---------------------

    // What is mounted now, then each mount and unmount as it happens: one findmnt that sleeps until the kernel says so, no poll by the
    // clock. It ends with the shell (setpriv). Only udisks' own folder counts: a disk of the system is no drive to take away.
    Process {
        running: Settings.loaded && Settings.desktopShowVolumes
        command: ["setpriv", "--pdeathsig", "KILL", "--", "sh", "-c",
            "findmnt -n -P -b -o TARGET,SOURCE,LABEL,SIZE; exec findmnt -n -P -b --poll=mount,umount -o ACTION,TARGET,SOURCE,LABEL,SIZE"]
        stdout: SplitParser {
            onRead: line => root.volumes = Logic.withMount(root.volumes, line, Quickshell.env("USER") || "", bytes => root.sizeName(bytes))
        }
        onRunningChanged: {
            if (!running)
                root.volumes = [];
        }
    }

    // A stick without a name, by its size (units of 1000, as on its box; the words are Files').
    function sizeName(bytes: real): string {
        const size = bytes >= 1e9 ? qsTr("%1 GB").arg(Math.round(bytes / 1e9)) : qsTr("%1 MB").arg(Math.max(1, Math.round(bytes / 1e6)));
        return qsTr("%1 Volume").arg(size);
    }

    function volume(key: string): var {
        return volumes.find(v => v.key === key) ?? null;
    }

    // Everything is written, the drive is let go, then its power is cut when nothing else of it is in use: it can be pulled out.
    function eject(key: string): void {
        const v = volume(key);
        if (v === null || v.device === "")
            return;
        run(["sh", "-c", "udisksctl unmount --no-user-interaction -b \"$1\" || exit 1; udisksctl power-off --no-user-interaction -b \"$1\" || true", "sh", v.device], "eject", ok => {
            if (!ok)
                Failures.report("driveEject", v.label, "udisksctl unmount failed");
        });
    }

    // ---- positions -------------------------------------------------------------------------------

    function setPositions(next: var): void {
        positions = next;
        scheduleSave();
    }

    function scheduleSave(): void {
        saveTimer.restart();
    }

    function rebuild(): void {
        if (model.status !== FolderListModel.Ready || rereading)
            return;
        const list = [];
        // The model starts on the process's working directory (often $HOME) before its folder is set: a row whose parent is not
        // the desktop folder belongs to that stale listing and is never shown (nor is the listing taken as complete).
        let stale = dir === "" || String(model.folder) !== String(Qt.url(folderUrl));
        for (let i = 0; i < model.count && !stale; i++) {
            if (Logic.dirName(String(model.get(i, "filePath"))) !== dir)
                stale = true;
        }
        if (stale) {
            entriesListed = false;
            return;
        }
        for (let i = 0; i < model.count; i++) {
            const name = String(model.get(i, "fileName"));
            if (name !== "" && name.indexOf("/") < 0)
                list.push({
                    name: name,
                    path: path(name),
                    isDir: model.get(i, "fileIsDir") === true,
                    size: Number(model.get(i, "fileSize")) || 0,
                    modified: Number(model.get(i, "fileModified")) || 0
                });
        }
        entries = list;
        entriesListed = true;
        // Names that are not in a complete listing of the real folder are not "gone": nothing is pruned before it.
        if (positionsLoaded) {
            const keep = Logic.prune(positions, names.concat(busy));
            if (Object.keys(keep).length !== Object.keys(positions).length) {
                positions = keep;
                scheduleSave();
            }
        }
        if (pendingRename !== "" && names.indexOf(pendingRename) >= 0) {
            const n = pendingRename;
            pendingRename = "";
            renameWanted(n);
        }
    }

    Component.onCompleted: {
        resolve();
        prepare.running = true;
    }

    readonly property string folderUrl: root.dir !== "" && !root.rereading ? "file://" + Logic.uriPath(root.dir) : "file:///grassfield-desktop-unresolved"

    FolderListModel {
        id: model
        folder: root.folderUrl
        showDirs: true
        showFiles: true
        showHidden: false
        showDotAndDotDot: false
        showOnlyReadable: false
        sortField: FolderListModel.Name
        onCountChanged: refresh.restart()
        onStatusChanged: refresh.restart()
        onRowsInserted: refresh.restart()
        onRowsRemoved: refresh.restart()
        onDataChanged: refresh.restart()
        onModelReset: refresh.restart()
    }

    Timer {
        id: releaseTimer
        interval: 1000
        onTriggered: {
            const next = root.busy.slice();
            for (const n of root.releasing) {
                const i = next.indexOf(n);
                if (i >= 0)
                    next.splice(i, 1);
            }
            const made = root.releasing;
            root.releasing = [];
            root.busy = next;
            root.rebuild();
            if (made.some(n => root.names.indexOf(n) < 0))
                root.reread();
        }
    }

    Timer {
        id: refresh
        interval: 60
        onTriggered: {
            root.rebuild();
            listingCheck.restart();
        }
    }

    // The folder model reads the folder in a thread of its own and loses a change that comes while it reads: a whole archive unpacked, or
    // many files deleted at once, could leave the desktop with files that are not there, or without some that are, until the next change.
    // A moment after each burst, and when the desktop's menu opens, the names are compared with the folder's own, and read again when they
    // differ. Nothing runs at rest.
    readonly property int checkMs: 1000
    Timer {
        id: listingCheck
        interval: root.checkMs
        onTriggered: root.checkListing()
    }

    function checkListing(): void {
        if (dir === "" || !entriesListed || rereading || nameCheck.running)
            return;
        nameCheck.running = true;
    }

    Process {
        id: nameCheck
        command: ["find", root.dir + "/", "-mindepth", "1", "-maxdepth", "1", "!", "-name", ".*", "-printf", "%f\\0"]
        stdout: StdioCollector {
            onStreamFinished: {
                // A name that is not text, or a link to nothing, which the model leaves out, is no difference to settle twice.
                const held = text.split("\0").filter(n => n !== "" && n.indexOf("\ufffd") < 0).sort().join("/");
                const same = held === root.names.slice().sort().join("/");
                const asked = held === root.checkedAs;
                root.checkedAs = same ? "" : held;
                if (same || asked)
                    return;
                root.reread();
            }
        }
    }
    // The folder's names of the last difference: one that a new reading did not settle is not asked again until the names change.
    property string checkedAs: ""

    // ---- folder looks (Customize Folder in Files; docs/specs/files.md) ------------------------------------

    // {path: {color, glyph}} from the attribute user.grassfield.folder of the desktop's folders (read with getfattr, one
    // process for all of them; without it the folders just show the global colour), and from the per-user fallback
    // store folder-styles.json next to grassfield.json (FileView; its serial also moves on every attribute write by
    // Files, so one watch covers both).
    property var folderAttributes: ({})
    property var folderStore: ({})
    readonly property string configDir: Mode.configDir

    // The look of a desktop item by name ({color, glyph}, empty fields for files and folders without one).
    function folderStyle(name: string): var {
        return FolderStyle.lookup(path(name), folderStore, folderAttributes);
    }

    onEntriesChanged: styleRefresh.restart()

    Timer {
        id: styleRefresh
        interval: 150
        onTriggered: {
            const paths = root.entries.filter(e => e.isDir).map(e => root.path(e.name));
            if (paths.length === 0) {
                root.folderAttributes = ({});
                return;
            }
            if (attributes.running)
                styleRefresh.restart();
            else {
                attributes.command = ["getfattr", "-h", "-d", "-e", "hex", "-m", "^user\\.grassfield\\.folder$", "--absolute-names", "--"].concat(paths);
                attributes.running = true;
            }
        }
    }

    Process {
        id: attributes
        stdout: StdioCollector {
            onStreamFinished: root.folderAttributes = FolderStyle.parseGetfattr(text)
        }
        stderr: StdioCollector {}
    }

    // The config directory may not exist yet on a fresh account; the watch needs it (WatchedDir).
    WatchedDir {
        id: configWatch
        path: root.configDir
    }

    FileView {
        id: styleStore
        path: configWatch.ready ? root.configDir + "/folder-styles.json" : ""
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const r = FolderStyle.parseStore(styleStore.text());
            root.folderStore = r.folders;
            // A write by Files (attribute or store): read the attributes of the shown folders again.
            styleRefresh.restart();
        }
        onLoadFailed: root.folderStore = ({})
    }

    Process {
        id: xdg
        command: ["xdg-user-dir", "DESKTOP"]
        stdout: StdioCollector {
            onStreamFinished: root.settle(Logic.desktopDir("", text, root.home))
        }
        // Quickshell's qmltypes name QProcess::ExitStatus without exporting it (metadata quirk).
        // qmllint disable signal-handler-parameters
        onExited: exitCode => {
            // qmllint enable signal-handler-parameters
            if (exitCode !== 0 && root.dir === "" && folderMaker.target === "")
                root.settle(Logic.desktopDir("", "", root.home));
        }
    }

    // Open a text file in the default text editor: look the application up (gio mime), then gtk-launch.
    Process {
        id: textEditor
        property string target: ""
        command: ["gio", "mime", "text/plain"]
        stdout: StdioCollector {
            onStreamFinished: {
                const m = /Default application for .*?:\s*(\S+\.desktop)/.exec(text);
                if (m && textEditor.target !== "")
                    Apps.openDetached(["gtk-launch", m[1].replace(/\.desktop$/, ""), textEditor.target]);
            }
        }
    }

    // After a cut's move: the clipboard's uri list read again; emptied only when it is still the cut's own list.
    Component {
        id: clipboardCheck

        Process {
            id: check
            property string expected: ""
            command: ["wl-paste", "--no-newline", "--type", "text/uri-list"]
            stdout: StdioCollector {
                onStreamFinished: {
                    if (check.expected !== "" && text === check.expected)
                        root.run(["wl-copy", "--clear"], "clear the clipboard after a move", null);
                    check.destroy();
                }
            }
        }
    }

    Component {
        id: runner

        Process {
            id: proc
            property string label: ""
            property var done: null
            stderr: StdioCollector {
                id: err
            }
            // qmllint disable signal-handler-parameters
            onExited: exitCode => {
                // qmllint enable signal-handler-parameters
                const ok = exitCode === 0;
                if (!ok)
                    console.warn("desktop icons: " + proc.label + " failed (" + exitCode + "): " + err.text.trim());
                if (proc.done)
                    proc.done(ok);
                proc.destroy();
            }
        }
    }

    // ---- positions file --------------------------------------------------------------------------

    // Directory 0700, file 0600 before the first write (FileView cannot set modes).
    Process {
        id: prepare
        command: ["sh", "-c", "umask 077; mkdir -p -m 700 \"$1\"; chmod 700 \"$1\"; [ -e \"$2\" ] || install -m 600 /dev/null \"$2\"; chmod 600 \"$2\"", "sh", root.stateDir, root.positionsPath]
        onRunningChanged: {
            if (running)
                return;
            file.path = root.positionsPath;
            launcherFile.path = root.stateDir + "/desktop-launchers.json";
        }
    }

    StateFile {
        id: file
        onLoaded: {
            const r = Logic.parse(file.text());
            if (!r.ok && file.text().trim() !== "") {
                console.warn("desktop icons: " + root.positionsPath + " is not a version 1 file; keeping a copy as .bak and starting empty");
                Quickshell.execDetached(["cp", "-p", root.positionsPath, root.positionsPath + ".bak"]);
            }
            root.positions = r.positions;
            root.positionsLoaded = true;
            root.rebuild();
        }
        onLoadFailed: {
            root.positionsLoaded = true;
            root.rebuild();
        }
    }

    Timer {
        id: saveTimer
        interval: Tokens.desktopIconSaveMs
        onTriggered: {
            if (root.positionsLoaded)
                file.write(Logic.serialize(root.positions));
        }
    }
}
