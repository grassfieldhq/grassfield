pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/files/qml" as FilesQml
import "rings.js" as Rings

// The keyboard's ring is drawn outside its control: a view that clips leaves it its room, or it is cut (docs/design-system.md section 11;
// VQ-075). The views that can be made alone are here; the ones of a window, in that window's test (Rings.cut there too), and the shell's in
// tests/shell/whole_rings.sh.
TestCase {
    id: testCase
    name: "WholeRings"
    when: windowShown
    visible: true
    width: 600
    height: 400

    function test_theRoomIsWhatTheRingTakes_data() {
        return [{tag: "1x", ratio: 1, room: 5}, {tag: "1.25", ratio: 1.25, room: 7 / 1.25}, {tag: "1.5", ratio: 1.5, room: 8 / 1.5}, {tag: "2x", ratio: 2, room: 5}];
    }

    function test_theRoomIsWhatTheRingTakes(data) {
        const ring = createTemporaryObject(ringComponent, testCase, {pixelRatio: data.ratio});
        fuzzyCompare(ring.outset, data.room, 0.001);
        fuzzyCompare(PixelGrid.ringRoom(Tokens.controlFocusOutline, Tokens.controlFocusGap, data.ratio), ring.outset, 0.001);
    }

    Component {
        id: ringComponent
        FocusRing {}
    }

    // The checker itself.
    function test_aCutRingIsSeen() {
        const box = createTemporaryObject(boxComponent, testCase);
        compare(Rings.shown(box).length, 1);
        compare(Rings.cut(Rings.shown(box)[0]), box.control.outset - 2);
        box.control.parent.x = 20;
        compare(Rings.cut(Rings.shown(box)[0]), box.control.outset - 2, "the top still");
        box.control.parent.y = 20;
        compare(Rings.cut(Rings.shown(box)[0]), 0);
    }

    Component {
        id: boxComponent
        Item {
            property alias control: boxRing
            width: 100
            height: 100
            clip: true

            Item {
                x: 2
                y: 2
                width: 40
                height: 20

                FocusRing {
                    id: boxRing
                }
            }
        }
    }

    // Files' path bar: the ring of the first part was cut at the left and above and under it.
    function test_thePathBar() {
        const bar = createTemporaryObject(pathComponent, testCase);
        const stops = [];
        (function walk(item) {
            for (const child of item.children) {
                if (child.activeFocusOnTab)
                    stops.push(child);
                walk(child);
            }
        })(bar);
        compare(stops.length, 6);
        for (const stop of stops) {
            stop.forceActiveFocus(Qt.TabFocusReason);
            tryVerify(() => Rings.shown(bar).length === 1);
            compare(Rings.cut(Rings.shown(bar)[0]), 0, stop.Accessible.name);
        }
    }

    Component {
        id: pathComponent
        FilesQml.PathBar {
            width: 320
            height: implicitHeight
            tab: QtObject {
                property bool fileSearch: false
                property var app: null
                property var segments: ["/", "a folder", "another folder", "a third folder", "a fourth one", "the last folder"].map((label, i) => ({label: label, url: "file:///" + i}))
                function navigate(url, keep) {}
            }
        }
    }
}
