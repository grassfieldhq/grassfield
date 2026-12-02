import QtQuick
import QtTest
import Grassfield.Ui

// Search in Grassfield's form (lot 5: cahier des charges section 6.6, R-4.8.1, R-4.8.4, R-4.8.5, R-5.3.2; docs/design-system.md
// sections 5, 12.8 and 13; ADR-0068, which takes over ADR-0067's "Spotlight in structure and appearance"): its visible words are
// the lexicon's, its group headers are Inter 13/600 (never Fraunces: it is a list), its field has the search field's corner and
// its surfaces are Mist. Search needs Quickshell, so its strings and wiring are read as source (as tst_glassclasses does).
TestCase {
    id: tc

    name: "SearchLexicon"

    readonly property var files: ["shell/search/Search.qml", "shell/search/SearchPanel.qml", "shell/search/BuiltinCommands.qml",
        "shell/search/Scripts.qml", "shell/search/CommandStore.qml", "shell/launchpad/AppsWindow.qml",
        "shell/launchpad/AppsController.qml", "shell/launchpad/AppsCell.qml", "shell/launchpad/AppsChip.qml"]

    // Apple's words the lexicon replaces in a title or a label (R-4.8.5; docs/design-system.md section 13), and Spotlight's own
    // name for the best result. A lowercase keyword ("do not disturb", "focus") stays a search aid: someone's habit still finds the
    // row it now names in Grassfield's words.
    readonly property var replaced: ["Spotlight", "Launchpad", "Top Hit", "Do Not Disturb", "Focus", "Software Update", "Recent Items",
        "Quick Look", "Get Info", "Force Quit", "Notification Centre", "Notification Center", "Keychain", "Activity Monitor",
        "Mission Control", "Stage Manager", "Clean Up", "Liquid Glass"]

    function source(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        verify(xhr.responseText.length > 0, path);
        return xhr.responseText;
    }

    // The first argument of every qsTr / qsTranslate call of a file.
    function strings(text) {
        const out = [];
        const re = /\bqsTr\(\s*"((?:[^"\\]|\\.)*)"|\bqsTranslate\(\s*"[^"]*"\s*,\s*"((?:[^"\\]|\\.)*)"/g;
        let m;
        while ((m = re.exec(text)) !== null)
            out.push(m[1] !== undefined ? m[1] : m[2]);
        return out;
    }

    function test_noReplacedWordInATitle() {
        let count = 0;
        for (const path of tc.files) {
            for (const s of strings(source(path))) {
                count++;
                // A title or a label starts with a capital; a keyword is lower case.
                if (s.length === 0 || s[0] !== s[0].toUpperCase() || s[0] === s[0].toLowerCase())
                    continue;
                for (const word of tc.replaced)
                    verify(new RegExp("(^|\\W)" + word + "(\\W|$)").test(s) === false, path + ": \"" + s + "\" says " + word);
            }
        }
        verify(count > 100, "the strings were read: " + count);
    }

    function test_noSpotlightAnywhereVisible() {
        for (const path of tc.files) {
            for (const s of strings(source(path)))
                verify(!/spotlight|launchpad/i.test(s), path + ": " + s);
        }
    }

    function test_theLexiconsWords() {
        const search = strings(source("shell/search/Search.qml"));
        for (const word of ["Best Result", "Recents", "Calm", "Updates"])
            verify(search.indexOf(word) >= 0, "Search says " + word);
        const builtin = strings(source("shell/search/BuiltinCommands.qml"));
        for (const word of ["Turn Quiet On", "Turn Quiet Off", "Quiet for 1 Hour", "Quiet Until Tomorrow"])
            verify(builtin.indexOf(word) >= 0, "the toggles say " + word);
        // The former names stay keywords (lower case), so a habit still finds the rows.
        for (const word of ["focus", "software update", "do not disturb"])
            verify(search.indexOf(word) >= 0, "Search still finds " + word);
        verify(builtin.indexOf("do not disturb") >= 0);
    }

    function test_groupHeadersAreInterNeverFraunces() {
        const panel = source("shell/search/SearchPanel.qml");
        // R-5.3.2: Fraunces is never used in Search.
        verify(panel.indexOf("HeadingFont") < 0 && !/\bHeading \{/.test(panel), "no Fraunces in Search");
        // The header: the row's `header` role, Inter at the headline size and the title weight (13/600), a heading for a reader.
        const at = panel.indexOf("text: row.header");
        verify(at > 0, "the rows draw their group's header");
        const block = panel.slice(panel.lastIndexOf("Text {", at), panel.indexOf("}", at));
        for (const part of ["font.family: Appearance.fontFamily", "font.pixelSize: Tokens.typographyHeadlineSize",
                "font.weight: Tokens.typographyTitleWeight", "Accessible.role: Accessible.Heading", "height: row.headerSpace"])
            verify(block.indexOf(part) >= 0, "the header: " + part);
        compare(Tokens.typographyHeadlineSize, Math.round(13 * Appearance.textScale));
        compare(Tokens.typographyTitleWeight, 600);
        verify(Tokens.searchGroupHeaderHeight >= Tokens.typographyHeadlineSize * 1.2 + Tokens.spacingXs, "the header's line fits its row");
    }

    function test_theFieldHasTheSearchFieldsCorner() {
        const panel = source("shell/search/SearchPanel.qml");
        // R-4.5.1, docs/design-system.md section 12.8: the search field's corner is 26 (radius.search), not a capsule's half height.
        compare(Tokens.radiusSearch, 26);
        verify(/id: capsule[\s\S]*?Material \{[^}]*mistClass: "overlay"[^}]*radius: Tokens\.radiusSearch/.test(panel), "the field's Mist and corner");
        verify(/Region \{\s*item: capsule\s*radius: Tokens\.radiusSearch\s*\}/.test(panel), "its blur region, the same corner");
        verify(panel.indexOf("searchCapsuleHeight / 2") < 0, "no fully round field");
        // Every surface of Search is the Mist overlay class (docs/design-system.md section 4.3).
        const classes = (panel.match(/\bMaterial \{[^}]*?mistClass: "(\w+)"/g) ?? []).map(m => /mistClass: "(\w+)"/.exec(m)[1]);
        compare(classes, ["overlay", "overlay", "overlay"]);
        // The More button's ring is the shared one.
        verify(panel.indexOf("border.color: Appearance.focusRingColor") < 0, "no hand-made ring");
    }

    function test_noMacOSJustificationInTheComments() {
        // R-4.8.4: comments cite a rule or an ADR, never "as macOS does".
        const all = ["Search.qml", "SearchPanel.qml", "BuiltinCommands.qml", "BuiltinCommands.js", "KeyedRows.js", "Filters.js",
            "ClipboardView.js", "Numbers.js", "Ranking.js", "SettingsPages.js", "Units.js", "Actions.js"];
        for (const f of all)
            verify(!/macOS|Spotlight|Apple|Tahoe|Raycast's/.test(source("shell/search/" + f)), f);
    }
}
