pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.overlay.controlcenter
import qs.services

// Two phones that change places (the sorted order puts the one that is connected first) while the keyboard is on an action of the
// second: the row under the focus must stay that phone's, or Return asks the other one. Once the keyboard is gone the list takes the
// sorted order. Prints "connect-order: PASS" or the failures.
ShellRoot {
    id: root

    property var failures: []
    property int step: 0

    function check(name: string, ok: bool): void {
        if (!ok)
            root.failures.push(name);
    }

    function phone(id: string): var {
        return {id: id, name: id, kind: "phone", reachable: true, battery: 50, charging: false, can: ["ring", "files"]};
    }

    function order(): string {
        return list.rows.map(r => r.id).join();
    }

    // The first thing of the device at `index` that takes the keyboard.
    function stop(index: int): var {
        const devices = list.children.filter(c => c.objectName === "device");
        const find = item => {
            if (item.activeFocusOnTab && item.visible)
                return item;
            for (const c of item.children) {
                const found = find(c);
                if (found)
                    return found;
            }
            return null;
        };
        return find(devices[index]);
    }

    Window {
        id: win

        visible: true
        width: 400
        height: 600

        Item {
            id: elsewhere
            focus: true
        }

        ConnectList {
            id: list
            // Away from the corner, where the pointer of an offscreen window is.
            x: 50
            y: 50
            width: parent.width - 2 * x
        }
    }

    Timer {
        interval: 200
        repeat: true
        running: true
        onTriggered: {
            switch (root.step) {
            case 0:
                win.requestActivate();
                Connect.devices = [root.phone("one"), root.phone("two")];
                break;
            case 1:
                root.check("two devices (" + root.order() + ")", root.order() === "one,two");
                root.stop(1).forceActiveFocus();
                break;
            case 2:
                root.check("the keyboard is on the second", list.held);
                Connect.devices = [root.phone("two"), root.phone("one")];
                break;
            case 3:
                root.check("they stay in place under it (" + root.order() + ")", root.order() === "one,two");
                elsewhere.forceActiveFocus();
                break;
            case 4:
                root.check("let go, they take their order (" + root.order() + ")", root.order() === "two,one");
                console.log(root.failures.length === 0 ? "connect-order: PASS" : "connect-order: FAIL " + root.failures.join("; "));
                Qt.quit();
                return;
            }
            root.step++;
        }
    }
}
