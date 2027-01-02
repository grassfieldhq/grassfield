pragma ComponentBehavior: Bound
pragma Singleton
import qs.platform
import qs.lib
import qs.platform.shortcuts
import qs.services
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import Grassfield.Ui
import "CenterLogic.js" as CenterLogic
import "CalmMode.js" as CalmMode
import "History.js" as History
import "../services/CaptureFile.js" as CaptureFile
import "../platform/ScreenChoice.js" as ScreenChoice
import "Sanitizer.js" as Sanitizer

// The session's org.freedesktop.Notifications server, banner queue, history (ADR-0004) and
// Notification Center state. Spec: docs/specs/notifications.md.
//
// - history: plain array of entries as in History.js (+ bodyHtml, sanitized once on arrival),
//   newest first, persisted to notifications.json (0600). Not bound to by the UI.
// - centerModel / bannerModel: keyed ListModels the UI views. They are updated in place
//   (insert / remove / set by key), never rebuilt, so a new notification costs O(entries) JS
//   and no delegate churn.
// - Banner expiry only hides the banner; the notification stays in the history (and stays
//   actionable while the sender keeps it alive). One Timer per shown banner lives here, not in
//   the delegates, so hover pauses exactly the timer that matters.
Singleton {
    id: root

    // ---- state ----
    property var history: []
    property int count: 0
    readonly property ListModel centerModel: centerStore
    readonly property ListModel bannerModel: bannerStore
    readonly property int bannerCount: bannerStore.count
    // Calm (cahier des charges section 13, Q-42: Calm and the former Quiet are one mode; calm.on): the indicators follow it.
    readonly property bool calm: Settings.calmOn
    // A recording with capture.recordCalm on holds every banner but critical ones (nothing saved: the indicators follow `calm`
    // only, the mode the person chose; no allowed app breaks it, the screen is being filmed).
    readonly property bool recordingCalm: CaptureFile.recordingCalm(CaptureState.phase, CaptureState.kind, Settings.captureRecordCalm)
    // No banner (CalmMode.holdsBanner): Calm, unless the sender is one of Calm's allowed apps, or a recording asking for Calm.
    readonly property bool silenced: calm || recordingCalm
    // The apps Calm lets through: the person's list, and those of the profile that is on (Profiles; R-6.18.1).
    readonly property var calmApps: Settings.calmAllowedApps.concat(Profiles.allowedApps)
    // The global previews default is Settings.notificationsPreviews; each app may override it
    // (Settings.notificationsAppPreviews, NotificationPrefs.js).
    // The session lock (SessionState mirrors shell/security/lock; false where nothing feeds it).
    readonly property bool sessionLocked: SessionState.locked
    // The session locks: the Notification Center closes (GF-116).
    onSessionLockedChanged: {
        if (sessionLocked && centerOpen)
            closeCenter();
        if (sessionLocked)
            endReply(false);
    }
    // A security sheet that may hold the keyboard comes: Notification Center gives it back.
    Connections {
        target: SessionState

        function onSecurityKeyboardChanged(): void {
            if (SessionState.securityKeyboard && root.centerOpen)
                root.closeCenter();
        }
    }
    // The screen saver shows (shell.qml binds it to the Saver's `shown`, ADR-0032): banners wait, so that no sender and no preview
    // appear on an unattended screen. Nothing is dropped: the queue keeps them, no banner timer runs (a banner on screen when
    // the saver came up starts its time again), and they show once the saver ends. The Feed has them all along.
    property bool bannersHeld: false
    onBannersHeldChanged: {
        if (bannersHeld)
            endReply(false);
        syncBannerTimers();
    }
    // Wall clock for relative times, refreshed every 30 s.
    property real nowMs: Date.now()

    // "disabled" (dev session on the shared bus), "starting", "active", "external" (another
    // server owns the name: degraded, banners never appear).
    property string serverState: "starting"
    property bool historyReady: false
    property int counter: 0

    property bool centerOpen: false
    // The output whose column surface has the keyboard, "" for none (set by the content of each output's column).
    property string centerKeyboardScreen: ""
    // Key focus returns to the window active when the center opened (FocusReturn).
    onCenterOpenChanged: {
        if (centerOpen)
            FocusReturn.opened("notification-center");
        else
            FocusReturn.closed("notification-center", true);
    }
    property string centerScreen: ""

    // Dev sessions share the owner's session bus; never register there (GRASSFIELD_PRIVATE_BUS=1
    // runs the nested shell on its own bus, see docs/specs/notifications.md). The shell's one dev gate (SEC-03,
    // follow-up N6): a GRASSFIELD_DEV=1 leaked into a real session (GRASSFIELD_SESSION=1) must not switch the
    // notification server off there.
    readonly property bool devSession: Mode.dev
    readonly property bool serverEnabled: Mode.ownBus
    // Test-only IPC hooks (invoke, clearAll, dismissAll): same gate as the visual fixtures (GRASSFIELD_DEV=1 and
    // GRASSFIELD_VISUAL_FIXTURES=1, never with GRASSFIELD_SESSION=1), so nothing outside a test session can drive them.
    readonly property bool testHooks: VisualFixtures.active

    // GRASSFIELD_STATE_HOME (dev) wins; otherwise $XDG_STATE_HOME/grassfield.
    readonly property string stateDir: Mode.stateDir
    readonly property string historyPath: stateDir + "/notifications.json"

    // Live Notification objects by entry key (not reactive).
    property var liveByKey: ({})
    // Banner expiry timers by key (not reactive).
    property var bannerTimers: ({})
    // Keys of banners under the pointer (a timer recreated by an update starts paused).
    property var heldKeys: ({})

    // ---- answering in the notification (docs/specs/notifications.md, Answering) ----

    // The banner whose field has the keyboard, "" for none: Banners.qml takes the keyboard while there is one.
    property string replyKey: ""
    // What was typed and not sent, by key: kept when the field is left or its card made again (not reactive: a field reads it once).
    property var drafts: ({})
    // The answers on their way, by key: {key: its number}; reassigned on every change.
    property var sending: ({})
    property int replies: 0

    // The apps that have sent notifications, for the Settings page (per-app previews): $configDir/notification-apps.json,
    // {"apps": [names]}, rewritten shortly after the set of names changes. Names only, never text.
    readonly property string appsFile: Settings.configDir + "/notification-apps.json"
    readonly property var seenApps: {
        const names = [];
        // No prototype, here and in every table keyed by an app's name: an app may be named "constructor" or "__proto__".
        const seen = Object.create(null);
        for (const e of history) {
            const k = NotificationPrefs.keyOf(e.appName);
            if (k !== "" && !seen[k]) {
                seen[k] = true;
                names.push(e.appName);
            }
        }
        return names.sort();
    }
    onSeenAppsChanged: {
        if (historyReady)
            appsTimer.restart();
    }

    Timer {
        id: appsTimer
        interval: Tokens.notificationAppsWriteMs
        onTriggered: {
            const text = JSON.stringify({apps: root.seenApps}) + "\n";
            if (text !== appsWriter.lastText) {
                appsWriter.lastText = text;
                appsWriter.write(text);
            }
        }
    }

    StateFile {
        id: appsWriter
        property string lastText: ""
        path: root.appsFile
    }

    ListModel {
        id: centerStore
        dynamicRoles: true
    }

    ListModel {
        id: bannerStore
        dynamicRoles: true
    }

    // ---- API used by the UI ----

    // Whether the title and text of this app's notifications are shown: its own setting, else the global one;
    // "unlocked" hides them while the session is locked. `appName` is the sender's name.
    function previewShown(appName: string): bool {
        const policy = NotificationPrefs.effective(Settings.notificationsAppPreviews, appName, Settings.notificationsPreviews);
        return NotificationPrefs.bodyShown(policy, sessionLocked);
    }

    // Previews off (ADR-0004): the app name as the title and a generic "Notification" line, never the sender's title or
    // body (a mail subject or a contact name is as private as the text). The history file (0600) holds none of it for an app set to Never.
    function summaryFor(summary: string, appName: string): string {
        return NotificationPrefs.display(previewShown(appName), summary, "", appName, qsTr("Notification")).title;
    }

    // Sanitized body (computed once per entry); the generic line when previews are hidden for this app.
    function bodyFor(bodyHtml: string, appName: string): string {
        return NotificationPrefs.display(previewShown(appName), "", bodyHtml, appName, qsTr("Notification")).body;
    }

    // The sender's picture and action buttons are previews too: hidden with the title and the text.
    function imageFor(image: string, appName: string): string {
        return NotificationPrefs.imageShown(previewShown(appName), image);
    }

    function appIconFor(appIcon: string, appName: string): string {
        return NotificationPrefs.appIconShown(previewShown(appName), appIcon);
    }

    function actionsFor(actionsJson: string, appName: string): string {
        return NotificationPrefs.actionsShown(previewShown(appName), actionsJson);
    }

    // The icon tile of a notification: always the app's icon (UI audit 2026-11-05 U27); a theme icon name the app
    // gave as its image stands in when it named no icon of its own (that is an icon, not a picture). "" for none (bell).
    function appIconSource(image: string, appIcon: string): string {
        const own = iconSource("", appIcon);
        if (own !== "")
            return own;
        return History.imageRef(image).kind === "themed" ? iconSource(image, "") : "";
    }

    // The picture the app attached (its image data or a local file), shown as a rounded trailing thumbnail beside the
    // text (U27); "" for none.
    function thumbnailSource(image: string): string {
        const kind = History.imageRef(image).kind;
        return kind === "attached" || kind === "file" ? iconSource(image, "") : "";
    }

    // Quickshell's name of an attached picture -> the id of its notification. Mutated in place, before the entry that names it shows.
    readonly property var attachedTo: ({})

    // Image (hint) first, then the app icon (theme name or path); "" when none resolves, so the
    // UI falls back to the bell tile without asking Qt for a missing icon. Only local files, the image data the app sent
    // and theme names are ever loaded (History.imageRef, GF-114): never a URL.
    function iconSource(image: string, appIcon: string): string {
        const ref = History.imageRef(image);
        // The pixels the app sent: never themselves (docs/specs/security-images.md), the checked file the
        // bridge made of them, once made.
        if (ref.kind === "attached") {
            const file = MenuBridge.notificationPictures[root.attachedTo[ref.source]];
            if (file)
                return "file://" + file;
        }
        // A local file: never its own path, only the shell's private copy of it, once made (copySourceOf).
        if (ref.kind === "file") {
            const copy = copySourceOf(History.localPathOf(ref.source));
            if (copy !== "")
                return copy;
        }
        // Quickshell reports a themed app_icon name as image://icon/<name>. A theme name reaches an Image only through
        // ThemeIcons (every file Qt could read for it checked first: review of 2dfd992).
        if (ref.kind === "themed") {
            const themed = ThemeIcons.source(ref.name);
            if (themed !== "")
                return themed;
        }
        // No usable image (none, refused, not copied yet, or a name the theme lacks): the app icon.
        const icon = appIcon;
        if (!icon)
            return "";
        if (icon.startsWith("/") || icon.startsWith("file:"))
            return copySourceOf(History.localPathOf(icon));
        // Only a plain theme name reaches the icon theme (History.safeIconName): Qt also searches its fallback directories,
        // where a name with "/" or ".." named any file (review of 6e24d36). Anything else: the generic notification icon.
        const name = History.safeIconName(icon);
        if (name === "")
            return "";
        // ThemeIcons: shown once every file Qt could read for the name is a regular file of bounded size, and only when the
        // theme has it (no checkerboard).
        return ThemeIcons.source(name);
    }

    // "now", "5m ago", "3h ago", "2d ago" (translatable).
    function timeFor(time: real): string {
        const r = History.relativeParts(time, nowMs);
        switch (r.unit) {
        case "m":
            return qsTr("%1m ago").arg(r.n);
        case "h":
            return qsTr("%1h ago").arg(r.n);
        case "d":
            return qsTr("%1d ago").arg(r.n);
        default:
            return qsTr("now");
        }
    }

    function groupLabel(appName: string): string {
        return appName !== "" ? appName : qsTr("Notification");
    }

    function entryFor(key: string): var {
        for (let i = 0; i < history.length; i++) {
            if (history[i].key === key)
                return history[i];
        }
        return null;
    }

    // ---- the sender (audit of 2026-12-24, U5: a card said neither which app it came from nor led back to it) ----

    // The installed application an entry comes from, or null: by the desktop entry it named, else by its name when an application
    // has exactly that name.
    function senderEntry(key: string): var {
        const e = entryFor(key);
        // A phone's notification comes from the phone's application: one of the same name here is another one.
        if (!e || e.origin)
            return null;
        if (e.desktop) {
            const named = Apps.lookup(e.desktop);
            if (named)
                return named;
        }
        if (!History.namesAnApp(e.appName))
            return null;
        const found = Apps.lookup(e.appName);
        return found && (Apps.displayName(found).toLowerCase() === e.appName.toLowerCase() || String(found.name).toLowerCase() === e.appName.toLowerCase()) ? found : null;
    }

    // The sender's name as the person knows it: the application's own, else the name it gave; "" for a script's notify-send.
    function senderName(key: string, appName: string): string {
        const entry = senderEntry(key);
        return entry ? Apps.displayName(entry) : History.namesAnApp(appName) ? appName : "";
    }

    // The sender's application icon, for a notification that brought none ("" for none: the bell).
    function senderIcon(key: string): string {
        const entry = senderEntry(key);
        const name = entry ? History.safeIconName(String(entry.icon)) : "";
        return name !== "" ? ThemeIcons.source(name) : "";
    }

    // The open windows of the application an entry comes from: its desktop entry's (the lookup the Dock groups its tiles with:
    // a window's id may differ from its launcher's), else those of the application id it named.
    function senderWindows(key: string): var {
        const entry = senderEntry(key);
        if (entry)
            return Apps.windowsOf(entry);
        const e = entryFor(key);
        return e && e.desktop && !e.origin ? Compositor.toplevelsFor(e.desktop) : [];
    }

    // ---- what the person has not seen ----
    // The entries whose banner left by itself, or never showed (Calm, alert style None), since the Feed was last open: the menu bar
    // shows a bell while there are some (MenuBar.qml), and opening the Feed clears it. In memory only.
    property var missed: ({})
    readonly property int missedCount: Object.keys(missed).length

    function miss(key: string): void {
        if (centerOpen || missed[key] === true || entryFor(key) === null)
            return;
        missed = Object.assign({}, missed, {[key]: true});
    }

    function pruneMissed(): void {
        const kept = {};
        for (const e of history) {
            if (missed[e.key] === true)
                kept[e.key] = true;
        }
        if (Object.keys(kept).length !== missedCount)
            missed = kept;
    }

    // ---- undo of a clear ----
    // The entries the last Clear All took away (all of them, or an app's), kept until the Feed closes, another clear or
    // notification.undoMs: the head offers Undo meanwhile. They come back as cards of the past (nothing to invoke: their senders were
    // told), which still lead to their app.
    property var cleared: []
    readonly property bool canUndoClear: cleared.length > 0

    function rememberCleared(entries: var): void {
        cleared = entries.map(e => Object.assign({}, e, {nid: -1}));
        clearedTimer.restart();
    }

    function undoClear(): void {
        const back = cleared;
        cleared = [];
        clearedTimer.stop();
        if (back.length === 0)
            return;
        const there = {};
        history.forEach(e => there[e.key] = true);
        setHistory(History.prune(history.concat(back.filter(e => !there[e.key])), Date.now(), keepMs));
        rebuildCenter();
    }

    Timer {
        id: clearedTimer
        interval: Tokens.notificationUndoMs
        onTriggered: root.cleared = []
    }

    function isLive(key: string): bool {
        const e = entryFor(key);
        return e !== null && e.nid >= 0;
    }

    // Shell-originated notice (no D-Bus involved, works with the server disabled): a transient,
    // non-actionable entry plus a banner. Normal urgency, so Calm holds it (unless "Grassfield" is one of its allowed apps).
    // Returns its key (for clear()).
    function postInternal(summary: string, body: string): string {
        return root.addInternal(summary, body, 1);
    }

    // One that concerns the session's safety (the lock that could not close): urgent, it shows during Calm and stays until it is
    // dismissed or clicked.
    function postInternalUrgent(summary: string, body: string, activate: var): string {
        const key = root.addInternal(summary, body, 2);
        internalActions[key] = activate;
        return key;
    }

    // A timer or a reminder at its hour (Countdowns): it shows under Calm and stays, with one button (`stop`); a click, the button and
    // the x all end it (bannerGone).
    function postAlarm(summary: string, body: string, stop: string): string {
        const key = root.addInternal(summary, body, 2, [{id: "stop", text: stop}]);
        internalActions[key] = () => {};
        return key;
    }

    // A note of José's (shell/jose/Jose.qml, ADR-0127 D-9): her portrait, a click that runs `activate`, and one button that does something else ({text, run}, null for none). `always`: it answers what
    // the person has just asked for, so it shows under Calm too.
    function postJose(summary: string, body: string, button: var, activate: var, always: bool): string {
        const key = root.addInternal(summary, body, 1, button !== null ? [{id: "go", text: button.text}] : [], root.josesName, always);
        internalActions[key] = activate;
        if (button !== null)
            internalButtons[key] = button.run;
        root.joses = Object.assign({}, root.joses, {[key]: true});
        return key;
    }
    readonly property string josesName: "José"
    property var joses: ({})
    // The shell wrote it in this session. Neither its name nor its number says so: an application can take the one, and a note that was closed or read again from the file has no other number.
    function isJoses(key: string): bool {
        return root.joses[key] === true && entryFor(key) !== null;
    }
    // For her portrait, "" for anybody else's.
    function josesScarf(key: string): string {
        return root.isJoses(key) ? Settings.joseScarf : "";
    }

    // Its button shows on the banner (no sender is asked: the shell answers it).
    function isAlarm(key: string): bool {
        const e = entryFor(key);
        return e !== null && e.nid < 0 && e.actions.length > 0 && typeof internalActions[key] === "function";
    }

    // A banner went (its time, its x, a click, a clear).
    signal bannerGone(string key)

    function addInternal(summary: string, body: string, urgency: int, actions: var, from = "Grassfield", always = false): string {
        counter++;
        const key = Date.now() + "-" + counter;
        const entry = {
            key: key,
            nid: -1,
            appName: from,
            appIcon: "",
            desktop: "",
            image: "",
            summary: summary,
            body: body,
            bodyHtml: Sanitizer.sanitize(body),
            time: Date.now(),
            urgency: urgency,
            transient: true,
            resident: false,
            actions: actions ?? [],
            restored: false
        };
        addEntry(entry);
        if (always || !CalmMode.holdsBanner(calm, recordingCalm, entry.urgency, entry.appName, root.calmApps))
            showBanner(entry, urgency === 2 ? 0 : Tokens.notificationBannerTimeout);
        return key;
    }

    // Shell notices whose click does something (Software Update's open the pane, ADR-0033 U20, U22): key -> the function a
    // click runs. In memory only, like the transient entries they belong to; gone with the entry.
    property var internalActions: ({})
    // The button of one of them, when it does something else than the click.
    property var internalButtons: ({})

    // postInternal, and a click on the banner or the Center's entry runs `activate` (then the entry goes, as any other).
    function postInternalAction(summary: string, body: string, activate: var): string {
        const key = postInternal(summary, body);
        internalActions[key] = activate;
        return key;
    }

    // The same with its button (the reminder of a meeting: Join), which does what the click does; the x leaves it.
    function postInternalChoice(summary: string, body: string, button: string, activate: var): string {
        const key = root.addInternal(summary, body, 1, [{id: "go", text: button}]);
        internalActions[key] = activate;
        return key;
    }

    // The desktop's Edit Widgets… (docs/specs/widgets.md): the Feed opens straight on its widget gallery. The Feed's column
    // takes the request (galleryWanted) when it is created, or at once when it is already open.
    property bool galleryWanted: false

    function openWidgetGallery(screen: string): void {
        if (SessionState.refuses("widget gallery"))
            return;
        galleryWanted = true;
        if (!centerOpen)
            toggleCenter(screen);
    }

    // The screen the Notifications panel is on went away (a display unplugged): the panel moves to a live screen.
    Connections {
        target: Screens

        function onListChanged(): void {
            root.centerScreen = ScreenChoice.replacement(root.centerScreen, Compositor.focusedScreenName, Screens.list.map(s => s.name));
        }
    }

    function toggleCenter(screen: string): void {
        if (centerOpen) {
            closeCenter();
            return;
        }
        // Nothing opens over the lock screen (GF-116): Super+Ctrl+H, the clock, a screen corner and IPC alike.
        if (SessionState.refuses("notification center") || SessionState.refusesUnderSheet("notification center"))
            return;
        centerScreen = screen !== "" ? screen : Compositor.activeScreenName;
        Popups.close();
        centerOpen = true;
        missed = ({});
    }

    function closeCenter(): void {
        centerOpen = false;
        cleared = [];
        freshKeys = ({});
        if (Object.keys(expandedApps).length > 0) {
            expandedApps = Object.create(null);
            syncShown();
        }
    }

    // Turned on or off by hand: a deadline (for a while, or the schedule's end) is forgotten; a scheduled window already under
    // way stays handled, so a Calm turned off in it stays off until the next start.
    function setCalm(on: bool): void {
        if (calmUntil > 0)
            forgetCalmUntil();
        Settings.setCalmOn(on);
    }

    // ---- Calm for a while and on a schedule (CalmMode.js) ----
    // The deadline (ms since the epoch, 0 none) and the start of the last scheduled window handled, saved in
    // $stateDir/calm-until.json (0600): a shell restart keeps them and still ends Calm on time; a deadline that passed while the
    // shell was down turns it off at start (once the settings are read).
    property double calmUntil: 0
    property double calmHandled: 0
    property bool calmUntilRead: false
    readonly property string calmUntilPath: stateDir + "/calm-until.json"
    readonly property var calmSchedule: ({from: Settings.calmFrom, until: Settings.calmUntil, days: Settings.calmDays})

    // `kind`: "hour" or "tomorrow" (the durations are the notification.calm* tokens). Turns Calm on until then.
    function setCalmFor(kind: string): void {
        setCalmUntil(CalmMode.deadline(kind, Date.now(), Tokens.notificationCalmForMs, Tokens.notificationCalmTomorrowHour));
    }

    // Turns Calm on until `until` (ms since the epoch), a time still to come (Search's Undo puts an end back, ADR-0094 D-10).
    function setCalmUntil(until: double): void {
        if (until <= Date.now())
            return;
        saveCalmState(until, calmHandled);
        Settings.setCalmOn(true);
        checkCalm();
    }

    function forgetCalmUntil(): void {
        saveCalmState(0, calmHandled);
    }

    function saveCalmState(until: double, handled: double): void {
        calmUntil = until;
        calmHandled = handled;
        const argv = ["sh", Quickshell.shellPath("services/write-private.sh"), stateDir, calmUntilPath, CalmMode.serialize(until, handled)];
        // A write still running is left to end: this one follows it, the last state winning.
        if (calmWriter.running) {
            calmWriter.next = argv;
            return;
        }
        calmWriter.command = argv;
        calmWriter.running = true;
    }

    // Applies the schedule and the deadline to the switch now; nothing while the settings or the file are not read yet (nothing
    // is decided on defaults). Then waits for the next edge (a deadline, a window's start or end), at most notification.calmCheckMs.
    function checkCalm(): void {
        if (!calmUntilRead || !Settings.loaded)
            return;
        const now = Date.now();
        const s = CalmMode.scheduleStep(now, Settings.calmScheduled, calmSchedule, calmHandled, calm);
        // The state is saved before the switch moves: the switch's change checks again, and finds the window handled.
        if (s.handled !== calmHandled || s.turnOn) {
            saveCalmState(s.turnOn ? s.until : calmUntil, s.handled);
            if (s.turnOn)
                Settings.setCalmOn(true);
        }
        switch (CalmMode.step(calmUntil, calm || s.turnOn, now)) {
        case "expire":
            forgetCalmUntil();
            Settings.setCalmOn(false);
            break;
        case "clear":
            forgetCalmUntil();
            break;
        }
        let wait = Tokens.notificationCalmCheckMs;
        if (calmUntil > 0)
            wait = Math.min(wait, CalmMode.nextCheckMs(calmUntil, now, Tokens.notificationCalmCheckMs));
        if (Settings.calmScheduled)
            wait = Math.min(wait, CalmMode.scheduleCheckMs(now, calmSchedule, Tokens.notificationCalmCheckMs));
        calmTimer.interval = wait;
        if (calmUntil > 0 || Settings.calmScheduled)
            calmTimer.restart();
        else
            calmTimer.stop();
    }

    onCalmChanged: checkCalm()
    onCalmScheduleChanged: checkCalm()

    Connections {
        target: Settings

        function onLoadedChanged(): void {
            root.checkCalm();
        }

        function onCalmScheduledChanged(): void {
            root.checkCalm();
        }
    }

    Timer {
        id: calmTimer
        onTriggered: root.checkCalm()
    }

    FileView {
        id: calmReader
        path: root.calmUntilPath
        printErrors: false
        onLoaded: {
            root.calmUntil = CalmMode.parse(text(), Date.now());
            root.calmHandled = CalmMode.parseHandled(text(), Date.now());
            root.calmUntilRead = true;
            root.checkCalm();
        }
        onLoadFailed: {
            // No file yet: a deadline set before Calm took over Do Not Disturb (Q-42) was kept in dnd-until.json, with the
            // same "until" field. It is read once and saved under the new name; the old file is never written.
            if (!root.calmLegacyTried) {
                root.calmLegacyTried = true;
                return;
            }
            root.calmUntilRead = true;
            root.checkCalm();
        }
    }

    // The file before Q-42, read only when calm-until.json is missing (above).
    property bool calmLegacyTried: false
    FileView {
        id: calmLegacyReader
        path: root.calmLegacyTried && !root.calmUntilRead ? root.stateDir + "/dnd-until.json" : ""
        printErrors: false
        onLoaded: {
            const until = CalmMode.parse(text(), Date.now());
            root.calmUntilRead = true;
            if (until > 0)
                root.saveCalmState(until, 0);
            root.checkCalm();
        }
        onLoadFailed: {
            root.calmUntilRead = true;
            root.checkCalm();
        }
    }

    Process {
        id: calmWriter
        property var next: null
        onRunningChanged: {
            if (!running && next !== null) {
                command = next;
                next = null;
                running = true;
            }
        }
    }

    // Whether the notification takes an answer typed in it here and now: what it says is shown (NotificationPrefs), so what one
    // answers is too. `replyTo`: the row's.
    function answerable(replyTo: string, appName: string): bool {
        return replyTo !== "" && previewShown(appName);
    }

    // The field of a banner was pressed: it takes the keyboard.
    function beginReply(key: string): void {
        if (replyKey === key || sending[key] || SessionState.refuses("reply"))
            return;
        const first = replyKey === "";
        replyKey = key;
        if (first)
            FocusReturn.opened("reply");
    }

    // The banner gives the keyboard back; the text stays in its field. `restore` false: something else took it.
    function endReply(restore: bool): void {
        if (replyKey === "")
            return;
        replyKey = "";
        FocusReturn.closed("reply", restore);
    }

    function sent(key: string): void {
        const next = Object.assign({}, sending);
        delete next[key];
        sending = next;
    }

    // Sends the answer typed in the notification. A sender that keeps it (resident) closes or changes it once the answer went;
    // until then "Sending…" stands in the field's place, and the field comes back with its text when nothing was heard.
    function reply(key: string, text: string): void {
        const n = liveByKey[key];
        const answer = History.bounded(text.trim(), Tokens.notificationReplyMaxLength);
        if (!n || !n.hasInlineReply || answer === "" || sending[key])
            return;
        const stays = n.resident;
        drafts[key] = text;
        if (replyKey === key)
            endReply(true);
        if (stays) {
            const next = Object.assign({}, sending);
            next[key] = ++replies;
            sending = next;
            replyWait.createObject(root, {key: key, number: replies});
        }
        n.sendInlineReply(answer);
        if (!stays)
            finish(key);
    }

    Component {
        id: replyWait

        Timer {
            required property string key
            required property int number

            interval: Tokens.notificationReplyWait
            running: true
            onTriggered: {
                if (root.sending[key] === number)
                    root.sent(key);
                destroy();
            }
        }
    }

    // Another surface takes the keyboard (Search, a menu, the Feed).
    Connections {
        target: FocusReturn

        function onSurfaceOpened(name: string): void {
            if (name !== "reply")
                root.endReply(false);
        }
    }

    // Banner timed out: hide it only.
    function expireBanner(key: string): void {
        if (replyKey === key)
            endReply(true);
        const i = indexOfKey(bannerStore, key);
        if (i >= 0) {
            bannerStore.remove(i);
            bannerKeys.splice(i, 1);
            bannerGone(key);
        }
        delete heldKeys[key];
        delete spoken[key];
        dropTimer(key);
        syncBannerTimers();
    }

    // Hover, a drag or an answer on a banner pauses its expiry, and that of the banners above it: one that left by itself would slide
    // the next one under the pointer (VQ-086).
    function holdBanner(key: string, held: bool): void {
        if (held)
            heldKeys[key] = true;
        else
            delete heldKeys[key];
        syncBannerTimers();
    }

    // The lowest shown banner that is held, -1 without one: nothing comes or leaves above it by itself.
    function lastHeld(): int {
        for (let i = Math.min(bannerStore.count, Tokens.notificationBannerMaxVisible) - 1; i >= 0; i--) {
            if (heldKeys[bannerKeys[i]] === true)
                return i;
        }
        return -1;
    }

    // User dismissed the banner (x or drag): tell the sender, keep the history entry.
    function dismissBanner(key: string): void {
        expireBanner(key);
        const n = liveByKey[key];
        if (n)
            n.dismiss();
    }

    // A click on the notification goes to its field: it takes an answer, and has nothing else to open (a default action, or its
    // application: activateDefault).
    function clickAnswers(key: string): bool {
        const n = liveByKey[key];
        const e = entryFor(key);
        return !!n && e !== null && answerable(e.replyTo, e.appName) && !(n.actions || []).some(a => a.identifier === "default")
            && senderEntry(key) === null && senderWindows(key).length === 0;
    }

    // ---- said to a screen reader ----
    // The banners said already: one that is drawn again (another display, one below it gone) is not said twice.
    property var spoken: ({})
    // Never over the lock screen or the screen saver: said once they end, if the banner still stands.
    readonly property bool speechReady: !SessionState.locked && !root.bannersHeld
    function takeSpeech(key: string): bool {
        if (!root.speechReady || spoken[key] === true)
            return false;
        spoken[key] = true;
        return true;
    }
    // The parts of a banner as one sentence each, without the markup of a body.
    function spokenOf(parts: var): string {
        return parts.map(p => Sanitizer.plain(p).trim()).filter((p, i, all) => p !== "" && all.indexOf(p) === i).map(p => /[.!?…]$/.test(p) ? p : p + ".").join(" ");
    }

    // Whether activateDefault has something to open.
    function opens(key: string): bool {
        const n = liveByKey[key];
        return typeof internalActions[key] === "function" || !!n && (n.actions || []).some(a => a.identifier === "default") || senderEntry(key) !== null || senderWindows(key).length > 0;
    }

    // A click on a banner, or on a card of the Feed (`surface`: the Feed's layer; "" for a banner): Center.clickPlan. The Feed closes
    // first and the window comes forward once its layer is gone: while it holds the keyboard Hyprland gives a window neither the
    // focus nor its Desktop, and the card was erased for nothing. False when nothing could be done: the card stays.
    function activateDefault(key: string, surface = ""): bool {
        const own = internalActions[key];
        const n = liveByKey[key];
        const action = n ? (n.actions || []).find(a => a.identifier === "default") : undefined;
        const entry = senderEntry(key);
        const windows = senderWindows(key);
        const plan = CenterLogic.clickPlan({own: typeof own === "function", action: action !== undefined, app: entry !== null || windows.length > 0,
            windows: windows.length, feed: surface !== ""});
        if (plan.stay)
            return false;
        if (plan.show !== "")
            FocusReturn.skip();
        if (surface !== "")
            closeCenter();
        if (plan.run && typeof own === "function") {
            delete internalActions[key];
            if (surface !== "")
                Compositor.runAfterLayer(surface, own);
            else
                own();
        } else if (plan.run && action) {
            action.invoke();
        }
        if (plan.show === "window" && surface !== "")
            Compositor.activateAfterLayer(Compositor.mostRecent(windows), surface, true);
        else if (plan.show === "window")
            Compositor.activate(Compositor.mostRecent(windows));
        else if (plan.show === "launch")
            Apps.launch(entry);
        finish(key);
        return true;
    }

    function invokeAction(key: string, actionId: string): void {
        const n = liveByKey[key];
        if (!n) {
            const button = internalButtons[key];
            if (typeof button === "function") {
                delete internalButtons[key];
                finish(key);
                button();
                return;
            }
            // The button of a notice of the shell's own does what a click on it does.
            if (typeof internalActions[key] === "function")
                activateDefault(key);
            return;
        }
        const action = (n.actions || []).find(a => a.identifier === actionId);
        if (action)
            action.invoke();
        if (n.resident)
            expireBanner(key);
        else
            finish(key);
    }

    // Removes one entry from banners and history and closes the live notification.
    function finish(key: string): void {
        expireBanner(key);
        finishLive(key);
        setHistory(History.removeKey(history, key));
    }

    function clear(key: string): void {
        finish(key);
    }

    // Keys of the entries of an app right now (the snapshot a group clear acts on).
    function keysOf(appName: string): var {
        return history.filter(e => e.appName === appName).map(e => e.key);
    }

    // Clears exactly these entries (a snapshot taken when the user clicked): an entry of the same app that arrived
    // since stays. Takes effect at once: history, banners, Center model, persistence.
    function clearKeys(keys: var): void {
        const doomed = {};
        keys.forEach(k => doomed[k] = true);
        rememberCleared(history.filter(e => doomed[e.key]));
        const gone = history.filter(e => doomed[e.key]).map(e => e.key);
        gone.forEach(k => expireBanner(k));
        setHistory(history.filter(e => !doomed[e.key]));
        // The entries leave first, the live notifications are dismissed after (as addEntry does for evictions, ~5 ms each
        // in the server): closed() then finds no entry to update, where it copied the whole history once per notification.
        if (gone.length > 0)
            Qt.callLater(() => gone.forEach(k => finishLive(k)));
    }

    function clearApp(appName: string): void {
        clearKeys(keysOf(appName));
    }

    function clearAll(): void {
        const gone = history.map(e => e.key);
        rememberCleared(history);
        while (bannerStore.count > 0)
            expireBanner(bannerStore.get(0).key);
        setHistory([]);
        // Dismissed after the entries left (see clearKeys).
        if (gone.length > 0)
            Qt.callLater(() => gone.forEach(k => finishLive(k)));
    }

    // ---- models ----

    function indexOfKey(model: var, key: string): int {
        if (model === bannerStore)
            return bannerKeys.indexOf(key);
        for (let i = 0; i < model.count; i++) {
            if (model.get(i).key === key)
                return i;
        }
        return -1;
    }

    // Model row for an entry (no `body`: only the sanitized text goes to the UI).
    function rowOf(e: var): var {
        const wordless = History.wordless(e);
        return {
            key: e.key,
            nid: e.nid,
            appName: e.appName,
            appIcon: e.appIcon,
            image: e.image ? e.image : "",
            summary: wordless ? e.appName : e.summary,
            bodyHtml: wordless ? qsTr("Notification") : e.bodyHtml,
            time: e.time,
            urgency: e.urgency,
            actionsJson: JSON.stringify(e.actions || []),
            origin: e.origin || "",
            replyTo: e.replyTo || ""
        };
    }

    // The Center model holds only the rows that are DISPLAYED (first `groupCollapsed`
    // of each app group, all of an expanded group), so collapsed rows never get a delegate. The full
    // order lives in two JS arrays (row i = centerKeys[i], centerApps[i]; grouped by app, newest group
    // first, newest row first inside a group); the shown rows are kept in sync by syncShown(), which
    // touches the model only where the displayed set changed (a few rows per Notify).
    property var centerKeys: []
    property var centerApps: []
    // Mirrors of centerStore: key and meta signature of each shown row.
    property var shownKeys: []
    property var shownSig: []
    // App names whose group is expanded ("Show All"); reset when the Center closes.
    property var expandedApps: Object.create(null)
    // Rows a group that is not opened shows in the Feed: 1, its newest card with the line "N more" (docs/design-system.md 12.11).
    // The focus tests set it to 3 to drive their scenes with several cards of one collapsed group (the focus invariant does not
    // depend on the count).
    property int groupCollapsed: Tokens.notificationCenterGroupCollapsed
    onGroupCollapsedChanged: syncShown()
    // Same for bannerStore (keys, newest first).
    property var bannerKeys: []

    function setExpanded(app: string, on: bool): void {
        const next = Object.assign(Object.create(null), expandedApps);
        next[app] = on;
        expandedApps = next;
        syncShown();
    }

    // Reconciles centerStore with the displayed subset of centerKeys. Per-row group info travels as
    // roles of the rows that need it: headCount (> 0 on the first row of a group: draws the group
    // header), headFirst (that group is the top one), toggleCount (> 0 on the row that carries
    // Show All / Show Less). A role is only written when its value changed.
    function syncShown(): void {
        const collapsed = root.groupCollapsed;
        const sizes = Object.create(null);
        for (const a of centerApps)
            sizes[a] = (sizes[a] || 0) + 1;
        // A group that emptied forgets its "Show All": the next notification of that app arrives collapsed.
        const stale = Object.keys(expandedApps).filter(a => !sizes[a]);
        if (stale.length > 0) {
            const kept = Object.assign(Object.create(null), expandedApps);
            stale.forEach(a => delete kept[a]);
            expandedApps = kept;
        }
        const wantKeys = [];
        const wantMeta = [];
        const wantSig = [];
        const wantApps = [];
        const seen = Object.create(null);
        for (let i = 0; i < centerKeys.length; i++) {
            const app = centerApps[i];
            const rank = seen[app] || 0;
            seen[app] = rank + 1;
            const expanded = expandedApps[app] === true;
            if (rank >= collapsed && !expanded)
                continue;
            const size = sizes[app];
            const meta = {
                headCount: rank === 0 ? size : 0,
                headFirst: rank === 0 && i === 0,
                toggleCount: size > collapsed && rank === (expanded ? size - 1 : collapsed - 1) ? size : 0
            };
            wantKeys.push(centerKeys[i]);
            wantApps.push(app);
            wantMeta.push(meta);
            wantSig.push(meta.headCount + "|" + meta.headFirst + "|" + meta.toggleCount);
        }
        const want = {};
        wantKeys.forEach(k => want[k] = true);
        for (let i = shownKeys.length - 1; i >= 0; i--) {
            if (!want[shownKeys[i]]) {
                centerStore.remove(i);
                shownKeys.splice(i, 1);
                shownSig.splice(i, 1);
            }
        }
        for (let i = 0; i < wantKeys.length; i++) {
            if (shownKeys[i] !== wantKeys[i]) {
                const j = shownKeys.indexOf(wantKeys[i], i + 1);
                if (j > i) {
                    centerStore.move(j, i, 1);
                    shownKeys.splice(i, 0, shownKeys.splice(j, 1)[0]);
                    shownSig.splice(i, 0, shownSig.splice(j, 1)[0]);
                } else {
                    centerStore.insert(i, Object.assign(rowOf(entryFor(wantKeys[i])), wantMeta[i]));
                    shownKeys.splice(i, 0, wantKeys[i]);
                    shownSig.splice(i, 0, wantSig[i]);
                    continue;
                }
            }
            if (shownSig[i] !== wantSig[i]) {
                centerStore.set(i, wantMeta[i]);
                shownSig[i] = wantSig[i];
            }
        }
    }

    // New (newest) entry: on top, followed by the rest of its group. Call syncShown() afterwards.
    function addToCenter(e: var): void {
        const start = centerApps.indexOf(e.appName);
        const at = start >= 0 ? start : 0;
        centerKeys.splice(at, 0, e.key);
        centerApps.splice(at, 0, e.appName);
        if (at > 0) {
            let size = 0;
            while (at + 1 + size < centerApps.length && centerApps[at + 1 + size] === e.appName)
                size++;
            centerKeys.unshift(...centerKeys.splice(at, size + 1));
            centerApps.unshift(...centerApps.splice(at, size + 1));
        }
    }

    // Drops rows whose entry left the history (removal, pruning). Call syncShown() afterwards.
    // Returns the number of rows dropped (0 takes the fast path: no work when the sizes agree).
    // `pending` entries of history are not in the arrays yet (the caller inserts them next).
    function syncRemovals(pending: int): int {
        if (centerKeys.length + pending === history.length)
            return 0;
        let dropped = 0;
        const alive = {};
        history.forEach(e => alive[e.key] = true);
        for (let i = centerKeys.length - 1; i >= 0; i--) {
            if (!alive[centerKeys[i]]) {
                centerKeys.splice(i, 1);
                centerApps.splice(i, 1);
                dropped++;
            }
        }
        return dropped;
    }

    // Call syncShown() afterwards.
    function removeFromCenter(key: string): void {
        const i = centerKeys.indexOf(key);
        if (i < 0)
            return;
        centerKeys.splice(i, 1);
        centerApps.splice(i, 1);
    }

    function clearCenter(): void {
        centerStore.clear();
        centerKeys = [];
        centerApps = [];
        shownKeys = [];
        shownSig = [];
        expandedApps = Object.create(null);
    }

    function rebuildCenter(): void {
        clearCenter();
        for (const g of History.group(history)) {
            g.items.forEach(e => {
                centerKeys.push(e.key);
                centerApps.push(e.appName);
            });
        }
        syncShown();
    }

    function addEntry(entry: var): void {
        const before = history;
        history = History.pushNewest(history, entry, Date.now(), keepMs);
        count = history.length;
        saveTimer.restart();
        // Only the tail can fall out: drop exactly those rows, without scanning the whole model.
        const dropped = before.length + 1 - history.length;
        const evicted = [];
        for (let i = 0; i < dropped; i++)
            evicted.push(before[before.length - 1 - i].key);
        evicted.forEach(k => removeFromCenter(k));
        syncRemovals(1);
        addToCenter(entry);
        if (centerOpen) {
            freshKeys[entry.key] = true;
            freshTimer.restart();
        }
        syncShown();
        // Dismissing a live notification costs ~5 ms in the server; after the Notify reply went out.
        if (evicted.length > 0)
            Qt.callLater(() => evicted.forEach(k => dropLive(k)));
    }

    // Keys of the entries that arrived while the Center is open (for the card's entrance animation, taken once by its
    // delegate). They expire a second after the last arrival and when the Center closes: a card created later (scrolled in,
    // revealed by "Show All") never animates in.
    property var freshKeys: ({})

    function takeFresh(key: string): bool {
        const fresh = freshKeys[key] === true;
        delete freshKeys[key];
        return fresh;
    }

    Timer {
        id: freshTimer
        interval: 1000
        onTriggered: root.freshKeys = ({})
    }

    function updateEntry(key: string, entry: var): void {
        replaceEntry(key, entry, undefined);
    }

    // `timeout`: the banner timeout the update asks for (bannerTimeoutOf: null for no banner), undefined to keep the banner's.
    function replaceEntry(key: string, entry: var, timeout: var): void {
        let found = false;
        history = history.map(e => {
            if (e.key !== key)
                return e;
            found = true;
            return Object.assign({}, entry, {time: e.time});
        });
        if (!found)
            return;
        saveTimer.restart();
        const row = rowOf(entryFor(key));
        const ci = shownKeys.indexOf(key);
        if (ci >= 0)
            centerStore.set(ci, row);
        const bi = indexOfKey(bannerStore, key);
        if (bi < 0)
            return;
        // A replacement that now gets no banner (lowered from critical under Calm) takes its banner away.
        if (timeout === null) {
            expireBanner(key);
            return;
        }
        // The banner's timer starts again, with the replacement's own timeout (its urgency or expire_timeout may have changed:
        // audit B-12), not the first notification's.
        bannerStore.set(bi, timeout === undefined ? row : Object.assign(row, {timeout: timeout}));
        dropTimer(key);
        syncBannerTimers();
    }

    function setHistory(list: var): void {
        history = list;
        count = list.length;
        pruneMissed();
        saveTimer.restart();
        if (list.length === 0)
            clearCenter();
        else if (syncRemovals(0) > 0)
            syncShown();
    }

    // ---- banners ----

    // The newest banner comes first, but never above one that is held (the pointer is on it, or an answer is typed in it): it takes its
    // place under that one, so a click lands on the banner it was meant for (VQ-086). One that replaces the held banner takes its place.
    function showBanner(entry: var, timeoutMs: int): void {
        const held = lastHeld();
        const heldKey = held >= 0 ? bannerKeys[held] : "";
        const old = indexOfKey(bannerStore, entry.key);
        if (old >= 0) {
            bannerStore.remove(old);
            bannerKeys.splice(old, 1);
        }
        dropTimer(entry.key);
        if (timeoutMs === 0)
            dropRepeated(entry);
        const under = bannerKeys.indexOf(heldKey);
        const at = held < 0 ? 0 : under >= 0 ? under + 1 : Math.min(held, bannerStore.count);
        bannerStore.insert(at, Object.assign(rowOf(entry), {timeout: timeoutMs}));
        bannerKeys.splice(at, 0, entry.key);
        trimBannerQueue();
        syncBannerTimers();
    }

    // The same alert again (same sender, same words) while the first still stands: one banner that stays, the newest, instead of a
    // pile of identical ones to close one by one (audit of 2026-12-24, U5). Every one keeps its card in the Feed.
    function dropRepeated(entry: var): void {
        for (let i = bannerStore.count - 1; i >= 0; i--) {
            const row = bannerStore.get(i);
            if (row.timeout === 0 && row.key !== entry.key && row.appName === entry.appName && row.summary === entry.summary && row.bodyHtml === entry.bodyHtml)
                removeBannerAt(i);
        }
    }

    function removeBannerAt(at: int): void {
        const key = bannerKeys[at];
        bannerStore.remove(at);
        bannerKeys.splice(at, 1);
        bannerGone(key);
        delete heldKeys[key];
        dropTimer(key);
    }

    // At most bannerQueueMax banners wait (a flood of notifications: each one cost the banner stack a pass over every queued
    // row). The oldest that is not critical leaves the queue first, then the oldest; the entries stay in the Center.
    readonly property int bannerQueueMax: 20

    function trimBannerQueue(): void {
        while (bannerStore.count > bannerQueueMax) {
            let at = bannerStore.count - 1;
            for (let i = bannerStore.count - 1; i >= Tokens.notificationBannerMaxVisible; i--) {
                if (bannerStore.get(i).urgency !== 2) {
                    at = i;
                    break;
                }
            }
            miss(bannerKeys[at]);
            removeBannerAt(at);
        }
    }

    function dropTimer(key: string): void {
        const t = bannerTimers[key];
        if (t) {
            delete bannerTimers[key];
            t.running = false;
            t.destroy();
        }
    }

    // Only the banners that are shown (first N) run a timer; queued ones wait their turn, and every one while the banners are
    // held (the screen saver).
    function syncBannerTimers(): void {
        const wanted = {};
        const n = root.bannersHeld ? 0 : Math.min(bannerStore.count, Tokens.notificationBannerMaxVisible);
        const last = lastHeld();
        for (let i = 0; i < n; i++) {
            const row = bannerStore.get(i);
            wanted[row.key] = true;
            const held = i <= last;
            if (bannerTimers[row.key])
                bannerTimers[row.key].held = held;
            else if (row.timeout > 0)
                bannerTimers[row.key] = bannerTimer.createObject(root, {key: row.key, interval: row.timeout, held: held});
        }
        for (const k in bannerTimers) {
            if (!wanted[k])
                dropTimer(k);
        }
    }

    // ---- internals ----

    function finishLive(key: string): void {
        delete internalActions[key];
        delete internalButtons[key];
        delete root.joses[key];
        const n = liveByKey[key];
        if (n) {
            delete liveByKey[key];
            n.dismiss();
        }
    }

    // The notification left the history by itself (the limits of ADR-0004): nobody dismissed it, and its sender is told so. A
    // phone keeps its own.
    function dropLive(key: string): void {
        delete internalActions[key];
        delete internalButtons[key];
        delete root.joses[key];
        const n = liveByKey[key];
        if (n) {
            delete liveByKey[key];
            n.expire();
        }
    }

    function actionsOf(n: var): var {
        return (n.actions || []).map(a => ({id: a.identifier, text: History.bounded(a.text, History.MAX_LINE)}));
    }

    // Local image files (an image hint or an app icon path) are never loaded from where the app named them (reviews of
    // 8b2a710 and beebaff): a FIFO or a device blocked the one image loader for good; a check of the named path could be
    // fooled by "?", "#" or "%XX" (Qt reads a URL, not a path) or by a file swapped after the check; and a verbatim copy
    // still let Qt decode what the app wrote (review of 423766f: an SVG naming a FIFO stalled the loader). The shell only
    // ever decodes images it produced itself: a helper process hands the named plain path (History.localPathOf) to
    // services/image-copy.py, which opens it safely (real path under an allowed root, O_NOFOLLOW|O_NONBLOCK, fstat: a
    // regular file of at most History.MAX_IMAGE_FILE_BYTES) and re-encodes it with rsvg-convert, fed on stdin (no
    // reference to another file is followed), into a PNG of at most 256 x 256 pixels in the shell's private directory
    // ($XDG_RUNTIME_DIR/grassfield-notification-images, 0700, emptied at start). The Image loads that PNG, by a URL built
    // from its number with every segment encoded (History.copySource). A slow or blocking file stalls the helper, never
    // the shell: each file has `timeout 12`. Each intake makes a fresh copy (an app may reuse a path for new content); at
    // most copyWindow copies and copyBudgetBytes bytes are kept, half of it at most for one sender; the oldest copies not
    // on screen are evicted first, and an image that does not fit falls back to the app icon.
    // Without XDG_RUNTIME_DIR no local file is shown. Path -> {state: "pending"|"ok"|"no"|"gone", n}; reassigned on every
    // change so bindings that called iconSource() re-evaluate.
    // One directory per Wayland display: a nested dev shell never empties the real session's directory.
    readonly property string copyDir: {
        const runtime = Quickshell.env("XDG_RUNTIME_DIR");
        const display = String(Quickshell.env("WAYLAND_DISPLAY") || "none").replace(/[^A-Za-z0-9._-]/g, "_");
        return runtime ? runtime + "/grassfield-notification-images-" + display : "";
    }
    property var localCopies: ({})
    property var copyQueue: []
    property var copyBatch: []
    property int copyCounter: 0
    property bool copyDirReady: false
    readonly property int copyWindow: 48
    // At most copyWindow copies and copyBudgetBytes bytes in the directory, across all senders (review of 6e24d36: 60
    // notifications naming one 8 MiB file filled 384 MiB of the session's tmpfs), and at most half of the budget for one
    // sender (review of 2dfd992: eight critical banners of one sender held the whole budget). A test may lower the budget.
    property real copyBudgetBytes: 64 * 1024 * 1024
    readonly property real copyShareBytes: Math.floor(copyBudgetBytes / 2)
    // Sender (NotificationPrefs.keyOf(appName)) -> small number, part of each copy's file name ("<n>.<sender>.png") so the
    // helper can count a sender's copies. 0: no name. A sender that changes its name each time counts as several. At most
    // maxSenderIds names are kept (review of eee45cc: the map grew without bound): past that, only the senders whose copies
    // are on disk or queued stay. Numbers are never reused (senderCount only grows), so a dropped sender's leftover files
    // never count for another one.
    property var senderIds: Object.create(null)
    property int senderCount: 0
    readonly property int maxSenderIds: 256
    // POSIX sh; the directory, the size cap, the copy window, the byte budget, one sender's share, the numbers of the copies
    // to keep (comma list: those a banner on screen or an open Notification Center row shows, the batch's own included),
    // the converter (services/image-copy.py), then "<n> <sender> <path>" triples as arguments (never interpolated). One
    // line per triple: "ok" when "<dir>/<n>.<sender>.png" now holds the copy, else "no", followed by the numbers of the
    // copies evicted to make room. The one-file step runs under `timeout 12` (a FIFO named or swapped in, or a slow
    // document, stalls only that step): the converter writes the PNG beside its final name first, and its size decides.
    // A PNG larger than a sender's share is refused. Otherwise, while the sender's copies with this one would exceed its
    // share, it deletes that sender's oldest copy not kept; then, while the directory would hold more than the window or
    // the budget, the oldest copy not kept. When even that would not be enough (the kept copies fill the budget or the
    // sender's share) it refuses the file before evicting anything.
    readonly property string copyScript: "dir=$1; cap=$2; win=$3; budget=$4; share=$5; keep=\",$6,\"; conv=$7; shift 7; [ -d \"$dir\" ] && [ ! -L \"$dir\" ] || exit 1; "
        + "one='src=$1; dst=$2; cap=$3; dir=$4; win=$5; budget=$6; share=$7; keep=$8; sid=$9; conv=${10}; "
        + "python3 -I \"$conv\" file \"$src\" \"$cap\" \"$dst.tmp\" || exit 1; s=$(stat -c %s \"$dst.tmp\") || exit 1; "
        + "[ \"$s\" -le \"$share\" ] || exit 1; "
        + "while :; do count=0; total=0; kc=0; kt=0; own=0; kown=0; oldest=; oldown=; for f in \"$dir\"/*.png; do [ -f \"$f\" ] || continue; t=$(stat -c %s \"$f\") || exit 1; "
        + "b=${f##*/}; b=${b%.png}; num=${b%%.*}; fs=${b#*.}; count=$((count + 1)); total=$((total + t)); [ \"$fs\" = \"$sid\" ] && own=$((own + t)); "
        + "case $keep in *\",$num,\"*) kc=$((kc + 1)); kt=$((kt + t)); [ \"$fs\" = \"$sid\" ] && kown=$((kown + t)); continue ;; esac; "
        + "if [ -z \"$oldest\" ] || [ \"$num\" -lt \"$oldest\" ]; then oldest=$num; fi; "
        + "if [ \"$fs\" = \"$sid\" ] && { [ -z \"$oldown\" ] || [ \"$num\" -lt \"$oldown\" ]; }; then oldown=$num; fi; done; "
        + "[ \"$kc\" -lt \"$win\" ] && [ $((kt + s)) -le \"$budget\" ] && [ $((kown + s)) -le \"$share\" ] || exit 1; "
        + "if [ $((own + s)) -gt \"$share\" ]; then v=$oldown; elif [ \"$count\" -ge \"$win\" ] || [ $((total + s)) -gt \"$budget\" ]; then v=$oldest; else break; fi; "
        + "[ -n \"$v\" ] || exit 1; rm -f \"$dir/$v\".*.png || exit 1; printf \" %s\" \"$v\"; done; "
        + "mv -f \"$dst.tmp\" \"$dst\" && printf \" ok\"'; "
        + "while [ $# -ge 3 ]; do n=$1; sid=$2; p=$3; shift 3; rm -f \"$dir/$n.$sid.png.tmp\"; "
        + "out=$(timeout -k 2 12 sh -c \"$one\" one \"$p\" \"$dir/$n.$sid.png\" \"$cap\" \"$dir\" \"$win\" \"$budget\" \"$share\" \"$keep\" \"$sid\" \"$conv\" 2>/dev/null); "
        + "case $out in *' ok') echo \"ok${out% ok}\" ;; *) rm -f \"$dir/$n.$sid.png.tmp\"; echo \"no$out\" ;; esac; done"

    // The URL of the private copy of `path`, or "" (not copied yet: a copy is requested; refused; or evicted).
    function copySourceOf(path: string): string {
        if (path === "" || copyDir === "")
            return "";
        const entry = localCopies[path];
        if (entry === undefined) {
            Qt.callLater(root.requestCopy, path, false, root.senderOfPath(path));
            return "";
        }
        return entry.state === "ok" ? History.copySource(copyDir, entry.n, entry.sid) : "";
    }

    function senderIdOf(appName: string): int {
        const key = NotificationPrefs.keyOf(appName);
        if (key === "")
            return 0;
        if (senderIds[key] === undefined) {
            if (Object.keys(senderIds).length >= maxSenderIds)
                pruneSenderIds();
            senderCount++;
            senderIds[key] = senderCount;
        }
        return senderIds[key];
    }

    function pruneSenderIds(): void {
        const used = {};
        for (const path in localCopies) {
            if (localCopies[path].state === "ok")
                used[localCopies[path].sid] = true;
        }
        for (const q of copyQueue.concat(copyBatch))
            used[q.sid] = true;
        const next = Object.create(null);
        for (const key in senderIds) {
            if (used[senderIds[key]])
                next[key] = senderIds[key];
        }
        senderIds = next;
    }

    // The app name of the notification that shows `path` (a history row after a restart), else "".
    function senderOfPath(path: string): string {
        for (const e of history) {
            const ref = History.imageRef(e.image || "");
            if ((ref.kind === "file" && History.localPathOf(ref.source) === path) || History.localPathOf(e.appIcon || "") === path)
                return e.appName || "";
        }
        return "";
    }

    // Asks for a copy of `path` for the notification of `sender` (its app name); `fresh`: also when the path was already
    // copied, refused or evicted (a new notification naming it). Without `fresh` (shown, e.g. a history row after a
    // restart) only a path never seen in this run is copied: an evicted copy is not re-made on use, so copies never evict
    // each other in a loop; the app icon shows instead. The current copy stays shown until the new one is made. The batch
    // starts later in this event-loop turn, once the notification's banner is on screen (so its copy is kept).
    function requestCopy(path: string, fresh: bool, sender: string): void {
        if (path === "" || copyDir === "" || copyQueue.some(q => q.path === path) || copyBatch.some(q => q.path === path))
            return;
        const entry = localCopies[path];
        if (!fresh && entry !== undefined)
            return;
        copyCounter++;
        copyQueue = copyQueue.concat([{path: path, n: copyCounter, sid: senderIdOf(sender)}]);
        if (entry === undefined || entry.state !== "ok") {
            const next = Object.assign({}, localCopies);
            next[path] = {state: "pending", n: -1, sid: 0};
            localCopies = next;
        }
        Qt.callLater(root.runCopies);
    }

    // The numbers of the copies shown on screen: the banners displayed (the first notificationBannerMaxVisible) and, while
    // it is open, the Notification Center's rows. Their made copies and their copies in the batch about to run are never
    // evicted (review of 2dfd992: copies made in the same batch were not protected).
    function keptCopyNumbers(): var {
        const paths = [];
        const add = row => {
            const ref = History.imageRef(row.image || "");
            if (ref.kind === "file")
                paths.push(History.localPathOf(ref.source));
            const icon = History.localPathOf(row.appIcon || "");
            if (icon !== "")
                paths.push(icon);
        };
        const banners = Math.min(bannerStore.count, Tokens.notificationBannerMaxVisible);
        for (let i = 0; i < banners; i++)
            add(bannerStore.get(i));
        if (centerOpen) {
            for (let i = 0; i < centerStore.count; i++)
                add(centerStore.get(i));
        }
        const kept = [];
        for (const path of paths) {
            const entry = localCopies[path];
            if (entry !== undefined && entry.state === "ok")
                kept.push(entry.n);
            for (const q of copyBatch) {
                if (q.path === path)
                    kept.push(q.n);
            }
        }
        return kept;
    }

    // A batch is under way from its start to its answer. Process.running only turns true once the process has started,
    // so a second call in between started another batch over it and the first batch's paths stayed "pending".
    property bool copierBusy: false

    function runCopies(): void {
        if (!copyDirReady || copierBusy || copyQueue.length === 0)
            return;
        copierBusy = true;
        copyBatch = copyQueue.slice(0, 16);
        copyQueue = copyQueue.slice(16);
        const args = [];
        for (const q of copyBatch)
            args.push(String(q.n), String(q.sid), q.path);
        copier.command = ["sh", "-c", copyScript, "gf-image-copy", copyDir, String(History.MAX_IMAGE_FILE_BYTES), String(copyWindow),
            String(Math.max(0, Math.floor(copyBudgetBytes))), String(Math.max(0, copyShareBytes)), keptCopyNumbers().join(","),
            Quickshell.shellPath("services/image-copy.py")].concat(args);
        copier.running = true;
    }

    // Line i of the helper's output answers copyBatch[i]: "ok" or "no", then the numbers of the copies it evicted (also
    // when the copy then failed). An evicted copy's path keeps a "gone" entry (not shown, not re-made on use; a new
    // notification naming it copies it again).
    function copiesDone(output: string): void {
        copierBusy = false;
        const lines = String(output || "").split("\n");
        const next = Object.keys(localCopies).length > 4 * copyWindow ? {} : Object.assign({}, localCopies);
        for (let i = 0; i < copyBatch.length; i++) {
            const q = copyBatch[i];
            const words = String(lines[i] || "").split(" ");
            if (words[0] === "ok") {
                next[q.path] = {state: "ok", n: q.n, sid: q.sid};
            } else {
                next[q.path] = {state: "no", n: -1, sid: 0};
                console.info("grassfield-notifications: a notification image is not a regular file of at most " + History.MAX_IMAGE_FILE_BYTES + " bytes, not an image rsvg-convert could re-encode, or does not fit the " + copyBudgetBytes + "-byte budget of copies or its sender's half of it; not shown");
            }
            for (const word of words.slice(1)) {
                const evicted = Number(word);
                for (const path in next) {
                    if (next[path].state === "ok" && next[path].n === evicted)
                        next[path] = {state: "gone", n: -1, sid: 0};
                }
            }
        }
        copyBatch = [];
        localCopies = next;
        Qt.callLater(runCopies);
    }

    Process {
        id: copier
        stdout: StdioCollector {
            onStreamFinished: root.copiesDone(text)
        }
    }

    // Empties (and creates, 0700) the private copy directory once at start; copies wait for it.
    Process {
        id: copyPrepare
        running: root.copyDir !== ""
        command: ["sh", "-c", "case $1 in /*/grassfield-notification-images-*) ;; *) exit 1 ;; esac; rm -rf -- \"$1\" && mkdir -m 700 -- \"$1\"", "gf-image-copy-prepare", root.copyDir]
        // Quickshell's qmltypes name QProcess::ExitStatus without exporting it (metadata quirk).
        // qmllint disable signal-handler-parameters
        onExited: code => {
            // qmllint enable signal-handler-parameters
            root.copyDirReady = code === 0;
            if (code !== 0)
                console.warn("grassfield-notifications: the private image directory could not be prepared; local notification images are not shown");
            root.runCopies();
        }
    }

    // The notification's image hint as kept: "" when it is not a local file, image data the app sent or a theme name
    // (History.imageRef, GF-114: a URL is never fetched). Logged with its scheme only, never the reference.
    function keptImage(image: string, sender: string, id: int): string {
        const ref = History.imageRef(image);
        if (ref.kind === "attached")
            attachedTo[ref.source] = id;
        if (ref.kind === "file")
            requestCopy(History.localPathOf(ref.source), true, sender); // shown as a private copy once made (copySourceOf)
        else if (ref.kind === "themed")
            ThemeIcons.check(ref.name, true); // a user icon of that name is copied again for each new notification
        if (ref.kind !== "refused")
            return image;
        console.info("grassfield-notifications: a notification image was refused (" + (History.imageScheme(image) || "no scheme") + "): only local files, attached image data and theme icons are shown");
        return "";
    }

    // An app icon path is shown like an image file, as a private copy (copySourceOf); a name is kept only when it is a
    // plain theme name (History.keptAppIcon, review of 6e24d36); anything else is dropped at intake (the generic icon).
    function checkedAppIcon(icon: string, sender: string): string {
        const kept = History.keptAppIcon(icon);
        if (kept !== icon)
            console.info("grassfield-notifications: a notification app icon was refused: only plain theme names and local image files are shown");
        if (kept.startsWith("/") || kept.toLowerCase().startsWith("file:"))
            requestCopy(History.localPathOf(kept), true, sender);
        else if (kept !== "")
            ThemeIcons.check(kept, true);
        return kept;
    }

    // `old`: the entry this one replaces when the sender changed the text of a shown notification, else null. The texts are
    // bounded here, at intake (History.bounded). Pictures the old entry already names are not copied again: each fresh copy
    // runs the copy helper and reloads the picture in every row, several times a second for a progress notification.
    function makeEntry(n: var, key: string, old: var): var {
        const appName = History.bounded(n.appName, History.MAX_LINE);
        const sameIcon = old && old.appIcon !== "" && History.keptAppIcon(n.appIcon) === old.appIcon;
        const sameImage = old && old.image === n.image;
        return {
            key: key,
            nid: n.id,
            appName: appName,
            appIcon: sameIcon ? old.appIcon : checkedAppIcon(n.appIcon, appName),
            desktop: History.desktopId(n.desktopEntry),
            image: sameImage ? old.image : keptImage(n.image, appName, n.id),
            summary: History.bounded(n.summary, History.MAX_LINE),
            body: History.bounded(n.body, History.MAX_BODY),
            bodyHtml: Sanitizer.sanitize(n.body),
            time: Date.now(),
            urgency: n.urgency === NotificationUrgency.Critical ? 2 : (n.urgency === NotificationUrgency.Low ? 0 : 1),
            transient: n.transient,
            resident: n.resident,
            actions: actionsOf(n),
            restored: false,
            origin: History.originOf(n.hints),
            replyTo: n.hasInlineReply ? History.replyHint(n.inlineReplyPlaceholder, n.hints, qsTr("Reply")) : ""
        };
    }

    // A notification arrived from the server.
    function accept(n: var): void {
        n.tracked = true;
        let key = "";
        for (const k in liveByKey) {
            if (liveByKey[k] === n)
                key = k;
        }
        const isNew = key === "";
        if (isNew) {
            counter++;
            key = Date.now() + "-" + counter;
            liveByKey[key] = n;
            tracker.createObject(root, {notif: n, key: key});
        }
        const entry = makeEntry(n, key, null);
        const timeout = bannerTimeoutOf(entry, n.expireTimeout);
        if (isNew)
            addEntry(entry);
        else
            replaceEntry(key, entry, timeout);
        if (isNew)
            announce(entry, timeout, n);
        else if (timeout !== null)
            showBanner(entry, timeout);
    }

    // The banner of a notification that is news, and its sound. `timeout`: bannerTimeoutOf's.
    function announce(entry: var, timeout: var, n: var): void {
        if (timeout === null) {
            miss(entry.key);
            return;
        }
        showBanner(entry, timeout);
        // The notification sound (Q-38): History.bannerSound, then Sounds (its switch, the volume, Calm). An allowed app's
        // banner (Q-42's exceptions) brings its sound through Calm; a critical one shows through Calm silently, as before.
        if (History.bannerSound(true, entry.urgency, n.hints))
            Sounds.playNotice("notification", calm && !recordingCalm && NotificationPrefs.allowedIn(root.calmApps, entry.appName));
    }

    // The banner of an entry: null for none (Calm, unless critical or an allowed app; the sender's alert style None), else its
    // timeout in ms (0: it stays). Notification.expireTimeout is in milliseconds (see History.bannerTimeout). Alert style of
    // the sender (GF-107): None shows no banner, Alerts stay until dismissed.
    function bannerTimeoutOf(entry: var, expireTimeout: real): var {
        if (CalmMode.holdsBanner(calm, recordingCalm, entry.urgency, entry.appName, root.calmApps))
            return null;
        return NotificationPrefs.bannerTimeoutFor(NotificationPrefs.styleFor(Settings.notificationsAppStyles, entry.appName),
            History.bannerTimeout(entry.urgency, expireTimeout, Tokens.notificationBannerTimeout));
    }

    // Live notifications whose entry was pruned must not leak.
    function pruneLive(): void {
        const kept = {};
        history.forEach(e => kept[e.key] = true);
        for (const k in liveByKey) {
            if (!kept[k])
                dropLive(k);
        }
    }

    // The sender (or we) closed the notification.
    function closed(key: string, reason: int): void {
        delete liveByKey[key];
        delete drafts[key];
        if (sending[key])
            sent(key);
        expireBanner(key);
        if (reason === NotificationCloseReason.CloseRequested) {
            setHistory(History.removeKey(history, key));
        } else {
            // An entry that was pruned meanwhile has nothing left to update.
            const hi = history.findIndex(e => e.key === key);
            if (hi < 0)
                return;
            const next = history.slice();
            next[hi] = Object.assign({}, history[hi], {nid: -1});
            history = next;
            saveTimer.restart();
            const ci = shownKeys.indexOf(key);
            if (ci >= 0)
                centerStore.set(ci, {nid: -1});
        }
    }

    // The sender replaced a notification (replaces_id): Quickshell updates the same object in place and emits one change
    // signal per property that changed; the tracker gathers them into one call per event-loop turn (audit B-09). Any field
    // counts (audit B-12): urgency, timeout, icon and picture as well as the texts. A replacement raised to critical shows
    // through Calm and stays, also when its banner had already gone. (A replacement that changes nothing at all
    // emits no signal: Quickshell gives no other sign of it.)
    function updated(key: string, n: var): void {
        const old = entryFor(key);
        if (!old)
            return;
        const entry = makeEntry(n, key, old);
        const timeout = bannerTimeoutOf(entry, n.expireTimeout);
        // The answer went: the conversation goes on.
        if (sending[key]) {
            delete drafts[key];
            sent(key);
        }
        // A new message in a conversation whose banner has gone is news, as a first one is: at the top of the Feed, with a banner.
        const said = entry.replyTo !== "" && (entry.body !== old.body || entry.summary !== old.summary);
        if (said && !centerOpen && indexOfKey(bannerStore, key) < 0) {
            setHistory(History.removeKey(history, key));
            addEntry(entry);
            announce(entry, timeout, n);
            return;
        }
        replaceEntry(key, entry, timeout);
        if (entry.urgency === 2 && old.urgency !== 2 && timeout !== null && indexOfKey(bannerStore, key) < 0)
            showBanner(entry, timeout);
    }

    // ---- persistence ----

    // How long the panel keeps notifications: a day with "1 Day", else a week (the "never" setting only means nothing is
    // written to disk; the session's notifications stay in the panel).
    readonly property real keepMs: Settings.notificationsHistory === "day" ? 24 * 3600 * 1000 : 0

    // False once a file written by a newer version was found: it is never rewritten (read only).
    property bool historyWritable: true

    function loadHistory(text: string): void {
        // Entries received before the file was read stay on top.
        const found = History.inspect(text, Date.now(), keepMs);
        if (found.status === "future") {
            historyWritable = false;
            console.warn("notifications: " + historyPath + " was written by a newer version; it is left as it is and not rewritten");
        } else if (found.status === "corrupt") {
            // Moved aside (0600), a fresh file is written from here on; the notification history stays usable.
            console.warn("notifications: " + historyPath + " is damaged; moving it aside as notifications.json.corrupt-<time>");
            quarantine.running = true;
        }
        found.entries.forEach(e => e.bodyHtml = Sanitizer.sanitize(e.body));
        history = History.prune(history.concat(found.entries), Date.now(), keepMs);
        count = history.length;
        // A failure while the Center is rebuilt must not leave historyReady false: nothing would be saved for the whole run.
        try {
            rebuildCenter();
        } catch (e) {
            console.warn("notifications: the Notification Center could not be rebuilt from the history: " + e);
        }
        if (found.status !== "corrupt")
            historyReady = true;
        // Entries saved by an earlier version (bodies of an app whose previews are Never, entries past the retention) leave the
        // file at the first write after the load.
        if (found.status === "ok")
            saveTimer.restart();
    }

    // A damaged history file is kept for inspection, never silently overwritten.
    Process {
        id: quarantine
        // The fresh file is created only when the damaged one was really moved aside (quarantine-history.sh).
        command: ["sh", Quickshell.shellPath("notifications/quarantine-history.sh"), root.historyPath, String(Date.now())]
        // Quickshell's qmltypes name QProcess::ExitStatus without exporting it (metadata quirk).
        // qmllint disable signal-handler-parameters
        onExited: exitCode => {
            // qmllint enable signal-handler-parameters
            if (exitCode !== 0) {
                root.historyWritable = false;
                console.warn("notifications: the damaged history file could not be moved aside; it is left as it is and not rewritten");
            }
            root.historyReady = true;
        }
    }

    function checkOwner(output: string): void {
        const match = /PID=(\d+)/.exec(output);
        if (match && parseInt(match[1], 10) === Quickshell.processId) {
            serverState = "active";
        } else {
            serverState = "external";
            console.warn("notifications: org.freedesktop.Notifications is owned by another process; banners and history are off (degraded)");
        }
    }

    Component.onCompleted: {
        if (!serverEnabled) {
            serverState = "disabled";
            console.info("notifications: dev session on the shared bus; server disabled (use GRASSFIELD_PRIVATE_BUS=1)");
        }
        prepare.running = true;
    }

    // The state directory and the history file are created with restrictive modes before the
    // first write: FileView cannot set modes, and its atomic write only keeps the mode of an
    // existing target.
    Process {
        id: prepare
        command: ["sh", "-c", "umask 077; mkdir -p -m 700 \"$1\"; chmod 700 \"$1\"; [ -e \"$2\" ] || install -m 600 /dev/null \"$2\"; chmod 600 \"$2\"", "sh", root.stateDir, root.historyPath]
        onRunningChanged: {
            if (!running)
                file.path = root.historyPath;
        }
    }

    StateFile {
        id: file
        onLoaded: root.loadHistory(file.text())
        onLoadFailed: root.historyReady = true
    }

    // A change of the retention or of a previews policy rewrites the file at once (bodies of an app set to Never leave it).
    Connections {
        target: Settings

        function onNotificationsHistoryChanged(): void {
            saveTimer.restart();
        }

        function onNotificationsPreviewsChanged(): void {
            saveTimer.restart();
        }

        function onNotificationsAppPreviewsChanged(): void {
            saveTimer.restart();
        }
    }

    Timer {
        id: saveTimer
        interval: 400
        onTriggered: {
            if (root.historyReady && root.historyWritable && root.serverState !== "external")
                file.write(History.serialize(root.history, Date.now(), {
                    keep: Settings.notificationsHistory !== "never",
                    maxAgeMs: NotificationPrefs.historyMaxAge(Settings.notificationsHistory),
                    textKept: app => NotificationPrefs.effective(Settings.notificationsAppPreviews, app, Settings.notificationsPreviews) !== "never"
                }));
        }
    }

    Timer {
        interval: 30000
        running: true
        repeat: true
        onTriggered: {
            root.nowMs = Date.now();
            const kept = History.prune(root.history, root.nowMs, root.keepMs);
            if (kept.length !== root.history.length) {
                root.setHistory(kept);
                root.pruneLive();
            }
        }
    }

    Component {
        id: bannerTimer

        Timer {
            required property string key
            property bool held: false

            running: !held
            repeat: false
            onTriggered: {
                root.miss(key);
                root.expireBanner(key);
            }
        }
    }

    // One tracker per live notification: forwards replacement updates and closing.
    Component {
        id: tracker

        QtObject {
            id: t

            required property var notif
            required property string key
            // A change signal arrived this turn: one update follows (a replacement emits one signal per changed property).
            property bool pending: false

            function changed(): void {
                if (t.pending)
                    return;
                t.pending = true;
                Qt.callLater(t.flush);
            }

            function flush(): void {
                if (!t.pending)
                    return;
                t.pending = false;
                root.updated(t.key, t.notif);
            }

            property Connections watch: Connections {
                target: t.notif

                function onClosed(reason: int): void {
                    t.pending = false;
                    root.closed(t.key, reason);
                    t.destroy();
                }

                function onSummaryChanged(): void {
                    t.changed();
                }

                function onBodyChanged(): void {
                    t.changed();
                }

                function onActionsChanged(): void {
                    t.changed();
                }

                function onUrgencyChanged(): void {
                    t.changed();
                }

                function onExpireTimeoutChanged(): void {
                    t.changed();
                }

                function onImageChanged(): void {
                    t.changed();
                }

                function onAppIconChanged(): void {
                    t.changed();
                }

                function onAppNameChanged(): void {
                    t.changed();
                }
            }
        }
    }

    Instantiator {
        active: root.serverEnabled
        model: 1

        delegate: NotificationServer {
            keepOnReload: false
            bodySupported: true
            bodyMarkupSupported: true
            bodyHyperlinksSupported: false
            bodyImagesSupported: false
            actionsSupported: true
            actionIconsSupported: false
            imageSupported: true
            persistenceSupported: true
            inlineReplySupported: true
            // The extra hints read (Notification.hints): a sender asking for no sound (History.bannerSound), the device a
            // notification comes from (History.originOf) and what its answer's field says (History.replyHint).
            extraHints: ["suppress-sound", "x-kde-origin-name", "x-kde-reply-placeholder-text"]
            onNotification: n => root.accept(n)
            Component.onCompleted: ownerCheck.start()
        }
    }

    Timer {
        id: ownerCheck
        interval: 1500
        onTriggered: ownerProbe.running = true
    }

    Process {
        id: ownerProbe
        command: ["busctl", "--user", "status", "org.freedesktop.Notifications"]
        stdout: StdioCollector {
            onStreamFinished: root.checkOwner(text)
        }
    }

    // ---- test hooks (IPC, gated by testHooks) ----

    function hookRefused(name: string): string {
        console.warn("notifications: " + name + " is a test hook (GRASSFIELD_DEV=1 and GRASSFIELD_VISUAL_FIXTURES=1 only); refused");
        return "refused: " + name + " is a test hook";
    }

    function hookInvoke(actionId: string): string {
        if (!testHooks)
            return hookRefused("invoke");
        for (const e of history) {
            if (e.nid >= 0) {
                if (actionId === "default")
                    activateDefault(e.key);
                else
                    invokeAction(e.key, actionId);
                return "invoked " + actionId + " on " + e.summary;
            }
        }
        return "no live notification";
    }

    function hookClearAll(): string {
        if (!testHooks)
            return hookRefused("clearAll");
        clearAll();
        return "ok";
    }

    function hookDismissAll(): string {
        if (!testHooks)
            return hookRefused("dismissAll");
        while (bannerCount > 0)
            dismissBanner(bannerModel.get(0).key);
        return "ok";
    }

    IpcHandler {
        target: "notifications"
        // A key binding calls it: it answers the key in-process (platform/shortcuts, CIO-01).
        Component.onCompleted: Shortcuts.attach(this)

        function toggleCenter(): void {
            root.toggleCenter("");
        }

        // Test hook: refused outside a dev session (VisualFixtures.dev, SEC-04: another process must not silence
        // notifications, security notices included, behind the user's back). The user's switch is Quick Settings.
        function calm(on: bool): void {
            if (VisualFixtures.dev)
                root.setCalm(on);
        }

        // Test hook (no pointer in the nested session): runs an action of the newest live
        // notification as a click on its button would ("default" = click on the banner).
        function invoke(actionId: string): string {
            return root.hookInvoke(actionId);
        }

        // Test hook: one-line state (dev session only).
        function status(): string {
            if (!VisualFixtures.dev)
                return "refused";
            return "server=" + root.serverState + " history=" + root.count + " banners=" + root.bannerCount
                + " calm=" + root.calm + " center=" + root.centerOpen + " keyboard=" + (root.centerOpen && root.centerKeyboardScreen === root.centerScreen)
                + " keyboardOn=" + (root.centerKeyboardScreen === "" ? "none" : root.centerKeyboardScreen);
        }

        // Test hook: remove every entry (history, banners, Center); the UI has no global Clear All.
        function clearAll(): string {
            return root.hookClearAll();
        }

        // Test hook: dismiss every banner as a swipe would.
        function dismissAll(): string {
            return root.hookDismissAll();
        }
    }
}
