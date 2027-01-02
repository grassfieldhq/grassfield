import QtQuick
import QtTest
import Grassfield.Ui
import "../../shell/overlay"

// The Help sheet's pages (A11-32; docs/specs/menubar.md, Help): each names only keys the session has, and has what a page needs.
TestCase {
    id: testCase
    name: "Help"

    HelpPages {
        id: guide
    }

    function source(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        verify(xhr.responseText.length > 0, path);
        return xhr.responseText;
    }

    function test_everyPageIsWhole() {
        const ids = guide.pages.map(p => p.id);
        compare(ids.length, 13);
        compare(new Set(ids).size, ids.length);
        for (const page of guide.pages) {
            verify(page.title.length > 0, page.id);
            verify(page.text.length >= 2 && page.text.length <= 3, page.id + ": two or three sentences groups, no wall of text");
            verify(page.words.length > 0, page.id + ": words to find it by");
            for (const t of page.text)
                verify(t.length < 260, page.id + ": " + t);
        }
        for (const id of ["start", "windows", "overview", "capture", "problem", "omarchy"])
            verify(ids.indexOf(id) >= 0, id);
    }

    // Every topic is in view without scrolling (docs/design-system.md section 12.10), with the list's own margins (HelpPanel's topics): José's
    // came after the height was set, and the last topic was cut in two (audit of January 2027, VQ-077).
    function test_theTopicsFit() {
        const panel = source("shell/overlay/HelpPanel.qml");
        verify(/topMargin: Tokens\.spacingSm\s+bottomMargin: Tokens\.spacingSm/.test(panel));
        compare(Tokens.panelHelpHeight, guide.pages.length * Tokens.sidebarRowHeight + 2 * Tokens.spacingSm);
    }

    // A page names an action by its description in the session's binds (tests/shell/key_layouts.py keeps the file): one that is renamed
    // or removed there, or has no key on a French keyboard, fails here.
    function test_theKeysAreTheSessions_data() {
        return [{tag: "us"}, {tag: "fr"}];
    }

    function test_theKeysAreTheSessions(row) {
        const binds = JSON.parse(source("tests/unit/data/binds.json"))[row.tag];
        const signs = Bindings.signs(source("config/hypr/grassfield/keysigns.lua"), [row.tag])[row.tag];
        const actions = Bindings.actions(Bindings.fromBinds(JSON.stringify(binds), signs), t => t, k => k);
        for (const page of guide.pages) {
            for (const key of page.keys) {
                verify(actions[key] !== undefined, page.id + ": " + key);
                verify(actions[key].keys.length > 0 && actions[key].title !== "", key);
            }
        }
        compare(actions["Search"].keys.join(), "Super+Space");
        verify(actions["Volume up"] === undefined, "a key named by its cap is not a shortcut to learn");
    }

    function test_theMenuOpensIt() {
        const menu = source("shell/overlay/SystemMenu.qml");
        verify(/\{id: "help", text: qsTr\("Help"\)\}/.test(menu));
        verify(/Popups\.openCentered\("help", \{\}\)/.test(menu));
        verify(/case "help":\s*return helpPanel;/.test(source("shell/overlay/Overlay.qml")));
    }

    // A row of the Grassfield menu that has keys says them, the very ones the session binds (VQ-094: Stop an App… said none).
    function test_theMenuSaysItsKeys() {
        const menu = source("shell/overlay/SystemMenu.qml");
        const bindings = source("config/hypr/grassfield/bindings.lua");
        const said = menu.match(/menuShortcut\("[^"]+", "[^"]+"/g).map(t => /"([^"]+)", "([^"]+)"/.exec(t));
        compare(said.map(m => m[1]), ["Keyboard shortcuts", "Force Quit Applications", "Lock screen"]);
        for (const m of said) {
            const sign = /^(.*) \+ slash$/.exec(m[2]);
            const call = sign ? 'bind_sign("' + sign[1] + '", { "slash" }, "' + m[1] + '"' : 'bind("' + m[2] + '", "' + m[1] + '"';
            verify(bindings.indexOf(call) >= 0, m[1] + " on " + m[2]);
        }
    }
}
