pragma Singleton
import qs.lib
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import Grassfield.Ui

// Battery of the laptop for Quick Settings and the menu bar (UPower display device; power profile through
// power-profiles-daemon). The words, the level and the glyph come from Grassfield.Ui's BatteryLogic, shared with Settings.
// `present` is false without a laptop battery (desktops, VMs, visual fixtures): the module is then hidden.
// In a GRASSFIELD_DEV session the power profile is never changed (it would change the owner's machine).
Singleton {
    id: root

    readonly property var device: UPower.displayDevice
    readonly property bool present: !VisualFixtures.active && device !== null && device.isPresent && device.isLaptopBattery
    readonly property int percent: present ? BatteryLogic.percent(device.percentage) : 0
    readonly property int state: present ? device.state : 0
    readonly property string source: BatteryLogic.source(state, UPower.onBattery)
    readonly property var status: BatteryLogic.status(state, present ? device.timeToEmpty : 0, present ? device.timeToFull : 0)

    // Low Power Mode = the power-saver profile (always on offer: when power-profiles-daemon is missing the switch has no effect
    // and the profile stays Balanced).
    readonly property bool lowPower: BatteryLogic.lowPower(PowerProfiles.profile)
    readonly property bool devSession: Mode.dev
    signal devSuppressed

    // When the power source changes, Omarchy's profile remembered for that source applies (Settings > Battery > Low Power Mode
    // sets the two; omarchy-powerprofiles-init does it once at login). Never in a dev session.
    readonly property bool onBattery: UPower.onBattery
    onOnBatteryChanged: {
        if (!root.devSession)
            indexSource.restart();
        if (!root.present || root.devSession) {
            if (root.devSession && root.present)
                console.info("dev guard: power profile for the power source suppressed");
            return;
        }
        // A run still going is left to end (stopping it would start nothing): it runs once more after, for the last source.
        if (sourceProfile.running)
            sourceProfile.again = true;
        else
            sourceProfile.running = true;
    }

    Process {
        id: sourceProfile
        // Set when the power source changed while the command was running: run it once more.
        property bool again: false
        command: ["sh", "-c", "command -v omarchy-powerprofiles-set >/dev/null && exec omarchy-powerprofiles-set autodetect"]
        onRunningChanged: {
            if (!running && again) {
                again = false;
                running = true;
            }
        }
    }

    // The index of documents reads their contents on the adapter only, and chooses at its start (ADR-0027 amendment 4): told once the source has
    // stayed the same for a while (a plug that is moved, a computer that wakes). The program does nothing when the index runs as it should, or not at all.
    property list<string> indexCommand: ["/usr/lib/grassfield/grassfield-document-index", "--power"]

    Timer {
        id: indexSource
        interval: 15000
        onTriggered: indexPower.running = true
    }

    Process {
        id: indexPower
        command: root.indexCommand
    }

    function setLowPower(on: bool): void {
        if (devSession) {
            console.info("dev guard: low power mode suppressed");
            devSuppressed();
            return;
        }
        PowerProfiles.profile = BatteryLogic.profileFor(on);
    }

    // The state in the shared words (BatteryLogic.stateText: the menu bar's menu, the widget and Settings say the same).
    readonly property string stateText: present ? BatteryLogic.stateText(state, device.timeToEmpty, device.timeToFull, UPower.onBattery) : ""
    // The state in the battery's menu: its words, then the power that goes into the battery while it charges (Q-173). The two strings
    // between keep an open menu's rows as they are while a new measure reads the same.
    readonly property string stateTime: status.time
    readonly property string chargePower: present ? BatteryLogic.chargePower(state, device.changeRate) : ""
    readonly property var stateLines: BatteryLogic.stateLines(stateText, stateTime, chargePower)
    // How full, as the menu bar's glyph shapes it: "normal", "low" or "critical" (tokens battery.lowPercent, battery.criticalPercent).
    readonly property string level: BatteryLogic.level(percent, state, Tokens.batteryLowPercent, Tokens.batteryCriticalPercent)
    // The charge as written ("80%"), the menu bar's glyph (filled to the level; low, critical and charging shapes) and the
    // battery in one spoken sentence.
    readonly property string percentText: BatteryLogic.percentText(percent)
    readonly property string glyphName: BatteryLogic.glyphName(percent, state, Tokens.batteryLowPercent, Tokens.batteryCriticalPercent)
    readonly property string spoken: present ? BatteryLogic.spoken(percent, state, device.timeToEmpty, device.timeToFull, UPower.onBattery, Tokens.batteryLowPercent, Tokens.batteryCriticalPercent) : ""
    // Second line of the module, e.g. "Power Adapter · 1:12 until full": where the power comes from, then the state; "On battery" alone,
    // which says both.
    readonly property string description: {
        if (BatteryLogic.saysSource(stateText))
            return stateText;
        const sourceText = source === "adapter" ? qsTr("Power Adapter") : qsTr("Battery");
        return stateText !== "" ? qsTr("%1 · %2", "where the power comes from, then the battery's state").arg(sourceText).arg(stateText) : sourceText;
    }
}
