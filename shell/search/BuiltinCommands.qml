pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.lib
import qs.platform
import qs.platform.shortcuts
import qs.services
import qs.notifications
import "BuiltinCommands.js" as Builtin
import "../platform/Minimized.js" as Minimized

// The built-in commands of Search beyond its five system ones (ADR-0067; docs/specs/command-palette.md slices S1, S3, S6):
// Toggle Appearance, Trash, Show Desktop, volume and media; window commands for the window that was active when Search opened;
// the Wi-Fi, Bluetooth, Airplane Mode, Calm, Night Light and Stay Awake toggles. This file owns the qsTr calls and the services;
// BuiltinCommands.js decides (titles that follow the state, availability, the guard under the lock). Every command calls the
// function Control Center, the menu bar, the Window menu or the keys already call: no new privilege, no compositor request of
// its own. `entries` is a provider for Commands.build; it is rebuilt when a state it reads changes.
Scope {
    id: root

    // The screen Search is on (the confirmation of Empty Trash opens there, as the Log Out one does).
    property string screenName: ""

    // Start Screen Saver was chosen (Search forwards it to shell.qml, which owns the Saver).
    signal startSaver

    function untilText(until: double): string {
        if (until <= 0)
            return "";
        const d = new Date(until);
        const same = d.toDateString() === new Date().toDateString();
        return same ? Qt.locale().toString(d, Qt.locale().timeFormat(Locale.ShortFormat)) : Qt.locale().toString(d, Qt.locale().dateTimeFormat(Locale.ShortFormat));
    }

    // ---- The remembered window (S3) -------------------------------------------------------------------------------------
    // The window that was active when Search opened (FocusReturn); nothing once it closed. Commands act on it only.
    readonly property string windowAddress: FocusReturn.previous ? Minimized.normalizeAddress(FocusReturn.previous.address) : ""
    readonly property var windowTop: windowAddress !== "" ? Compositor.toplevelByAddress(windowAddress) : null

    function withWindow(fn: var): void {
        // Looked up again at run time: a window closed since the list was built is dropped (never another one).
        const address = windowAddress;
        const top = address !== "" ? Compositor.toplevelByAddress(address) : null;
        if (top)
            fn(top);
    }

    readonly property var entries: {
        const t = {
            subtitleSystem: qsTr("System command"),
            subtitleWindow: qsTr("Window"),
            appearance: qsTr("Toggle Appearance"), appearanceWords: [qsTr("appearance"), qsTr("dark mode"), qsTr("light mode"), qsTr("theme")],
            appearanceDark: qsTr("Dark"), appearanceLight: qsTr("Light"),
            trashEmpty: qsTr("Empty Trash"), trashEmptyWords: [qsTr("empty the trash"), qsTr("delete everything")],
            saver: qsTr("Start Screen Saver"), saverWords: [qsTr("screensaver")],
            trashOpen: qsTr("Open Trash"), trashOpenWords: [qsTr("trash"), qsTr("bin")],
            showDesktop: qsTr("Show Desktop"), showDesktopWords: [qsTr("desktop"), qsTr("hide all windows")],
            shortcuts: qsTr("Shortcut Sheet"), shortcutsWords: [qsTr("keyboard shortcuts"), qsTr("keys")],
            volumeUp: qsTr("Volume Up"), volumeUpWords: [qsTr("louder"), qsTr("sound")],
            volumeDown: qsTr("Volume Down"), volumeDownWords: [qsTr("quieter"), qsTr("sound")],
            mute: qsTr("Mute"), unmute: qsTr("Unmute"), muteWords: [qsTr("silence"), qsTr("sound")],
            stateMuted: qsTr("Muted"), stateNotMuted: qsTr("Sound on"),
            play: qsTr("Play"), pause: qsTr("Pause"), playWords: [qsTr("music"), qsTr("media")],
            statePlaying: qsTr("Playing"), statePaused: qsTr("Paused"),
            nextTrack: qsTr("Next Track"), nextTrackWords: [qsTr("skip"), qsTr("next song")],
            previousTrack: qsTr("Previous Track"), previousTrackWords: [qsTr("previous song"), qsTr("back")],
            subtitleCapture: qsTr("Capture"),
            pickColor: qsTr("Pick Color"), pickColorWords: [qsTr("color picker"), qsTr("eyedropper"), qsTr("hexadecimal")],
            ruler: qsTr("Ruler"), rulerWords: [qsTr("measure"), qsTr("distance"), qsTr("pixels")],
            draw: qsTr("Draw on Screen"), drawWords: [qsTr("annotate"), qsTr("pen"), qsTr("presentation")],
            findPointer: qsTr("Find Pointer"), findPointerWords: [qsTr("cursor"), qsTr("mouse")],
            clicksTurnOn: qsTr("Turn Show Clicks On"), clicksTurnOff: qsTr("Turn Show Clicks Off"), clicksWords: [qsTr("pointer"), qsTr("presentation")],
            tileWord: qsTr("window"),
            tileFmt: qsTr("Move Window: %1"),
            arrangeFmt: qsTr("Arrange Windows: %1"),
            places: {
                "left": qsTr("Left"), "right": qsTr("Right"), "top": qsTr("Top"), "bottom": qsTr("Bottom"),
                "top-left": qsTr("Top Left"), "top-right": qsTr("Top Right"), "bottom-left": qsTr("Bottom Left"), "bottom-right": qsTr("Bottom Right"),
                "fill": qsTr("Fill"), "center": qsTr("Center"), "previous": qsTr("Return to Previous Size")
            },
            layouts: {
                "left-right": qsTr("Left & Right"), "right-left": qsTr("Right & Left"), "top-bottom": qsTr("Top & Bottom"), "bottom-top": qsTr("Bottom & Top"),
                "quarters": qsTr("Quarters"), "left-quarters": qsTr("Left & Quarters"), "right-quarters": qsTr("Right & Quarters"),
                "top-quarters": qsTr("Top & Quarters"), "bottom-quarters": qsTr("Bottom & Quarters")
            },
            activeLayout: qsTr("Active Layout"),
            nextLayout: qsTr("Next Layout"), editLayouts: qsTr("Edit Layouts…"), layoutWords: [qsTr("layouts"), qsTr("zones"), qsTr("tiling")],
            nextDisplay: qsTr("Move Window to Next Display"), previousDisplay: qsTr("Move Window to Previous Display"),
            displayWords: [qsTr("monitor"), qsTr("screen")],
            minimize: qsTr("Minimize Window"), minimizeWords: [qsTr("minimize"), qsTr("hide")],
            keepOn: qsTr("Keep Window on Top"), keepOff: qsTr("Stop Keeping Window on Top"), keepWords: [qsTr("keep on top"), qsTr("above the others")],
            miniature: qsTr("Open Live Miniature"), closeMiniatures: qsTr("Close Live Miniatures"), miniatureWords: [qsTr("miniature"), qsTr("floating picture")],
            setFmt: qsTr("Mise en Place: %1"), saveSet: qsTr("Save Mise en Place…"), manageSets: qsTr("Mise en Place…"), setWords: [qsTr("set of apps"), qsTr("workspace")],
            enterFullscreen: qsTr("Enter Full Screen"), exitFullscreen: qsTr("Exit Full Screen"), fullscreenWords: [qsTr("full screen"), qsTr("fullscreen")],
            stateOn: qsTr("On"), stateOff: qsTr("Off"), stateOnUntil: qsTr("On until %1"),
            wifiTurnOn: qsTr("Turn Wi-Fi On"), wifiTurnOff: qsTr("Turn Wi-Fi Off"), wifiWords: [qsTr("wifi"), qsTr("wireless"), qsTr("network")],
            bluetoothTurnOn: qsTr("Turn Bluetooth On"), bluetoothTurnOff: qsTr("Turn Bluetooth Off"), bluetoothWords: [qsTr("bluetooth")],
            airplaneTurnOn: qsTr("Turn Airplane Mode On"), airplaneTurnOff: qsTr("Turn Airplane Mode Off"), airplaneWords: [qsTr("flight mode"), qsTr("radios")],
            // The lexicon's name (R-4.8.5; Q-42: Calm, the one mode); "quiet" and "do not disturb" stay keywords, so a habit
            // still finds the toggle.
            calmTurnOn: qsTr("Turn Calm On"), calmTurnOff: qsTr("Turn Calm Off"),
            calmHour: qsTr("Calm for 1 Hour"), calmTomorrow: qsTr("Calm Until Tomorrow"),
            calmName: qsTr("calm"), calmWords: [qsTr("quiet"), qsTr("do not disturb"), qsTr("focus"), qsTr("silence"), qsTr("notifications")],
            nightLightTurnOn: qsTr("Turn Night Light On"), nightLightTurnOff: qsTr("Turn Night Light Off"), nightLightWords: [qsTr("warm colors"), qsTr("blue light")],
            awakeTurnOn: qsTr("Turn Stay Awake On"), awakeTurnOff: qsTr("Turn Stay Awake Off"),
            awakeHalfHour: qsTr("Stay Awake for 30 Minutes"), awakeHour: qsTr("Stay Awake for 1 Hour"), awakeTwoHours: qsTr("Stay Awake for 2 Hours"),
            awakeName: qsTr("stay awake"), awakeWords: [qsTr("keep the display on"), qsTr("prevent sleep")]
        };
        const refuses = () => SessionState.refuses("search");
        const top = root.windowTop;
        const hyprTop = top ? Compositor.hyprlandToplevel(top) : null;
        const inFull = top ? top.fullscreen === true : false;
        const stateSystem = {
            dark: Settings.dark,
            trashEmpty: Trash.empty,
            audioReady: Audio.deviceReady,
            muted: Audio.muted,
            mediaAvailable: Media.available,
            playing: Media.playing
        };
        const actSystem = {
            appearance: dark => Settings.setAppearance(dark ? "dark" : "light"),
            // The Dock menu's question; Power.run("emptytrash") deletes only after it is confirmed.
            emptyTrash: () => Popups.confirm(qsTr("Are you sure you want to permanently erase the items in the Trash?"), qsTr("You can’t undo this action."), qsTr("Empty Trash"), "emptytrash", {}, true, root.screenName),
            openTrash: () => Trash.open(),
            startSaver: () => root.startSaver(),
            // The keys' own request, answered in process (platform/shortcuts): the volume keys, with their on-screen feedback, and Show Desktop.
            showDesktop: () => Shortcuts.deliver({target: "windows", fn: "showDesktop", args: []}),
            shortcuts: () => Popups.openCentered("shortcuts", {}, root.screenName),
            volume: direction => Shortcuts.deliver({target: "volume", fn: direction, args: []}),
            media: verb => verb === "toggle" ? Media.togglePlaying() : verb === "next" ? Media.next() : Media.previous()
        };
        const stateCapture = {
            idle: CaptureState.phase === "idle",
            canShowClicks: PointerMarks.canShowClicks,
            showClicks: Settings.showClicks
        };
        const actCapture = {
            tool: name => CaptureState.toolWanted(name),
            findPointer: () => PointerMarks.find(),
            showClicks: on => Settings.setShowClicks(on)
        };
        const ctx = {
            hasTarget: top !== null && hyprTop !== null,
            canTile: Compositor.canTile && !inFull,
            canArrange: Compositor.canArrange && !inFull,
            ownLayouts: Layouts.own,
            canMoveOutput: Compositor.canTileHover && top !== null && Compositor.otherOutputs(top).length > 0,
            canMinimize: top !== null && !inFull && !Compositor.inSplit(top),
            canKeep: Compositor.canKeepOnTop && !inFull,
            kept: top !== null && Compositor.isKept(top),
            hasMiniature: top !== null && Miniatures.entryOf(top) !== null,
            fullscreen: inFull
        };
        const actWindow = {
            tile: place => root.withWindow(w => Compositor.tile(w, place)),
            arrange: layout => root.withWindow(w => Compositor.arrange(w, layout)),
            arrangeActive: () => root.withWindow(w => Layouts.arrangeActive(w)),
            nextOutput: direction => root.withWindow(w => Compositor.moveToNextOutput(w, direction)),
            minimize: () => root.withWindow(w => Compositor.minimize(w)),
            keep: on => root.withWindow(w => Compositor.keepOnTop(w, on)),
            miniature: () => root.withWindow(w => Miniatures.show(w, null)),
            fullscreen: () => root.withWindow(w => Compositor.toggleFullscreen(w))
        };
        const stateToggles = {
            wifi: {available: Connectivity.available && Connectivity.wifiDevice !== null, on: Connectivity.wifiEnabled && Connectivity.wifiDevice !== null},
            bluetooth: {available: BluetoothState.available, on: BluetoothState.enabled},
            airplane: {available: Connectivity.airplaneAvailable, on: Connectivity.airplane},
            calm: {available: true, on: Notifications.calm, until: Notifications.calmUntil, untilText: root.untilText(Notifications.calmUntil)},
            nightLight: {available: NightShift.available, on: NightShift.on},
            awake: {on: StayAwake.on, until: StayAwake.until, untilText: StayAwake.untilText}
        };
        const actToggles = {
            wifi: on => Connectivity.toggleWifi(on),
            bluetooth: on => BluetoothState.setEnabled(on),
            airplane: on => Connectivity.setAirplane(on),
            // Notifications keeps the deadline (saved, so a restart keeps it) and ends Calm on time.
            calm: on => Notifications.setCalm(on),
            calmFor: kind => Notifications.setCalmFor(kind),
            nightLight: on => NightShift.setOn(on),
            awake: on => StayAwake.setOn(on),
            awakeFor: choice => StayAwake.start(choice)
        };
        return Builtin.systemCommands(t, stateSystem, actSystem, refuses)
            .concat(Builtin.captureCommands(t, stateCapture, actCapture, refuses))
            .concat(Builtin.windowCommands(t, ctx, actWindow, refuses))
            .concat(Builtin.layoutCommands(t, {canArrange: Compositor.canArrange, canEditLayouts: Layouts.canEdit, miniatures: Miniatures.open.length, sets: WindowSets.sets, canSaveSet: WindowSets.canAdd}, {
                nextLayout: () => Layouts.cycle(root.screenName !== "" ? root.screenName : Compositor.activeScreenName, false),
                editLayouts: () => Layouts.edit(root.screenName, ""),
                closeMiniatures: () => Miniatures.closeAll(),
                openSet: id => WindowSets.open(id),
                saveSet: () => Popups.openCentered("windowsetsave", {}, root.screenName),
                manageSets: () => Popups.openCentered("windowsets", {}, root.screenName)
            }, refuses))
            .concat(Builtin.toggleCommands(t, stateToggles, actToggles, refuses));
    }
}
