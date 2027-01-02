import QtQuick
import QtTest
import Grassfield.Ui
import "../../shell/services/ClipboardLogic.js" as Logic
import "../../shell/search/ClipboardView.js" as View

// The clipboard history on the shell side (ADR-0034): when a copy may be recorded, which display the helper is given, the
// helper's lines and items, when the paste may be sent and the Lua function sent for it. Pure logic of
// shell/services/ClipboardLogic.js; the helper itself is tests/unit/clipboard-helper and tests/shell/clipboard_helper.sh. And the
// Clipboard view's finish (ClipboardView.previewPlace, and read from the sources: Clear History… confirmed, Q-37; plain words;
// the More button's hit target and fade; the prompt's buttons on Tab; the preview's states; the thumbnails; the notices).
TestCase {
    name: "Clipboard"

    readonly property string us: "\x1f"

    function readRepo(path: string): string {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        return xhr.responseText;
    }

    // The one list (rc7 audit R7-SEC-03), as Clipboard.qml reads it.
    readonly property var protectedList: Logic.parseProtected(readRepo("shell/" + Logic.PROTECTED_FILE))

    function open(over) {
        const s = {
            locked: false,
            helperLocked: false,
            authorizing: false,
            authorizingGrace: false,
            activeClass: "org.gnome.TextEditor",
            protectedClasses: protectedList
        };
        for (const k in over)
            s[k] = over[k];
        return s;
    }

    function test_readOnlyWhenEverythingAllows() {
        verify(Logic.mayRead(open({})));
        verify(!Logic.mayRead(open({locked: true})), "the shell's lock (or its locking phase)");
        verify(!Logic.mayRead(open({helperLocked: true})), "a lock by another program (the compositor's notifier)");
        verify(!Logic.mayRead(open({authorizing: true})), "an authorization request open");
        verify(!Logic.mayRead(open({authorizingGrace: true})), "an authorization request ended less than 2 s ago");
        compare(Logic.AUTH_GRACE_MS, 2000);
        verify(!Logic.mayRead(open({activeClass: "1Password"})), "a protected password manager in front");
        verify(!Logic.mayRead(open({activeClass: "Bitwarden"})));
        verify(!Logic.mayRead(open({activeClass: "chrome-nngceckbapebfimnlniiiahkandclblb-Default"})));
        verify(Logic.mayRead(open({activeClass: ""})), "no window in front");
        // Anything that is not exactly the open value is a refusal (fail closed).
        verify(!Logic.mayRead(open({locked: undefined})));
        verify(!Logic.mayRead(open({authorizingGrace: undefined})));
        verify(!Logic.mayRead(null));
        // The list of password managers unknown (not read yet, unreadable, malformed): nothing is recorded.
        verify(!Logic.mayRead(open({protectedClasses: null})), "no list read yet");
        verify(!Logic.mayRead(open({protectedClasses: undefined})));
        verify(!Logic.mayRead(open({protectedClasses: "^(Bitwarden)$"})), "a string is not the list");
    }

    // R7-SEC-03, one source: the clipboard reads shell/services/protected-classes.txt (Clipboard.qml's FileView on
    // Logic.PROTECTED_FILE) and privacy.lua applies the same file; no copy of the list anywhere else.
    function test_protectedClassesAreOneFile() {
        compare(protectedList, ["^(1[pP]assword|com\\.onepassword\\.OnePassword)$", "^([bB]itwarden)$", ".*nngceckbapebfimnlniiiahkandclblb.*",
            "^(org\\.keepassxc\\.KeePassXC|[kK]ee[pP]ass(XC|xc|X|2)?)$", "^org\\.gnome\\.World\\.Secrets(\\.Devel)?$", "^(me\\.proton\\.Pass|[pP]roton[ -]?[pP]ass)$", "^[eE]npass$", "^org\\.gnome\\.seahorse\\.Application$", "^(org\\.kde\\.)?kwalletmanager[56]?$",
            "^org\\.grassfield\\.Passwords$"]);
        // S2-22: the managers one installs from the Store, by the ids and classes they give their windows.
        for (const cls of ["org.keepassxc.KeePassXC", "keepassxc", "KeePassXC", "KeePass2", "org.gnome.World.Secrets", "Proton Pass", "proton-pass", "me.proton.Pass", "Enpass",
                           "org.gnome.seahorse.Application", "org.kde.kwalletmanager", "org.kde.kwalletmanager5", "org.grassfield.Passwords"])
            verify(Logic.isProtectedClass(cls, protectedList), cls);
        for (const cls of ["org.gnome.World.SecretsKeeper", "keepass-notes", "proton-mail", "org.gnome.TextEditor", "kwalletmanagerx"])
            verify(!Logic.isProtectedClass(cls, protectedList), cls);
        const lua = readRepo("config/hypr/grassfield/privacy.lua");
        verify(lua.indexOf('M.builtin_file = shell_dir .. "/services/protected-classes.txt"') >= 0, "privacy.lua reads the shell's file");
        // privacy.lua keeps a fallback for an unreadable file (rc7 security review): the same strings as the file, Lua-escaped.
        const block = lua.slice(lua.indexOf("local FALLBACK = {"), lua.indexOf("}\n", lua.indexOf("local FALLBACK = {")) + 1);
        const fallback = [];
        const re = /"([^"]+)"/g;
        let m;
        while ((m = re.exec(block)) !== null)
            fallback.push(m[1].replace(/\\(.)/g, "$1"));
        compare(fallback, protectedList, "privacy.lua's fallback is the file's list");
        const outside = lua.slice(0, lua.indexOf("local FALLBACK = {")).concat(lua.slice(lua.indexOf("}\n", lua.indexOf("local FALLBACK = {"))));
        verify(outside.indexOf("nngceck") < 0 && outside.indexOf("onepassword") < 0, "no other copy in privacy.lua");
        const qml = readRepo("shell/services/Clipboard.qml");
        verify(qml.indexOf("path: Quickshell.shellPath(Logic.PROTECTED_FILE)") >= 0, "Clipboard.qml reads the same file");
        verify(qml.indexOf("protectedClasses: root.protectedClasses") >= 0, "and decides with it");
        const js = readRepo("shell/services/ClipboardLogic.js");
        verify(js.indexOf("nngceck") < 0 && js.indexOf("onepassword") < 0, "ClipboardLogic.js holds no copy of the list");
    }

    function test_protectedListParsing() {
        compare(Logic.parseProtected("# a comment\n\n  ^(A)$  \n^(B)$\n"), ["^(A)$", "^(B)$"]);
        compare(Logic.parseProtected("# only comments\n\n"), null, "no regex line: unknown");
        compare(Logic.parseProtected("^(A)$\n([unclosed\n"), null, "a line that is not a regex: the whole list is unknown");
        compare(Logic.parseProtected("x".repeat(257)), null, "a line over 256 characters");
        let many = "";
        for (let i = 0; i < 65; i++)
            many += "^(App" + i + ")$\n";
        compare(Logic.parseProtected(many), null, "more than 64 lines");
        compare(Logic.parseProtected(undefined), null);
        verify(Logic.isProtectedClass("anything", null), "an unknown list protects every window");
    }

    // R7-SEC-03: the list is Omarchy 4.5.0's (1Password 8.12's reverse-DNS app id, Bitwarden either case, the Bitwarden
    // extension in any browser and profile), and still covers every class Omarchy 4.0.6's list matched.
    function test_protectedClassesFollowOmarchy45() {
        for (const cls of ["1Password", "1password", "com.onepassword.OnePassword", "Bitwarden", "bitwarden",
                           "chrome-nngceckbapebfimnlniiiahkandclblb-Default", "chrome-nngceckbapebfimnlniiiahkandclblb-Profile_1",
                           "brave-nngceckbapebfimnlniiiahkandclblb-Default", "msedge-nngceckbapebfimnlniiiahkandclblb-Default"]) {
            verify(Logic.isProtectedClass(cls, protectedList), cls + " is a protected password manager");
            verify(!Logic.mayRead(open({activeClass: cls})), "no copy is recorded while " + cls + " is in front");
        }
        for (const cls of ["org.gnome.TextEditor", "com.onepassword.OnePasswordX", "xcom.onepassword.OnePassword", "1Passwords",
                           "Bitwardens", "firefox", "chromium"])
            verify(!Logic.isProtectedClass(cls, protectedList), cls + " is not a password manager");
    }

    function test_terminalTestIsForwardingLuas() {
        const lua = readRepo("config/hypr/grassfield/forwarding.lua");
        // The whole table, over its lines, without its comment lines.
        const start = lua.indexOf("local TERMINAL_CLASSES = {");
        verify(start >= 0, "forwarding.lua has TERMINAL_CLASSES");
        const line = lua.slice(start, lua.indexOf("}", start)).split("\n").filter(l => !l.trim().startsWith("--")).join("\n");
        const classes = [];
        const re = /"([^"]+)"/g;
        let m;
        while ((m = re.exec(line)) !== null)
            classes.push(m[1]);
        compare(classes.join(" "), Logic.TERMINAL_CLASSES.join(" "));
        verify(lua.indexOf("class:find(\"^org%.omarchy%.\")") >= 0 && lua.indexOf("class:find(\"^tui%.\")") >= 0, "the prefixes are forwarding.lua's");
        compare(Logic.TERMINAL_PREFIXES.join(" "), "org.omarchy. tui.");
        verify(Logic.isTerminalClass("Alacritty"));
        verify(Logic.isTerminalClass("org.omarchy.terminal"));
        verify(Logic.isTerminalClass("TUI.float"));
        verify(!Logic.isTerminalClass("org.gnome.TextEditor"));
        verify(!Logic.isTerminalClass("kittyish"));
    }

    function test_displayIsOnlyTheOneGiven() {
        // A dev session: only GRASSFIELD_CLIPBOARD_DISPLAY, absolute; never the session's WAYLAND_DISPLAY.
        compare(Logic.displayPath(true, "", "/run/user/1000", "wayland-1"), "");
        compare(Logic.displayPath(true, "wayland-2", "/run/user/1000", "wayland-1"), "");
        compare(Logic.displayPath(true, "/run/user/1000/wayland-2", "/run/user/1000", "wayland-1"), "/run/user/1000/wayland-2");
        // A real session: the session's socket.
        compare(Logic.displayPath(false, "/tmp/x", "/run/user/1000", "wayland-1"), "/run/user/1000/wayland-1");
        compare(Logic.displayPath(false, "", "/run/user/1000/", "/abs/wayland-9"), "/abs/wayland-9");
        compare(Logic.displayPath(false, "", "", "wayland-1"), "");
        compare(Logic.displayPath(false, "", "relative", "wayland-1"), "");
        compare(Logic.displayPath(false, "", "/run/user/1000", "../wayland-1"), "");
        compare(Logic.runtimeDir("/run/user/1000", "/run/user/1000/wayland-1"), "/run/user/1000/grassfield/clipboard-wayland-1");
        compare(Logic.runtimeDir("/run/user/1000", "/tmp/a b"), "/run/user/1000/grassfield/clipboard-a_b");
        compare(Logic.runtimeDir("", "/run/user/1000/wayland-1"), "");
    }

    // The clear times given to the helper (--cleared-at, CH <ms>): whole milliseconds, digits only, 0 for anything else.
    function test_clearTimeArg() {
        compare(Logic.clearTimeArg(1792832460000), "1792832460000");
        compare(Logic.clearTimeArg(5000.7), "5000");
        compare(Logic.clearTimeArg(0), "0");
        compare(Logic.clearTimeArg(-5), "0");
        compare(Logic.clearTimeArg(NaN), "0");
        compare(Logic.clearTimeArg("x"), "0");
        compare(Logic.clearTimeArg(1e21), "0", "never 1e+21");
        compare(Logic.clearTimeArg(undefined), "0");
    }

    function test_retention() {
        compare(Logic.retentionMs("30m"), 1800000);
        compare(Logic.retentionMs("8h"), 28800000);
        compare(Logic.retentionMs("7d"), 604800000);
        compare(Logic.retentionMs("forever"), 28800000);
        const schema = JSON.parse(readRepo("config/schema/grassfield.schema.json"));
        const r = schema.properties.search.properties.clipboard.properties.retention;
        compare(r.enum.join(","), "30m,8h,7d");
        compare(r["default"], "8h");
    }

    // B-10: `K <id>` forgets the copy only while the app it came from has a window (a password manager clearing it), never a
    // pinned item, nor one without a recorded app.
    function test_forgetOnClear() {
        const items = [{id: "a", app: "KeePassXC", pinned: false}, {id: "b", app: "kitty", pinned: true}, {id: "c", app: "", pinned: false}];
        const open = app => app === "KeePassXC" || app === "kitty";
        verify(Logic.forgetOnClear(items, "a", open));
        verify(!Logic.forgetOnClear(items, "a", app => false), "the app closed: kept");
        verify(!Logic.forgetOnClear(items, "b", open), "pinned: kept");
        verify(!Logic.forgetOnClear(items, "c", open), "no app recorded: kept");
        verify(!Logic.forgetOnClear(items, "z", open), "unknown id");
        verify(!Logic.forgetOnClear(null, "a", open));
    }

    function test_linesAndItems() {
        const raw = "a\\b\nc\rd" + us + "e";
        compare(Logic.unescapeField(Logic.escapeField(raw)), raw);
        verify(Logic.line(["Q", "1", raw]).split(us).length === 3);
        const f = Logic.parseLine(["I", "00000000000000a1", "text", "text/plain,text/html", "23", "100", "0", "1", "0",
            Logic.escapeField("Hello\nworld"), "Hello", "", "org.example.App"].join(us));
        const item = Logic.parseItem(f);
        compare(item.id, "00000000000000a1");
        compare(item.title, "Hello\nworld");
        compare(item.mimes.length, 2);
        verify(item.formatted);
        verify(!item.pinned);
        compare(Logic.parseItem(["I", "../../etc", "text"]), null);
        // A picture's own size (audit A4-26); nothing for a text, or for what is not a size.
        compare(item.pixels, null);
        const picture = ["I", "00000000000000a2", "image", "image/png", "9", "1", "0", "0", "0", "", "", "", "org.example.App"];
        compare(Logic.parseItem(picture.concat(["640x480"])).pixels, {w: 640, h: 480});
        compare(Logic.parseItem(picture.concat(["0x480"])).pixels, null);
        compare(Logic.parseItem(picture.concat(["640x480; rm"])).pixels, null);
        let items = [];
        items = Logic.upsert(items, {id: "a", pinned: false, pinnedAt: 0, copiedAt: 1});
        items = Logic.upsert(items, {id: "b", pinned: false, pinnedAt: 0, copiedAt: 3});
        items = Logic.upsert(items, {id: "c", pinned: true, pinnedAt: 5, copiedAt: 0});
        items = Logic.upsert(items, {id: "a", pinned: false, pinnedAt: 0, copiedAt: 9});
        compare(items.map(i => i.id).join(""), "cab", "pins first, then newest copy first; an update moves the item");
        compare(Logic.removeId(items, "a").map(i => i.id).join(""), "cb");
    }

    function test_pasteOnlyIntoTheRememberedWindow() {
        const ok = {
            locked: false,
            helperLocked: false,
            rememberedAddress: "0x55d0c0ffee",
            activeAddress: "0x55d0c0ffee",
            closedSinceOpen: false,
            otherSurfaceOpen: false,
            ownsItem: true,
            expired: false
        };
        verify(Logic.mayPaste(ok));
        const refuse = {
            locked: true,
            helperLocked: true,
            activeAddress: "0x1",
            closedSinceOpen: true,
            otherSurfaceOpen: true,
            ownsItem: false,
            expired: true
        };
        for (const k in refuse) {
            const s = Object.assign({}, ok);
            s[k] = refuse[k];
            verify(!Logic.mayPaste(s), k);
        }
        verify(!Logic.mayPaste(Object.assign({}, ok, {rememberedAddress: "", activeAddress: ""})), "no window was active at open");
        verify(Logic.mayPaste(Object.assign({}, ok, {rememberedAddress: "55d0c0ffee", activeAddress: "0x55D0C0FFEE"})),
            "the same window whichever form its address takes");
        verify(!Logic.mayPaste(Object.assign({}, ok, {expired: undefined})), "no deadline state: no paste");
    }

    // Each check of a waiting paste: send only into the remembered window; a lock, the target closing or another surface
    // opening drops it at once, whatever window is active; otherwise it waits until the deadline.
    function test_pasteStep() {
        const ok = {
            locked: false,
            helperLocked: false,
            rememberedAddress: "55d0c0ffee",
            activeAddress: "0x55d0c0ffee",
            closedSinceOpen: false,
            otherSurfaceOpen: false,
            ownsItem: true,
            expired: false
        };
        compare(Logic.pasteStep(ok), "send");
        const at = changes => Logic.pasteStep(Object.assign({}, ok, changes));
        compare(at({locked: true}), "locked", "this shell's lock, the target active");
        compare(at({helperLocked: true}), "locked", "another program's lock, the target active");
        compare(at({ownsItem: false}), "the clipboard changed", "a Copy since, or another app took the clipboard");
        compare(at({ownsItem: undefined}), "the clipboard changed");
        compare(at({closedSinceOpen: true}), "the window closed");
        compare(at({otherSurfaceOpen: true}), "another surface opened", "the target active behind a surface");
        compare(at({expired: true}), "the window did not come back", "the target came back too late");
        compare(at({activeAddress: "0x1"}), "wait", "another window active: wait for the target");
        compare(at({activeAddress: ""}), "wait");
        compare(at({activeAddress: "0x1", expired: true}), "the window did not come back");
        compare(at({locked: true, closedSinceOpen: true, otherSurfaceOpen: true}), "locked", "a lock is named first");
        compare(Logic.pasteStep(null), "locked");
    }

    function test_pasteRequest() {
        compare(Logic.pasteRequest("0x1; os.exit()"), "");
        compare(Logic.pasteRequest(""), "");
        compare(Logic.pasteRequest("55d0c0ffee"), Logic.pasteRequest("0x55D0C0FFEE"), "one request whichever form the address takes");
        const r = Logic.pasteRequest("0x55d0c0ffee");
        verify(r.startsWith("function() local w = hl.get_active_window(); if not w or (string.lower(tostring(w.address or \"\")):gsub(\"^0x\", \"\")) ~= \"55d0c0ffee\" then return end;"),
            "the window is checked first, in the same call, on its address without 0x");
        // The key down and the key up both go to the address; the up's timer is armed first, in the same function, and checks
        // nothing.
        const check = r.indexOf("get_active_window");
        const timer = r.indexOf("hl.timer(function()");
        const up = r.indexOf("state = \"up\", window = \"address:0x55d0c0ffee\"");
        const down = r.indexOf("state = \"down\", window = \"address:0x55d0c0ffee\"");
        verify(check > 0 && timer > check && up > timer && down > up, "check, then the key up's timer, then the key down");
        compare(r.slice(timer).indexOf("get_active_window"), -1, "the key up never checks the active window again");
        verify(r.indexOf("mods = terminal and \"CTRL SHIFT\" or \"CTRL\"") > 0);
        verify(r.indexOf("\"org%.omarchy%.\"") > 0, "the Lua pattern escapes the prefixes' dots");
    }

    // ---- The Clipboard view (Search) ----

    function test_viewShowsTheHelpersOrderAndItsMatches() {
        const items = [{id: "p1", pinned: true}, {id: "h1"}, {id: "h2"}, {id: "h3"}];
        compare(View.visible(items, null).map(i => i.id).join(" "), "p1 h1 h2 h3", "an empty query shows every item, pins first");
        compare(View.visible(items, ["h3", "p1"]).map(i => i.id).join(" "), "p1 h3", "a query keeps the helper's order");
        compare(View.visible(items, []).length, 0);
        compare(View.visible(undefined, null).length, 0);
    }

    function test_rowKinds() {
        compare(View.kindKey({kind: "text", formatted: false}), "text");
        compare(View.kindKey({kind: "text", formatted: true}), "formatted");
        compare(View.kindKey({kind: "image"}), "image");
        compare(View.kindKey({kind: "files", files: 1}), "files");
        compare(View.kindKey({kind: "files", files: 3}), "items");
        compare(View.imageFormat({mimes: ["image/png"]}), "PNG");
        compare(View.imageFormat({mimes: ["image/jpeg"]}), "JPEG");
        compare(View.imageFormat({mimes: ["image/webp"]}), "WebP");
        compare(View.imageFormat({mimes: []}), "");
        compare(View.imageFacts({mimes: ["image/png"], pixels: {w: 640, h: 480}}), ["PNG", "640 × 480"]);
        compare(View.imageFacts({mimes: ["image/png"], pixels: null}), ["PNG"]);
        compare(View.imageFacts({mimes: []}), []);
        verify(View.hasPlainVariant({kind: "text", formatted: true}));
        verify(!View.hasPlainVariant({kind: "text", formatted: false}));
        verify(!View.hasPlainVariant({kind: "image", formatted: true}));
    }

    function test_keysOfTheView() {
        const K = View.KEY;
        compare(View.keyAction(K.ret, 0, false, false), "paste");
        compare(View.keyAction(K.enter, 0, true, false), "paste");
        compare(View.keyAction(K.ret, Qt.ShiftModifier, false, false), "pastePlain");
        compare(View.keyAction(K.ret, Qt.ControlModifier, false, false), "");
        compare(View.keyAction(K.c, Qt.ControlModifier, false, false), "copy");
        compare(View.keyAction(K.c, Qt.ControlModifier, false, true), "", "a selected query text is the field's to copy");
        compare(View.keyAction(K.p, Qt.ControlModifier, false, false), "pin");
        compare(View.keyAction(K.menu, 0, false, false), "menu");
        compare(View.keyAction(K.f10, Qt.ShiftModifier, false, false), "menu");
        compare(View.keyAction(K.f10, 0, false, false), "");
        compare(View.keyAction(K.backspace, Qt.ControlModifier, true, false), "delete");
        compare(View.keyAction(K.backspace, Qt.ControlModifier, false, false), "", "Ctrl+Backspace edits a query");
        compare(View.keyAction(K.backspace, 0, true, false), "leave", "Backspace in the empty field leaves the view");
        compare(View.keyAction(K.backspace, 0, false, false), "");
        compare(View.keyAction(K.space, 0, true, false), "preview");
        compare(View.keyAction(K.space, 0, false, false), "", "Space types into a query");
        compare(View.keyAction(K.y, Qt.ControlModifier, false, false), "preview");
        compare(View.keyAction(K.up, 0, false, false), "up");
        compare(View.keyAction(K.down, 0, false, false), "down");
        compare(View.keyAction(K.escape, 0, false, false), "escape");
        compare(View.keyAction(K.tab, 0, true, false), "more");
        compare(View.keyAction(0x41, 0, true, false), "", "a letter types");
        // The constants are Qt's.
        compare(K.ret, Qt.Key_Return);
        compare(K.backspace, Qt.Key_Backspace);
        compare(K.menu, Qt.Key_Menu);
        compare(K.f10, Qt.Key_F10);
        compare(View.CTRL, Qt.ControlModifier);
        compare(View.META, Qt.MetaModifier);
        verify(View.opensView(Qt.Key_4, Qt.ControlModifier), "⌘4 (Super+4 forwarded as Ctrl+4)");
        verify(View.opensView(Qt.Key_4, Qt.MetaModifier));
        verify(!View.opensView(Qt.Key_4, 0), "a typed 4");
        // French AZERTY: the forwarded 4 key types an apostrophe; its place (scan code 13) still opens the view.
        verify(View.opensView(Qt.Key_Apostrophe, Qt.ControlModifier, 13), "⌘4 on AZERTY");
        verify(View.opensView(Qt.Key_4, Qt.ControlModifier, 13));
        verify(!View.opensView(Qt.Key_Apostrophe, Qt.ControlModifier, 48), "Ctrl+apostrophe elsewhere on the keyboard");
        verify(!View.opensView(Qt.Key_Apostrophe, 0, 13), "a typed apostrophe");
        verify(!View.opensView(Qt.Key_Apostrophe, Qt.ControlModifier | Qt.ShiftModifier, 13));
    }

    function test_selectionAfterDelete() {
        compare(View.selectionAfterRemove(3, 0), 0, "the next row takes the place");
        compare(View.selectionAfterRemove(3, 2), 1, "the last row: the new last one");
        compare(View.selectionAfterRemove(1, 0), -1, "nothing left");
    }

    function test_rowMenu() {
        compare(View.menuIds({kind: "text", formatted: true, pinned: false}).join(" "), "paste pastePlain pasteAs copy - pin - delete");
        compare(View.menuIds({kind: "image", pinned: true}).join(" "), "paste copy - unpin - delete");
        compare(View.menuIds(null).length, 0);
    }

    // Paste As › (CB-16): text only, Markdown for a text with an HTML part, Indented JSON for a text that begins like JSON; the
    // names are the helper's.
    function test_pasteAsForms() {
        compare(View.forms({kind: "text", mimes: ["text/plain"], excerpt: "Hello"}).join(" "), "one-line upper lower");
        compare(View.forms({kind: "text", mimes: ["text/plain", "text/html"], excerpt: "[1]"}).join(" "), "one-line upper lower markdown json");
        compare(View.forms({kind: "text", mimes: ["text/plain", "text/rtf"], excerpt: "{ \"a\": 1 }"}).join(" "), "one-line upper lower json");
        compare(View.forms({kind: "files", mimes: ["text/uri-list"], excerpt: "[a].txt"}).length, 0);
        compare(View.forms({kind: "image", mimes: ["image/png"], excerpt: ""}).length, 0);
        compare(View.forms(null).length, 0);
        const cpp = readRepo("apps/clipboard-helper/src/pasteas.cpp");
        const names = /names = \{([\s\S]*?)\};/.exec(cpp);
        verify(names !== null, "pasteas.cpp names its forms");
        compare(names[1].match(/"[a-z-]+"/g).map(n => n.slice(1, -1)).join(" "), Logic.FORMS.join(" "));
    }

    // Audit fluidity note: the helper's "I"/"X" lines of one turn applied together give the very list applying them one by one
    // gives (ids, pins, ties in the copy times included).
    function test_applyOpsIsTheSequentialResult() {
        let seed = 7;
        const rnd = n => {
            seed = (seed * 1103515245 + 12345) & 0x7fffffff;
            return seed % n;
        };
        for (let round = 0; round < 200; round++) {
            let base = [];
            for (let i = 0; i < rnd(6); i++)
                base = Logic.upsert(base, {id: "i" + rnd(8), pinned: rnd(3) === 0, pinnedAt: rnd(4), copiedAt: rnd(5)});
            const ops = [];
            for (let i = 0; i < rnd(12); i++)
                ops.push(rnd(4) === 0 ? ["X", "i" + rnd(8)] : ["I", {id: "i" + rnd(8), pinned: rnd(3) === 0, pinnedAt: rnd(4), copiedAt: rnd(5)}]);
            let one = base;
            for (const op of ops)
                one = op[0] === "I" ? Logic.upsert(one, op[1]) : Logic.removeId(one, op[1]);
            const all = Logic.applyOps(base, ops);
            compare(all.map(x => x.id + ":" + x.copiedAt + ":" + x.pinned), one.map(x => x.id + ":" + x.copiedAt + ":" + x.pinned), "round " + round);
        }
    }

    // ---- the Clipboard view's finish (UI audit 2026-12-09, 10.4; owner decision Q-37) ----

    // The preview never covers the results panel: beside it, narrowed to the room there, or under it.
    function test_previewPlace() {
        const panelAt = w => ({x: (w - 520) / 2, y: 230, w: 520, h: 300});
        // 1920 wide: the whole 440 beside the panel.
        let p = View.previewPlace(1920, 1080, panelAt(1920), 11, 16, 440, 240, 88);
        verify(p.beside);
        compare(p.x, 700 + 520 + 11);
        compare(p.w, 440);
        compare(p.y, 230);
        compare(p.h, 300);
        // 1366 wide (R-8.5): narrowed to the 396 left beside the panel, never over it, 16 from the edge.
        p = View.previewPlace(1366, 768, panelAt(1366), 11, 16, 440, 240, 88);
        verify(p.beside);
        compare(p.x, 423 + 520 + 11);
        compare(p.w, 396);
        compare(p.x + p.w, 1366 - 16);
        verify(p.x >= 423 + 520, "right of the panel");
        // A short panel: the preview keeps its least height.
        p = View.previewPlace(1366, 768, {x: 423, y: 230, w: 520, h: 40}, 11, 16, 440, 240, 88);
        compare(p.h, 88);
        // 1024 wide: less than 240 beside, so under the panel, as wide as it, down to the edge at most.
        p = View.previewPlace(1024, 768, panelAt(1024), 11, 16, 440, 240, 88);
        verify(!p.beside);
        compare(p.x, 252);
        compare(p.w, 520);
        compare(p.y, 230 + 300 + 11);
        compare(p.h, 768 - 16 - 541);
        verify(p.y >= 230 + 300, "under the panel");
        // A tall display under the panel: at most the preview's width tall.
        p = View.previewPlace(1024, 2000, panelAt(1024), 11, 16, 440, 240, 88);
        compare(p.h, 440);
        // No room at all: nothing negative.
        p = View.previewPlace(600, 400, {x: 40, y: 230, w: 520, h: 300}, 11, 16, 440, 240, 88);
        compare(p.h, 0);
    }

    function test_clearHistoryAsksFirst() {
        const search = readRepo("shell/search/Search.qml");
        verify(/function clipClearHistory\(\): void \{\s*hide\(\);\s*Popups\.confirm\(qsTranslate\("Search", "Clear your clipboard history\?"\), qsTranslate\("Search", "The items you copied are deleted from Search\. Pinned items stay\."\), qsTranslate\("Search", "Clear"\), "clearclipboard", \{\}, true, screenName\);/.test(search),
               "Clear History… always asks, destructive, on Search's display (Q-37)");
        verify(search.indexOf("Clipboard.clearHistory()") < 0, "Search never clears without the confirmation");
        verify(/case "clearclipboard":[\s\S]{0,200}Clipboard\.clearHistory\(\);/.test(readRepo("shell/services/Power.qml")), "the confirmed action clears");
        verify(readRepo("shell/overlay/ConfirmDialog.qml").indexOf("\"clearclipboard\": \"clipboard\"") >= 0, "the dialog shows the clipboard's symbol");
        verify(readRepo("shell/search/SearchPanel.qml").indexOf("text: qsTr(\"Clear History…\")") >= 0, "the menu item says that it asks");
    }

    function test_viewFinish() {
        const panel = readRepo("shell/search/SearchPanel.qml");
        verify(panel.indexOf("ext-data-control") < 0, "no protocol name on the screen");
        verify(readRepo("shell/services/Clipboard.qml").indexOf("console.warn(\"grassfield: clipboard history unavailable") >= 0, "the detail goes to the journal");
        verify(panel.indexOf("width: Math.max(Tokens.searchClipMoreSize, Tokens.searchClipMoreHit)") >= 0, "the More button's hit target");
        compare(Tokens.searchClipMoreHit, Tokens.densityMinHit);
        verify(/name: capsuleButton\.more \? "ellipsis-circle" : "clipboard"[\s\S]{0,400}Behavior on color \{\s*id: hoverFade\s*(\/\/[^\n]*\s*)?enabled: !Appearance\.switching\s*ColorAnimation \{\s*duration: Qt\.colorEqual\(hoverFade\.targetValue, Appearance\.colors\.text\) \? 0 : Appearance\.duration\(Tokens\.motionFast\)/.test(panel), "its colour fades out (Q-46), but not while the appearance changes (M1)");
        verify(/id: notNowButton[\s\S]{0,800}FocusRing \{[\s\S]{0,120}visible: notNowButton\.ringed/.test(panel) && /id: allowButton[\s\S]{0,800}FocusRing \{[\s\S]{0,120}visible: allowButton\.ringed/.test(panel), "the prompt's buttons show the ring");
        verify(panel.indexOf("c.zone = \"notNow\";") >= 0 && panel.indexOf("c.zone = button === \"notNow\" ? \"allow\" : \"more\";") >= 0, "Tab reaches them");
        verify(/Spinner \{\s*objectName: "clipPreviewSpinner"[\s\S]{0,80}visible: preview\.waiting/.test(panel), "the preview loads with the Spinner");
        verify(/text: qsTr\("No Preview"\)/.test(panel), "and says when it has nothing");
        verify(/readonly property bool shown: row\.buttons \|\| \(pin && pinned\)[\s\S]{0,1500}Behavior on opacity \{\s*NumberAnimation \{\s*duration: Appearance\.duration\(Tokens\.motionFast\)/.test(panel), "the pin and copy discs fade");
        compare(Tokens.searchClipThumbRadius, Tokens.radiusControl);
        verify(panel.indexOf("radius: Tokens.searchClipThumbRadius") >= 0 && /maskSource: thumbMask/.test(panel) && panel.indexOf("fillMode: Image.PreserveAspectCrop") >= 0, "thumbnails cut to the picture role");
        compare(Tokens.searchClipButtonGlyph, 16, "the symbol grid's 16");
        const search = readRepo("shell/search/Search.qml");
        verify(search.indexOf("qsTr(\"The item could not be pinned: pinned items are full\")") >= 0 && search.indexOf("qsTr(\"The item could not be pinned\")") >= 0, "one voice for the pin notices");
    }
}
