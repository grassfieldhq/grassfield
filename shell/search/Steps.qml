pragma Singleton
import qs.platform
import qs.lib
import qs.notifications
import qs.services
import QtQuick
import Quickshell
import Grassfield.Ui
import "Steps.js" as StepsJs

// Reads and sets the states of the closed list (Steps.js) through the services Control Center and the menu bar already use: no new
// privilege. It does not need Search to be open.
Singleton {
    id: root

    // Test hook: a stand-in for the compositor service. Never set in the shell.
    property var windows: Compositor

    // Whether the machine has what the action sets.
    function available(action: string): bool {
        switch (action) {
        case "appearance":
        case "calm":
            return true;
        case "volume":
        case "mute":
            return Audio.deviceReady;
        case "media":
            return Media.available;
        case "nightlight":
            return NightShift.available;
        case "open":
        case "settings":
        case "minimize":
        case "folder":
        case "memo":
            return true;
        case "capture":
            // Its helper does one thing at a time: a countdown or a recording has it.
            return CaptureState.phase === "idle";
        case "place":
            return root.windows.canTile;
        case "arrange":
            return root.windows.canArrange;
        }
        return false;
    }

    // The desktop entry's id of a window's app, or the id the window gives when no entry is known for it.
    function appOf(toplevel: var): string {
        const entry = Apps.lookup(toplevel.appId);
        return entry ? entry.id : toplevel.appId;
    }

    // The ids of the apps that have a window.
    function openApps(): var {
        const all = root.windows.toplevels ? root.windows.toplevels.values : [];
        return Array.from(new Set(all.map(t => root.appOf(t)))).filter(id => id !== "");
    }

    // The window a step is about, looked up now: null once it closed (never another one). For an app, the one used last, a
    // minimized one only when all are.
    function windowOf(step: var): var {
        if (step.app === undefined)
            return root.windows.toplevelByAddress(step.window);
        const all = (root.windows.toplevels ? root.windows.toplevels.values : []).filter(t => root.appOf(t) === step.app);
        const shown = all.filter(t => !root.windows.isMinimized(t));
        const list = shown.length > 0 ? shown : all;
        return root.windows.mostRecent(list) ?? list[0] ?? null;
    }

    // What it is now, in the form Steps.js `holds` reads.
    function state(step: var): var {
        switch (step.action) {
        case "appearance":
            return Settings.appearance;
        case "volume":
            return Math.round(Audio.deviceVolume * 100);
        case "mute":
            return Audio.muted;
        case "media":
            return Media.playing;
        case "calm":
            return {
                on: Notifications.calm,
                until: Notifications.calmUntil
            };
        case "nightlight":
            return NightShift.on;
        case "minimize":
            return root.windows.isMinimized(root.windowOf(step));
        }
        return undefined;
    }

    // Whether the step gives a muted output its sound back: a level above 0 does, as in Control Center (Audio.setVolume).
    function wakes(step: var): bool {
        return step.action === "volume" && step.value > 0 && Audio.muted;
    }

    // Sets one step. False: refused (the lock, a step outside the list, nothing to set it on). A state already there is left alone.
    // `wake` false: a level leaves a muted output silent.
    function apply(step: var, wake = true): bool {
        if (SessionState.refuses("search") || !StepsJs.valid(step) || !root.available(step.action))
            return false;
        const top = StepsJs.ACTIONS[step.action].window ? root.windowOf(step) : null;
        if (StepsJs.ACTIONS[step.action].window && top === null)
            return false;
        if (StepsJs.holds(step, root.state(step)) && !(wake && root.wakes(step)))
            return true;
        switch (step.action) {
        case "open":
            const entry = Apps.lookup(step.value);
            if (!entry)
                return false;
            Apps.launch(entry);
            break;
        case "settings":
            SettingsApp.openSection(step.value);
            break;
        case "folder":
            AppActions.showFolder(step.value);
            break;
        case "memo":
            return AppActions.writeMemo(step.value);
        case "capture":
            CaptureState.toolWanted(step.value);
            break;
        case "place":
            return root.windows.tile(top, step.value);
        case "arrange":
            return root.windows.arrange(top, step.value);
        case "minimize":
            return root.windows.minimize(top);
        case "appearance":
            Settings.setAppearance(step.value);
            break;
        case "volume":
            Audio.setVolume(step.value / 100, wake);
            break;
        case "mute":
            Audio.setMuted(step.value === "on");
            break;
        case "media":
            if (step.value === "next")
                Media.next();
            else if (step.value === "previous")
                Media.previous();
            else
                Media.setPlaying(step.value === "play");
            break;
        case "calm":
            // Notifications keeps the deadline (saved, so a restart keeps it) and ends Calm on time.
            if (step.value === "hour" || step.value === "tomorrow")
                Notifications.setCalmFor(step.value);
            else
                Notifications.setCalm(step.value === "on");
            break;
        case "nightlight":
            NightShift.setOn(step.value === "on");
            break;
        }
        return true;
    }

    // ---- A list of steps, in order, and its undo ----

    // The records (Steps.js) of the steps of the last list that ran and can be put back. In memory only.
    property var undoable: []
    // While a list runs or is put back: the steps left, the records so far, and what goes on after a wait.
    property var left: []
    property var records: []
    property var goOn: null
    // A list waits for a window: another one that starts would end it.
    readonly property bool busy: root.goOn !== null

    // The last list that ran, as it was asked, for the person to keep (Kept.qml). In memory only.
    property var last: []

    // Why each step of a list could not run now, in its order: "" when it can, "app" (not installed), "window" (none of that app, and no
    // step before opens it; or none in front, for a step that is null), "computer" (this computer does not have it).
    function obstacles(steps: var): var {
        return steps.map((step, i) => {
            if (step === null)
                return "window";
            if (step.action === "open")
                return Apps.lookup(step.value) ? "" : "app";
            if (step.action === "memo")
                return AppActions.hasMemos ? "" : "app";
            if (!root.available(step.action))
                return "computer";
            if (!StepsJs.ACTIONS[step.action].window || root.windowOf(step) !== null)
                return "";
            return step.app !== undefined && steps.slice(0, i).some(s => s !== null && s.action === "open" && s.value === step.app) ? "" : "window";
        });
    }

    // What each step of the list did, in its order: [{step, done, back (an undo puts it back), same (it was so already)}].
    signal ended(var results)

    // Runs `steps`; false and nothing at all when one of them is not in the list, or while the session is locked. A list that still waits
    // for a window ends there: the last one asked for wins.
    function run(steps: var): bool {
        if (!Array.isArray(steps) || steps.length === 0 || !steps.every(s => StepsJs.valid(s)) || SessionState.refuses("search"))
            return false;
        if (root.goOn !== null)
            root.finish();
        root.undoable = [];
        root.last = steps.slice();
        root.left = steps.slice();
        root.next();
        return true;
    }

    function next(): void {
        root.goOn = null;
        if (root.left.length === 0) {
            root.finish();
            return;
        }
        const step = root.left[0];
        const opened = root.records.some(r => r.done && r.step.action === "open" && r.step.value === step.app);
        if (opened && root.addressOf(step) === "") {
            root.waitWindow(step);
            return;
        }
        // Where the windows are is read just before, so that a window moved since the last reply goes back to the right place.
        if ((step.action === "place" || step.action === "arrange") && root.available(step.action))
            root.readPlaces(() => root.take(step));
        else
            root.take(step);
    }

    function take(step: var): void {
        const window = StepsJs.ACTIONS[step.action].window === true;
        const spot = step.action === "place" || step.action === "arrange";
        const address = window ? root.addressOf(step) : "";
        const before = spot ? root.tiling.places : window && address === "" ? null : root.state(step);
        // A list that mutes stays silent, whatever level it sets after.
        const woke = root.wakes(step) && !root.records.some(r => r.done && r.step.action === "mute" && r.step.value === "on");
        const done = root.apply(step, woke);
        root.records.push({
            step: step,
            address: address,
            before: before,
            after: spot || !done ? null : root.state(step),
            woke: woke,
            done: done
        });
        root.left = root.left.slice(1);
        root.next();
    }

    function finish(): void {
        const all = root.records.concat(root.left.map(s => ({step: s, done: false})));
        waiting.stop();
        root.goOn = null;
        root.left = [];
        root.records = [];
        if (all.length === 0)
            return;
        root.undoable = all.filter(r => r.done && StepsJs.leavesUndo(r));
        root.ended(all.map(r => ({step: r.step, done: r.done, back: root.undoable.includes(r), same: r.done && StepsJs.changedNothing(r)})));
    }

    // Puts back what was there before the last list, last step first; what the person changed since stays. Once only.
    function undo(): bool {
        if (root.goOn !== null)
            root.finish();
        if (root.undoable.length === 0 || SessionState.refuses("search"))
            return false;
        const back = root.undoable;
        root.undoable = [];
        if (back.some(r => r.step.action === "place" || r.step.action === "arrange"))
            root.readPlaces(() => root.putBack(back));
        else
            root.putBack(back);
        return true;
    }

    function putBack(back: var): void {
        root.goOn = null;
        if (SessionState.refuses("search"))
            return;
        for (const b of StepsJs.statesBack(back)) {
            const step = b.record.step;
            if (step.action === "minimize") {
                const top = root.windows.toplevelByAddress(b.record.address);
                if (top !== null && root.windows.isMinimized(top))
                    root.windows.unminimize(top);
            } else if (StepsJs.kept(b.record, root.state(step))) {
                // Calm goes back to its end, unless that time has passed.
                if (step.action === "calm" && b.before.on && b.before.until > Date.now())
                    Notifications.setCalmUntil(b.before.until);
                else
                    root.apply({
                        action: step.action,
                        value: step.action === "calm" ? (b.before.on && b.before.until === 0 ? "on" : "off") : StepsJs.valueOf(step.action, b.before)
                    }, false);
            }
        }
        for (const w of StepsJs.placesBack(back, root.tiling.places ?? {})) {
            const top = root.windows.toplevelByAddress(w.address);
            if (top === null)
                continue;
            if (w.to !== null && w.to.layout !== "" && w.to.zone >= 0)
                root.windows.placeInZone(top, w.to.layout, w.to.zone);
            else
                root.windows.tile(top, w.to !== null && w.to.place !== "" ? w.to.place : "previous");
        }
    }

    function addressOf(step: var): string {
        const top = StepsJs.ACTIONS[step.action].window ? root.windowOf(step) : null;
        return top !== null ? root.windows.addressOf(top) : "";
    }

    // Test hook, as `windows`: a stand-in for the reader of the plugin's reply.
    property var tiling: TilingLink

    // One wait at a time: a reply about the windows' places, or a window that opens.
    function readPlaces(then: var): void {
        if (!root.windows.canTile) {
            then();
            return;
        }
        root.goOn = then;
        root.tiling.refresh();
    }

    Connections {
        target: root.tiling

        function onPlacesRead(): void {
            if (root.goOn !== null && !waiting.running)
                root.goOn();
        }
    }

    function waitWindow(step: var): void {
        waiting.ends = Date.now() + Tokens.searchStepWindowWaitMs;
        waiting.step = step;
        root.goOn = () => root.next();
        waiting.start();
    }

    Timer {
        id: waiting

        property double ends: 0
        property var step: null

        interval: Tokens.searchStepWindowPollMs
        repeat: true
        onTriggered: {
            const there = root.addressOf(step) !== "";
            if (!there && Date.now() < ends)
                return;
            stop();
            // Too late: this step is refused as any step without its window, and the list goes on.
            if (there)
                root.next();
            else
                root.take(step);
        }
    }
}
