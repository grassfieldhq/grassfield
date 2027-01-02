import QtQuick
import "DraggedFiles.js" as Dragged

// The files of the drags that come over a surface (docs/specs/dock.md "Files held over the Dock"): read once a drag, as it comes, without this thread
// waiting for the documents portal, and again at the drop when they are not known by then. One reader serves every drop area of the surface: a drag
// that goes from one to the next is read once. An area calls enter(), leave() and drop(); what it shows follows `paths`, `elsewhere` and `waiting`.
QtObject {
    id: root

    // function (key, done): asks the documents portal (PortalFiles.ask); done(paths) comes once, later.
    required property var portal
    // The area a drag is over, null for none: areas are compared as objects, in whatever order the one left and the one entered say so.
    property var holder: null
    readonly property bool over: root.holder !== null
    // The files of the drag over the surface, [] until they are known.
    property var paths: []
    // It names only what is no file of this computer (a web address).
    property bool elsewhere: false
    // {land}: the question the portal has not answered yet; `land`: what a drop that came before the answer does with it.
    property var question: null
    readonly property bool waiting: root.question !== null

    // The drag left the surface unless another of its areas takes it in the same event.
    readonly property Timer forget: Timer {
        interval: 0
        onTriggered: root.clear()
    }

    function enter(area: var, drag: var): void {
        const same = root.over || root.forget.running;
        root.forget.stop();
        root.holder = area;
        if (same)
            return;
        root.clear();
        const said = Dragged.read(drag);
        root.elsewhere = said.elsewhere;
        if (said.key !== "")
            root.ask(said.key, null);
        else
            root.paths = said.paths;
    }

    // Also when the area goes while the drag is over it.
    function leave(area: var): void {
        if (root.holder !== area)
            return;
        root.holder = null;
        root.forget.restart();
    }

    function clear(): void {
        root.paths = [];
        root.elsewhere = false;
        root.question = null;
    }

    function ask(key: string, land: var): void {
        const question = {land: land};
        if (land === null)
            root.question = question;
        root.portal(key, paths => {
            if (question.land !== null) {
                question.land(paths, false);
            } else if (root.question === question) {
                root.question = null;
                root.paths = paths;
            }
        });
    }

    // The drag was let go over the surface: `done(paths, elsewhere)` gets its files, at once when they are known (then true), else once the
    // portal has named them (then false; [] when it does not). Another drag may come meanwhile.
    function drop(drag: var, done: var): bool {
        const question = root.question;
        const known = root.paths;
        root.holder = null;
        root.forget.stop();
        root.clear();
        if (question !== null) {
            question.land = done;
            return false;
        }
        if (known.length > 0) {
            done(known, false);
            return true;
        }
        const said = Dragged.read(drag);
        if (said.key !== "") {
            root.ask(said.key, done);
            return false;
        }
        done(said.paths, said.elsewhere);
        return true;
    }
}
