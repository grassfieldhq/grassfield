pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.notifications
import qs.overlay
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
        helpPages: guide.pages
    }
    HelpPages {
        id: guide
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
        // A setting that has a place of its own is the first, by its name, then the sub-pane that holds it.
        const motion = ask("reduce motion");
        check("the setting itself is offered: " + motion.slice(0, 2), motion[0] === "setting:accessibility-motion#reduce" && search.items[0].title === "Reduce Motion");
        check("then its sub-pane", motion[1] === "setting:accessibility-motion");
        check("...each under the name of what holds it: " + search.items.slice(0, 2).map(i => i.subtitle), search.items[0].subtitle.endsWith("› Motion") && search.items[1].subtitle.endsWith("› Accessibility"));
        check("the storage page is offered", ask("storage")[0] === "setting:storage");
        check("no computer has both Battery and Energy", search.settingsPageList.filter(p => p.id === "battery" || p.id === "energy").length === 1);

        // Calm is on: its toggle would turn it off.
        Notifications.setCalm(true);
        let keys = ask("calm");
        check("the page before the toggle that cuts", keys[0] === "setting:calm" && keys.indexOf("cmd:set.calm") > 0);
        search.showSettings = false;
        keys = ask("calm");
        check("the toggle alone is listed", keys.indexOf("cmd:set.calm") >= 0);
        check("...and Return runs nothing", search.selected === -1 || search.items[search.selected].ordered !== false);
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
        // Nothing on this computer: the ways on, once the files have answered too, and none of them selected (audit A13-06).
        check("nothing for nonsense while the files are asked", ask("zzqqxx").length === 0);
        search.filesAnswered = "zzqqxx";
        keys = ask("zzqqxx");
        check("then the web, and the Store where it is", keys[keys.length - 1] === "elsewhere:web" && keys.every(k => k.startsWith("elsewhere:")));
        check("...under the words nothing answers", search.groups[0].title.indexOf("zzqqxx") > 0);
        check("...and Return opens nothing", search.selected === -1);
        search.showDocuments = false;
        check("at once without documents", ask("zzqqxy").indexOf("elsewhere:web") >= 0);
        search.showDocuments = true;

        // The key names come from one table (audit A7-16, A4-25).
        ask("12*3");
        check("a calculation names the key", search.items[0].text === "36" && search.items[0].subtitle.indexOf(search.keyNames.enter) > 0);

        // A command its words do not ask for is listed and not selected (audit S1-26, S1-27).
        keys = ask("computer");
        check("a noun runs nothing", search.selected === -1 || !search.items[search.selected].key.startsWith("cmd:sys."));
        check("the system commands understand English", ask("shut down the computer")[0] === "cmd:sys.shutdown" && search.selected === 0);

        // A document wears its own kind's icon, a folder the folder's, a picture its own look (audit A4-24).
        const pdf = search.mkPath("file", "/h/u/a.pdf", false, "1");
        const folder = search.mkPath("file", "/h/u/Dossier", true, "1");
        const photo = search.mkPath("file", "/h/u/a.JPG", false, "7");
        check("a folder is no text sheet", folder.iconSource !== "" && folder.iconSource !== search.mkPath("file", "/h/u/a.unknown-kind", false, "1").iconSource || folder.iconSource === "");
        check("a picture is shown", photo.picture === "/h/u/a.JPG" && photo.stamp === "7" && pdf.picture === "" && folder.picture === "");

        check("no script without a runner", !search.scriptRunner && search.commandRegistry.entries.every(e => e.kind !== "script"));

        // The Help: asked for, its page is the best result; its words alone, the last answer, never chosen by itself.
        keys = ask("help");
        check("help opens the Help", keys[0] === "help:start" && search.selected === 0);
        check("a question finds its page", ask("how do I split the screen")[0] === "help:windows" && search.selected === 0);
        keys = ask("three fingers");
        check("words nothing else knows find a page", keys.length === 1 && keys[0] === "help:overview" && search.selected === -1);
        check("...and nothing sends elsewhere", search.groups[0].id === "help");
        check("a page of Settings is enough", ask("wifi").every(k => !k.startsWith("help:")));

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
