import QtQuick
import QtTest
import "../../ui/Grassfield/Ui/UninstallLogic.js" as Uninstall

// Deleting an app from the launcher and Files (ADR-0046): the Store's answer read fail-closed, what is removable and why not,
// the arguments handed to the Store, and the delete mode that stands still (UI audit of 2026-12-09, 5.7; owner decision Q-35:
// no rocking; the plates of Mist and the Remove buttons are read in tests/unit/tst_shellforms.qml). The only alert is the
// Store's (tst_storeoperations.qml).
TestCase {
    name: "Uninstall"

    readonly property string answer: JSON.stringify({version: 1, entries: {
            "gparted.desktop": {app: "gparted", name: "GParted", block: ""},
            "chromium.desktop": {app: "chromium", name: "Chromium", block: "omarchy"},
            "org.grassfield.Files.desktop": {app: "org.grassfield.Files", name: "Files", block: "grassfield"},
            "gcr-viewer.desktop": {app: "gcr", name: "Certificate Viewer", block: "dependency"},
            "linux-thing.desktop": {app: "x", name: "X", block: "system"},
            "com.obsproject.Studio.desktop": {app: "obs-studio", name: "OBS Studio", block: ""}
        }})

    function test_parseAndRemovable() {
        const map = Uninstall.parse(answer);
        verify(Uninstall.removable(map, "gparted"), "an id without .desktop");
        verify(Uninstall.removable(map, "gparted.desktop"), "an id with it");
        verify(Uninstall.removable(map, "com.obsproject.Studio"));
        verify(!Uninstall.removable(map, "chromium"), "Omarchy's own app");
        verify(!Uninstall.removable(map, "org.grassfield.Files"), "Grassfield's own app shows no x");
        verify(!Uninstall.removable(map, "gcr-viewer"), "pulled in by another app");
        verify(!Uninstall.removable(map, "linux-thing"), "the system");
        verify(!Uninstall.removable(map, "unknown"), "an app the Store does not know");
        verify(!Uninstall.removable(map, ""));
        verify(!Uninstall.removable(null, "gparted"));
    }

    function test_failClosed() {
        const bad = ["", "not json", "[]", "{}", '{"version":2,"entries":{}}', '{"version":1}', '{"version":1,"entries":[]}',
                     '{"version":1,"entries":{"a.desktop":{"app":1,"block":""}}}', '{"version":1,"entries":{"a.desktop":{"app":"a"}}}',
                     '{"version":1,"entries":{"../x.desktop":{"app":"a","name":"A","block":""}}}',
                     '{"version":1,"entries":{"a b.desktop":{"app":"a","name":"A","block":""}}}', null, undefined, 5];
        for (const text of bad)
            verify(Object.keys(Uninstall.parse(text)).length === 0, "refused: " + text);
        verify(Object.keys(Uninstall.parse("x".repeat(5 * 1024 * 1024))).length === 0, "too long");
        compare(Uninstall.entryKey("a/b"), "");
        compare(Uninstall.entryKey("x.desktop"), "x");
        compare(Uninstall.entryKey("a\nb"), "");
    }

    function test_reasons() {
        const map = Uninstall.parse(answer);
        compare(Uninstall.reason(map, "gparted"), "");
        compare(Uninstall.reason(map, "chromium"), "Part of Omarchy.");
        compare(Uninstall.reason(map, "org.grassfield.Files"), "Part of Grassfield.");
        compare(Uninstall.reason(map, "linux-thing"), "Part of the system.");
        compare(Uninstall.reason(map, "gcr-viewer"), "Installed with another app.");
        compare(Uninstall.reason(map, "nothing"), "The Store does not manage this app.");
        compare(Uninstall.reason({"x": {app: "x", name: "X", block: "protected"}}, "x"), "Removing it would also remove part of the system.");
    }

    function test_storeArguments() {
        compare(JSON.stringify(Uninstall.storeArguments("gparted")), '["--page","uninstall:gparted.desktop"]');
        compare(JSON.stringify(Uninstall.storeArguments("org.x.App.desktop")), '["--page","uninstall:org.x.App.desktop"]');
        compare(Uninstall.storeArguments("a b"), null);
        compare(Uninstall.storeArguments("--page"), null, "an option is never an id");
        compare(Uninstall.storeArguments(""), null);
    }

    // The delete mode stands still: the rocking it had is retired with its clock (the icons never move to say a mode is on).
    function test_theDeleteModeStandsStill() {
        compare(typeof Uninstall.jiggleAngle, "undefined", "no rocking left to call");
    }
}
