import QtQuick
import QtTest
import Grassfield.Ui
import "messages"
import "rings.js" as Rings
import "../../apps/messages/qml" as Messages

// Grassfield Messages' window (apps/messages/qml, docs/specs/messages.md) with a fake backend: what it says when there is nothing, the
// conversations by the keyboard and the pointer, sending, a message that did not leave, a new message, drafts and names. The backend's
// own logic has its gtest cases (tests/unit/messages).
TestCase {
    id: testCase
    name: "Messages"
    width: 400
    height: 300
    visible: true
    when: windowShown

    property var backend: null
    property var win: null

    Component {
        id: fakeBackend
        FakeMessagesBackend {}
    }
    Component {
        id: mainWindow
        Messages.Main {
            globalMenu: false
        }
    }

    function threadRow(key: string, title: string, read: bool): var {
        return {key: key, thread: key, title: title, text: "words of " + title, time: "09:05", read: read};
    }
    function message(key: string, more: var): var {
        return Object.assign({key: key, mine: false, from: "", text: "text " + key, time: "09:05", day: "", first: true, state: "received", pending: 0, parts: []}, more);
    }

    function init(): void {
        testCase.backend = createTemporaryObject(fakeBackend, testCase);
        testCase.backend.threads.set([testCase.threadRow("1", "Ana", true), testCase.threadRow("2", "Bo", false), testCase.threadRow("3", "Cy", true)]);
        testCase.win = createTemporaryObject(mainWindow, testCase, {backend: testCase.backend});
        verify(testCase.win !== null);
        testCase.win.requestActivate();
        tryCompare(testCase.win, "active", true);
        waitForRendering(testCase.win.contentItem);
    }

    // The window goes before the backend it reads.
    function cleanup(): void {
        testCase.win.destroy();
        tryVerify(() => !testCase.win);
    }

    function find(name: string): var {
        const item = findChild(testCase.win.contentItem, name);
        verify(item !== null, name);
        return item;
    }

    function test_why_there_is_nothing_data(): var {
        return [
            {tag: "off", action: "settings", busy: false},
            {tag: "none", action: "settings", busy: false},
            {tag: "away", action: "", busy: false},
            {tag: "cannot", action: "", busy: false},
            {tag: "closed", action: "allow", busy: false},
            {tag: "refused", action: "settings", busy: false},
            {tag: "waiting", action: "", busy: true}
        ];
    }
    function test_why_there_is_nothing(data: var): void {
        const state = testCase.find("phoneState");
        verify(!state.visible);
        testCase.backend.state = data.tag;
        verify(state.visible);
        verify(state.text !== "" && !state.text.includes("%1"), state.text);
        compare(state.busy, data.busy);
        compare(state.actionText !== "", data.action !== "");
        verify(!testCase.win.threadsList.visible, "nothing of the messages stays");
        verify(!testCase.find("messageField").visible);
        if (data.action !== "") {
            state.actionTriggered();
            compare(testCase.backend.asked, [data.action]);
        }
        // Neither Ctrl+N nor the button writes to a phone that is not there.
        keyClick(Qt.Key_N, Qt.ControlModifier);
        verify(!testCase.backend.composing);
        verify(!testCase.find("compose").enabled);
    }

    function test_conversations_by_the_keyboard(): void {
        const list = testCase.win.threadsList;
        verify(list.activeFocus, "the keyboard is on the conversations first");
        keyClick(Qt.Key_Down);
        compare(testCase.backend.thread, "1");
        keyClick(Qt.Key_Down);
        compare(testCase.backend.thread, "2");
        compare(testCase.win.title, "Bo");
        keyClick(Qt.Key_End);
        compare(testCase.backend.thread, "3");
        keyClick(Qt.Key_Home);
        compare(testCase.backend.thread, "1");
        verify(list.activeFocus);
        keyClick(Qt.Key_Return);
        verify(testCase.win.composer.editor.activeFocus, "Return goes to the field");
        keyClick(Qt.Key_F, Qt.ControlModifier);
        verify(testCase.win.searchField.activeFocus);
        keyClick(Qt.Key_B);
        compare(testCase.backend.query, "b");
    }

    // The ring round the conversation, and round the messages once the keyboard is on them: the lists cut both (VQ-075).
    function test_the_ring_is_whole(): void {
        keyClick(Qt.Key_Down);
        for (const key of [Qt.Key_Home, Qt.Key_End]) {
            keyClick(key);
            compare(Rings.wrong(testCase.win.contentItem), "");
        }
        testCase.win.messagesList.forceActiveFocus(Qt.TabFocusReason);
        compare(Rings.wrong(testCase.win.contentItem), "", "round the messages");
    }

    function test_a_row_says_what_it_is(): void {
        const list = testCase.win.threadsList;
        tryVerify(() => list.itemAtIndex(1) !== null);
        const read = list.itemAtIndex(0), unread = list.itemAtIndex(1);
        verify(unread.Accessible.name.includes("Bo") && unread.Accessible.name.includes("09:05") && unread.Accessible.name !== read.Accessible.name.replace("Ana", "Bo"), unread.Accessible.name);
        verify(findChild(unread, "unreadMark").visible && !findChild(read, "unreadMark").visible, "a line, not only a weight");
        mouseClick(unread);
        compare(testCase.backend.thread, "2");
        verify(testCase.win.composer.editor.activeFocus);
        verify(unread.Accessible.selected);
    }

    function test_return_sends_shift_return_does_not(): void {
        const composer = testCase.win.composer;
        testCase.win.openThread("1", true);
        testCase.backend.asked = [];
        const send = testCase.find("send");
        keyClick(Qt.Key_Return);
        keyClick(Qt.Key_Space);
        keyClick(Qt.Key_Return);
        compare(testCase.backend.asked, [], "nothing to say, nothing sent");
        verify(!send.enabled);
        composer.text = "";
        keyClick(Qt.Key_A);
        keyClick(Qt.Key_Return, Qt.ShiftModifier);
        keyClick(Qt.Key_B);
        compare(composer.text, "a\nb");
        verify(send.enabled);
        keyClick(Qt.Key_Return);
        compare(testCase.backend.asked, ["answer a\nb"]);
        compare(composer.text, "");
        composer.text = "c";
        mouseClick(send);
        compare(testCase.backend.asked, ["answer a\nb", "answer c"]);
        verify(composer.editor.activeFocus, "the next one can be typed");
        // Tab leaves the field.
        composer.text = "d";
        keyClick(Qt.Key_Tab);
        verify(!composer.editor.activeFocus);
        compare(composer.text, "d");
    }

    // A group on an iPhone, a company's name: no field, and the keyboard is not left in it.
    function test_a_conversation_without_an_answer(): void {
        testCase.win.openThread("1", true);
        const field = testCase.find("messageField"), mute = testCase.find("mute");
        verify(field.visible && !mute.visible);
        testCase.backend.answers = false;
        verify(!field.visible && mute.visible);
        verify(mute.Accessible.name.includes("on the phone"));
        verify(testCase.win.threadsList.activeFocus);
        keyClick(Qt.Key_Return);
        verify(testCase.win.threadsList.activeFocus);
        // A new message goes to somebody.
        testCase.win.compose();
        verify(field.visible && !mute.visible);
    }

    // The person of the conversation, with a phone whose calls come here (ADR-0111).
    function test_a_call(): void {
        const button = testCase.find("call");
        testCase.win.openThread("1", true);
        testCase.backend.callee = "+33612345678";
        verify(!button.visible);
        testCase.backend.calls = true;
        verify(button.visible);
        compare(button.accessibleName, "Call " + testCase.backend.title);
        // The row makes room for it.
        tryVerify(() => button.mapToItem(null, button.width, 0).x <= testCase.find("compose").mapToItem(null, 0, 0).x);
        testCase.backend.asked = [];
        mouseClick(button);
        compare(testCase.backend.asked, ["call +33612345678"]);
        // A group, a company's name, a new message: nobody to call.
        testCase.backend.callee = "";
        verify(!button.visible);
        testCase.backend.callee = "+33612345678";
        testCase.win.compose();
        verify(!button.visible);
    }

    function test_an_iphone_is_near(): void {
        testCase.backend.state = "away";
        const state = testCase.find("phoneState");
        verify(state.detail.includes("network"));
        testCase.backend.bluetooth = true;
        verify(state.detail.includes("Bluetooth"));
        testCase.backend.state = "ready";
        testCase.win.compose();
        verify(testCase.win.recipientField.placeholderText.includes("email"));
    }

    function test_drafts_stay_with_their_conversation(): void {
        const composer = testCase.win.composer;
        testCase.win.openThread("1", true);
        composer.text = "for Ana";
        testCase.win.openThread("2", true);
        compare(composer.text, "");
        testCase.win.openThread("1", true);
        compare(composer.text, "for Ana");
    }

    // Conversation 1 of a phone is not conversation 1 of another one, whoever changes the phone.
    function test_a_draft_stays_with_its_phone(): void {
        const composer = testCase.win.composer;
        testCase.win.openThread("1", true);
        composer.text = "for Ana";
        testCase.backend.turnTo("p2");
        compare(composer.text, "", "nothing of it stays in the field");
        testCase.win.openThread("1", true);
        compare(composer.text, "", "nor in the same conversation of another phone");
        composer.text = "for Zoe";
        testCase.backend.turnTo("p1");
        testCase.win.openThread("1", true);
        compare(composer.text, "for Ana", "and it is there again with its phone");
        testCase.win.compose();
        composer.text = "to somebody";
        testCase.backend.turnTo("p2");
        testCase.win.compose();
        compare(composer.text, "");
    }

    // The conversation of a new message opens by itself: what is typed since goes on there.
    function test_what_is_typed_goes_on_in_the_conversation_found(): void {
        const composer = testCase.win.composer;
        testCase.win.compose();
        composer.text = "and also";
        testCase.backend.found("2");
        compare(composer.text, "and also");
        testCase.win.openThread("1", true);
        compare(composer.text, "");
        testCase.win.compose();
        compare(composer.text, "", "it is no longer a new message's");
        testCase.win.openThread("2", true);
        compare(composer.text, "and also");
    }

    // A new message that did not leave says to whom it was.
    function test_a_new_message_that_did_not_leave(): void {
        testCase.win.compose();
        testCase.backend.messages.set([testCase.message("p1", {mine: true, state: "failed", pending: 7, to: "Bo"})]);
        const list = testCase.win.messagesList;
        tryVerify(() => list.itemAtIndex(0) !== null);
        verify(findChild(list.itemAtIndex(0), "writer").text.includes("Bo"));
        verify(list.itemAtIndex(0).Accessible.name.includes("Bo"));
        verify(findChild(list.itemAtIndex(0), "again").visible);
    }

    function test_the_thread(): void {
        testCase.win.openThread("1", false);
        const waiting = testCase.find("threadState");
        verify(waiting.visible && waiting.busy, "asked, nothing yet");
        testCase.backend.messages.set([
            testCase.message("p1", {mine: true, state: "failed", pending: 7}),
            testCase.message("m3", {mine: true, state: "sent", first: false}),
            testCase.message("m2", {mine: true, state: "sent"}),
            testCase.message("m1", {day: "Today", parts: [{part: "9", file: "PART", kind: "image", picture: ""}, {part: "10", file: "X", kind: "other", picture: ""}]})
        ]);
        tryVerify(() => !waiting.visible);
        const list = testCase.win.messagesList;
        tryVerify(() => list.itemAtIndex(3) !== null);
        const failed = list.itemAtIndex(0), own = list.itemAtIndex(1), theirs = list.itemAtIndex(3);
        tryVerify(() => failed.y > own.y && own.y > theirs.y, 1000, "the newest at the bottom");
        // The side says who, and the line above the run.
        const plate = findChild(own, "plate");
        fuzzyCompare(plate.x + plate.width, own.width, 1);
        compare(findChild(theirs, "plate").x, 0);
        verify(!findChild(own, "writer").visible && findChild(theirs, "writer").text.includes("Ana"));
        verify(findChild(theirs, "day").visible);
        verify(theirs.Accessible.name.includes("Ana") && theirs.Accessible.description === "text m1");
        // What did not leave.
        verify(failed.Accessible.name.length > own.Accessible.name.length, failed.Accessible.name);
        testCase.backend.asked = [];
        mouseClick(findChild(failed, "again"));
        mouseClick(findChild(failed, "discard"));
        compare(testCase.backend.asked, ["again 7", "discard 7"]);
        // On its way: the horizon line, and no button.
        testCase.backend.messages.setProperty(0, "row", testCase.message("p1", {mine: true, state: "sending", pending: 7}));
        verify(findChild(list.itemAtIndex(0), "sending").visible && !findChild(list.itemAtIndex(0), "again").visible);
    }

    // A file's plate has the outline of the words' own.
    function test_every_plate_has_an_outline_in_increase_contrast(): void {
        testCase.win.openThread("1", false);
        testCase.backend.messages.set([testCase.message("m1", {parts: [{part: "10", file: "X", kind: "video", picture: ""}]})]);
        const list = testCase.win.messagesList;
        tryVerify(() => list.itemAtIndex(0) !== null);
        const words = findChild(list.itemAtIndex(0), "plate"), file = findChild(list.itemAtIndex(0), "filePlate");
        compare([words.border.width, file.border.width], [0, 0]);
        Appearance.increaseContrast = true;
        const wide = [words.border.width, file.border.width], same = Qt.colorEqual(words.border.color, file.border.color);
        Appearance.increaseContrast = false;
        verify(wide[0] > 0 && wide[1] === wide[0] && same, wide);
    }

    function test_a_picture_and_a_file(): void {
        testCase.win.openThread("1", false);
        testCase.backend.messages.set([testCase.message("m1", {text: "", parts: [{part: "9", file: "PART", kind: "image", picture: ""}, {part: "10", file: "X", kind: "other", picture: ""}]})]);
        const list = testCase.win.messagesList;
        tryVerify(() => list.itemAtIndex(0) !== null);
        const parts = [];
        const collect = item => {
            for (const child of item.children) {
                if (child.openable !== undefined)
                    parts.push(child);
                collect(child);
            }
        };
        collect(list.itemAtIndex(0));
        compare(parts.length, 2);
        testCase.backend.asked = [];
        mouseClick(parts[1]);
        compare(testCase.backend.asked, [], "a file that is no picture stays on the phone");
        mouseClick(parts[0]);
        compare(testCase.backend.asked, ["part 9 PART"]);
        testCase.backend.fetching = "9";
        mouseClick(parts[0]);
        compare(testCase.backend.asked.length, 1, "asked once");
        verify(parts[0].Accessible.name !== "");
        testCase.backend.failed("It did not come.");
        compare(testCase.find("notice").text, "It did not come.");
        verify(testCase.find("notice").visible);
    }

    function newestEnds(list: var): real {
        const newest = list.itemAtIndex(0);
        return newest === null ? -1 : newest.mapToItem(list, 0, newest.height).y;
    }

    // The service gives a conversation a few messages at a time, and one may come while it is read: at the bottom, the newest stays whole
    // there (audit of January 2027, VQ-051); further up, what is read stays where it is.
    function test_the_newest_message_is_seen_as_it_comes(): void {
        const row = i => testCase.message("m" + i, {text: "message " + i, mine: i % 2 === 0});
        testCase.backend.openThread("1");
        // The newest is alone at first, under its day; the older ones come a few at a time and take the day along.
        testCase.backend.messages.set([testCase.message("m40", {text: "message 40", mine: true, day: "Today"})]);
        const list = testCase.find("messages");
        waitForRendering(list);
        // In each frame on the way, not only at the end: it was cut by the field for one.
        let off = 0;
        const look = () => off = Math.max(off, Math.abs(testCase.newestEnds(list) - list.height));
        testCase.win.frameSwapped.connect(look);
        testCase.backend.messages.change(0, row(40));
        for (let i = 39; i > 0; i--) {
            testCase.backend.messages.append({row: row(i)});
            if (i % 10 === 0)
                waitForRendering(list);
        }
        waitForRendering(list);
        tryVerify(() => Math.abs(testCase.newestEnds(list) - list.height) <= 1, 1000, "the newest ends at " + testCase.newestEnds(list) + ", the list at " + list.height);
        testCase.win.frameSwapped.disconnect(look);
        verify(off <= 1, "in every frame it is whole (" + off + ")");
        list.scroll(-list.height);
        waitForRendering(list);
        const read = list.itemAt(list.width / 2, list.contentY + list.height / 2);
        const at = read.mapToItem(list, 0, 0).y;
        testCase.backend.messages.insert(0, {row: row(41)});
        waitForRendering(list);
        fuzzyCompare(read.mapToItem(list, 0, 0).y, at, 1, "what is read stays");
        testCase.win.send("words");
        testCase.backend.messages.insert(0, {row: row(42)});
        tryVerify(() => Math.abs(testCase.newestEnds(list) - list.height) <= 1, 1000, "what the person sends is seen");
    }

    function test_a_new_message(): void {
        keyClick(Qt.Key_N, Qt.ControlModifier);
        verify(testCase.backend.composing);
        const to = testCase.win.recipientField, people = testCase.find("people");
        verify(to.activeFocus);
        keyClick(Qt.Key_A);
        keyClick(Qt.Key_N);
        compare(people.count, 2);
        verify(people.visible);
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Return);
        compare(to.text, "Anatole");
        verify(!people.visible);
        verify(testCase.win.composer.editor.activeFocus);
        keyClick(Qt.Key_H);
        keyClick(Qt.Key_Return);
        compare(testCase.backend.asked, ["compose", "write +33 7 34 h"]);
    }

    function test_a_new_message_to_nobody(): void {
        testCase.win.compose();
        const to = testCase.win.recipientField;
        to.text = "zz";
        keyClick(Qt.Key_Return);
        verify(testCase.find("notice").visible, "says what is missing");
        testCase.win.composer.text = "hello";
        testCase.win.composer.editor.forceActiveFocus();
        keyClick(Qt.Key_Return);
        compare(testCase.win.composer.text, "hello", "what was typed is not lost");
        verify(to.activeFocus);
    }

    function test_a_known_number_opens_its_conversation(): void {
        testCase.backend.known = {"+33 6 12": "3"};
        testCase.win.compose();
        keyClick(Qt.Key_A);
        keyClick(Qt.Key_Return);
        compare(testCase.backend.thread, "3");
        verify(!testCase.backend.composing);
        verify(testCase.win.composer.editor.activeFocus);
    }

    function test_several_phones(): void {
        verify(!testCase.find("phones").visible);
        testCase.backend.phones = [{id: "p1", name: "Pixel 9", reachable: true}, {id: "p2", name: "Old", reachable: false}];
        const phones = testCase.find("phones");
        verify(phones.visible);
        testCase.win.openThread("1", false);
        testCase.win.composer.text = "half a line";
        phones.picked("p2");
        compare(testCase.backend.phone, "p2");
        compare(testCase.win.composer.text, "", "a draft never goes to another phone");
    }
}
