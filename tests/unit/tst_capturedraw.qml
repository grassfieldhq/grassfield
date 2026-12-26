import QtQuick
import QtTest
import "../../shell/capture"
import "../../shell/capture/CaptureDraw.js" as Draw

// Draw on Screen's decisions and its bar (ADR-0079 section 5; docs/specs/capture-suite.md § 3.5): the tools' letters, where the
// displays lie in the one drawing, what the helper's state means while the screen is being frozen, and the bar's buttons. The
// drawing itself is tests/unit/drawing, the surface tests/shell/draw_screen.sh.
TestCase {
    id: test

    name: "CaptureDraw"
    width: 1000
    height: 200
    visible: true
    when: windowShown

    Component {
        id: barComponent

        DrawBar {
            property var asked: []

            onClosed: asked = asked.concat(["close"])
            onToolChosen: name => asked = asked.concat(["tool:" + name])
            onSwatchChosen: name => asked = asked.concat(["swatch:" + name])
            onUndone: asked = asked.concat(["undo"])
            onFreezeToggled: asked = asked.concat(["freeze"])
        }
    }

    function test_everyToolHasItsLetter() {
        compare(Draw.TOOLS.map(tool => Draw.toolFor(Qt["Key_" + Draw.KEYS[tool]])), Draw.TOOLS);
        compare(Draw.toolFor(Qt.Key_T), "", "a tool of the editor that is not here");
        compare(Draw.toolFor(Qt.Key_Escape), "");
    }

    function test_origin() {
        compare(Draw.origin([]), {x: 0, y: 0});
        compare(Draw.origin([{x: 0, y: 0}]), {x: 0, y: 0});
        compare(Draw.origin([{x: 0, y: 200}, {x: -1920, y: 0}, {x: 1536, y: 300}]), {x: -1920, y: 0}, "a display on the left has a negative place");
    }

    function test_freezeStep() {
        const frozen = {phase: "frozen", kind: "tool", token: "ab".repeat(16), frames: [{output: "DP-1"}]};
        compare(Draw.freezeStep(frozen, true), "show");
        compare(Draw.freezeStep(Object.assign({}, frozen, {frames: []}), true), "stop", "pictures that do not read");
        compare(Draw.freezeStep(Object.assign({}, frozen, {kind: "shot"}), true), "stop", "a screenshot's: not its own");
        compare(Draw.freezeStep({phase: "idle"}, false), "wait", "the helper has not taken the request yet");
        compare(Draw.freezeStep({phase: "shooting"}, false), "wait");
        compare(Draw.freezeStep({phase: "idle"}, true), "stop", "it finished without pictures");
    }

    function test_theBar() {
        const bar = createTemporaryObject(barComponent, test, {tool: "arrow", swatch: "green"});
        const button = name => findChild(bar, name);
        for (const tool of Draw.TOOLS) {
            compare(button("tool_" + tool).checked, tool === "arrow", tool);
            verify(button("tool_" + tool).accessibleName !== "" && button("tool_" + tool).tooltip.indexOf("(" + Draw.KEYS[tool] + ")") > 0, tool);
        }
        for (const tool of Draw.TOOLS)
            mouseClick(button("tool_" + tool));
        compare(bar.asked, Draw.TOOLS.map(tool => "tool:" + tool));
        bar.asked = [];
        verify(!button("undo").enabled, "nothing to take back");
        bar.canUndo = true;
        for (const name of ["undo", "freeze", "swatch_blue", "close"])
            mouseClick(button(name));
        compare(bar.asked, ["undo", "freeze", "swatch:blue", "close"]);
    }

    // The helper is busy (a recording): the screen cannot be frozen, but a frozen one can be let go.
    function test_freezeNeedsTheHelper() {
        const bar = createTemporaryObject(barComponent, test, {canFreeze: false});
        const freeze = findChild(bar, "freeze");
        verify(!freeze.enabled);
        bar.frozen = true;
        verify(freeze.enabled && freeze.checked);
    }
}
