import QtQuick
import QtTest
import "../../shell/search/Commands.js" as Commands

// The command catalogue of Search (ADR-0067 P1/P2): schema, ids, duplicates, keywords en/fr, the five system commands
// as before, and the dispatch by id (every run goes through Commands.run and reaches the function the UI already calls).
TestCase {
    name: "SearchCommands"

    property var calls: []

    readonly property var words: ({
            subtitle: "System command",
            lock: "Lock Screen", lockWord: "lock", sleep: "Sleep", sleepWord: "suspend", restart: "Restart", restartWord: "reboot",
            shutdown: "Shut Down", shutdownWord: "power off", shutdownWord2: "poweroff",
            logout: "Log Out", logoutWord: "sign out", logoutWord2: "log off"
        })
    readonly property var wordsFr: ({
            subtitle: "Commande système",
            lock: "Verrouiller l’écran", lockWord: "verrouiller", sleep: "Suspendre", sleepWord: "veille", restart: "Redémarrer", restartWord: "relancer",
            shutdown: "Éteindre", shutdownWord: "arrêter", shutdownWord2: "extinction",
            logout: "Fermer la session", logoutWord: "déconnexion", logoutWord2: "quitter"
        })

    function acts() {
        const mk = id => () => calls.push(id);
        return {lock: mk("lock"), sleep: mk("sleep"), restart: mk("restart"), shutdown: mk("shutdown"), logout: mk("logout")};
    }

    function reg(t, lockOn) {
        return Commands.build([Commands.systemCommands(t || words, acts(), lockOn !== false)]);
    }

    function ids(r, q) {
        return Commands.match(r, q).map(h => h.cmd.id);
    }

    function init() {
        calls = [];
    }

    function entry(id) {
        return {id: id, title: "T", keywords: [], run: () => {}};
    }

    function test_idRule() {
        for (const ok of ["a", "sys.lock", "win.tile.left-half", "script.0a1b", "set.wifi"])
            verify(Commands.validId(ok), ok);
        for (const bad of ["", "Sys.lock", "1abc", "-a", ".a", "a b", "a_b", "a".repeat(65), "é", 5, null])
            verify(!Commands.validId(bad), String(bad));
        verify(Commands.validId("a".repeat(64)));
    }

    function test_schema() {
        compare(Commands.validate(entry("a.b")), "");
        compare(Commands.validate(null), "not an object");
        compare(Commands.validate({title: "T", run: () => {}}), "bad id");
        compare(Commands.validate({id: "a", title: " ", run: () => {}}), "empty title");
        compare(Commands.validate({id: "a", title: "T"}), "run must be a function");
        compare(Commands.validate({id: "a", title: "T", run: () => {}, keywords: "x"}), "keywords must be strings");
        compare(Commands.validate({id: "a", title: "T", run: () => {}, keywords: [1]}), "keywords must be strings");
        compare(Commands.validate({id: "a", title: "T", run: () => {}, kind: "nope"}), "unknown kind");
        compare(Commands.validate({id: "a", title: "T", run: () => {}, available: "yes"}), "available must be a boolean or a function");
        compare(Commands.validate({id: "a", title: "T", run: () => {}, args: {}}), "args must be a list");
    }

    function test_duplicateIdsRefused() {
        const r = Commands.build([[entry("a.x"), entry("a.y")], () => [entry("a.x"), entry("Bad")]]);
        compare(r.entries.map(e => e.id), ["a.x", "a.y"]);
        compare(r.errors, ["a.x: duplicate id", "Bad: bad id"]);
        verify(Commands.find(r, "a.y") !== null);
        compare(Commands.find(r, "Bad"), null);
        compare(Commands.find(r, "toString"), null);
    }

    function test_systemRowsAsBefore() {
        const r = reg();
        compare(r.errors, []);
        compare(r.entries.map(e => e.id), ["sys.lock", "sys.sleep", "sys.restart", "sys.shutdown", "sys.logout"]);
        compare(r.entries.map(e => e.title), ["Lock Screen", "Sleep", "Restart", "Shut Down", "Log Out"]);
        compare(r.entries.map(e => e.glyph), ["lock", "moon", "power", "power", "person"]);
        verify(r.entries.every(e => e.subtitle === "System command" && e.kind === "system" && e.provider === "system"));
    }

    function test_matchLikeBefore() {
        const r = reg();
        compare(ids(r, "lock"), ["sys.lock"]);
        compare(ids(r, "sle"), ["sys.sleep"]);
        compare(ids(r, "reboot"), ["sys.restart"]);
        compare(ids(r, "power off"), ["sys.shutdown"]);
        compare(ids(r, "poweroff"), ["sys.shutdown"]);
        compare(ids(r, "sign out"), ["sys.logout"]);
        compare(ids(r, "log"), ["sys.logout"]);
        compare(ids(r, "zzzz"), []);
        // Title beats keyword; a keyword hit is worth 80 % of its text score.
        const a = Commands.match(r, "shut");
        compare(a[0].cmd.id, "sys.shutdown");
        verify(a[0].score >= 50);
        verify(Commands.match(r, "reboot")[0].score < Commands.match(r, "restart")[0].score);
    }

    function test_frenchKeywordsAndEnglishKept() {
        const fr = reg(wordsFr);
        compare(ids(fr, "verrouiller"), ["sys.lock"]);
        compare(ids(fr, "Éteindre"), ["sys.shutdown"]);
        compare(ids(fr, "eteindre"), ["sys.shutdown"]);
        compare(ids(fr, "lock"), ["sys.lock"], "the English words answer in every language (command-palette.md § 3.4)");
        // keywordsEn keeps the English words next to the translated ones.
        const e = entry("sys.lock");
        e.title = "Verrouiller l’écran";
        e.keywords = ["verrouiller"];
        e.keywordsEn = ["lock"];
        const r = Commands.build([[e]]);
        compare(ids(r, "lock"), ["sys.lock"]);
        compare(ids(r, "verrou"), ["sys.lock"]);
    }

    // The everyday words of the five commands, in both languages (audit S1-26): one word too many must not lose the command.
    function test_everydayWords() {
        const said = {
            "sys.sleep": ["mettre en veille", "mise en veille", "mettre l'ordinateur en veille", "mettre le PC en veille", "dormir", "sleep", "go to sleep", "suspend"],
            "sys.shutdown": ["éteindre l'ordinateur", "éteindre le pc", "éteindre mon ordinateur", "arrêter l’ordinateur", "arrêter le pc", "shut down", "shutdown", "turn off the computer"],
            "sys.logout": ["se déconnecter", "me déconnecter", "quitter la session", "fermer la session", "log out", "logout", "sign out"],
            "sys.restart": ["redémarrer le pc", "redémarrer l'ordinateur", "relancer l'ordinateur", "reboot", "restart the computer"],
            "sys.lock": ["verrouiller", "verrouiller l'écran", "verrouiller l'ordinateur", "verrouiller la session", "lock screen", "lock"]
        };
        for (const t of [words, wordsFr]) {
            const r = reg(t);
            for (const id in said) {
                for (const q of said[id]) {
                    const hits = Commands.match(r, q);
                    verify(hits.length > 0, q);
                    compare(hits[0].cmd.id, id, q);
                    verify(!hits[0].typo, q);
                    verify(Commands.ordered(hits[0].cmd, q, false), q + " asks for it");
                }
            }
        }
    }

    // A noun is not an order: the thing's name alone lists the commands, and none of them is the row Return runs.
    function test_nounsAreNotOrders() {
        const r = reg(wordsFr);
        for (const q of ["ordinateur", "pc", "session", "écran", "veille", "computer"])
            verify(Commands.match(r, q).every(h => !Commands.ordered(h.cmd, q, false)), q);
        verify(Commands.ordered(Commands.find(r, "sys.lock"), "verr", false), "a word on its way");
        verify(Commands.ordered(Commands.find(r, "sys.lock"), "verouiller", false), "a forgiven slip");
        // An entry that cuts what it names asks for a verb; one with no words of its own is always an answer.
        const cut = entry("a.cut");
        cut.cuts = true;
        verify(!Commands.ordered(cut, "wifi", false) && Commands.ordered(cut, "couper le wifi", true));
        verify(Commands.ordered(entry("a.plain"), "x", false));
        compare(Commands.validate(Object.assign(entry("a.own"), {own: "x"})), "own must be strings");
    }

    function test_availability() {
        compare(ids(reg(words, false), "lock"), []);
        compare(Commands.run(reg(words, false), "sys.lock"), false);
        let on = false;
        const e = entry("a.cond");
        e.title = "Conditional";
        e.available = () => on;
        const r = Commands.build([[e]]);
        compare(ids(r, "conditional"), []);
        on = true;
        compare(ids(r, "conditional"), ["a.cond"]);
    }

    function test_dispatchTable() {
        const r = reg();
        for (const [id, call] of [["sys.lock", "lock"], ["sys.sleep", "sleep"], ["sys.restart", "restart"], ["sys.shutdown", "shutdown"], ["sys.logout", "logout"]]) {
            calls = [];
            verify(Commands.run(r, id, [], "row"), id);
            compare(calls, [call]);
        }
    }

    function test_unknownIdRunsNothing() {
        const r = reg();
        compare(Commands.run(r, "lock"), false);
        compare(Commands.run(r, "sys.nope"), false);
        compare(Commands.run(r, ""), false);
        compare(Commands.run(r, undefined), false);
        compare(calls, []);
    }

    function test_runPassesArgsAndOrigin() {
        let seen = null;
        const e = entry("a.args");
        e.run = (args, origin) => {
            seen = [args, origin];
        };
        const r = Commands.build([[e]]);
        verify(Commands.run(r, "a.args", ["x"], "hotkey"));
        compare(seen, [["x"], "hotkey"]);
        verify(Commands.run(r, "a.args"));
        compare(seen, [[], "row"]);
    }

    // The entry's own actions (the Actions panel) go through the same gate as Run.
    function test_runActionGate() {
        const seen = [];
        let on = true;
        const e = entry("a.acts");
        e.available = () => on;
        e.actions = [
            {id: "edit", title: "Edit", run: (args, origin) => seen.push("edit:" + origin)},
            {id: "off", title: "Off", enabled: false, run: () => seen.push("off")},
            {id: "norun", title: "No run"}
        ];
        const r = Commands.build([[e, entry("a.plain")]]);
        verify(Commands.runAction(r, "a.acts", "edit", "row"));
        compare(seen, ["edit:row"]);
        verify(!Commands.runAction(r, "a.acts", "off"), "a disabled action");
        verify(!Commands.runAction(r, "a.acts", "norun"), "no run function");
        verify(!Commands.runAction(r, "a.acts", "nope"), "unknown action");
        verify(!Commands.runAction(r, "a.nope", "edit"), "unknown entry");
        verify(!Commands.runAction(r, "a.plain", "edit"), "an entry without actions");
        on = false;
        verify(!Commands.runAction(r, "a.acts", "edit", "row"), "the entry became unavailable");
        compare(seen, ["edit:row"], "nothing ran");
    }

    // The Help's pages in Search: what asks for one, what only holds its words.
    readonly property var guide: [
        {id: "start", icon: "book", title: "Premiers pas", words: "aide, guide, débuter, Dock"},
        {id: "windows", icon: "capture-window", title: "Fenêtres", words: "fenêtre, moitié, partager l’écran, fermer, plein écran"},
        {id: "overview", icon: "overview", title: "Vue d’ensemble et bureaux", words: "bureau, geste, trois doigts"},
        {id: "problem", icon: "book", title: "Signaler un problème", words: "problème, plantage, arrêter une app"}
    ]

    function test_helpPages_data() {
        return [
            {tag: "aide", pages: ["start"], asked: true},
            {tag: "Help", pages: ["start"], asked: true},
            {tag: "aid", pages: ["start"], asked: false},
            {tag: "aide fenêtres", pages: ["windows"], asked: true},
            {tag: "comment partager l'écran", pages: ["windows"], asked: true},
            {tag: "comment faire pour arrêter une app", pages: ["problem"], asked: true},
            {tag: "trois doigts", pages: ["overview"], asked: false},
            {tag: "fenetre", pages: ["windows"], asked: false},
            {tag: "comment", pages: []},
            {tag: "guide utilisateur", pages: []},
            {tag: "trois doigst", pages: []},
            {tag: "", pages: []}
        ];
    }
    function test_helpPages(d) {
        const hits = Commands.helpPages(guide, d.tag, {help: "Aide"});
        compare(hits.map(h => h.page), d.pages);
        for (const h of hits) {
            compare(h.asked, d.asked);
            verify(h.score > 0 && h.icon !== "" && h.title !== "" && h.subtitle !== "" && h.title !== h.subtitle);
        }
        compare(Commands.helpPages([], d.tag, {help: "Aide"}), []);
    }
}
