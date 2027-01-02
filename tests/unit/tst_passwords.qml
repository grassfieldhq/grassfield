import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/passwords/qml" as Passwords
import "rings.js" as Rings

// Grassfield Passwords' window (apps/passwords/qml, docs/specs/passwords.md) with a fake backend: the list and the search, a password that stays hidden until the
// backend gives it, a refusal said in words, the sheets, the import and the export, and what a locked, absent or empty Vault says. The backend's own logic has its
// gtest cases (tests/unit/passwords).
TestCase {
    id: testCase
    name: "Passwords"
    width: 400
    height: 300
    visible: true
    when: windowShown

    property var backend: null
    property var win: null

    Component {
        id: rowsModel
        ListModel {
            // As RowModel (apps/messages/src/rowmodel.h).
            dynamicRoles: true
            function at(index: int): var {
                return index >= 0 && index < count ? get(index).row : {};
            }
            function indexOf(key: string): int {
                for (let i = 0; i < count; ++i)
                    if (get(i).row.key === key)
                        return i;
                return -1;
            }
        }
    }
    Component {
        id: fakeBackend
        QtObject {
            id: fake
            property string state: "ready"
            property bool partly: false
            property var entries: null
            property int total: 0
            property string query: ""
            property string current: ""
            property var entry: ({})
            property string shown: ""
            property bool waiting: false
            property bool working: false
            property bool importing: false
            property bool checked: false
            property int flagged: 0
            property bool onlyFlagged: false
            property var plan: null
            property bool front: false
            property var passkeys: null
            property var devices: null
            property var codes: null
            property var asked: []
            property string siteProblem: ""
            property string appearanceMode: "light"
            property string accent: "green"
            // (without them a line of text is 0 px high)
            property real textScale: 1
            property string density: "comfort"
            property bool canMinimize: true
            property string titlebarDoubleClick: "fill"
            signal failed(string message)
            signal told(string message)
            signal editable
            signal kept
            signal codeKept(bool fromFile)
            signal planned(int added, int changed, int skipped, int codes)
            signal imported(int added, int changed, int left, int codes)
            signal codesKept(int codes, bool fromFile)
            property string planNote: ""
            property int passwordsLeft: 0
            property int codesLeft: 0
            property int codesThere: 0
            signal lockedAway
            function note(what: string): void {
                fake.asked.push(what);
            }
            function refresh(): void { note("refresh"); }
            function unlock(): void { note("unlock"); }
            function openSite(): void { note("openSite"); }
            function copyUser(): void { note("copyUser"); }
            function reveal(): void { note("reveal"); }
            function conceal(): void { note("conceal"); fake.shown = ""; }
            function concealAll(): void { note("concealAll"); fake.shown = ""; fake.codes.shown = ""; }
            function copyPassword(): void { note("copyPassword"); }
            function removeCode(): void { note("removeCode"); }
            function check(): void { note("check"); }
            function edit(): void { note("edit"); }
            function leaveEdit(): void { note("leaveEdit"); }
            function save(user: string, password: string): void { note("save " + user + " " + password); }
            function remove(): void { note("remove"); }
            function problem(site: string, user: string): string { return fake.siteProblem; }
            function add(site: string, user: string, password: string): void { note("add " + site + " " + user + " " + password); }
            function generate(length: int, symbols: bool): string { return (symbols ? "S" : "s").repeat(length); }
            function readFile(url: url): void { note("readFile"); }
            function applyPlan(): void { note("applyPlan"); }
            function dropPlan(): void { note("dropPlan"); }
            function trashFile(): void { note("trashFile"); }
            function exportTo(url: url): void { note("exportTo"); }
        }
    }
    Component {
        id: fakePasskeys
        QtObject {
            id: keys
            // As apps/passwords/src/passkeys.h.
            property string state: "ready"
            property var entries: null
            property int total: 1
            property string query: ""
            property string current: ""
            property var entry: ({})
            property bool on: false
            property bool known: true
            property bool broken: false
            property bool busy: false
            property var asked: []
            function refresh(): void { keys.asked.push("refresh"); }
            function turn(on: bool): void { keys.asked.push("turn " + on); }
            function forget(): void { keys.asked.push("forget"); }
        }
    }
    Component {
        id: fakeCodes
        QtObject {
            id: codes
            // As apps/passwords/src/codes.h.
            property string shown: ""
            property int left: 12
            property int period: 30
            property var draft: ({})
            property string draftDigits: ""
            property bool reading: false
            property var setup: ({})
            property int count: 0
            property var asked: []
            signal drafted
            signal refused(string message)
            signal failed(string message)
            signal added(var attributes, string file)
            signal several(var accounts, string file)
            function note(what: string): void { codes.asked.push(what); }
            function reveal(): void { note("reveal"); }
            function conceal(): void { note("conceal"); codes.shown = ""; }
            function copy(): void { note("copy"); }
            function showSetup(): void { note("showSetup"); }
            function hideSetup(): void { note("hideSetup"); codes.setup = {}; }
            function copySetup(): void { note("copySetup"); }
            function begin(alone: bool): void { note("begin " + alone); }
            function consider(text: string): string {
                note("consider " + text);
                if (text !== "GEZD GNBV")
                    return "This is not a key.";
                codes.draft = {issuer: "", account: "", form: ""};
                codes.draftDigits = "287082";
                return "";
            }
            function considerFile(url: url): void { note("considerFile"); }
            function considerClipboard(): void { note("considerClipboard"); }
            function drop(): void { note("drop"); codes.draft = {}; codes.draftDigits = ""; }
            function copyDraft(): void { note("copyDraft"); }
            function add(issuer: string, account: string): void { note("add " + issuer + "|" + account); }
        }
    }
    Component {
        id: fakeDevices
        QtObject {
            id: devices
            // As apps/passwords/src/devices.h.
            property bool on: false
            property string file: "Passwords.kdbx"
            property string folder: "~/Nextcloud"
            property string last: ""
            property bool running: false
            property bool busy: false
            property string trouble: ""
            property bool otherPassword: false
            property bool easy: false
            property url url: "file:///home/ana/Nextcloud/Passwords.kdbx"
            property string goneFrom: ""
            property int gone: 0
            property int unfit: 0
            property string shown: ""
            property var asked: []
            signal turnedOn
            signal turnedOff
            signal refused(string message)
            function strength(password: string): string { return password === "" ? "" : password.length < 8 ? "easy" : "strong"; }
            function propose(): string { return "aaaaa-bbbbb-ccccc-ddddd"; }
            function create(file: url, password: string): void { devices.asked.push("create " + file + " " + password); }
            function join(file: url, password: string): void { devices.asked.push("join " + file + " " + password); }
            function leave(): void { devices.asked.push("leave"); }
            function reveal(): void { devices.asked.push("reveal"); }
            function conceal(): void { devices.asked.push("conceal"); devices.shown = ""; }
            function copy(): void { devices.asked.push("copy"); }
            function now(): void { devices.asked.push("now"); }
            function answer(remove: bool): void { devices.asked.push("answer " + remove); }
        }
    }
    Component {
        id: mainWindow
        Passwords.Main {
            globalMenu: false
        }
    }

    readonly property var ana: ({key: "1", kind: "login", title: "example.com", user: "ana <b>x</b>", first: false, easy: false, uses: 0})
    readonly property var alone: ({key: "2", kind: "login", title: "router.example", user: "", first: false, easy: true, uses: 3})
    readonly property var coded: ({key: "4", kind: "login", title: "mail.example", user: "ana", first: false, easy: true, uses: 0, code: true})
    readonly property var lone: ({key: "5", kind: "code", title: "Forge", user: "ana@example.org", first: true, easy: false, uses: 0, code: true})
    readonly property var place: ({key: "3", kind: "network", title: "smb://nas/photos", user: "guest", first: true, easy: false, uses: 0})

    readonly property var key: ({key: "k1", kind: "passkey", title: "bank.example", user: "", first: false, easy: false, uses: 1})

    function put(model: var, rows: var): void {
        model.clear();
        for (const row of rows)
            model.append({row: row});
    }

    function init(): void {
        failOnWarning(/TypeError|ReferenceError/);
        testCase.backend = createTemporaryObject(fakeBackend, testCase);
        testCase.backend.entries = createTemporaryObject(rowsModel, testCase);
        testCase.backend.plan = createTemporaryObject(rowsModel, testCase);
        testCase.backend.passkeys = createTemporaryObject(fakePasskeys, testCase);
        testCase.backend.passkeys.entries = createTemporaryObject(rowsModel, testCase);
        put(testCase.backend.passkeys.entries, [testCase.key]);
        testCase.backend.devices = createTemporaryObject(fakeDevices, testCase);
        testCase.backend.codes = createTemporaryObject(fakeCodes, testCase);
        put(testCase.backend.entries, [testCase.ana, testCase.alone, testCase.place]);
        testCase.backend.total = 3;
        testCase.win = createTemporaryObject(mainWindow, testCase, {backend: testCase.backend});
        verify(testCase.win !== null);
        testCase.win.requestActivate();
        tryCompare(testCase.win, "active", true);
        waitForRendering(testCase.win.contentItem);
        tryCompare(testCase.find("passwords"), "activeFocus", true);
    }

    // The window goes before the backend it reads.
    function cleanup(): void {
        testCase.win.destroy();
        tryVerify(() => !testCase.win);
    }

    function find(name: string): var {
        const item = findChild(testCase.win.contentItem, name);
        verify(item !== null, name);
        return item;
    }
    function type(text: string): void {
        for (const c of text)
            keyClick(c);
    }
    function choose(row: var): void {
        testCase.backend.entry = {key: row.key, kind: row.kind, site: row.kind === "login" ? "https://" + row.title : row.kind === "code" ? "" : row.title, title: row.title, user: row.user, profile: "", changed: "30 December 2026", easy: row.easy, uses: row.uses, code: row.code === true};
        testCase.backend.current = row.key;
        waitForRendering(testCase.win.contentItem);
    }
    // The sheet's own button: the one with this text.
    function press(sheet: var, text: string): void {
        const button = labelled(sheet, text);
        verify(button !== null, text);
        waitForRendering(testCase.win.contentItem);
        mouseClick(button);
    }
    function labelled(item: var, text: string): var {
        if (item.visible && item.text === text && item.clicked !== undefined)
            return item;
        for (const child of item.children) {
            const found = labelled(child, text);
            if (found !== null)
                return found;
        }
        return null;
    }
    function opened(name: string): var {
        const sheet = testCase.find(name);
        tryCompare(sheet, "shown", true);
        wait(Tokens.motionPanel);
        return sheet;
    }

    function test_the_list_by_the_keyboard(): void {
        const list = testCase.find("passwords");
        compare(list.count, 3);
        keyClick(Qt.Key_Down);
        compare(testCase.backend.current, "1");
        keyClick(Qt.Key_End);
        compare(testCase.backend.current, "3");
        keyClick(Qt.Key_Up);
        compare(testCase.backend.current, "2");
        keyClick(Qt.Key_Home);
        compare(testCase.backend.current, "1");
        // Return shows nothing: a password shows when it is asked for.
        keyClick(Qt.Key_Return);
        compare(testCase.backend.asked, []);
        keyClick(Qt.Key_F, Qt.ControlModifier);
        const search = testCase.find("search");
        verify(search.activeFocus);
        type("rout");
        compare(testCase.backend.query, "rout");
        put(testCase.backend.entries, []);
        tryCompare(testCase.find("listState"), "visible", true);
        // The window tells the backend that it has the keyboard: a password shows in no other.
        verify(testCase.backend.front);
    }

    function test_the_rows_say_why(): void {
        const list = testCase.find("passwords");
        const plain = list.itemAtIndex(0), weak = list.itemAtIndex(1), place = list.itemAtIndex(2);
        compare(findChild(plain, "rowUser").text, "ana <b>x</b>");
        compare(findChild(plain, "rowUser").textFormat, Text.PlainText);
        verify(!findChild(plain, "warning").visible);
        // Never by the sign alone.
        verify(findChild(weak, "warning").visible);
        compare(findChild(weak, "rowUser").text, "Used for 3 sites");
        compare(weak.Accessible.description, "Used for 3 sites");
        verify(place.height > plain.height, "the network places stand under their name");
    }

    function test_hidden_until_it_is_given(): void {
        testCase.choose(testCase.ana);
        const fact = testCase.find("password"), show = testCase.find("show"), value = findChild(fact, "value");
        const dots = value.text;
        verify(/^●+$/.test(dots));
        compare(value.Accessible.name, "Password: hidden");
        mouseClick(show);
        compare(testCase.backend.asked, ["reveal"]);
        // Asked, not answered: still the dots, and the window says what it waits for.
        testCase.backend.waiting = true;
        compare(value.text, dots);
        verify(!show.enabled && !testCase.find("copyPassword").enabled && !testCase.find("edit").enabled);
        compare(testCase.find("notice").text, "Waiting for you to confirm…");
        testCase.backend.waiting = false;
        testCase.backend.failed("The confirmation was refused. The passwords stay hidden.");
        compare(value.text, dots);
        compare(testCase.find("notice").text, "The confirmation was refused. The passwords stay hidden.");
        verify(Qt.colorEqual(testCase.find("notice").color, Appearance.colors.danger));
        // Given.
        testCase.backend.shown = "<b>s3cret</b>";
        compare(value.text, "<b>s3cret</b>");
        compare(value.textFormat, Text.PlainText);
        compare(show.text, "Hide");
        mouseClick(show);
        compare(testCase.backend.asked, ["reveal", "conceal"]);
        compare(value.text, dots);
        // The dots say nothing of the length.
        testCase.choose(testCase.alone);
        compare(value.text, dots);
    }

    function test_the_buttons(): void {
        testCase.choose(testCase.ana);
        mouseClick(testCase.find("openSite"));
        mouseClick(testCase.find("copyUser"));
        mouseClick(testCase.find("copyPassword"));
        keyClick(Qt.Key_C, Qt.ControlModifier | Qt.ShiftModifier);
        compare(testCase.backend.asked, ["openSite", "copyUser", "copyPassword", "copyPassword"]);
        // A network place is read and deleted only; a login without a user name has none to copy.
        testCase.choose(testCase.place);
        verify(!testCase.find("edit").visible && !testCase.find("openSite").visible && testCase.find("delete").visible);
        testCase.choose(testCase.alone);
        verify(!testCase.find("copyUser").visible);
        verify(testCase.find("warnings").visible);
    }

    function test_delete_asks_first(): void {
        testCase.choose(testCase.ana);
        testCase.find("passwords").forceActiveFocus();
        keyClick(Qt.Key_Delete);
        const sheet = testCase.opened("deleteSheet");
        compare(sheet.title, "Delete the password of “example.com”?");
        // Return keeps it (docs/design-system.md: a destructive sheet).
        keyClick(Qt.Key_Return);
        tryCompare(sheet, "shown", false);
        compare(testCase.backend.asked, []);
        mouseClick(testCase.find("delete"));
        testCase.opened("deleteSheet");
        testCase.press(sheet, "Delete");
        compare(testCase.backend.asked, ["remove"]);
    }

    function test_add_with_the_generator(): void {
        keyClick(Qt.Key_N, Qt.ControlModifier);
        const sheet = testCase.opened("editSheet");
        const site = findChild(sheet, "site"), password = findChild(sheet, "newPassword");
        verify(site.activeFocus);
        testCase.backend.siteProblem = "Type the address of a website, such as example.com.";
        keyClick(Qt.Key_Return);
        compare(sheet.errorText, testCase.backend.siteProblem);
        testCase.backend.siteProblem = "";
        type("new.example");
        // No password: said, not added.
        keyClick(Qt.Key_Return);
        compare(sheet.errorText, "Type a password, or generate one.");
        findChild(sheet, "user").forceActiveFocus();
        type("zoe");
        findChild(sheet, "symbols").checked = false;
        mouseClick(findChild(sheet, "generate"));
        compare(password.length, 20);
        verify(password.reveal);
        // What shows can be neither selected nor copied.
        compare(password.copyable, false);
        testCase.press(sheet, "Add");
        compare(testCase.backend.asked, ["add new.example zoe " + "s".repeat(20)]);
        verify(password.empty && sheet.shown, "the sheet waits for the Vault");
        // Refused: the password is there again, not lost.
        testCase.backend.failed("The Vault could not do that.");
        compare(sheet.errorText, "The Vault could not do that.");
        compare(password.length, 20);
        testCase.press(sheet, "Add");
        testCase.backend.kept();
        tryCompare(sheet, "shown", false);
        verify(password === null || password.empty === undefined || password.empty);
        compare(testCase.find("notice").text, "");
    }

    function test_edit_after_the_confirmation(): void {
        testCase.choose(testCase.ana);
        mouseClick(testCase.find("edit"));
        compare(testCase.backend.asked, ["edit"]);
        verify(!testCase.find("editSheet").shown, "nothing opens before the confirmation");
        testCase.backend.editable();
        const sheet = testCase.opened("editSheet");
        verify(!findChild(sheet, "site").visible);
        compare(findChild(sheet, "user").text, "ana <b>x</b>");
        verify(findChild(sheet, "newPassword").empty, "the password there is does not come here");
        testCase.press(sheet, "Save");
        compare(testCase.backend.asked, ["edit", "save ana <b>x</b> "]);
        testCase.backend.kept();
        tryCompare(sheet, "shown", false);
        // The session locks: the sheet goes, with what was typed.
        testCase.backend.editable();
        testCase.opened("editSheet");
        findChild(sheet, "newPassword").forceActiveFocus();
        type("half");
        testCase.backend.lockedAway();
        tryCompare(sheet, "shown", false);
        compare(testCase.backend.asked, ["edit", "save ana <b>x</b> ", "leaveEdit"]);
        // Cancelled by the person: the confirmation goes with it.
        testCase.backend.editable();
        testCase.opened("editSheet");
        verify(findChild(sheet, "length").from >= 12, "no shorter password is proposed");
        testCase.press(sheet, "Cancel");
        compare(testCase.backend.asked.length, 4);
        compare(testCase.backend.asked[3], "leaveEdit");
    }

    function test_import_says_first(): void {
        put(testCase.backend.plan, [{key: "a", site: "https://a.example", user: "x", what: "changed", code: ""}, {key: "b", site: "https://b.example", user: "y", what: "added", code: "added"},
            {key: "c", site: "android://app", user: "z", what: "site", code: ""}, {key: "d", site: "Forge", user: "w", what: "none", code: "added"}, {key: "e", site: "https://e.example", user: "v", what: "same", code: "there"}]);
        testCase.backend.planned(1, 1, 1, 2);
        const sheet = testCase.opened("importSheet");
        const rows = findChild(sheet, "planRows");
        compare(rows.count, 5);
        rows.forceActiveFocus(Qt.TabFocusReason);
        compare(Rings.wrong(sheet), "", "the plan's ring, which the list cut whole (VQ-075)");
        compare(sheet.title, "Import 2 Passwords?");
        verify(sheet.message.includes("2 one-time codes added."), sheet.message);
        compare([0, 1, 2, 3, 4].map(i => findChild(rows.itemAtIndex(i), "what").text), ["Password changed", "Added, code added", "Not a website", "Code added", "Already there, a code is there already and stays: not compared"]);
        compare(testCase.backend.asked, []);
        testCase.press(sheet, "Cancel");
        compare(testCase.backend.asked, ["dropPlan"]);
        tryCompare(sheet, "shown", false);
        testCase.backend.planned(1, 1, 1, 0);
        testCase.opened("importSheet");
        testCase.press(sheet, "Import");
        compare(testCase.backend.asked, ["dropPlan", "applyPlan"]);
        testCase.backend.imported(1, 1, 0, 2);
        const done = testCase.opened("doneSheet");
        verify(done.message.includes("in clear"));
        verify(done.message.includes("One-time codes added: 2."), done.message);
        verify(!done.message.includes("meanwhile"));
        // It waits behind the lock: the file is still there, and no password is in it.
        testCase.backend.lockedAway();
        wait(50);
        verify(done.shown);
        testCase.press(done, "Move to Trash");
        compare(testCase.backend.asked, ["dropPlan", "applyPlan", "trashFile"]);
    }

    // A password that goes nowhere: its line says so, the plan counts it, and so does the question about the Trash.
    function test_an_import_says_what_it_leaves(): void {
        put(testCase.backend.plan, [{key: "a", site: "Phone", user: "x", what: "left", code: "added"}, {key: "b", site: "Bank", user: "y", what: "otherKey", code: ""}, {key: "c", site: "https://c.example", user: "z", what: "otherLine", code: ""}]);
        testCase.backend.passwordsLeft = 2;
        testCase.backend.planned(0, 0, 2, 1);
        const sheet = testCase.opened("importSheet");
        compare([0, 1, 2].map(i => findChild(findChild(sheet, "planRows").itemAtIndex(i), "what").text), ["Password left out, code added", "Left out: another key has this name", "Left out: another line has this account"]);
        compare(sheet.message, "1 one-time code added. 2 left out. 2 passwords of the file are not kept.");
        testCase.backend.passwordsLeft = 1;
        verify(sheet.message.endsWith("1 password of the file is not kept."), sheet.message);
        testCase.press(sheet, "Import");
        testCase.backend.imported(0, 0, 0, 1);
        const done = testCase.opened("doneSheet");
        verify(done.message.includes("1 password of the file was not kept"), done.message);
        testCase.press(done, "Keep the File");
        tryCompare(done, "shown", false);
        testCase.backend.passwordsLeft = 0;
        testCase.backend.imported(0, 0, 0, 1);
        verify(!testCase.opened("doneSheet").message.includes("not kept"));
        testCase.press(done, "Keep the File");
        tryCompare(done, "shown", false);
    }

    // The codes too, of a file or of a picture: those that are not kept, and those whose name has a code already. Nothing says that the two are the same.
    function test_an_import_says_which_codes_it_leaves(): void {
        const there = "1 one-time code was not added: one with its name is in the Vault already and stays. The two were not compared: check first that it works.";
        testCase.backend.codesThere = 1;
        testCase.backend.imported(0, 0, 0, 1);
        const done = testCase.opened("doneSheet");
        verify(done.message.includes(there), done.message);
        verify(!done.message.includes("not kept"), done.message);
        testCase.backend.codesThere = 2;
        testCase.backend.codesLeft = 1;
        verify(done.message.includes("1 one-time code was not kept: look for it before you delete the only copy.\n2 one-time codes were not added:"), done.message);
        verify(done.message.startsWith("Passwords added: 0. Changed: 0. One-time codes added: 1.\n"), done.message);
        testCase.press(done, "Keep the File");
        tryCompare(done, "shown", false);
        testCase.backend.codesLeft = 0;
        testCase.backend.codesThere = 1;
        testCase.backend.codesKept(1, true);
        const picture = testCase.opened("pictureSheet");
        compare(picture.message, "One-time codes added: 1.\n" + there + "\nThe picture still holds the keys: anyone who has it can make your codes. Empty the Trash afterwards.");
        testCase.press(picture, "Keep the Picture");
        tryCompare(picture, "shown", false);
        testCase.backend.codesThere = 0;
        testCase.backend.codesKept(1, true);
        verify(testCase.opened("pictureSheet").message.startsWith("The one-time code is added."), picture.message);
        testCase.press(picture, "Keep the Picture");
    }

    function test_what_an_import_left_alone(): void {
        testCase.backend.imported(1, 0, 1, 0);
        const done = testCase.opened("doneSheet");
        verify(done.message.includes("1 password was changed in the Vault meanwhile"), done.message);
        testCase.press(done, "Keep the File");
        tryCompare(done, "shown", false);
        testCase.backend.imported(1, 0, 3, 0);
        testCase.opened("doneSheet");
        verify(done.message.includes("3 passwords were changed in the Vault meanwhile"), done.message);
        testCase.press(done, "Keep the File");
    }

    // Closing the window in the middle of an import is asked for twice.
    function test_an_import_is_not_left_without_a_word(): void {
        const win = testCase.win;
        testCase.backend.working = true;
        testCase.backend.importing = true;
        compare(testCase.find("notice").text, "Writing to the Vault…");
        win.close();
        verify(win.visible);
        verify(testCase.find("notice").text.includes("in clear"));
        // Said again for another import.
        testCase.backend.importing = false;
        testCase.backend.importing = true;
        win.close();
        verify(win.visible);
        win.close();
        verify(!win.visible);
        testCase.backend.importing = false;
        testCase.backend.working = false;
        win.show();
        win.close();
        verify(!win.visible, "at once when nothing is being written");
    }

    function test_export_warns_first(): void {
        mouseClick(testCase.find("more"));
        const menu = testCase.find("moreMenu");
        tryCompare(menu, "visible", true);
        compare(menu.items.map(i => i.id), ["code", "devices", "import", "export"]);
        menu.chosen("export");
        const sheet = testCase.opened("exportSheet");
        verify(sheet.message.includes("in clear"));
        verify(!sheet.message.includes("one-time"));
        testCase.backend.codes.count = 1;
        verify(sheet.message.includes("Your one-time codes are not in it."));
        verify(sheet.returnCancels);
        testCase.press(sheet, "Cancel");
        compare(testCase.backend.asked, []);
    }

    // The one-time codes ---------------------------------------------------------------------------

    function test_a_code_is_hidden_as_a_password_is(): void {
        const codes = testCase.backend.codes;
        testCase.choose(testCase.coded);
        const fact = testCase.find("code"), value = findChild(fact, "value"), left = testCase.find("timeLeft");
        const dots = value.text;
        verify(/^[● ]+$/.test(dots));
        compare(value.Accessible.name, "One-time code: hidden");
        verify(!left.visible && !testCase.find("addCode").visible);
        mouseClick(testCase.find("showCode"));
        compare(codes.asked, ["reveal"]);
        testCase.backend.waiting = true;
        verify(!testCase.find("showCode").enabled && !testCase.find("copyCode").enabled && !testCase.find("codeMore").enabled);
        testCase.backend.waiting = false;
        codes.shown = "287082";
        compare(value.text, "287 082");
        compare(value.Accessible.name, "One-time code: 2 8 7 0 8 2");
        // How long it lasts: a ring, and words. What a screen reader is given does not change each second.
        verify(left.visible);
        compare(findChild(left, "seconds").text, "12 s");
        const spoken = left.Accessible.name;
        compare(spoken, "Changes every 30 seconds");
        codes.left = 11;
        compare(findChild(left, "seconds").text, "11 s");
        compare(left.Accessible.name, spoken);
        tryCompare(findChild(left, "ring"), "value", 11 / 30);
        // The password beside it is another question.
        verify(/^●+$/.test(findChild(testCase.find("password"), "value").text));
        mouseClick(testCase.find("showCode"));
        compare(value.text, dots);
        mouseClick(testCase.find("copyCode"));
        keyClick(Qt.Key_O, Qt.ControlModifier | Qt.ShiftModifier);
        compare(codes.asked, ["reveal", "conceal", "copy", "copy"]);
        compare(testCase.backend.asked, []);
    }

    // With Reduce Motion the ring goes from one second to the next at once.
    function test_the_ring_without_motion(): void {
        const codes = testCase.backend.codes;
        testCase.choose(testCase.coded);
        codes.shown = "287082";
        const ring = findChild(testCase.find("timeLeft"), "ring");
        tryCompare(ring, "value", 12 / 30);
        const before = Appearance.reduceMotion;
        Appearance.reduceMotion = true;
        codes.left = 5;
        compare(ring.value, 5 / 30);
        Appearance.reduceMotion = before;
    }

    function test_the_sign_of_a_code(): void {
        put(testCase.backend.entries, [testCase.ana, testCase.coded, testCase.lone]);
        const list = testCase.find("passwords");
        tryCompare(list, "count", 3);
        waitForRendering(testCase.win.contentItem);
        const plain = list.itemAtIndex(0), coded = list.itemAtIndex(1), lone = list.itemAtIndex(2);
        verify(!findChild(plain, "codeSign").visible);
        compare(plain.Accessible.description, "");
        verify(findChild(coded, "codeSign").visible);
        compare(coded.Accessible.description, "Easy to guess. Has a one-time code");
        verify(lone.height > coded.height, "they stand under their name");
        // Its name under the pointer.
        const sign = findChild(coded, "codeSign");
        mouseMove(sign, sign.width / 2, sign.height / 2);
        tryVerify(() => {
            const tip = findChild(testCase.win.contentItem, "codeTip");
            return tip !== null && tip.visible && tip.text === "Has a one-time code";
        });
    }

    // An account whose password is not here: no password to show, to copy or to edit.
    function test_a_code_alone(): void {
        testCase.choose(testCase.lone);
        verify(!testCase.find("password").visible && !testCase.find("edit").visible && !testCase.find("openSite").visible);
        keyClick(Qt.Key_C, Qt.ControlModifier | Qt.ShiftModifier);
        compare(testCase.backend.asked, []);
        keyClick(Qt.Key_O, Qt.ControlModifier | Qt.ShiftModifier);
        compare(testCase.backend.codes.asked, ["copy"]);
        compare(testCase.find("codeMenu").items.map(i => i.id), ["setup"]);
        mouseClick(testCase.find("delete"));
        const sheet = testCase.opened("deleteSheet");
        compare(sheet.title, "Delete the one-time code of “Forge”?");
        verify(sheet.message.includes("another way in"));
        testCase.press(sheet, "Delete");
        compare(testCase.backend.asked, ["remove"]);
    }

    function test_the_question_names_the_code(): void {
        testCase.choose(testCase.coded);
        mouseClick(testCase.find("delete"));
        const sheet = testCase.opened("deleteSheet");
        compare(sheet.title, "Delete the password and the one-time code of “mail.example”?");
        verify(sheet.message.includes("another way in") && sheet.message.includes("Sanaga"), sheet.message);
        testCase.press(sheet, "Cancel");
        // The code alone.
        const menu = testCase.find("codeMenu");
        compare(menu.items.map(i => i.id), ["setup", "remove"]);
        menu.chosen("remove");
        const drop = testCase.opened("dropCodeSheet");
        verify(drop.message.includes("The password stays."));
        compare(testCase.backend.asked, []);
        testCase.press(drop, "Remove");
        compare(testCase.backend.asked, ["removeCode"]);
    }

    function test_add_a_code(): void {
        const codes = testCase.backend.codes;
        testCase.choose(testCase.ana);
        compare(findChild(testCase.find("code"), "value").text, "None");
        verify(!testCase.find("showCode").visible && !testCase.find("copyCode").visible && !testCase.find("codeMore").visible);
        mouseClick(testCase.find("addCode"));
        const sheet = testCase.opened("codeSheet");
        compare(sheet.title, "One-Time Code of “example.com”");
        const key = findChild(sheet, "key");
        verify(key.activeFocus && !key.reveal);
        testCase.type("nothing");
        keyClick(Qt.Key_Return);
        compare(codes.asked, ["begin false", "consider nothing"]);
        compare(sheet.errorText, "This is not a key.");
        compare(key.length, 7, "what was typed is there to be corrected");
        key.clear();
        testCase.type("GEZD GNBV");
        keyClick(Qt.Key_Return);
        verify(key.empty && !key.visible);
        compare(sheet.errorText, "");
        // The code, to compare; it is not kept yet. The names are the login's.
        const digits = findChild(sheet, "draftDigits");
        compare(digits.text, "287 082");
        compare(digits.Accessible.name, "Current code: 2 8 7 0 8 2");
        verify(!findChild(sheet, "issuer").visible);
        verify(sheet.message.includes("recovery codes"));
        codes.draftDigits = "";
        verify(/^[● ]+$/.test(digits.text), "another window has the keyboard");
        codes.draftDigits = "359152";
        waitForRendering(testCase.win.contentItem);
        mouseClick(findChild(sheet, "copyDraft"));
        testCase.press(sheet, "Add");
        compare(codes.asked.slice(3), ["copyDraft", "add |"]);
        verify(!sheet.confirmEnabled && sheet.shown);
        codes.failed("The Vault is locked.");
        compare(sheet.errorText, "The Vault is locked.");
        testCase.press(sheet, "Add");
        codes.added({}, "");
        tryCompare(sheet, "shown", false);
        testCase.backend.codeKept(false);
        verify(!testCase.find("pictureSheet").shown);
    }

    function test_add_a_code_from_a_picture(): void {
        const codes = testCase.backend.codes;
        testCase.win.composeCode(true);
        const sheet = testCase.opened("codeSheet");
        compare(sheet.title, "New One-Time Code");
        const stays = findChild(sheet, "pastedStays");
        verify(stays.visible && stays.text.includes("clipboard"));
        mouseClick(findChild(sheet, "pastePicture"));
        compare(codes.asked, ["begin true", "considerClipboard"]);
        codes.reading = true;
        verify(!sheet.confirmEnabled && !findChild(sheet, "choosePicture").enabled);
        codes.reading = false;
        codes.refused("There is no code in this picture.");
        compare(sheet.errorText, "There is no code in this picture.");
        codes.draft = {issuer: "<b>Forge</b>", account: "ana", form: "8 digits, every 60 seconds, SHA-1"};
        codes.draftDigits = "94287082";
        codes.period = 60;
        codes.drafted();
        const issuer = findChild(sheet, "issuer"), account = findChild(sheet, "account");
        verify(issuer.visible && issuer.activeFocus && !stays.visible);
        compare(issuer.text, "<b>Forge</b>");
        compare(findChild(sheet, "draftDigits").text, "9428 7082");
        compare(findChild(sheet, "draftForm").text, "8 digits, every 60 seconds, SHA-1");
        account.text = "maria";
        testCase.press(sheet, "Add");
        compare(codes.asked.slice(2), ["add <b>Forge</b>|maria"]);
        codes.added({}, "/tmp/code.png");
        tryCompare(sheet, "shown", false);
        testCase.backend.codeKept(true);
        const picture = testCase.opened("pictureSheet");
        testCase.press(picture, "Move to Trash");
        compare(testCase.backend.asked, ["trashFile"]);
    }

    // The export code of another app: several accounts, shown as an import is.
    function test_an_export_code(): void {
        const codes = testCase.backend.codes;
        testCase.win.composeCode(true);
        const sheet = testCase.opened("codeSheet");
        verify(sheet.message.includes("Google Authenticator"));
        codes.several(null, "");
        tryCompare(sheet, "shown", false);
        testCase.backend.planNote = "This is code 1 of 2.";
        testCase.backend.planned(0, 0, 1, 3);
        const plan = testCase.opened("importSheet");
        compare(plan.title, "Import 3 One-Time Codes?");
        compare(plan.message, "3 one-time codes added. 1 left out. This is code 1 of 2.");
        testCase.press(plan, "Import");
        compare(testCase.backend.asked, ["applyPlan"]);
        // Typed or pasted, it left nothing behind; a picture still has the keys of all of them.
        testCase.backend.codesKept(3, false);
        const picture = findChild(testCase.win.contentItem, "pictureSheet");
        verify(!picture.shown);
        testCase.backend.codesKept(3, true);
        testCase.opened("pictureSheet");
        verify(picture.message.startsWith("One-time codes added: 3. The picture still holds the keys"), picture.message);
        testCase.press(picture, "Keep the Picture");
        compare(testCase.backend.asked, ["applyPlan", "dropPlan"]);
    }

    function test_another_key_and_no_key(): void {
        const codes = testCase.backend.codes;
        testCase.win.composeCode(true);
        const sheet = testCase.opened("codeSheet");
        testCase.type("GEZD GNBV");
        keyClick(Qt.Key_Return);
        testCase.press(sheet, "Back");
        compare(codes.asked.slice(2), ["drop"]);
        const key = findChild(sheet, "key");
        verify(key.visible && key.empty && key.activeFocus);
        // The session locks: what was typed goes.
        testCase.type("GEZD GNBV");
        keyClick(Qt.Key_Return);
        testCase.backend.lockedAway();
        tryCompare(sheet, "shown", false);
        compare(codes.asked[codes.asked.length - 1], "drop");
        compare(codes.draft, {});
    }

    function test_the_setup_key(): void {
        const codes = testCase.backend.codes;
        testCase.choose(testCase.coded);
        mouseClick(testCase.find("codeMore"));
        const menu = testCase.find("codeMenu");
        tryCompare(menu, "visible", true);
        menu.chosen("setup");
        compare(codes.asked, ["showSetup"]);
        const sheet = testCase.find("setupSheet");
        verify(!sheet.shown, "asked, not answered");
        const rows = [];
        for (let i = 0; i < 29; i++)
            rows.push("10".repeat(15).slice(0, 29));
        codes.setup = {title: "Mail", key: "GEZD GNBV", form: "", code: {size: 29, rows: rows}};
        testCase.opened("setupSheet");
        compare(sheet.title, "Setup Key of “Mail”");
        verify(findChild(sheet, "setupCode").visible && findChild(sheet, "setupCode").width > 0);
        compare(findChild(sheet, "setupKey").text, "GEZD GNBV");
        compare(findChild(sheet, "setupKey").Accessible.name, "Key: G E Z D G N B V");
        verify(!findChild(sheet, "setupForm").visible);
        testCase.press(sheet, "Copy the Key");
        testCase.press(sheet, "Done");
        compare(codes.asked, ["showSetup", "copySetup", "hideSetup"]);
        // Without qrencode, the key alone; and it goes by itself when its time is over.
        codes.setup = {title: "Mail", key: "GEZD GNBV", form: "8 digits, every 30 seconds, SHA-1", code: null};
        testCase.opened("setupSheet");
        verify(!findChild(sheet, "setupCode").visible && findChild(sheet, "setupForm").visible);
        codes.setup = {};
        tryCompare(sheet, "shown", false);
    }

    function test_where_the_codes_do_not_go(): void {
        testCase.win.showDevices();
        testCase.opened("devicesSheet");
        verify(testCase.find("devicesLimits").text.includes("one-time codes"));
        testCase.backend.devices.on = true;
        tryVerify(() => findChild(testCase.win.contentItem, "devicesCodes") !== null);
        verify(!testCase.find("devicesCodes").visible);
        testCase.backend.codes.count = 2;
        verify(testCase.find("devicesCodes").visible);
    }

    function test_the_check(): void {
        testCase.backend.checked = false;
        verify(!testCase.find("filter").visible);
        mouseClick(testCase.find("check"));
        compare(testCase.backend.asked, ["check"]);
        testCase.backend.checked = true;
        testCase.backend.flagged = 1;
        const filter = testCase.find("filter");
        verify(filter.visible);
        filter.picked("flagged");
        compare(testCase.backend.onlyFlagged, true);
    }

    function test_the_other_states_data(): var {
        return [
            {tag: "opening", state: "opening", text: "Opening the Vault…", action: "", asked: ""},
            {tag: "locked", state: "locked", text: "The Vault is locked", action: "Unlock…", asked: "unlock"},
            {tag: "absent", state: "absent", text: "The Vault does not answer", action: "Try Again", asked: "refresh"}
        ];
    }
    function test_the_other_states(data: var): void {
        put(testCase.backend.entries, []);
        testCase.backend.total = 0;
        testCase.backend.state = data.state;
        const said = testCase.find("vaultState");
        verify(said.visible && !testCase.find("empty").visible && !testCase.find("add").enabled);
        compare(said.text, data.text);
        compare(said.actionText, data.action);
        if (data.asked !== "") {
            waitForRendering(testCase.win.contentItem);
            mouseClick(findChild(said, "stateAction"));
            compare(testCase.backend.asked, [data.asked]);
        }
    }

    function test_an_empty_vault(): void {
        put(testCase.backend.entries, []);
        testCase.backend.total = 0;
        const said = testCase.find("empty");
        verify(said.visible && said.detail.includes("Sanaga"));
        compare(said.actionText, "Import…");
        verify(testCase.find("add").enabled && !testCase.find("check").enabled);
    }

    function test_part_of_it_is_locked(): void {
        testCase.backend.partly = true;
        const said = testCase.find("partly");
        verify(said.visible);
        mouseClick(findChild(said, "stateAction"));
        compare(testCase.backend.asked, ["unlock"]);
    }

    // The passkeys are another part of the same window: nothing is asked of their program before it shows.
    function test_the_passkeys_part(): void {
        const keys = testCase.backend.passkeys;
        const list = testCase.find("passwords");
        compare(keys.asked, []);
        compare(testCase.find("passkeys").visible, false);
        choose(testCase.ana);
        testCase.backend.shown = "secret";

        testCase.find("part").picked("passkeys");
        compare(testCase.win.keys, true);
        compare(keys.asked, ["refresh"]);
        compare(testCase.backend.shown, "", "a password does not stay shown behind the other part");
        compare(list.count, 1);
        compare(testCase.find("search").accessibleName, "Search passkeys");
        verify(testCase.find("passkeys").visible);
        verify(!testCase.find("detail").visible);
        compare(testCase.win.chosen, false, "no command of the passwords acts here");
        verify(!testCase.find("add").visible && !testCase.find("check").visible);

        // The search is one, for both parts.
        testCase.find("search").forceActiveFocus();
        type("ba");
        compare(keys.query, "ba");
        keyClick(Qt.Key_Return);
        compare(keys.current, "k1");
        keys.entry = {key: "k1", site: "bank.example <b>x</b>", account: "", added: "30 December 2026"};
        waitForRendering(testCase.win.contentItem);
        compare(testCase.find("passkeyTitle").textFormat, Text.PlainText);
        compare(testCase.find("passkeyTitle").text, "bank.example <b>x</b>");
        compare(testCase.find("passkeyAdded").value, "30 December 2026");

        // Remove asks, and Return does not say yes.
        mouseClick(testCase.find("removePasskey"));
        const sheet = opened("forgetSheet");
        verify(sheet.message.includes("another way in"));
        compare(keys.asked.includes("forget"), false);
        press(sheet, "Remove");
        tryVerify(() => keys.asked.includes("forget"));
        compare(testCase.backend.asked.includes("remove"), false, "a password was not deleted in its place");

        testCase.find("part").picked("passwords");
        compare(testCase.win.keys, false);
        verify(testCase.find("detail").visible);
    }

    function test_the_passkeys_switch(): void {
        const keys = testCase.backend.passkeys;
        testCase.win.showPart(true);
        const use = testCase.find("usePasskeys");
        compare(use.checked, false);
        // What it does, for whom, and what is not there.
        for (const word of ["Chromium", "Firefox", "Sanaga", "synced", "another way"])
            verify(testCase.find("aboutPasskeys").text.includes(word), word);
        use.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Space);
        verify(keys.asked.includes("turn true"));
        compare(use.checked, false, "the switch shows what is, not what was asked");
        keys.busy = true;
        compare(use.enabled, false);
        keys.on = true;
        keys.busy = false;
        compare(use.checked, true);
        compare(testCase.find("broken").visible, false);
        keys.broken = true;
        compare(testCase.find("broken").visible, true);
        keys.known = false;
        compare(use.enabled, false, "not read yet: nothing to turn");
        compare(testCase.find("broken").visible, false);
    }

    function test_the_passkeys_states(): void {
        const keys = testCase.backend.passkeys;
        testCase.win.showPart(true);
        const state = testCase.find("passkeyState");
        compare(state.text, "Choose a passkey");
        keys.entries.clear();
        keys.total = 0;
        compare(state.text, "No passkeys yet");
        verify(testCase.find("search").enabled);
        keys.state = "opening";
        compare(state.busy, true);
        keys.state = "failed";
        compare(state.text, "The passkeys could not be read");
        keys.asked = [];
        state.actionTriggered();
        compare(keys.asked, ["refresh"]);
        keys.state = "locked";
        compare(state.text, "The Vault is locked");
        verify(!testCase.find("search").enabled);
        state.actionTriggered();
        verify(testCase.backend.asked.includes("unlock"));
        // The commands of the passwords bring their part back.
        testCase.win.compose();
        opened("editSheet");
        compare(testCase.win.keys, false);
    }

    function test_between_devices_off_then_on(): void {
        const devices = testCase.backend.devices;
        testCase.win.showDevices();
        const sheet = opened("devicesSheet");
        // What it is, who carries the file, and what does not go.
        for (const word of ["KeePass", "Nextcloud", "Syncthing", "phone"])
            verify(sheet.message.includes(word), word);
        verify(testCase.find("devicesLimits").text.includes("your passkeys"));
        verify(testCase.find("createFile").enabled && testCase.find("useFile").enabled);
        press(sheet, "Done");
        tryCompare(sheet, "shown", false);
        compare(devices.asked, ["conceal"], "the file's password does not stay behind a closed sheet");
        devices.asked = [];

        // A new file: its password twice, and how strong it is.
        testCase.find("deviceFileSheet").openFor("file:///home/ana/Nextcloud/My%20passwords.kdbx", true);
        const form = opened("deviceFileSheet");
        compare(form.title, "Create “My passwords.kdbx”");
        type("short");
        keyClick(Qt.Key_Tab);
        tryCompare(testCase.find("strength"), "text", "Easy to guess: make it longer.");
        compare(testCase.find("filePassword").length, 5, "what was typed is still there");
        type("other");
        press(form, "Turn On");
        compare(form.errorText, "The two passwords are not the same.");
        compare(devices.asked, []);
        mouseClick(testCase.find("proposeFilePassword"));
        compare(testCase.find("strength").text, "Strong password.");
        press(form, "Turn On");
        compare(devices.asked, ["create file:///home/ana/Nextcloud/My%20passwords.kdbx aaaaa-bbbbb-ccccc-ddddd"]);
        compare(form.confirmEnabled, false, "one question at a time");
        // Refused: why, and nothing to type again.
        devices.refused("There is already a file with this name.");
        compare(form.errorText, "There is already a file with this name.");
        compare(form.confirmEnabled, true);
        compare(testCase.find("filePasswordAgain").empty, false);
        press(form, "Turn On");
        // The confirmation was closed.
        testCase.backend.failed("You closed the confirmation. Nothing was changed.");
        compare(form.confirmEnabled, true);
        verify(form.shown);
        press(form, "Turn On");
        devices.on = true;
        devices.turnedOn();
        tryCompare(form, "shown", false);
        press(opened("devicesSheet"), "Done");

        // One of another device: typed once.
        testCase.find("deviceFileSheet").openFor("file:///home/ana/x.kdbx", false);
        opened("deviceFileSheet");
        compare(testCase.find("filePassword").empty, true, "nothing is left of the last one");
        compare(testCase.find("filePasswordAgain").visible, false);
        compare(testCase.find("proposeFilePassword").visible, false);
        press(form, "Turn On");
        compare(form.errorText, "Type the password of the file.");
        devices.asked = [];
        testCase.find("filePassword").forceActiveFocus();
        type("theirs");
        keyClick(Qt.Key_Return);
        compare(devices.asked, ["join file:///home/ana/x.kdbx theirs"]);
        // The session locks: the sheet goes, and what it held.
        testCase.backend.lockedAway();
        tryCompare(form, "shown", false);
        compare(testCase.find("filePassword").empty, true);
    }

    function test_between_devices_on(): void {
        const devices = testCase.backend.devices;
        devices.on = true;
        devices.last = "12/30/26 10:20 AM";
        compare(testCase.find("partly").visible, false);
        testCase.win.showDevices();
        const sheet = opened("devicesSheet");
        compare(testCase.find("devicesFile").value, "Passwords.kdbx, in ~/Nextcloud");
        compare(testCase.find("devicesLast").value, "12/30/26 10:20 AM");
        compare(testCase.find("devicesTrouble").visible, false);
        mouseClick(testCase.find("devicesNow"));
        mouseClick(testCase.find("devicesShow"));
        compare(devices.asked, ["now", "reveal"]);
        verify(!testCase.find("devicesPassword").value.includes("s3cret"));
        devices.shown = "s3cret";
        compare(testCase.find("devicesPassword").value, "s3cret");
        mouseClick(testCase.find("devicesShow"));
        compare(devices.shown, "");
        devices.running = true;
        compare(testCase.find("devicesNow").enabled, false);
        devices.running = false;

        // A trouble is said here, and in the window once the sheet is closed.
        devices.trouble = "The file is not where it was.";
        compare(testCase.find("devicesTrouble").visible, true);
        compare(testCase.find("devicesAgain").visible, false);
        devices.otherPassword = true;
        compare(testCase.find("devicesAgain").visible, true);
        press(sheet, "Done");
        const line = testCase.find("partly");
        compare(line.visible, true);
        line.actionTriggered();
        opened("devicesSheet");
        press(sheet, "Type Its New Password…");
        opened("deviceFileSheet");
        verify(testCase.find("deviceFileSheet").file.toString().endsWith("/Nextcloud/Passwords.kdbx"));
        testCase.find("deviceFileSheet").cancel();

        // Most of them are gone at once: nothing is done before an answer.
        devices.trouble = "";
        devices.otherPassword = false;
        devices.goneFrom = "vault";
        devices.gone = 9;
        testCase.win.showDevices();
        opened("devicesSheet");
        verify(testCase.find("devicesTrouble").visible);
        devices.asked = [];
        mouseClick(testCase.find("devicesRestore"));
        mouseClick(testCase.find("devicesDelete"));
        compare(devices.asked, ["answer false", "answer true"]);
        // One is asked about too, in words for one.
        verify(testCase.find("devicesTrouble").text.startsWith("9 passwords"));
        devices.gone = 1;
        verify(testCase.find("devicesTrouble").text.startsWith("1 password of the file is"));
        compare(testCase.find("devicesRestore").text, "Bring It Back Here");
        compare(testCase.find("devicesDelete").text, "Delete It in the File Too");
        devices.goneFrom = "file";
        verify(testCase.find("devicesTrouble").text.startsWith("1 password is"));
        compare(testCase.find("devicesRestore").text, "Put It Back in the File");
        compare(testCase.find("devicesDelete").text, "Delete It Here Too");
        devices.goneFrom = "";
        compare(testCase.find("devicesTrouble").visible, false);
        // The file of another device has a password that is easy to guess: it is used, and said.
        compare(testCase.find("devicesEasy").visible, false);
        devices.easy = true;
        compare(testCase.find("devicesEasy").visible, true);
        verify(testCase.find("devicesEasy").Accessible.name.includes("easy to guess"));
        verify(testCase.find("devicesEasy").y + testCase.find("devicesEasy").height <= testCase.find("devicesOff").parent.y);
        devices.easy = false;
        // What this Vault would change stays in the file, and that is said.
        compare(testCase.find("devicesUnfit").visible, false);
        devices.unfit = 1;
        compare(testCase.find("devicesUnfit").visible, true);
        verify(testCase.find("devicesUnfit").text.startsWith("1 password holds “\\” or starts"), testCase.find("devicesUnfit").text);
        devices.unfit = 3;
        verify(testCase.find("devicesUnfit").text.startsWith("3 passwords hold “\\” or start"), testCase.find("devicesUnfit").text);
        verify(testCase.find("devicesUnfit").y + testCase.find("devicesUnfit").height <= testCase.find("devicesOff").parent.y);
        devices.unfit = 0;
        devices.asked = [];

        // Off asks, and says that the file stays.
        press(sheet, "Turn Off…");
        const off = opened("devicesOffSheet");
        verify(off.message.includes("file stays"));
        compare(devices.asked.includes("leave"), false);
        press(off, "Turn Off");
        verify(devices.asked.includes("leave"));

        // A deletion says how far it goes.
        choose(testCase.ana);
        testCase.win.askDelete();
        verify(opened("deleteSheet").message.includes("other devices"));
    }
}
