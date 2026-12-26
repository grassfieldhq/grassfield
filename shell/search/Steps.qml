pragma Singleton
import QtQuick
import Quickshell
import qs.lib
import qs.notifications
import qs.services
import "Steps.js" as StepsJs

// Reads and sets the states of the closed list (Steps.js) through the services Control Center and the menu bar already use: no new
// privilege. It does not need Search to be open.
Singleton {
    id: root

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
        }
        return false;
    }

    // What it is now, in the form Steps.js `holds` reads.
    function state(action: string): var {
        switch (action) {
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
        }
        return undefined;
    }

    // Sets one step. False: refused (the lock, a step outside the list, nothing to set it on). A state already there is left alone.
    function apply(step: var): bool {
        if (SessionState.refuses("search") || !StepsJs.valid(step) || !root.available(step.action))
            return false;
        if (StepsJs.holds(step, root.state(step.action)))
            return true;
        switch (step.action) {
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
