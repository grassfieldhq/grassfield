import QtQuick

// Stand-in of Quickshell's ScreencopyView for tests/shell/miniature_rest.sh, with the same rules (src/wayland/screencopy/view.cpp): a
// picture is asked for when the source is known, by captureFrame(), which does nothing while one is awaited, and, live, each time the
// last one is drawn.
Item {
    id: root

    property var captureSource: null
    property bool live: false
    property bool paintCursor: false
    property bool hasContent: false
    property size sourceSize: Qt.size(0, 0)

    property bool awaited: false
    property int picture: -1

    function captureFrame(): void {
        root.awaited = true;
    }

    Component.onCompleted: {
        root.captureFrame();
        TestScreen.drawn();
    }

    Connections {
        target: TestScreen
        function onCopied(): void {
            if (!root.awaited)
                return;
            root.awaited = false;
            TestScreen.copies++;
            root.picture = TestScreen.content;
            root.sourceSize = Qt.size(800, 500);
            root.hasContent = true;
            paper.turn = !paper.turn;
        }
    }

    // The picture: drawn again for each copy.
    Rectangle {
        id: paper
        property bool turn: false
        anchors.fill: parent
        color: paper.turn ? "#335577" : "#335578"
    }

    Connections {
        target: root.Window.window
        function onFrameSwapped(): void {
            TestScreen.drawn();
            if (root.live && root.hasContent)
                root.captureFrame();
        }
    }
}
