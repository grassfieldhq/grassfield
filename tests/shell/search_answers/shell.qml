pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.notifications
import qs.search
import qs.services

// What Return would run, on the REAL Search controller (scripts/dev/test.sh: `qs -p tests/shell/search_answers`, offscreen; prints
// "search-answers: PASS" or the failures). Usage audit of 2026-12-24, T3 and T7:
// - every page of Grassfield Settings is offered, found without accents or hyphens, a sub-pane under its hub's name;
// - a toggle that would turn off what the query only names is never the best result nor the selected row; a verb asks for it;
// - "fich" does not offer Show Desktop ("Afficher"), a typo answers only when nothing answers as typed;
// - no script command is listed while no runner is connected.
ShellRoot {
    id: root

    property var failures: []

    function check(name: string, ok: bool): void {
        if (!ok)
            failures.push(name);
    }

    Search {
        id: search
    }

    function ask(q: string): var {
        search.query = q;
        search.compute();
        return search.items.map(i => i.key);
    }

    function run(): void {
        search.appRecords = [{id: "org.x.Files", name: "Fichiers", genericName: "", comment: "", keywords: [], icon: "", entry: null},
            {id: "firefox", name: "Firefox", genericName: "", comment: "", keywords: [], icon: "", entry: null}];
        check("wifi finds the Wi-Fi page first", ask("wifi")[0] === "setting:wifi");
        check("...and it is the selected row", search.selected === 0);
        check("wi fi too", ask("wi fi")[0] === "setting:wifi");
        check("mode sombre finds Appearance", ask("mode sombre").indexOf("setting:appearance") >= 0);
        check("a sub-pane is offered", ask("reduce motion")[0] === "setting:accessibility-motion");
        check("...under its hub's name", search.items[0].subtitle.indexOf("›") > 0);
        check("the storage page is offered", ask("storage")[0] === "setting:storage");
        check("no computer has both Battery and Energy", search.settingsPageList.filter(p => p.id === "battery" || p.id === "energy").length === 1);

        // Calm is on: its toggle would turn it off.
        Notifications.setCalm(true);
        let keys = ask("calm");
        check("the page before the toggle that cuts", keys[0] === "setting:calm" && keys.indexOf("cmd:set.calm") > 0);
        search.showSettings = false;
        keys = ask("calm");
        check("the toggle alone is listed", keys.indexOf("cmd:set.calm") >= 0);
        check("...and Return runs nothing", search.selected === -1 || search.items[search.selected].cuts !== true);
        keys = ask("turn calm off");
        check("asked with a verb it is the best result", keys[0] === "cmd:set.calm" && search.selected === 0);
        search.showSettings = true;
        keys = ask("turn calm off");
        check("...before the page too", keys[0] === "cmd:set.calm");
        Notifications.setCalm(false);

        keys = ask("fich");
        check("fich finds Fichiers", keys[0] === "app:org.x.Files");
        check("...and no command", keys.every(k => !k.startsWith("cmd:")));
        check("a typo finds the app", ask("fierfox")[0] === "app:firefox");
        check("a typo finds the page", ask("bluetoth").indexOf("setting:bluetooth") >= 0);
        check("nothing for nonsense", ask("zzqqxx").length === 0);

        check("no script without a runner", !search.scriptRunner && search.commandRegistry.entries.every(e => e.kind !== "script"));

        // Down and Up from no selection.
        ask("sound");
        search.selected = -1;
        search.move(1);
        check("Down takes the first row", search.selected === 0);
        search.selected = -1;
        search.move(-1);
        check("Up takes the last one", search.selected === search.items.length - 1);
        check("an app that is not open is not found open", Apps.windowsOf(null).length === 0);
    }

    Timer {
        interval: 200
        running: true
        onTriggered: {
            root.run();
            if (root.failures.length === 0) {
                console.log("search-answers: PASS");
                Qt.exit(0);
            } else {
                console.log("search-answers: FAIL " + root.failures.join(", "));
                Qt.exit(1);
            }
        }
    }
}
