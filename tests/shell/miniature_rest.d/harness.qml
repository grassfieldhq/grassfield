pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.miniature

// TestScreen and ShotStub are the harness's own, staged into the miniature module (tests/shell/miniature_rest.sh): qmllint reads the
// shipped module.
// qmllint disable unqualified missing-property import

// One live miniature on a display where nothing else is drawn. Prints "miniature-rest: PASS" or the failures.
ShellRoot {
    id: root

    property var failures: []
    property bool done: false
    property int step: 0
    property int from: 0
    property int burst: 0

    function check(name: string, ok: bool): void {
        if (!ok)
            root.failures.push(name);
    }
    function finish(): void {
        if (root.done)
            return;
        root.done = true;
        console.log(root.failures.length === 0 ? "miniature-rest: PASS" : "miniature-rest: FAIL " + root.failures.join("; "));
        Qt.quit();
    }

    FloatingWindow {
        implicitWidth: 320
        implicitHeight: 200

        MiniaturePicture {
            id: picture
            anchors.fill: parent
            reading: true
            entry: ({toplevel: window, windowWidth: 800, windowHeight: 500, part: null})
        }
    }
    // The window the miniature shows.
    QtObject {
        id: window
        property string appId: ""
    }

    // The window changes at every frame, as a video.
    Timer {
        id: video
        interval: 16
        repeat: true
        onTriggered: {
            TestScreen.content++;
            TestScreen.drawn();
        }
    }

    Timer {
        id: clock
        interval: 1000
        running: true
        repeat: true
        onTriggered: {
            if (root.step === 0) {
                root.check("the first picture came", picture.shows);
                root.from = TestScreen.frames;
            } else if (root.step === 3) {
                const n = TestScreen.frames - root.from;
                root.check("frames of the display in 3 s with a window that does not change: " + n, n <= 12);
                // Two changes one after the other: the second falls just after the picture of the first.
                TestScreen.content++;
                TestScreen.drawn();
                late.start();
            } else if (root.step === 5) {
                root.check("the last change is shown: " + picture.capture.picture + " of " + TestScreen.content, picture.capture.picture === TestScreen.content);
                root.from = TestScreen.copies;
                video.start();
            } else if (root.step === 7) {
                video.stop();
                const n = (TestScreen.copies - root.from) / 2;
                root.check("pictures a second of a window that moves: " + n, n >= 10 && n <= 25);
                root.finish();
            }
            root.step++;
        }
    }
    Timer {
        id: late
        interval: 24
        onTriggered: {
            TestScreen.content++;
            TestScreen.drawn();
        }
    }
}
