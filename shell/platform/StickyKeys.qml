pragma Singleton
import QtQuick
import Quickshell.Hyprland
import Grassfield.Ui
import "StickyKeys.js" as Logic

// Sticky Keys (Settings > Accessibility > Keyboard, ADR-0097): the modifier keys that hold for the next key, or until they are pressed
// again, for the menu bar's sign. The compositor plugin says it, only while the option is on; without the plugin the list stays empty.
QtObject {
    id: root

    property var held: ({latched: [], locked: []})
    readonly property var items: Logic.items(root.held, {
        ctrl: qsTr("Ctrl"),
        alt: qsTr("Alt"),
        shift: qsTr("Shift"),
        super: qsTr("Super"),
        altgr: qsTr("AltGr")
    }, Appearance.shortcutStyle)
    readonly property bool holding: root.items.length > 0
    // "Shift, held for the next key. Ctrl, held until you press it again."
    readonly property string spoken: root.items.map(i => i.locked ? qsTr("%1, held until you press it again").arg(i.text) : qsTr("%1, held for the next key").arg(i.text)).join(". ")

    function feed(data: string): void {
        const next = Logic.parse(data);
        if (next !== null)
            root.held = next;
    }

    property Connections events: Connections {
        target: Hyprland

        function onRawEvent(event: HyprlandEvent): void {
            if (event.name === "grassfield")
                root.feed(event.data);
        }
    }
}
