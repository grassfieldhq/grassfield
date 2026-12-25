import QtQuick
import Grassfield.Ui

// A person's shader over a pane (docs/specs/terminal.md TM27; src/shaderfile.h): the pane's picture goes through it. Its time runs only
// while the pane has the keyboard, and never under Reduce Motion; it then stands still, long after the cursor last moved.
ShaderEffect {
    id: root

    // Pane.qml.
    required property var pane

    readonly property bool moves: root.pane.manager.backend.shader.moves && root.pane.key && !Appearance.reduceMotion
    readonly property var colors: root.pane.manager.colors
    readonly property rect spot: root.pane.view.cursorSpot
    readonly property int shape: root.pane.view.cursorShape
    // When the cursor last moved, and the pane last took the keyboard, by the shader's clock.
    property real cursorTime: 0
    property real focusTime: 0
    readonly property real longAgo: -1000

    // The shader's inputs, by their names in it: pixels of the screen, from the bottom left corner up.
    property var iChannel0: ShaderEffectSource {
        sourceItem: root.pane.view
        hideSource: true
        textureMirroring: ShaderEffectSource.NoMirroring
    }
    property vector3d iResolution: Qt.vector3d(root.width * root.pane.pixelRatio, root.height * root.pane.pixelRatio, 1)
    property real iTime: 0
    property real iTimeDelta: 0
    property real iFrameRate: 0
    property int iFrame: 0
    property real iTimeCursorChange: root.moves ? root.cursorTime : root.longAgo
    property real iTimeFocus: root.moves ? root.focusTime : root.longAgo
    property int iFocus: root.pane.key ? 1 : 0
    property int iCursorVisible: root.spot.width > 0 ? 1 : 0
    property int iCurrentCursorStyle: root.shape
    property int iPreviousCursorStyle: root.shape
    property vector4d iMouse
    property vector4d iDate
    property vector4d iCurrentCursor
    property vector4d iPreviousCursor
    property color iCurrentCursorColor: root.cursorColor
    property color iPreviousCursorColor: root.cursorColor
    property color backgroundColor: root.pane.view.ground
    property color foregroundColor: root.colors.foreground
    property color cursorColor: root.colors.cursor
    property color cursorTextColor: root.colors.cursorText
    property color selectionColor: root.colors.selection
    property color selectedTextColor: root.colors.selectedText

    fragmentShader: root.pane.manager.shaderUrl
    onSpotChanged: root.follow()
    onHeightChanged: root.follow()
    onIFocusChanged: root.focusTime = root.iTime
    Component.onCompleted: root.follow()

    function follow(): void {
        const ratio = root.pane.pixelRatio, s = root.spot;
        const now = Qt.vector4d(s.x * ratio, (root.height - s.y) * ratio, s.width * ratio, s.height * ratio);
        if (s.width <= 0 || now === root.iCurrentCursor)
            return;
        root.iPreviousCursor = root.iCurrentCursor;
        root.iCurrentCursor = now;
        root.cursorTime = root.iTime;
    }

    FrameAnimation {
        running: root.moves
        onTriggered: {
            root.iTime += frameTime;
            root.iTimeDelta = frameTime;
            root.iFrameRate = 1 / Math.max(smoothFrameTime, 0.001);
            root.iFrame++;
        }
    }
}
