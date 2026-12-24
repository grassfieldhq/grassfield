import QtQuick
import QtTest
import Grassfield.Ui
import "../../shell/lib/DesktopNames.js" as DesktopNames
import "../../shell/platform/Minimized.js" as Minimized

// Named desktops (cahier des charges § 6.4, R-4.8.5; ADR-0070): shell/lib/DesktopNames.js, the rules every surface shares,
// and the sources that must name a desktop through them.
TestCase {
    name: "DesktopNames"

    readonly property int max: Tokens.overviewDesktopNameMax

    function source(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl(path), false);
        xhr.send();
        return xhr.responseText;
    }

    function test_theToken() {
        compare(Tokens.overviewDesktopNameMax, 40);
        verify(Tokens.overviewDesktopNameMax > 0);
    }

    // One line of plain text: white space runs (line breaks included) become one space, control and bidirectional formatting
    // characters go, trimmed, at most `max` characters without cutting a surrogate pair.
    function test_clean() {
        compare(DesktopNames.clean("  Mail  ", max), "Mail");
        compare(DesktopNames.clean("Mail\nand\tnews", max), "Mail and news");
        compare(DesktopNames.clean("A\u2028B\u2029C", max), "A B C");
        compare(DesktopNames.clean("Pro\u202Ejets\u2066", max), "Projets");
        compare(DesktopNames.clean("Bell\u0007", max), "Bell");
        compare(DesktopNames.clean("   ", max), "");
        compare(DesktopNames.clean("", max), "");
        for (const v of [undefined, null, 3, {}, []])
            compare(DesktopNames.clean(v, max), "", String(v));
        compare(DesktopNames.clean("x".repeat(60), max).length, max);
        // A character outside the basic plane is one character, never half of one.
        const emoji = "\u{1F33F}".repeat(max + 5);
        compare([...DesktopNames.clean(emoji, max)].length, max);
        compare(DesktopNames.clean(emoji, max).length, 2 * max, "max characters of two UTF-16 units each");
        compare(DesktopNames.clean("Musique ", 7), "Musique");
    }

    function test_keys() {
        for (const k of ["1", "2", "42", "2147483647"])
            verify(DesktopNames.isDesktopKey(k), k);
        for (const k of ["0", "-1", "01", "1.5", " 1", "a", "", "2147483648", "-1337", "special:minimized"])
            verify(!DesktopNames.isDesktopKey(k), k);
        verify(!DesktopNames.isDesktopKey(3), "a number is not a key of the file");
    }

    // What the store reads back: desktop keys and clean names only, in id order, at most 64.
    function test_sanitized() {
        compare(DesktopNames.sanitized({"3": "Mail", "1": " Code ", "x": "no", "0": "no", "-2": "no", "5": "", "6": 7, "7": "  "}, max), {"1": "Code", "3": "Mail"});
        compare(Object.keys(DesktopNames.sanitized({"10": "b", "2": "a"}, max)), ["2", "10"]);
        for (const v of [undefined, null, "Mail", 3, [], ["Mail"]])
            compare(DesktopNames.sanitized(v, max), {}, String(v));
        const many = {};
        for (let i = 1; i <= 70; i++)
            many[String(i)] = "D" + i;
        const kept = DesktopNames.sanitized(many, max);
        compare(Object.keys(kept).length, 64, "at most 64 names");
        compare(kept["1"], "D1", "the lowest ids are kept");
        verify(kept["65"] === undefined);
        compare(DesktopNames.sanitized({"2": "x".repeat(99)}, max)["2"].length, max);
    }

    // The file holds a list in id order (an object keyed by the id would make the whole file unsafe to rewrite: JsonSafety.js
    // refuses numeric object keys); the shell reads it into a map.
    function test_stored() {
        compare(DesktopNames.fromStored([{id: 3, name: "Mail"}, {id: 1, name: " Code "}], max), {"1": "Code", "3": "Mail"});
        compare(DesktopNames.fromStored([{id: 3, name: "Mail"}, {id: 3, name: "Other"}], max), {"3": "Mail"}, "the first entry of an id");
        compare(DesktopNames.fromStored([{id: "3", name: "x"}, {id: 0, name: "x"}, {id: -2, name: "x"}, {id: 1.5, name: "x"}, {id: 2, name: ""},
                                          {id: 4, name: 7}, {id: 5}, null, "Mail", [6, "x"], {id: 6, name: "Six"}], max), {"6": "Six"});
        for (const v of [undefined, null, "Mail", 3, {}, {"3": "Mail"}])
            compare(DesktopNames.fromStored(v, max), {}, JSON.stringify(v) ?? String(v));
        compare(DesktopNames.toStored({"10": "b", "2": " a ", "x": "no", "4": ""}, max), [{id: 2, name: "a"}, {id: 10, name: "b"}]);
        compare(DesktopNames.toStored(null, max), []);
        const text = JSON.stringify({desktops: {names: DesktopNames.toStored({"3": "Mail"}, max)}});
        verify(!/"[0-9]+"\s*:/.test(text), "no numeric key in the file: " + text);
        compare(DesktopNames.fromStored(JSON.parse(text).desktops.names, max), {"3": "Mail"}, "a round trip");
    }

    // Renaming in place: the name follows the id; nothing, or the default label, gives the default back; the input is left alone.
    function test_renamed() {
        const before = {"1": "Code"};
        const after = DesktopNames.renamed(before, 3, "  Mail ", "Desktop 2", max);
        compare(after, {"1": "Code", "3": "Mail"});
        compare(before, {"1": "Code"}, "the map given is not changed");
        compare(DesktopNames.renamed(after, 3, "", "Desktop 2", max), {"1": "Code"}, "empty: the default back");
        compare(DesktopNames.renamed(after, 3, "   ", "Desktop 2", max), {"1": "Code"}, "blank: the default back");
        compare(DesktopNames.renamed(after, 3, "Desktop 2", "Desktop 2", max), {"1": "Code"}, "its default label: not frozen as a name");
        compare(DesktopNames.renamed(after, 3, "Desktop 5", "Desktop 2", max), {"1": "Code", "3": "Desktop 5"}, "another number is a name");
        compare(DesktopNames.renamed(after, 1, "Code", "Desktop 1", max), after, "the same name");
        compare(DesktopNames.renamed(after, 0, "Nope", "Desktop 1", max), after, "not a desktop");
        compare(DesktopNames.renamed(after, -99, "Nope", "Desktop 1", max), after, "a special workspace");
        compare(DesktopNames.renamed(null, 2, "Notes", "Desktop 2", max), {"2": "Notes"});
    }

    // A removed desktop's name goes; nothing else changes, and nothing at all when it had none (the same object: no write).
    function test_forgotten() {
        const names = {"1": "Code", "3": "Mail"};
        compare(DesktopNames.forgotten(names, 3), {"1": "Code"});
        compare(names, {"1": "Code", "3": "Mail"});
        verify(DesktopNames.forgotten(names, 2) === names, "no name: the same object");
        verify(DesktopNames.forgotten(names, 0) === names);
        verify(DesktopNames.forgotten(names, -5) === names);
    }

    // The label: the name, else "Desktop N" by position, else for a Split View desktop its pair; a name follows the id when the
    // desktops before it change (the number does not).
    function test_label() {
        const names = {"3": "Mail"};
        compare(DesktopNames.label({id: 1, number: 1, split: false}, names, "Desktop %1", ""), "Desktop 1");
        compare(DesktopNames.label({id: 3, number: 2, split: false}, names, "Desktop %1", ""), "Mail");
        compare(DesktopNames.label({id: 4, number: 3, split: false}, names, "Bureau %1", ""), "Bureau 3");
        // Desktop 1 removed: the one of id 3 is now first, still Mail; the one of id 4 now second.
        compare(DesktopNames.label({id: 3, number: 1, split: false}, names, "Desktop %1", ""), "Mail");
        compare(DesktopNames.label({id: 4, number: 2, split: false}, names, "Desktop %1", ""), "Desktop 2");
        compare(DesktopNames.label({id: 7, number: 0, split: true}, {"7": "Ignored"}, "Desktop %1", "Notes and Mail"), "Notes and Mail");
        compare(DesktopNames.label(null, names, "Desktop %1", ""), "");
        compare(DesktopNames.nameOf(names, 3), "Mail");
        compare(DesktopNames.nameOf(names, 4), "");
        compare(DesktopNames.nameOf(null, 3), "");
    }

    function test_renamable() {
        verify(DesktopNames.renamable({id: 2, number: 2, split: false}));
        verify(!DesktopNames.renamable({id: 8, number: 0, split: true}), "a Split View desktop is named after its apps");
        verify(!DesktopNames.renamable({id: 0}));
        verify(!DesktopNames.renamable({id: -98}));
        verify(!DesktopNames.renamable(null));
    }

    // Audit of 2026-12-24, U6: a named desktop stays with nothing on it. Hyprland keeps it (one persistent workspace rule a name, as one
    // Lua call), and a name that goes takes its rule with it.
    function test_namedDesktopsAreKept() {
        const call = Minimized.keptDesktopsCall([5, 3]);
        verify(call.indexOf("local want = { [3] = true, [5] = true }") > 0, call);
        verify(call.indexOf("hl.workspace_rule({ workspace = tostring(id), persistent = true })") > 0 && call.indexOf("rule:set_enabled(false)") > 0);
        verify(call.indexOf("\n") < 0, "one line");
        verify(Minimized.keptDesktopsCall([]).indexOf("local want = {  }") > 0, "no name left: the rules go");
        for (const odd of [["3"], [0], [-98], [1.5], [2147483648], ["1] = true }; os.execute('x') --"], null, "3"])
            compare(Minimized.keptDesktopsCall(odd), "", String(odd));
    }

    // Every surface names a desktop through the Desktops service, and its name stays with the desktop.
    function test_theSurfacesUseTheNames() {
        const desktops = source("../../shell/services/Desktops.qml");
        verify(desktops.indexOf('property: "keptDesktops"') >= 0 && desktops.indexOf("Object.keys(root.names).map(Number)") >= 0, "Hyprland keeps the named desktops");
        const compositor = source("../../shell/platform/Compositor.qml");
        verify(compositor.indexOf("onKeptDesktopsCallChanged: pushKeptDesktops()") >= 0 && compositor.indexOf("            root.pushKeptDesktops();") >= 0, "pushed on a change and after a reload");
        verify(source("../../shell/overview/OverviewWindow.qml").indexOf("Desktops.labelOf(desk)") >= 0, "the Overview");
        verify(source("../../shell/menubar/MenuBar.qml").indexOf("Desktops.shownLabelOn(") >= 0, "the menu bar");
        verify(source("../../shell/menubar/AppMenus.qml").indexOf("label: Desktops.labelOf(s)") >= 0, "Move to Desktop");
        verify(source("../../shell/overlay/TilingPopover.qml").indexOf("label: Desktops.labelOf(s)") >= 0, "Send to Desktop");
        verify(source("../../shell/overlay/DockMenu.qml").indexOf("Desktops.labelOf(d)") >= 0, "the Dock menu");
    }
}
