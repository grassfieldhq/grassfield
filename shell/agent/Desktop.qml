pragma Singleton
import QtQuick
import Quickshell
import qs.notifications
import qs.services

// What an agent may read with the switch alone (ADR-0094 D-4, the Read class; docs/specs/act.md): the states of this list, and no network,
// window, file or app name. null: this computer does not have it.
Singleton {
    id: root

    function states(): var {
        const calm = Notifications.calm;
        return {
            appearance: Settings.appearance,
            dark_now: Settings.dark,
            volume: Audio.deviceReady ? Math.round(Audio.deviceVolume * 100) : null,
            muted: Audio.deviceReady ? Audio.muted : null,
            calm: calm,
            calm_until: calm && Notifications.calmUntil > 0 ? new Date(Notifications.calmUntil).toISOString() : null,
            night_light: NightShift.available ? NightShift.on : null,
            wifi: Connectivity.wifiDevice !== null ? Connectivity.wifiEnabled : null
        };
    }
}
