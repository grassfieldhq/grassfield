import QtQuick
import QtTest
import "../../shell/dock/AutoHide.js" as AutoHide

// The Dock's press hold (the auto-hide `hold` inhibitor), headless: the tiles are delegates of a Repeater over a ListModel, as in
// Dock.qml, and the pressed tile is kept as Dock.qml keeps it (an Item property set through AutoHide.pressHolder). A rebuild that
// moves or removes the pressed tile during its press must not leave the hold on (owner report 2026-12-18: after Remove from Dock
// the Dock stayed out until the next click on a tile).
TestCase {
    name: "DockPressHold"
    when: windowShown

    Item {
        id: host
        width: 400
        height: 60

        property Item pressedTile: null
        readonly property bool holding: pressedTile !== null

        ListModel {
            id: tiles
        }

        Repeater {
            id: repeater
            model: tiles
            delegate: Item {
                required property int index
                required property string key
                width: 40
                height: 40
            }
        }
    }

    function init() {
        host.pressedTile = null;
        tiles.clear();
        for (const k of ["files", "a", "b", "c"])
            tiles.append({key: k});
        compare(repeater.count, 4);
    }

    function press(tile, pressed) {
        host.pressedTile = AutoHide.pressHolder(host.pressedTile, tile, pressed);
    }

    function test_pressAndRelease() {
        const t = repeater.itemAt(2);
        press(t, true);
        verify(host.holding);
        press(t, false);
        verify(!host.holding);
    }

    // A tile before the pressed one goes away during the press: the pressed tile's index changes, its release still ends the hold.
    function test_releaseAfterIndexShift() {
        const t = repeater.itemAt(2);
        press(t, true);
        tiles.remove(1);
        compare(repeater.itemAt(1), t);
        press(t, false);
        verify(!host.holding);
    }

    // A tile added before the pressed one (an app opened during the click): the same.
    function test_releaseAfterInsertBefore() {
        const t = repeater.itemAt(1);
        press(t, true);
        tiles.insert(0, {key: "new"});
        compare(repeater.itemAt(2), t);
        press(t, false);
        verify(!host.holding);
    }

    // The pressed tile itself is removed (Remove from Dock): its release never comes, and the hold ends with the tile.
    function test_pressedTileRemoved() {
        press(repeater.itemAt(3), true);
        verify(host.holding);
        tiles.remove(3);
        tryVerify(() => !host.holding, 1000);
    }

    // Another tile's release does not end the hold of the pressed one.
    function test_otherReleaseKeepsHold() {
        const held = repeater.itemAt(1);
        press(held, true);
        press(repeater.itemAt(2), false);
        compare(host.pressedTile, held);
    }
}
