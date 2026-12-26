import QtQuick
import Grassfield.Ui
import qs.platform
import qs.services

// The Input menu (the input source's abbreviation in the menu bar, popup kind "input"): the input sources with a check on the
// one in use, a separator, Emoji & Characters… (the character popover, as Control-Super-Space opens it; owner decision Q-25,
// ADR-0045 OC-3) and Open Keyboard Settings… (Settings > Keyboard, where Input Sources is edited).
// The input methods in use (Japanese, Chinese, Korean: fcitx5's) follow the layouts.
// Choosing a source switches every keyboard (InputSource.selectEntry); Control-Space and Control-Option-Space do the same from the
// keyboard (config/hypr/grassfield/bindings.lua).
PopupMenu {
    id: root

    accessibleName: qsTr("Input menu")
    currentIndex: -1

    model: InputSource.entries.map((entry, i) => ({
                id: "source-" + i,
                text: InputSource.entryName(entry),
                checked: i === InputSource.activeEntry
            })).concat([
        {
            id: "separator",
            separator: true
        },
        {
            id: "emoji",
            // Owner decision Q-25: Grassfield's own name for the character popover; the ellipsis says that it opens a panel.
            text: qsTr("Emoji & Characters…")
        },
        {
            id: "settings",
            text: qsTr("Open Keyboard Settings…")
        }
    ])

    onCloseRequested: Popups.close()
    onMenuStepRequested: direction => Popups.stepMenu(direction)

    onActivated: item => {
        let chosen = -1;
        if (item.id === "settings")
            SettingsApp.openSection("keyboard");
        else if (item.id === "emoji")
            // The panel opens at the pointer once its place is known; by then this menu has closed and the keyboard is back on
            // the window it opened over, which receives the choice (Emoji.currentTarget).
            Emoji.toggle();
        else if (item.id.indexOf("source-") === 0)
            chosen = Number(item.id.slice(7));
        Popups.close();
        // Once the window under the menu has the keyboard back: fcitx5 turns a method on for the window that has it.
        if (chosen >= 0)
            InputSource.selectEntryLater(chosen);
    }
}
