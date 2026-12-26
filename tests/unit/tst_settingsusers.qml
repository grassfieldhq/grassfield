import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/settings/qml/Users.js" as Users
import "../../apps/settings/qml" as SettingsQml

// Settings > Users (owner decision Q-59, ADR-0077): the pure rules (Users.js: the state, the guards, the names), then the pane
// and its sheets over a fake backend (no AccountsService, no bus: nothing here can reach the machine's accounts): the list and
// its states (reading, an answer, a failure, a change signalled), the account's sheet (the last administrator's right, the
// account in use and a logged-in one that cannot be removed), Add Account… (a request only once every field is usable, the
// passwords emptied once it went), Remove Account… (the home folder kept unless erasing is chosen), and nothing in a dev session.
TestCase {
    id: testCase
    name: "SettingsUsers"
    width: 700
    height: 900
    visible: true
    when: windowShown

    function stateJson(extra) {
        const accounts = [
            {uid: 1000, name: "ada", fullName: "Ada Moss", admin: true, picture: "/var/lib/AccountsService/icons/ada", self: true, signedIn: true, locked: false, homed: false},
            {uid: 1001, name: "ben", fullName: "Ben Heath", admin: false, picture: "/home/ben/.face", self: false, signedIn: false, locked: false, homed: false},
            {uid: 1002, name: "cal", fullName: "", admin: false, picture: "", self: false, signedIn: true, locked: false, homed: false}
        ];
        return JSON.stringify(Object.assign({self: 1000, accounts: accounts, admins: 1, signedInKnown: true}, extra || {}));
    }

    function test_parseState() {
        const s = Users.parseState(testCase.stateJson());
        compare(s.accounts.map(a => a.name), ["ada", "ben", "cal"], "the account in use first, then by the name shown");
        compare(s.admins, 1);
        verify(s.signedInKnown);
        compare(s.accounts[1].picture, "", "a picture outside AccountsService's folder is never shown");
        compare(Users.shownName(s.accounts[2]), "cal", "no full name: the login name");
        compare(Users.parseState("nope"), null);
        compare(Users.parseState("{}"), null);
        const odd = Users.parseState(JSON.stringify({accounts: [{uid: "1", name: "x"}, {uid: 0, name: "root"}, {uid: 1.5, name: "y"}, {uid: 5, name: ""}, {uid: 1010, name: "zed"}]}));
        compare(odd.accounts.map(a => a.name), ["zed"], "malformed entries dropped");
        verify(!odd.signedInKnown);
        compare(Users.pictureUrl(s.accounts[0], 3), "image://accountpicture/ada?v=3", "never the file: the Backend's provider");
        compare(Users.pictureUrl(s.accounts[1], 3), "");
    }

    function test_guards() {
        const s = Users.parseState(testCase.stateJson());
        const [ada, ben, cal] = s.accounts;
        compare(Users.removalBlock(s, ada), "self");
        compare(Users.removalBlock(s, ben), "");
        compare(Users.removalBlock(s, cal), "signedIn");
        compare(Users.demotionBlock(s, ada), "lastAdmin");
        compare(Users.demotionBlock(s, ben), "");
        const unknown = Users.parseState(testCase.stateJson({signedInKnown: false}));
        compare(Users.removalBlock(unknown, unknown.accounts[1]), "unknown");
        // Ben the only administrator: he can neither lose the right nor be removed.
        const other = Users.parseState(JSON.stringify({accounts: [
            {uid: 1000, name: "ada", admin: false, self: true},
            {uid: 1001, name: "ben", admin: true}], signedInKnown: true}));
        compare(Users.removalBlock(other, other.accounts[1]), "lastAdmin");
        compare(Users.demotionBlock(other, other.accounts[1]), "lastAdmin");
        const two = Users.parseState(JSON.stringify({accounts: [
            {uid: 1000, name: "ada", admin: true, self: true},
            {uid: 1001, name: "ben", admin: true}], signedInKnown: true}));
        compare(Users.demotionBlock(two, two.accounts[0]), "", "two administrators: the one in use may give it up");
        compare(Users.removalBlock(two, two.accounts[1]), "");
    }

    function test_names() {
        const s = Users.parseState(testCase.stateJson());
        for (const good of ["dana", "_svc", "a-b_c9"])
            verify(Users.validLogin(good), good);
        for (const bad of ["", "Dana", "9lives", "-x", "a b", "a.b", "ada$", "élise", "x".repeat(33)])
            verify(!Users.validLogin(bad), bad);
        compare(Users.loginProblem("ben", s), "taken");
        compare(Users.loginProblem("Ben", s), "invalid");
        compare(Users.loginProblem("dana", s), "");
        compare(Users.loginFor("Élise Martin", s), "elise");
        compare(Users.loginFor("Ben Heath", s), "benheath", "the first name is taken: the whole name");
        compare(Users.loginFor("42 Zoé", s), "zoe", "a word of digits only is no name");
        compare(Users.loginFor("", s), "");
        compare(Users.fullNameProblem("Dana Glen"), "");
        compare(Users.fullNameProblem("  "), "empty");
        compare(Users.fullNameProblem("Glen, Dana"), "characters");
        compare(Users.fullNameProblem("a:b"), "characters");
        compare(Users.fullNameProblem("Ada \u202eMoss"), "characters", "no bidirectional control");
        compare(Users.fullNameProblem("Mohammad\u200cReza"), "", "a joiner stays");
        for (const br of ["\n", "\r", "\u0085", "\u2028", "\u2029"])
            compare(Users.fullNameProblem("Ada" + br + "Moss"), "characters", "no line break: " + br.charCodeAt(0));
        compare(Users.fullNameProblem("x".repeat(129)), "long");
        verify(Users.passwordsReady("abc", "abc"));
        verify(!Users.passwordsReady("abc", "abd"));
        verify(!Users.passwordsReady("", ""));
    }

    Component {
        id: fakeBackend
        QtObject {
            property bool devSession: false
            property var busQueries: []
            property var busActions: []
            property var followed: []
            signal finished(string tag, bool ok, string output)
            signal failed(string tag, string reason)
            signal failureDetail(string tag, string detail)
            signal busChanged(string what)
            signal suppressed(string what)
            function busQuery(what: string, tag: string): void {
                busQueries.push({what: what, tag: tag});
            }
            function busAct(what: string, op: var, tag: string): bool {
                busActions.push({what: what, op: op, tag: tag});
                return true;
            }
            function followBus(what: string): void {
                followed.push(what);
            }
            // The system's rule for passwords, the locales of the computer, and the change under way (the real Backend's latch).
            property string pwquality: ""
            property var queries: []
            property var pendingActions: ({})
            function readText(path: string): var {
                return {exists: pwquality !== "", ok: true, text: path === "/etc/security/pwquality.conf" ? pwquality : ""};
            }
            function query(argv: var, tag: string): void {
                queries.push({argv: argv, tag: tag});
            }
        }
    }

    Component {
        id: serviceComp
        SettingsQml.SystemService {}
    }

    Component {
        id: pageComp
        SettingsQml.UsersPage {
            anchors.fill: parent
        }
    }

    Component {
        id: accountSheetComp
        SettingsQml.AccountSheet {}
    }

    Component {
        id: addSheetComp
        SettingsQml.AddAccountSheet {}
    }

    Component {
        id: removeSheetComp
        SettingsQml.RemoveAccountSheet {}
    }

    Component {
        id: passwordSheetComp
        SettingsQml.AccountPasswordSheet {}
    }

    function make(comp, dev, props) {
        const backend = createTemporaryObject(fakeBackend, testCase, {devSession: dev === true});
        const system = createTemporaryObject(serviceComp, testCase, {backend: backend});
        const item = createTemporaryObject(comp, testCase, Object.assign({backend: backend, system: system}, props || {}));
        verify(item);
        return {backend: backend, system: system, item: item};
    }

    function makeSheet(comp, dev, props) {
        const backend = createTemporaryObject(fakeBackend, testCase, {devSession: dev === true});
        const system = createTemporaryObject(serviceComp, testCase, {backend: backend});
        const item = createTemporaryObject(comp, testCase, Object.assign({system: system, width: testCase.width, height: testCase.height}, props || {}));
        verify(item);
        return {backend: backend, system: system, item: item};
    }

    function find(item, pred) {
        if (!item)
            return null;
        if (pred(item))
            return item;
        const kids = item.children || [];
        for (let i = 0; i < kids.length; i++) {
            const hit = find(kids[i], pred);
            if (hit)
                return hit;
        }
        if (item.contentItem && item.contentItem !== item) {
            const hit = find(item.contentItem, pred);
            if (hit)
                return hit;
        }
        return null;
    }

    function findAll(item, pred, out) {
        out = out || [];
        if (!item)
            return out;
        if (pred(item))
            out.push(item);
        const kids = item.children || [];
        for (let i = 0; i < kids.length; i++)
            findAll(kids[i], pred, out);
        return out;
    }

    function test_paneStates() {
        const t = make(pageComp, false);
        compare(t.backend.followed, ["accounts"], "AccountsService's signals are followed");
        compare(t.backend.busQueries[0], {what: "accounts.state", tag: "accounts.state"});
        compare(t.item.accountsState, null, "reading: no rows yet");
        t.backend.finished("accounts.state", true, testCase.stateJson());
        compare(t.item.accountsState.accounts.length, 3);
        const rows = findAll(t.item, i => i.navigation === true && i.title !== undefined && i.visible);
        compare(rows.map(r => r.title), ["Ada Moss", "Ben Heath", "cal"]);
        compare(rows[0].subtitle, "Administrator, you");
        compare(rows[1].subtitle, "Standard");
        compare(rows[2].subtitle, "Standard, logged in");
        const opened = [];
        t.item.accountRequested.connect(uid => opened.push(uid));
        rows[1].clicked();
        compare(opened, [1001]);
        const added = [];
        t.item.addRequested.connect(() => added.push(true));
        find(t.item, i => i.text === "Add Account…" && i.push !== undefined).clicked();
        compare(added.length, 1);
        // A change elsewhere (AccountsService's signal) and an action's answer: read again.
        const before = t.backend.busQueries.length;
        t.backend.busChanged("accounts");
        t.backend.busChanged("nm");
        compare(t.backend.busQueries.length, before + 1);
        t.backend.finished("accounts.act", true, "");
        compare(t.backend.busQueries.length, before + 2);
        // AccountsService not there: the reason under the list.
        t.backend.failed("accounts.state", "the service is not running");
        t.backend.finished("accounts.state", false, "");
        compare(t.item.stateError, "the service is not running");
        compare(t.item.accountsState, null);
        // A malformed answer is no list.
        t.backend.finished("accounts.state", true, "[1,2]");
        compare(t.item.stateError, "-");
    }

    function test_accountSheetGuards() {
        const state = Users.parseState(testCase.stateJson());
        const t = makeSheet(accountSheetComp, false, {accountsState: state});
        const sheet = t.item;
        sheet.openFor(1000);
        compare(sheet.title, "Ada Moss");
        compare(sheet.removal, "self");
        compare(sheet.demotion, "lastAdmin");
        const remove = find(sheet, i => i.text === "Remove Account…" && i.push !== undefined);
        verify(!remove.enabled, "never the account in use");
        const adminRow = find(sheet, i => i.check === true && i.title === "Administrator");
        verify(adminRow.checkedState);
        verify(!adminRow.checkEnabled, "the only administrator keeps the right");
        verify(find(sheet, i => i.subtitle === "This is the account you are using." && i.visible));
        sheet.close();
        // A logged-in account cannot be removed either.
        sheet.openFor(1002);
        verify(!find(sheet, i => i.text === "Remove Account…" && i.push !== undefined).enabled);
        verify(find(sheet, i => i.subtitle === "This person is logged in. They must log out first."));
        sheet.close();
        // Ben: removable, may become an administrator at once; Remove Account… hands over to its confirmation.
        sheet.openFor(1001);
        const removeBen = find(sheet, i => i.text === "Remove Account…" && i.push !== undefined);
        verify(removeBen.enabled);
        const benAdmin = find(sheet, i => i.check === true && i.title === "Administrator");
        verify(benAdmin.checkEnabled);
        benAdmin.checkToggled(true);
        compare(t.backend.busActions[0].op, {op: "account.setAdmin", uid: 1001, admin: true});
        compare(t.backend.busActions[0].tag, "accounts.act");
        const removals = [];
        sheet.removeRequested.connect(a => removals.push(a.uid));
        removeBen.clicked();
        compare(removals, [1001]);
        verify(!sheet.shown, "one sheet at a time");
        // Removing the right is asked first: the sheet hands over, nothing is sent.
        const state2 = Users.parseState(testCase.stateJson({admins: 2}).replace('"admin":false', '"admin":true'));
        sheet.accountsState = state2;
        sheet.openFor(1001);
        const revokes = [];
        sheet.revokeRequested.connect(a => revokes.push(a.uid));
        const sent = t.backend.busActions.length;
        find(sheet, i => i.check === true && i.title === "Administrator").checkToggled(false);
        compare(revokes, [1001]);
        compare(t.backend.busActions.length, sent);
        // The account removed elsewhere: the sheet closes.
        sheet.openFor(1002);
        sheet.accountsState = Users.parseState(JSON.stringify({accounts: [{uid: 1000, name: "ada", admin: true, self: true}], signedInKnown: true}));
        verify(!sheet.shown);
    }

    function test_addAccount() {
        const state = Users.parseState(testCase.stateJson());
        const t = makeSheet(addSheetComp, false, {accountsState: state});
        const sheet = t.item;
        sheet.openSheet();
        verify(sheet.shown);
        verify(!sheet.confirmEnabled);
        const form = sheet.form;
        form.fullNameField.text = "Dana Glen";
        compare(form.loginField.text, "dana", "proposed from the full name");
        form.passwordField.text = "correct horse";
        form.verifyField.text = "correct hors";
        verify(!sheet.confirmEnabled, "the passwords differ");
        form.verifyField.text = "correct horse";
        verify(sheet.confirmEnabled);
        form.loginField.text = "ben";
        compare(sheet.loginProblem, "taken");
        verify(!sheet.confirmEnabled, "a name already listed");
        form.loginField.text = "Dana";
        verify(!sheet.confirmEnabled, "upper case");
        form.loginField.text = "dana";
        form.adminChoice.checked = true;
        // A1-07: the language, of those this computer has; the session's own first.
        compare(t.backend.queries, [{argv: ["locale", "-a"], tag: "accounts.languages"}]);
        const own = Qt.locale().name + ".UTF-8";
        t.backend.finished("accounts.languages", true, "C\nC.utf8\nPOSIX\nfr_FR.utf8\n" + Qt.locale().name + ".utf8\n");
        compare(sheet.language, own);
        const languages = find(sheet, i => i.objectName === "accountLanguage");
        verify(languages.visible);
        verify(languages.model.some(m => m.id === "fr_FR.UTF-8" && m.text === "Français"));
        languages.picked("fr_FR.UTF-8");
        // A13-12: the rule is written, and a password that is too short is told here, with nothing lost.
        verify(find(sheet, i => i.visible && String(i.text).indexOf("At least 8 characters") === 0) !== null);
        form.passwordField.text = "short";
        form.verifyField.text = "short";
        sheet.confirm();
        verify(sheet.errorText.indexOf("at least 8 characters") > 0, sheet.errorText);
        compare(form.passwordField.text, "short");
        compare(t.backend.busActions.length, 0);
        form.passwordField.text = "correct horse";
        compare(sheet.errorText, "");
        form.verifyField.text = "correct horse";
        sheet.confirm();
        compare(t.backend.busActions.length, 1);
        compare(t.backend.busActions[0].op, {op: "account.create", name: "dana", fullName: "Dana Glen", password: "correct horse", admin: true, language: "fr_FR.UTF-8"});
        compare(form.passwordField.text, "", "the passwords are emptied once the request went");
        compare(form.verifyField.text, "");
        verify(sheet.shown, "it waits for the answer");
        t.backend.failed("accounts.act", "not allowed: the system refused the request");
        compare(sheet.errorText, "The account was not created: not allowed: the system refused the request.");
        verify(sheet.shown);
        t.backend.finished("accounts.act", false, "");
        // A2a-28: the cursor is in the first field that was emptied; the page behind does not repeat the reason.
        verify(form.passwordField.activeFocus);
        compare(t.system.errors["accounts.act"], undefined);
        // A2a-25: the second try takes the refusal of the first one away, and says that it works.
        form.passwordField.text = "correct horse 2";
        form.verifyField.text = "correct horse 2";
        sheet.errorText = "The account was not created.";
        const working = find(sheet, i => i.objectName === "accountWorking");
        verify(!working.visible);
        sheet.confirm();
        t.backend.pendingActions = {"accounts.act": "add account"};
        compare(sheet.errorText, "");
        verify(working.visible);
        // What is typed meanwhile (for the administrator's prompt, before it is there) lands in no field; refused, the first
        // emptied field has the keyboard again.
        wait(0);
        keyClick(Qt.Key_M);
        compare(form.verifyField.text + form.passwordField.text, "");
        t.backend.pendingActions = {};
        t.backend.finished("accounts.act", false, "");
        wait(0);
        verify(form.passwordField.activeFocus);
        keyClick(Qt.Key_M);
        compare(form.passwordField.text, "m");
        const made = [];
        sheet.created.connect(name => made.push(name));
        t.backend.finished("accounts.act", true, "");
        verify(!sheet.shown, "created: closed");
        compare(made, ["Dana Glen"]);
        // A full name with a comma is refused before anything is sent.
        sheet.openSheet();
        compare(sheet.form.fullNameField.text, "", "a new sheet starts empty");
        sheet.form.fullNameField.text = "Glen, Dana";
        sheet.form.loginField.text = "dana";
        sheet.form.passwordField.text = "x";
        sheet.form.verifyField.text = "x";
        verify(!sheet.confirmEnabled);
        sheet.cancel();
        compare(sheet.form.passwordField.text, "", "Cancel empties the passwords");
    }

    function test_addAccountInDevSession() {
        const t = makeSheet(addSheetComp, true, {accountsState: Users.parseState(testCase.stateJson())});
        const sheet = t.item;
        sheet.openSheet();
        sheet.form.fullNameField.text = "Dana";
        sheet.form.passwordField.text = "correct horse";
        sheet.form.verifyField.text = "correct horse";
        sheet.confirm();
        compare(t.backend.busActions.length, 0, "a dev session sends nothing");
        compare(sheet.errorText, "Not applied in a dev session.");
        verify(t.system.suppressedNote);
    }

    function test_removeAccount() {
        const state = Users.parseState(testCase.stateJson());
        const t = makeSheet(removeSheetComp, false);
        const sheet = t.item;
        verify(sheet.destructive);
        verify(sheet.returnCancels, "Remove Account is never the default");
        sheet.openFor(state.accounts[1]);
        compare(sheet.title, "Remove the account “Ben Heath”?");
        verify(!sheet.eraseHome, "the home folder is kept by default");
        sheet.confirm();
        compare(t.backend.busActions[0].op, {op: "account.delete", uid: 1001, keepHome: true});
        sheet.openFor(state.accounts[1]);
        find(sheet, i => i.text === "Erase the home folder" && i.checked !== undefined).checked = true;
        verify(sheet.eraseHome);
        sheet.confirm();
        compare(t.backend.busActions[1].op, {op: "account.delete", uid: 1001, keepHome: false});
        sheet.openFor(state.accounts[1]);
        verify(!sheet.eraseHome, "each time: kept unless chosen again");
        sheet.cancel();
        compare(t.backend.busActions.length, 2, "Cancel sends nothing");
    }

    function test_changePassword() {
        const state = Users.parseState(testCase.stateJson());
        const t = makeSheet(passwordSheetComp, false);
        const sheet = t.item;
        // One's own password (owner decision of 2026-12-13): the current one first, through PAM, no administrator.
        sheet.openFor(state.accounts[0]);
        verify(sheet.own);
        verify(sheet.form.currentField.visible);
        verify(sheet.message.indexOf("current password") >= 0);
        verify(sheet.message.indexOf("Vault opens with it") >= 0, "the Vault follows");
        sheet.form.passwordField.text = "new secret pass";
        sheet.form.verifyField.text = "new secret pass";
        verify(!sheet.confirmEnabled, "not without the current password");
        sheet.form.currentField.text = "old secret pass";
        verify(sheet.confirmEnabled);
        sheet.confirm();
        compare(t.backend.busActions[0].op, {op: "account.setOwnPassword", current: "old secret pass", password: "new secret pass"});
        compare(sheet.form.passwordField.text, "", "the new password is emptied once the request went");
        compare(sheet.form.verifyField.text, "");
        // A13-12: a new password that is refused is typed again, not the current one.
        t.backend.failed("accounts.act", "the password is too easy to guess");
        t.backend.finished("accounts.act", false, "");
        compare(sheet.form.currentField.text, "old secret pass");
        verify(sheet.form.passwordField.activeFocus);
        verify(sheet.shown, "a refusal keeps the sheet, never a second try by itself");
        compare(t.backend.busActions.length, 1);
        compare(t.system.errors["accounts.act"], undefined, "the page behind does not repeat it");
        // A current password that is refused is emptied, and the cursor is there (A2a-28).
        sheet.form.passwordField.text = "new secret pass";
        sheet.form.verifyField.text = "new secret pass";
        sheet.confirm();
        t.backend.failed("accounts.act", "the current password is not correct");
        t.backend.finished("accounts.act", false, "");
        compare(sheet.errorText, "The password was not changed: the current password is not correct.");
        compare(sheet.form.currentField.text, "");
        verify(sheet.form.currentField.activeFocus);
        // Too short: told before anything is sent, by the system's own rule.
        sheet.cancel();
        compare(sheet.form.passwordField.text, "");
        t.backend.pwquality = "# rules\nminlen = 12\n";
        sheet.openFor(state.accounts[0]);
        verify(find(sheet, i => i.visible && String(i.text).indexOf("At least 12 characters") === 0) !== null);
        sheet.form.currentField.text = "old secret pass";
        sheet.form.passwordField.text = "eleven char";
        sheet.form.verifyField.text = "eleven char";
        const sent = t.backend.busActions.length;
        sheet.confirm();
        verify(sheet.errorText.indexOf("at least 12 characters") > 0, sheet.errorText);
        compare(t.backend.busActions.length, sent);
        compare(sheet.form.passwordField.text, "eleven char");
        // Changed: the sheet closes, empties everything and tells the page.
        const done = [];
        sheet.changed.connect(name => done.push(name));
        sheet.form.passwordField.text = "new secret pass";
        sheet.form.verifyField.text = "new secret pass";
        sheet.confirm();
        t.backend.finished("accounts.act", true, "updated");
        verify(!sheet.shown);
        compare(sheet.form.currentField.text, "");
        compare(done, [""]);
        t.backend.busActions = [{}];
        t.backend.pwquality = "";
        // Another account: AccountsService, after an administrator's password; no current password.
        sheet.openFor(state.accounts[1]);
        verify(!sheet.own);
        verify(!sheet.form.currentField.visible);
        compare(sheet.message, "Ben Heath will use this password the next time they log in. An administrator’s password is asked first.");
        sheet.form.passwordField.text = "another pass";
        sheet.form.verifyField.text = "another pass";
        sheet.confirm();
        compare(t.backend.busActions[1].op, {op: "account.setPassword", uid: 1001, password: "another pass"});
    }

    function test_vaultNote() {
        const t = make(pageComp, false);
        t.backend.finished("accounts.state", true, testCase.stateJson());
        compare(t.item.vaultNote, "");
        t.backend.finished("accounts.act", true, "own");
        compare(t.item.vaultNote, "own");
        verify(find(t.item, i => i.text !== undefined && String(i.text).indexOf("The Vault has a password of its own") >= 0 && i.visible));
        t.backend.finished("accounts.act", true, "failed");
        verify(find(t.item, i => i.text !== undefined && String(i.text).indexOf("it still opens with your old password") >= 0 && i.visible),
            "a failed re-key says so plainly");
        t.backend.finished("accounts.act", true, "updated");
        compare(t.item.vaultNote, "");
        t.backend.finished("accounts.act", true, "none");
        compare(t.item.vaultNote, "", "no Vault: nothing to say");
        // What was done is said once the sheet closed, until the next change; the Vault's note says it otherwise.
        const note = find(t.item, i => i.objectName === "accountsDone");
        t.item.done = "Your password was changed.";
        verify(note.visible);
        t.backend.finished("accounts.act", true, "own");
        verify(!note.visible);
        t.backend.finished("accounts.act", true, "none");
        t.backend.pendingActions = {"accounts.act": "rename account"};
        compare(t.item.done, "");
    }

    function test_passwordRuleAndLanguages() {
        compare(Users.minPassword(""), 8);
        compare(Users.minPassword("# minlen = 9\n  minlen=14 \n"), 14);
        compare(Users.minPassword("minlen = 2\n"), 6, "libpwquality never takes fewer");
        compare(Users.accountLanguages("C\nPOSIX\nen_US\nen_US.utf8\nfr_FR.UTF-8\nde_DE.utf8\nfr_FR@euro\n", "fr_FR"), ["fr_FR.UTF-8", "de_DE.UTF-8", "en_US.UTF-8"]);
        compare(Users.accountLanguages("", "fr_FR"), []);
    }

    function test_unknownOutcome() {
        const state = Users.parseState(testCase.stateJson());
        const t = makeSheet(passwordSheetComp, false);
        const sheet = t.item;
        sheet.openFor(state.accounts[0]);
        t.backend.failed("accounts.act", "it is not known whether the password changed: the system stopped answering after the new one");
        verify(sheet.errorText.indexOf("may have changed") >= 0, sheet.errorText);
        verify(sheet.errorText.indexOf("not changed:") < 0, "never told it failed");
        sheet.cancel();
    }

    // An account's picture never reaches an Image as a file (review of the Users pane, HIGH-1): only the provider's URL, and only
    // for a plain login name.
    function test_pictureUrlIsTheProvider() {
        compare(Users.pictureUrl({name: "ada", picture: "/var/lib/AccountsService/icons/ada"}, 1), "image://accountpicture/ada?v=1");
        compare(Users.pictureUrl({name: "../x", picture: "/var/lib/AccountsService/icons/../x"}, 1), "");
        compare(Users.pictureUrl({name: "ada", picture: ""}, 1), "");
    }
}
