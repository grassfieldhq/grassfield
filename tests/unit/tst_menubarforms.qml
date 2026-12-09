import QtQuick
import QtTest
import Grassfield.Ui

// The menu bar's forms (shell/menubar/BarButton.qml, MenuBar.qml, the bar's glyphs; docs/specs/menubar.md 6-glyphs and 6-plate;
// the UI audit of 2026-12-09, 5.1): the open item's plate is the menus' highlight shape at one margin for every item; every
// status glyph is drawn at the one size; the Wi-Fi is stroked, not filled bands; Quick Settings' glyph is not a pair of switches.
// BarButton needs the shell's services, so its source is read (as tst_visualaudit does for the bar).
TestCase {
    name: "MenuBarForms"

    function read(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl(path), false);
        xhr.send();
        return xhr.responseText;
    }

    function test_theOpenItemsPlate() {
        const src = read("../../shell/menubar/BarButton.qml");
        verify(src.length > 0);
        verify(/objectName: "barHighlight"/.test(src));
        verify(/radius: Tokens\.radiusMenu - Tokens\.menuPadding/.test(src), "the menus' highlight radius");
        verify(!/radius: height \/ 2/.test(src), "no capsule");
        verify(/x: contentBox\.x - Tokens\.menubarHighlightPad/.test(src) && /width: contentBox\.width \+ 2 \* Tokens\.menubarHighlightPad/.test(src),
            "one margin beyond the content");
        verify(!/highlightOutset/.test(src + read("../../shell/menubar/MenuBar.qml")), "no margin per item");
        compare(Tokens.menubarHighlightPad, Tokens.spacingSm);
        compare(Tokens.radiusMenu - Tokens.menuPadding, 7);
    }

    function test_oneSizeForTheStatusGlyphs() {
        const bar = read("../../shell/menubar/MenuBar.qml");
        verify(!/IconScale/.test(bar));
        const tokens = read("../../ui/tokens/tokens.json");
        verify(tokens.length > 0);
        verify(!/"wifiIconScale"|"volumeIconScale"/.test(tokens), "the scale tokens are retired");
    }

    function test_theGlyphsAreGrassfields() {
        for (const dir of ["../../branding/icons/symbolic/", "../../ui/Grassfield/Ui/icons-bar/"]) {
            const wifi = read(dir + "wifi-3.svg");
            verify(wifi.length > 0, dir);
            // Three stroked arcs (an A command each) and the dot; no filled band.
            compare((wifi.match(/<path d="M[^"]*A/g) || []).length, 3, dir + "wifi-3: three stroked arcs");
            verify(!/<path fill="#000" stroke="none"/.test(wifi), dir + "wifi-3: no filled band");
            const cc = read(dir + "control-center.svg");
            verify(cc.length > 0);
            verify(!/width="18" height="6"/.test(cc), dir + "control-center: not the pair of switches");
            verify(/<path d="M3\.5 17\.5h17"\/>/.test(cc), dir + "control-center: the slider");
        }
    }
}
