import QtQuick
import QtTest
import "../../shell/search/Dictation.js" as Dictation

// Dictation.js (docs/specs/command-palette.md section 3.2): when a Return in Search is the dictation tool's, not the person's.
TestCase {
    name: "SearchDictation"

    readonly property var idle: ({writing: false, endedAt: 0})

    function test_isWriting_data() {
        return ["transcribing", "streaming", " transcribing\n"].map(t => ({tag: t, text: t, writing: true})).concat(["idle", "recording", "stopped", "", "transcribing now", "{}"].map(t => ({tag: "not " + t, text: t, writing: false})));
    }

    function test_isWriting(data) {
        compare(Dictation.isWriting(data.text), data.writing);
    }

    function test_aSentence() {
        let s = idle;
        verify(!Dictation.holdsReturn(s, 1000, 300), "never dictated");
        s = Dictation.next(s, "recording", 1000);
        verify(!Dictation.holdsReturn(s, 1100, 300), "while the person speaks nothing is typed: Return is theirs");
        s = Dictation.next(s, "transcribing", 2000);
        verify(Dictation.holdsReturn(s, 2000, 300) && Dictation.holdsReturn(s, 9000, 300), "for as long as it takes");
        s = Dictation.next(s, "idle", 9000);
        verify(Dictation.holdsReturn(s, 9000, 300) && Dictation.holdsReturn(s, 9299, 300), "its last key can arrive after its file");
        verify(!Dictation.holdsReturn(s, 9300, 300));
        // A second read of the same state does not start the moment again.
        s = Dictation.next(s, "idle", 9500);
        verify(!Dictation.holdsReturn(s, 9500, 300));
    }

    function test_theClockAndTheFile() {
        const writing = Dictation.next(idle, "streaming", 5000);
        compare(Dictation.next(writing, "", 5100), writing, "an empty read changes nothing");
        verify(!Dictation.holdsReturn({writing: false, endedAt: 9000}, 100, 300), "a clock set back never holds Return");
    }
}
