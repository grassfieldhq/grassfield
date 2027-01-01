import QtQuick

// Steps done one after the other, `gap` ms apart, the first a gap after it is asked for; without a gap (Reduce Motion) at once and in
// their order: a Timer of 0 ms that repeats never fires. tests/unit/tst_stepqueue.qml.
QtObject {
    id: root

    property int gap: 0
    property var waiting: []

    // `steps`: functions without arguments.
    function add(steps: var): void {
        root.waiting = root.waiting.concat(steps);
        if (root.gap > 0)
            root.turn.start();
        else
            root.finish();
    }

    // What still waits, now: before a decision that reads what it would have changed.
    function finish(): void {
        while (root.waiting.length > 0)
            root.next();
    }

    function next(): void {
        const step = root.waiting[0];
        root.waiting = root.waiting.slice(1);
        if (step)
            step();
    }

    readonly property Timer turn: Timer {
        interval: root.gap
        repeat: root.waiting.length > 0
        onTriggered: root.next()
    }
}
