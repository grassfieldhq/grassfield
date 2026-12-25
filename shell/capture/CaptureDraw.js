.pragma library

// The decisions of Draw on Screen (ADR-0079 section 5, R-6.14.10; spec docs/specs/capture-suite.md § 3.5): its tools, colours and
// keys, where a display lies in the one drawing that covers them all, and what a change of the helper's state means while the
// screen is being frozen for it. Pure functions (tests/unit/tst_capturedraw.qml); CaptureDraw.qml holds the state.

// The tools, in the bar's order (the drawing module's names, ScreenDrawing::tools), and the colours (Tokens.colorSwatch).
var TOOLS = ["pen", "arrow", "rectangle", "highlighter"];
var COLOURS = ["red", "orange", "yellow", "green", "blue", "purple", "graphite"];

// The letter of each tool, the capture editor's.
var KEYS = {pen: "P", arrow: "A", rectangle: "R", highlighter: "H"};

// The tool a key chooses, or "".
function toolFor(key) {
    switch (key) {
    case Qt.Key_P:
        return "pen";
    case Qt.Key_A:
        return "arrow";
    case Qt.Key_R:
        return "rectangle";
    case Qt.Key_H:
        return "highlighter";
    }
    return "";
}

// The top left corner of all the displays ([{x, y}], the compositor's logical coordinates): the drawing's origin, so that no point of
// it is negative and a line that crosses from one display to another is one line.
function origin(screens) {
    if (!screens || screens.length === 0)
        return {x: 0, y: 0};
    return {x: Math.min(...screens.map(s => s.x)), y: Math.min(...screens.map(s => s.y))};
}

// While the drawing waits for the pictures it asked for: "show" (they are there), "stop" (the helper finished without them, or
// holds another capture's), "wait". `begun`: the helper left idle since the request.
function freezeStep(state, begun) {
    if (state.phase === "frozen")
        return state.kind === "tool" && state.token !== "" && state.frames.length > 0 ? "show" : "stop";
    return state.phase === "idle" && begun ? "stop" : "wait";
}
