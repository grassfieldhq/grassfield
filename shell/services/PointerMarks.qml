pragma Singleton
import QtQuick
import Quickshell
import qs.platform
import "PointerMarksLogic.js" as Logic

// Show Clicks (ADR-0066 slices D1 and A11, ADR-0079 section 5; docs/specs/capture-suite.md § 3.4): whether the plugin is asked where the
// clicks are, and the places it says, which shell/osd/PointerMarksWindow.qml marks. Asked for while a recording runs with
// capture.showClicks on, or all the time with accessibility.showClicks on; never while the session is locked (the plugin says
// nothing then either).
Singleton {
    id: root

    // Without the plugin's capability the choice is not offered anywhere (ADR-0066 D-8).
    readonly property bool canShowClicks: PointerReports.canClicks
    readonly property bool clicksOn: root.canShowClicks && Logic.clicksWanted(Settings.showClicks, Settings.captureShowClicks, CaptureState.recording, SessionState.locked)

    // A pointer button was pressed there (layout coordinates).
    signal clicked(real x, real y)

    Binding {
        target: PointerReports
        property: "clicks"
        value: root.clicksOn
    }

    Connections {
        target: PointerReports

        function onClicked(x: real, y: real): void {
            if (root.clicksOn)
                root.clicked(x, y);
        }
    }
}
