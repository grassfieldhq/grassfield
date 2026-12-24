import QtQuick
import QtTest
import Grassfield.Ui
import "../../shell/search/Commands.js" as Commands
import "../../shell/search/BuiltinCommands.js" as Builtin
import "../../shell/search/Ranking.js" as Ranking
import "../../shell/search/Filters.js" as Filters

// The Settings pages in Search (REQ-SRCH-PRV-d1), read by the shared matcher (tst_searchindex), beside the commands and the apps:
// what a bare noun, a verb and a typo give (usage audit of 2026-12-24, T3). The whole controller: tests/shell/search_answers.
TestCase {
    name: "SearchSettings"

    function toggles(wifiOn) {
        const fmt = {arg: x => x};
        const words = {stateOn: "On", stateOff: "Off", stateOnUntil: fmt, calmName: "calme", calmWords: [],
            wifiTurnOn: "Activer le Wi-Fi", wifiTurnOff: "Désactiver le Wi-Fi", wifiWords: ["wifi", "sans fil", "réseau"],
            bluetoothTurnOn: "Activer Bluetooth", bluetoothTurnOff: "Désactiver Bluetooth", bluetoothWords: ["bluetooth"],
            airplaneTurnOn: "Activer le mode avion", airplaneTurnOff: "Désactiver le mode avion", airplaneWords: ["mode avion"],
            calmTurnOn: "Activer Calme", calmTurnOff: "Désactiver Calme", calmHour: "Calme pendant 1 heure", calmTomorrow: "Calme jusqu’à demain",
            nightLightTurnOn: "Activer", nightLightTurnOff: "Désactiver", nightLightWords: []};
        const state = {wifi: {available: true, on: wifiOn}, bluetooth: {available: true, on: true}, airplane: {available: true, on: false},
            calm: {available: true, on: false, until: 0, untilText: ""}, nightLight: {available: false, on: false}};
        return Commands.build([Builtin.toggleCommands(words, state, {}, () => false)]);
    }

    // A toggle that would turn its thing off says so; Airplane Mode cuts when it is turned on.
    function test_whatCuts() {
        const on = toggles(true), off = toggles(false);
        compare(Commands.find(on, "set.wifi").cuts, true);
        compare(Commands.find(off, "set.wifi").cuts, false);
        compare(Commands.find(on, "set.bluetooth").cuts, true);
        compare(Commands.find(on, "set.airplane").cuts, true);
        compare(Commands.find(on, "set.calm").cuts, false);
    }

    // The verbs of what the toggle would do now find it, in both languages.
    function test_verbsFindTheToggle() {
        for (const q of ["couper le wifi", "désactiver le wi-fi", "turn wifi off", "disable wifi", "eteindre wifi", "wifi off"]) {
            verify(SearchIndex.asksForAction(q), q);
            compare(Commands.match(toggles(true), q)[0].cmd.id, "set.wifi", q);
        }
        compare(Commands.match(toggles(false), "allumer le wifi")[0].cmd.id, "set.wifi");
        compare(Commands.match(toggles(false), "couper le wifi"), [], "nothing to cut");
    }

    // One slip finds an app when nothing answers as typed.
    function test_appTypos() {
        const apps = [{id: "firefox", name: "Firefox"}, {id: "files", name: "Fichiers"}];
        compare(Ranking.rankTypos(apps, "fierfox", SearchIndex, 8).map(a => a.app.id), ["firefox"]);
        compare(Ranking.rankTypos(apps, "ficheirs", SearchIndex, 8).map(a => a.app.id), ["files"]);
        compare(Ranking.rankTypos(apps, "zzzz", SearchIndex, 8), []);
    }

    function test_settingsChip() {
        const g = [{id: "settings", title: "Settings", items: [{kind: "setting", key: "setting:sound"}]},
                   {id: "apps", title: "Applications", items: [{kind: "app", key: "app:a"}]}];
        compare(Filters.chipsOf(g), ["apps", "settings"]);
        const only = Filters.apply(g, "settings", "Settings");
        compare(only.length, 1);
        compare(only[0].items.map(i => i.key), ["setting:sound"]);
    }
}
