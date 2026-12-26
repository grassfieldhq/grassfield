pragma Singleton
import QtQuick
import Quickshell
import qs.lib
import qs.notifications
import qs.platform
import qs.services
import "SettingsPages.js" as SettingsPages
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
            return true;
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

    // Sets one step. False: refused (the lock, a step outside the list, nothing to set it on). A state already there is left alone.
    function apply(step: var): bool {
        if (SessionState.refuses("search") || !StepsJs.valid(step) || !root.available(step.action))
            return false;
        const top = StepsJs.ACTIONS[step.action].window ? root.windowOf(step) : null;
        if (StepsJs.ACTIONS[step.action].window && top === null)
            return false;
        if (StepsJs.holds(step, root.state(step)))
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
            Audio.setVolume(step.value / 100);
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
}
