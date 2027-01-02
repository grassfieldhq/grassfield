//@ pragma Env QSG_RENDER_LOOP=basic
// Qt's basic render loop (stability audit 2026-11-30, 4.1 and 4.2; ADR-0060 amendment of 2026-12-01): every window of this
// process is drawn on the GUI thread with ONE graphics context, its pipelines and glyph and texture atlases shared, instead of
// one render thread and one context per window (the threaded loop, Qt's default on Wayland). Measured on the audit's bench (real
// shell, headless sway, llvmpipe): 970 -> 790 MB on three outputs; the memory of an unplugged output's windows comes back (the
// threaded loop left it in the jemalloc arenas of the exited render threads: +105, +28, +18 MB per unplug cycle, flat now); a
// new surface draws its first frame in 37.5 ms instead of 76; frames of the Overview opening on three outputs within 20 ms
// 58.7 % instead of 39.2 %. Gate P3 (`just gate-frames --real`) judges it on real hardware. The security process keeps Qt's
// default (security.qml is its own root).
// Qt writes what it compiled for a window (its pipelines, its shader programs) into the person's cache when the window goes, and has the
// disk confirm it (fdatasync) on the GUI thread. A menu, Search, Apps, a banner: each is a window that goes when it closes. On a disk
// another program keeps busy the menu bar, the Dock and every click stopped for as long as that takes (up to 17.8 s, report of 2026-12-28).
// Not kept: Mesa keeps the compiled shaders in a cache of its own, written on its own threads (ADR-0060, amendment of 2026-12-28).
//@ pragma Env QSG_RHI_DISABLE_DISK_CACHE=1
//@ pragma Env QT_DISABLE_SHADER_DISK_CACHE=1
pragma ComponentBehavior: Bound
// The context of this file's strings. The package runs it as shell-core.qml (scripts/dev/migrate-qs-imports.py), and qsTr() takes the file's
// name for its context: without this line every string below was English in an installed session, and only there. Qt 6.12 keeps the
// line only in a file where a property is bound to a qsTr() (updateNotice.title below); in calls alone it is ignored.
pragma Translator: "shell"
import qs.platform
import qs.agent
import qs.capture
import qs.desktop
import qs.dock
import qs.jose
import qs.layouts
import qs.lib
import qs.apps
import qs.menubar
import qs.miniature
import qs.notifications
import qs.osd
import qs.overview
import qs.overlay
import qs.plateaus
import qs.platform.shortcuts
import qs.saver
import qs.search
import qs.switcher
import qs.whatsnew
import qs.services
import QtQuick
import Quickshell
import Quickshell.Io
import Grassfield.I18n
import Grassfield.Ui
import "platform/ExtensionStatus.js" as ExtensionStatus

