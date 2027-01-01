import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/settings/qml" as SettingsQml

// José shows where a setting is (apps/settings/qml/Here.qml, ADR-0127 D-6): beside the row, until the person has used it, in sight, and never in the way of the pointer.
TestCase {
    id: testCase
    name: "SettingsHere"
    width: 508
    height: 400
    visible: true
    when: windowShown

    Component {
        id: pageComponent
        SettingsQml.SettingsPage {
            id: page
            property alias toggle: toggle
            property alias next: next
            width: 508
            height: 400
            title: "A page"
            scarf: "green"

            SettingsQml.SettingsGroup {
                Repeater {
                    model: 12
                    SettingsQml.SettingsRow {
                        title: "Another"
                    }
                }
            }
            SettingsQml.SettingsGroup {
                SettingsQml.SettingsRow {
                    place: "one"
                    title: "One"
                    Toggle {
                        id: toggle
                        accessibleName: "One"
                    }
                }
                SettingsQml.SettingsRow {
                    place: "two"
                    title: "Two"
                    Toggle {
                        id: next
                        accessibleName: "Two"
                        property int clicks: 0
                        onToggled: next.clicks++
                    }
                }
            }
        }
    }

    function test_here(): void {
        const page = createTemporaryObject(pageComponent, testCase);
        const here = findChild(page, "josesHere");
        verify(!here.visible);
        verify(page.showPlace("one", true));
        tryVerify(() => here.visible && here.row !== null);
        compare(here.text, "Here. One click.");
        compare(here.row.place, "one");
        verify(!here.row.marked, "her line is the mark");
        // Row and plate in sight.
        tryVerify(() => here.mapToItem(page, 0, here.height + here.plateHeight).y <= page.height);
        // Its line comes to the whole row.
        const line = findChild(here, "hereLine");
        tryVerify(() => Math.abs(line.width - (here.row.width - 2 * Tokens.settingsRowInset)) < 1);
        // A click goes to what is under it, and she is gone once the setting is used.
        mouseClick(page.toggle);
        tryVerify(() => !here.visible);
    }

    function test_another(): void {
        const page = createTemporaryObject(pageComponent, testCase);
        const here = findChild(page, "josesHere");
        verify(page.showPlace("two", true));
        compare(here.text, "Here. One click.");
        // A search leads elsewhere: the mark, without her.
        verify(page.showPlace("one"));
        verify(!here.visible);
        verify(!page.showPlace("none", true));
        verify(!here.visible);
    }

    // Her words hide the setting that comes after: a press on them changes nothing, and puts her away.
    function test_through(): void {
        const page = createTemporaryObject(pageComponent, testCase);
        const here = findChild(page, "josesHere"), plate = findChild(here, "herePlate");
        for (const at of [0.1, 0.5, 0.9]) {
            verify(page.showPlace("one", true));
            tryVerify(() => here.visible);
            mouseClick(plate, plate.width * at, plate.height / 2);
            tryVerify(() => !here.visible);
            compare(page.next.clicks, 0);
            verify(!page.next.checked);
        }
    }

    // Reduce Motion: the line is there at once.
    function test_still(): void {
        Appearance.reduceMotion = true;
        const page = createTemporaryObject(pageComponent, testCase);
        const here = findChild(page, "josesHere");
        page.showPlace("two", true);
        const line = findChild(here, "hereLine");
        compare(line.width, here.width - 2 * Tokens.settingsRowInset);
        Appearance.reduceMotion = false;
    }
}
