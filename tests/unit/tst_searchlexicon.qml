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
        "shell/search/Scripts.qml", "shell/search/CommandStore.qml", "shell/apps/AppsWindow.qml",
        "shell/apps/AppsController.qml", "shell/apps/AppsCell.qml", "shell/apps/AppsChip.qml"]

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
        for (const word of ["Turn Calm On", "Turn Calm Off", "Calm for 1 Hour", "Calm Until Tomorrow"])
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

    // The field is in the panel, as in Apps (UI audit of 2026-12-09, 5.7; owner decision Q-35): one Mist panel whose first row is
    // the shared SearchField (the one search field of Apps and Settings), no capsule of its own above it.
    function test_theFieldIsInThePanel() {
        const panel = source("shell/search/SearchPanel.qml");
        verify(panel.indexOf("id: capsule\n") < 0 && panel.indexOf("searchCapsule") < 0, "no separate field above the panel");
        verify(/id: panel[\s\S]*?Material \{\s*mistClass: "overlay"\s*anchors\.fill: parent\s*radius: Tokens\.searchPanelRadius[\s\S]*?SearchField \{\s*id: field/.test(panel), "the field inside the panel's Mist");
        verify(/Region \{\s*id: blur\s*item: panel\s*radius: Tokens\.searchPanelRadius/.test(panel), "one blur region for the panel");
        verify(/SearchField \{\s*id: field\s*x: Tokens\.searchFieldInset\s*y: Tokens\.searchFieldInset/.test(panel), "the panel's first row");
        verify(panel.indexOf('glyph: win.clipView ? "clipboard" : root.controller.naming ? "pin" : root.controller.askingFile ? "document" : root.controller.askingPicture ? "capture-selection" : root.controller.asking ? "capture-text" : "search"') >= 0, "the Clipboard view's symbol in the field, the one of a name being typed, and the ones of a question about a file, a picture and a text");
        verify(panel.indexOf("focusRing: false") >= 0, "the caret marks the field, which keeps the text focus");
        // Where Apps opens, on the device grid as Apps rounds its panel (UI audit of 2026-12-12, P3; PixelGrid, ADR-0073).
        verify(panel.indexOf("y: PixelGrid.snap(win.height * Tokens.searchTopFraction, PixelGrid.ratio(win, Screen.devicePixelRatio))") >= 0, "where Apps opens");
        verify(/font\.pixelSize: Tokens\.searchTitleSize/.test(panel) && /font\.pixelSize: Tokens\.searchSubtitleSize/.test(panel));
        // The field's keys are kept: the Clipboard view's, Super+4, the chips, Actions, the groups, Up and Down, Return, Esc.
        for (const part of ["ClipView.keyAction(event.key, event.modifiers, field.text === \"\", field.selectedText !== \"\")",
                "ClipView.opensView(event.key, event.modifiers, event.nativeScanCode)", "c.chipKey(actions[event.key]",
                "case \"actions\":", "c.activateSelected(ctrl);"])
            verify(panel.indexOf(part) >= 0, "the field's keys: " + part);
        // Every surface of Search is the Mist overlay class (docs/design-system.md section 4.3): the panel and the preview.
        const classes = (panel.match(/\bMaterial \{[^}]*?mistClass: "(\w+)"/g) ?? []).map(m => /mistClass: "(\w+)"/.exec(m)[1]);
        compare(classes, ["overlay", "overlay"]);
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
