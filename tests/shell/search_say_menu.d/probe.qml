pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Grassfield.Ui
import qs.jose
import qs.platform
import qs.search
import qs.services

// Say and the menus of the application in front (ADR-0094 D-14; docs/specs/say.md section 5) on the REAL Search, its LocalModel, curl and MenuBridge, against
// stand-ins for Ollama and for the menu bridge (tests/shell/search_say_menu.sh). No compositor here: the probe says which window has the keyboard.
// Prints "search-say-menu: PASS" or the failures.
ShellRoot {
    id: root

    property var failures: []
    property var until: null
    property string waited: ""
    property int ticks: 0

    function check(name: string, ok: bool): void {
        if (!ok)
            failures.push(name + " " + JSON.stringify([Jose.open, root.last]));
    }

    function when(name: string, cond: var, then: var): void {
        waited = name;
        until = {cond: cond, then: then};
        ticks = 0;
    }

    function finish(): void {
        console.log(failures.length === 0 ? "search-say-menu: PASS" : "search-say-menu: FAIL " + failures.join("; "));
        Qt.exit(failures.length === 0 ? 0 : 1);
    }

    Timer {
        interval: 20
        repeat: true
        running: true
        onTriggered: {
            // An error in a step leaves no condition behind: it is a failure too.
            const u = root.until ?? {cond: () => false};
            if (++root.ticks > 300) {
                root.until = null;
                root.check("waited in vain for " + root.waited, false);
                root.finish();
            } else if (u.cond()) {
                root.until = null;
                u.then();
            }
        }
    }

    Search {
        id: search
        showApps: false
        showRecents: false
        showDocuments: false
        showSettings: false
        // As shell.qml does.
        onJose: (text, to, act, by, whole) => Jose.receive(text, to, act, by, whole)
    }

    // As the Overlay does: the window that had the keyboard is remembered while a popup is open.
    Connections {
        target: Popups

        function onActiveChanged(): void {
            if (Popups.active)
                FocusReturn.opened("popup");
            else
                FocusReturn.closed("popup", false);
        }
    }

    readonly property var last: Jose.last

    // A button, once the time to read is over.
    function press(id: string): void {
        Jose.since = 0;
        Jose.run(id);
    }

    // The window in front when Search opens: there is no compositor here.
    property string front: ""
    function show(): void {
        if (!search.open)
            search.show("");
        FocusReturn.previous = {address: root.front, workspaceId: 1, gen: FocusReturn.generation};
    }

    // Opens Search over the window `address`, which had the keyboard and whose menus the bar shows.
    function over(address: string, then: var): void {
        MenuBridge.handlePluginEvent(JSON.stringify({v: "gfc/1", type: "appmenu", address: address, service: ":1.7", path: "/MenuBar", pid: 42}));
        root.front = "0x" + address;
        root.show();
        MenuBridge.setWindow(address);
        when("the menus of " + address, () => MenuBridge.itemsWindow === address, then);
    }

    // Says `text` through its row, as Return does, then goes on once the last answer is there.
    // What to change in the menus before the next sentence, null for nothing.
    property var changed: null
    function say(text: string, then: var): void {
        // The menus are there before the sentence, as on a computer where the window is in front.
        if (root.front === "0x1a" && (!search.open || MenuBridge.itemsWindow !== "1a")) {
            over("1a", () => root.say(text, then));
            return;
        }
        if (root.changed !== null)
            root.changed();
        root.changed = null;
        root.show();
        search.setQuery(text);
        const row = search.items.find(i => i.kind === "say");
        check("a row for: " + text, row !== undefined);
        search.activate(row, false);
        when("an answer to: " + text, () => root.last !== null && root.last.state !== "waiting", then);
    }

    // The line was there long enough to be read.
    function read(then: var): void {
        const from = Date.now();
        when("the time to read", () => Date.now() - from > Tokens.panelAlertArmMs + 50, then);
    }

    function shows(name: string, state: string, text: string, message: string, actions: string): void {
        const d = root.last;
        check(name, d !== null && d.state === state && d.text === text && d.message === message && d.actions.map(a => a.id).join(" ") === actions);
    }

    readonly property string cannot: "José can’t do all of this. José sets the appearance, the volume, media, Calm and Night Light, opens an app, a folder or a page of Settings, places windows, writes a memo and starts a capture."
    readonly property string nothing: "José can’t do all of this, and no single command in the menus of the app in front does."

    Component.onCompleted: {
        search.localModel.wanted = "qwen3.5:4b";
        when("the bridge", () => MenuBridge.connected && MenuBridge.helloSent, () => over("1a", () => when("a model", () => search.localModel.model === "qwen3.5:4b", Quickshell.env("SAY_MENU_CLOSED") === "1" ? closed : states)));
    }

    // No model is offered the menus: a sentence that the closed list cannot do ends there.
    function closed(): void {
        say("stop the snails", () => {
            check("the closed list only: " + JSON.stringify(root.last), root.last.state === "done" && root.last.message.startsWith("José can’t do all of this. José sets ") && root.last.actions.map(a => a.id).join() === "ask");
            finish();
        });
    }

    function states(): void {
        say("stop the snails", () => {
            shows("the command, its place and what it does", "done", "• Edit › Snail Mode (can’t be undone)", "It is on now: running this turns it off.", "run");
            Jose.run("run");
            check("a Return as it comes chooses nothing", Jose.open && MenuBridge.pendingActivation === "");
            const mode = (kind, on) => MenuBridge.handleLine(JSON.stringify({type: "menu", window: "1a", revision: 80, items: [{id: 500, type: "standard", label: "Edit", submenu: true, children: [
                {id: 501, type: "standard", label: "Snail Mode", "toggle-type": kind, "toggle-state": on}]}]}));
            root.changed = () => mode("checkmark", 0);
            say("stop the snails", () => {
                shows("one that is off", "done", "• Edit › Snail Mode (can’t be undone)", "It is off now: running this turns it on.", "run");
                root.changed = () => mode("radio", 1);
                say("stop the snails", () => {
                    shows("the choice in use", "done", "• Edit › Snail Mode (can’t be undone)", "It is already the one in use.", "run");
                    say("dark and quit", none);
                });
            });
        });
    }

    function none(): void {
        shows("nothing in the menus either", "done", "", nothing, "ask");
        say("leave the garden", () => {
            shows("a command that is not in the menus is refused", "failed", "", "José’s answer can’t be used, so nothing was run.", "ask");
            say("open the letter", () => {
                shows("a file the application names, on this computer only", "done", "• File › Open Recent › secret divorce letter.odt (can’t be undone)", "Nothing has changed yet.", "run");
                say("at work: dark mode please", () => {
                    shows("what Search does itself is not looked for in the menus", "done", "• Dark Appearance", "Nothing has changed yet.", "run");
                    places();
                });
            });
        });
    }

    // "Side by side" can be about the window, or about what is in it.
    function places(): void {
        say("two tabs side by side", () => {
            shows("the application does it", "done", "• Tabs › Rename Tab (can’t be undone)", "Nothing has changed yet.", "run");
            say("at work: this window on the left", () => {
                shows("it does not: the window is placed, as far as this computer can", "done", "• Move Window: Left (not on this computer now)", "Nothing runs until every line can.", "");
                say("zqx on the left", () => {
                    shows("a window that is named is not looked for in the menus", "done", "• No app is called “zqx”", "Nothing runs until every line can.", "");
                    slow();
                });
            });
        });
    }

    function slow(): void {
        over("1a", () => {
            search.setQuery("never answered in menus");
            search.activate(search.items.find(i => i.kind === "say"), false);
            root.stopped();
        });
    }

    function stopped(): void {
        when("the second request", () => root.last !== null && root.last.message === "Looking in the menus of the app in front…", () => {
            check("it waits, with Stop", root.last.state === "waiting" && root.last.actions.map(a => a.id).join() === "stop");
            read(() => {
                Jose.run("stop");
                shows("stopped", "done", "", "Stopped", "again");
                say("rename the tab", moved);
            });
        });
    }

    // The panel folds, then opens over another window, with a command to read: it is not looked for in the menus of that one.
    function moved(): void {
        shows("a command of the window of the sentence", "done", "• Tabs › Rename Tab (can’t be undone)", "Nothing has changed yet.", "run");
        const there = Jose.front;
        read(() => {
            Jose.front = "2b";
            Jose.run("run");
            shows("another window is in front", "failed", "• Tabs › Rename Tab (can’t be undone)", "Another window is in front now, so nothing was chosen.", "again");
            check("nothing is chosen there", Jose.open && MenuBridge.pendingActivation === "");
            Jose.front = there;
            say("close the tab", stale);
        });
    }

    function stale(): void {
        shows("a command to choose", "done", "• Tabs › Close Tab (can’t be undone)", "Nothing has changed yet.", "run");
        // The menus come again without it while the line is read.
        const kept = MenuBridge.items;
        MenuBridge.handleLine(JSON.stringify({type: "menu", window: "1a", revision: 90, items: [{id: 500, type: "standard", label: "Tabs", submenu: true, children: [
            {id: 501, type: "standard", label: "Rename Tab"}, {id: 12, type: "standard", label: "Close Every Tab"}]}]}));
        read(() => {
            Jose.run("run");
            shows("one whose menu changed is refused", "failed", "• Tabs › Close Tab (can’t be undone)", "This command is no longer in the menus", "again");
            check("and not chosen", Jose.open && MenuBridge.pendingActivation === "");
            MenuBridge.items = kept;
            Jose.run("run");
            check("nor by a second Return, even once it is back", Jose.open && MenuBridge.pendingActivation === "");
            say("close the tab", () => read(() => {
                SessionState.locked = true;
                check("a lock folds the panel", !Jose.open);
                Jose.run("run");
                SessionState.locked = false;
                Jose.clear();
                Jose.run("run");
                check("nothing is chosen behind it, nor once it is forgotten", MenuBridge.pendingActivation === "");
                over("1a", () => say("rename the tab", chosen));
            }));
        });
    }

    function chosen(): void {
        shows("the last one", "done", "• Tabs › Rename Tab (can’t be undone)", "Nothing has changed yet.", "run");
        read(() => {
            Jose.run("run");
            check("José folds for the application", !Jose.open && root.last.message === "Chosen in the menus of the app." && root.last.actions.length === 0 && MenuBridge.pendingActivation !== "");
            when("the choice to leave", () => MenuBridge.pendingActivation === "", () => {
                root.front = "0x3c";
                say("stop the snails", () => {
                    shows("no menus: nothing more is asked", "done", "", root.cannot, "ask");
                    root.front = "0x1a";
                    passedOn();
                });
            });
        });
    }

    // Another program of the person's holds Ollama's port: the sentence goes that way, as the panel says, and the menus go nowhere.
    function passedOn(): void {
        over("1a", () => {
            search.localModel.found = Object.assign({}, search.localModel.found, {by: "ssh"});
            check("no menu to look in", !Models.takes("menus", "") && Models.takes("typed", ""));
            search.localModel.found = Object.assign({}, search.localModel.found, {by: ""});
            check("there again with Ollama itself", Models.takes("menus", ""));
            finish();
        });
    }
}
