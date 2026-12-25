import QtQuick
import QtTest
import "../../shell/search/Commands.js" as Commands
import "../../shell/search/BuiltinCommands.js" as Builtin

// The built-in commands of Search (ADR-0067 slices S1, S3, S6): each id reaches the function the UI already calls, titles
// follow the state, a command is offered only when its service is, and nothing runs while the session is locked.
TestCase {
    name: "SearchBuiltin"

    property var calls: []
    property bool locked: false

    function rec(name) {
        return (...a) => calls.push([name].concat(a).join(":"));
    }

    readonly property var places: ({left: "Left", right: "Right", top: "Top", bottom: "Bottom", "top-left": "Top Left", "top-right": "Top Right",
            "bottom-left": "Bottom Left", "bottom-right": "Bottom Right", fill: "Fill", center: "Center", previous: "Return to Previous Size"})
    readonly property var layouts: ({"left-right": "Left & Right", "right-left": "Right & Left", "top-bottom": "Top & Bottom", "bottom-top": "Bottom & Top",
            quarters: "Quarters", "left-quarters": "Left & Quarters", "right-quarters": "Right & Quarters", "top-quarters": "Top & Quarters",
            "bottom-quarters": "Bottom & Quarters"})

    function words(extra) {
        const t = {subtitleSystem: "System command", subtitleWindow: "Window", appearance: "Toggle Appearance", appearanceWords: ["theme"],
            appearanceDark: "Dark", appearanceLight: "Light", saver: "Start Screen Saver", saverWords: ["screensaver"], trashEmpty: "Empty Trash", trashEmptyWords: [], trashOpen: "Open Trash", trashOpenWords: [],
            showDesktop: "Show Desktop", showDesktopWords: [], shortcuts: "Shortcut Sheet", shortcutsWords: ["keyboard shortcuts"], volumeUp: "Volume Up", volumeUpWords: [], volumeDown: "Volume Down", volumeDownWords: [],
            mute: "Mute", unmute: "Unmute", muteWords: [], stateMuted: "Muted", stateNotMuted: "Sound on", play: "Play", pause: "Pause", playWords: [],
            statePlaying: "Playing", statePaused: "Paused", nextTrack: "Next Track", nextTrackWords: [], previousTrack: "Previous Track", previousTrackWords: [],
            subtitleCapture: "Capture", pickColor: "Pick Color", pickColorWords: ["color picker"], ruler: "Ruler", rulerWords: ["measure"], draw: "Draw on Screen", drawWords: ["annotate"],
            findPointer: "Find Pointer", findPointerWords: ["cursor"], clicksTurnOn: "Turn Show Clicks On", clicksTurnOff: "Turn Show Clicks Off", clicksWords: ["pointer"],
            tileWord: "window", tileFmt: "Move Window: %1", arrangeFmt: "Arrange Windows: %1", places: places, layouts: layouts,
            activeLayout: "Active Layout", nextLayout: "Next Layout", editLayouts: "Edit Layouts…", layoutWords: ["zones"],
            nextDisplay: "Move Window to Next Display", previousDisplay: "Move Window to Previous Display", displayWords: ["monitor"],
            minimize: "Minimize Window", minimizeWords: [], keepOn: "Keep Window on Top", keepOff: "Stop Keeping Window on Top", keepWords: [], miniature: "Open Live Miniature", closeMiniatures: "Close Live Miniatures", miniatureWords: [], setFmt: "Mise en Place: %1", saveSet: "Save Mise en Place…", manageSets: "Mise en Place…", setWords: ["workspace"], enterFullscreen: "Enter Full Screen", exitFullscreen: "Exit Full Screen", fullscreenWords: [],
            stateOn: "On", stateOff: "Off", stateOnUntil: "On until %1", wifiTurnOn: "Turn Wi-Fi On", wifiTurnOff: "Turn Wi-Fi Off", wifiWords: ["wifi"],
            bluetoothTurnOn: "Turn Bluetooth On", bluetoothTurnOff: "Turn Bluetooth Off", bluetoothWords: [],
            airplaneTurnOn: "Turn Airplane Mode On", airplaneTurnOff: "Turn Airplane Mode Off", airplaneWords: [],
            calmTurnOn: "Turn Do Not Disturb On", calmTurnOff: "Turn Do Not Disturb Off", calmHour: "Do Not Disturb for 1 Hour",
            calmTomorrow: "Do Not Disturb Until Tomorrow", calmWords: ["focus"], nightLightTurnOn: "Turn Night Light On",
            nightLightTurnOff: "Turn Night Light Off", nightLightWords: [], awakeTurnOn: "Turn Stay Awake On",
            awakeTurnOff: "Turn Stay Awake Off", awakeHalfHour: "Stay Awake for 30 Minutes", awakeHour: "Stay Awake for 1 Hour",
            awakeTwoHours: "Stay Awake for 2 Hours", awakeName: "stay awake", awakeWords: ["prevent sleep"]};
        return Object.assign(t, extra || {});
    }

    function sysState(extra) {
        return Object.assign({dark: true, trashEmpty: false, audioReady: true, muted: false, mediaAvailable: true, playing: false}, extra || {});
    }

    function sysAct() {
        return {appearance: rec("appearance"), startSaver: rec("startSaver"), emptyTrash: rec("ask-empty-trash"), openTrash: rec("openTrash"), showDesktop: rec("showDesktop"), shortcuts: rec("shortcuts"),
            volume: rec("volume"), media: rec("media")};
    }

    function ctx(extra) {
        return Object.assign({hasTarget: true, canTile: true, canArrange: true, canMoveOutput: true, canMinimize: true, canKeep: true, kept: false, hasMiniature: false, fullscreen: false}, extra || {});
    }

    function winAct() {
        return {tile: rec("tile"), arrange: rec("arrange"), nextOutput: rec("nextOutput"), minimize: rec("minimize"), keep: rec("keep"), miniature: () => calls.push("miniature"), fullscreen: rec("fullscreen")};
    }

    function togState(extra) {
        const base = {wifi: {available: true, on: true}, bluetooth: {available: true, on: false}, airplane: {available: true, on: false},
            calm: {available: true, on: false, until: 0, untilText: ""}, nightLight: {available: true, on: false},
            awake: {on: false, until: 0, untilText: ""}};
        return Object.assign(base, extra || {});
    }

    function togAct() {
        return {wifi: rec("wifi"), bluetooth: rec("bluetooth"), airplane: rec("airplane"), calm: rec("calm"), calmFor: rec("calmFor"), nightLight: rec("nightLight"),
            awake: rec("awake"), awakeFor: rec("awakeFor")};
    }

    function refuses() {
        return locked;
    }

    function reg(list) {
        const r = Commands.build([list]);
        compare(r.errors, []);
        return r;
    }

    function runId(r, id) {
        return Commands.run(r, id, [], "row");
    }

    function init() {
        calls = [];
        locked = false;
    }

    // ---- S1 ----

    function test_systemEachIdCallsItsFunction() {
        const r = reg(Builtin.systemCommands(words(), sysState(), sysAct(), refuses));
        const want = {"sys.saver": "startSaver", "sys.shortcuts": "shortcuts", "sys.appearance": "appearance:false", "sys.trash.empty": "ask-empty-trash", "sys.trash.open": "openTrash", "sys.desktop": "showDesktop",
            "sys.volume.up": "volume:up", "sys.volume.down": "volume:down", "sys.volume.mute": "volume:mute", "sys.media.toggle": "media:toggle",
            "sys.media.next": "media:next", "sys.media.previous": "media:previous"};
        for (const id of Object.keys(want)) {
            calls = [];
            verify(runId(r, id), id);
            compare(calls, [want[id]], id);
        }
    }

    function test_appearanceTogglesFromState() {
        const r = reg(Builtin.systemCommands(words(), sysState({dark: false}), sysAct(), refuses));
        runId(r, "sys.appearance");
        compare(calls, ["appearance:true"]);
        compare(Commands.find(r, "sys.appearance").subtitle, "Light");
    }

    function test_emptyTrashOnlyWhenNotEmptyAndAsks() {
        const r = reg(Builtin.systemCommands(words(), sysState({trashEmpty: true}), sysAct(), refuses));
        verify(!runId(r, "sys.trash.empty"));
        compare(calls, []);
        compare(Commands.match(r, "empty trash").length, 0);
        // The act is the confirmation request, never the deletion: the deletion is Power.run("emptytrash") after the answer.
        const r2 = reg(Builtin.systemCommands(words(), sysState(), sysAct(), refuses));
        runId(r2, "sys.trash.empty");
        compare(calls, ["ask-empty-trash"]);
    }

    function test_audioAndMediaNeedTheirService() {
        const r = reg(Builtin.systemCommands(words(), sysState({audioReady: false, mediaAvailable: false}), sysAct(), refuses));
        for (const id of ["sys.volume.up", "sys.volume.down", "sys.volume.mute", "sys.media.toggle", "sys.media.next", "sys.media.previous"])
            verify(!runId(r, id), id);
        compare(calls, []);
    }

    function test_muteAndPlayTitlesFollowState() {
        const r = reg(Builtin.systemCommands(words(), sysState({muted: true, playing: true}), sysAct(), refuses));
        compare(Commands.find(r, "sys.volume.mute").title, "Unmute");
        compare(Commands.find(r, "sys.volume.mute").subtitle, "Muted");
        compare(Commands.find(r, "sys.media.toggle").title, "Pause");
        const r2 = reg(Builtin.systemCommands(words(), sysState(), sysAct(), refuses));
        compare(Commands.find(r2, "sys.volume.mute").title, "Mute");
        compare(Commands.find(r2, "sys.media.toggle").title, "Play");
    }

    function test_captureToolsNeedAnIdleHelper() {
        const r = reg(Builtin.captureCommands(words(), {idle: true}, {tool: rec("tool")}, refuses));
        verify(runId(r, "capture.color") && runId(r, "capture.ruler"));
        compare(calls, ["tool:color", "tool:ruler"]);
        const busy = reg(Builtin.captureCommands(words(), {idle: false}, {tool: rec("tool")}, refuses));
        compare(Commands.match(busy, "ruler").length, 0, "a recording runs: the screen cannot be frozen");
        verify(runId(busy, "capture.draw"), "but it can be drawn on");
        compare(calls, ["tool:color", "tool:ruler", "tool:draw"]);
    }

    // Show Clicks (ADR-0079 section 5): one row whose title reads its state, only with the compositor extension's capability.
    function test_showClicks() {
        const act = {tool: rec("tool"), showClicks: rec("showClicks"), findPointer: rec("findPointer")};
        const row = st => Commands.find(reg(Builtin.captureCommands(words(), st, act, refuses)), "set.clicks");
        compare(row({idle: false, canShowClicks: true, showClicks: false}).title, "Turn Show Clicks On", "a recording changes nothing to it");
        compare(row({idle: true, canShowClicks: true, showClicks: true}).title, "Turn Show Clicks Off");
        const without = reg(Builtin.captureCommands(words(), {idle: true, canShowClicks: false, showClicks: false}, act, refuses));
        compare(Commands.match(without, "show clicks").length, 0);
        verify(runId(reg(Builtin.captureCommands(words(), {idle: true, canShowClicks: true, showClicks: false}, act, refuses)), "set.clicks"));
        compare(calls, ["showClicks:true"]);
        // Find Pointer needs no extension: Hyprland says where the pointer is.
        verify(runId(without, "pointer.find"));
        compare(calls, ["showClicks:true", "findPointer"]);
    }

    function test_nothingRunsWhileLocked() {
        locked = true;
        const r = reg(Builtin.systemCommands(words(), sysState(), sysAct(), refuses)
            .concat(Builtin.captureCommands(words(), {idle: true}, {tool: rec("tool")}, refuses))
            .concat(Builtin.windowCommands(words(), ctx(), winAct(), refuses))
            .concat(Builtin.toggleCommands(words(), togState(), togAct(), refuses)));
        for (const e of r.entries)
            runId(r, e.id);
        compare(calls, []);
        locked = false;
        runId(r, "set.wifi");
        compare(calls, ["wifi:false"]);
    }

    // ---- S3 ----

    function test_placesMapToTileArgs() {
        const r = reg(Builtin.windowCommands(words(), ctx(), winAct(), refuses));
        for (const place of Object.keys(places)) {
            calls = [];
            verify(runId(r, "win.tile." + place), place);
            compare(calls, ["tile:" + place]);
        }
        for (const layout of Object.keys(layouts)) {
            calls = [];
            verify(runId(r, "win.arrange." + layout), layout);
            compare(calls, ["arrange:" + layout]);
        }
        calls = [];
        runId(r, "win.display.next");
        runId(r, "win.display.previous");
        runId(r, "win.minimize");
        runId(r, "win.fullscreen");
        compare(calls, ["nextOutput:right", "nextOutput:left", "minimize", "fullscreen"]);
        compare(Commands.find(r, "win.tile.left").title, "Move Window: Left");
        compare(Commands.find(r, "win.tile.previous").title, "Return to Previous Size");
    }

    // The person's own layouts come with the built-in ones, then the active one; the layout commands need no window
    // (docs/specs/tiling.md TL37, TL38).
    function test_ownLayoutsAndTheActiveOne() {
        const act = Object.assign({arrangeActive: () => calls.push("arrangeActive")}, winAct());
        const texts = words();
        const r = reg(Builtin.windowCommands(texts, ctx({ownLayouts: [{id: "user-1", name: "Desk"}]}), act, refuses)
            .concat(Builtin.layoutCommands(texts, {canArrange: true, canEditLayouts: true}, {
                nextLayout: () => calls.push("next"), editLayouts: () => calls.push("edit")}, refuses)));
        calls = [];
        for (const id of ["win.arrange.user-1", "win.arrange.active", "layout.next", "layout.edit"])
            verify(runId(r, id), id);
        compare(calls, ["arrange:user-1", "arrangeActive", "next", "edit"]);
        verify(Commands.match(r, "desk").some(h => h.cmd.id === "win.arrange.user-1"));
        verify(Commands.match(r, "edit layouts").some(h => h.cmd.id === "layout.edit"));
        const none = reg(Builtin.layoutCommands(texts, {canArrange: true, canEditLayouts: false}, {nextLayout: () => {}, editLayouts: () => calls.push("edit")}, refuses));
        calls = [];
        verify(!runId(none, "layout.edit"));
        compare(calls, []);
    }

    function test_windowCommandsUnavailableWithoutFeatures() {
        let r = reg(Builtin.windowCommands(words(), ctx({canTile: false, canArrange: false, canMoveOutput: false, canMinimize: false}), winAct(), refuses));
        verify(!runId(r, "win.tile.left"));
        verify(!runId(r, "win.arrange.quarters"));
        verify(!runId(r, "win.display.next"));
        verify(!runId(r, "win.minimize"));
        compare(calls, []);
        verify(runId(r, "win.fullscreen"));   // needs no plugin feature
        compare(Commands.find(r, "win.fullscreen").title, "Enter Full Screen");
        r = reg(Builtin.windowCommands(words(), ctx({fullscreen: true}), winAct(), refuses));
        compare(Commands.find(r, "win.fullscreen").title, "Exit Full Screen");
    }

    function test_keepOnTopFollowsTheWindow() {
        let r = reg(Builtin.windowCommands(words(), ctx(), winAct(), refuses));
        calls = [];
        verify(runId(r, "win.keep"));
        r = reg(Builtin.windowCommands(words(), ctx({kept: true}), winAct(), refuses));
        verify(runId(r, "win.keep"));
        compare(calls, ["keep:true", "keep:false"]);
        verify(!runId(reg(Builtin.windowCommands(words(), ctx({canKeep: false}), winAct(), refuses)), "win.keep"), "nothing without the plugin's keep-on-top");
    }

    function test_liveMiniaturesOpenAndClose() {
        const acts = {nextLayout: () => {}, editLayouts: () => {}, closeMiniatures: () => calls.push("close all")};
        const r = (has, open) => reg(Builtin.windowCommands(words(), ctx({hasMiniature: has}), winAct(), refuses)
            .concat(Builtin.layoutCommands(words(), {canArrange: true, canEditLayouts: true, miniatures: open}, acts, refuses)));
        calls = [];
        verify(runId(r(false, 0), "win.miniature"));
        verify(!runId(r(false, 0), "miniatures.close"), "none is open");
        verify(!runId(r(true, 1), "win.miniature"), "the window has one");
        verify(runId(r(true, 1), "miniatures.close"));
        compare(calls, ["miniature", "close all"]);
    }

    // Mise en place (docs/specs/window-tools.md § 3): one command for each set, found by its name.
    function test_setsOpenByTheirName() {
        const acts = {nextLayout: () => {}, editLayouts: () => {}, closeMiniatures: () => {}, openSet: id => calls.push("open " + id), saveSet: () => calls.push("save"), manageSets: () => calls.push("sheet")};
        const r = (sets, room) => reg(Builtin.layoutCommands(words(), {canArrange: true, canEditLayouts: true, miniatures: 0, sets: sets, canSaveSet: room}, acts, refuses));
        const two = [{id: "set-1", name: "Morning"}, {id: "set-4", name: "Edit film"}];
        calls = [];
        compare(Commands.find(r(two, true), "windowset.set-4").title, "Mise en Place: Edit film");
        verify(Commands.match(r(two, true), "morning").some(h => h.cmd.id === "windowset.set-1"));
        for (const id of ["windowset.set-4", "windowset.save", "windowset.manage"])
            verify(runId(r(two, true), id), id);
        compare(calls, ["open set-4", "save", "sheet"]);
        verify(!runId(r(two, false), "windowset.save"), "no room for another one");
        verify(!runId(r([], true), "windowset.manage"), "none to show");
    }

    function test_windowCommandsDroppedWithoutTarget() {
        const r = reg(Builtin.windowCommands(words(), ctx({hasTarget: false}), winAct(), refuses));
        for (const e of r.entries)
            verify(!runId(r, e.id), e.id);
        compare(calls, []);
        compare(Commands.match(r, "window").length, 0);
    }

    // ---- S6 ----

    function test_togglesTitlesFollowState() {
        let r = reg(Builtin.toggleCommands(words(), togState(), togAct(), refuses));
        compare(Commands.find(r, "set.wifi").title, "Turn Wi-Fi Off");
        compare(Commands.find(r, "set.wifi").subtitle, "On");
        compare(Commands.find(r, "set.bluetooth").title, "Turn Bluetooth On");
        compare(Commands.find(r, "set.bluetooth").subtitle, "Off");
        compare(Commands.find(r, "set.airplane").title, "Turn Airplane Mode On");
        compare(Commands.find(r, "set.calm").title, "Turn Do Not Disturb On");
        compare(Commands.find(r, "set.nightlight").title, "Turn Night Light On");
        r = reg(Builtin.toggleCommands(words(), togState({wifi: {available: true, on: false}, nightLight: {available: true, on: true}}), togAct(), refuses));
        compare(Commands.find(r, "set.wifi").title, "Turn Wi-Fi On");
        compare(Commands.find(r, "set.nightlight").title, "Turn Night Light Off");
        compare(Commands.match(r, "wifi")[0].cmd.id, "set.wifi");
    }

    // The order of a command's variants does not depend on the language: a language whose titles START with the name ("Ne pas
    // déranger jusqu'à demain") ranks the toggle first like English does, because the localized name is a keyword of all three.
    function test_calmVariantsKeepTheirOrderInEveryLanguage() {
        // The words BuiltinCommands.qml hands over: the localized name (calmName) and the other keywords, not the name in calmWords.
        const en = reg(Builtin.toggleCommands(words({calmName: "do not disturb", calmWords: ["focus"]}), togState(), togAct(), refuses));
        compare(Commands.match(en, "do not disturb")[0].cmd.id, "set.calm");
        const fr = words({calmTurnOn: "Activer Ne pas déranger", calmTurnOff: "Désactiver Ne pas déranger", calmHour: "Ne pas déranger pendant 1 heure",
            calmTomorrow: "Ne pas déranger jusqu’à demain", calmName: "ne pas déranger", calmWords: ["concentration"]});
        const r = reg(Builtin.toggleCommands(fr, togState(), togAct(), refuses));
        const ids = Commands.match(r, "ne pas déranger").map(h => h.cmd.id);
        compare(ids.slice(0, 3), ["set.calm", "set.calm.hour", "set.calm.tomorrow"]);
    }

    // Lot 5 and Q-42 (R-4.8.5: Ne pas déranger and Concentration -> Calme / Calm, one mode): the toggles carry the lexicon's name, the toggle still ranks before the
    // timed ones for its name, and the former name still finds them (a keyword in every language and an English alias).
    function test_calmIsTheToggleAndDoNotDisturbStillFindsIt() {
        const en = words({calmTurnOn: "Turn Calm On", calmTurnOff: "Turn Calm Off", calmHour: "Calm for 1 Hour",
            calmTomorrow: "Calm Until Tomorrow", calmName: "calm", calmWords: ["quiet", "do not disturb", "focus", "silence", "notifications"]});
        const r = reg(Builtin.toggleCommands(en, togState(), togAct(), refuses));
        compare(Commands.find(r, "set.calm").title, "Turn Calm On");
        compare(Commands.match(r, "calm").map(h => h.cmd.id).slice(0, 3), ["set.calm", "set.calm.hour", "set.calm.tomorrow"]);
        compare(Commands.match(r, "do not disturb")[0].cmd.id, "set.calm");
        const fr = words({calmTurnOn: "Activer Calme", calmTurnOff: "Désactiver Calme", calmHour: "Calme pendant 1 heure",
            calmTomorrow: "Calme jusqu’à demain", calmName: "calme", calmWords: ["silence", "ne pas déranger", "concentration", "notifications"]});
        const rf = reg(Builtin.toggleCommands(fr, togState(), togAct(), refuses));
        compare(Commands.match(rf, "calme").map(h => h.cmd.id).slice(0, 3), ["set.calm", "set.calm.hour", "set.calm.tomorrow"]);
        compare(Commands.match(rf, "ne pas déranger")[0].cmd.id, "set.calm");
        // The English aliases work in every language: the former name and the new one.
        verify(Commands.match(rf, "do not disturb").some(h => h.cmd.id === "set.calm"));
        verify(Commands.match(rf, "quiet").some(h => h.cmd.id === "set.calm"));
    }

    // The query and the title are compared without punctuation, and a no-break space is a space.
    function test_windowCommandsMatchWithoutPunctuationAndNbsp() {
        const r = reg(Builtin.windowCommands(words(), ctx(), winAct(), refuses));
        for (const w of ["move window left", "move window: left", "Move  Window:Left", "window left"])
            verify(Commands.match(r, w).some(h => h.cmd.title === "Move Window: Left"), w);
        const fr = words({tileFmt: "Déplacer la fenêtre : %1", tileWord: "fenêtre", places: Object.assign({}, places, {left: "À gauche"})});
        const r2 = reg(Builtin.windowCommands(fr, ctx(), winAct(), refuses));
        verify(Commands.match(r2, "deplacer la fenetre a gauche").some(h => h.cmd.title.indexOf("gauche") >= 0));
        verify(Commands.match(r2, "déplacer la fenêtre : à gauche").some(h => h.cmd.title.indexOf("gauche") >= 0));
    }

    function test_togglesCallTheControlCenterFunctionsWithTheOppositeState() {
        const r = reg(Builtin.toggleCommands(words(), togState(), togAct(), refuses));
        for (const id of ["set.wifi", "set.bluetooth", "set.airplane", "set.calm", "set.calm.hour", "set.calm.tomorrow", "set.nightlight", "set.awake", "set.awake.halfhour",
                          "set.awake.hour", "set.awake.twohours"])
            runId(r, id);
        compare(calls, ["wifi:false", "bluetooth:true", "airplane:true", "calm:true", "calmFor:hour", "calmFor:tomorrow", "nightLight:true", "awake:true", "awakeFor:halfHour",
                        "awakeFor:hour", "awakeFor:twoHours"]);
    }

    function test_togglesNeedTheirService() {
        const none = {available: false, on: false};
        const r = reg(Builtin.toggleCommands(words(), togState({wifi: none, bluetooth: none, airplane: none, nightLight: none}), togAct(), refuses));
        for (const id of ["set.wifi", "set.bluetooth", "set.airplane", "set.nightlight"])
            verify(!runId(r, id), id);
        compare(Commands.match(r, "bluetooth").length, 0);
        verify(runId(r, "set.calm"));
    }

    function test_calmForOffersOnlyWhenOffAndShowsTheDeadline() {
        const on = {available: true, on: true, until: 1, untilText: "3:00 PM"};
        const r = reg(Builtin.toggleCommands(words(), togState({calm: on}), togAct(), refuses));
        verify(!runId(r, "set.calm.hour"));
        verify(!runId(r, "set.calm.tomorrow"));
        compare(Commands.find(r, "set.calm").title, "Turn Do Not Disturb Off");
        compare(Commands.find(r, "set.calm").subtitle, "On until 3:00 PM");
    }

    // Stay Awake (R-6.14.8, ADR-0079 section 3.4): the toggle first, then its durations, in every language; while it is on, the one
    // command turns it off and says until when.
    function test_stayAwake() {
        let r = reg(Builtin.toggleCommands(words(), togState(), togAct(), refuses));
        const ids = ["set.awake", "set.awake.halfhour", "set.awake.hour", "set.awake.twohours"];
        compare(Commands.match(r, "stay awake").map(h => h.cmd.id).slice(0, 4), ids);
        compare(Commands.find(r, "set.awake").title, "Turn Stay Awake On");
        const fr = words({awakeTurnOn: "Activer Rester éveillé", awakeTurnOff: "Désactiver Rester éveillé", awakeHalfHour: "Rester éveillé pendant 30 minutes",
            awakeHour: "Rester éveillé pendant 1 heure", awakeTwoHours: "Rester éveillé pendant 2 heures", awakeName: "rester éveillé", awakeWords: []});
        r = reg(Builtin.toggleCommands(fr, togState(), togAct(), refuses));
        compare(Commands.match(r, "rester éveillé")[0].cmd.id, "set.awake");
        r = reg(Builtin.toggleCommands(words(), togState({awake: {on: true, until: 1, untilText: "3:00 PM"}}), togAct(), refuses));
        compare(Commands.match(r, "stay awake").map(h => h.cmd.id), ["set.awake"]);
        compare(Commands.find(r, "set.awake").title, "Turn Stay Awake Off");
        compare(Commands.find(r, "set.awake").subtitle, "On until 3:00 PM");
        calls = [];
        runId(r, "set.awake");
        compare(calls, ["awake:false"]);
    }

    function test_allIdsAreValidAndDistinct() {
        const all = Builtin.systemCommands(words(), sysState(), sysAct(), refuses)
            .concat(Builtin.captureCommands(words(), {idle: true}, {tool: rec("tool")}, refuses))
            .concat(Builtin.windowCommands(words(), ctx(), winAct(), refuses))
            .concat(Builtin.toggleCommands(words(), togState(), togAct(), refuses));
        const r = Commands.build([all]);
        compare(r.errors, []);
        compare(r.entries.length, all.length);
        // Not colliding with the five system commands of Commands.systemCommands.
        for (const e of all)
            verify(!/^sys\.(lock|sleep|restart|shutdown|logout)$/.test(e.id), e.id);
    }
}
