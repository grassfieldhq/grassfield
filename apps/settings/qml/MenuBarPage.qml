pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// Settings > Menu Bar (docs/specs/settings.md, Menu Bar): the bar's auto-hide,
// background and recent items, then Menu Bar Controls: a list of the controls with a check box (shown in the menu bar), their
// symbol and name, and their options (Clock Options…, Battery Options…: sheets that Main opens), then the status items of
// applications. Every control writes one key of the `menubar` group; the shell reads them live (shell/menubar/MenuBar.qml).
SettingsPage {
    id: root

    required property var store
    // Battery is listed on a computer with a battery only (Main reads it from the power state).
    property bool hasBattery: false
    // The backend, to read the shell's status file (wallpaper-state.json, block `bar`: the outputs whose band is on because of the
    // wallpaper, ADR-0016 D1); null in a test.
    property var backend: null
    property bool bandForced: false

    title: qsTr("Menu Bar")

    signal clockOptionsRequested
    signal batteryOptionsRequested

    // One control of the menu bar, a check row of the one anatomy (SettingsRow.check): its check box (`key`, a boolean of the menubar
    // group; none for the clock, which is always there: its box is checked and dimmed, so the column of boxes has no hole, UI audit
    // of 2026-12-09, 5.10), its symbol and its name, and its options on the right (declared inside).
    component ControlRow: SettingsRow {
        id: controlRow

        property string key: ""

        check: true
        checkEnabled: controlRow.key !== ""
        checkedState: controlRow.key === "" || root.store.value(controlRow.key) === true
        checkAccessibleName: controlRow.key !== "" ? qsTr("Show %1 in the menu bar").arg(controlRow.title) : qsTr("%1 is always in the menu bar").arg(controlRow.title)
        onCheckToggled: c => {
            if (controlRow.key !== "")
                root.store.set(controlRow.key, c);
        }
    }

    function loadBand(): void {
        const f = root.backend ? root.backend.readText(root.backend.wallpaperStatusFile) : null;
        let forced = false;
        if (f && f.exists && f.ok) {
            try {
                const bar = JSON.parse(f.text).bar;
                forced = !!bar && typeof bar === "object" && Object.keys(bar).some(k => bar[k] === true);
            } catch (e) {
                forced = false;
            }
        }
        root.bandForced = forced;
    }

    Connections {
        target: root.backend
        ignoreUnknownSignals: true

        function onFileChanged(p: string): void {
            if (root.backend && p === root.backend.wallpaperStatusFile)
                root.loadBand();
        }
    }

    Component.onCompleted: {
        if (root.backend) {
            root.backend.watch(root.backend.wallpaperStatusFile);
            root.loadBand();
        }
    }

    // With several displays: which display the auto-hide mode and the background are for (each display has its own bar).
    DisplayScopeState {
        id: barScope
        store: root.store
        backend: root.backend
        group: "menubar"
        schema: SettingsContract.MENUBAR_SCHEMA
    }
    property alias displays: barScope.displays
    property alias displayId: barScope.displayId

    // The auto-hide mode and the background can differ per display (each display has its own bar): they sit in the group the
    // display pop-up opens; the rest of the pane is the same on every display.
    ScopeGroup {
        scope: barScope
        title: qsTr("Menu Bar settings for")
        appliesToOne: qsTr("Automatically hide and show, and the background, apply to the menu bar of %1 only.")
        appliesToAll: qsTr("Automatically hide and show, and the background, apply to the menu bar of every display that has no setting of its own.")
        // Shown while the wallpaper forces the band, whatever the switch says (ADR-0016 section 7: the band turns on by itself).
        footnote: root.bandForced && !barScope.scoped("showBackground") ? qsTr("The wallpaper is too busy under the menu bar for its text to be read, so a background is shown.") : ""

        SettingsRow {
            title: qsTr("Automatically hide and show the menu bar")
            ComboBox {
                inline: true
                accessibleName: qsTr("Automatically hide and show the menu bar")
                model: [{id: "always", text: qsTr("Always")}, {id: "desktop", text: qsTr("On Desktop Only")}, {id: "fullscreen", text: qsTr("In Full Screen Only")}, {id: "never", text: qsTr("Never")}]
                value: barScope.scoped("autoHide")
                onPicked: id => barScope.setScoped({"autoHide": id}, false)
            }
        }

        SettingsRow {
            title: qsTr("Show menu bar background")
            Toggle {
                accessibleName: qsTr("Show menu bar background")
                checked: barScope.scoped("showBackground")
                onToggled: c => barScope.setScoped({"showBackground": c}, false)
            }
        }
    }

    SettingsGroup {
        SettingsRow {
            title: qsTr("Recent documents and apps")
            ComboBox {
                inline: true
                accessibleName: qsTr("Recent documents and apps")
                // The choices are None, 5, 10, 15, 20, 30, 50; a stored value outside them (hand-edited file) is shown as it is.
                model: {
                    const steps = [0, 5, 10, 15, 20, 30, 50];
                    const now = Number(root.store.value("menubar.recentItems"));
                    if (Number.isFinite(now) && steps.indexOf(now) < 0)
                        steps.push(now);
                    steps.sort((a, b) => a - b);
                    return steps.map(n => ({id: String(n), text: n === 0 ? qsTr("None") : String(n)}));
                }
                value: String(root.store.value("menubar.recentItems"))
                onPicked: id => root.store.set("menubar.recentItems", parseInt(id))
            }
        }
    }

    SettingsGroup {
        caption: qsTr("Menu Bar Controls")

        ControlRow {
            title: qsTr("Clock")
            symbol: "clock"
            Button {
                push: true
                text: qsTr("Clock Options…")
                onClicked: root.clockOptionsRequested()
            }
        }

        // The name of the desktop each display shows (a click opens the Overview); on by default.
        ControlRow {
            key: "menubar.showDesktop"
            title: qsTr("Desktop Name")
            symbol: "desktop"
        }

        ControlRow {
            key: "menubar.showSearch"
            title: qsTr("Search")
            symbol: "search"
        }

        ControlRow {
            key: "menubar.showWifi"
            title: qsTr("Wi-Fi")
            symbol: "wifi-3"
        }

        ControlRow {
            visible: root.hasBattery
            key: "menubar.showBattery"
            title: qsTr("Battery")
            symbol: "battery"
            Button {
                push: true
                text: qsTr("Battery Options…")
                onClicked: root.batteryOptionsRequested()
            }
        }

        // Calm (cahier R-4.8.5 and section 13, Q-42) shows its moon while it is on, and a click turns it off.
        ControlRow {
            key: "menubar.showCalm"
            title: qsTr("Calm")
            symbol: "moon"
        }

        ControlRow {
            key: "menubar.showSound"
            title: qsTr("Sound")
            symbol: "volume-3"
        }

        // Shown while a media player has a track; a click opens its controls.
        ControlRow {
            key: "menubar.showNowPlaying"
            title: qsTr("Now Playing")
            symbol: "now-playing"
        }

        // The AI coding subscriptions' limits and token summary; a click opens its popover.
        ControlRow {
            key: "menubar.showAgentUsage"
            title: qsTr("Agent Usage")
            subtitle: qsTr("The limits of your AI coding subscriptions, from Omarchy’s agents. Each service is asked for them while this is on.")
            symbol: "gauge"
        }

        // The Screen Capture control is added to the menu bar from here (owner 2026-11-07): off by default; a click on
        // the item opens the capture toolbar, as Shift-Super-5.
        ControlRow {
            key: "menubar.showScreenCapture"
            title: qsTr("Screen Capture")
            symbol: "capture-selection"
        }

        // The system's AI by her symbol (Q-181, Q-191); her key and Search open the same panel without it.
        ControlRow {
            key: "menubar.showJose"
            title: qsTr("José", "the name of the system's AI")
            subtitle: qsTr("Ask, and say what to do. José’s keyboard shortcut works without this.")
            symbol: "jose"
        }

        // The processor's recent load as a small graph and its figure; a click opens the System Stats popover. Off by default.
        ControlRow {
            key: "menubar.showSystemStats"
            title: qsTr("System Stats")
            subtitle: qsTr("The processor’s load as a small graph. A click shows memory, network, disks and the busiest processes.")
            symbol: "chart-line"
        }

        // A globe whose popover gives the time, daylight and weather of your cities.
        ControlRow {
            key: "menubar.showWorldClock"
            title: qsTr("World Clock")
            subtitle: qsTr("Weather from wttr.in, for the place of each city, asked only while the list is open.")
            symbol: "globe"
        }
    }

    SettingsGroup {
        caption: qsTr("Allow in the Menu Bar")
        footnote: qsTr("Choosing which app may show an item is not available: this switch covers all of them.")

        SettingsRow {
            title: qsTr("Items from apps")
            Toggle {
                accessibleName: qsTr("Show status items of apps in the menu bar")
                checked: root.store.value("menubar.showTrayItems")
                onToggled: c => root.store.set("menubar.showTrayItems", c)
            }
        }
    }
}
