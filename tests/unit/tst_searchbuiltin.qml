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
            showDesktop: "Show Desktop", showDesktopWords: [], emoji: "Emoji & Characters", emojiWords: ["emoji"], volumeUp: "Volume Up", volumeUpWords: [], volumeDown: "Volume Down", volumeDownWords: [],
            mute: "Mute", unmute: "Unmute", muteWords: [], stateMuted: "Muted", stateNotMuted: "Sound on", play: "Play", pause: "Pause", playWords: [],
            statePlaying: "Playing", statePaused: "Paused", nextTrack: "Next Track", nextTrackWords: [], previousTrack: "Previous Track", previousTrackWords: [],
            tileWord: "window", tileFmt: "Move Window: %1", arrangeFmt: "Arrange Windows: %1", places: places, layouts: layouts,
            nextDisplay: "Move Window to Next Display", previousDisplay: "Move Window to Previous Display", displayWords: ["monitor"],
            minimize: "Minimize Window", minimizeWords: [], enterFullscreen: "Enter Full Screen", exitFullscreen: "Exit Full Screen", fullscreenWords: [],
            stateOn: "On", stateOff: "Off", stateOnUntil: "On until %1", wifiTurnOn: "Turn Wi-Fi On", wifiTurnOff: "Turn Wi-Fi Off", wifiWords: ["wifi"],
            bluetoothTurnOn: "Turn Bluetooth On", bluetoothTurnOff: "Turn Bluetooth Off", bluetoothWords: [],
            airplaneTurnOn: "Turn Airplane Mode On", airplaneTurnOff: "Turn Airplane Mode Off", airplaneWords: [],
            calmTurnOn: "Turn Do Not Disturb On", calmTurnOff: "Turn Do Not Disturb Off", calmHour: "Do Not Disturb for 1 Hour",
            calmTomorrow: "Do Not Disturb Until Tomorrow", calmWords: ["focus"], nightLightTurnOn: "Turn Night Light On",
            nightLightTurnOff: "Turn Night Light Off", nightLightWords: []};
        return Object.assign(t, extra || {});
    }

    function sysState(extra) {
        return Object.assign({dark: true, trashEmpty: false, audioReady: true, muted: false, mediaAvailable: true, playing: false}, extra || {});
    }

    function sysAct() {
        return {appearance: rec("appearance"), startSaver: rec("startSaver"), emptyTrash: rec("ask-empty-trash"), openTrash: rec("openTrash"), showDesktop: rec("showDesktop"), emoji: rec("emoji"),
            volume: rec("volume"), media: rec("media")};
    }

    function ctx(extra) {
        return Object.assign({hasTarget: true, canTile: true, canArrange: true, canMoveOutput: true, canMinimize: true, fullscreen: false}, extra || {});
    }

    function winAct() {
        return {tile: rec("tile"), arrange: rec("arrange"), nextOutput: rec("nextOutput"), minimize: rec("minimize"), fullscreen: rec("fullscreen")};
    }

    function togState(extra) {
        const base = {wifi: {available: true, on: true}, bluetooth: {available: true, on: false}, airplane: {available: true, on: false},
            calm: {available: true, on: false, until: 0, untilText: ""}, nightLight: {available: true, on: false}};
        return Object.assign(base, extra || {});
    }

    function togAct() {
        return {wifi: rec("wifi"), bluetooth: rec("bluetooth"), airplane: rec("airplane"), calm: rec("calm"), calmFor: rec("calmFor"), nightLight: rec("nightLight")};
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
        const want = {"sys.saver": "startSaver", "sys.appearance": "appearance:false", "sys.trash.empty": "ask-empty-trash", "sys.trash.open": "openTrash", "sys.desktop": "showDesktop", "sys.emoji": "emoji",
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

    function test_nothingRunsWhileLocked() {
        locked = true;
        const r = reg(Builtin.systemCommands(words(), sysState(), sysAct(), refuses)
            .concat(Builtin.windowCommands(words(), ctx(), winAct(), refuses))
            .concat(Builtin.toolCommands(toolWords(), toolState(), toolAct(), refuses))
            .concat(Builtin.toggleCommands(words(), togState(), togAct(), refuses)));
        for (const e of r.entries)
            runId(r, e.id);
        compare(calls, []);
        locked = false;
        runId(r, "set.wifi");
        compare(calls, ["wifi:false"]);
    }

    // ---- the small tools (A11-41) ----

    function toolState(extra) {
        return Object.assign({canHibernate: true, trackpad: {present: true, off: false}}, extra || {});
    }
    function toolAct() {
        return {timer: rec("timer"), cities: rec("cities"), hibernate: rec("hibernate"), trackpad: rec("trackpad")};
    }
    function toolWords() {
        return words({cities: "World Clock", citiesWords: ["time in other cities"], hibernate: "Hibernate", hibernateWords: [], trackpadOn: "Turn Trackpad On", trackpadOff: "Turn Trackpad Off", trackpadWords: [], timer: "New Timer or Reminder", timerWords: [], timerHint: "Or type it here"});
    }

    function test_timerField() {
        const r = reg(Builtin.toolCommands(toolWords(), toolState(), toolAct(), refuses));
        for (const q of ["timer", "minuteur", "rappel", "reminder"])
            compare(Commands.match(r, q)[0].cmd.id, "sys.timer", q);
        verify(runId(r, "sys.timer"));
        compare(calls, ["timer"]);
    }

    // Hibernate: only where the computer can, and "veille" alone is Sleep's.
    function test_hibernate() {
        const r = reg(Builtin.toolCommands(toolWords(), toolState(), toolAct(), refuses));
        for (const q of ["hibernate", "veille prolongée", "hiberner"])
            verify(Commands.match(r, q)[0].cmd.id === "sys.hibernate" && Commands.ordered(Commands.match(r, q)[0].cmd, q, false), q);
        verify(!Commands.ordered(Commands.find(r, "sys.hibernate"), "veille", false));
        verify(runId(r, "sys.hibernate"));
        compare(calls, ["hibernate"]);
        verify(!runId(reg(Builtin.toolCommands(toolWords(), toolState({canHibernate: false}), toolAct(), refuses)), "sys.hibernate"));
    }

    function test_cities() {
        const r = reg(Builtin.toolCommands(toolWords(), toolState(), toolAct(), refuses));
        for (const q of ["world clock", "fuseaux horaires", "other cities"])
            verify(Commands.match(r, q)[0].cmd.id === "sys.cities" && Commands.ordered(Commands.match(r, q)[0].cmd, q, false), q);
        verify(!Commands.ordered(Commands.find(r, "sys.cities"), "time", false) && !Commands.ordered(Commands.find(r, "sys.cities"), "heure", false));
        verify(runId(r, "sys.cities"));
        compare(calls, ["cities"]);
    }

    // The trackpad: naming it never turns it off, asking for it does; only where there is one.
    function test_trackpad() {
        const on = reg(Builtin.toolCommands(toolWords(), toolState(), toolAct(), refuses));
        verify(!Commands.ordered(Commands.find(on, "set.trackpad"), "trackpad", false) && Commands.ordered(Commands.find(on, "set.trackpad"), "couper le pavé tactile", true));
        runId(on, "set.trackpad");
        const off = reg(Builtin.toolCommands(toolWords(), toolState({trackpad: {present: true, off: true}}), toolAct(), refuses));
        compare(Commands.find(off, "set.trackpad").title, "Turn Trackpad On");
        verify(Commands.ordered(Commands.match(off, "touchpad")[0].cmd, "touchpad", false), "off, one word brings it back");
        runId(off, "set.trackpad");
        compare(calls, ["trackpad:true", "trackpad:false"]);
        verify(!runId(reg(Builtin.toolCommands(toolWords(), toolState({trackpad: {present: false, off: false}}), toolAct(), refuses)), "set.trackpad"));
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
    // "heure" and "demain" are words of the timed rows' titles and ask for no Calm (audit S1-27); Calm's own words do.
    function test_timeWordsDoNotTurnCalmOn() {
        const fr = {calmTurnOn: "Activer Calme", calmHour: "Calme pendant 1 heure", calmTomorrow: "Calme jusqu’à demain", calmName: "calme", calmWords: ["silencieux", "ne pas déranger"]};
        const r = reg(Builtin.toggleCommands(words(fr), togState(), togAct(), refuses));
        const ordered = q => Commands.match(r, q).filter(h => Commands.ordered(h.cmd, q, false)).map(h => h.cmd.id);
        compare(ordered("heure"), []);
        compare(ordered("1 heure"), []);
        compare(ordered("demain"), []);
        verify(Commands.match(r, "heure").length > 0, "the row is still listed");
        compare(ordered("calme 1 heure"), ["set.calm.hour"]);
        compare(ordered("silence demain")[0], "set.calm.tomorrow");
        compare(ordered("calme")[0], "set.calm");
    }

    // Emoji & Characters is found by its everyday names (audit A13-05).
    function test_emojiIsFound() {
        const r = reg(Builtin.systemCommands(words(), sysState(), sysAct(), refuses));
        for (const q of ["emoji", "émoji", "emojis", "smiley", "symbole", "symbol", "caractères spéciaux", "accents"])
            compare(Commands.match(r, q)[0].cmd.id, "sys.emoji", q);
    }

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
        for (const id of ["set.wifi", "set.bluetooth", "set.airplane", "set.calm", "set.calm.hour", "set.calm.tomorrow", "set.nightlight"])
            runId(r, id);
        compare(calls, ["wifi:false", "bluetooth:true", "airplane:true", "calm:true", "calmFor:hour", "calmFor:tomorrow", "nightLight:true"]);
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

    function test_allIdsAreValidAndDistinct() {
        const all = Builtin.systemCommands(words(), sysState(), sysAct(), refuses)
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
