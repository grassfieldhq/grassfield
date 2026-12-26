pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.lib
import qs.platform
import qs.platform.shortcuts
import qs.services
import qs.notifications
import "BuiltinCommands.js" as Builtin
import "Steps.js" as StepsJs
import "../platform/Minimized.js" as Minimized

// The built-in commands of Search beyond its five system ones (ADR-0067; docs/specs/command-palette.md slices S1, S3, S6):
// Toggle Appearance, Trash, Show Desktop, volume and media; window commands for the window that was active when Search opened;
// the Wi-Fi, Bluetooth, Airplane Mode, Calm and Night Light toggles. This file owns the qsTr calls and the services;
// BuiltinCommands.js decides (titles that follow the state, availability, the guard under the lock). Every command calls the
// function Control Center, the menu bar, the Window menu or the keys already call: no new privilege, no compositor request of
// its own. `entries` is a provider for Commands.build; it is rebuilt when a state it reads changes.
Scope {
    id: root

    // The screen Search is on (the confirmation of Empty Trash opens there, as the Log Out one does).
    property string screenName: ""

    // Start Screen Saver was chosen (Search forwards it to shell.qml, which owns the Saver).
    signal startSaver
    // The person keeps the last list as a command (Kept.qml).
    signal keep

    function untilText(until: double): string {
        if (until <= 0)
            return "";
        const d = new Date(until);
        const same = d.toDateString() === new Date().toDateString();
        return same ? Qt.locale().toString(d, Qt.locale().timeFormat(Locale.ShortFormat)) : Qt.locale().toString(d, Qt.locale().dateTimeFormat(Locale.ShortFormat));
    }

    // The states that rows set (ADR-0094 D-10).
    function set(action: string, value: var): void {
        Steps.run([
            {
                action: action,
                value: value
            }
        ]);
    }

    // The same for the window `address`, or for the window of an app (`app`: a desktop entry's id).
    function setWindow(action: string, value: string, target: var): void {
        Steps.run([Object.assign({
                action: action,
                value: value
            }, target)]);
    }

    // The entry a query asks for by a value or a window of its own ("volume 40", "files left"), null for none.
    function typed(query: string): var {
        return root.typedVolume(query) ?? root.typedWindow(query);
    }

    // What a step does, in the words of its row.
    function describe(step: var): string {
        const app = step.action === "open" ? step.value : step.app;
        const name = step.action === "settings" ? root.pages.find(p => p.id === step.value)?.title ?? step.value : app !== undefined ? Apps.displayName(Apps.lookup(app)) || app : "";
        return Builtin.stepTitle(root.words, step, name);
    }

    // The Settings pages Search lists: [{id, title}].
    property var pages: []

    // Search's own records of the apps (names in the shell's language).
    property var apps: []

    readonly property var places: ({
            "left": qsTr("Left"), "right": qsTr("Right"), "top": qsTr("Top"), "bottom": qsTr("Bottom"),
            "top-left": qsTr("Top Left"), "top-right": qsTr("Top Right"), "bottom-left": qsTr("Bottom Left"), "bottom-right": qsTr("Bottom Right"),
            "fill": qsTr("Fill"), "center": qsTr("Center"), "previous": qsTr("Return to Previous Size")
        })

    function typedWindow(query: string): var {
        // One word names no window and what to do with it.
        if (query.indexOf(" ") < 0)
            return null;
        const open = Steps.openApps();
        const places = Object.assign({}, Steps.available("place") ? root.places : {});
        delete places.previous;
        const ask = StepsJs.windowAsked(query, {
            places: places,
            minimize: [qsTr("minimize")],
            fillers: qsTr("put move place the window to on at in", "the words allowed around an app's name and a place, as in \"put Files on the left\", one space between them").split(" ")
        }, root.apps.filter(a => open.indexOf(a.id) >= 0));
        if (ask === null)
            return null;
        const target = {app: ask.app.id};
        const window = Steps.windowOf(target);
        if (window === null || Steps.windows.isMinimized(window))
            return null;
        return Builtin.namedWindowCommand(root.words, ask, Steps.windows.addressOf(window), {
            set: (action, value) => root.setWindow(action, value, target)
        }, () => SessionState.refuses("search"));
    }

    function typedVolume(query: string): var {
        if (!Steps.available("volume"))
            return null;
        const level = StepsJs.volumeAsked(query, qsTr("volume sound", "the words that name the volume in a query, one space between them").split(" "),
            qsTr("set the to at", "the words allowed around them, as in \"set the volume to 40\", one space between them").split(" "));
        if (level < 0)
            return null;
        return Builtin.volumeCommand(root.words, level, {
            set: root.set
        }, () => SessionState.refuses("search"));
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

    readonly property var words: ({
            subtitleSystem: qsTr("System command"),
            subtitleWindow: qsTr("Window"),
            undo: qsTr("Undo"), undoAll: qsTr("Undo All"), undoWords: [qsTr("undo"), qsTr("put back")],
            appearance: qsTr("Toggle Appearance"), appearanceWords: [qsTr("appearance"), qsTr("theme")],
            appearanceDark: qsTr("Dark"), appearanceLight: qsTr("Light"),
            darkAppearance: qsTr("Dark Appearance"), darkWords: [qsTr("dark mode"), qsTr("dark")],
            lightAppearance: qsTr("Light Appearance"), lightWords: [qsTr("light mode"), qsTr("light")],
            autoAppearance: qsTr("Automatic Appearance"), autoWords: [qsTr("appearance"), qsTr("theme")],
            trashEmpty: qsTr("Empty Trash"), trashEmptyWords: [qsTr("empty the trash"), qsTr("delete everything")],
            saver: qsTr("Start Screen Saver"), saverWords: [qsTr("screensaver")],
            trashOpen: qsTr("Open Trash"), trashOpenWords: [qsTr("trash"), qsTr("bin")],
            showDesktop: qsTr("Show Desktop"), showDesktopWords: [qsTr("desktop"), qsTr("hide all windows")],
            volumeUp: qsTr("Volume Up"), volumeUpWords: [qsTr("louder"), qsTr("sound")],
            volumeDown: qsTr("Volume Down"), volumeDownWords: [qsTr("quieter"), qsTr("sound")],
            volumeSetFmt: qsTr("Set Volume to %1%"),
            mute: qsTr("Mute"), unmute: qsTr("Unmute"), muteWords: [qsTr("silence"), qsTr("sound")],
            stateMuted: qsTr("Muted"), stateNotMuted: qsTr("Sound on"),
            play: qsTr("Play"), pause: qsTr("Pause"), playWords: [qsTr("music"), qsTr("media")],
            statePlaying: qsTr("Playing"), statePaused: qsTr("Paused"),
            nextTrack: qsTr("Next Track"), nextTrackWords: [qsTr("skip"), qsTr("next song")],
            previousTrack: qsTr("Previous Track"), previousTrackWords: [qsTr("previous song"), qsTr("back")],
            tileWord: qsTr("window"),
            tileFmt: qsTr("Move Window: %1"),
            arrangeFmt: qsTr("Arrange Windows: %1"),
            places: root.places,
            layouts: {
                "left-right": qsTr("Left & Right"), "right-left": qsTr("Right & Left"), "top-bottom": qsTr("Top & Bottom"), "bottom-top": qsTr("Bottom & Top"),
                "quarters": qsTr("Quarters"), "left-quarters": qsTr("Left & Quarters"), "right-quarters": qsTr("Right & Quarters"),
                "top-quarters": qsTr("Top & Quarters"), "bottom-quarters": qsTr("Bottom & Quarters")
            },
            nextDisplay: qsTr("Move Window to Next Display"), previousDisplay: qsTr("Move Window to Previous Display"),
            displayWords: [qsTr("monitor"), qsTr("screen")],
            openFmt: qsTr("Open %1", "an app's name"), settingsFmt: qsTr("Open Settings: %1", "a Settings page's name"), keep: qsTr("Keep as a Command…"), keepWords: [qsTr("keep"), qsTr("new command")],
            tileNamedFmt: qsTr("Move %1: %2", "an app's name, then a place on the screen"), minimizeNamedFmt: qsTr("Minimize %1", "an app's name"),
            minimize: qsTr("Minimize Window"), minimizeWords: [qsTr("minimize"), qsTr("hide")],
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
            nightLightTurnOn: qsTr("Turn Night Light On"), nightLightTurnOff: qsTr("Turn Night Light Off"), nightLightWords: [qsTr("warm colors"), qsTr("blue light")]
        })

    readonly property var entries: {
        const t = root.words;
        const refuses = () => SessionState.refuses("search");
        const top = root.windowTop;
        const hyprTop = top ? Compositor.hyprlandToplevel(top) : null;
        const inFull = top ? top.fullscreen === true : false;
        const stateSystem = {
            dark: Settings.dark,
            appearance: Settings.appearance,
            trashEmpty: Trash.empty,
            audioReady: Audio.deviceReady,
            muted: Audio.muted,
            mediaAvailable: Media.available,
            playing: Media.playing,
            undo: Steps.undoable.map(r => root.describe(r.step)),
            last: Steps.last.length <= StepsJs.MAX_STEPS ? Steps.last.map(s => root.describe(s)) : []
        };
        const actSystem = {
            set: root.set,
            undo: () => Steps.undo(),
            keep: () => root.keep(),
            // The Dock menu's question; Power.run("emptytrash") deletes only after it is confirmed.
            emptyTrash: () => Popups.confirm(qsTr("Are you sure you want to permanently erase the items in the Trash?"), qsTr("You can’t undo this action."), qsTr("Empty Trash"), "emptytrash", {}, true, root.screenName),
            openTrash: () => Trash.open(),
            startSaver: () => root.startSaver(),
            // The keys' own request, answered in process (platform/shortcuts): the volume keys, with their on-screen feedback, and Show Desktop.
            showDesktop: () => Shortcuts.deliver({target: "windows", fn: "showDesktop", args: []}),
            volumeKey: direction => Shortcuts.deliver({target: "volume", fn: direction, args: []})
        };
        const ctx = {
            hasTarget: top !== null && hyprTop !== null,
            canTile: Compositor.canTile && !inFull,
            canArrange: Compositor.canArrange && !inFull,
            canMoveOutput: Compositor.canTileHover && top !== null && Compositor.otherOutputs(top).length > 0,
            canMinimize: top !== null && !inFull && !Compositor.inSplit(top),
            fullscreen: inFull
        };
        const actWindow = {
            tile: place => root.setWindow("place", place, {window: root.windowAddress}),
            arrange: layout => root.setWindow("arrange", layout, {window: root.windowAddress}),
            nextOutput: direction => root.withWindow(w => Compositor.moveToNextOutput(w, direction)),
            minimize: () => root.setWindow("minimize", "on", {window: root.windowAddress}),
            fullscreen: () => root.withWindow(w => Compositor.toggleFullscreen(w))
        };
        const stateToggles = {
            wifi: {available: Connectivity.available && Connectivity.wifiDevice !== null, on: Connectivity.wifiEnabled && Connectivity.wifiDevice !== null},
            bluetooth: {available: BluetoothState.available, on: BluetoothState.enabled},
            airplane: {available: Connectivity.airplaneAvailable, on: Connectivity.airplane},
            calm: {available: true, on: Notifications.calm, until: Notifications.calmUntil, untilText: root.untilText(Notifications.calmUntil)},
            nightLight: {available: NightShift.available, on: NightShift.on}
        };
        const actToggles = {
            wifi: on => Connectivity.toggleWifi(on),
            bluetooth: on => BluetoothState.setEnabled(on),
            airplane: on => Connectivity.setAirplane(on),
            set: root.set
        };
        return Builtin.systemCommands(t, stateSystem, actSystem, refuses)
            .concat(Builtin.windowCommands(t, ctx, actWindow, refuses))
            .concat(Builtin.toggleCommands(t, stateToggles, actToggles, refuses));
    }
}
