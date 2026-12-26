import QtQuick
import QtTest
import "../../shell/platform/StickyKeys.js" as Sticky

// The modifier keys Sticky Keys holds (ADR-0097): the compositor plugin's "keys-held" event and what the menu bar draws.
TestCase {
    name: "StickyKeys"

    readonly property var names: ({ctrl: "Ctrl", alt: "Alt", shift: "Maj", super: "Super", altgr: "AltGr"})

    function test_parse() {
        compare(Sticky.parse('{"v":"gfc/1","type":"keys-held","latched":["shift"],"locked":["ctrl"]}'), {latched: ["shift"], locked: ["ctrl"]});
        compare(Sticky.parse('{"v":"gfc/1","type":"keys-held","latched":[],"locked":[]}'), {latched: [], locked: []});
        compare(Sticky.parse('{"v":"gfc/1","type":"keys-held","latched":["hyper","shift","shift"],"locked":["shift",3]}'), {latched: [], locked: ["shift"]});
        for (const bad of ["", "x", "[]", "null", '{"v":"gfc/2","type":"keys-held","latched":[],"locked":[]}', '{"v":"gfc/1","type":"stages"}', '{"v":"gfc/1","type":"keys-held","latched":"shift","locked":[]}'])
            compare(Sticky.parse(bad), null, bad);
    }

    function test_items() {
        compare(Sticky.items({latched: [], locked: []}, names, "pc"), []);
        compare(Sticky.items({latched: ["super", "shift"], locked: ["ctrl"]}, names, "pc"),
            [{key: "ctrl", text: "Ctrl", locked: true}, {key: "shift", text: "Maj", locked: false}, {key: "super", text: "Super", locked: false}]);
        compare(Sticky.items({latched: ["super"], locked: []}, names, "mac"), [{key: "super", text: "⌘", locked: false}]);
    }

    // The bar shows it only while a key is held, with the lock beside a key that stays (never by colour alone), and says it.
    function test_theBar() {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../shell/menubar/MenuBar.qml"), false);
        xhr.send();
        const at = xhr.responseText.indexOf("id: heldKeysButton");
        verify(at > 0);
        const item = xhr.responseText.substring(at, xhr.responseText.indexOf("// Input menu:", at));
        verify(/visible: StickyKeys\.holding/.test(item) && /accessibleName: StickyKeys\.spoken/.test(item) && /visible: heldKey\.modelData\.locked/.test(item));
    }
}