// grassfield-shell root. Settings feed the design-system Appearance singleton; surfaces
// read Appearance and Tokens only.
ShellRoot {
    id: root

    // Never reload on file changes: a reload is a security event for the session lock (R12,
    // shell/security/lock/Lock.qml). Re-applied by every reload (Quickshell resets it to true).
    // Development restarts the shell instead (scripts/dev/shell-run.sh).
    settings.watchFiles: false

    // Instantiates the Translator singleton first: it installs the catalog (GRASSFIELD_LANG or system
    // locale) before the surfaces below evaluate their qsTr() strings.
    readonly property string language: Translator.language

    // The session configuration's watchers (keyboard.lua and mouse-trackpad.lua, SessionConfig, ADR-0031 amendment) start with
    // the shell: Quickshell makes a singleton only when it is first used, and nothing else uses it before a display trial.
    readonly property int sessionConfigReloads: SessionConfig.reloads

    // The formats of dates, times and numbers (region.formats, Settings > General > Language & Region): the Translator makes
    // them the default locale, so every Qt.locale() of the shell (menu bar clock, widgets, lock screen) follows.
    Binding {
        target: Translator
        property: "formats"
        value: Settings.regionFormats
    }

    Binding {
        target: Appearance
        property: "dark"
        value: Settings.dark
    }

    // Lock state and lock requests (ADR-0041 step 1, S2): the lock, idle and the sleep inhibitor run in the security process
    // (shell/security.qml), never here. LockClient reads the state it publishes, fail closed (no state, a stale beat, a lock
    // being acquired or held, or the compositor's own lock signal read locked), and every refusal of the UI reads it
    // through SessionState.locked. Nothing in this process imports qs.security.lock or qs.security.idle.
    Binding {
        target: SessionState
        property: "locked"
        value: LockClient.locked
    }
    Binding {
        target: SessionState
        property: "lockStarting"
        value: LockClient.lockStarting
    }
    // Whether the lock is known to be held: the paths that only lock or end the session stay open while it is not (the
    // security process is down while the session was unlocked: a lock request must still reach it).
    Binding {
        target: SessionState
        property: "lockConfirmed"
        value: LockClient.lockConfirmed
    }
    // Whether the Grassfield menu offers "Change User…" (ADR-0096).
    Binding {
        target: SessionState
        property: "changeUserOffered"
        value: LockClient.changeUser
    }
    // The compositor's own lock signal (hyprland-lock-notify-v1, read by the clipboard helpers while one runs): one more input
    // of LockClient.locked, so a push the UI missed never reads unlocked once the compositor holds a lock.
    Binding {
        target: LockClient
        property: "compositorLocked"
        value: Clipboard.helperLocked || Connect.helperLocked
    }
    // Applications' org.freedesktop.ScreenSaver inhibitors (GF-016, served by the menu bridge to this process) and Stay Awake
    // (ADR-0079 section 3.4): leased to the security process's idle module (`idle inhibit`), renewed while they last.
    readonly property bool idleInhibited: MenuBridge.screenSaverInhibited || StayAwake.on
    Binding {
        target: LockClient
        property: "busInhibited"
        value: root.idleInhibited
    }
    // A player that plays keeps the computer from going to sleep by itself (`idle playing`), nothing else.
    Binding {
        target: LockClient
        property: "mediaPlaying"
        value: Media.playing
    }
    // Where the lock's clouds came to rest (published with the lock state): the desktop draws them there (ADR-0040 step 9).
    Connections {
        target: LockClient

        function onMotionChanged(): void {
            const m = LockClient.motion;
            for (const output of Object.keys(m))
                WallpaperState.setMotion(output, m[output]);
        }
    }

    // The Dock's keyboard mode for the tiling popover, which never opens over it (services/TilingHover, TL22).
    Binding {
        target: TilingHover
        property: "dockKeyboard"
        value: dock.keyboardMode
    }

    // The polkit sheet and the secret sheets run in the security process with the lock (ADR-0041 S3), never here. What the UI
    // knows of them comes with the lock state (LockClient, fail closed: true without a fresh state): a sheet is open (the
    // clipboard history records nothing meanwhile and 2 s after, ADR-0034 Q11; the tiling popover waits), and a sheet or its
    // key sink may hold the keyboard (the capture toolbar maps nothing as Exclusive meanwhile).
    Binding {
        target: SessionState
        property: "authorizing"
        value: LockClient.authorizing
    }
    Binding {
        target: SessionState
        property: "securityKeyboard"
        value: LockClient.securityKeyboard
    }
    Binding {
        target: SessionState
        property: "sheetOpen"
        value: LockClient.sheetKeys
    }
    // A sheet opened (published fresh): the menus and panels close, so the sheet alone takes the attention (the polkit
    // agent closed them in process before S3).
    Connections {
        target: LockClient

        function onSheetShownChanged(): void {
            if (LockClient.sheetShown)
                Popups.close();
        }
    }

    // Apps the person cannot see get less CPU and I/O (ADR-0048). While the overview or the app switcher is open every
    // window counts as visible and every limit is lifted at once (the person is about to pick one). Also starts the service.
    Binding {
        target: AppEnergy
        property: "awake"
        value: (root.overviewSurface ? root.overviewSurface.open : false) || switcher.active
    }
    Connections {
        target: Apps

        function onComingForward(toplevels: var): void {
            AppEnergy.wakeToplevels(toplevels);
        }
    }

    // What a closed lid does (Settings > Battery, Q-170): the service starts with the session. grassfield-lid asks for the choice of the power
    // source in use, "sleep", "stay" or "auto" ("" until the power source and the settings are known).
    readonly property bool lidHeld: LidChoice.held
    IpcHandler {
        target: "lid"

        function choice(): string {
            return LidChoice.answer;
        }
    }

    Connections {
        target: SessionState

        function onLockRequested(reason: string): void {
            LockClient.request(reason);
        }
    }

    Binding {
        target: Appearance
        property: "transparency"
        value: Settings.transparency
    }

    Binding {
        target: Appearance
        property: "reduceTransparency"
        value: Settings.reduceTransparency
    }

    // The Mist's level (Q-8): Opaque, Mist or Light Mist for every Mist surface of the shell.
    Binding {
        target: Appearance
        property: "mistLevel"
        value: Settings.mistLevel
    }

    Binding {
        target: Appearance
        property: "reduceMotion"
        value: Settings.reduceMotion
    }

    Binding {
        target: Appearance
        property: "increaseContrast"
        value: Settings.increaseContrast
    }

    Binding {
        target: Appearance
        property: "textScale"
        value: Settings.textSize
    }

    // Every time of day, in the hours the menu bar's clock uses (menubar.clockHours).
    Binding {
        target: Appearance
        property: "clockHours"
        value: Settings.menubarClockHours
    }

    Binding {
        target: Appearance
        property: "effects"
        value: Settings.materialProfile
    }

    Binding {
        target: Appearance
        property: "density"
        value: Settings.density
    }

    // The side of a window's capsule (windows.controlsSide; cahier des charges R-4.1.5): the shell draws none, but its surfaces
    // that picture a window follow it, and the compositor plugin gets it from Compositor.
    Binding {
        target: Appearance
        property: "controlsSide"
        value: Settings.controlsSide
    }

    Binding {
        target: Appearance
        property: "accentSetting"
        value: Settings.accentColor
    }

    Binding {
        target: Appearance
        property: "highlightSetting"
        value: Settings.accentHighlight
    }

    // Adaptive glass: what lies behind it on each output, when known (ADR-0024 G-3).
    Binding {
        target: Appearance
        property: "backdrops"
        value: Backdrop.known
    }

    // Highland Mist follows the time of day (owner decision Q-52, ADR-0075): the phase the artwork shows, and the outputs whose
    // wallpaper has phases. The glide and the gates (Increase Contrast, Reduce Transparency, the Opaque level) are Appearance's.
    Binding {
        target: Appearance
        property: "dayPhase"
        value: DayPhase.shown
    }

    Binding {
        target: Appearance
        property: "mistPhased"
        value: Backdrop.phased
    }

    // Menu shortcuts: keycap symbols on an Apple keyboard, the text on a PC (keyboard.shortcutStyle, owner decision 2026-10-26).
    Binding {
        target: Appearance
        property: "shortcutStyle"
        value: MenuShortcut.style(Settings.keyboardShortcutStyle, SystemInfo.macDevice)
    }

    Binding {
        target: Appearance
        property: "iconMode"
        value: Settings.iconMode
    }

    Binding {
        target: Appearance
        property: "iconTintSetting"
        value: Settings.iconTint
    }

    Binding {
        target: Appearance
        property: "folderColorSetting"
        value: Settings.folderColor
    }

    // Screen magnification (Settings > Accessibility > Zoom): sent to the compositor once the settings are read, then on change.
    Binding {
        target: Zoom
        property: "ready"
        value: Settings.validRead
    }

    // The colour filter (Settings > Accessibility > Display): the same.
    Binding {
        target: ColorFilter
        property: "ready"
        value: Settings.validRead
    }

    // The picture that turns with the computer (Settings > Displays): the same.
    Binding {
        target: PanelRotation
        property: "ready"
        value: Settings.validRead
    }

    // The apps of last time (Settings > General > Login Items): the same.
    Binding {
        target: ReopenApps
        property: "ready"
        value: Settings.validRead
    }

    // The profile that is on, and the desktops of the work groups (docs/specs/profiles.md): the same.
    Binding {
        target: Profiles
        property: "ready"
        value: Settings.validRead
    }

    // During a meeting of the agenda a profile may start (R-6.18.3).
    Binding {
        target: Profiles
        property: "inMeeting"
        value: Agenda.meeting !== null
    }

    // The morning's notice and the reminders of the agenda (docs/specs/day.md): the same.
    Binding {
        target: Day
        property: "ready"
        value: Settings.validRead
    }
    Connections {
        target: Day

        function onWordsAsked(): void {
            root.searchNow()?.openDay();
        }
    }

    Binding {
        target: WorkGroups
        property: "ready"
        value: Settings.validRead
    }

    // The keyboard on the screen (Settings > Accessibility > Keyboard): the same.
    Binding {
        target: OnScreenKeyboard
        property: "ready"
        value: Settings.validRead
    }

    // The screen reader (Settings > Accessibility > Screen Reader): its service follows the setting once the settings are read.
    Binding {
        target: ScreenReader
        property: "ready"
        value: Settings.validRead
    }
    Connections {
        target: ScreenReader
        function onMissing(): void {
            SettingsApp.openSection("accessibility-screen-reader");
        }
    }

    // Settings > Displays (ADR-0031): the backlight goes into the displays state the Settings app reads.
    Binding {
        target: Displays
        property: "backlight"
        value: Brightness.deviceAvailable ? {device: Brightness.device, level: Brightness.deviceLevel} : null
    }
    // The display connected without wires (docs/specs/wireless-display.md): Settings says it, and ends it. Reading it starts the service, which
    // removes what a shell that died left behind.
    Binding {
        target: Displays
        property: "wireless"
        value: WirelessDisplay.busy ? {phase: WirelessDisplay.phase, name: WirelessDisplay.name} : null
    }
    // A display without a mode is read again on a timer only where no one sees the reload's flash (audit SC-05).
    Binding {
        target: Displays
        property: "quiet"
        value: LockClient.locked || LockClient.displaysOff
    }

    // Pointer size (Settings > Accessibility > Pointer): the compositor is asked for the new size live.
    Binding {
        target: Pointer
        property: "size"
        value: Settings.pointerSize
    }

    // Reduce Motion: the pointer's still twin (the busy pointer stands still, ADR-0014 amendment 2026-12-10).
    Binding {
        target: Pointer
        property: "still"
        value: Settings.reduceMotion
    }

    // Pointer colours: the cursor theme is regenerated (debounced, off the UI thread) and switched to; the state of the
    // build is written next to grassfield.json for the Settings app.
    Binding {
        target: Pointer
        property: "outlineColor"
        value: Settings.pointerOutlineColor
    }

    Binding {
        target: Pointer
        property: "fillColor"
        value: Settings.pointerFillColor
    }

    // The colours are the stored ones only once the file is read (a custom theme from an earlier session is kept until then).
    Binding {
        target: Pointer
        property: "colorsKnown"
        value: Settings.validRead
    }

    // A malformed grassfield.json is not a read: the compositor theme and the custom theme on disk stay as they are.
    Binding {
        target: Pointer
        property: "settingsFailed"
        value: Settings.writeBlocked
    }

    Binding {
        target: Pointer
        property: "statusPath"
        value: Settings.configDir + "/pointer-theme.json"
    }

    // One degraded-mode notice when the compositor extension is absent; withdrawn if it loads later.
    property string degradedNoticeKey: ""
    // The plain notice was shown because the tool had not answered in time: its answer still replaces it (A3-33).
    property bool degradedProvisional: false
    // The Hyprland whose missing extension was said while this session goes on (ExtensionStatus.early).
    property string extensionEarlyVersion: ""
    // Why it is absent (ADR-0009 "Amendment 2026-10-23", GF-033): the session loads no build that is not made for the
    // Hyprland that runs. The rebuild tool says whether none is (--status); with the opt-in setting
    // windows.rebuildExtension the shell builds it once in the background (--session) and says how it went.
    readonly property string extensionTool: "/usr/lib/grassfield/grassfield-compositor-rebuild"
    property string extensionVersion: ""
    property bool extensionRebuildTried: false
    // The build that needs rebuilding was made from an older Grassfield (ExtensionStatus "stale"): its notices speak of an
    // update to finish, never of the Hyprland version.
    property bool extensionStale: false
    // The session loaded none after a crash of the compositor in the extension (ExtensionStatus "crashed", ADR-0041 step 6b):
    // the click on its notice turns it on again, and the answer speaks of that, not of a rebuild.
    property bool extensionCrashed: false

    // The degraded notice is shown once the compositor extension is known to be absent (Capabilities.absent: not at the
    // first timeout, a loaded plugin can answer late at login) and withdrawn when it is present.
    function syncDegradedNotice(): void {
        if (Capabilities.absent && degradedNoticeKey === "") {
            if (!extensionStatus.running) {
                extensionStatus.running = true;
                extensionStatusLate.restart();
            }
        } else if (!Capabilities.absent && degradedNoticeKey !== "") {
            Notifications.clear(degradedNoticeKey);
            degradedNoticeKey = "";
        }
    }

    function takeExtensionStatus(text: string): void {
        if (Capabilities.absent)
            postDegradedNotice(text);
        else
            postEarlyNotice(text);
    }

    // pacman's database changed while the session goes on: is there an extension for the Hyprland now installed?
    function checkExtensionEarly(): void {
        if (Capabilities.pluginPresent && !extensionStatus.running && !extensionSession.running)
            extensionStatus.running = true;
    }

    function postEarlyNotice(text: string): void {
        const status = ExtensionStatus.parse(text);
        const step = ExtensionStatus.early(status, Settings.windowsRebuildExtension, extensionEarlyVersion);
        if (step === "")
            return;
        extensionVersion = ExtensionStatus.version(status);
        extensionEarlyVersion = extensionVersion;
        extensionStale = ExtensionStatus.notice(status) === "stale";
        extensionRebuildTried = false; // another Hyprland than the one an earlier build was for
        console.info("grassfield: no compositor extension for the installed Hyprland (" + step + ")");
        if (step === "rebuild")
            startExtensionRebuild("the setting");
        else
            Notifications.postInternalAction(qsTr("Keep your window title bars"), qsTr("%1 was installed, and Grassfield’s extension is not built for it yet. Click to build it now: a few minutes, in the background. Otherwise windows have no title bar after you log out.").arg(hyprlandName()), () => root.startExtensionRebuild("the notice"));
    }

    // "Hyprland 0.56.2", or a generic name when the tool gave no version.
    function hyprlandName(): string {
        return extensionVersion !== "" ? qsTr("Hyprland %1").arg(extensionVersion) : qsTr("this version of Hyprland");
    }

    // The notice for the --status answer (`text`, "" when the tool is not there or did not answer in time).
    function postDegradedNotice(text: string): void {
        const inTime = extensionStatusLate.running;
        extensionStatusLate.stop();
        const status = ExtensionStatus.parse(text);
        if (!Capabilities.absent || degradedNoticeKey !== "" && !ExtensionStatus.replaces(degradedProvisional, status))
            return;
        if (degradedNoticeKey !== "")
            Notifications.clear(degradedNoticeKey);
        degradedProvisional = !inTime;
        // The choice is ExtensionStatus.degradedNotice (unit tested: a stale build never gets a text naming Hyprland).
        const key = ExtensionStatus.degradedNotice(status, Settings.windowsRebuildExtension, extensionRebuildTried);
        console.info("grassfield: degraded notice posted (compositor extension absent: " + ExtensionStatus.notice(status) + ")");
        extensionVersion = ExtensionStatus.version(status);
        extensionStale = key.startsWith("stale");
        extensionCrashed = key === "crashed";
        const rebuild = key.endsWith("-rebuilding");
        switch (key) {
        case "crashed":
            // Stability audit of 2026-12-30, ST-L01: the session's own notice said that Grassfield stopped (session.lua); this one
            // says what that costs now and gives it back at a click. The next login loads the extension as before.
            degradedNoticeKey = Notifications.postInternalAction(qsTr("Window extension turned off"), qsTr("Grassfield stopped unexpectedly while its window extension was at work, so the extension is off for now and windows have no title bar. Click to turn it on again. Otherwise it comes back at your next login. Meanwhile, Super+W closes a window."), () => root.startExtensionRebuild("the notice"));
            break;
        case "stale-rebuilding":
            // GF-083's wording: an update finishes at the next login.
            degradedNoticeKey = Notifications.postInternal(qsTr("Updating the window extension"), qsTr("Grassfield was updated, and its window extension is being updated in the background. The title bars of windows come back once it is done, or after the next login. Meanwhile, Super+W closes a window."));
            break;
        case "stale-manual":
            // ADR-0041 step 2d (SP-6): no command to type; a click runs the rebuild the opt-in setting would have run.
            degradedNoticeKey = Notifications.postInternalAction(qsTr("Log out to finish updating"), qsTr("Grassfield was updated. Click to update its window extension, then log out and back in. Until then windows have no title bar: Super+W closes one."), () => root.startExtensionRebuild("the notice"));
            break;
        case "mismatch-rebuilding":
            degradedNoticeKey = Notifications.postInternal(qsTr("Window extension needs a rebuild"), qsTr("It is not built for %1 yet. Windows have no title bar while it is built in the background. Meanwhile, Super+W closes a window and Super+M minimizes it.").arg(hyprlandName()));
            break;
        case "mismatch-manual":
            degradedNoticeKey = Notifications.postInternalAction(qsTr("Window extension needs a rebuild"), qsTr("It is not built for %1 yet, so windows have no title bar. Click to build it: a few minutes, in the background. Meanwhile, Super+W closes a window and Super+M minimizes it.").arg(hyprlandName()), () => root.startExtensionRebuild("the notice"));
            break;
        default:
            degradedNoticeKey = Notifications.postInternal(qsTr("Window extension not loaded"), qsTr("Windows have no title bar. Super+W closes a window and Super+M minimizes it."));
            return;
        }
        if (rebuild)
            startExtensionRebuild("the setting");
    }

    // The background rebuild (`--session`, as the user): started once per shell run by the opt-in setting, or by a click on
    // a manual degraded notice (ADR-0041 step 2d). A second click while it runs, or after it ran, starts nothing: the
    // result notice already said what is next.
    function startExtensionRebuild(why: string): void {
        if (extensionSession.running || extensionRebuildTried)
            return;
        extensionRebuildTried = true;
        console.info("grassfield: compositor extension rebuild started (" + why + ")");
        extensionSession.running = true;
    }

    // The notice for the --session answer.
    function postRebuildResult(text: string): void {
        const status = ExtensionStatus.parse(text);
        const outcome = ExtensionStatus.resultNotice(status, extensionStale, extensionCrashed);
        console.info("grassfield: compositor extension rebuild: " + ExtensionStatus.outcome(status));
        if (outcome === "on-loaded")
            Notifications.postInternal(qsTr("Window extension turned on"), qsTr("Window title bars are back."));
        else if (outcome === "on-built")
            Notifications.postInternal(qsTr("Window extension turned on"), qsTr("Log out and back in to use it."));
        else if (outcome === "updated-loaded")
            Notifications.postInternal(qsTr("Window extension updated"), qsTr("It is up to date and active."));
        else if (outcome === "updated-built")
            Notifications.postInternal(qsTr("Log out to finish updating"), qsTr("The window extension was updated. Log out and back in to use it."));
        else if (outcome === "rebuilt-loaded")
            Notifications.postInternal(qsTr("Window extension rebuilt"), qsTr("It is built for %1 and loaded.").arg(hyprlandName()));
        else if (outcome === "rebuilt-built")
            Notifications.postInternal(qsTr("Window extension rebuilt"), qsTr("It is built for %1. Log out and back in to use it.").arg(hyprlandName()));
        else if (outcome === "cannot-build")
            Notifications.postInternalAction(qsTr("Window extension not rebuilt"), qsTr("Its build tools are missing, or another build is running. Click to open Windows in Settings, which installs them and tries again."), () => SettingsApp.openSection("windows"));
        else
            Notifications.postInternalAction(qsTr("Window extension not rebuilt"), qsTr("The build failed. Click to open Windows in Settings and try again. A new version of Grassfield brings the extension ready made."), () => SettingsApp.openSection("windows"));
    }

    // Bounded (stability audit ST-C07): a status that never ends would keep `running` true, and neither the degraded notice
    // nor checkExtensionEarly would ask again in this run. Stopped, it answers nothing: read as "no answer" below.
    Process {
        id: extensionStatus
        command: ["timeout", "-k", "1", "20", root.extensionTool, "--status"]
        stdout: StdioCollector {
            onStreamFinished: root.takeExtensionStatus(text)
        }
    }

    // No answer (the tool is not installed, or it hangs): the plain notice all the same.
    Timer {
        id: extensionStatusLate
        interval: 3000
        onTriggered: root.postDegradedNotice("")
    }

    Process {
        id: extensionSession
        command: [root.extensionTool, "--session"]
        stdout: StdioCollector {
            onStreamFinished: root.postRebuildResult(text)
        }
    }

    // GF-083: a package update leaves the old shell and compositor plugin running until the next login; the notice asks for that login.
    // One notice per run; nothing is shown while the versions are unknown. While an Update Now run goes
    // on, the notice waits for its end, which says what finishes the update (a restart covers the log out, ADR-0033 s3.7):
    // onRunEnded below. A run still going on after an hour (its runner gone) no longer holds it.
    UpdateNotice {
        id: updateNotice
        readonly property string title: qsTr("Log out to finish updating")
        property bool announced: false
        function announce(): void {
            if (!updatePending || announced)
                return;
            if (SoftwareUpdate.runningOp !== "" && !updateNoticeHeld.expired) {
                updateNoticeHeld.start();
                return;
            }
            announced = true;
            Notifications.postInternal(updateNotice.title, qsTr("Grassfield was updated. Log out and back in to use the new version."));
        }
        onUpdatePendingChanged: announce()
    }

    Timer {
        id: updateNoticeHeld
        property bool expired: false
        interval: 60 * 60 * 1000
        onTriggered: {
            expired = true;
            updateNotice.announce();
        }
    }

    // Software Update (ADR-0033 U14, U20, U22): GF-083's pending logout goes to the pane through software-update.json; each
    // newly found release, and each episode of a [grassfield] that stops every update, is one notice whose click opens
    // Settings > General > Software Update (never for a check the user started: the service does not announce those).
    Binding {
        target: SoftwareUpdate
        property: "logoutPending"
        value: updateNotice.updatePending
    }

    Connections {
        target: SoftwareUpdate

        function onPackagesChanged(): void {
            root.checkExtensionEarly();
        }

        function onAnnounce(kind: string, version: string, installed: string): void {
            const open = () => SettingsApp.openSection("software-update");
            const name = SoftwareUpdate.releaseName(version, installed);
            if (kind === "blocking")
                Notifications.postInternalAction(qsTr("Updates are stopped"), qsTr("Grassfield’s update repository cannot be used, and this stops every system update. Open Updates to turn Grassfield updates off."), open);
            else if (kind === "grassfield")
                Notifications.postInternalAction(qsTr("Grassfield %1 is available").arg(name), qsTr("See what’s new in Updates."), open);
            else if (kind === "security")   // ADR-0050: a Grassfield release its descriptor marks as a security release
                Notifications.postInternalAction(qsTr("Important security update"), qsTr("Grassfield %1 includes important security fixes. Install it in Updates.").arg(name), open);
            else if (kind === "omarchy")
                Notifications.postInternalAction(qsTr("Omarchy %1 is available").arg(name), qsTr("Update Now in Updates installs it."), open);
            else if (kind === "clock")   // the date is before this version of Grassfield was made (A12-07)
                Notifications.postInternalAction(qsTr("The date of this computer is wrong"), qsTr("It is set to %1. Websites and updates do not work without the right date. Open Date & Time to set it.").arg(Appearance.dateTimeText(new Date())), () => SettingsApp.openSection("datetime"));
            else if (kind === "toolkit")   // ADR-0041 step 2b (U31): no package name in the sentence (the service logs them)
                Notifications.postInternalAction(qsTr("Log out to finish updating"), qsTr("Some updates finish when you log out. Log out and back in to use them."), open);
        }

        // The end of an Update Now run (U33): one notice whose click opens the pane. A restart or a log out is not posted when
        // Settings' window is in front: its end sheet asks it there (U29). The restart and the log out are GF-083's notice
        // too: it is never posted after them, and a notice it held for the run is posted after any other end.
        function onRunEnded(kind: string): void {
            updateNoticeHeld.stop();
            updateNoticeHeld.expired = false;   // the next run holds GF-083's notice again
            const finishing = kind === "restart" || kind === "logout";
            if (finishing)
                updateNotice.announced = true;
            const settings = Compositor.frontAppId === "org.grassfield.Settings"
                && Compositor.frontToplevel !== Compositor.taggedToplevel("org.grassfield.Settings", "info");
            const open = () => SettingsApp.openSection("software-update");
            const notices = {
                "restart": [qsTr("Restart to finish updating"), qsTr("The updates are installed. Restart when you’re ready.")],
                "logout": [qsTr("Log out to finish updating"), qsTr("Grassfield was updated. Log out and back in to use the new version.")],
                "migrations": [qsTr("Some of Omarchy’s last steps need its terminal"), qsTr("The updates are installed. Open Updates to finish them.")],
                "aur": [qsTr("Updates installed"), qsTr("Apps from the AUR are updated in Omarchy’s terminal. Open Updates to update them.")],
                "installed": [qsTr("Updates installed"), qsTr("This computer is up to date.")],
                "bootimage": [qsTr("Don’t restart this computer yet"), qsTr("The update could not prepare the computer’s start-up files. Open Updates for details.")],
                "incompatible": [qsTr("This update needs a newer version of Grassfield"), SoftwareUpdate.holdWaitOver()
                    ? qsTr("It’s taking longer than expected. Open Updates to allow system updates Grassfield hasn’t tested.")
                    : qsTr("A compatible Grassfield update is expected soon. You’ll be told when it’s ready.")],
                "terminal": [qsTr("This update needs Omarchy’s terminal"), qsTr("Open Updates to continue it in Omarchy’s terminal.")],
                "stopped": [qsTr("The update stopped before it finished"), qsTr("Open Updates to try again.")],
                "failed": [qsTr("The update could not be installed"), qsTr("Open Updates to see why.")]
            };
            const notice = notices[kind];
            if (notice && !(finishing && settings))
                Notifications.postInternalAction(notice[0], notice[1], open);
            updateNotice.announce();
        }
    }

    // ADR-0044 A-1: displays connected together for the first time (settled, two or more, never seen, not while locked): one
    // notice whose click opens Settings > Displays (the displays extend without asking; the arrangement is one click away).
    DisplayArrival {
        onOffered: key => Notifications.postInternalAction(qsTr("New display arrangement"), qsTr("These displays are connected together for the first time. Open Displays Settings to arrange them and choose the main display."), () => SettingsApp.openSection("displays"))
    }

    // ADR-0035 D-2: Hyprland's config errors, as one notice per new set (its red bar stays: on 0.56.2 the source is empty,
    // decision 3-15).
    // The lines are the details (no terminal: decision 3-6); the notice goes once they are gone.
    ConfigErrors {
        property string noticeKey: ""
        onAppeared: (lines, more) => {
            if (noticeKey !== "")
                Notifications.clear(noticeKey);
            // Singular/plural pair (the catalogs carry no numerus forms).
            const rest = more === 0 ? "" : qsTr("and %n more", "", more);
            noticeKey = Notifications.postInternal(qsTr("Some settings could not be applied"), noticeBody(lines, rest));
        }
        onCleared: {
            if (noticeKey !== "")
                Notifications.clear(noticeKey);
            noticeKey = "";
        }
    }

    Connections {
        target: SettingsApp

        function onMissing(): void {
            Notifications.postInternal(qsTr("Grassfield Settings is not installed"), qsTr("Install the grassfield-desktop package to open Settings."));
        }
    }

    // A failed operation of the shell (Empty Trash, Night Light, a Bluetooth connection): one notice in the Feed, written by
    // Failures (docs/specs/notifications.md, Shell notices); a click opens the Settings pane that explains, when there is one.
    Connections {
        target: Failures

        function onReported(title: string, body: string, section: string, repair: string): void {
            // The lock's authentication, set up again by Omarchy's own command in its terminal (it asks for the password there).
            if (repair === "lock")
                Notifications.postInternalUrgent(title, body, () => Apps.openDetached(["omarchy-launch-floating-terminal-with-presentation", "omarchy-apply-lock"]));
            else if (section !== "")
                Notifications.postInternalAction(title, body, () => SettingsApp.openSection(section));
            else
                Notifications.postInternal(title, body);
        }
    }

    // Mise en place: the apps that brought no window (docs/specs/window-tools.md WT25).
    Connections {
        target: WindowSets

        function onLeftAside(name: string, apps: string): void {
            Notifications.postInternal(qsTr("“%1” is not complete").arg(name), qsTr("No window came from: %1.").arg(apps));
        }
    }

    Connections {
        target: GlanceApp

        function onMissing(): void {
            Notifications.postInternal(qsTr("Glance is not available"), qsTr("Install the grassfield-desktop package to preview files with Space."));
        }
    }

    Connections {
        target: Capabilities

        // No reply for helloAbsentMs, an unload (empty capabilities event), or a plugin that loads after the notice.
        function onAbsentChanged(): void {
            root.syncDegradedNotice();
        }
    }

    Wallpaper {
        // The session lock owns the screen: a video wallpaper pauses (ADR-0016 section 5).
        locked: SessionState.locked
    }
    HotCorners {}
    DesktopIcons {}
    DesktopWidgets {}
    MenuBar {
        searchActive: root.searchSurface ? root.searchSurface.open : false
        searchScreenName: root.searchSurface ? root.searchSurface.screenName : ""
        onSearchRequested: {
            if (root.searchSurface)
                root.searchSurface.toggle();
            else
                early.ask("search", "toggle", "");
        }
        captureActive: root.captureSurface ? root.captureSurface.open : false
        onCaptureRequested: screen => {
            if (root.captureSurface)
                root.captureSurface.openOn(screen);
        }
    }
    Dock {
        id: dock
        onAppsRequested: {
            if (root.appsSurface)
                root.appsSurface.toggle();
            else
                early.ask("apps", "toggle", "");
        }
    }
    Overlay {}
    Plateaus {
        coveredScreen: layoutEditor.open ? layoutEditor.screenName : ""
    }
    // What's New (cahier des charges section 6.11, docs/specs/updates.md U40): after an update, the signed notes of the version
    // now running, once; its window is built only then.
    WhatsNew {
        language: root.language
        locked: SessionState.locked
        securitySheet: SessionState.securityKeyboard || SessionState.authorizing
    }
    Banners {}
    Feed {}
    // The surfaces below that are only used on demand (the OSD, the app switcher's window, Search, Overview, Apps) are built on
    // their first use and destroyed, windows and content, SurfaceDemand.lingerMs (30 s, 10 min) after their last use (stability audit
    // 2026-11-30, 4.3; ADR-0056 amendment 2). Built right after "started" and kept for good, as they were since the first
    // amendment, they held 130 MB of a 600 MB shell on one output, and Apps 87 MB more from its first opening on. A surface used
    // again within that time opens as before; the first use after that waits for its build (measured in the amendment).
    // A request that arrives while a surface is not built (the key binding, a hot corner or a gesture's end by IPC or in process,
    // the menu bar's search button, the Dock's apps button) builds it and is remembered by `early` below and performed once the
    // surface exists: one pending request per surface, the last one winning, dropped after Tokens.deferredRequestMaxAgeMs.
    // The OSD window shows the last OSD event received while it was loading (Osd.replay); the app switcher's window is a view of
    // the controller, built when a switch starts.
    readonly property int devLingerMs: Number(Mode.devValue("SURFACE_LINGER_MS"))
    readonly property int surfaceLingerMs: root.devLingerMs > 0 ? root.devLingerMs : 30000
    // Search, Overview and Apps stay ten minutes (ADR-0056 amendment 4): closed they have no window, and building Apps again took one to two
    // seconds of click and wait on a computer in Low Power Mode, for a person who opens it every few minutes. Their memory comes back after.
    readonly property int keptSurfaceMs: root.devLingerMs > 0 ? root.devLingerMs : 600000
    SurfaceDemand {
        id: osdDemand
        inUse: Osd.shown
        lingerMs: root.surfaceLingerMs
    }
    LazyLoader {
        id: osdLoader
        activeAsync: osdDemand.wanted && !root.deferredHeld
        onItemChanged: {
            if (item)
                Osd.replay();
        }
        OsdWindow {}
    }
    // José by the Dock, while her key is held (ADR-0127 D-9). At once: the dictation tool writes in it.
    SurfaceDemand {
        id: riseDemand
        inUse: Jose.rises
        lingerMs: root.surfaceLingerMs
    }
    LazyLoader {
        active: riseDemand.wanted
        RiseWindow {}
    }
    // The visual alert's flash (Settings > Accessibility > Hearing, Q-27; docs/specs/osd.md): built while the setting is on, so an
    // alert never waits for it, and mapped only while a flash shows.
    LazyLoader {
        activeAsync: Settings.visualAlert && !root.deferredHeld
        EdgeFlashWindow {}
    }
    // The pointer's marks (Show Clicks and Find Pointer, ADR-0079 section 5; docs/specs/capture-suite.md § 3.4): built while they are asked
    // for, and mapped only while one shows.
    LazyLoader {
        activeAsync: (PointerMarks.clicksOn || PointerMarks.finding) && !root.deferredHeld
        PointerMarksWindow {}
    }
    // Log Out, Restart and Shut Down end under one fade to the ground (ADR-0040 ID-10; grassfield-session-end asks for it).
    // Built once the desktop is there (root.desktopShown), not before (ADR-0056, R1; A11-04): nothing asks for it at login, and its
    // IPC target "session" is there within a tick of the first frame, long before a person can end the session.
    LazyLoader {
        activeAsync: root.desktopShown
        ExitCover {}
    }
    // The menu bar and the Dock are on the screen (Usable, gate P5): what nobody asks for at login is built from then on, so that it
    // takes no time from them. A session that never says so (no Dock, no output yet) builds it all the same after a while.
    property bool desktopShown: Usable.announced
    Timer {
        interval: 10000 // logic, not a design value: far past a slow login
        running: !root.desktopShown
        onTriggered: root.desktopShown = true
    }
    // The person's commands that run by themselves (docs/specs/keep.md section 4). Not in Search, which is destroyed a while after its last use: they run without it.
    LazyLoader {
        activeAsync: root.desktopShown
        ByItself {}
    }
    SurfaceDemand {
        id: searchDemand
        inUse: root.searchSurface ? root.searchSurface.open : false
        lingerMs: root.keptSurfaceMs
    }
    LazyLoader {
        id: searchLoader
        activeAsync: searchDemand.wanted && (!root.deferredHeld || root.deferredReleased.search === true)
        onItemChanged: early.built("search", item)
        Search {
            ipcEnabled: false
            onStartScreenSaver: saver.start()
            onJose: (text, to, act, by, whole) => Jose.receive(text, to, act, by, whole)
            id: finder
            josesPlace: inSearch
            InSearch {
                id: inSearch
                place: finder
            }
            helpPages: guide.pages
            HelpPages {
                id: guide
            }
        }
    }
    readonly property var searchSurface: searchLoader.item
    // José's Keep…: the list that ran becomes a command, named in Search.
    Connections {
        target: Jose

        function onKeep(text: string): void {
            root.searchNow()?.keepLast(text);
        }
        // What she is asked to find is looked for in Search.
        function onFind(words: string): void {
            root.searchNow()?.show(words);
        }
    }
    // Search built now, for a request that must be answered at once (the Settings app's commands.json requests): null while a
    // dev session holds it (`deferred`).
    function searchNow(): var {
        if (root.deferredHeld && root.deferredReleased.search !== true)
            return null;
        searchDemand.want();
        searchLoader.active = true;
        return searchLoader.item;
    }
    // Idle (dim, lock, display off) and the lock before sleep run in the security process (ADR-0041 S2), and so do the polkit
    // agent and the secret sheets with their one queue (S3: security/host/SecurityHost.qml).
    // The screen saver (ADR-0032): the applications' inhibitors keep it off; nothing in it moves while the displays are off.
    Saver {
        id: saver
        busInhibited: root.idleInhibited
        displaysOff: LockClient.displaysOff
    }
    // While it shows, notification banners wait (UI audit 2026-12-09, 10.3): no sender or preview on an unattended screen.
    Binding {
        target: Notifications
        property: "bannersHeld"
        value: saver.shown
    }
    SurfaceDemand {
        id: overviewDemand
        inUse: root.overviewSurface ? root.overviewSurface.open : false
        lingerMs: root.keptSurfaceMs
    }
    LazyLoader {
        id: overviewLoader
        activeAsync: overviewDemand.wanted && (!root.deferredHeld || root.deferredReleased.overview === true)
        onItemChanged: early.built("overview", item)
        Overview {
            ipcEnabled: false
            // The session lock owns the screen and the keyboard: the overview closes and focuses nothing.
            locked: SessionState.locked
        }
    }
    readonly property var overviewSurface: overviewLoader.item
    SurfaceDemand {
        id: appsDemand
        inUse: root.appsSurface ? root.appsSurface.open : false
        lingerMs: root.keptSurfaceMs
    }
    LazyLoader {
        id: appsLoader
        activeAsync: appsDemand.wanted && (!root.deferredHeld || root.deferredReleased.apps === true)
        onItemChanged: early.built("apps", item)
        AppsController {
            ipcEnabled: false
        }
    }
    readonly property var appsSurface: appsLoader.item
    Switcher {
        id: switcher
        // The session lock owns the screen and the keyboard: the switcher ends and does not start.
        locked: SessionState.locked
        // Its window is built when a switch starts (below): until it exists no surface holds the keyboard, so a commit does
        // not wait for the compositor to report one unmapped.
        surfaceBuilt: switcherLoader.item !== null
    }
    SurfaceDemand {
        id: switcherDemand
        inUse: switcher.active
        lingerMs: root.surfaceLingerMs
    }
    LazyLoader {
        id: switcherLoader
        activeAsync: switcherDemand.wanted && !root.deferredHeld
        SwitcherWindow {
            controller: switcher
        }
    }
    // The capture toolbar (Shift-Super-5, ADR-0045 OC-1) and the countdown of its timer.
    // Built once the desktop is there (root.desktopShown), not before (ADR-0056, R1; A11-04): the toolbar is opened by a key press,
    // never at login. A press before that (the loader's item is null) does nothing, as a press before the shell has started does.
    readonly property bool fullAttention: (root.overviewSurface ? root.overviewSurface.open : false) || (root.appsSurface ? root.appsSurface.open : false) || (root.searchSurface ? root.searchSurface.open : false)
    Binding {
        target: SessionState
        property: "attention"
        // And whatever else holds the keyboard: the feed, where one replies, the tools of a capture, a menu.
        value: root.typedOver || Object.keys(FocusReturn.holders).length > 0
    }
    readonly property bool typedOver: root.fullAttention || switcher.open || layoutEditor.open || partPicker.open
    LazyLoader {
        id: captureLoader
        activeAsync: root.desktopShown
        Capture {
            id: captureSurface
            // The session lock owns the screen and the keyboard: the toolbar closes and does not open.
            locked: SessionState.locked
            // The floating thumbnail steps aside for the other full-attention surfaces.
            attention: root.typedOver
        }
    }
    readonly property var captureSurface: captureLoader.item

    // The Layout Editor (docs/specs/tiling.md TL37): its host is this small, its surfaces are built only while it is open.
    LayoutEditorHost {
        id: layoutEditor
        locked: SessionState.locked
    }
    // The Layout Strip of a drag (TL40): asked for by the plugin, drawn on the display the window is dragged on.
    LayoutStripHost {}
    // The tab of the joined windows in use (TL44).
    GroupTabHost {
        covered: root.fullAttention
    }
    // The live miniatures of windows, and the frame that chooses a part of one (docs/specs/window-tools.md § 2).
    MiniatureHost {}
    PartPickerHost {
        id: partPicker
    }
    // The active layout's keys (TL38: bindings.lua), and the Settings app's Edit Layouts… button. The layout chosen by a key shows on
    // the OSD's card.
    IpcHandler {
        target: "layouts"
        // A key binding calls it: it answers the key in-process (platform/shortcuts, CIO-01).
        Component.onCompleted: Shortcuts.attach(this)

        function arrange(): void {
            if (!SessionState.refuses("layouts arrange"))
                Layouts.arrangeActive(Compositor.focusedToplevel);
        }

        function next(): void {
            if (!SessionState.refuses("layouts next"))
                Layouts.cycle(Compositor.activeScreenName, false);
        }

        function previous(): void {
            if (!SessionState.refuses("layouts previous"))
                Layouts.cycle(Compositor.activeScreenName, true);
        }

        // "ok", or why not: "locked", or "unavailable" (no compositor extension that takes the person's layouts).
        function edit(): string {
            if (SessionState.refuses("layouts edit"))
                return "locked";
            if (!Layouts.canEdit)
                return "unavailable";
            Layouts.edit("", "");
            return "ok";
        }
    }
    Connections {
        target: Layouts

        function onAnnounced(screenName: string, name: string): void {
            Osd.showLayout(screenName, name);
        }
    }

    // Development only (GRASSFIELD_DEFER_HOLD=1 in a dev session, ADR-0019 table): the deferred surfaces are not built until
    // `qs ipc call deferred release`, so tests/shell/deferred_early.sh can send requests while they do not exist.
    property bool deferredHeld: Mode.devValue("DEFER_HOLD") === "1"
    property var deferredReleased: ({})
    IpcHandler {
        target: "deferred"

        function release(): string {
            if (!VisualFixtures.dev)
                return "refused";
            root.deferredHeld = false;
            return "ok";
        }

        // Builds one of the three surfaces (search, apps, overview) while the others stay held.
        function releaseSurface(surface: string): string {
            if (!VisualFixtures.dev)
                return "refused";
            root.deferredReleased = Object.assign({}, root.deferredReleased, {[surface]: true});
            return "ok";
        }

        function status(): string {
            if (!VisualFixtures.dev)
                return "refused";
            return JSON.stringify({held: root.deferredHeld, live: early.live, pending: early.pending, wanted: {search: searchDemand.wanted, apps: appsDemand.wanted, overview: overviewDemand.wanted, osd: osdDemand.wanted, switcher: switcherDemand.wanted}});
        }
    }
    // What a deferred surface was asked before it existed (ADR-0056 amendment). `pending` holds one entry per surface:
    // {open, text, clip, at}: whether the surface is wanted open once built (a toggle flips it, open and close set it, so
    // open-then-close ends closed), the text of a Search open, whether it is the Clipboard view, and when the last request came.
    QtObject {
        id: early

        property var pending: ({})
        // One counter numbers every request for these surfaces, early or direct, and a monotonic clock measures the age of a pending
        // one: the wall clock can step at login (time sync) and must never reorder or drop a request.
        property int seq: 0
        // The number of the newest request that opened a surface so far (performed on arrival, or made directly to a built one).
        property int newestOpen: 0
        // True while a replay calls the surface, so that its own opening is not counted as a new direct request.
        property bool replaying: false
        readonly property ElapsedTimer clock: ElapsedTimer {}
        // Whether the surface exists and its own IPC handler is the one answering (the forwarding handler below is off).
        property var live: ({search: false, apps: false, overview: false})

        function ask(surface: string, what: string, text: string): void {
            const p = pending[surface] ?? {open: false, text: "", clip: false, at: 0};
            if (what === "toggle") {
                p.open = !p.open;
                p.clip = false;
                p.text = "";
            } else if (what === "open") {
                p.open = true;
                p.clip = false;
                p.text = text;
            } else if (what === "close") {
                p.open = false;
            } else if (what === "clipboard") {
                if (p.open && p.clip) {
                    p.open = false;
                } else {
                    p.open = true;
                    p.clip = true;
                    p.text = "";
                }
            }
            p.at = clock.elapsedMs();
            p.seq = ++seq;
            pending[surface] = p;
            console.info("grassfield-shell: early request", surface, what, "(the surface is being built)");
            // Build it (stability audit 4.3: built on first use, destroyed 10 min after its last use).
            const demand = surface === "search" ? searchDemand : (surface === "apps" ? appsDemand : overviewDemand);
            demand.want();
        }

        // The surface each loader holds now (null once it has unloaded it).
        property var items: ({search: null, apps: null, overview: null})

        // A loader's item changed: a surface was built (attach) or destroyed after its linger (its own IPC handler is switched
        // off first, then the forwarding handler below answers for the target again, building it on the next request).
        function built(surface: string, item: var): void {
            const was = items[surface];
            if (was && was !== item)
                was.ipcEnabled = false;
            items = Object.assign({}, items, {[surface]: item ?? null});
            if (item) {
                attach(surface, item);
            } else if (live[surface]) {
                console.info("grassfield-shell: surface unloaded", surface);
                live = Object.assign({}, live, {[surface]: false});
            }
        }

        // The loader built `item`: the surface's own IPC handler takes over from the forwarding one (never two for one target), and
        // what was asked meanwhile is performed on the next turn of the event loop, once `root.<surface>Surface` is bound and
        // ExclusiveSurfaces watches it (a request performed inside the loader's own item-changed signal skipped the exclusion:
        // review of ddaf5c2e, MED-2). The surface's own checks apply (a locked session refuses, as for any request).
        function attach(surface: string, item: var): void {
            console.info("grassfield-shell: surface built", surface);
            live = Object.assign({}, live, {[surface]: true});
            item.ipcEnabled = true;
            // A new closure for each surface: Qt.callLater runs a repeated call of ONE function once per turn, with the last
            // arguments, so three loaders attaching in the same turn would replay only the last surface (review of 8887f8f0).
            Qt.callLater(() => early.replay(surface, item));
        }

        // A built surface opened by a direct request (key binding, button, IPC call made after it was built): the newest request so
        // far, whatever the pending ones say. Called by the Connections below.
        function opened(): void {
            if (!replaying)
                newestOpen = ++seq;
        }

        // A pending request older than the newest one that opened a surface does not open over it, whatever the order the loaders
        // finish in (the last request wins, early or direct).
        function replay(surface: string, item: var): void {
            const p = pending[surface];
            delete pending[surface];
            if (!p || !p.open || clock.elapsedMs() - p.at > Tokens.deferredRequestMaxAgeMs || p.seq < newestOpen)
                return;
            newestOpen = p.seq;
            replaying = true;
            const waited = clock.elapsedMs() - p.at;
            try {
                if (surface === "search") {
                    if (p.clip)
                        item.toggleClipboard();
                    else
                        item.show(p.text);
                } else {
                    item.show();
                }
                // The surface times its opening from the request, which had to wait for it to be built (the line "open->visible").
                if (item.openStartMs !== undefined)
                    item.openStartMs -= waited;
            } finally {
                replaying = false;
            }
        }
    }
    // A direct opening of a built surface counts as a request (see `early.opened`), for every surface ExclusiveSurfaces manages: the
    // app switcher and the capture toolbar too, so an older pending request never closes what was opened after it.
    Connections {
        target: switcher

        function onOpenChanged(): void {
            if (switcher.open)
                early.opened();
        }
    }
    Connections {
        target: root.captureSurface

        function onOpenChanged(): void {
            if (root.captureSurface.open)
                early.opened();
        }
    }
    Connections {
        target: layoutEditor

        function onOpenChanged(): void {
            if (layoutEditor.open)
                early.opened();
        }
    }
    Connections {
        target: partPicker

        function onOpenChanged(): void {
            if (partPicker.open)
                early.opened();
        }
    }
    Connections {
        target: root.searchSurface

        function onOpenChanged(): void {
            if (root.searchSurface.open)
                early.opened();
        }
    }
    Connections {
        target: root.appsSurface

        function onOpenChanged(): void {
            if (root.appsSurface.open)
                early.opened();
        }
    }
    Connections {
        target: root.overviewSurface

        function onOpenChanged(): void {
            if (root.overviewSurface.open)
                early.opened();
        }
    }
    // The phone as a camera (docs/specs/phone-camera.md), asked by Settings › Connect.
    IpcHandler {
        target: "phonecamera"

        function open(use: string): string {
            if (SessionState.refuses("phonecamera open"))
                return "refused";
            PhoneCamera.open(use === "documents" ? "documents" : "camera");
            return "ok";
        }
    }

    PhoneCameraNotices {}

    // A keyboard launch key (packaging/bin/grassfield-launch-key): an app that is open comes forward, any other is started, as from
    // Apps, Search and the Dock (Apps.open, audit of 2026-12-24, T7). `id`: an installed desktop entry's; "unknown" for anything else, and the
    // key's own program then starts it.
    IpcHandler {
        target: "launcher"

        function open(id: string): string {
            const name = id.replace(/\.desktop$/, "");
            const entry = Apps.lookup(name);
            return entry && entry.id === name ? Apps.open(entry, "") : "unknown";
        }
    }

    // The IPC targets of the three surfaces answer from the start: until a surface is built, these take its place (same names and
    // gates as the surface's own handler, which takes over the moment its item exists).
    IpcHandler {
        target: "search"
        // A key binding calls it: it answers the key in-process (platform/shortcuts, CIO-01).
        Component.onCompleted: Shortcuts.attach(this)
        enabled: !early.live.search

        function toggle(): void {
            early.ask("search", "toggle", "");
        }

        function clipboard(): void {
            early.ask("search", "clipboard", "");
        }

        function open(text: string): void {
            if (VisualFixtures.dev)
                early.ask("search", "open", text);
        }

        function close(): void {
            if (VisualFixtures.dev)
                early.ask("search", "close", "");
        }

        // A command the person gave keys to: Search is built at once and runs it.
        function run(id: string): void {
            root.searchNow()?.ipc.run(id);
        }

        // The test hooks of the surface itself, before it exists: gated as its own, answering "not ready" (a void one is ignored).
        function query(text: string): void {
            if (VisualFixtures.dev)
                console.info("grassfield-shell: search query ignored, the surface is still being built");
        }

        function filter(id: string): void {
            if (VisualFixtures.active)
                console.info("grassfield-shell: search filter ignored, the surface is still being built");
        }

        function detail(json: string): void {
            if (VisualFixtures.active)
                console.info("grassfield-shell: search detail ignored, the surface is still being built");
        }

        // The Settings app's requests for commands.json while Search is not built: it is built at once (the store is part of it)
        // and answers; "not-ready" only while a dev session holds it.
        function addItem(json: string): string {
            const search = root.searchNow();
            return search ? search.ipc.addItem(json) : "{\"ok\":false,\"reason\":\"not-ready\"}";
        }

        function updateItem(json: string): string {
            const search = root.searchNow();
            return search ? search.ipc.updateItem(json) : "{\"ok\":false,\"reason\":\"not-ready\"}";
        }

        function removeItem(id: string): string {
            const search = root.searchNow();
            return search ? search.ipc.removeItem(id) : "{\"ok\":false,\"reason\":\"not-ready\"}";
        }

        function importFile(path: string): string {
            const search = root.searchNow();
            return search ? search.ipc.importFile(path) : "{\"ok\":false,\"reason\":\"not-ready\"}";
        }

        function importResult(): string {
            const search = root.searchNow();
            return search ? search.ipc.importResult() : "{\"ok\":false,\"reason\":\"not-ready\"}";
        }

        // Settings > Search asks these whenever its page is shown, most often with Search not built (it goes 10 min after its last use).
        function localModels(): string {
            const search = root.searchNow();
            return search ? search.ipc.localModels() : "not ready";
        }

        function askServices(): string {
            const search = root.searchNow();
            return search ? search.ipc.askServices() : "not ready";
        }

        function status(): string {
            if (!VisualFixtures.dev)
                return "refused";
            return "not ready";
        }
    }
    IpcHandler {
        target: "apps"
        // A key binding calls it: it answers the key in-process (platform/shortcuts, CIO-01).
        Component.onCompleted: Shortcuts.attach(this)
        enabled: !early.live.apps

        function toggle(): void {
            early.ask("apps", "toggle", "");
        }

        function open(): void {
            early.ask("apps", "open", "");
        }

        function close(): void {
            early.ask("apps", "close", "");
        }

        // The test hooks of the surface itself, before it exists: gated as its own, answering "not ready".
        function status(): string {
            if (!VisualFixtures.dev)
                return "refused";
            return "not ready";
        }

        function edit(): string {
            if (!VisualFixtures.dev)
                return "refused";
            return "not ready";
        }

        function removable(json: string): string {
            if (!VisualFixtures.dev)
                return "refused";
            return "not ready";
        }

        function ask(id: string): string {
            if (!VisualFixtures.dev)
                return "refused";
            return "not ready";
        }
    }
    // The keyboard's media keys act on the player the bar shows.
    IpcHandler {
        target: "media"
        // A key binding calls it: it answers the key in-process (platform/shortcuts, CIO-01).
        Component.onCompleted: Shortcuts.attach(this)

        function toggle(): void {
            Media.togglePlaying();
        }

        function next(): void {
            Media.next();
        }

        function previous(): void {
            Media.previous();
        }
    }
    // The computer's power button: the question (a second press takes it away), and Sleep under the lock, where no dialog
    // opens (GF-116): nothing is lost and the session stays locked.
    IpcHandler {
        target: "power"
        // A key binding calls it: it answers the key in-process (platform/shortcuts, CIO-01).
        Component.onCompleted: Shortcuts.attach(this)

        function button(): void {
            if (SessionState.locked)
                Power.sleepNow();
            else if (Popups.kind === "power")
                Popups.close();
            else
                Popups.openCentered("power", {});
        }
    }
    IpcHandler {
        target: "overview"
        // A key binding calls it: it answers the key in-process (platform/shortcuts, CIO-01).
        Component.onCompleted: Shortcuts.attach(this)
        enabled: !early.live.overview

        function toggle(): void {
            early.ask("overview", "toggle", "");
        }

        function open(): void {
            early.ask("overview", "open", "");
        }

        function close(): void {
            early.ask("overview", "close", "");
        }

        // The test hooks of the surface itself, before it exists: gated as its own, answering "not ready".
        function holdNextRelease(ms: int): string {
            if (!VisualFixtures.dev)
                return "refused";
            return "not ready";
        }

        function dropProbe(address: string, spaceId: int): string {
            if (!VisualFixtures.dev)
                return "refused";
            return "not ready";
        }

        function status(): string {
            if (!VisualFixtures.dev)
                return "refused";
            return "not ready";
        }
    }

    // Opening Overview, Apps, Search, the app switcher, the capture toolbar, the Layout Editor, the part picker or Draw on Screen closes
    // the others: the keyboard follows the visible top surface. What captures the screen leaves the drawing: it is captured with it.
    ExclusiveSurfaces {
        surfaces: [
            {target: root.overviewSurface, close: () => root.overviewSurface.requestCloseForOther()},
            {target: root.appsSurface, close: () => root.appsSurface.hide()},
            {target: root.searchSurface, close: () => root.searchSurface.hide()},
            {target: switcher, close: () => switcher.cancel()},
            {target: root.captureSurface, over: true, close: () => root.captureSurface.hide()},
            {target: layoutEditor, close: () => layoutEditor.hide()},
            {target: partPicker, close: () => partPicker.hide()},
            {target: root.captureSurface ? root.captureSurface.frozen : null, over: true, close: () => root.captureSurface.frozen.answer("")},
            {target: root.captureSurface ? root.captureSurface.drawing : null, under: true, close: () => root.captureSurface.drawing.close()}
        ]
    }

    // Referencing Capabilities instantiates it, which sends the plugin hello; referencing LockClient
    // starts reading the lock state the security process publishes (the lock itself lives there, ADR-0041 S2); referencing RecentItems makes it listen to
    // every launch from the start (it would otherwise exist only once the Grassfield menu opened); referencing NotResponding
    // registers its IPC target "anr" for the hyprland-dialog stand-in (ADR-0035 D-3), SharePicker its target "picker" for the
    // screen-sharing picker's stand-in (D-6); referencing TilingHover makes it listen
    // to the plugin's tile-hover events (the tiling popover, docs/specs/tiling.md TL22); referencing TilingSuggest makes it
    // listen to the suggestions that follow a layout or an arrangement (TL28); referencing SoftwareUpdate starts its automatic
    // checks and registers its IPC target "update" (ADR-0033 d.7); referencing ActivityLink registers its IPC target "activity"
    // and writes Activity Monitor's projection while the app's window is open (ADR-0038 AM60, AM61); referencing KeyWindow
    // writes the key window's file for the apps from the start (ADR-0039 step 17); referencing Countdowns reads the timers and reminders that wait, and rings what was due; referencing Emoji registers its IPC target
    // "emoji" for Ctrl+Super+Space and reads Recently Used (ADR-0045 OC-3; Omarchy's list waits for the first opening);
    // referencing AgentLink registers its IPC target "agent" for grassfield-mcp (ADR-0094 D-6);
    // referencing Sounds makes it listen to the compositor's bell and the power adapter from the start, and Audio starts its
    // output routing (ADR-0047).
    Component.onCompleted: console.info("grassfield-shell: started, version", SystemInfo.grassfieldVersion, "plugin protocol", Capabilities.protocol, "lock", LockClient.state || "no state yet", "recent items", RecentItems.max, "clipboard history", Clipboard.state, "not responding", NotResponding.marks.length, "share picker", SharePicker.current === null ? "idle" : "open", "tiling popover", TilingHover.address === "" ? "closed" : "open", "tiling suggestions", TilingSuggest.shown ? "shown" : "none", "software update", SoftwareUpdate.count, "agents", AgentLink.enabled ? "on" : "off", "activity link", ActivityLink.folder !== "" ? "ready" : "no runtime folder", "key window", KeyWindow.path !== "" ? "written" : "no runtime folder", "terminal theme", TerminalTheme.state, "graphics card", Drawing.state, "countdowns", Countdowns.path !== "" ? "ready" : "no state folder", "emoji", Emoji.state, "sounds", Sounds.devSession ? "dev: silent" : "on", "audio routing", Audio.routingFile, "health", ShellHealth.recordPath !== "" ? "recorded" : "no runtime folder")
}
