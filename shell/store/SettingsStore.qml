pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Grassfield.Ui
import "CaptureLocation.js" as CaptureLocation
import "../lib/DesktopNames.js" as DesktopNames
import "../lib/WindowLayouts.js" as WindowLayouts
import "../lib/WindowSets.js" as WindowSets

// grassfield.json (contract version 1): schema, defaults, persistence. Not a singleton so that
// tests can create independent instances; the shell uses it through the Settings singleton.
// A missing or unreadable file leaves the defaults in place. The file is created on the first
// change made through a setter (Control Center, Dock menu), never otherwise. A new file holds
// every key of config/schema/grassfield.schema.json. Writes are merges: each setter records its
// dotted key in `dirty`; before writing, the file is re-read and only the dirty keys are replaced,
// so external edits (Settings app, by hand) and keys this shell does not know (not allowed by the
// schema, but never dropped) survive. The result is written atomically (a temporary file renamed
// over the target, following a symlinked grassfield.json to its target). A file that exists but
// is not valid JSON, that JSON.parse cannot round-trip (integers beyond 2^53, duplicate keys;
// JsonSafety.js, same rule as the Settings app), that is not a regular file (a FIFO, a device, a
// directory) or is larger than maxFileBytes, is never read in full and never overwritten
// (`writeBlocked`, logged once); the in-memory changes stay and the user fixes the file. A write
// that fails (a read-only directory, a full disk) keeps its change pending and is retried.
//
// Both reads of the file (the load and the fresh read before a write) are one bounded shell
// script (readScript): the file is never opened unless it is a regular file, at most maxFileBytes
// are read, and a read that hangs ends after a few seconds. The JSON adapter of Quickshell's
// FileView is not used: it reads without a limit and keeps old values.
//
// What a change costs (audit SC-01, SC-08). Every view reads its key through rawValue(), which depends on the revision of the
// key's top-level section only (`revs`): a change of material.transparency re-evaluates the material readers, not the ~150
// others, and a section whose value did not change (a reload of the same document, a setter given the value it has) moves
// no revision at all. The views that hold arrays or objects (dockPinned, wallpaper, ...) keep the very object they had while
// its value is the same (stable()), so their readers are not told of a change that is none. The file is followed through
// events, never a timer: the watch on the file (its content), a watch on the folder and on the folder of every symbolic link
// on the way to the file (a link replaced or retargeted: a stat, then a read when the file's signature changed). Only a file
// found unusable is looked at again on a timer (its back-off below). A burst of events is one read, and the shell's own
// write is read back exactly once.
Scope {
    id: root

    property string configDir: ""
    // Debounce for writes; tests use flush().
    property int saveDelay: 150

    // Where the last file that could be used is kept, as settings-last.json ("" keeps none, a test's store): what Settings offers to go back
    // to when the file is damaged (apps/settings/qml/ConfigStore.qml repair). Written once the settings have been still for keepDelay, and
    // only when they differ from what is kept.
    property string keepDir: ""
    property int keepDelay: 5000
    property string keepText: ""
    property string keptText: ""

    // The most a grassfield.json may hold (a real one is a few KiB). A larger file, or one that is not a regular file, is
    // read as malformed without reading it: lock.* fails closed to its default and nothing is written back.
    readonly property int maxFileBytes: 1048576
    // A file found unusable is looked at again this often (ms): a stat of the path, then a read when its signature changed or
    // its back-off ran out (below). A usable file is followed through the watches only (no timer).
    property int pollInterval: 10000
    // A file found unusable is re-read at once when its signature changes (or the watch reports it); while the signature stays the
    // same the full re-read backs off: pollInterval, then twice, four times, ... up to this (ms). What can still change without the
    // signature is the reader (a `head` that stalled or failed), which is worth a try now and then, not every tick: a 1 MiB+ file or
    // a FIFO cost a bounded read and parse each time. 5 minutes: a permanently unusable file costs one read per 5 minutes (against
    // one per 10 s). Trade-off: a repair that changes no signature and raises no watch event (a recovered reader) is noticed
    // within 5 minutes, not 10 s; lock.* stays at its closed default until then.
    property int badRetryCap: 300000
    // The full reads started and the stats of the path (probes) started (tests count them).
    property int fullReads: 0
    property int probes: 0
    // The coalescing window of the watches (ms): every event inside it is one read (or one stat).
    property int watchSettleMs: 50
    // A directory searched before PATH for the tools the bounded read runs (head, stat, ...): tests put a stalled or a failing
    // `head` there. Empty in the shell (never taken from the environment); a relative path is ignored.
    property string toolDir: ""
    // The longest a bounded read may take as a whole (s): its checks and its stats are outside the `timeout 5` of the read itself,
    // and one that never returned (a link into a folder on a network that stopped answering) kept the reader running for good:
    // `loaded` stayed false, and every later read and write waited behind it (stability audit ST-C07). Two reads of 5 s at
    // most, and room. A read cut here gives no status at all, which is read as "incomplete".
    property int readLimit: 15
    readonly property var toolEnvironment: root.toolDir.charAt(0) !== "/" ? ({}) : ({"PATH": root.toolDir + ":" + Quickshell.env("PATH")})
    // grassfield.json has been read at least once (also when it was malformed, too large, not a regular file or missing).
    property bool loaded: false
    // True while the file on disk could not be parsed: nothing is written until it loads again.
    property bool writeBlocked: false
    // True once a file was read and is valid (an empty file counts); false before any read and while the file on disk is
    // malformed or unreadable. Consumers that act destructively on "the settings are the defaults" wait for this, not for
    // `loaded` (which is also true for a malformed file, whose values are then only the last good ones).
    property bool validRead: false
    // True while the file read last was empty or only whitespace (validRead is true then: every key reads its default). A
    // consumer that deletes data on a default value waits for a file that says so: an empty file is what a cut write leaves.
    property bool emptyFile: false
    // True while the file on disk is valid JSON that cannot be rewritten safely (JsonSafety.unsafeReason): its values are
    // not used, the defaults are (see read()).
    property bool unsafeFile: false

    // The last document read from the file (JSON.parse of its text, the same path a fresh start takes) with the shell's own
    // pending changes on top: `memo.doc`. Every view reads from it. (Quickshell's JsonAdapter is not used: it does not replace a
    // property whose new value loosely equals the old one (0 and false, 10 and "10", 1 and true), so on a running shell an edit of
    // lock.idleMinutes from 0 to false left the auto-lock off while Settings and a restarted shell read 5; and it reads without
    // a bound.) `memo` is one constant object, never reassigned: reading it makes no binding depend on the document as a whole;
    // the views depend on the revision of their section (`revs`), moved only when that section's value changed.
    //   memo.doc    the document
    //   memo.views  the last value of each object view and its JSON (stable())
    //   memo.reads  rawValue() calls (tests count the views re-evaluated by a change)
    readonly property var memo: ({doc: {}, views: {}, reads: 0})
    // Moves on every change of the document, whatever the section (document() reads the whole of it).
    property int parsedFileRevision: 0
    // The text the document was parsed from, while nothing changed the document since (null otherwise: a local change, a part
    // dropped, a missing file). A load that reads the very same text then leaves the document and its revisions alone.
    property var parsedText: null

    // One revision per top-level section of the schema (config/schema/grassfield.schema.json), and one for any other key.
    // tests/shell/settings_churn checks that every section of the contract has its own.
    QtObject {
        id: revs
        property int version: 0
        property int appearance: 0
        property int density: 0
        property int material: 0
        property int accessibility: 0
        property int dock: 0
        property int windows: 0
        property int notifications: 0
        property int calm: 0
        property int day: 0
        property int profiles: 0
        property int lock: 0
        property int energy: 0
        property int hotCorners: 0
        property int desktop: 0
        property int desktops: 0
        property int displays: 0
        property int menubar: 0
        property int accent: 0
        property int terminal: 0
        property int keyboard: 0
        property int region: 0
        property int preview: 0
        property int privacy: 0
        property int icons: 0
        property int pointer: 0
        property int capture: 0
        property int search: 0
        property int screensaver: 0
        property int session: 0
        property int sound: 0
        property int store: 0
        property int updates: 0
        property int wallpaper: 0
        property int agents: 0
        property int jose: 0
        property int other: 0
    }
    readonly property var sectionNames: ["version", "appearance", "density", "material", "accessibility", "dock", "windows", "notifications",
        "calm", "day", "profiles", "lock", "energy", "hotCorners", "desktop", "desktops", "displays", "menubar", "accent", "terminal", "keyboard", "region", "preview", "privacy", "icons",
        "pointer", "capture", "search", "screensaver", "session", "sound", "store", "updates", "wallpaper", "agents", "jose"]

    // The revision a dotted key's readers depend on: its top-level section's, or `other`.
    function sectionOf(path: string): string {
        const dot = path.indexOf(".");
        const top = dot < 0 ? path : path.slice(0, dot);
        return root.sectionNames.indexOf(top) >= 0 ? top : "other";
    }

    function touch(section: string): void {
        revs[section] = revs[section] + 1;
        root.parsedFileRevision++;
    }

    // The readers re-evaluated since the store started (rawValue calls; tests).
    function readCount(): int {
        return root.memo.reads;
    }

    // The value of `view` as last returned while its JSON is the same: the readers of an object view are told of a change only
    // when its value changed (a binding that gives back the very object it gave signals nothing).
    function stable(view: string, value: var): var {
        const json = JSON.stringify(value);
        const last = root.memo.views[view];
        if (last !== undefined && last.json === json)
            return last.value;
        root.memo.views[view] = {json: json, value: value};
        return value;
    }

    // The stored (raw) value of a dotted key in the document, undefined when the file has none.
    function rawValue(path: string): var {
        void revs[root.sectionOf(path)];
        root.memo.reads++;
        let node = root.memo.doc;
        for (const part of path.split(".")) {
            if (node === null || node === undefined || typeof node !== "object" || Array.isArray(node))
                return undefined;
            node = node[part];
        }
        return node;
    }

    // The value of a dotted key as every reader of grassfield.json sees it (ui/Grassfield/Ui/SettingsContract.js, generated from
    // the schema; ADR-0020): a number out of range is clamped (an integer rounded first), any other invalid value, a number
    // written as a string or a boolean included, is the key's default (lock.idleMinutes: only an exact 0 is "never"; false,
    // "0", a negative number and 0.4 read 5; a value above 240 reads 240, the lock still fires). A hand-edited file may hold
    // anything and reads the same here, in a restarted shell and in the Settings app, after every reload.
    function read(path: string): var {
        // A file the Settings app refuses to edit (an integer beyond 2^53, a duplicate key: JsonSafety) shows its defaults
        // there under a banner: the shell reads the same, never the values of a file it could not rewrite safely either.
        if (root.unsafeFile && SettingsContract.DEFAULTS[path] !== undefined) {
            void revs[root.sectionOf(path)];
            return JSON.parse(JSON.stringify(SettingsContract.DEFAULTS[path]));
        }
        // A key renamed by a decision (SettingsContract.MOVED: notifications.dnd is calm.on since Q-42) reads its retired name
        // when the file has only that one, so a file written before the rename loads into the new key.
        return SettingsContract.normalize(path, SettingsContract.storedVia(p => root.rawValue(p), path));
    }

    // The value at a dotted key of `doc` (undefined when absent).
    function valueIn(doc: var, path: string): var {
        let node = doc;
        for (const part of path.split(".")) {
            if (node === null || node === undefined || typeof node !== "object" || Array.isArray(node))
                return undefined;
            node = node[part];
        }
        return node;
    }

    // Sets a dotted key of `doc` in place; true when its value changed.
    function setIn(doc: var, path: string, value: var): bool {
        if (JSON.stringify(root.valueIn(doc, path)) === JSON.stringify(value) && root.valueIn(doc, path) !== undefined)
            return false;
        const parts = path.split(".");
        let node = doc;
        for (let i = 0; i < parts.length - 1; i++) {
            if (node[parts[i]] === null || typeof node[parts[i]] !== "object" || Array.isArray(node[parts[i]]))
                node[parts[i]] = ({});
            node = node[parts[i]];
        }
        node[parts[parts.length - 1]] = value;
        return true;
    }

    // Sets a dotted key of the document (a local change, or one put back on top of a fresh load). A key given the value it has
    // moves nothing.
    function setParsed(path: string, value: var): void {
        if (!root.setIn(root.memo.doc, path, value))
            return;
        root.parsedText = null;
        root.touch(root.sectionOf(path));
    }

    // The changes being written and the changes not written yet, put on `doc` (a document just read does not hold them yet).
    // A newer value of the same key (dirty) wins.
    function overlayPending(doc: var): void {
        for (const path in root.inFlight) {
            if (!(path in root.dirty))
                root.setIn(doc, path, root.inFlight[path]);
        }
        for (const path in root.dirty)
            root.setIn(doc, path, root.dirty[path]);
    }

    // `doc` becomes the document, with the pending changes on top; only the sections whose value changed move their revision.
    function adopt(doc: var, text: var): void {
        root.overlayPending(doc);
        const old = root.memo.doc;
        const changed = {};
        for (const key in old) {
            if (!(key in doc) || JSON.stringify(old[key]) !== JSON.stringify(doc[key]))
                changed[root.sectionOf(key)] = true;
        }
        for (const key in doc) {
            if (!(key in old))
                changed[root.sectionOf(key)] = true;
        }
        root.memo.doc = doc;
        root.parsedText = text;
        for (const section in changed)
            root.touch(section);
    }

    // After each load: the file's own text is the document. An empty file is an empty document (every key its default). A file
    // that is not a JSON object leaves the last good document in place for the cosmetic keys (validRead tells it is malformed),
    // but NOT for lock.*: the idle lock fails closed there, it reads what a fresh start reads (the default 5), never the last
    // good value, which may be 0 = never.
    function takeDocument(text: string): void {
        if (root.parsedText !== null && text === root.parsedText)
            return;
        let parsed = null;
        try {
            parsed = text.trim() === "" ? {} : JSON.parse(text);
        } catch (e) {
            parsed = null;
        }
        if (parsed === null || typeof parsed !== "object" || Array.isArray(parsed)) {
            root.dropLock();
            return;
        }
        // The text is kept only while nothing pending was put on top (the same text read again is then the same document).
        const pending = Object.keys(root.dirty).length + Object.keys(root.inFlight).length > 0;
        root.adopt(parsed, pending ? null : text);
    }

    // lock.* leaves the document (fails closed to its defaults); a pending change of a lock key stays on top.
    function dropLock(): void {
        if (!("lock" in root.memo.doc))
            return;
        delete root.memo.doc.lock;
        root.parsedText = null;
        root.touch("lock");
        root.reapplyDirty();
    }

    // The file is gone: exactly a fresh start without a file. The document is empty (every key its default, lock.idleMinutes 5),
    // writes are allowed again (the next change creates the file from the defaults), and the shell's own pending changes stay
    // on top.
    function takeMissingFile(): void {
        root.unsafeFile = false;
        root.writeBlocked = false;
        root.validRead = false;
        root.emptyFile = false;
        root.adopt({}, null);
        // A change made while the file could not be used waits no longer: the next write creates the file.
        if (Object.keys(root.dirty).length > 0)
            root.save();
    }

    // The file cannot be used as it is (not a regular file, larger than maxFileBytes, or not readable): read as malformed. The
    // cosmetic keys keep their last good values, lock.* fails closed (the default, as a restart reads it), nothing is written.
    function takeBadFile(reason: string): void {
        if (!root.writeBlocked)
            console.warn("settings: " + root.filePath + " is " + reason + "; keeping the file untouched, changes will not be saved until it is fixed");
        root.writeBlocked = true;
        root.validRead = false;
        root.emptyFile = false;
        root.unsafeFile = false;
        // The sentinel no signature equals: whichever read found the file unusable (the load, or the read before a write), the poll
        // reads it again (at once when the signature changed, else with a growing pause), so the store recovers when the file or
        // the reader does, whatever the watch says (it does not report the repair of a symlink to a device, a directory, ...).
        root.lastSignature = "!";
        // The signature it was found at is not known here (applyRead sets it); until then the next poll reads it once more.
        root.badSignature = "";
        root.badLevel = 0;
        root.badTicks = 0;
        saveTimer.stop();
        retryTimer.stop();
        root.dropLock();
        root.reapplyDirty();
    }

    readonly property string appearance: read("appearance")
    readonly property string density: read("density")
    readonly property real transparency: read("material.transparency")
    readonly property string materialProfile: read("material.profile")
    // The Mist's level (Settings > Appearance > Material; cahier des charges Q-8, docs/design-system.md section 4.2): "opaque",
    // "mist" (the default) or "light" (Light Mist).
    readonly property string mistLevel: read("material.level")
    // This computer draws without a graphics card and the shell lowered the effects once (services/Drawing.qml).
    readonly property bool materialLowered: read("material.lowered")
    readonly property bool reduceTransparency: read("accessibility.reduceTransparency")
    readonly property bool reduceMotion: read("accessibility.reduceMotion")
    readonly property bool increaseContrast: read("accessibility.increaseContrast")
    // Text size multiplier of the shell's text (Settings > Accessibility > Display), 1 to 1.3; a hand-edited value is clamped.
    readonly property real textSize: read("accessibility.textSize")
    readonly property bool zoomOn: read("accessibility.zoom")
    readonly property real zoomLevel: read("accessibility.zoomLevel")
    // A filter over every colour (Settings > Accessibility > Display > Colour Filters; platform/ColorFilter.qml).
    readonly property bool colorFilterOn: read("accessibility.colorFilter")
    readonly property string colorFilterKind: read("accessibility.colorFilterKind")
    readonly property real colorFilterStrength: read("accessibility.colorFilterStrength")
    // The picture turns with the computer (Settings > Displays), and the lock that keeps it as it is (Quick Settings).
    readonly property bool autoRotate: read("displays.autoRotate")
    readonly property bool rotationLocked: read("displays.rotationLocked")
    // The apps of last time start again at login (Settings > General > Login Items).
    readonly property bool reopenApps: read("session.reopenApps")
    // The keyboard on the screen (Settings > Accessibility > Keyboard; services/OnScreenKeyboard.qml).
    readonly property bool onScreenKeyboard: read("accessibility.onScreenKeyboard")
    // Flash the screen edge on an alert sound (Settings > Accessibility > Hearing; cahier des charges section 13, Q-27).
    readonly property bool visualAlert: read("accessibility.visualAlert")
    // Orca reads the screen aloud (Settings > Accessibility > Screen Reader; services/ScreenReader.qml).
    readonly property bool screenReader: read("accessibility.screenReader")
    // Show Clicks all the time (Settings > Accessibility > Display; ADR-0079 section 5), and while the screen is recorded (the capture
    // toolbar's Options, below).
    readonly property bool showClicks: read("accessibility.showClicks")
    // Find Pointer by a shake (Settings > Accessibility > Display; ADR-0079 section 5).
    readonly property bool findPointer: read("accessibility.findPointer")
    // Tile size of the Dock in px (Settings > Size); a hand-edited value is clamped to the slider range.
    readonly property int dockSize: read("dock.size")
    // Screen edge of the Dock (Settings > Position on screen).
    readonly property string dockPosition: read("dock.position")
    // The Dock's form (cahier des charges R-4.2.6, Settings > Desktop & Dock > Dock form): "horizon" (the default), "shelf" or
    // "open" (Open air, Q-58); the same on every display. There is no magnification (R-4.2.1): a file that still holds dock.magnification or
    // dock.magnificationEnabled keeps them, unread.
    readonly property string dockForm: read("dock.form")
    readonly property bool dockAutohide: read("dock.autohide")
    readonly property bool dockAllDisplays: read("dock.allDisplays")
    readonly property var dockOutputs: read("dock.outputs")
    readonly property var menubarOutputs: read("menubar.outputs")
    readonly property var hotCornersOutputs: read("hotCorners.outputs")
    readonly property bool dockShowRecents: read("dock.showRecents")
    readonly property bool dockMinimizeIntoApp: read("dock.minimizeIntoApp")
    readonly property bool dockClickMinimizes: read("dock.clickMinimizes")
    readonly property bool dockAnimateOpening: read("dock.animateOpening")
    readonly property bool dockShowIndicators: read("dock.showIndicators")
    // The Dock's lines count the windows of the current desktop only (cahier des charges R-4.2.5): off by default.
    readonly property bool dockCurrentDesktopOnly: read("dock.currentDesktopOnly")
    // End Task in the Dock menus of running apps (ADR-0038 AQ5, AM63): off by default, as Windows' own.
    readonly property bool dockEndTask: read("dock.endTask")
    // The clipboard history in Search (ADR-0034): off until allowed; retention of unpinned items; the opt-in history store; the
    // Clear Clipboard History marks the Settings app writes (milliseconds since the epoch; a change clears).
    readonly property bool clipboardEnabled: read("search.clipboard.enabled")
    readonly property string clipboardRetention: read("search.clipboard.retention")
    readonly property bool clipboardKeepOnDisk: read("search.clipboard.keepOnDisk")
    readonly property real clipboardClearedAt: read("search.clipboard.clearedAt")
    readonly property real clipboardPinnedClearedAt: read("search.clipboard.pinnedClearedAt")
    // Album covers a player names by an https address (Now Playing): fetched from that site, or never (Q-153). On by default.
    readonly property bool privacyOnlineArtwork: read("privacy.onlineArtwork")
    // Software Update's automatic checks (ADR-0033 d.5): on by default; opening the pane checks whatever this says.
    readonly property bool updatesAutomaticCheck: read("updates.automaticCheck")
    // Apps the person cannot see get less CPU and I/O (ADR-0048, Settings > Battery > Options…): on by default.
    readonly property bool energySlowHiddenApps: read("energy.slowHiddenApps")
    // Sound effects (ADR-0047 part B and A-1): the alert's id and volume, where effects play, interface sounds, volume feedback,
    // the notification sound.
    readonly property string soundAlert: read("sound.alert")
    readonly property real soundAlertVolume: read("sound.alertVolume")
    readonly property string soundEffectsOutput: read("sound.effectsOutput")
    readonly property bool soundUiEffects: read("sound.uiEffects")
    readonly property bool soundVolumeFeedback: read("sound.volumeFeedback")
    readonly property bool soundAbove100: read("sound.above100")
    // A sound when a notification banner is posted (Q-38).
    readonly property bool soundNotifications: read("sound.notifications")
    // A default list of an earlier release (a file written by it holds it) reads as the current default: Files is the fixed
    // first tile now, Nautilus is no default any more, and Grassfield's Terminal takes foot's place (ADR-0102; same rule as
    // DockModel.migratePinned). Any other list, a
    // user's own, is returned as it is. Nothing is written back. The Dock owns this key and its recent list and stack options.
    // The object views below keep their identity while their value is the same (stable()): a change of dock.size does not tell
    // the Dock's pinned, recent and folder readers (each rebuilds every Dock) of a change.
    readonly property var dockPinned: {
        const stored = rawValue("dock.pinned");
        const list = stringList(stored === undefined ? SettingsContract.ALL_DEFAULTS["dock.pinned"] : stored);
        const old = list.join("\n");
        return stable("dockPinned", old === "foot\nchromium\norg.gnome.Nautilus" || old === "chromium\nfoot\norg.grassfield.Settings"
            || old === "sanaga\ngrassfield-notes\nfoot\norg.grassfield.Settings"
            ? ["sanaga", "grassfield-notes", "org.grassfield.Terminal", "org.grassfield.Settings"] : list);
    }
    readonly property var dockRecent: stable("dockRecent", stringList(rawValue("dock.recent")))
    readonly property var dockFolders: stable("dockFolders", read("dock.folders"))
    readonly property var dockStackOptions: {
        const stored = rawValue("dock.stackOptions");
        return stable("dockStackOptions", stored !== null && typeof stored === "object" && !Array.isArray(stored) ? stored : ({}));
    }
    readonly property string titlebarDoubleClick: read("windows.titlebarDoubleClick")
    // The side of a window its capsule sits on (cahier des charges R-4.1.5): "left" (the default) or "right".
    readonly property string controlsSide: read("windows.controlsSide")
    readonly property bool windowsTilingEdges: read("windows.tilingEdges")
    readonly property bool windowsTilingMenuBar: read("windows.tilingMenuBar")
    readonly property bool windowsTilingOptionDrag: read("windows.tilingOptionDrag")
    readonly property bool windowsTilingJoin: read("windows.tilingJoin")
    readonly property bool windowsTilingShiftDrag: read("windows.tilingShiftDrag")
    readonly property bool windowsTilingStrip: read("windows.tilingStrip")
    readonly property bool windowsTilingMargins: read("windows.tilingMargins")
    readonly property bool windowsTilingLayouts: read("windows.tilingLayouts")
    readonly property bool windowsTilingSuggestions: read("windows.tilingSuggestions")
    readonly property bool windowsTilingGroups: read("windows.tilingGroups")
    // The person's own window layouts (R-6.14.2; ADR-0079 section 2; docs/specs/tiling.md TL36): [{id, name, zones}], cleaned on
    // read (WindowLayouts.fromStored). The shell owns the key: the Layout Editor writes it.
    readonly property var windowLayouts: stable("windowLayouts", WindowLayouts.fromStored(rawValue("windows.layouts"), Tokens.tilingLayoutNameMax, Tokens.tilingMinZoneSpan))
    // The stored choices of an active layout (TL38), as they are: services/Layouts reads them against the layouts there are.
    readonly property var activeLayoutsDisplays: stable("activeLayoutsDisplays", rawValue("windows.activeLayouts.displays") ?? [])
    readonly property var activeLayoutsDesktops: stable("activeLayoutsDesktops", rawValue("windows.activeLayouts.desktops") ?? [])
    // Mise en place: the person's sets of apps with their places (R-6.14.9; ADR-0079 section 4; docs/specs/window-tools.md § 3), cleaned on
    // read (WindowSets.fromStored). The shell owns the key: services/WindowSets writes it.
    readonly property var windowSets: stable("windowSets", WindowSets.fromStored(rawValue("windows.sets"), Tokens.overviewDesktopNameMax))
    // Work groups (R-6.18.6; ADR-0115; docs/specs/profiles.md): whether a new window goes to its group's desktop, and the person's own word on
    // an app, [{app, group}].
    readonly property bool windowsGroupsAuto: read("windows.groups.auto")
    readonly property var windowsGroupsApps: stable("windowsGroupsApps", read("windows.groups.apps"))
    readonly property bool windowsStages: read("windows.stages")
    readonly property bool windowsRebuildExtension: read("windows.rebuildExtension")
    readonly property string dockEffect: read("windows.dockEffect")
    // Calm (cahier des charges section 13, Q-42: Calm and Quiet are one mode): its switch, its schedule and its allowed apps.
    readonly property bool calmOn: read("calm.on")
    readonly property bool calmScheduled: read("calm.scheduled")
    readonly property int calmFrom: read("calm.from")
    readonly property int calmUntil: read("calm.until")
    readonly property string calmDays: read("calm.days")
    readonly property var calmAllowedApps: stable("calmAllowedApps", read("calm.allowedApps"))
    // Your Day (R-6.19.10; ADR-0116; docs/specs/day.md): the Feed's card, the morning's notice and its minute, the minutes before an event.
    readonly property bool dayCard: read("day.card")
    readonly property bool dayNotice: read("day.notice")
    readonly property int dayAt: read("day.at")
    readonly property int dayMeetings: read("day.meetings")
    // Profiles (R-6.18.1; ADR-0115; ui/Grassfield/Ui/ProfileRules.js): the one that is on, "" for none, and the list.
    readonly property string profilesActive: read("profiles.active")
    readonly property var profilesList: stable("profilesList", read("profiles.list"))
    readonly property var notificationsAppPreviews: stable("notificationsAppPreviews", read("notifications.appPreviews"))
    readonly property var notificationsAppStyles: stable("notificationsAppStyles", read("notifications.appStyles"))
    readonly property string notificationsHistory: read("notifications.history")
    readonly property string notificationsPreviews: read("notifications.previews")
    readonly property bool desktopShowIcons: read("desktop.showIcons")
    readonly property string desktopIconSize: read("desktop.iconSize")
    readonly property string desktopSortBy: read("desktop.sortBy")
    readonly property bool desktopShowVolumes: read("desktop.showVolumes")
    readonly property bool desktopGroupKinds: read("desktop.groupKinds")
    // Named desktops (cahier des charges § 6.4; ADR-0070): {workspace id: name}, from the stored list [{id, name}] cleaned on read
    // (DesktopNames.fromStored: desktop ids only, one line of plain text of at most overview.desktopNameMax characters, at most 64
    // names). The shell owns the key.
    readonly property var desktopNames: stable("desktopNames", DesktopNames.fromStored(rawValue("desktops.names"), Tokens.overviewDesktopNameMax))
    // The remembered choices of the main display, one per set of connected displays (DisplayRole.js, ADR-0044).
    readonly property var displaysMain: stable("displaysMain", read("displays.main"))
    readonly property bool menubarShowBackground: read("menubar.showBackground")
    readonly property string menubarAutoHide: read("menubar.autoHide")
    readonly property bool menubarShowNowPlaying: read("menubar.showNowPlaying")
    // The Agent Usage item, off by default; it reads Omarchy's agent-usage records.
    readonly property bool menubarShowAgentUsage: read("menubar.showAgentUsage")
    readonly property bool menubarShowSearch: read("menubar.showSearch")
    readonly property bool menubarShowWifi: read("menubar.showWifi")
    readonly property bool menubarShowSound: read("menubar.showSound")
    readonly property bool menubarShowBattery: read("menubar.showBattery")
    readonly property bool menubarShowBatteryPercentage: read("menubar.showBatteryPercentage")
    readonly property bool menubarShowCalm: read("menubar.showCalm")
    // The Screen Capture item, off by default: it opens the capture toolbar.
    readonly property bool menubarShowScreenCapture: read("menubar.showScreenCapture")
    // The World Clock item, and its cities besides your own (tzdata zone names, in order).
    readonly property bool menubarShowWorldClock: read("menubar.showWorldClock")
    readonly property bool menubarShowJose: read("menubar.showJose")
    readonly property var menubarWorldClockZones: stable("menubarWorldClockZones", read("menubar.worldClockZones"))
    // The System Stats item, off by default (Q-125): nothing is read while it is off.
    readonly property bool menubarShowSystemStats: read("menubar.showSystemStats")
    // The desktop's name, leftmost in the status area (on by default; the owner may remove it).
    readonly property bool menubarShowDesktop: read("menubar.showDesktop")
    readonly property string menubarClockDate: read("menubar.clockDate")
    readonly property bool menubarClockShowAmPm: read("menubar.clockShowAmPm")
    readonly property bool menubarClockFlashSeparators: read("menubar.clockFlashSeparators")
    readonly property bool menubarShowTrayItems: read("menubar.showTrayItems")
    readonly property int menubarRecentItems: read("menubar.recentItems")
    readonly property bool menubarClockShowDayOfWeek: read("menubar.clockShowDayOfWeek")
    readonly property string menubarClockHours: read("menubar.clockHours")
    readonly property bool menubarClockShowSeconds: read("menubar.clockShowSeconds")
    readonly property string accentColor: read("accent.color")
    readonly property string accentHighlight: read("accent.highlight")
    // Settings > Appearance > Terminal and Developer Apps (ADR-0045 OC-11): Omarchy's theme follows the effective appearance
    // (services/TerminalTheme.qml runs grassfield-terminal-theme); the two Omarchy theme names, as omarchy-theme-list prints them.
    readonly property bool terminalMatchAppearance: read("terminal.matchAppearance")
    readonly property string terminalLightTheme: read("terminal.lightTheme")
    readonly property string terminalDarkTheme: read("terminal.darkTheme")
    readonly property string terminalTheme: read("terminal.theme")
    // automatic | mac | pc (Settings > Keyboard): how menus label shortcuts; "automatic" follows the device (MenuShortcut.style).
    readonly property string keyboardShortcutStyle: read("keyboard.shortcutStyle")
    // Settings > Keyboard > Input Sources: the Input menu of the menu bar (it exists from two input sources on).
    readonly property bool keyboardShowInputMenu: read("keyboard.showInputMenu")
    // Settings > Keyboard > Dictation (ADR-0045 OC-5): Ctrl-Super-X runs voxtype; bindings.lua reads the file itself at each press.
    readonly property bool keyboardDictation: read("keyboard.dictation")
    // auto | a locale name ("fr_CH"), and auto | monday … sunday (Settings > General > Language & Region): the formats of dates,
    // times and numbers, and the first day of the week in the calendars.
    readonly property string regionFormats: read("region.formats")
    readonly property string regionFirstDayOfWeek: read("region.firstDayOfWeek")
    readonly property string iconMode: read("icons.mode")
    readonly property string iconTint: read("icons.tint")
    readonly property string folderColor: read("icons.folderColor")
    readonly property int pointerSize: read("pointer.size")
    readonly property string pointerOutlineColor: read("pointer.outlineColor")
    readonly property string pointerFillColor: read("pointer.fillColor")
    readonly property int doubleClickMs: read("pointer.doubleClickMs")
    readonly property bool openWithOneClick: read("pointer.openWithOneClick")
    // The wallpaper settings, complete and valid (WallpaperConfig.normalize: an invalid field reads as its default).
    // The shell only reads them; the Settings app writes them.
    readonly property var wallpaper: stable("wallpaper", root.unsafeFile ? WallpaperConfig.normalize({}) : WallpaperConfig.normalize({
        source: rawValue("wallpaper.source"),
        path: rawValue("wallpaper.path"),
        color: rawValue("wallpaper.color"),
        fit: rawValue("wallpaper.fit"),
        interval: rawValue("wallpaper.interval"),
        shuffle: rawValue("wallpaper.shuffle"),
        videoOnBattery: rawValue("wallpaper.videoOnBattery"),
        online: rawValue("wallpaper.online"),
        artwork: rawValue("wallpaper.artwork"),
        artworkVariant: rawValue("wallpaper.artworkVariant"),
        moving: rawValue("wallpaper.moving"),
        outputs: rawValue("wallpaper.outputs")
    }))
    // Minutes of inactivity before the session locks, 0 = never. An invalid value is the default 5, never 0 (fail closed:
    // false or "0" in a hand-edited file must not switch the auto-lock off).
    readonly property int lockIdleMinutes: read("lock.idleMinutes")
    // Minutes without input before the displays turn off while unlocked, on battery and on the power adapter; 0 = never.
    readonly property int lockDisplayOffBattery: read("lock.displayOffBattery")
    // When a display that turned off for inactivity locks the session (ADR-0040 IQ-T4 A): "immediately" ... "never".
    readonly property string lockRequirePasswordAfterDisplayOff: read("lock.requirePasswordAfterDisplayOff")
    readonly property int lockDisplayOffPower: read("lock.displayOffPower")
    // The lock screen shows the account's name and picture, and the user's message (plain text, one line).
    readonly property bool lockShowUser: read("lock.showUser")
    readonly property bool lockShowMessage: read("lock.showMessage")
    readonly property string lockMessage: read("lock.message")
    // On the power adapter (or without a battery) the computer does not sleep by itself once the displays are off
    // (Settings > Energy). Sleep only: never read by a lock decision (shell/security/idle).
    readonly property bool energyPreventSleep: read("energy.preventSleep")
    // On battery: minutes without input before the computer sleeps; 0 = never. Sleep only, as above.
    readonly property int energyBatterySleepMinutes: read("energy.batterySleepMinutes")
    // Closing the lid, by power source: "sleep" or "stay" (services/LidChoice.qml). The session locks either way.
    readonly property string energyLidOnBattery: read("energy.lidOnBattery")
    readonly property string energyLidOnPower: read("energy.lidOnPower")
    // The kinds of results Search shows (Settings > Search > Search Results), and the last Delete Search History (milliseconds
    // since the epoch, 0 = never; a real: it does not fit an int).
    readonly property bool searchShowApps: read("search.showApps")
    readonly property bool searchShowDocuments: read("search.showDocuments")
    readonly property bool searchShowRecents: read("search.showRecents")
    readonly property bool searchShowCalculator: read("search.showCalculator")
    readonly property bool searchShowConversions: read("search.showConversions")
    readonly property bool searchShowSettings: read("search.showSettings")
    readonly property bool searchShowCommands: read("search.showCommands")
    readonly property real searchHistoryResetAt: read("search.historyResetAt")
    // The command palette (ADR-0067 D-8): scripts in Search and the script folders the person added (Settings > Search).
    readonly property bool searchShowScripts: read("search.showScripts")
    readonly property var searchScriptFolders: stable("searchScriptFolders", read("search.scriptFolders"))
    readonly property bool searchLocalModelEnabled: read("search.localModel.enabled")
    readonly property string searchLocalModelModel: read("search.localModel.model")
    // José (ADR-0123): who answers (Q-193), and what is read aloud.
    readonly property string joseAnswersWith: read("jose.answersWith")
    readonly property string joseScarf: read("jose.scarf")
    readonly property bool joseAtText: read("jose.atText")
    readonly property bool joseReadAloud: read("jose.readAloud")
    // What she may look through when she is asked to (docs/specs/jose.md section 9).
    readonly property bool joseLooksInMemos: read("jose.looksIn.memos")
    readonly property bool joseLooksInMessages: read("jose.looksIn.messages")
    readonly property bool joseLooksInNotifications: read("jose.looksIn.notifications")
    // Act (ADR-0094 D-4): the session answers the person's own agent.
    readonly property bool agentsEnabled: read("agents.enabled")
    // The screen saver (Settings > Wallpaper > Screen Saver, ADR-0032): its delay in minutes (0 = never), which one, and the
    // slideshow's folder ("" = the Pictures folder).
    readonly property int screenSaverIdleMinutes: read("screensaver.idleMinutes")
    readonly property string screenSaverKind: read("screensaver.kind")
    readonly property string screenSaverFolder: read("screensaver.folder")
    // The capture toolbar (Shift-Super-5, ADR-0045 OC-1): the mode chosen last and its Options menu (Save to, Timer, Microphone,
    // Show Mouse Pointer). The toolbar writes them; no Settings pane shows them.
    readonly property string captureMode: read("capture.mode")
    // Save to (capture.location; capture.saveTo is the older key, read only while location is absent: CaptureLocation.effective,
    // which keeps its documents, clipboard and preview and moves its desktop, the old default, to the Screenshots folder).
    readonly property string captureLocation: CaptureLocation.effective(rawValue("capture.location"), rawValue("capture.saveTo"), root.unsafeFile, captureFolder)
    readonly property string captureFolder: read("capture.folder")
    // The older key as the contract reads it (the settings vectors; nothing else reads it).
    readonly property string captureSaveTo: read("capture.saveTo")
    readonly property string captureTimer: read("capture.timer")
    readonly property string captureMicrophone: read("capture.microphone")
    readonly property bool captureShowPointer: read("capture.showPointer")
    // The last frame of the Selected Portion modes per display ("NAME=x,y,w,h;..."; CaptureModel.parseSelections reads it).
    readonly property string captureLastSelection: read("capture.lastSelection")
    // Options > Keep the Last Area (default on): the Selected Portion frame opens on the last one, and the last one is kept.
    readonly property bool captureRememberSelection: read("capture.rememberSelection")
    // The capture suite's options (ADR-0066 D-11); the Screenshot app and the helper read the same keys.
    readonly property bool captureShowThumbnail: read("capture.showThumbnail")
    readonly property int captureThumbnailSeconds: read("capture.thumbnailSeconds")
    readonly property string captureThumbnailSide: read("capture.thumbnailSide")
    readonly property bool captureFreeze: read("capture.freeze")
    // Pick Colour's form of the colour (ADR-0079 section 3.2), chosen in its bar.
    readonly property string captureColorFormat: read("capture.colorFormat")
    readonly property bool captureHideDesktopIcons: read("capture.hideDesktopIcons")
    readonly property bool captureRecordCalm: read("capture.recordCalm")
    readonly property bool captureShowClicks: read("capture.showClicks")


    readonly property string hotCornerTopLeft: read("hotCorners.topLeft")
    readonly property string hotCornerTopRight: read("hotCorners.topRight")
    readonly property string hotCornerBottomLeft: read("hotCorners.bottomLeft")
    readonly property string hotCornerBottomRight: read("hotCorners.bottomRight")

    // A stored tile size: a whole number inside the slider's range (dock.sizeMin..dock.sizeMax); anything that is not a number reads
    // as the default size (same rule as Geometry.clampSize, which the Dock uses for the live resize).
    function tileSize(value: var): int {
        return typeof value === "number" && isFinite(value) ? Math.round(Math.max(Tokens.dockSizeMin, Math.min(Tokens.dockSizeMax, value))) : Tokens.dockIconSize;
    }

    // A stored Dock edge: left or right, anything else is the bottom (Geometry.normalizeEdge).
    function dockEdge(value: var): string {
        return value === "left" || value === "right" ? value : "bottom";
    }

    // Hot corner action clamped to the schema enum.
    function cornerAction(value: var): string {
        return ["none", "overview", "notifications", "apps", "lock"].indexOf(value) >= 0 ? value : "none";
    }

    function stringList(list: var): var {
        const out = [];
        const n = list && typeof list.length === "number" ? list.length : 0;
        for (let i = 0; i < n; i++) {
            if (typeof list[i] === "string" && list[i] !== "")
                out.push(list[i]);
        }
        return out;
    }

    function clampNumber(value: var, min: real, max: real, fallback: real): real {
        const n = Number(value);
        return isFinite(n) ? Math.max(min, Math.min(max, n)) : fallback;
    }

    signal saved
    signal loadedFile

    function setAppearance(value: string): void {
        change("appearance", value === "light" || value === "auto" ? value : "dark");
    }

    function setJoseScarf(value: string): void {
        change("jose.scarf", value);
    }

    function setTransparency(value: real): void {
        change("material.transparency", Math.max(0, Math.min(1, value)));
    }

    function setReduceTransparency(value: bool): void {
        change("accessibility.reduceTransparency", value);
    }

    function setReduceMotion(value: bool): void {
        change("accessibility.reduceMotion", value);
    }

    // What a computer without a graphics card gets, or gives back (services/DrawingLogic.js): only these three keys.
    function applyDrawing(changes: var): void {
        for (const key of ["material.lowered", "material.level", "accessibility.reduceMotion"]) {
            if (changes[key] !== undefined)
                change(key, SettingsContract.normalize(key, changes[key]));
        }
    }

    // A picture as the wallpaper: of `screen` when it has one of its own (WallpaperConfig.sourceOverridden), else of every display.
    function setWallpaperPicture(path: string, screen: var): void {
        const display = screen ? DisplayScope.identity(screen) : null;
        if (display !== null && WallpaperConfig.sourceOverridden(root.wallpaper.outputs, display)) {
            change("wallpaper.outputs", WallpaperConfig.withOutput(root.wallpaper.outputs, display, {source: "file", path: path}));
            return;
        }
        change("wallpaper.source", "file");
        change("wallpaper.path", path);
    }

    // What a profile says of the wallpaper, or gives back (services/Profiles.qml): the source and the values the sources read. A display with
    // a wallpaper of its own keeps it.
    function setWallpaperChoice(choice: var): void {
        for (const key of ["artwork", "color", "path", "source"]) {
            if (choice[key] !== undefined && SettingsContract.validate("wallpaper." + key, choice[key]) === "")
                change("wallpaper." + key, choice[key]);
        }
    }

    function setProfilesActive(id: string): void {
        if (SettingsContract.validate("profiles.active", id) === "")
            change("profiles.active", id);
    }

    function setWindowsGroupsAuto(value: bool): void {
        change("windows.groups.auto", value);
    }

    function setScreenReader(value: bool): void {
        change("accessibility.screenReader", value);
    }

    function setIncreaseContrast(value: bool): void {
        change("accessibility.increaseContrast", value);
    }

    function setZoom(value: bool): void {
        change("accessibility.zoom", value);
    }

    function setOnScreenKeyboard(value: bool): void {
        change("accessibility.onScreenKeyboard", value);
    }

    function setRotationLocked(value: bool): void {
        change("displays.rotationLocked", value);
    }

    function setColorFilter(value: bool): void {
        change("accessibility.colorFilter", value);
    }

    function setShowClicks(value: bool): void {
        change("accessibility.showClicks", value);

    }

    function setZoomLevel(value: real): void {
        change("accessibility.zoomLevel", clampNumber(Math.round(value * 2) / 2, 1.5, 5, 2));
    }

    function setTextSize(value: real): void {
        change("accessibility.textSize", clampNumber(value, 1, 1.3, 1));
    }

    function setDensity(value: string): void {
        change("density", value === "compact" || value === "dense" ? value : "comfort");
    }

    function setDockAutohide(value: bool): void {
        change("dock.autohide", value);
    }

    function setDockSize(value: real): void {
        change("dock.size", tileSize(value));
    }

    function setDockPosition(value: string): void {
        change("dock.position", dockEdge(value));
    }

    // A form the contract does not know is the default form.
    function setDockForm(value: string): void {
        change("dock.form", SettingsContract.validate("dock.form", value) === "" ? value : SettingsContract.DEFAULTS["dock.form"]);
    }

    function setDockOutputs(list: var): void {
        change("dock.outputs", list);
    }

    function setDockPinned(list: var): void {
        change("dock.pinned", list);
    }

    function setMenubarShowWorldClock(on: bool): void {
        change("menubar.showWorldClock", on);
    }

    function setMenubarWorldClockZones(list: var): void {
        change("menubar.worldClockZones", stringList(list));
    }

    function setDockRecent(list: var): void {
        change("dock.recent", stringList(list));
    }

    function setDockFolders(list: var): void {
        change("dock.folders", stringList(list));
    }

    // Options of the stacks as a whole ({path: {sort, view}}, already normalized by Stacks.withOption; the retired `display` and
    // `fan` of an older file are the Dock's to read past, R-4.2.3).
    function setDockStackOptions(options: var): void {
        change("dock.stackOptions", options && typeof options === "object" ? options : ({}));
    }

    // The names of the desktops ({workspace id: name}, as DesktopNames.renamed or forgotten made it), stored as the list
    // [{id, name}] in id order, cleaned again.
    function setDesktopNames(names: var): void {
        change("desktops.names", DesktopNames.toStored(names, Tokens.overviewDesktopNameMax));
    }

    // The person's window layouts (WindowLayouts, the Layout Editor's Save), cleaned again.
    function setWindowLayouts(layouts: var): void {
        change("windows.layouts", WindowLayouts.fromStored(layouts, Tokens.tilingLayoutNameMax, Tokens.tilingMinZoneSpan));
    }

    // The active layouts (WindowLayouts.activeFor): of the displays, {identity: layout id}, and of the desktops, {workspace id:
    // layout id}.
    function setActiveLayoutsDisplays(displays: var): void {
        change("windows.activeLayouts.displays", WindowLayouts.activeDisplaysToStored(displays));
    }

    function setActiveLayoutsDesktops(desktops: var): void {
        change("windows.activeLayouts.desktops", WindowLayouts.activeDesktopsToStored(desktops));
    }

    // The sets of Mise en place (WindowSets: added, renamed, removed), cleaned again.
    function setWindowSets(sets: var): void {
        change("windows.sets", WindowSets.fromStored(sets, Tokens.overviewDesktopNameMax));
    }

    // corner: topLeft | topRight | bottomLeft | bottomRight.
    function setHotCorner(corner: string, action: string): void {
        if (["topLeft", "topRight", "bottomLeft", "bottomRight"].indexOf(corner) < 0)
            return;
        change("hotCorners." + corner, cornerAction(action));
    }

    function setStagesEnabled(value: bool): void {
        change("windows.stages", value);
    }

    // The Clipboard view's first-use prompt: "Allow" (ADR-0034 CB-6).
    function setClipboardEnabled(value: bool): void {
        change("search.clipboard.enabled", value);
    }

    function setDesktopShowIcons(value: bool): void {
        change("desktop.showIcons", value);
    }

    function setDesktopIconSize(value: string): void {
        change("desktop.iconSize", value);
    }

    function setDesktopSortBy(value: string): void {
        change("desktop.sortBy", value);
    }

    function setDesktopGroupKinds(value: bool): void {
        change("desktop.groupKinds", value);
    }

    function setMenubarShowBackground(value: bool): void {
        change("menubar.showBackground", value);
    }

    function setMenubarAutoHide(value: string): void {
        change("menubar.autoHide", ["always", "desktop", "fullscreen", "never"].indexOf(value) >= 0 ? value : "fullscreen");
    }

    function setAccentColor(value: string): void {
        change("accent.color", Accent.normalize(value));
    }

    function setIconMode(value: string): void {
        change("icons.mode", IconModes.normalizeMode(value));
    }

    function setIconTint(value: string): void {
        change("icons.tint", IconModes.validTint(value) ? value : "accent");
    }

    function setFolderColor(value: string): void {
        change("icons.folderColor", FolderStyle.normalizeColor(value));
    }

    function setPointerSize(value: int): void {
        change("pointer.size", PointerSize.snap(value));
    }

    function setCalmOn(value: bool): void {
        change("calm.on", value);
    }

    // One app's Show previews: always | unlocked | never, or "default" to follow the global setting again.
    function setNotificationsAppPreview(app: string, value: string): void {
        change("notifications.appPreviews", NotificationPrefs.withValue(notificationsAppPreviews, app, value));
    }

    function setNotificationsPreviews(value: string): void {
        change("notifications.previews", ["always", "unlocked", "never"].indexOf(value) >= 0 ? value : "unlocked");
    }

    // The capture toolbar's mode and options (capture.*): a value outside the schema's list is refused, the key left as it is.
    function setCaptureOption(key: string, value: var): void {
        const path = "capture." + key;
        if (SettingsContract.RULES[path] === undefined || SettingsContract.validate(path, value) !== "")
            return;
        change(path, value);
    }

    // Keys the shell changed since its last write: dotted path -> value. Only these are merged into
    // the file, so edits made elsewhere (Settings app, by hand) survive.
    property var dirty: ({})

    // Setter helper: update the in-memory document and remember the key for the next merge.
    function change(path: string, value: var): void {
        setParsed(path, value);
        const d = dirty;
        d[path] = value;
        dirty = d;
        save();
    }

    // A reload from disk replaces the document; put pending local changes back on top (the changes being written too: a read
    // that began before their write landed does not hold them yet). A newer value of the same key (dirty) wins.
    function reapplyDirty(): void {
        for (const path in inFlight) {
            if (!(path in dirty))
                setParsed(path, inFlight[path]);
        }
        for (const path in dirty)
            setParsed(path, dirty[path]);
    }

    // Merge the dirty keys into the file as it is on disk right now (fresh read, bounded) and write the
    // result atomically. Keys the shell does not know are kept as they are. A file that is
    // missing or empty is created from the schema defaults. A malformed, oversized or non-regular file is never written.
    function writeMerged(): void {
        // Nothing to merge (a flush or a timer after the change was written already): the file is not written again.
        if (writeBlocked || Object.keys(dirty).length === 0)
            return;
        // A read or a write of the previous change is still running: this one follows when it ends (saveTimer).
        if (diskRead.running || writer.running) {
            saveTimer.restart();
            return;
        }
        diskRead.command = root.readCommand();
        diskRead.running = true;
    }

    // The whole document as the shell has it: the defaults with the file's own values over them (tests and diagnostics; the
    // views read single keys through read()).
    function document(): var {
        const merged = defaultDocument();
        const overlay = (base, over) => {
            for (const key in over) {
                if (base[key] !== null && typeof base[key] === "object" && !Array.isArray(base[key]) && over[key] !== null && typeof over[key] === "object" && !Array.isArray(over[key]))
                    overlay(base[key], over[key]);
                else
                    base[key] = over[key];
            }
        };
        void root.parsedFileRevision;
        overlay(merged, JSON.parse(JSON.stringify(root.memo.doc)));
        return merged;
    }

    // The document of a fresh file: every key of the schema (nested) at its default, the contract version first.
    function defaultDocument(): var {
        const doc = {version: SettingsContract.VERSION};
        for (const path in SettingsContract.ALL_DEFAULTS) {
            const parts = path.split(".");
            let node = doc;
            for (let i = 0; i < parts.length - 1; i++) {
                if (node[parts[i]] === undefined)
                    node[parts[i]] = {};
                node = node[parts[i]];
            }
            node[parts[parts.length - 1]] = JSON.parse(JSON.stringify(SettingsContract.ALL_DEFAULTS[path]));
        }
        return doc;
    }

    // Second half of writeMerged(), once the fresh read is in (its output: a status line, a signature line, the text).
    function mergeInto(output: string): void {
        if (writeBlocked)
            return;
        const read = root.splitRead(output);
        if (read.status !== "ok" && read.status !== "missing") {
            // Not a regular file, too large or unreadable: nothing is written, the change stays pending.
            root.takeBadFile(root.badReason(read.status));
            return;
        }
        const text = read.status === "missing" ? "" : read.text;
        let obj = null;
        if (text.trim() === "") {
            // A missing or empty file: a fresh one holding every key at its default, built from the schema defaults.
            obj = defaultDocument();
        } else {
            try {
                obj = JSON.parse(text);
            } catch (e) {
                obj = null;
            }
            if (obj === null || typeof obj !== "object" || Array.isArray(obj)) {
                checkText(text);
                takeDocument(text);
                return;
            }
            if (JsonSafety.unsafeReason(text) !== "") {
                checkText(text);
                return;
            }
        }
        for (const path in dirty) {
            const parts = path.split(".");
            let target = obj;
            for (let i = 0; i < parts.length - 1; i++) {
                if (target[parts[i]] === null || typeof target[parts[i]] !== "object" || Array.isArray(target[parts[i]]))
                    target[parts[i]] = {};
                target = target[parts[i]];
            }
            target[parts[parts.length - 1]] = dirty[path];
        }
        // The changes being written leave `dirty`; a failed write puts them back (see writer).
        root.inFlight = dirty;
        dirty = ({});
        writer.text = JSON.stringify(obj, null, 2) + "\n";
        // With the signature of the file this text was merged into ("-": there was none): the write is refused when it changed since.
        writer.command = ["sh", "-c", root.writeScript, "sh", root.filePath, read.status === "missing" ? "-" : read.signature];
        writer.stdinEnabled = true; // closed after the previous text: open it again
        writer.running = true;
    }

    // The two bounded reads. Output: the status (ok, missing, bad, unreadable, incomplete), the signature of the file (device, inode,
    // size, mtime of what the path leads to), the folders of the symbolic links on the way to the file (each ended by \037; empty
    // for a plain file; they are watched: a link retargeted there changes what the path leads to), then the text. A file that is
    // not a regular file is not opened (a FIFO would block, a device such as /dev/zero would never end); `stat -L` and `-f`
    // follow a symlink to its target. At most $2 bytes
    // are read, a read that does not end in 5 s is cut, and the status is "ok" ONLY when the read ended without error and
    // returned exactly the size the file had: a read that was cut, failed, or met a file that changed under it is
    // "incomplete" (it would otherwise look like an empty file, whose defaults a write would put over the user's settings).
    // A read that returned another size than the stat said is tried once more (an atomic replacement between the two); a cut or failed read is not.
    // The text is held in a shell variable (at most maxFileBytes): no temporary file, so a full or unwritable $TMPDIR cannot make every read fail.
    // The whole script runs under `timeout` (readCommand, readLimit): once the file is read, the script no longer ends on that
    // signal (`trap "" TERM`), so an answer is whole or absent, never an "ok" with half the text.
    function readCommand(): var {
        return ["timeout", String(root.readLimit), "sh", "-c", root.readScript, "sh", root.filePath, String(root.maxFileBytes)];
    }
    readonly property string readScript: 'f=$1; max=$2\n'
        + 'if [ ! -e "$f" ]; then echo missing; exit 0; fi\n'
        + 'if [ ! -f "$f" ]; then echo bad; exit 0; fi\n'
        + 'for attempt in 1 2; do\n'
        + '  size=$(stat -L -c %s -- "$f" 2>/dev/null) || { echo bad; exit 0; }\n'
        + '  if [ "$size" -gt "$max" ]; then echo bad; exit 0; fi\n'
        + '  if [ ! -r "$f" ]; then echo unreadable; exit 0; fi\n'
        + '  sig=$(stat -L -c "%d:%i:%s:%y" -- "$f" 2>/dev/null) || sig=-\n'
        + '  out=$(timeout 5 head -c "$max" -- "$f" 2>/dev/null; printf "X%s" "$?")\n'
        + '  rc=${out##*X}; data=${out%X*}\n'
        + '  if [ "$rc" -ne 0 ]; then echo incomplete; exit 0; fi\n'
        + '  n=$(printf "%s" "$data" | wc -c)\n'
        + '  if [ "$n" -eq "$size" ]; then\n'
        + '    hops=\n'
        + '    if [ -L "$f" ]; then\n'
        + '      us=$(printf "\\037"); nl=$(printf "\\nx"); nl=${nl%x}; p=$f; k=0\n'
        + '      while [ -L "$p" ] && [ $k -lt 8 ]; do\n'
        + '        t=$(readlink -- "$p") || break\n'
        + '        case $t in /*) ;; *) t=${p%/*}/$t ;; esac\n'
        + '        hops=$hops${t%/*}$us; p=$t; k=$((k+1))\n'
        + '      done\n'
        + '      case $hops in *"$nl"*) hops= ;; esac\n'
        + '    fi\n'
        + '    trap "" TERM\n'
        + '    echo ok; echo "$sig"; printf "%s\\n" "$hops"; printf "%s" "$data"; exit 0\n'
        + '  fi\n'
        + 'done\n'
        + 'echo incomplete\n'
        + 'exit 0\n'
    readonly property string signatureScript: 'stat -L -c "%d:%i:%s:%y" -- "$1" 2>/dev/null || echo -\n'

    // The atomic write: stdin to a temporary file next to the target, synced, renamed over it. A symlinked grassfield.json is
    // followed to its target (the link is kept, the file it names is replaced). The mode of the file that is replaced is kept (a
    // new file gets 0666 minus the umask). `mv -T` refuses a target that became a directory. Exit 1 when anything fails; nothing
    // is half written, and a crash after the rename leaves the synced file, never an empty one.
    // The Settings app writes the same file (apps/settings/qml/ConfigStore.qml), and a change it wrote between this write's read
    // and its rename was lost: the rename put back what had been read (stability audit 2026-12-30, ST-F08). $2 is the signature
    // of the file the text was merged into (readScript's, "-" for no file; empty: no check, a test's write). The rename is done
    // only while the file still has it, and both are one step under the lock the two writers take on the file's folder (flock; no
    // lock file is left, Settings: Backend::replaceText). Exit 3 when the file changed: nothing is written, and the change is
    // merged again into the file as it is now (writer). Without flock, or when the lock is not had in 5 s, the check alone remains.
    readonly property string writeScript: 'f=$(realpath -m -- "$1") || exit 1\n'
        + 'd=$(dirname -- "$f")\n'
        + 't=$(mktemp -- "$d/.grassfield.json.XXXXXX") || exit 1\n'
        + 'm=$(stat -c %a -- "$f" 2>/dev/null) || m=$(printf "%03o" $((0666 & ~0$(umask))))\n'
        + 'swap() { [ -z "$2" ] || [ "$(stat -L -c "%d:%i:%s:%y" -- "$1" 2>/dev/null || echo -)" = "$2" ] || return 3; mv -fT -- "$t" "$f" || return 1; }\n'
        + 'r=1\n'
        + 'if chmod "$m" "$t" && cat > "$t" && sync -- "$t"; then\n'
        + '  if command -v flock >/dev/null 2>&1 && [ -r "$d" ]; then { flock -w 5 9 2>/dev/null; swap "$@"; } 9<"$d"; else swap "$@"; fi\n'
        + '  r=$?\n'
        + '  [ "$r" -eq 0 ] && exit 0\n'
        + 'fi\n'
        + 'rm -f -- "$t"\n'
        + 'exit "$r"\n'

    // A file that was just read: kept when it is one Settings could write (validRead, not empty, the contract's version).
    function keepLast(text: string): void {
        if (root.keepDir === "" || !root.validRead || root.emptyFile || JSON.parse(text).version !== SettingsContract.VERSION)
            return;
        root.keepText = text;
        if (text !== root.keptText)
            keepTimer.restart();
    }

    Timer {
        id: keepTimer
        interval: root.keepDelay
        onTriggered: {
            if (keeper.running) {
                keepTimer.restart();
                return;
            }
            root.keptText = root.keepText;
            keeper.command = ["sh", "-c", 'umask 077; mkdir -p -- "$1" && t=$(mktemp -- "$1/.settings-last.XXXXXX") || exit 1\n'
                + 'if cat > "$t" && mv -fT -- "$t" "$1/settings-last.json"; then exit 0; fi\nrm -f -- "$t"; exit 1\n', "sh", root.keepDir];
            keeper.stdinEnabled = true; // closed after the previous text: open it again
            keeper.running = true;
        }
    }

    Process {
        id: keeper
        stdinEnabled: true
        onStarted: {
            keeper.write(root.keptText);
            keeper.stdinEnabled = false;
        }
        // qmllint disable signal-handler-parameters
        onExited: exitCode => {
            if (exitCode !== 0)
                root.keptText = "";
        }
        // qmllint enable signal-handler-parameters
    }

    // The status, the signature, the folders of the links on the way and the text of a bounded read's output.
    function splitRead(output: string): var {
        const first = output.indexOf("\n");
        const status = first < 0 ? output.trim() : output.slice(0, first);
        if (status !== "ok")
            return {status: status, signature: "", hops: [], text: ""};
        const rest = output.slice(first + 1);
        const second = rest.indexOf("\n");
        if (second < 0)
            return {status: status, signature: rest, hops: [], text: ""};
        const after = rest.slice(second + 1);
        const third = after.indexOf("\n");
        const hops = (third < 0 ? after : after.slice(0, third)).split("\x1f").filter(d => d !== "");
        return {status: status, signature: rest.slice(0, second), hops: hops, text: third < 0 ? "" : after.slice(third + 1)};
    }

    readonly property string filePath: root.configDir === "" ? "" : root.configDir + "/grassfield.json"

    // The change being written (restored to `dirty` when the write fails) and how many writes failed in a row.
    property var inFlight: ({})
    property int writeFailures: 0
    // Writes refused in a row because the file had changed since their read (writeScript's exit 3). Each is merged again at once;
    // past maxWriteConflicts something keeps changing the file, and the write waits as a failed one does.
    property int writeConflicts: 0
    readonly property int maxWriteConflicts: 8

    // Reads the file again now (a test, or a watch that is known to have missed something).
    function reload(): void {
        root.readFile();
    }

    // A watch reported something: one read (the file's own watch, the shell's own write) or one stat (a folder's watch) per
    // settle window, whatever the number of events in it (a write alone is several: the temporary file, its mode, the rename).
    property bool wantRead: false
    property bool wantProbe: false
    function requestRead(): void {
        root.wantRead = true;
        if (!settle.running)
            settle.start();
    }
    function requestProbe(): void {
        root.wantProbe = true;
        if (!settle.running)
            settle.start();
    }

    Timer {
        id: settle
        interval: root.watchSettleMs
        onTriggered: {
            const read = root.wantRead;
            const look = root.wantProbe;
            root.wantRead = false;
            root.wantProbe = false;
            if (read)
                root.readFile();
            else if (look)
                root.probeNow(false);
        }
    }

    // A stat of the path (signatureScript); a signature that changed is read (pollWantsRead). `ticked`: started by the timer of
    // an unusable file (its back-off counts those only).
    function probeNow(ticked: bool): void {
        if (root.filePath === "")
            return;
        if (probe.running) {
            probe.again = true;
            return;
        }
        probe.ticked = ticked;
        // Bounded as the read is; cut, it says nothing ("" below) and the next event or poll asks again.
        probe.command = ["timeout", "-k", "1", "5", "sh", "-c", root.signatureScript, "sh", root.filePath];
        root.probes++;
        probe.running = true;
    }

    // The folders of the links on the way to the file (the last read's), watched beside the configuration folder.
    property var hopDirs: []
    readonly property var watchDirs: watchedDir.ready && root.configDir !== "" ? [root.configDir].concat(root.hopDirs.filter(d => d !== root.configDir)) : []
    function watchHops(hops: var): void {
        const list = [];
        for (const d of hops) {
            if (d !== "" && list.indexOf(d) < 0)
                list.push(d);
        }
        if (list.join("\n") !== root.hopDirs.join("\n"))
            root.hopDirs = list;
    }

    // Reads the file now (bounded) and takes it as the document. One read at a time; a request while one runs follows it.
    property bool rereadPending: false
    function readFile(): void {
        if (root.filePath === "")
            return;
        if (loader.running) {
            root.rereadPending = true;
            return;
        }
        loader.command = root.readCommand();
        // The signature the poll saw just before this read (empty for a read the poll did not start): a file found unusable is
        // remembered at that signature, so a change after it cannot be missed.
        loader.startSignature = root.probedSignature;
        root.probedSignature = "";
        root.fullReads++;
        loader.running = true;
    }

    property string lastSignature: ""
    // The unusable file's state (lastSignature is "!" then): the signature it was found at ("" if unknown), how many times in a row
    // it was read again at that same signature (the backoff level), and the polls since its last read.
    property string badSignature: ""
    property int badLevel: 0
    property int badTicks: 0
    property string probedSignature: ""

    // The polls to let pass before the next full read of an unusable file whose signature did not change: 1, 2, 4, ... up to badRetryCap.
    function badWaitTicks(): int {
        const cap = Math.max(1, Math.floor(root.badRetryCap / Math.max(1, root.pollInterval)));
        return Math.min(cap, Math.pow(2, Math.min(root.badLevel, 30)));
    }

    // A poll's signature of the path: true when the file is to be read in full now. A usable file: when its signature changed. An
    // unusable one: also then (or when it was never known), else only once the backoff has run out.
    function pollWantsRead(now: string, ticked: bool): bool {
        if (root.lastSignature !== "!")
            return now !== root.lastSignature;
        if (root.badSignature === "" || now !== root.badSignature)
            return true;
        if (!ticked)
            return false;
        return ++root.badTicks >= root.badWaitTicks();
    }

    function badReason(status: string): string {
        switch (status) {
        case "unreadable":
            return "not readable";
        case "incomplete":
        case "":
            // "": the whole read was cut (readLimit).
            return "not read completely (cut after 5 s, a read error, or changed while it was read)";
        }
        return "not a regular file or larger than " + root.maxFileBytes + " bytes";
    }

    function applyRead(output: string): void {
        const read = root.splitRead(output);
        if (read.status === "missing") {
            root.lastSignature = "-";
            root.takeMissingFile();
            // A fresh account has no file: that is a read too, and the defaults are final (the Dock and the desktop wait for it).
            // `loaded` flips after the values are in: its readers run at once, on the document, not on the defaults.
            root.loaded = true;
        } else if (read.status === "ok") {
            root.lastSignature = read.signature;
            root.watchHops(read.hops);
            root.checkText(read.text);
            root.keepLast(read.text);
            root.takeDocument(read.text);
            root.reapplyDirty();
            root.loaded = true;
            // A change that waited because the file could not be read (it is readable now) is written now.
            if (Object.keys(root.dirty).length > 0)
                root.save();
            root.loadedFile();
        } else {
            // Found at the very signature it was already found unusable at: the backoff grows; any other case starts it over.
            const same = root.lastSignature === "!" && loader.startSignature !== "" && loader.startSignature === root.badSignature;
            const level = same ? root.badLevel + 1 : 0;
            root.takeBadFile(root.badReason(read.status));
            root.loaded = true;
            root.badSignature = loader.startSignature;
            root.badLevel = level;
        }
        root.armWatch();
    }

    // The file watch is set again on the path after every read: a watch follows the file it was set on, not the path.
    // The first read starts at once (a missing file is a read like any other), and again for a folder that is set later.
    property bool started: false
    onFilePathChanged: {
        if (root.started)
            root.readFile();
    }
    Component.onCompleted: {
        root.started = true;
        root.readFile();
    }

    property string watchPath: ""
    function armWatch(): void {
        const want = watchedDir.ready ? root.filePath : "";
        root.watchPath = "";
        root.watchPath = want;
    }

    function save(): void {
        if (!writeBlocked)
            saveTimer.restart();
    }

    // Write now (tests, shutdown).
    function flush(): void {
        saveTimer.stop();
        if (!writeBlocked)
            mkdir.running = true;
    }

    // Called with the file contents after each load: a malformed file blocks all writes.
    function checkText(text: string): void {
        let ok = true;
        // An empty file is a fresh one, not a damaged one.
        try {
            const parsed = text.trim() === "" ? {} : JSON.parse(text);
            ok = parsed !== null && typeof parsed === "object" && !Array.isArray(parsed);
        } catch (e) {
            ok = false;
        }
        let why = "is not valid JSON";
        let unsafeNow = false;
        if (ok) {
            const unsafe = JsonSafety.unsafeReason(text);
            if (unsafe !== "") {
                ok = false;
                unsafeNow = true;
                why = "cannot be rewritten safely: " + unsafe;
            }
        }
        unsafeFile = unsafeNow;
        if (!ok && !writeBlocked)
            console.warn("settings: " + root.filePath + " " + why + "; keeping the file untouched, changes will not be saved until it is fixed");
        writeBlocked = !ok;
        validRead = ok;
        emptyFile = text.trim() === "";
        if (!ok)
            saveTimer.stop();
    }

    Timer {
        id: saveTimer
        interval: root.saveDelay
        onTriggered: {
            if (!root.writeBlocked)
                mkdir.running = true;
        }
    }

    // The config directory may not exist yet.
    Process {
        id: mkdir
        command: ["mkdir", "-p", root.configDir]
        onRunningChanged: {
            if (!running && !root.writeBlocked)
                root.writeMerged();
        }
    }

    // The bounded read for the merge before a write.
    Process {
        id: diskRead
        environment: root.toolEnvironment
        stdout: StdioCollector {
            onStreamFinished: root.mergeInto(text)
        }
    }

    // The atomic write; its text comes in on stdin (no size limit of an argument). A failed write puts its changes back.
    Process {
        id: writer
        property string text: ""
        stdinEnabled: true
        onStarted: {
            writer.write(writer.text);
            writer.stdinEnabled = false;
        }
        // qmllint disable signal-handler-parameters
        onExited: exitCode => {
            if (exitCode === 0) {
                root.writeFailures = 0;
                root.writeConflicts = 0;
                root.inFlight = ({});
                root.saved();
                // Read back once, so the document is what is on disk: the events of the rename (the watch) fall in the same
                // settle window as this request, and the three make one read.
                root.requestRead();
                return;
            }
            // Keep every change that was in flight (unless a newer value of the same key was set meanwhile) and try again.
            const d = root.dirty;
            for (const path in root.inFlight) {
                if (!(path in d))
                    d[path] = root.inFlight[path];
            }
            root.dirty = d;
            root.inFlight = ({});
            // The file changed between the read and the rename (the Settings app wrote): nothing was written, and nothing is
            // wrong. The changes are merged into the file as it is now, at once.
            if (exitCode === 3 && root.writeConflicts < root.maxWriteConflicts) {
                root.writeConflicts++;
                saveTimer.restart();
                return;
            }
            root.writeConflicts = 0;
            root.writeFailures++;
            if (root.writeFailures === 1)
                console.warn("settings: " + root.filePath + " could not be written; the change stays pending and is retried");
            retryTimer.interval = Math.min(60000, 2000 * Math.pow(2, Math.min(root.writeFailures - 1, 5)));
            retryTimer.restart();
        }
    }

    // A failed write is retried with a growing pause (2 s, 4 s, ... 60 s) while changes are pending.
    Timer {
        id: retryTimer
        onTriggered: {
            if (!root.writeBlocked && Object.keys(root.dirty).length > 0)
                mkdir.running = true;
        }
    }

    // The bounded load of the file.
    Process {
        id: loader
        environment: root.toolEnvironment
        property string startSignature: ""
        stdout: StdioCollector {
            onStreamFinished: root.applyRead(text)
        }
        onRunningChanged: {
            if (!running && root.rereadPending) {
                root.rereadPending = false;
                root.readFile();
            }
        }
    }

    // The signature of the path now; a change since the last read is read again.
    Process {
        id: probe
        property bool again: false
        property bool ticked: false
        stdout: StdioCollector {
            onStreamFinished: {
                const now = text.trim();
                // "-" is a path that leads to nothing (read as missing); "!" is the sentinel of a file that could not be used.
                if (now !== "" && root.pollWantsRead(now, probe.ticked)) {
                    root.probedSignature = now;
                    root.readFile();
                }
            }
        }
        onRunningChanged: {
            if (!running && probe.again) {
                probe.again = false;
                root.probeNow(false);
            }
        }
    }

    // Only a file found unusable is looked at on a timer (see pollInterval and badRetryCap); a usable one is followed by the watches.
    Timer {
        interval: root.pollInterval
        repeat: true
        running: watchedDir.ready && root.filePath !== "" && root.lastSignature === "!"
        onTriggered: {
            if (!probe.running && !loader.running && !diskRead.running && !writer.running)
                root.probeNow(true);
        }
    }

    // The configuration folder and the folders of the links on the way to the file: a link replaced or retargeted there, or the
    // file replaced by another kind of file, which the file's own watch (on what it was set on) does not report. A folder's
    // watch reports its entries only ("<folder>/." keeps Quickshell from watching the folder above it too).
    Instantiator {
        model: root.watchDirs
        delegate: FileView {
            required property string modelData
            path: modelData + "/."
            preload: false
            watchChanges: true
            printErrors: false
            onFileChanged: root.requestProbe()
        }
    }

    // The directory is created first and the FileView gets its path only afterwards: a FileView cannot watch inside a
    // directory that does not exist yet (see WatchedDir), so on a fresh account no Settings change would apply.
    WatchedDir {
        id: watchedDir
        path: root.configDir
        // The folder matters for the watch and for writing only: the first read does not wait for its mkdir (Component.onCompleted
        // below), so `loaded` flips as soon as the bounded read ends. The watch, set now, reports a file created later.
        onReadyChanged: {
            if (ready)
                root.armWatch();
        }
    }

    // Only the watch: it reports a change, the bounded read above takes it. Nothing is loaded by it (preload off) and nothing
    // is written through it.
    FileView {
        id: file
        path: root.watchPath
        preload: false
        watchChanges: true
        printErrors: false
        onFileChanged: root.requestRead()
    }
}
