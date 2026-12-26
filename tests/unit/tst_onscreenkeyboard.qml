import QtQuick
import QtTest
import "../../shell/services/OnScreenKeyboard.js" as Logic

// The keyboard on the screen (audit 2, A11-41): the session's layouts in the form squeekboard reads them.
TestCase {
    name: "OnScreenKeyboard"

    function test_sources() {
        compare(Logic.sourcesText([{layout: "fr", variant: ""}], 0), "[('xkb','fr')]");
        compare(Logic.sourcesText([{layout: "fr", variant: "bepo"}, {layout: "us", variant: ""}], -1), "[('xkb','fr+bepo'),('xkb','us')]");
        compare(Logic.sourcesText([{layout: "fr", variant: ""}, {layout: "us", variant: ""}], 1), "[('xkb','us'),('xkb','fr')]", "the one in use first");
        compare(Logic.sourcesText([], -1), "[('xkb','us')]");
        compare(Logic.sourcesText(undefined, 3), "[('xkb','us')]");
        compare(Logic.sourcesText([{layout: "fr'),('x", variant: ""}, null, {layout: "de", variant: "neo; rm"}, {layout: "cm", variant: "azerty"}], 0), "[('xkb','cm+azerty')]");
    }
}
