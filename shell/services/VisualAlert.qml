pragma Singleton
import QtQuick
import Quickshell
import Grassfield.Ui
import qs.platform
import "VisualAlertLogic.js" as VisualAlertLogic

// The visual alert (cahier des charges section 11 and section 13, Q-27; docs/specs/osd.md § Visual alert): with Settings >
// Accessibility > Hearing > "Flash the screen edge on an alert sound" on (accessibility.visualAlert, off by default), every
// alert bell (Sounds.bell, the compositor's bell that plays the alert sound) lights the edge of the active display in Highland
// Mist: the band comes in over motion.fast, is held as long, and leaves over motion.normal (a fade of at most 100 ms each
// under Reduce Motion: Appearance.duration). Never more than three flashes a second (VisualAlertLogic.allowed, WCAG 2.3.1):
// a bell inside Tokens.osdAlertMinIntervalMs of the last flash changes nothing. The window is shell/osd/EdgeFlashWindow.qml,
// built while the setting is on (shell.qml).
Singleton {
    id: root

    readonly property bool enabled: Settings.visualAlert
    // A flash is coming in or held; the window fades it out once this turns false.
    property bool shown: false
    // The display it lights: the active one when it started (Compositor.activeScreenName: the display of the active window,
    // else the pointer's; cahier des charges section 13, Q-22).
    property string screenName: ""
    // Test hook: the flashes started.
    property int flashes: 0
    // When the last flash started (a monotonic clock, not the wall clock), -1 before the first.
    property real lastMs: -1
    readonly property ElapsedTimer clock: ElapsedTimer {}

    // An alert bell: flashes when the setting is on and the last flash is far enough. Returns true when it flashed.
    function alert(): bool {
        const now = root.clock.elapsedMs();
        if (!VisualAlertLogic.allowed(root.enabled, root.lastMs, now, Tokens.osdAlertMinIntervalMs))
            return false;
        root.lastMs = now;
        root.screenName = Compositor.activeScreenName;
        root.shown = true;
        root.flashes++;
        hold.restart();
        return true;
    }

    // Turned off mid-flash: the band leaves at once.
    onEnabledChanged: {
        if (!root.enabled) {
            hold.stop();
            root.shown = false;
        }
    }

    Timer {
        id: hold
        interval: Appearance.duration(Tokens.motionFast)
        onTriggered: root.shown = false
    }
}
