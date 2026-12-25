import QtQuick
import QtTest
import Grassfield.Ui
import "../../ui/Grassfield/Ui/TypeAhead.js" as TypeAhead

// Type to select (the finish plan of 2026-12-12, J5; docs/design-system.md section 8): the shared helper of the menus, the lists
// and Files. The menus' use is in tst_popupmenu.qml, Files' in tst_filesnav.qml; the lists' wiring is checked below.
TestCase {
    name: "TypeAhead"

    function test_extendWithinTheDelayAndStartAfterAPause() {
        compare(TypeAhead.extend("", "a", 0, 1000), "a");
        compare(TypeAhead.extend("a", "l", 200, 1000), "al");
        compare(TypeAhead.extend("al", "b", 1500, 1000), "b", "a pause starts a new prefix");
        compare(TypeAhead.extend(null, "x", 0, 1000), "x");
    }

    function test_whatStartsATypeAhead() {
        verify(TypeAhead.accepts("a", false, false));
        verify(TypeAhead.accepts("É", false, false), "any letter");
        verify(!TypeAhead.accepts("a", true, false), "Ctrl, Alt or Super held: a shortcut");
        verify(!TypeAhead.accepts("", false, false), "a key without text (an arrow)");
        verify(!TypeAhead.accepts("\r", false, false), "Return");
        verify(!TypeAhead.accepts("\u001b", false, false), "Esc");
        verify(!TypeAhead.accepts(" ", false, false), "Space alone keeps its meaning");
        verify(TypeAhead.accepts(" ", false, true), "Space inside a prefix being typed");
    }

    function test_findThePrefix() {
        const rows = ["Copy", "Cut", null, "Paste", "Paste and Match Style", "Select All"];
        compare(TypeAhead.find(rows, "p", -1), 3);
        compare(TypeAhead.find(rows, "pa", 3), 3, "a longer prefix keeps the row while it matches");
        compare(TypeAhead.find(rows, "paste a", 3), 4);
        compare(TypeAhead.find(rows, "SEL", 0), 5, "any case");
        compare(TypeAhead.find(rows, "z", 0), -1);
        compare(TypeAhead.find(rows, "", 0), -1);
        compare(TypeAhead.find([], "a", -1), -1);
    }

    function test_aRepeatedLetterStepsThroughItsRows() {
        const rows = ["Copy", "Cut", null, "Paste"];
        compare(TypeAhead.find(rows, "c", -1), 0);
        compare(TypeAhead.find(rows, "c", 0), 1, "a fresh letter starts after the selection");
        compare(TypeAhead.find(rows, "cc", 0), 1, "the same letter twice: the next row with it");
        compare(TypeAhead.find(rows, "ccc", 1), 0, "and it wraps");
        compare(TypeAhead.find(rows, "co", 0), 0);
    }

    // Without its accents a word finds its row, as in Search and Settings' search (ADR-0080): in a menu or a list, and in Files, which
    // looks for the same needle (FolderModel::findPrefix, tst_foldersearch in tests/unit/files).
    function test_accentsDoNotMatter() {
        const rows = ["Économies.ods", "Égypte", "Espagne", "États-Unis", "Œuvres"];
        compare(TypeAhead.find(rows, "ec", -1), 0);
        compare(TypeAhead.find(rows, "eg", -1), 1);
        compare(TypeAhead.find(rows, "et", -1), 3);
        compare(TypeAhead.find(rows, "É", 0), 1, "an accent typed finds the letter too");
        compare(TypeAhead.find(rows, "e", 1), 2, "one letter steps through them all");
        compare(TypeAhead.find(rows, "oe", -1), 4);
    }

    function test_aSpaceStaysInThePrefix() {
        const rows = ["A", "A b", "Ac"];
        compare(TypeAhead.needle("A "), "a ");
        verify(!TypeAhead.stepping("a "), "a letter and a space are a prefix, not a letter typed again");
        verify(TypeAhead.stepping("r") && TypeAhead.stepping("rr") && !TypeAhead.stepping("ra"));
        compare(TypeAhead.find(rows, "a ", 0), 1);
    }

    function test_rowsThatCannotBeSelectedAreSkipped() {
        compare(TypeAhead.find([null, undefined, "Alpha"], "a", -1), 2);
        compare(TypeAhead.find([null, null], "a", -1), -1);
    }

    // The host's keystroke: a state carried from key to key, the prefix built within the delay, a new one after a pause.
    function test_keyCarriesTheState() {
        const rows = ["Bluetooth", "Battery", "Calm", "Displays"];
        let t = TypeAhead.key(null, "b", false, rows, -1, 1000, 1000);
        compare([t.taken, t.index, t.buffer], [true, 0, "b"]);
        t = TypeAhead.key(t, "a", false, rows, t.index, 1200, 1000);
        compare([t.index, t.buffer], [1, "ba"], "within the delay: one prefix");
        t = TypeAhead.key(t, "d", false, rows, t.index, 2500, 1000);
        compare([t.index, t.buffer], [3, "d"], "after a pause: a new prefix");
        t = TypeAhead.key(t, "z", false, rows, 3, 2600, 1000);
        compare([t.taken, t.index], [true, -1], "no row: taken, the selection stays with the host");
        const arrow = TypeAhead.key(t, "", false, rows, 3, 2700, 1000);
        compare([arrow.taken, arrow.buffer], [false, "dz"], "not a type-ahead key: the state is kept");
        compare(TypeAhead.key(t, " ", false, rows, 3, 2700, 1000).taken, true, "Space inside a prefix");
        compare(TypeAhead.key(t, " ", false, rows, 3, 9000, 1000).taken, false, "Space after a pause is the host's");
    }

    function source(path: string): string {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        return xhr.responseText;
    }

    // Where keyboard navigation exists, typing selects: Settings' sidebar and its two selectable lists, Files' views (every view
    // goes through BrowserTab.handleViewKey), the shared menus; each on the one reset delay.
    function test_theHostsTypeToSelect() {
        for (const f of ["apps/settings/qml/Main.qml", "apps/settings/qml/LoginItemsPage.qml", "apps/settings/qml/PrivacyCategoryPage.qml"]) {
            const src = source(f);
            verify(src.indexOf("TypeAhead.key(typeState, event.text, chord, ") > 0, f);
            verify(src.indexOf("Tokens.controlTypeAheadResetMs") > 0, f + ": the one delay");
        }
        verify(source("apps/files/qml/BrowserTab.qml").indexOf("TypeAhead.extend(root.typeBuffer, text, now - root.typeTime, Tokens.filesTypeaheadResetMs)") > 0);
        for (const view of ["FileList.qml", "IconView.qml", "ColumnView.qml", "GalleryView.qml"])
            verify(source("apps/files/qml/" + view).indexOf("root.tab.handleViewKey(event") >= 0 || source("apps/files/qml/" + view).indexOf("tab.handleViewKey(event") >= 0, view);
        verify(source("ui/Grassfield/Ui/PopupMenu.qml").indexOf("TypeAhead.key(root.typeState") > 0, "the shared menus");
        compare(Tokens.filesTypeaheadResetMs, Tokens.controlTypeAheadResetMs);
    }
}
