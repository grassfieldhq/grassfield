pragma ComponentBehavior: Bound
import qs.platform
import qs.lib
import qs.platform.shortcuts
import qs.notifications
import qs.services
import QtQuick
import Quickshell
import Grassfield.Ui
import "BuiltinCommands.js" as Builtin
import "Steps.js" as StepsJs
import "../platform/Minimized.js" as Minimized

// The built-in commands of Search beyond its five system ones (ADR-0067; docs/specs/command-palette.md slices S1, S3, S6):
// Toggle Appearance, Trash, Show Desktop, Emoji & Characters, Keyboard Shortcuts, volume and media; window commands for the window that was
// active when Search opened; the Wi-Fi, Bluetooth, Airplane Mode, Calm, Night Light and Stay Awake toggles. This file owns the qsTr calls and the services;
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
        return same ? Appearance.timeText(d) : Appearance.dateTimeText(d);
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
        return StepWords.describe(step);
    }

    // Search's own records of the apps (names in the shell's language).
    property var apps: []

    function typedWindow(query: string): var {
        // One word names no window and what to do with it.
        if (query.indexOf(" ") < 0)
            return null;
        const open = Steps.openApps();
        const places = Object.assign({}, Steps.available("place") ? StepWords.places : {});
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
    // A command run by its own keys while Search is closed has none remembered: `keyWindow`, the window in front when they were pressed.
    property string keyWindow: ""
    readonly property string windowAddress: root.keyWindow !== "" ? root.keyWindow : FocusReturn.previous ? Minimized.normalizeAddress(FocusReturn.previous.address) : ""

    function holdFront(): void {
        const front = DesktopState.holdsKeyboard ? null : Compositor.activeWindow();
        root.keyWindow = front ? Minimized.normalizeAddress(front.address) : "";
    }

    readonly property var windowTop: windowAddress !== "" ? Compositor.toplevelByAddress(windowAddress) : null

    function withWindow(fn: var): void {
        // Looked up again at run time: a window closed since the list was built is dropped (never another one).
        const address = windowAddress;
        const top = address !== "" ? Compositor.toplevelByAddress(address) : null;
        if (top)
            fn(top);
    }

    // StepWords holds those of the closed list: José says them too.
    readonly property var words: Object.assign({
            subtitleSystem: qsTr("System command"),
            subtitleWindow: qsTr("Window"),
            undo: qsTranslate("BuiltinCommands", "Undo"), undoAll: qsTr("Undo All"), undoWords: [qsTr("undo"), qsTr("put back")],
            appearance: qsTr("Toggle Appearance"), appearanceWords: [qsTr("appearance"), qsTr("theme")],
            appearanceDark: qsTr("Dark"), appearanceLight: qsTranslate("BuiltinCommands", "Light"),
            darkWords: [qsTr("dark mode"), qsTr("dark")],
            lightWords: [qsTr("light mode"), qsTr("light")],
            autoWords: [qsTr("appearance"), qsTr("theme")],
            trashEmpty: qsTr("Empty Trash"), trashEmptyWords: [qsTr("empty the trash"), qsTr("delete everything")],
            saver: qsTr("Start Screen Saver"), saverWords: [qsTr("screensaver")],
            trashOpen: qsTr("Open Trash"), trashOpenWords: [qsTr("trash"), qsTr("bin")],
            showDesktop: qsTr("Show Desktop"), showDesktopWords: [qsTr("desktop"), qsTr("hide all windows")],
            emoji: qsTr("Emoji & Characters"), emojiWords: [qsTr("emoji"), qsTr("smiley"), qsTr("symbol"), qsTr("special characters")],
            phoneCamera: qsTr("Use My Phone as a Camera"), phoneCameraWords: [qsTr("webcam"), qsTr("phone camera")],
            phoneScan: qsTr("Scan with My Phone"), phoneScanWords: [qsTr("scanner"), qsTr("scan a document")],
            shortcuts: qsTr("Keyboard Shortcuts"), shortcutsWords: [qsTr("shortcuts"), qsTr("keys")],
            volumeUp: qsTr("Volume Up"), volumeUpWords: [qsTr("louder"), qsTr("sound")],
            volumeDown: qsTr("Volume Down"), volumeDownWords: [qsTr("quieter"), qsTr("sound")],
            muteWords: [qsTr("silence"), qsTr("sound")],
            stateMuted: qsTranslate("BuiltinCommands", "Muted"), stateNotMuted: qsTr("Sound on"),
            playWords: [qsTr("music"), qsTr("media")],
            statePlaying: qsTr("Playing"), statePaused: qsTr("Paused"),
            nextTrackWords: [qsTr("skip"), qsTr("next song")],
            previousTrackWords: [qsTr("previous song"), qsTr("back")],
            subtitleCapture: qsTranslate("BuiltinCommands", "Capture"),
            pickColor: qsTr("Pick Colour"), pickColorWords: [qsTr("colour picker"), qsTr("eyedropper"), qsTr("hexadecimal")],
            ruler: qsTr("Ruler"), rulerWords: [qsTr("measure"), qsTr("distance"), qsTr("pixels")],
            draw: qsTr("Draw on Screen"), drawWords: [qsTr("annotate"), qsTr("pen"), qsTr("presentation")],
            findPointer: qsTr("Find Pointer"), findPointerWords: [qsTr("cursor"), qsTr("mouse")],
            clicksTurnOn: qsTr("Turn Show Clicks On"), clicksTurnOff: qsTr("Turn Show Clicks Off"), clicksWords: [qsTr("pointer"), qsTr("presentation")],
            tileWord: qsTr("window"),
            activeLayout: qsTr("Active Layout"),
            nextLayout: qsTr("Next Layout"), editLayouts: qsTr("Edit Layouts…"), layoutWords: [qsTr("layouts"), qsTr("zones"), qsTr("tiling")],
            nextDisplay: qsTr("Move Window to Next Display"), previousDisplay: qsTr("Move Window to Previous Display"),
            displayWords: [qsTr("monitor"), qsTr("screen")],
            keep: qsTr("Keep as a Command…"), keepWords: [qsTr("keep"), qsTr("new command")],
            minimizeWords: [qsTr("minimize"), qsTr("hide")],
            keepOn: qsTr("Keep Window on Top"), keepOff: qsTr("Stop Keeping Window on Top"), keepOnWords: [qsTr("keep on top"), qsTr("above the others")],
            miniature: qsTr("Open Live Miniature"), closeMiniatures: qsTr("Close Live Miniatures"), miniatureWords: [qsTr("miniature"), qsTr("floating picture")],
            setFmt: qsTr("Mise en Place: %1"), saveSet: qsTr("Save Mise en Place…"), manageSets: qsTr("Mise en Place…"), setWords: [qsTr("set of apps"), qsTr("workspace")],
            profileFmt: qsTr("Profile: %1", "the name of a profile, as Work"), profileOff: qsTr("Turn the Profile Off"), profileWords: [qsTr("profile"), qsTr("mode")],
            sortWindows: qsTr("Sort Windows by Work Group"), undoSort: qsTr("Undo the Window Sort"), sortWords: [qsTr("sort the windows"), qsTr("work groups"), qsTr("tidy up")],
            enterFullscreen: qsTr("Enter Full Screen"), exitFullscreen: qsTr("Exit Full Screen"), fullscreenWords: [qsTr("full screen"), qsTr("fullscreen")],
            stateOn: qsTr("On"), stateOff: qsTranslate("BuiltinCommands", "Off"), stateOnUntil: qsTr("On until %1"),
            wifiTurnOn: qsTr("Turn Wi-Fi On"), wifiTurnOff: qsTr("Turn Wi-Fi Off"), wifiWords: [qsTr("wifi"), qsTr("wireless"), qsTr("network")],
            bluetoothTurnOn: qsTr("Turn Bluetooth On"), bluetoothTurnOff: qsTr("Turn Bluetooth Off"), bluetoothWords: [qsTr("bluetooth")],
            airplaneTurnOn: qsTr("Turn Airplane Mode On"), airplaneTurnOff: qsTr("Turn Airplane Mode Off"), airplaneWords: [qsTr("flight mode"), qsTr("radios")],
            // The lexicon's name (R-4.8.5; Q-42: Calm, the one mode); "quiet" and "do not disturb" stay keywords, so a habit
            // still finds the toggle.
            calmName: qsTr("calm"), calmWords: [qsTr("quiet"), qsTr("do not disturb"), qsTr("focus"), qsTr("silence"), qsTr("notifications")],
            cities: qsTr("World Clock"), citiesWords: [qsTr("time in other cities"), qsTr("time zones")], citiesHint: qsTr("Time and weather of your cities (weather from wttr.in)"),
            wirelessOn: qsTr("Connect a Wireless Display"), wirelessOff: qsTr("Disconnect the Wireless Display"), wirelessWords: [qsTr("television"), qsTr("cast")],
            wirelessHint: qsTr("Show this computer’s picture on a television"),
            hibernate: qsTr("Hibernate"), hibernateWords: [qsTr("hibernation")],
            trackpadOn: qsTr("Turn Trackpad On"), trackpadOff: qsTr("Turn Trackpad Off"), trackpadWords: [qsTr("trackpad"), qsTr("touchpad")],
            timer: qsTr("New Timer or Reminder"), timerWords: [qsTr("timer"), qsTr("reminder"), qsTr("alarm")], timerHint: qsTr("Or type it here: “timer 10 min”, “reminder 3 pm call Awa”"),
            nightLightWords: [qsTr("warm colors"), qsTr("blue light")],
            awakeTurnOn: qsTr("Turn Stay Awake On"), awakeTurnOff: qsTr("Turn Stay Awake Off"),
            awakeHalfHour: qsTr("Stay Awake for 30 Minutes"), awakeHour: qsTr("Stay Awake for 1 Hour"), awakeTwoHours: qsTr("Stay Awake for 2 Hours"),
            awakeName: qsTr("stay awake"), awakeWords: [qsTr("keep the display on"), qsTr("prevent sleep")]
        }, StepWords.words)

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
            last: StepsJs.keepable(Steps.last) ? Steps.last.map(s => root.describe(s)) : []
        };
        const actSystem = {
            set: root.set,
            undo: () => Steps.undo(),
            keep: () => root.keep(),
            // The Dock menu's question; Power.run("emptytrash") deletes only after it is confirmed.
            emptyTrash: () => Popups.confirm(qsTr("Are you sure you want to permanently erase the items in the Trash?"), qsTr("You can’t undo this action."), qsTr("Empty Trash"), "emptytrash", {}, true, root.screenName),
            openTrash: () => Trash.open(),
            startSaver: () => root.startSaver(),
            // The keys' own request, answered in process (platform/shortcuts): the volume keys, with their on-screen feedback, Show Desktop
            // and Emoji & Characters (the panel opens at the pointer, over the window Search opened over).
            showDesktop: () => Shortcuts.deliver({target: "windows", fn: "showDesktop", args: []}),
            emoji: () => Shortcuts.deliver({target: "emoji", fn: "toggle", args: []}),
            phone: use => PhoneCamera.open(use),
            shortcuts: () => Popups.openCentered("shortcuts", {}, root.screenName),
            volumeKey: direction => Shortcuts.deliver({target: "volume", fn: direction, args: []})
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
            tile: place => root.setWindow("place", place, {window: root.windowAddress}),
            arrange: layout => root.setWindow("arrange", layout, {window: root.windowAddress}),
            // A layout of the person's own is not in the closed list.
            arrangeOwn: layout => root.withWindow(w => Compositor.arrange(w, layout)),
            arrangeActive: () => root.withWindow(w => Layouts.arrangeActive(w)),
            nextOutput: direction => root.withWindow(w => Compositor.moveToNextOutput(w, direction)),
            minimize: () => root.setWindow("minimize", "on", {window: root.windowAddress}),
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
            set: root.set,
            awake: on => StayAwake.setOn(on),
            awakeFor: choice => StayAwake.start(choice)
        };
        const stateTools = {
            canHibernate: Power.canHibernate,
            wireless: WirelessDisplay.busy ? WirelessDisplay.name : "",
            trackpad: {present: Touchpad.present, off: Touchpad.off}
        };
        const actTools = {
            cities: () => Shortcuts.deliver({target: "menubar", fn: "open", args: ["worldclock", root.screenName]}),
            wireless: on => on ? WirelessDisplay.openOn(root.screenName) : WirelessDisplay.disconnectNow(),
            hibernate: () => Power.hibernateNow(),
            trackpad: off => Touchpad.setOff(off),
            timer: () => Countdowns.openField(root.screenName)
        };
        return Builtin.systemCommands(t, stateSystem, actSystem, refuses)
            .concat(Builtin.toolCommands(t, stateTools, actTools, refuses))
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
            .concat(Builtin.profileCommands(t, {
                profiles: Profiles.list.map(p => ({id: p.id, name: ProfileRules.nameOf(p), glyph: ProfileRules.symbolOf(p), on: p.id === Profiles.applied})),
                canUndoSort: WorkGroups.canUndo
            }, {
                profile: id => Profiles.pick(id),
                sortWindows: () => WorkGroups.sort(),
                undoSort: () => WorkGroups.undo()
            }, refuses))
            .concat(Builtin.toggleCommands(t, stateToggles, actToggles, refuses));
    }
}
