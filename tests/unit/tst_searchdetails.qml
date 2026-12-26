import QtQuick
import QtTest
import "../../shell/search/Details.js" as Details

// The detail view of Search (ADR-0067 P11): the stack of levels (push, pop, update), the text it accepts, its key map, the ring
// over its buttons and where its text scrolls.
TestCase {
    name: "SearchDetails"

    function level(id, more) {
        return Object.assign({id: id, title: "Title " + id, text: "text " + id, actions: [{id: "copy", text: "Copy"}]}, more || {});
    }

    function ids(stack) {
        return stack.map(l => l.id).join(" ");
    }

    function test_constants() {
        compare(Details.KEY.escape, Qt.Key_Escape);
        compare(Details.KEY.tab, Qt.Key_Tab);
        compare(Details.KEY.backtab, Qt.Key_Backtab);
        compare(Details.KEY.backspace, Qt.Key_Backspace);
        compare(Details.KEY.ret, Qt.Key_Return);
        compare(Details.KEY.enter, Qt.Key_Enter);
        compare(Details.KEY.home, Qt.Key_Home);
        compare(Details.KEY.end, Qt.Key_End);
        compare(Details.KEY.up, Qt.Key_Up);
        compare(Details.KEY.down, Qt.Key_Down);
        compare(Details.KEY.pageUp, Qt.Key_PageUp);
        compare(Details.KEY.pageDown, Qt.Key_PageDown);
        compare(Details.KEY.space, Qt.Key_Space);
        compare(Details.KEY.c, Qt.Key_C);
        compare(Details.SHIFT, Qt.ShiftModifier);
        compare(Details.CTRL, Qt.ControlModifier);
        compare(Details.ALT, Qt.AltModifier);
        compare(Details.META, Qt.MetaModifier);
    }

    function test_pushAndPop() {
        const one = Details.push([], level("a"));
        const two = Details.push(one, level("b"));
        compare(ids(two), "a b");
        compare(ids(one), "a", "the stack before is untouched");
        compare(Details.top(two).id, "b");
        compare(ids(Details.pop(two)), "a");
        compare(ids(Details.pop(one)), "");
        compare(ids(Details.pop([])), "");
        compare(Details.top([]), null);
        compare(Details.top(null), null);
    }

    function test_pushTheSameLevelAgain() {
        const three = Details.push(Details.push(Details.push([], level("a")), level("b")), level("c"));
        const again = Details.push(three, level("b", {text: "new"}));
        compare(ids(again), "a b", "it takes its own place and closes what covered it");
        compare(Details.top(again).text, "new");
    }

    function test_quotes() {
        const raw = {quotesTitle: "From\n the file:", quotes: [{head: "1 · Page\n3", text: "a\u200b\r\nb"}, {head: "2", text: ""}, null, {text: "c"}]};
        const one = Details.push([], level("a", raw));
        compare(one[0].quotesTitle, "From the file:");
        compare(one[0].quotes, [{head: "1 · Page 3", text: "a\nb"}, {head: "", text: "c"}]);
        compare(Details.push([], level("a"))[0].quotes, []);
        compare(Details.push([], level("a", {quotes: "x"}))[0].quotes, []);
        // The text over them grows many times a second: the same passages stay the same list.
        const two = Details.update(one, "a", {text: "more"});
        verify(two[0].quotes === one[0].quotes);
        compare(Details.update(two, "a", {quotes: []})[0].quotes, []);
    }

    function test_refusedLevels() {
        const one = Details.push([], level("a"));
        for (const bad of [null, undefined, "x", {}, {id: "x"}, {id: "", title: "T"}, {id: 3, title: "T"}, {id: "x", title: "  \n "}])
            verify(Details.push(one, bad) === one, JSON.stringify(bad) + " leaves the stack as it is");
    }

    function test_levelDefaults() {
        const l = Details.top(Details.push([], {id: "a", title: " A\n title ", state: "nope", actions: [null, {id: "copy"}, {id: "", text: "X"}, {id: "copy", text: "Copy", run: 1}]}));
        compare(l.title, "A title", "one line");
        compare(l.subtitle, "");
        compare(l.text, "");
        compare(l.message, "");
        compare(l.state, "done");
        compare(JSON.stringify(l.actions), '[{"id":"copy","text":"Copy"}]');
    }

    function test_update() {
        const two = Details.push(Details.push([], level("a", {state: "waiting"})), level("b"));
        const next = Details.update(two, "a", {text: "answer", state: "done"});
        compare(ids(next), "a b");
        compare(next[0].text, "answer");
        compare(next[0].state, "done");
        compare(next[0].title, "Title a", "what the patch does not name stays");
        compare(two[0].text, "text a", "the stack before is untouched");
        compare(Details.update(two, "a", {id: "z", title: ""})[0].id, "a", "a level keeps its id");
        compare(Details.update(two, "a", {title: ""})[0].title, "Title a", "and never loses its title");
        verify(Details.update(two, "gone", {text: "late"}) === two, "an answer for a closed level is dropped");
        verify(Details.update(two, "a", null) === two);
    }

    // A picture is a PNG held in memory, never an address that the shell would open.
    function test_picture() {
        const png = "iVBORw0KGgoAAAANSUhEUg==";
        const level = p => Details.push([], {id: "a", title: "A", picture: p})[0].picture;
        compare(level(png), png);
        for (const bad of ["", undefined, 3, "https://example.org/x.png", "file:///etc/passwd", "/9j/4AAQ", png + "\"", "x" + png, png + "\n"])
            compare(level(bad), "", String(bad));
        const kept = Details.update(Details.push([], {id: "a", title: "A", picture: png}), "a", {message: "m"})[0];
        compare(kept.picture, png, "another field changes: it stays");
        compare(Details.update([kept], "a", {picture: "https://example.org"})[0].picture, "");
    }

    function test_cleanText() {
        compare(Details.cleanText("a\r\nb\rc\n\td"), "a\nb\nc\n\td");
        compare(Details.cleanText("a\u0000b\u001b[31mc\u007f\u0085"), "ab[31mc");
        compare(Details.cleanText("pay \u202egpj.exe\u202c \u2066x\u2069"), "pay gpj.exe x", "nothing reorders what is read");
        compare(Details.cleanText("<b>é</b> 日本 👩‍🚀"), "<b>é</b> 日本 👩‍🚀", "marks are text, an emoji sequence is kept");
        compare(Details.cleanText(undefined), "");
        compare(Details.cleanText(12), "");
        compare(Details.cleanText("x".repeat(Details.MAX_TEXT + 10)).length, Details.MAX_TEXT);
        const cut = Details.cleanText("x".repeat(Details.MAX_TEXT - 1) + "👩");
        compare(cut.length, Details.MAX_TEXT - 1, "never half a character");
    }

    function test_keys_data() {
        const n = Qt.NoModifier, c = Qt.ControlModifier, s = Qt.ShiftModifier;
        // key, modifiers, field empty, field selection, ringed, action
        return [
            ["Esc goes back", Qt.Key_Escape, n, false, false, false, "back"],
            ["Esc on a button: the field first", Qt.Key_Escape, n, false, false, true, "field"],
            ["Backspace, empty field", Qt.Key_Backspace, n, true, false, false, "back"],
            ["Backspace, a query: it deletes", Qt.Key_Backspace, n, false, false, false, ""],
            ["Ctrl+Backspace belongs to the field", Qt.Key_Backspace, c, true, false, false, ""],
            ["Return: the first action", Qt.Key_Return, n, false, false, false, "primary"],
            ["Enter of the keypad", Qt.Key_Enter, Qt.KeypadModifier, false, false, false, "primary"],
            ["Return on a button", Qt.Key_Return, n, false, false, true, "press"],
            ["Space on a button", Qt.Key_Space, n, false, false, true, "press"],
            ["Space types", Qt.Key_Space, n, false, false, false, ""],
            ["Tab", Qt.Key_Tab, n, false, false, false, "next"],
            ["Shift+Tab", Qt.Key_Backtab, s, false, false, false, "previous"],
            ["Shift+Tab as Tab", Qt.Key_Tab, s, false, false, true, "previous"],
            ["Ctrl+Tab is no key of the view", Qt.Key_Tab, c, false, false, false, ""],
            ["Ctrl+C copies the text", Qt.Key_C, c, false, false, false, "copy"],
            ["Ctrl+C with a selection in the field: the field's", Qt.Key_C, c, false, true, false, ""],
            ["c types", Qt.Key_C, n, false, false, false, ""],
            ["Up", Qt.Key_Up, n, false, false, false, "up"],
            ["Down", Qt.Key_Down, n, false, false, true, "down"],
            ["Page Up", Qt.Key_PageUp, n, false, false, false, "pageUp"],
            ["Page Down", Qt.Key_PageDown, n, false, false, false, "pageDown"],
            ["Ctrl+Home", Qt.Key_Home, c, false, false, false, "start"],
            ["Ctrl+End", Qt.Key_End, c, false, false, false, "end"],
            ["Home moves the caret", Qt.Key_Home, n, false, false, false, ""],
            ["Alt+Up is no key of the view", Qt.Key_Up, Qt.AltModifier, false, false, false, ""],
            ["a letter types", Qt.Key_E, n, false, false, true, ""]
        ].map(r => ({tag: r[0], key: r[1], mods: r[2], empty: r[3], sel: r[4], ringed: r[5], want: r[6]}));
    }

    function test_keys(data) {
        compare(Details.keyAction(data.key, data.mods, data.empty, data.sel, data.ringed), data.want);
    }

    function test_stepAction() {
        compare(Details.stepAction(-1, 2, 1), 0);
        compare(Details.stepAction(0, 2, 1), 1);
        compare(Details.stepAction(1, 2, 1), -1, "past the last button: the field");
        compare(Details.stepAction(-1, 2, -1), 1);
        compare(Details.stepAction(0, 2, -1), -1);
        compare(Details.stepAction(-1, 0, 1), -1, "no button to reach");
        compare(Details.stepAction(-1, 0, -1), -1);
    }

    function test_scrollTo() {
        compare(Details.scrollTo("down", 0, 100, 300, 17), 17);
        compare(Details.scrollTo("up", 10, 100, 300, 17), 0);
        compare(Details.scrollTo("pageDown", 0, 100, 300, 17), 83, "one line stays in sight");
        compare(Details.scrollTo("pageDown", 190, 100, 300, 17), 200);
        compare(Details.scrollTo("pageUp", 200, 100, 300, 17), 117);
        compare(Details.scrollTo("start", 150, 100, 300, 17), 0);
        compare(Details.scrollTo("end", 0, 100, 300, 17), 200);
        compare(Details.scrollTo("down", 0, 100, 60, 17), 0, "a short text does not move");
        compare(Details.scrollTo("other", 40, 100, 300, 17), 40);
    }
}
