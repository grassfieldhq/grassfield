pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Grassfield.Ui
import qs.menubar
import qs.overlay
import qs.services

// TestDesk is the harness's own singleton, staged into the menubar module (menubar/TestDesk.qml), and `barInstances` the staging's
// own property of MenuBar: qmllint reads the shipped module.
// qmllint disable unqualified missing-property

// The real menu bar (shell/menubar, staged by tests/shell/menubar_keyboard.sh with a PanelWindow stand-in), offscreen, walked by
// the keyboard (R-8.3; docs/specs/menubar.md 2a). The overlay is not mapped here: the harness calls what its key holder
// (BarNav) and the menus call, Popups.stepMenu and the bar's activateFocused, and reads Popups and the bar.
//   - `menubar open focus`: the focus ring on the Grassfield mark, no menu open (popup kind "barnav");
//   - Right walks every item of the bar once, in bar order, and wraps: the titles, the named desktop, the status items, Search,
//     the clock; the ring shows on each; Left from the first item reaches the last;
//   - a cut desktop name shows its tooltip while the ring is on it;
//   - the key holder is named after the item; Return on a title opens its menu; Right from an open menu opens the next menu,
//     and on an item that opens none the menu goes and the ring stays there; from the ring, Right moves the ring only;
//   - Esc: no ring, no menu;
//   - each item that opens a menu, activated from its ring by the key holder, has its menu open a turn later.
// Prints "menubar-keyboard: PASS" or the failures.
ShellRoot {
    id: root

    property var failures: []
    property int step: 0
    property var win: null
    property bool done: false
    property real at: 0
    property int entry: 0
    property int opened: 0
    property var holder: null

    function check(name: string, ok: bool): void {
        if (!ok)
            root.failures.push(name);
    }

    MenuBar {
        id: bar
    }

    Component {
        id: navComponent
        BarNav {}
    }

    function find(item: Item, test: var, out: var): var {
        for (const c of item.children) {
            if (test(c))
                out.push(c);
            root.find(c, test, out);
        }
        return out;
    }
    function barWindow(): var {
        const list = bar.barInstances ?? [];
        return list.length > 0 ? list[0] : null;
    }
    // The shared FocusRing, shown: it has an `outset`. So has the ring of a drop target (DropRing), which also has `refused` and is there, clear, all the time.
    function isFocusRing(c: Item): bool {
        return c.outset !== undefined && c.refused === undefined && c.visible;
    }

    // The shown focus ring inside a bar item.
    function ringShown(button: Item): bool {
        return root.find(button, c => root.isFocusRing(c), []).length > 0;
    }
    function anyRing(): bool {
        return root.find(root.win.contentItem, c => root.isFocusRing(c), []).length > 0;
    }
    function nameOf(button: Item): string {
        return button ? (button.objectName !== "" ? button.objectName : button.accessibleName) : "none";
    }

    function finish(): void {
        if (root.done)
            return;
        root.done = true;
        Popups.close();
        console.log(root.failures.length === 0 ? "menubar-keyboard: PASS" : "menubar-keyboard: FAIL " + root.failures.join("; "));
        Qt.quit();
    }

    Timer {
        interval: 60000
        running: true
        onTriggered: {
            root.check("finished in time (step " + root.step + ")", false);
            root.finish();
        }
    }

    Timer {
        interval: 100
        repeat: true
        running: true
        onTriggered: {
            if (root.step === 0) {
                root.win = root.barWindow();
                if (!root.win)
                    return;
                TestDesk.label = "Projets de l’été, recherches et lectures du soir";
                root.step = 1;
                root.at = Date.now();
                return;
            }
            if (root.step === 1) {
                if (Date.now() - root.at < 300)
                    return;
                const entries = root.win.navEntries();
                const names = entries.map(t => root.nameOf(t.button));
                root.check("the cycle holds the named desktop (" + names.join(", ") + ")", names.indexOf("menubar-desktop") >= 0);
                root.check("and Search", names.indexOf("menubar-search") >= 0);
                root.check("and the clock", entries.some(t => t.button.accessibleName.indexOf("Date and time") === 0));
                root.check("the items that open no menu are in it", entries.some(t => t.kind === "button"));
                root.check("no ring before the keyboard", !root.anyRing());

                root.win.popup("focus");
                root.check("focus: the bar's keyboard mode (" + Popups.kind + ")", Popups.kind === "barnav");
                root.check("on the Grassfield mark (" + root.nameOf(root.win.navButton) + ")", root.nameOf(root.win.navButton) === "menubar-system");
                root.check("with the ring", root.win.navButton !== null && root.ringShown(root.win.navButton));
                root.check("and no menu", Popups.kind !== "system");

                // Right, once round the bar.
                const seen = [root.nameOf(root.win.navButton)];
                let ringEach = true;
                let onlyRing = true;
                let tipOnDesktop = false;
                for (let i = 0; i < entries.length; i++) {
                    Popups.stepMenu(1);
                    onlyRing = onlyRing && Popups.kind === "barnav";
                    const b = root.win.navButton;
                    ringEach = ringEach && b !== null && root.ringShown(b) && root.find(root.win.contentItem, c => root.isFocusRing(c), []).length === 1;
                    if (root.nameOf(b) === "menubar-desktop")
                        tipOnDesktop = root.win.barTipWanted && root.win.tipText === TestDesk.label;
                    seen.push(root.nameOf(b));
                }
                console.info("menubar-keyboard walk: " + seen.join(", "));
                root.check("Right visits every item once and wraps (" + seen.join(", ") + ")", seen.length === names.length + 1 && seen.slice(0, names.length).join() === names.join() && seen[names.length] === names[0]);
                root.check("one ring, on the item, at every step", ringEach);
                root.check("with no menu open, Right moves the ring only", onlyRing);
                root.check("a cut desktop name shows its tooltip under the ring", tipOnDesktop);
                Popups.stepMenu(-1);
                root.check("Left from the first item reaches the last (" + root.nameOf(root.win.navButton) + ")", root.nameOf(root.win.navButton) === names[names.length - 1]);

                // The key holder the overlay maps for "barnav".
                Popups.stepMenu(1);
                const nav = navComponent.createObject(null);
                root.check("the key holder is named after the item (" + (nav ? nav.spokenName : "none") + ")", nav !== null && nav.spokenName === root.win.navButton.accessibleName);
                nav.activate();
                root.check("Return on the mark opens its menu (" + Popups.kind + ")", Popups.kind === "system");
                root.check("and the ring goes with the menu", root.win.navButton === null && !root.anyRing());
                nav.destroy();

                // From the open menu, Right: the next menus open in turn, until an item that opens none takes the ring.
                let first = -1;
                for (let i = 1; i < entries.length; i++) {
                    if (entries[i].kind === "button") {
                        first = i;
                        break;
                    }
                }
                let menusOpened = true;
                for (let i = 1; i <= first; i++) {
                    Popups.stepMenu(1);
                    if (i < first)
                        menusOpened = menusOpened && Popups.kind !== "barnav" && Popups.kind !== "" && root.win.isEntryOpen(entries[i]);
                }
                root.check("Right from an open menu opens the next menus", menusOpened);
                root.check("an item that opens no menu takes the ring (" + root.nameOf(root.win.navButton) + ")", Popups.kind === "barnav" && root.win.navButton === entries[first].button);

                Popups.close();
                root.check("Esc: no ring, no menu", Popups.kind === "" && root.win.navButton === null && !root.anyRing());
                root.entry = 0;
                root.step = 2;
                return;
            }
            // Every item that opens a menu, opened from its ring by its key holder, alive as the overlay keeps it: the menu is still
            // there a turn later (A8-24: the holder closed it as its item left the payload).
            if (root.step === 2) {
                const entries = root.win.navEntries();
                if (root.holder !== null) {
                    root.check("the menu of " + root.nameOf(entries[root.entry].button) + " opens from the ring and stays (" + Popups.kind + ")", Popups.kind !== "" && Popups.kind !== "barnav" && root.win.isEntryOpen(entries[root.entry]));
                    root.holder.destroy();
                    root.holder = null;
                    Popups.close();
                    root.entry++;
                }
                while (root.entry < entries.length && entries[root.entry].kind === "button")
                    root.entry++;
                if (root.entry >= entries.length) {
                    root.check("menus were opened from the ring (" + root.opened + ")", root.opened > 1);
                    root.finish();
                    return;
                }
                root.win.popup("focus");
                for (let i = 0; i < root.entry; i++)
                    Popups.stepMenu(1);
                root.holder = navComponent.createObject(null);
                root.holder.activate();
                root.opened++;
            }
        }
    }
}
