.pragma library

// The pointer's marks (Show Clicks; ADR-0066 slice A11, ADR-0079 section 5; docs/specs/capture-suite.md § 3.4): when they are asked
// for and on which display a place is. Pure: PointerMarks.qml holds the state.

// Whether the clicks are shown now: all the time (accessibility.showClicks) or while the screen is recorded (capture.showClicks),
// never while the session is locked.
function clicksWanted(always, whileRecording, recording, locked) {
    return locked === false && (always === true || (whileRecording === true && recording === true));
}

// The place on the display `area` ({x, y, width, height}, layout coordinates): {x, y} from its corner, or null when it is on
// another display.
function placeOn(area, at) {
    if (!area || !at || at.x < area.x || at.y < area.y || at.x >= area.x + area.width || at.y >= area.y + area.height)
        return null;
    return {x: at.x - area.x, y: at.y - area.y};
}
