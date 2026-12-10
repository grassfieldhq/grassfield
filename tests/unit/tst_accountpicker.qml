import QtQuick
import QtTest
import Grassfield.Ui
import "../../packaging/greetd/ui"

// The login screen's account picker (owner decision Q-31, ADR-0071 A-14; packaging/greetd/ui/AccountPicker.qml): one tile per
// account, the initials and the name (the login name when there is no full name), the keyboard first (arrows, Return, Space,
// Tab out), a click chooses, every tile named.
Item {
    id: host
    width: 1366
    height: 768

    Item {
        id: after
        width: 10
        height: 10
        activeFocusOnTab: true
    }

    AccountPicker {
        id: picker
        y: 100
        maxWidth: host.width
        accounts: [{user: "ada", name: "Ada Lovelace"}, {user: "builder", name: ""}, {user: "grace", name: "Grace Hopper"}]
        tabTarget: after
    }

    SignalSpy {
        id: chosenSpy
        target: picker
        signalName: "chosen"
    }

    TestCase {
        name: "AccountPicker"
        when: windowShown

        function init() {
            chosenSpy.clear();
            picker.currentIndex = 0;
            picker.focusCurrent();
        }

        function tile(i) {
            return picker.currentTile.parent.children.filter(c => c.hasOwnProperty("shownName"))[i];
        }

        function test_tilesAndNames() {
            compare(tile(0).shownName, "Ada Lovelace");
            verify(picker.currentTile === tile(0));
            // An account without a full name shows its login name, and its initials come from it.
            compare(tile(1).shownName, "builder");
            compare(tile(1).Accessible.name, "Account: builder");
            compare(tile(0).Accessible.name, "Account: Ada Lovelace");
            compare(picker.Accessible.name, "Accounts");
            compare(tile(0).width, Tokens.lockAccountTileWidth);
        }

        function test_arrowsMoveAndReturnChooses() {
            verify(tile(0).activeFocus);
            verify(tile(0).visualFocus, "the keyboard ring shows on the tile the picker starts on");
            keyClick(Qt.Key_Right);
            compare(picker.currentIndex, 1);
            verify(tile(1).activeFocus);
            verify(tile(1).visualFocus, "an arrow moves the keyboard ring");
            keyClick(Qt.Key_Right);
            keyClick(Qt.Key_Right);
            compare(picker.currentIndex, 2, "the last tile keeps the keyboard");
            keyClick(Qt.Key_Left);
            compare(picker.currentIndex, 1);
            keyClick(Qt.Key_Return);
            compare(chosenSpy.count, 1);
            compare(chosenSpy.signalArguments[0][0], 1);
            keyClick(Qt.Key_Space);
            compare(chosenSpy.count, 2);
            compare(chosenSpy.signalArguments[1][0], 1);
        }

        function test_tabLeaves() {
            keyClick(Qt.Key_Tab);
            verify(after.activeFocus);
            compare(chosenSpy.count, 0);
        }

        function test_clickChooses() {
            mouseClick(tile(2));
            compare(chosenSpy.count, 1);
            compare(chosenSpy.signalArguments[0][0], 2);
        }

        function test_wrapsWithinTheWidth() {
            picker.maxWidth = 2 * Tokens.lockAccountTileWidth + Tokens.spacingLg;
            compare(picker.perRow, 2);
            compare(picker.implicitWidth, picker.maxWidth);
            tryVerify(() => tile(2).y > tile(0).y, 1000, "the third tile goes to a second row");
            picker.focusCurrent();
            keyClick(Qt.Key_Down);
            compare(picker.currentIndex, 2, "Down reaches the tile below");
            picker.maxWidth = host.width;
            compare(picker.perRow > 2, true);
        }
    }
}
