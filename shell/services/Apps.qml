pragma Singleton
import qs.platform
import qs.lib
import qs.services
import QtQuick
import Quickshell
import Quickshell.Io
import Grassfield.I18n
import "../apps/Model.js" as Model // layering-exception: GF-087
import "AppLaunch.js" as AppLaunch
import "../dock/DockModel.js" as DockModel // layering-exception: GF-087

// Desktop entry resolution shared by the menu bar and the Dock, and the list of entries that
// Search and Apps may show. Apps are identified by their foreign-toplevel app id mapped to a
// desktop entry, never by window title.
Singleton {
    id: root

    // Bumped when the desktop entry list changes so that bindings calling lookup()/nameFor()
    // re-evaluate (entries load asynchronously after the shell starts).
    property int revision: 0

    // Desktop entry ids hidden by OnlyShowIn / NotShowIn for $XDG_CURRENT_DESKTOP (Quickshell's
    // DesktopEntry exposes NoDisplay only). Built by apps/hidden-entries.sh at startup and
    // rebuilt (debounced) whenever DesktopEntries changes, so new entries are filtered without
    // a restart. `hiddenReady` is false until the first run has finished.
    property var hiddenIds: ({})
    property bool hiddenReady: false

    // Emitted when the listed apps may have changed: entries changed and the hidden list is
    // current again. Search and Apps rebuild their records on it.
    signal listChanged
    // A desktop entry was launched through launch() (not one of its actions): Recent Items (the Grassfield menu).
    signal launched(string appId)

    // Entry a launcher may show: not NoDisplay, not hidden by OnlyShowIn / NotShowIn. Messages and Phone are NoDisplay, for every other
    // list of the computer (Files, Settings, another session), and shown here while Connect is on: without it they have nothing to show (R-6.16.3).
    readonly property var connectIds: ["org.grassfield.Messages", "org.grassfield.Phone"]
    function isListed(entry: var): bool {
        return (root.connectIds.includes(entry.id) ? root.connectOn : !entry.noDisplay) && !Model.isHidden(root.hiddenIds, entry.id);
    }
    // Those entries, in Quickshell's order (its list leaves out the NoDisplay ones).
    function listed(): var {
        const out = DesktopEntries.applications.values.filter(e => root.isListed(e));
        for (const id of root.connectOn ? root.connectIds : []) {
            const entry = DesktopEntries.byId(id);
            if (entry && root.isListed(entry) && out.indexOf(entry) < 0)
                out.push(entry);
        }
        return out;
    }

    // Connect's service speaks with the shell; one that restarts (an update, a wake) does not make them leave and come back.
    property bool connectOn: false
    readonly property Timer connectSettle: Timer {
        interval: 10000
        onTriggered: root.connectOn = Connect.connected
    }
    readonly property Connections connectChecks: Connections {
        target: Connect
        function onConnectedChanged(): void {
            if (Connect.connected)
                root.connectOn = true;
            else
                connectSettle.restart();
        }
    }
    onConnectOnChanged: {
        if (root.hiddenReady)
            root.listChanged();
    }

    // Icon sources of the listed apps in alphabetical order, as the Apps panel and Search ask the icon theme for them: the shape
    // of those files is read ahead of time (Grassfield.Ui IconShapePrewarm, hosted by the menu bar) so that opening the panel does not.
    property var listedIconSources: []

    function refreshIconSources(): void {
        const list = [];
        for (const e of root.listed())
            list.push({name: root.displayName(e).toLowerCase(), src: ThemeIcons.appIcon(e.icon, "application-x-executable")});
        list.sort((a, b) => a.name.localeCompare(b.name));
        const sources = list.map(x => x.src);
        // The same sources: the prewarm is not run again.
        if (sources.join("\n") !== root.listedIconSources.join("\n"))
            root.listedIconSources = sources;
    }

    onListChanged: root.refreshIconSources()

    readonly property Timer iconSourcesSettle: Timer {
        interval: 250
        onTriggered: root.refreshIconSources()
    }

    // A user icon copied (ThemeIcons): the prewarmed sources follow what the Apps panel now shows.
    readonly property Connections iconChecks: Connections {
        target: ThemeIcons

        function onCopiesChanged(): void {
            // A burst of copies (one helper batch after another at start) walks the entries once.
            iconSourcesSettle.restart();
        }
    }

    function refreshHidden(): void {
        if (scan.running)
            scan.again = true;
        else
            scan.running = true;
    }

    // Each entry's Name, GenericName, Comment and Keywords in the shell's language (Translator.language), for every surface
    // that shows an app's name: the menu bar, Apps, the Dock, Search, the switcher, Overview, the menus. Quickshell picks a
    // desktop entry's localized values from LC_MESSAGES or LANG alone, once (desktopentry.cpp Locale::system), while the
    // shell's language can come from LANGUAGE, LC_ALL or GRASSFIELD_LANG (ui/i18n systemLanguage): a French session showed
    // "Files" and "Grassfield Settings". The values come from apps/entry-names.sh, as the Desktop Entry Specification
    // picks them (Quickshell's properties cannot be written from QML). id -> {name, genericName, comment, keywords}, no
    // prototype; an entry that localizes nothing is not in it, and Quickshell's values are its own.
    property var localized: Object.create(null)

    // An entry's name in the shell's language ("" without an entry); the same for its generic name, comment and keywords.
    function displayName(entry: var): string {
        if (!entry)
            return "";
        const given = Model.sessionName(entry.id, entry.name);
        if (given !== "")
            return given;
        const v = root.localized[entry.id];
        return v ? v.name : String(entry.name);
    }

    function displayGenericName(entry: var): string {
        if (!entry)
            return "";
        const v = root.localized[entry.id];
        return v ? v.genericName : String(entry.genericName);
    }

    function displayComment(entry: var): string {
        if (!entry)
            return "";
        const v = root.localized[entry.id];
        return v ? v.comment : String(entry.comment);
    }

    function displayKeywords(entry: var): var {
        if (!entry)
            return [];
        const v = root.localized[entry.id];
        return v ? v.keywords : Array.from(entry.keywords);
    }

    function refreshNames(): void {
        if (names.running)
            names.again = true;
        else
            names.running = true;
    }

    Connections {
        target: DesktopEntries

        function onApplicationsChanged(): void {
            root.revision++;
            debounce.restart();
        }
    }

    Connections {
        target: Translator

        function onLanguageChanged(): void {
            root.refreshNames();
        }
    }

    Timer {
        id: debounce
        interval: 250
        onTriggered: {
            root.refreshHidden();
            root.refreshNames();
        }
    }

    // In-place edits of an existing .desktop file (not reported by DesktopEntries.applicationsChanged):
    // watched with inotifywait when it is installed, one line per change. Without it the list is
    // refreshed only when an entry is added or removed (documented limitation, docs/specs/apps.md). Kept (stability audit of
    // 2026-12-30, ST-C06): a watcher that ends is started again; its exit status 1 says there is nothing to watch with (no
    // inotifywait, no applications folder, or inotifywait's own refusal), and it is left at that.
    KeptProcess {
        id: watch
        name: "the applications watcher (inotifywait)"
        wanted: true
        command: ["sh", Quickshell.shellPath("apps/watch-applications.sh")]
        stdout: SplitParser {
            onRead: debounce.restart()
        }
        // qmllint disable signal-handler-parameters
        onExited: code => {
            // qmllint enable signal-handler-parameters
            if (code === 1)
                watch.giveUp();
        }
    }

    Process {
        id: scan
        // Set when entries changed while the script was running: run it once more.
        property bool again: false
        command: ["sh", Quickshell.shellPath("apps/hidden-entries.sh")]
        stdout: StdioCollector {
            onStreamFinished: {
                root.hiddenIds = Model.parseHidden(text);
                root.hiddenReady = true;
                root.listChanged();
            }
        }
        onRunningChanged: {
            if (!running && again) {
                again = false;
                running = true;
            }
        }
    }

    Process {
        id: names
        // Set when entries or the language changed while the script was running: run it once more.
        property bool again: false
        command: ["sh", Quickshell.shellPath("apps/entry-names.sh"), Translator.language]
        stdout: StdioCollector {
            onStreamFinished: {
                const next = Model.parseLocalized(text);
                if (JSON.stringify(next) === JSON.stringify(root.localized))
                    return;
                root.localized = next;
                root.revision++;
                if (root.hiddenReady)
                    root.listChanged();
            }
        }
        onRunningChanged: {
            if (!running && again) {
                again = false;
                running = true;
            }
        }
    }

    Component.onCompleted: {
        scan.running = true;
        names.running = true;
        root.connectOn = Connect.connected;
    }

    function lookup(id: string): var {
        void revision;
        if (!id)
            return null;
        const byId = DesktopEntries.byId(id);
        return byId ? byId : DesktopEntries.heuristicLookup(id);
    }

    // ---- launching ------------------------------------------------------------------------------

    // A GRASSFIELD_DEV session (nested, on the owner's machine) must never start an app with the
    // owner's profiles: apps launched by the shell get their own XDG config, cache, state and data homes
    // (docs/specs/dock.md, dev notes). Production launches keep the user's environment (and get a scope of their own,
    // scopedLaunch).
    readonly property bool devSession: Mode.dev
    readonly property string appsHome: AppLaunch.appsHomeFor(Mode.stateHome, Quickshell.env("XDG_RUNTIME_DIR") || "/tmp")
    // Root of Search's file results and recent documents: GRASSFIELD_SEARCH_ROOT, else the dev apps-home's files folder in a dev session, else $HOME.
    readonly property string searchRoot: AppLaunch.searchRoot(devSession, Mode.devValue("SEARCH_ROOT"), appsHome, Quickshell.env("HOME"))
    // XDG data home the shell reads recent documents from: the dev apps-home in a dev session, never the owner's.
    readonly property string dataHome: AppLaunch.dataHome(devSession, appsHome, Quickshell.env("XDG_DATA_HOME"), Quickshell.env("HOME"))

    // A real Grassfield session (uwsm, GRASSFIELD_SESSION=1, not a dev session) with uwsm's app launcher: every
    // application the shell starts gets a scope of its own (AppLaunch.scopedArgv), never the shell's unit.
    readonly property bool realSession: Mode.session && !devSession
    // GTK_USE_PORTAL=1 for the apps the shell starts when the session routes GTK to the portal (launchEnvironment).
    readonly property var portalEnvironment: AppLaunch.portalEnvironment(Mode.appsGtkPortal)
    // QT_QPA_PLATFORMTHEME of the session for the apps the shell starts (ADR-0054; the shell's unit pins gtk3 for itself).
    readonly property var themeEnvironment: AppLaunch.themeEnvironment(Mode.appsQtTheme)
    property bool uwsmApp: false
    readonly property bool scopedLaunch: realSession && uwsmApp

    // The detection of uwsm-app is asynchronous (a Process), so an application started in the first moments of the shell
    // would escape its scope. Every application start therefore goes through whenScopeKnown(): it runs at once when the
    // answer is known (always in a dev session) and is queued until the answer arrives otherwise.
    property bool scopeKnown: !realSession
    property var scopeWaiting: []

    function whenScopeKnown(fn: var): void {
        if (scopeKnown)
            fn();
        else
            scopeWaiting = scopeWaiting.concat([fn]);
    }

    function settleScope(): void {
        if (scopeKnown)
            return;
        scopeKnown = true;
        const waiting = scopeWaiting;
        scopeWaiting = [];
        for (const fn of waiting)
            fn();
    }

    Process {
        id: uwsmProbe
        // Set by started: a run that ends without it never started (see onRunningChanged).
        property bool didStart: false
        running: root.realSession
        command: ["sh", "-c", "command -v uwsm-app"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.uwsmApp = text.trim() !== "";
                root.settleScope();
            }
        }
        onStarted: didStart = true
        // sh could not even start: launches must not wait for ever (they start unscoped). Quickshell sends no
        // `exited` when a start fails, only running going back to false without a `started`.
        onRunningChanged: {
            if (!running && !didStart) {
                console.warn("Apps: could not start sh to detect uwsm-app; applications start without a scope");
                root.settleScope();
            }
        }
        // Quickshell's qmltypes name QProcess::ExitStatus without exporting it (metadata quirk).
        // qmllint disable signal-handler-parameters
        onExited: root.settleScope()
        // qmllint enable signal-handler-parameters
    }

    // argv of an application start: in its own scope in a real session (AppLaunch.scopedArgv).
    function scoped(argv: var): var {
        return AppLaunch.scopedArgv(argv, scopedLaunch);
    }

    // argv of a session helper that is not an application but must outlive a restart of the shell (Search's wl-copy,
    // grassfield-session-end): a transient scope of its own in a real session (AppLaunch.helperScopeArgv, systemd-run; no
    // uwsm-app, so no wait for the probe), the argv unchanged in a dev session. `description` names the scope.
    function helperScoped(argv: var, description: string): var {
        return AppLaunch.helperScopeArgv(argv, description, realSession);
    }

    // argv of a helper that reads much of the disk: a scope of its own that gives way to the apps (AppLaunch.readerScopeArgv).
    function readerScoped(argv: var, description: string): var {
        return AppLaunch.readerScopeArgv(argv, description, realSession);
    }

    // Starts a desktop entry or one of its actions. The one launch path of the Dock, Apps, Search and the
    // menus (an app chosen in a list of apps goes through `open`, which brings an open one forward).
    function launch(target: var): void {
        if (!target)
            return;
        // A desktop entry has a list of actions; an action has none.
        if (target.actions !== undefined && typeof target.id === "string")
            root.launched(target.id);
        whenScopeKnown(() => root.launchNow(target));
    }

    // The open windows of the app `entry` stands for (the lookup the Dock groups its tiles with: StartupWMClass and Flatpak ids
    // included).
    function windowsOf(entry: var): var {
        const all = entry && Compositor.toplevels ? Compositor.toplevels.values : [];
        return all.filter(t => {
            const e = root.lookup(Compositor.appIdOf(t));
            return !!e && e.id === entry.id;
        });
    }

    // Opens an app from a list of apps (Search, Apps, the Grassfield menu; usage audit of 2026-12-24, T7): an app that is open
    // comes forward with its most recent window, on that window's own Desktop, and is never started a second time; any other is
    // started. `surface`: the namespace of the layer the choice was made on; Hyprland gives a window no focus while such a layer
    // holds the keyboard, so the window waits for it to go (Compositor.activateAfterLayer). Returns "activated" or "launched".
    function open(entry: var, surface: string): string {
        const windows = root.windowsOf(entry);
        const at = AppLaunch.windowToShow(windows.map(t => Compositor.windowInfo(t)));
        if (at < 0) {
            root.launch(entry);
            return "launched";
        }
        root.showWindow(windows[at], surface);
        return "activated";
    }

    // Windows that are about to come forward: shell.qml lifts their app's CPU and I/O limits first (AppEnergy, ADR-0048), as for a click
    // on a Dock tile. A signal, not a call: the security process uses this service too, and must reach no PipeWire client.
    signal comingForward(toplevels: var)

    // Brings one window forward once `surface` is gone; the keyboard is not given back to the window that had it before.
    function showWindow(toplevel: var, surface: string): void {
        root.comingForward([toplevel]);
        FocusReturn.skip();
        Compositor.activateAfterLayer(toplevel, surface);
    }

    // Another window of an app that is open: the entry's own New Window action, else the app started again.
    function newWindow(entry: var): void {
        if (entry)
            root.launch(AppLaunch.newWindowAction(entry.actions) ?? entry);
    }

    function launchNow(target: var): void {
        const environment = launchEnvironment();
        // Nothing to add to the environment of the shell and no scope to start: Quickshell's own execute().
        if (Object.keys(environment).length === 0 && !scopedLaunch) {
            target.execute();
            return;
        }
        let command = AppLaunch.stripFieldCodes(target.command);
        if (command.length === 0)
            return;
        // Entries that run in a terminal: the default terminal wrapper, as Quickshell's execute() does.
        if (target.runInTerminal === true)
            command = ["xdg-terminal-exec"].concat(command);
        const context = {
            "command": scoped(command),
            "environment": environment
        };
        if (target.workingDirectory)
            context.workingDirectory = target.workingDirectory;
        Quickshell.execDetached(context);
    }

    // The MIME types a file's name says, its own first, then those it is a kind of (DockModel.mimeTypesOf); [] for none, or before the
    // database is read.
    function mimeTypes(path: string): var {
        return mimeData && mimeData.ready ? DockModel.mimeTypesOf(path, mimeData) : [];
    }

    // The theme's icon for the type a file's name says: its own ("text-csv"), else that of its family in the shared database ("application/
    // epub+zip": x-office-document), "" when the theme has neither or the database is not read yet. The rule of Files (QMimeType).
    function typeIcon(path: string): string {
        if (!mimeData || !mimeData.ready)
            return "";
        const types = DockModel.mimeTypesOf(path, mimeData);
        if (types.length === 0)
            return "";
        return [types[0].replace("/", "-"), mimeData.icons[types[0]] ?? ""].find(name => name !== "" && Quickshell.hasThemeIcon(name)) ?? "";
    }

    // MimeType keys of the desktop entries and the shared MIME database (dock/mime-data.sh), rebuilt with the entry list.
    // Until it has loaded nothing accepts a drop.
    property var mimeData: DockModel.parseMimeData("")
    // The database was read once, with something in it or not: who needs it to draw waits for this, never for its content.
    property bool mimeRead: false

    Process {
        id: mimeScan
        property bool again: false
        command: ["sh", Quickshell.shellPath("dock/mime-data.sh")]
        stdout: StdioCollector {
            onStreamFinished: {
                root.mimeData = DockModel.parseMimeData(text);
                root.mimeRead = true;
            }
        }
        onRunningChanged: {
            if (!running && again) {
                again = false;
                running = true;
            }
        }
    }

    Connections {
        target: root

        function onListChanged(): void {
            if (mimeScan.running)
                mimeScan.again = true;
            else
                mimeScan.running = true;
        }
    }

    // Real types ({path: type}) of the paths hovered by a drag, looked up off the UI path with dock/file-types.sh (a folder
    // may carry an extension, so every path is looked at) and cached for the drag: cleared a moment after the last tile is left.
    property var hoverTypes: ({})
    property var hoverWanted: []

    Process {
        id: hoverScan
        property var paths: []
        stdout: StdioCollector {
            onStreamFinished: {
                const found = DockModel.parseResolved(hoverScan.paths, text);
                root.hoverTypes = Object.assign({}, root.hoverTypes, found);
            }
        }
        onRunningChanged: {
            if (!running)
                root.scanHover();
        }
    }

    function scanHover(): void {
        if (hoverScan.running)
            return;
        const batch = DockModel.typeBatch(DockModel.unknownPaths(hoverWanted, hoverTypes), mimeData);
        hoverWanted = batch.rest;
        if (batch.paths.length === 0)
            return;
        hoverScan.paths = batch.paths;
        hoverScan.command = typeCommand(batch);
        hoverScan.running = true;
    }

    // The command that prints the real types of a batch of paths (DockModel.typeBatch).
    function typeCommand(batch: var): var {
        return ["timeout", "10", "sh", Quickshell.shellPath("dock/file-types.sh"), "-n", String(batch.named)].concat(batch.paths);
    }

    Timer {
        id: hoverClear
        interval: 1500
        onTriggered: {
            root.hoverTypes = ({});
            root.hoverWanted = [];
        }
    }

    // A drag entered a tile: start resolving the real types of its paths (nothing runs for a tile that opens nothing).
    function hoverEnter(entry: var, paths: var): void {
        hoverClear.stop();
        if (DockModel.dropVerdict(entry, paths, mimeData, null) === "no")
            return;
        hoverWanted = hoverWanted.concat(DockModel.unknownPaths(paths, hoverTypes));
        scanHover();
    }

    // A drag of folders entered the Dock's shelf: look up the real types of its paths (Stacks.folderVerdict reads hoverTypes).
    function hoverFolders(paths: var): void {
        hoverClear.stop();
        hoverWanted = hoverWanted.concat(DockModel.unknownPaths(paths, hoverTypes));
        scanHover();
    }

    // A drag left a tile or was dropped: forget the cached types shortly after (a drag over the next tile reuses them).
    function hoverLeave(): void {
        hoverClear.restart();
    }

    // "yes" / "no" / "pending" for the tile of `entry` and the hovered `paths` (reads hoverTypes: bindings update when
    // the lookup finishes).
    function hoverVerdict(entry: var, paths: var): string {
        return DockModel.dropVerdict(entry, paths, mimeData, hoverTypes);
    }

    // Dropped paths whose real types are looked up, one lookup after the other: {wanted, dirsOnly, resolved, done}.
    property var typeJobs: []

    Process {
        id: typeScan
        property var paths: []
        property var found: ({})
        stdout: StdioCollector {
            onStreamFinished: typeScan.found = DockModel.parseResolved(typeScan.paths, text)
        }
        onRunningChanged: {
            if (running || root.typeJobs.length === 0)
                return;
            // A path the lookup did not come to is of no known type.
            Object.assign(root.typeJobs[0].resolved, DockModel.parseResolved(typeScan.paths, ""), typeScan.found);
            root.nextTypes();
        }
    }

    // `done({path: type})` once every one of `paths` is looked up, however many there are; `dirsOnly`: only the folders are told. False when too
    // many drops wait already (`done` is not called then).
    function resolveTypes(paths: var, dirsOnly: bool, done: var): bool {
        if (typeJobs.length >= 8)
            return false;
        typeJobs = typeJobs.concat([{wanted: Array.from(paths || []), dirsOnly: dirsOnly, resolved: {}, done: done}]);
        nextTypes();
        return true;
    }

    function nextTypes(): void {
        while (!typeScan.running && typeJobs.length > 0) {
            const job = typeJobs[0];
            const batch = DockModel.typeBatch(job.wanted, job.dirsOnly ? null : mimeData);
            if (batch.paths.length === 0) {
                typeJobs = typeJobs.slice(1);
                job.done(job.resolved);
                continue;
            }
            job.wanted = batch.rest;
            typeScan.paths = batch.paths;
            typeScan.found = {};
            typeScan.command = typeCommand(batch);
            typeScan.running = true;
        }
    }

    // Which of the dropped `paths` are folders ({path: type}, "inode/directory" for those), handed to `done`.
    function dirsOf(paths: var, done: var): void {
        if (!resolveTypes(paths, true, done))
            done({});
    }

    // The files let go on an app's tile are none it opens, which was only known after the drop: said, as the tile could not show it.
    function dropRefused(entry: var): void {
        Failures.report("dropRefused", displayName(entry), "the app opens no file of the dropped types");
    }

    // Files dropped on an app tile. The real types looked up while hovering decide at once: "yes" opens, "no" refuses (the
    // drag source gets a cancel). Only a drop that came before the lookup finished (or from a source that hands its data over
    // at the drop) is accepted and resolved afterwards. True when the drop is accepted.
    function dropOnApp(entry: var, paths: var): bool {
        if (!entry || !paths || paths.length === 0)
            return false;
        const verdict = DockModel.dropVerdict(entry, paths, mimeData, hoverTypes);
        hoverLeave();
        if (verdict === "yes")
            return openWith(entry, paths, hoverTypes);
        if (verdict === "no")
            return false;
        return resolveTypes(paths, false, resolved => {
            if (!root.openWith(entry, paths, resolved))
                root.dropRefused(entry);
        });
    }

    // Opens files with a desktop entry (files dropped on a Dock tile): the entry command with its file field codes
    // filled in per the Desktop Entry spec (DockModel.commandsForFiles; a command without one never gets the files
    // appended), the launch environment (isolated in a dev session, pointer size). Refused unless the app can open every
    // file.
    function openWith(entry: var, files: var, resolved: var): bool {
        if (!entry || !DockModel.acceptsFiles(entry, files, mimeData, resolved))
            return false;
        return runCommands(entry, DockModel.commandsForFiles(DockModel.entryArgs(entry), files));
    }

    // Opens one document (the Dock menu's recent documents) with the app that used it: the same command building as a drop,
    // without the MIME check (the app registered the document itself). Refused for a relative path or an app whose Exec has
    // no file field code.
    function openDocument(entry: var, path: string): bool {
        if (!entry || typeof path !== "string" || !path.startsWith("/"))
            return false;
        return runCommands(entry, DockModel.commandsForFiles(DockModel.entryArgs(entry), [path]));
    }

    function runCommands(entry: var, commands: var): bool {
        const environment = launchEnvironment();
        whenScopeKnown(() => {
            for (const c of commands) {
                if (c.length === 0)
                    continue;
                const context = {"command": root.scoped(entry.runInTerminal === true ? ["xdg-terminal-exec"].concat(c) : c)};
                if (Object.keys(environment).length > 0)
                    context.environment = environment;
                if (entry.workingDirectory)
                    context.workingDirectory = entry.workingDirectory;
                Quickshell.execDetached(context);
            }
        });
        return commands.length > 0;
    }

    // Work started by a popup menu that closes at once (the popup, and any Process it owns, is destroyed when it closes):
    // owned by this singleton, or detached, so that it survives the menu (Dock menu: Open at Login, Show in Files).
    function writeAutostart(path: string, text: string): void {        Quickshell.execDetached(["sh", Quickshell.shellPath("overlay/write-autostart.sh"), path, text]);
    }

    function removeAutostart(path: string): void {
        Quickshell.execDetached(["rm", "-f", "--", path]);
    }

    // Shows an executable (`command -v`, `readlink -f`) in Files, selected in its folder.
    function revealExecutable(program: string): void {
        if (program === "" || reveal.running)
            return;
        reveal.program = program;
        reveal.running = true;
    }

    Process {
        id: reveal
        property string program: ""
        command: ["sh", "-c", 'p=$(command -v -- "$1") && readlink -f -- "$p"', "sh", program]
        stdout: StdioCollector {
            onStreamFinished: {
                const file = text.trim();
                if (file.startsWith("/"))
                    root.showInFiles(file);
            }
        }
    }

    // Dev open policy (ADR-0011, scripts/dev/open-policy.sh): folders open in Grassfield Files, files Preview can show
    // in Grassfield Preview, both started directly with the isolated environment; everything else is refused. Set by
    // scripts/dev/shell-run.sh. Without it a dev session opens nothing.
    readonly property string openPolicy: Mode.devValue("OPEN_POLICY")

    // A real Grassfield session opens every folder in Grassfield Files, whatever the user's default handler is (one
    // file manager for the whole system). `gio open` and `xdg-open` argv become services/open-real.sh calls there;
    // a dev session keeps the open policy and gets the argv back unchanged.
    function folderAware(argv: var): var {
        return AppLaunch.folderAwareArgv(argv, Quickshell.shellPath("services/open-real.sh"), realSession);
    }

    // Runs a helper command. Helpers that open a file in an application (gio open, xdg-open, gtk-launch) follow the
    // dev open policy in a dev session: GIO never starts an app there (a D-Bus activatable default handler such as
    // Nautilus would run in the owner's session with the owner's profile). Other helpers (gio trash) get the isolated
    // environment. A real session runs the command unchanged, in a scope of its own (the application it opens lives there).
    function openDetached(argv: var): void {
        if (!devSession) {
            startDetached(folderAware(argv));
            return;
        }
        devOpen(argv);
    }

    // An argv that starts applications, in a scope of its own, with the environment every launch gets, in `folder` when there is one (else
    // the shell's own working folder).
    function startDetached(argv: var, folder): void {
        const environment = launchEnvironment();
        whenScopeKnown(() => {
            const context = {"command": root.scoped(argv)};
            if (Object.keys(environment).length > 0)
                context.environment = environment;
            if (folder)
                context.workingDirectory = folder;
            Quickshell.execDetached(context);
        });
    }

    // Shows a file or a folder in Files, selected in its folder: the desktops' common request (org.freedesktop.FileManager1, ShowItems)
    // when a program of Grassfield answers it, else Files itself (show-items.sh). A dev session opens the folder.
    function showInFiles(path: string): void {
        const folder = path.slice(0, Math.max(1, path.lastIndexOf("/")));
        if (devSession)
            openDetached(["gio", "open", folder]);
        else
            startDetached(["bash", Quickshell.shellPath("services/show-items.sh"), AppLaunch.fileUrl(path), folder]);
    }

    // Whether an app is kept in the Dock, and keeping it there or not (the Dock's own list and rules, DockModel).
    function inDock(id: string): bool {
        return Settings.dockPinned.some(kept => DockModel.sameApp(kept, id, app => root.lookup(app)));
    }

    function keepInDock(id: string, keep: bool): void {
        const find = app => root.lookup(app);
        Settings.setDockPinned(keep ? DockModel.pin(Settings.dockPinned, id, find) : DockModel.unpinKey(Settings.dockPinned, id, find));
    }

    // The Store (Apps' Remove, "Search the Store"): a dev session runs the tree's own build (apps/store/build-direct.sh), a real one the
    // installed program.
    readonly property string storeProgram: Mode.dev ? (Mode.devValue("STORE_CMD") || Quickshell.shellPath("../.dev/build/grassfield-store")) : "grassfield-store"

    function hasStore(): bool {
        return DesktopEntries.byId("org.grassfield.Store") !== null;
    }

    // One page of the Store (`--page=`), through the launch path of every app of Grassfield (ADR-0011): its own scope in a real session (a
    // restart of the shell never closes it, and it never shares the shell's CPU quota), the pointer size and colour theme the person chose.
    function openStore(args: var): void {
        whenScopeKnown(() => Quickshell.execDetached({
                "command": root.scoped([root.storeProgram].concat(args)),
                "environment": root.ownAppEnvironment()
            }));
    }

    // A document in the Viewer at a passage of it (José's, docs/specs/jose.md section 10): `page` from 1, 0 for a text; the Viewer looks for the words, which are on no command line.
    function openPassage(path: string, page: int, text: string): void {
        const viewer = (Mode.devValue("PREVIEW_CMD") || "grassfield-preview").split(" ").filter(w => w !== "");
        whenScopeKnown(() => Quickshell.execDetached({
                "command": root.scoped(viewer.concat(page > 0 ? ["--page", String(page)] : [], ["--", path])),
                "environment": AppLaunch.mergeEnvironment(root.ownAppEnvironment(), {"GRASSFIELD_PREVIEW_PASSAGE": text})
            }));
    }

    // Search and Apps found nothing for these words: the Store's own search, or the person's browser with its own search engine
    // (search-web.sh). A dev session starts no browser (its open policy refuses the address).
    function searchStore(words: string): void {
        openStore(["--page=search:" + words.slice(0, 200)]);
    }

    function searchWeb(words: string): void {
        if (devSession)
            openDetached(["xdg-open", "https://duckduckgo.com/?q=" + encodeURIComponent(words)]);
        else
            startDetached(["sh", Quickshell.shellPath("services/search-web.sh"), words]);
    }

    // A short helper that is not an application (gio trash): never in a scope of its own, only an application is. Same
    // isolated environment and dev policy as openDetached.
    function runHelper(argv: var): void {
        if (devSession) {
            devOpen(argv);
            return;
        }
        const environment = launchEnvironment();
        if (Object.keys(environment).length === 0)
            Quickshell.execDetached(argv);
        else
            Quickshell.execDetached({
                "command": argv,
                "environment": environment
            });
    }

    function devOpen(argv: var): void {
        const request = AppLaunch.openRequest(argv);
        if (request === null) {
            Quickshell.execDetached({
                "command": argv,
                "environment": launchEnvironment()
            });
            return;
        }
        if (request.refuse !== undefined || openPolicy === "") {
            console.warn("open refused in dev: " + (request.refuse !== undefined ? request.refuse : "no open policy helper"));
            return;
        }
        Quickshell.execDetached({
            "command": [openPolicy].concat(request.targets),
            "environment": launchEnvironment()
        });
    }

    // Environment of a Process that runs a helper opening files (gio open, gio trash): the isolated homes in a dev
    // session. Such a Process still resolves `gio` on the shell's own PATH, where scripts/dev/shell-run.sh puts the
    // open shims first (a dev `gio open` follows the open policy even in code that does not call openDetached).
    function openEnvironment(): var {
        return launchEnvironment();
    }

    // Environment added to every application the shell starts: the isolated homes in a dev session, GTK_USE_PORTAL=1 when
    // the session routes GTK to the portal (the shell's own unit clears it; ADR-0035 D-8), and the pointer size the user
    // chose when it differs from the session's (XCURSOR_SIZE and HYPRCURSOR_SIZE; applications read them when they start,
    // so open ones keep their size). Never the owner's systemd or uwsm environment.
    function launchEnvironment(): var {
        const session = AppLaunch.mergeEnvironment(portalEnvironment, themeEnvironment);
        const base = AppLaunch.mergeEnvironment(devSession ? AppLaunch.isolatedEnvironment(appsHome) : ({}), session);
        return AppLaunch.mergeEnvironment(base, Pointer.launchEnvironment());
    }

    // Environment of Grassfield's own apps (Settings, Glance): launchEnvironment() without the dev isolation, which they
    // apply themselves.
    function ownAppEnvironment(): var {
        return AppLaunch.mergeEnvironment(AppLaunch.mergeEnvironment(portalEnvironment, themeEnvironment), Pointer.launchEnvironment());
    }

    // Open With (desktop menu): the shown apps that can open every one of `paths` (`resolved`: path -> real type, from
    // dock/file-types.sh), by name, with `first` (the default handler's entry id) leading. One row per app name.
    function appsFor(paths: var, resolved: var, first: string): var {
        const out = [];
        const seen = {};
        for (const id of Object.keys(mimeData.entries)) {
            const entry = lookup(id);
            const name = root.displayName(entry);
            if (!entry || entry.noDisplay || seen[name] || !DockModel.acceptsFiles(entry, paths, mimeData, resolved))
                continue;
            seen[name] = true;
            out.push({
                id: id,
                name: name
            });
        }
        return out.sort((a, b) => (b.id === first) - (a.id === first) || a.name.localeCompare(b.name));
    }

    // An action of a desktop entry in the interface's language: the entry's own words, but for the few names nearly every app uses when
    // it gives them in English only (audit of 2026-12-24: "New Terminal" between two French rows of a Dock menu).
    readonly property var commonActions: ({
            "New Window": qsTr("New Window"),
            "New Tab": qsTr("New Tab"),
            "New Terminal": qsTr("New Terminal"),
            "New Private Window": qsTr("New Private Window"),
            "New Incognito Window": qsTr("New Private Window"),
            "Preferences": qsTr("Settings"),
            "Settings": qsTr("Settings")
        })

    function actionName(name: string): string {
        return Object.prototype.hasOwnProperty.call(root.commonActions, name) ? root.commonActions[name] : name;
    }

    function nameFor(appId: string): string {
        const entry = lookup(appId);
        return entry ? root.displayName(entry) : appId;
    }
}
