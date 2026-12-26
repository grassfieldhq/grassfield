import QtQuick
import QtTest
import Grassfield.Ui

// The detail pane of Search (ADR-0067 P11): the text is plain, it scrolls inside the pane once it is long, the wait shows the
// horizon line with its words, a failure is an alert in words, and the buttons say their action's id, by the pointer, with the
// ring where Search puts it. `detailpane` holds the view alone: its folder has a type that needs Quickshell, which no unit test has.
Item {
    id: scene
    width: 500
    height: 700

    Loader {
        id: loader
        Component.onCompleted: setSource("detailpane/DetailPane.qml", {width: 440, minHeight: 160, maxHeight: 400})
    }

    Binding {
        target: loader.item
        property: "height"
        value: (loader.item as Item)?.implicitHeight ?? 0
    }

    SignalSpy {
        id: actions
        target: loader.item
        signalName: "actionTriggered"
    }

    TestCase {
        name: "DetailPane"
        when: windowShown

        readonly property var pane: loader.item // `var`: its properties are DetailPane's
        readonly property var both: [{id: "copy", text: "Copy"}, {id: "other", text: "Other"}]

        function show(more) {
            pane.level = Object.assign({id: "a", title: "Title", subtitle: "", text: "Text", state: "done", message: "", actions: both}, more || {});
        }

        function init() {
            actions.clear();
            pane.ringed = -1;
            pane.copied = false;
            show();
        }

        function test_plainText() {
            const mark = "<b>bold</b> [link](https://example.org) <img src='file:///etc/passwd'>";
            show({text: mark, title: "<i>t</i>", subtitle: "<u>s</u>", message: "<s>m</s>"});
            for (const name of ["detailText", "detailTitle", "detailSubtitle", "detailMessage"])
                compare(findChild(pane, name).textFormat, Text.PlainText, name);
            compare(findChild(pane, "detailText").text, mark);
        }

        function test_emptyLinesTakeNoRoom() {
            verify(!findChild(pane, "detailSubtitle").visible);
            verify(!findChild(pane, "detailMessage").visible);
            show({subtitle: "On this computer", message: "Stopped", text: ""});
            verify(findChild(pane, "detailSubtitle").visible);
            verify(findChild(pane, "detailMessage").visible);
            verify(!findChild(pane, "detailText").visible);
        }

        // Every button stays in the view, in its order, whatever its width.
        function test_buttonsInside() {
            const inside = () => {
                let end = -1;
                for (let i = 0; i < 3; i++) {
                    const b = findChild(pane, "detailAction" + i), at = b.mapToItem(pane, 0, 0);
                    if (at.x < Tokens.searchFieldInset - 0.5 || at.x + b.width > pane.width - Tokens.searchFieldInset + 0.5 || at.y + b.height > pane.height || at.y * 10000 + at.x <= end)
                        return false;
                    end = at.y * 10000 + at.x;
                }
                return true;
            };
            show({actions: [{id: "a", text: "Expliquer"}, {id: "b", text: "Résumer"}, {id: "c", text: "Traduire en anglais"}]});
            tryVerify(inside);
            const one = findChild(pane, "detailAction2").mapToItem(pane, 0, 0);
            compare(findChild(pane, "detailAction0").mapToItem(pane, 0, 0).y, one.y, "on one line");
            fuzzyCompare(one.x + findChild(pane, "detailAction2").width, pane.width - Tokens.searchFieldInset, 1, "at the end of the view");
            pane.width = 260;
            tryVerify(() => findChild(pane, "detailAction2").mapToItem(pane, 0, 0).y > findChild(pane, "detailAction0").mapToItem(pane, 0, 0).y);
            tryVerify(inside, 1000, "on two when it is narrow");
            pane.width = 440;
        }

        function test_heightAndScroll() {
            const flick = findChild(pane, "detailFlick");
            // The columns lay their items out at the next polish.
            tryCompare(pane, "implicitHeight", 160, 1000, "a short text: the least height");
            verify(!flick.interactive);
            show({text: "line\n".repeat(200)});
            tryCompare(pane, "implicitHeight", 400, 1000, "a long one: the most, then it scrolls");
            tryVerify(() => flick.interactive);
            pane.scrollBy("pageDown");
            verify(flick.contentY > 0);
            pane.scrollBy("end");
            compare(flick.contentY, flick.contentHeight - flick.height);
            pane.scrollBy("start");
            compare(flick.contentY, 0);
            pane.scrollBy("end");
            show({id: "b", text: "line\n".repeat(200)});
            compare(flick.contentY, 0, "another level opens at its start");
        }

        function test_growingTextKeepsItsPlace() {
            const flick = findChild(pane, "detailFlick");
            show({text: "line\n".repeat(100)});
            tryVerify(() => flick.interactive);
            pane.scrollBy("pageDown");
            const y = flick.contentY;
            verify(y > 0);
            const height = flick.contentHeight;
            show({text: "line\n".repeat(200)});
            tryVerify(() => flick.contentHeight > height);
            compare(flick.contentY, y);
        }

        function test_waiting() {
            const line = findChild(pane, "detailLine");
            verify(!line.visible);
            show({state: "waiting", text: "", message: "Waiting"});
            verify(line.visible);
            verify(line.indeterminate);
            compare(line.accessibleName, "Waiting");
            show({state: "waiting", text: "", message: ""});
            verify(line.accessibleName !== "", "never without a name");
        }

        function test_failureIsAnAlert() {
            show({state: "failed", message: "It failed"});
            compare(findChild(pane, "detailMessage").Accessible.role, Accessible.AlertMessage);
            show({message: "Stopped"});
            compare(findChild(pane, "detailMessage").Accessible.role, Accessible.StaticText);
        }

        function test_buttons() {
            const copy = findChild(pane, "detailAction0");
            const other = findChild(pane, "detailAction1");
            compare(copy.text, "Copy");
            verify(copy.primary && !other.primary, "the first one is what Return does");
            show({state: "waiting"});
            verify(!findChild(pane, "detailAction0").primary, "Return does nothing while an answer is awaited");
            show({state: "done"});
            mouseClick(other);
            compare(actions.count, 1);
            compare(actions.signalArguments[0][0], "other");
            verify(!copy.activeFocus && !other.activeFocus, "the field keeps the focus");
            pane.copied = true;
            compare(copy.text, "Copied");
            compare(other.text, "Other");
            pane.ringed = 1;
            verify(other.Accessible.focused && !copy.Accessible.focused);
            show({actions: []});
            compare(findChild(pane, "detailAction0"), null);
        }

        // What an assistive technology hears: the wait's words, then the text, or why there is none.
        function test_spoken() {
            show({state: "waiting", text: "Half", message: "Waiting"});
            compare(pane.spoken, "Title. Waiting");
            show({state: "done", text: "Whole", message: ""});
            compare(pane.spoken, "Title. Whole");
            show({state: "failed", text: "Half", message: "It failed"});
            compare(pane.spoken, "Title. It failed");
            show({text: "", message: ""});
            compare(pane.spoken, "Title");
        }

        function test_noLevel() {
            pane.level = null;
            tryCompare(pane, "implicitHeight", 160);
            compare(findChild(pane, "detailText").text, "");
        }
    }
}
