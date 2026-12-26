pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/settings/qml" as SettingsQml

// Settings > General > Updates (ADR-0033; docs/specs/updates.md U8, U10-U14, U19, U21, U22, U44-U46; A11; owner decision Q-40):
// the badge of the General row, the check when the pane opens (the shell asked first, the checker run here without one), what
// each state shows in the status (one sentence, its detail, one primary action), the exact commands of Set Up…, Repair…,
// Turn Off…, the beta switch and Update Now, the password's wait and the written refusal with Show Details, Log Out… and
// Restart… after an update, and the dev guard. Update Now without a terminal (U24-U30, owner decision SU-M1): the runner's one
// launch, the run's phases, the step in plain words, its count and percentage on the shared ring and line, Cancel while it
// prepares, the pane opened again mid-run, what each end says (each kind of failure its own sentence, the programs' text
// behind Show Details), the terminal only as the exception the person chooses, the end's restart. The backend is a fake:
// nothing runs.
TestCase {
    id: testCase
    name: "SettingsSoftwareUpdate"
    width: 700
    height: 1400
    visible: true
    when: windowShown

    readonly property string stateFile: "/state/grassfield/software-update.json"
    readonly property string runFile: "/run/user/1000/grassfield/software-update-run.json"
    readonly property string runOp: "0123456789abcdef0123456789abcdef"
    readonly property string repositoryReady: "GRASSFIELD_REPO_BASE=https://packages.example.org\nGRASSFIELD_SIGNING_FINGERPRINT=0123456789ABCDEF0123456789ABCDEF01234567\n"
    readonly property string repositoryPlaceholder: "GRASSFIELD_REPO_BASE=https://packages.grassfield.site\nGRASSFIELD_SIGNING_FINGERPRINT=\n"
    // The Backend's written reasons (backend.cpp writtenToolFailure), as the real one gives them: never the tool's words.
    readonly property string refused: "not allowed: the system refused the request"
    readonly property string incomplete: "the system did not complete it"

    function iso(ms) {
        return new Date(ms).toISOString().replace(/\.\d{3}Z$/, "Z");
    }

    function answer(state, extra, at) {
        return Object.assign({version: 1, state: state, channel: "stable", checkedAt: iso(at === undefined ? Date.now() : at)}, extra || {});
    }

    function available(at) {
        return answer("available", {
            grassfield: {installed: "1.0.0-1", available: "1.0.1-1", notes: [{version: "1.0.1-1", date: "2026-10-30", notes: {en: "Faster Dock.", fr: "Dock plus rapide."}}], notesError: null},
            omarchy: {installed: "4.0.4-1", available: "4.0.6-1"},
            others: 2,
            otherPackages: [{name: "glibc", installed: "2.42-1", available: "2.42-2"}, {name: "linux", installed: "6.18.1-1", available: "6.18.2-1"}]
        }, at);
    }

    Component {
        id: fakeBackend
        QtObject {
            property bool devSession: false
            property bool omarchyUpdate: true
            property bool updateRunner: true
            property string softwareUpdateRunFile: testCase.runFile
            property string homeDir: "/home/u"
            property string softwareUpdateFile: testCase.stateFile
            property var pendingActions: ({})
            property var files: ({})
            property var watched: []
            property var queries: []
            property var actions: []
            property var launches: []
            property var asks: []
            property var runs: []
            property var writes: []
            property var programs: []
            function programExists(path: string): bool {
                return programs.indexOf(path) >= 0;
            }
            // Omarchy's update lock held by a live process (Backend.updateLockHeld, U41).
            property bool lockHeld: true
            function updateLockHeld(): bool {
                return lockHeld;
            }
            signal finished(string tag, bool ok, string output)
            signal failed(string tag, string reason)
            signal failureDetail(string tag, string detail)
            signal fileChanged(string path)
            function readText(path: string): var {
                return {exists: files[path] !== undefined, ok: files[path] !== undefined, text: files[path] ?? ""};
            }
            function writeText(path: string, text: string): string {
                writes.push({path: path, text: text});
                return "";
            }
            function watch(path: string): bool {
                watched.push(path);
                return true;
            }
            // None of Omarchy's own commands: Firmware and System Snapshots have their test (tst_settingsupkeep.qml).
            function hasCommand(name: string): bool {
                return false;
            }
            function query(argv: var, tag: string): void {
                queries.push({argv: argv, tag: tag});
            }
            function act(what: string, argv: var, tag: string): bool {
                actions.push({argv: argv, tag: tag});
                const p = Object.assign({}, pendingActions);
                p[tag] = what;
                pendingActions = p;
                return true;
            }
            function launch(what: string, argv: var): bool {
                launches.push(argv);
                return true;
            }
            function askShellToCheck(tag: string): void {
                asks.push(tag);
            }
            function runUpdateChecker(tag: string): void {
                runs.push(tag);
            }
            // The Backend's end of a channel change: the latch released, then the written reason (the tool's own words first,
            // for Show Details), then the answer.
            function endAction(tag: string, ok: bool, reason: string, detail: string): void {
                const p = Object.assign({}, pendingActions);
                delete p[tag];
                pendingActions = p;
                if (!ok) {
                    if (detail !== undefined && detail !== "")
                        failureDetail(tag, detail);
                    failed(tag, reason);
                }
                finished(tag, ok, "");
            }
            function write(path: string, text: string): void {
                const f = Object.assign({}, files);
                if (text === null)
                    delete f[path];
                else
                    f[path] = text;
                files = f;
                fileChanged(path);
            }
        }
    }

    Component {
        id: storeComp
        QtObject {
            property var values: Object.assign({}, SettingsContract.ALL_DEFAULTS)
            property var writes: []
            function value(key: string): var {
                return values[key];
            }
            function set(key: string, v: var): bool {
                const e = {};
                e[key] = v;
                writes.push(e);
                values = Object.assign({}, values, e);
                return true;
            }
        }
    }

    Component {
        id: serviceComp
        SettingsQml.SystemService {}
    }

    Component {
        id: stateComp
        SettingsQml.SoftwareUpdateState {
            rebootMarker: "/home/u/.local/state/omarchy/reboot-required"
            kernelReleaseFile: "/proc/osrelease"
            modulesDir: "/modules"
        }
    }

    Component {
        id: pageComp
        SettingsQml.SoftwareUpdatePage {
            anchors.fill: parent
        }
    }

    Component {
        id: generalComp
        SettingsQml.GeneralPage {
            anchors.fill: parent
        }
    }

    // A1-10: the way to Omarchy, in Settings > General: what the next login opens is read, changed by grassfield-login, read again.
    function test_theSessionOfTheNextLogin() {
        const tool = "/usr/lib/grassfield/grassfield-login";
        const backend = createTemporaryObject(fakeBackend, testCase, {programs: [tool]});
        const system = createTemporaryObject(serviceComp, testCase, {backend: backend});
        const page = createTemporaryObject(generalComp, testCase, {backend: backend, system: system});
        const group = findChild(page, "nextLogin");
        verify(!group.visible, "no row before the choice is known");
        compare(backend.queries, [{argv: [tool, "get"], tag: "session.next"}]);
        backend.finished("session.next", true, "grassfield\n");
        verify(group.visible);
        const combo = findPopUp(group, "At the Next Login");
        compare(combo.value, "grassfield");
        combo.picked("omarchy");
        compare(backend.actions, [{argv: [tool, "set", "omarchy"], tag: "session.set"}]);
        verify(!combo.enabled, "one change at a time");
        backend.endAction("session.set", true, "", "");
        compare(backend.queries.length, 2, "read again");
        backend.finished("session.next", true, "omarchy\n");
        compare(combo.value, "omarchy");
        verify(group.footnote.indexOf("Grassfield at the Next Login") >= 0, "the way back is told");
        backend.finished("session.next", true, "something else");
        verify(!group.visible, "an unknown answer shows no choice");
        const none = createTemporaryObject(fakeBackend, testCase, {});
        const bare = createTemporaryObject(generalComp, testCase, {backend: none, system: createTemporaryObject(serviceComp, testCase, {backend: none})});
        verify(!findChild(bare, "nextLogin").visible, "no grassfield-login: no row");
        compare(none.queries.length, 0);
    }

    function findPopUp(item, name) {
        if (item.picked !== undefined && item.accessibleName === name)
            return item;
        for (const child of item.children) {
            const found = findPopUp(child, name);
            if (found)
                return found;
        }
        return null;
    }

    Component {
        id: sheetComp
        SettingsQml.SoftwareUpdateSheet {
            anchors.fill: parent
        }
    }

    // `file`: software-update.json's object (null: none); `files`: more of the fake machine. The runner is installed unless
    // `runner: false` (a packaged Grassfield always has it).
    function make(file, options) {
        const o = options || {};
        const files = Object.assign({"/proc/osrelease": "6.18.1-arch1-1\n", "/modules/6.18.1-arch1-1": "", "/usr/share/grassfield/pacman/repository.conf": o.repository ?? testCase.repositoryReady,
            "/etc/conf.d/snapper": "# List of snapper configurations.\nSNAPPER_CONFIGS=\"root\"\n"}, o.files || {});
        if (file !== null)
            files[testCase.stateFile] = JSON.stringify(file);
        const backend = createTemporaryObject(fakeBackend, testCase, {devSession: o.dev === true, omarchyUpdate: o.omarchy !== false, updateRunner: o.runner !== false, files: files,
            lockHeld: o.lockHeld !== false});
        const system = createTemporaryObject(serviceComp, testCase, {backend: backend});
        const store = createTemporaryObject(storeComp, testCase);
        const updates = createTemporaryObject(stateComp, testCase, {backend: backend, system: system});
        if (o.channel !== undefined)
            backend.finished("update.channel", true, o.channel + "\n");
        if (o.hold !== undefined)
            backend.finished("update.hold", true, o.hold + "\n");
        const page = o.noPage ? null : createTemporaryObject(pageComp, testCase, {updates: updates, store: store, system: system});
        return {backend: backend, system: system, store: store, updates: updates, page: page};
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

    function shown(item, pred) {
        return find(item, i => i.visible && pred(i));
    }

    function row(page, title) {
        return shown(page, i => i.title === title && i.valueText !== undefined);
    }

    function button(page, text) {
        return shown(page, i => i.text === text && i.push === true);
    }

    // The status (UpdateStatus): its sentence, detail, step, symbol and actions.
    function status(page) {
        return find(page, i => i.objectName === "updateStatus");
    }

    // The terminal's exception (UpdateNote's state form), when shown.
    function note(page) {
        return shown(page, i => i.objectName === "updateNote");
    }

    function noteButton(page, text) {
        const n = note(page);
        return n ? shown(n, i => i.objectName === "stateAction" && i.text === text) : null;
    }

    // A written failure under a group (a StateMessage, leading).
    function failureNote(page, text) {
        return shown(page, i => i.text === text && i.leading === true && i.alert === true);
    }

    // The badge (U19): the releases the last success found, read from the shell's file; General's row shows it.
    // A pane left open past midnight no longer says "Today" for the day before (A12-06).
    function test_todayIsToday() {
        const page = make(null).page;
        const checked = Date.now();
        verify(page.when(checked).startsWith("Today, "));
        page.today = new Date(checked + 86400000).toDateString();
        verify(!page.when(checked).startsWith("Today, "), "the day has passed");
    }

    function test_theBadgeCountsTheReleases() {
        const t = make(available(), {noPage: true});
        compare(t.updates.count, 2);
        verify(t.backend.watched.indexOf(testCase.stateFile) >= 0, "the file is watched");
        verify(t.backend.watched.indexOf("/etc/pacman.d/grassfield.conf") >= 0, "and the channel's file");
        const general = createTemporaryObject(generalComp, testCase, {updateCount: t.updates.count});
        const nav = shown(general, i => i.text === "Updates" && i.badge !== undefined);
        verify(nav);
        compare(nav.badge, 2);
        compare(nav.Accessible.name, "Updates, 2 updates");
        const badge = shown(nav, i => i.count === 2 && i.spoken !== undefined);
        verify(badge, "the red count is drawn");
        // The shell writes a new answer: the badge follows.
        t.backend.write(testCase.stateFile, JSON.stringify(answer("up-to-date", {grassfield: {installed: "1.0.1-1", available: null}, omarchy: {installed: "4.0.6-1", available: null}})));
        compare(t.updates.count, 0);
        // A failure keeps the releases found (ADR-0033 d.6).
        const kept = SoftwareUpdateLogic.combine(available(), answer("failed", {error: "offline"}));
        t.backend.write(testCase.stateFile, JSON.stringify(kept));
        compare(t.updates.count, 2);
        t.backend.write(testCase.stateFile, "{half");
        compare(t.updates.count, 0, "a file that is not JSON counts nothing");
    }

    // The pane's form (UI audit 2026-12-09, section 10.5; Q-40): the heading in the heading face, a status with one sentence,
    // no info buttons and no "More Info…" link; the options are switch rows with their line.
    function test_thePanesForm() {
        const t = make(available(), {channel: "stable"});
        compare(find(t.page, i => i.objectName === "paneHeading").text, "Updates");
        const s = status(t.page);
        verify(s && s.visible);
        compare(s.text, "Updates are available");
        compare(s.glyph, "arrow-down-circle");
        compare(s.actionText, "Update Now");
        verify(!shown(t.page, i => i.accessibleName !== undefined && /details$/.test(String(i.accessibleName)) && i.clicked !== undefined), "no (i) buttons");
        verify(!shown(t.page, i => i.text === "More Info…"), "no link of that pattern");
        verify(!row(t.page, "Automatic Updates") && !row(t.page, "Beta Updates"), "no value rows that open a sheet");
        verify(shown(row(t.page, "Check for updates automatically"), i => i.toggled !== undefined && i.large !== undefined));
        verify(row(t.page, "Check for updates automatically").subtitle.indexOf("never downloads or installs anything by itself") > 0);
        verify(shown(row(t.page, "Beta versions of Grassfield"), i => i.toggled !== undefined && i.large !== undefined));
        // Fraunces in the heading only: the status's sentence is Inter.
        compare(find(s, i => i.objectName === "updateSentence").font.family, Appearance.fontFamily);
    }

    // U8: the pane checks when it opens, unless a check finished less than a minute ago; the shell is asked first.
    function test_thePaneChecksWhenItOpens() {
        const stale = make(available(Date.now() - 2 * 60 * 1000));
        compare(stale.backend.asks, ["update.ask"]);
        verify(stale.updates.checking);
        compare(stale.page.view.kind, "checking");
        compare(status(stale.page).text, "Checking for updates…");
        verify(status(stale.page).busy, "the shared spinner");
        verify(row(stale.page, "Checking for updates…"), "the last-checked row says so too");
        verify(!button(stale.page, "Check Now").enabled, "one check at a time");
        verify(!button(stale.page, "Update Now"), "not while the list is checked again");
        const fresh = make(available(Date.now() - 20 * 1000));
        compare(fresh.backend.asks, [], "a check finished 20 s ago");
        verify(!fresh.updates.checking);
        const ahead = make(available(Date.now() + 86400 * 1000));
        compare(ahead.backend.asks.length, 1, "dated later than now by a clock that was wrong: checked again (A12-07)");
        const never = make(null);
        compare(never.backend.asks, ["update.ask"], "never checked");
    }

    // The shell runs the check (it answered "ok"): the pane waits for the file's next answer, not for the pending logout alone.
    function test_theShellsAnswerEndsTheWait() {
        // One time for both files: checkedAt keeps whole seconds, and two Date.now() calls around the page's creation could
        // fall on either side of a second, which made the pending logout below look like a new answer (1 run in 4).
        const before = Date.now() - 5 * 60 * 1000;
        const t = make(available(before));
        t.backend.finished("update.ask", true, "ok\n");
        verify(t.updates.checking);
        compare(t.backend.runs, []);
        t.backend.write(testCase.stateFile, JSON.stringify(Object.assign(available(before), {logoutPending: true})));
        verify(t.updates.checking, "the pending logout written alone is no answer");
        t.backend.write(testCase.stateFile, JSON.stringify(answer("up-to-date", {grassfield: {installed: "1.0.1-1", available: null}, omarchy: {installed: "4.0.6-1", available: null}})));
        verify(!t.updates.checking);
        compare(status(t.page).text, "This computer is up to date");
        compare(status(t.page).glyph, "checkmark");
        compare(status(t.page).detail, "Grassfield 1.0.1, Omarchy 4.0.6");
        verify(button(t.page, "Check Now").enabled);
        button(t.page, "Check Now").clicked();
        compare(t.backend.asks, ["update.ask", "update.ask"], "Check Now, whatever the last check's age");
    }

    // U10: no shell (or a dev session without one): Settings runs the checker and keeps its answer in memory. A failed check says
    // a written sentence; the checker's own message is behind Show Details, never on the status.
    function test_withoutAShellSettingsChecksItself() {
        const t = make(null);
        t.backend.finished("update.ask", false, "");
        compare(t.backend.runs, ["update.run"]);
        verify(t.updates.checking);
        t.backend.finished("update.run", true, JSON.stringify(available()) + "\n");
        verify(!t.updates.checking);
        compare(t.updates.count, 2);
        compare(t.page.view.kind, "available");
        t.updates.check();
        t.backend.finished("update.ask", true, "refused\n");
        compare(t.backend.runs.length, 2, "a refusal is no check either");
        t.backend.finished("update.run", false, "");
        compare([t.page.view.kind, t.page.view.message], ["failed", "the checker could not run"]);
        compare(t.updates.count, 2, "what was found stays");
        const s = status(t.page);
        compare(s.text, "Grassfield could not check for updates");
        compare(s.detail, "The package servers did not answer.");
        verify(s.alert);
        verify(s.hasDetails);
        const disclose = shown(s, i => i.objectName === "updateDisclose");
        compare(disclose.text, "Show Details");
        disclose.clicked();
        compare(shown(s, i => i.objectName === "updateDetails").text, "the checker could not run");
        compare(disclose.text, "Hide Details");
    }

    // The snapshot is promised only where one is taken: with a Snapper configuration (the helper takes none without one).
    function test_theSnapshotIsPromisedOnlyWithSnapper_data() {
        return [{tag: "no file", text: undefined, promised: false}, {tag: "no configuration", text: "# List of snapper configurations.\nSNAPPER_CONFIGS=\"\"\n", promised: false},
            {tag: "one", text: "SNAPPER_CONFIGS=\"root\"\n", promised: true}, {tag: "two, spaced", text: "SNAPPER_CONFIGS=\" root home\"\n", promised: true}];
    }
    function test_theSnapshotIsPromisedOnlyWithSnapper(d) {
        const t = make(available(), {files: {"/etc/conf.d/snapper": d.text}});
        compare(status(t.page).detail, "Update Now installs everything listed below. It asks for an administrator’s password" + (d.promised ? " and saves a snapshot first." : "."));
    }

    // U21: the releases, the notes, Omarchy's, the other updates and Update Now with its exact command (U24).
    function test_availableUpdates() {
        const t = make(available());
        compare(status(t.page).text, "Updates are available");
        compare(status(t.page).detail, "Update Now installs everything listed below. It asks for an administrator’s password and saves a snapshot first.");
        verify(shown(t.page, i => i.caption === "What will change"));
        const gf = row(t.page, "Grassfield 1.0.1");
        verify(gf);
        compare(gf.subtitle, "Installed: 1.0.0");
        // The mark in the brand green, monochrome on no tile, as the About heading's (ADR-0040 ID-11; UI audit 2026-12-09, 5.10).
        compare(gf.symbol, "grassfield-logo");
        verify(Qt.colorEqual(gf.symbolColor, Appearance.dark ? Tokens.colorDark.accent : Tokens.colorLight.accent));
        const info = [];
        t.page.infoRequested.connect(topic => info.push(topic));
        shown(gf, i => i.text === "Release Notes…" && i.push === true).clicked();
        verify(row(t.page, "Omarchy 4.0.6"));
        compare(row(t.page, "Omarchy 4.0.6").subtitle, "Omarchy’s release notes are on its project page.");
        const others = row(t.page, "2 other updates");
        verify(others);
        shown(others, i => i.text === "Show All…" && i.push === true).clicked();
        compare(info, ["notes", "others"]);
        const update = button(t.page, "Update Now");
        verify(update.primary, "the one primary action");
        verify(update.enabled);
        update.clicked();
        compare(t.backend.launches, [["/usr/lib/grassfield/grassfield-update-run"]], "the runner, never a terminal");
        verify(t.updates.running);
    }

    // U21, U47: updates that are neither Grassfield's nor Omarchy's count for no badge (owner decision O3), and are said, listed and
    // installed all the same: a fix of openssl does not wait for the next release of Omarchy (A2a-53).
    function test_theSystemsOwnUpdatesAlone() {
        const a = answer("up-to-date", {grassfield: {installed: "1.0.1-1", available: null}, omarchy: {installed: "4.0.6-1", available: null}, others: 1,
            otherPackages: [{name: "openssl", installed: "4.1.0-1", available: "4.1.1-1"}], downloadSize: 5000000});
        const t = make(a);
        compare(t.updates.count, 0, "no badge");
        compare(status(t.page).text, "System updates are available");
        compare(status(t.page).glyph, "arrow-down-circle");
        const r = row(t.page, "1 other update");
        verify(r);
        compare(r.valueText, "5.0 MB");
        verify(shown(r, i => i.text === "Show All…"));
        const update = button(t.page, "Update Now");
        verify(update && update.primary && update.enabled);
        update.clicked();
        compare(t.backend.launches, [["/usr/lib/grassfield/grassfield-update-run"]]);
    }

    // U47: Grassfield's server down holds back nothing else: the pane lists the system's updates, read without its repository, and
    // installs them without it; turning Grassfield updates off stands beside (A11-54).
    function test_updateWithoutGrassfield() {
        const blocked = answer("blocking", {episode: "2026-10-28T09:00:00Z", systemListed: true, grassfield: {installed: "1.0.0-1", available: null},
            omarchy: {installed: "4.0.6-1", available: null}, others: 2, otherPackages: [{name: "linux", installed: "1-1", available: "2-1"}, {name: "openssl", installed: "1-1", available: "2-1"}]});
        const t = make(SoftwareUpdateLogic.combine(available(), blocked), {channel: "stable"});
        compare(status(t.page).text, "Grassfield’s package repository cannot be used");
        verify(status(t.page).detail.indexOf("can be installed here without it") > 0, status(t.page).detail);
        verify(!row(t.page, "Grassfield 1.0.1"), "what only that repository has is not offered");
        verify(row(t.page, "2 other updates"));
        compare(status(t.page).secondaryText, "Turn Off Grassfield Updates…");
        const without = button(t.page, "Update Without Grassfield");
        verify(without && without.enabled);
        without.clicked();
        compare(t.backend.launches, [["/usr/lib/grassfield/grassfield-update-run", "--without-grassfield"]]);
        // The same answer with nothing to install: only Turn Off… is left.
        const none = make(SoftwareUpdateLogic.combine(available(), Object.assign({}, blocked, {others: 0, otherPackages: []})), {channel: "stable"});
        verify(!button(none.page, "Update Without Grassfield"));
        compare(status(none.page).actionText, "Turn Off Grassfield Updates…");
        // A run that found only that server gone offers the same, beside Update Now.
        const files = {};
        files[testCase.runFile] = runState("done", "failed", {reason: "grassfield"});
        const f = make(available(), {files: files});
        compare(status(f.page).secondaryText, "Update Without Grassfield");
        status(f.page).secondaryTriggered();
        compare(f.backend.launches, [["/usr/lib/grassfield/grassfield-update-run", "--without-grassfield"]]);
    }

    // A2a-49: after a check that failed, Update Now could only ask for a password and fail: Check Now comes first, once.
    function test_checkNowComesFirstAfterAFailedCheck() {
        for (const error of ["offline", "unavailable"]) {
            const t = make(SoftwareUpdateLogic.combine(available(), answer("failed", {error: error, message: "x"})), {channel: "stable"});
            verify(row(t.page, "Grassfield 1.0.1"), "what was found stays listed");
            verify(!button(t.page, "Update Now"), error);
            compare(status(t.page).actionText, "Check Now");
            const all = [];
            find(t.page, i => { if (i.visible && i.text === "Check Now" && i.push === true && all.indexOf(i) < 0) all.push(i); return false; });
            compare(all.length, 1, "one Check Now, not two");
            all[0].clicked();
            compare(t.backend.asks, ["update.ask"]);
        }
    }

    // A1-18: what a run said stops holding once it was dealt with another way: a later check that finds nothing left, the stale
    // lock gone, Omarchy's migrations or the apps from the AUR done in its terminal.
    function test_anEndThatWasDealtWithIsForgotten() {
        const clean = {grassfield: {installed: "1.0.1-1", available: null}, omarchy: {installed: "4.0.6-1", available: null}, others: 0};
        for (const end of ["failed", "failed-partial", "terminal", "busy", "noauth", "incompatible"]) {
            const files = {};
            files[testCase.runFile] = runState("done", end, {finishedAt: Date.now() - 60000});
            const t = make(answer("available", {grassfield: {installed: "1.0.0-1", available: "1.0.1-1"}, omarchy: {installed: "4.0.6-1", available: null}, others: 0}, Date.now() - 120000), {files: files});
            verify(status(t.page).text !== "This computer is up to date", end + " is said");
            t.backend.write(testCase.stateFile, JSON.stringify(answer("up-to-date", clean)));
            compare(status(t.page).text, "This computer is up to date", end + " is forgotten");
            verify(!note(t.page), end);
        }
        // A check from before the run's end settles nothing.
        const old = {};
        old[testCase.runFile] = runState("done", "failed", {finishedAt: Date.now()});
        compare(status(make(answer("up-to-date", clean, Date.now() - 60000), {files: old}).page).text, "The update could not be installed. Nothing was changed.");
        // The lock is gone: the earlier update was finished in the terminal.
        const lock = {};
        lock[testCase.runFile] = runState("done", "stalelock");
        verify(!note(make(available(), {files: lock}).page));
        // The migrations: asked of Omarchy when the pane opens; the AUR's note takes their place.
        const files = {};
        files[testCase.runFile] = runState("done", "done", {deferred: ["migrations", "aur"]});
        const m = make(answer("up-to-date", clean), {files: files});
        const asked = m.backend.queries.filter(q => q.tag === "update.pending");
        compare(asked[0].argv, ["/usr/lib/grassfield/grassfield-migrate-notify", "--pending"]);
        m.backend.finished("update.pending", true, "2\n");
        compare(note(m.page).text, "Some of Omarchy’s last steps need its terminal.");
        m.backend.finished("update.pending", false, "");
        compare(note(m.page).text, "Some of Omarchy’s last steps need its terminal.", "no answer is not none");
        m.backend.finished("update.pending", true, "0\n");
        compare(note(m.page).text, "Apps from the AUR are updated in Omarchy’s terminal.");
        // Updated there: said no more, in this window or the next one.
        noteButton(m.page, "Update in Terminal…").clicked();
        m.backend.write(testCase.stateFile, JSON.stringify(answer("up-to-date", clean, Date.now() + 5000)));
        verify(!note(m.page));
        compare(m.backend.writes[m.backend.writes.length - 1], {path: "/run/user/1000/grassfield/software-update-settled", text: testCase.runOp});
        files["/run/user/1000/grassfield/software-update-settled"] = testCase.runOp;
        const again = make(answer("up-to-date", clean), {files: files});
        verify(!note(again.page));
    }

    // Q-40 (U21): the list says the size of what will change when the checker could plan it, nothing otherwise.
    function test_sizesOfWhatWillChange() {
        const a = available();
        a.downloadSize = 157500000;
        a.grassfield.size = 12000000;
        a.omarchy.size = 2500000;
        const t = make(a);
        compare(row(t.page, "Grassfield 1.0.1").valueText, "12 MB");
        compare(row(t.page, "Omarchy 4.0.6").valueText, "2.5 MB");
        compare(row(t.page, "2 other updates").valueText, "143 MB", "the rest of the download");
        verify(shown(t.page, i => i.caption === "What will change" && i.footnote === "Up to 158 MB to download."));
        const unknown = make(available());
        compare(row(unknown.page, "Grassfield 1.0.1").valueText, "");
        compare(row(unknown.page, "2 other updates").valueText, "");
        verify(shown(unknown.page, i => i.caption === "What will change" && i.footnote === ""));
        const partial = available();
        partial.downloadSize = 157500000;
        compare(row(make(partial).page, "2 other updates").valueText, "", "the rest is not said when a release's size is unknown");
    }

    // ADR-0050 (U35-U37): a release still being released gradually, a security release, a withdrawn one.
    function test_stagedRollout() {
        const upToDate = {grassfield: {installed: "1.0.0-1", available: null}, omarchy: {installed: "4.0.6-1", available: null}};
        let t = make(answer("up-to-date", Object.assign({rollout: {descriptor: "ok", cohort: 12, staged: {version: "1.0.1-1", security: false, offerAt: null}, withdrawn: null, security: false}}, upToDate)));
        compare(status(t.page).text, "This computer is up to date", "the headline is what the database offers");
        const staged = row(t.page, "Grassfield 1.0.1 is being released gradually.");
        verify(staged);
        compare(staged.subtitle, "It will be offered to this computer soon.");
        compare(staged.symbol, "grassfield-logo");
        verify(!shown(staged, i => i.push === true), "no button: it is installed once offered");
        verify(!button(t.page, "Update Now"), "nothing to install yet");

        t = make(answer("up-to-date", Object.assign({rollout: {descriptor: "ok", cohort: 12, staged: {version: "1.0.1-1", security: true, offerAt: null}, withdrawn: null, security: false}}, upToDate)));
        verify(row(t.page, "Grassfield 1.0.1 is an important security update."));

        const sec = available();
        sec.rollout = {descriptor: "ok", cohort: 3, staged: null, withdrawn: null, security: true};
        t = make(sec);
        compare(row(t.page, "Grassfield 1.0.1").subtitle, "Important security update. Installed: 1.0.0");

        t = make(answer("up-to-date", Object.assign({rollout: {descriptor: "ok", cohort: 3, staged: null, withdrawn: "1.0.0-1", security: false}}, upToDate)));
        // The headline says it, never "up to date" under a withdrawn release (nested review finding 10).
        compare(status(t.page).text, "Grassfield 1.0.0 has been withdrawn");
        const gone = row(t.page, "A corrected version is on its way.");
        verify(gone);
        compare(gone.subtitle, "It will be offered to this computer as soon as it’s ready.");

        const fixed = available();
        fixed.rollout = {descriptor: "ok", cohort: 3, staged: null, withdrawn: "1.0.0-1", security: false};
        t = make(fixed);
        compare(status(t.page).text, "Updates are available", "a newer release is offered: its row is the answer");
        verify(!row(t.page, "A corrected version is on its way."));

        t = make(answer("up-to-date", Object.assign({rollout: {descriptor: "stale", cohort: 3, staged: {version: "1.0.1-1", security: false, offerAt: null}, withdrawn: null, security: false}}, upToDate)));
        verify(!row(t.page, "Grassfield 1.0.1 is being released gradually."), "a stale descriptor explains nothing");
    }

    // A stored update-running whose waiter ended with the session (a reboot or a log out during the update, a crash) is never
    // kept: the pane checks when it opens, and Check Now stays available (integrator review of a9a5974, MAJOR 3).
    function test_aStaleUpdateRunningIsCheckedAgain() {
        const t = make(SoftwareUpdateLogic.combine(available(Date.now() - 7 * 3600 * 1000), answer("update-running", {}, Date.now() - 6 * 3600 * 1000)));
        compare(t.backend.asks, ["update.ask"], "checked when the pane opens");
        t.backend.finished("update.ask", true, "ok");
        t.backend.write(testCase.stateFile, JSON.stringify(available(Date.now())));
        verify(!t.updates.checking);
        verify(button(t.page, "Check Now").enabled);
        // Even while the stored state still says update-running, Check Now is there.
        const held = make(SoftwareUpdateLogic.combine(available(Date.now() - 3600 * 1000), answer("update-running", {}, Date.now() - 10 * 1000)));
        compare(held.backend.asks, [], "a fresh update-running is not checked again at once");
        compare(status(held.page).text, "An update is running in Omarchy’s terminal");
        verify(!button(held.page, "Update Now").enabled, "Update Now waits while the stored state says the update runs");
        verify(button(held.page, "Check Now").enabled, "Check Now is never held back by the stored state alone");
        button(held.page, "Check Now").clicked();
        compare(held.backend.asks, ["update.ask"]);
    }

    // U41: an update-running answer whose lock no live process holds any more (its holder ended) is not waited on: no spinner,
    // Update Now back, and one check for that answer.
    function test_anUpdateRunningWithoutItsLockIsNotWaitedOn() {
        const stale = SoftwareUpdateLogic.combine(available(Date.now() - 3600 * 1000), answer("update-running", {}, Date.now() - 10 * 1000));
        const t = make(stale, {lockHeld: false});
        verify(t.updates.staleRunning);
        compare(t.backend.asks, ["update.ask"], "checked again at once");
        t.updates.settle();
        compare(status(t.page).text, "The update has ended", "true wherever it ran");
        compare(status(t.page).detail, "Check for updates to see what is left to install.");
        verify(!status(t.page).busy, "no spinner");
        verify(button(t.page, "Update Now").enabled, "Update Now does not wait on a lock nobody holds");
        t.updates.verifyLock();
        compare(t.backend.asks, ["update.ask"], "once per answer");
        verify(t.updates.lockPoll.running, "the lock is read again while the answer says update-running");
        // Held again (another update took it): waited on, as before.
        t.backend.lockHeld = true;
        t.updates.verifyLock();
        verify(!t.updates.staleRunning);
        compare(status(t.page).text, "An update is running in Omarchy’s terminal");
        verify(!button(t.page, "Update Now").enabled);
        // A held lock is never checked again by itself.
        compare(make(stale).backend.asks, []);
    }

    // Grassfield updates off still offers the system's updates (the integrator's decision of 2026-10-28): Omarchy's release,
    // the other updates and Update Now, with Set Up… beside it.
    function test_turnedOffStillOffersTheSystemsUpdates() {
        const t = make(answer("not-set-up", {channel: null, grassfield: {installed: "1.0.0-1", available: null, notes: [], notesError: null},
            omarchy: {installed: "4.0.4-1", available: "4.0.6-1"}, others: 2, otherPackages: [{name: "glibc", installed: "2.42-1", available: "2.42-2"},
                {name: "linux", installed: "6.18.1-1", available: "6.18.2-1"}]}), {channel: "off"});
        compare(status(t.page).text, "Grassfield updates are not set up");
        compare(status(t.page).actionText, "Update Now");
        compare(status(t.page).secondaryText, "Set Up…");
        verify(button(t.page, "Set Up…"));
        verify(row(t.page, "Omarchy 4.0.6"));
        verify(row(t.page, "2 other updates"));
        verify(!row(t.page, "Grassfield 1.0.1"));
        verify(button(t.page, "Update Now").enabled);
        button(t.page, "Update Now").clicked();
        compare(t.backend.launches, [["/usr/lib/grassfield/grassfield-update-run"]]);
        compare(t.updates.count, 1, "Omarchy's release on the badge");
        // A failed check while off: what was found stays, Set Up… too.
        const f = make(SoftwareUpdateLogic.combine(answer("not-set-up", {omarchy: {installed: "4.0.4-1", available: "4.0.6-1"}, others: 0, otherPackages: []}),
            answer("failed", {error: "offline"})), {channel: "off"});
        verify(button(f.page, "Set Up…"));
        verify(row(f.page, "Omarchy 4.0.6"));
        compare(status(f.page).detail, "This computer is offline.");
        verify(!shown(row(t.page, "Beta versions of Grassfield"), i => i.toggled !== undefined && i.large !== undefined).enabled, "the beta switch waits for Set Up");
    }

    // A12-07: a wrong date is named, with the way to set it; the servers are not blamed.
    function test_aWrongDateIsNamed() {
        const t = make(answer("failed", {error: "clock", message: "error: failed to synchronize all databases"}), {channel: "stable"});
        compare(status(t.page).detail, "The date of this computer is wrong. No secure connection works without the right date.");
        compare(status(t.page).actionText, "Set the Date…");
        let pane = "";
        t.page.paneRequested.connect(id => pane = id);
        button(t.page, "Set the Date…").clicked();
        compare(pane, "datetime");
    }

    // Degraded: neither Grassfield's update helper nor Omarchy's launcher: no Update Now, a sentence says why, nothing runs.
    function test_withoutAnyWayToUpdate() {
        const t = make(available(), {runner: false, omarchy: false});
        verify(!button(t.page, "Update Now"));
        compare(status(t.page).detail, "Update Now needs Grassfield’s update helper, which this system does not have.");
        verify(!note(t.page), "no terminal to offer");
        t.updates.updateNow();
        compare(t.backend.launches, []);
    }

    // U13: Set Up… runs `grassfield-channel-set stable` on a plain version (beta on a prerelease or an unreadable one: test_setUpOnAPrereleaseBuildChoosesBeta), through the polkit dialog.
    // A refusal is one written sentence with the Backend's reason; the tool's own words only behind Show Details.
    function test_setUpWaitsForPermissionAndSaysWhyNot() {
        const t = make(answer("not-set-up"), {channel: "off", files: {"/usr/share/grassfield/VERSION": "1.0.0\n"}});
        compare(status(t.page).text, "Grassfield updates are not set up");
        const setUp = button(t.page, "Set Up…");
        verify(setUp);
        verify(setUp.primary, "nothing to install: Set Up… is the primary action");
        setUp.clicked();
        compare(t.backend.actions, [{argv: ["/usr/lib/grassfield/grassfield-channel-set", "stable"], tag: "update.channel.act"}]);
        verify(t.updates.waitingForPermission);
        compare(status(t.page).detail, "Waiting for permission…");
        verify(!button(t.page, "Set Up…").enabled, "no second dialog");
        t.backend.endAction("update.channel.act", false, testCase.refused, "grassfield-channel-set: not allowed: the authentication was cancelled or refused, or no authentication agent answered");
        verify(!t.updates.waitingForPermission);
        const n = failureNote(t.page, "Grassfield updates were not set up: not allowed: the system refused the request");
        verify(n, "the written sentence");
        verify(!shown(t.page, i => typeof i.text === "string" && i.text.indexOf("authentication agent") >= 0 && i.visible && i.objectName !== "stateDetails"),
            "the tool's words are not on the pane");
        compare(n.details, "grassfield-channel-set: not allowed: the authentication was cancelled or refused, or no authentication agent answered", "but behind Show Details");
        compare(t.backend.queries.filter(q => q.tag === "update.channel").length, 2, "the channel read again");
        compare(t.backend.asks.length, 0, "nothing changed: no check (the pane opened on a fresh answer)");
        // Accepted: the channel is read again and the pane checks (U12).
        button(t.page, "Set Up…").clicked();
        t.backend.endAction("update.channel.act", true, "");
        compare(t.backend.asks, ["update.ask"]);
        verify(!failureNote(t.page, "Grassfield updates were not set up: not allowed: the system refused the request"), "the line goes with the next attempt");
    }

    // A prerelease build sets up on beta (owner decision of 2026-11-04): -rcN and -betaN, never a plain version.
    function test_setUpOnAPrereleaseBuildChoosesBeta() {
        const t = make(answer("not-set-up"), {channel: "off", files: {"/usr/share/grassfield/VERSION": "1.0.0-rc2\n"}});
        compare(t.updates.defaultChannel, "beta");
        button(t.page, "Set Up…").clicked();
        compare(t.backend.actions, [{argv: ["/usr/lib/grassfield/grassfield-channel-set", "beta"], tag: "update.channel.act"}]);
        const plain = make(answer("not-set-up"), {channel: "off", files: {"/usr/share/grassfield/VERSION": "1.0.0\n"}});
        compare(plain.updates.defaultChannel, "stable");
        button(plain.page, "Set Up…").clicked();
        compare(plain.backend.actions[0].argv[1], "stable");
    }

    // The channel rule (ADR-0033 O15b): while the installed version is a prerelease, or cannot be read, turning beta off would
    // follow the empty stable channel: the switch is disabled and its line says why. A plain version enables it.
    function test_betaStaysOnWithABetaVersionInstalled() {
        const texts = ["1.0.0-rc2\n", "1.1.0-beta1", "", "unknown", "1.0"];
        for (const v of texts) {
            const files = v === "" ? {} : {"/usr/share/grassfield/VERSION": v};
            const t = make(available(), {channel: "beta", files: files});
            const r = row(t.page, "Beta versions of Grassfield");
            verify(shown(r, i => i.toggled !== undefined && i.large !== undefined).checked, "on for VERSION '" + v + "'");
            verify(!shown(r, i => i.toggled !== undefined && i.large !== undefined).enabled, "locked for VERSION '" + v + "'");
            compare(r.subtitle, "Beta updates stay on while a beta version of Grassfield is installed. You can turn them off once the release is installed.");
            verify(button(t.page, "Turn Off Grassfield Updates…").enabled, "Turn Off stays available");
        }
        const plain = make(available(), {channel: "beta", files: {"/usr/share/grassfield/VERSION": "1.0.0\n"}});
        verify(shown(row(plain.page, "Beta versions of Grassfield"), i => i.toggled !== undefined && i.large !== undefined).enabled, "the switch can be turned off on a plain version");
    }

    // Refusals: a build without its key or host hides Set Up… and says so.
    // Without a host or key the pane never contradicts itself: the system's updates are offered under the up-to-date or available
    // headline, with one line on Grassfield's own (integrator re-review of 5ae52b1, minor 1).
    function test_aBuildWithoutRepositoryHidesSetUp() {
        const t = make(answer("not-set-up"), {repository: testCase.repositoryPlaceholder});
        compare(status(t.page).text, "This computer is up to date");
        compare(status(t.page).detail, "Grassfield’s own updates are not available in this build: it has no package repository or signing key yet.");
        verify(!button(t.page, "Set Up…"));
        verify(!row(t.page, "Beta versions of Grassfield"), "no beta switch in a build that cannot set updates up");
        const listing = make(answer("not-set-up", {omarchy: {installed: "4.0.4-1", available: "4.0.6-1"}, others: 0, otherPackages: []}),
            {repository: testCase.repositoryPlaceholder});
        compare(status(listing.page).text, "Updates are available");
        verify(row(listing.page, "Omarchy 4.0.6"));
        verify(button(listing.page, "Update Now").enabled);
        verify(!button(listing.page, "Set Up…"));
        const none = make(answer("not-set-up"), {files: {"/usr/share/grassfield/pacman/repository.conf": undefined}, repository: ""});
        verify(!button(none.page, "Set Up…"), "no repository.conf at all");
    }

    // U13: repair, and a custom channel, offer Repair…; U22: blocking offers Turn Off Grassfield Updates… as the one action.
    function test_repairAndTurnOff() {
        const r = make(answer("repair"));
        compare(status(r.page).glyph, "wrench");
        button(r.page, "Repair…").clicked();
        compare(r.backend.actions.map(a => a.argv), [["/usr/lib/grassfield/grassfield-channel-set", "repair"]]);
        const custom = make(answer("up-to-date", {channel: "custom", grassfield: {installed: "1.0.1-1", available: null}, omarchy: {installed: "4.0.6-1", available: null}}));
        verify(button(custom.page, "Repair…"), "a custom channel is repaired too");
        const b = make(SoftwareUpdateLogic.combine(available(), answer("blocking", {episode: "2026-10-28T09:00:00Z"})), {channel: "stable"});
        compare(status(b.page).text, "Grassfield’s package repository cannot be used");
        verify(status(b.page).detail.indexOf("every system update stops") > 0);
        verify(!button(b.page, "Update Now"), "every Omarchy update fails while blocking: no Update Now");
        verify(!button(b.page, "Update Without Grassfield"), "the system could not be read without the repository: nothing to offer");
        b.updates.updateNow("");
        compare(b.backend.launches, []);
        const off = button(b.page, "Turn Off Grassfield Updates…");
        verify(off.destructive);
        verify(!off.primary, "a destructive action is never drawn as the default");
        compare(status(b.page).actionText, "Turn Off Grassfield Updates…");
        off.clicked();
        compare(b.backend.actions.map(a => a.argv), [["/usr/lib/grassfield/grassfield-channel-set", "off"]]);
        b.backend.endAction("update.channel.act", false, testCase.incomplete, "grassfield-channel-set: an Omarchy update is running: try again when it has finished");
        const n = failureNote(b.page, "Grassfield updates were not turned off: the system did not complete it");
        verify(n);
        compare(n.details, "grassfield-channel-set: an Omarchy update is running: try again when it has finished");
        // Set up and working: Turn Off is a row of the options, with its line.
        const set = make(available(), {channel: "stable"});
        const turnOff = row(set.page, "Grassfield’s own updates");
        verify(turnOff);
        compare(turnOff.subtitle, "Turning them off removes Grassfield’s package repository from the system; nothing installed is removed.");
        shown(turnOff, i => i.text === "Turn Off Grassfield Updates…").clicked();
        compare(set.backend.actions.map(a => a.argv), [["/usr/lib/grassfield/grassfield-channel-set", "off"]]);
    }

    // U12: the beta switch shows the channel grassfield-channel-set prints and runs the switch through the polkit dialog.
    function test_betaUpdates() {
        // A plain version is installed: turning beta off is allowed (a prerelease locks it, test_betaStaysOnWithABetaVersionInstalled).
        const t = make(available(), {channel: "beta", files: {"/usr/share/grassfield/VERSION": "1.0.0\n"}});
        compare(t.backend.queries[0], {argv: ["/usr/lib/grassfield/grassfield-channel-set"], tag: "update.channel"});
        const r = row(t.page, "Beta versions of Grassfield");
        const toggle = shown(r, i => i.toggled !== undefined && i.large !== undefined);
        verify(toggle.checked);
        verify(toggle.enabled);
        compare(toggle.accessibleName, "Beta versions of Grassfield");
        toggle.toggled(false);
        compare(t.backend.actions, [{argv: ["/usr/lib/grassfield/grassfield-channel-set", "stable"], tag: "update.channel.act"}]);
        verify(toggle.checked, "the old value until the file changes");
        compare(r.subtitle, "Waiting for permission…");
        compare(status(t.page).detail, "Update Now installs everything listed below. It asks for an administrator’s password and saves a snapshot first.",
            "the beta switch's wait is said on its row, not on the status");
        verify(!toggle.enabled);
        // The person closed the password request: they know; nothing failed (A2a-47).
        t.backend.endAction("update.channel.act", false, "\u0001cancelled", "grassfield-channel-set: cancelled: the password request was dismissed");
        verify(!shown(t.page, i => i.leading === true && i.alert === true), "no failure after Cancel");
        toggle.toggled(false);
        t.backend.endAction("update.channel.act", false, testCase.refused, "grassfield-channel-set: not allowed");
        verify(failureNote(t.page, "Beta updates were not changed: not allowed: the system refused the request"));
        // The file changed: the channel is read again.
        const reads = t.backend.queries.length;
        t.backend.fileChanged("/etc/pacman.d/grassfield.conf");
        compare(t.backend.queries.length, reads + 1);
        t.backend.finished("update.channel", true, "stable\n");
        verify(!toggle.checked);
        toggle.toggled(true);
        compare(t.backend.actions[t.backend.actions.length - 1].argv, ["/usr/lib/grassfield/grassfield-channel-set", "beta"]);
        // Not set up: the switch waits for Set Up.
        const off = make(answer("not-set-up"), {channel: "off"});
        const offRow = row(off.page, "Beta versions of Grassfield");
        verify(!shown(offRow, i => i.toggled !== undefined && i.large !== undefined).enabled);
        compare(offRow.subtitle, "Set up Grassfield updates first.");
    }

    // U7, U21: checking automatically is a plain switch row.
    function test_automaticUpdates() {
        const t = make(available());
        const toggle = shown(row(t.page, "Check for updates automatically"), i => i.toggled !== undefined && i.large !== undefined);
        verify(toggle.checked);
        toggle.toggled(false);
        compare(t.store.writes, [{"updates.automaticCheck": false}]);
        verify(!toggle.checked);
    }

    // U6: Release Notes… shows the notes; the other updates are listed; notes that are missing say so (Main.qml's sheet).
    function test_notesAndOtherUpdates() {
        const t = make(available(), {noPage: true});
        const notes = createTemporaryObject(sheetComp, testCase, {updates: t.updates, topic: "notes"});
        notes.open();
        compare(notes.title, "Grassfield 1.0.1");
        const text = shown(notes, i => i.objectName === "releaseText");
        compare(text.text, "Faster Dock.", "plain text, English in an English session");
        verify(text.readOnly && text.selectByMouse);
        compare(text.Accessible.name, "Faster Dock.", "a screen reader hears the notes, not only the frame");
        const heading = shown(notes, i => i.text !== undefined && String(i.text).indexOf("Grassfield 1.0.1 (") === 0);
        verify(heading && heading.text.indexOf("2026-10-30") < 0 && heading.text.indexOf("2026") > 0, "a date as people write it: " + (heading ? heading.text : ""));
        compare(heading.Accessible.name, heading.text);
        compare(notes.dayText("not a date"), "not a date");
        const others = createTemporaryObject(sheetComp, testCase, {updates: t.updates, topic: "others"});
        others.open();
        compare(others.title, "Other Updates");
        tryVerify(() => shown(others, i => i.title === "linux" && i.valueText === "6.18.1-1 → 6.18.2-1"));
        const bare = make(answer("available", {grassfield: {installed: "1.0.0-1", available: "1.0.1-1", notes: [], notesError: "unavailable"}, omarchy: {installed: "4.0.4-1", available: null}, others: 0, otherPackages: []}), {noPage: true});
        const none = createTemporaryObject(sheetComp, testCase, {updates: bare.updates, topic: "notes"});
        compare(none.message, "Release notes are not available.");
    }

    // U14: after an update, Log Out… (GF-083's pending logout) or Restart… (Omarchy's marker, or the kernel's modules gone).
    // ADR-0041 step 2b (U31): a toolkit package replaced under the session, without a Grassfield update of its own: the row
    // says "Log out to finish updating" (no "Grassfield", no package name), with the generic subtitle; with Grassfield's
    // own log out too, its name comes back.
    function test_aToolkitLogOutAlone() {
        const t = make(Object.assign(answer("up-to-date"), {toolkitLogout: true}));
        verify(t.updates.toolkitLogout && !t.updates.grassfieldLogout && t.updates.logoutNeeded, "the toolkit's log out alone is a log out");
        verify(row(t.page, "Log out to finish updating"), "the generic title");
        verify(!row(t.page, "Log out to finish updating Grassfield"), "not Grassfield's");
        const asked = [];
        t.page.endSessionRequested.connect(a => asked.push(a));
        button(t.page, "Log Out…").clicked();
        compare(asked, ["logout"]);
        const both = make(Object.assign(answer("up-to-date"), {toolkitLogout: true, logoutPending: true}));
        verify(both.updates.grassfieldLogout && row(both.page, "Log out to finish updating Grassfield"), "with Grassfield's own update, its name");
        const none = make(answer("up-to-date"));
        verify(!none.updates.toolkitLogout && !none.updates.logoutNeeded && !row(none.page, "Log out to finish updating"));
    }

    function test_logOutOrRestartAfterAnUpdate() {
        const t = make(Object.assign(answer("up-to-date"), {logoutPending: true}));
        verify(row(t.page, "Log out to finish updating Grassfield"));
        const asked = [];
        t.page.endSessionRequested.connect(a => asked.push(a));
        verify(button(t.page, "Log Out…").enabled, "no run going on: Log Out… can be used");
        button(t.page, "Log Out…").clicked();
        compare(asked, ["logout"]);
        t.updates.endSession("logout");
        compare(t.backend.launches, [["/usr/lib/grassfield/grassfield-session-end", "logout"]]);
        const r = make(answer("up-to-date"), {files: {"/home/u/.local/state/omarchy/reboot-required": ""}});
        verify(row(r.page, "Restart to finish updating"));
        verify(button(r.page, "Restart…").enabled, "no run going on: Restart… can be used");
        button(r.page, "Restart…").clicked();
        r.updates.endSession("restart");
        compare(r.backend.launches, [["/usr/lib/grassfield/grassfield-session-end", "restart"]]);
        const kernel = make(answer("up-to-date"), {files: {"/modules/6.18.1-arch1-1": undefined}});
        verify(kernel.updates.restartNeeded, "the running kernel's modules are gone");
        const unknown = make(answer("up-to-date"), {files: {"/proc/osrelease": undefined}});
        verify(!unknown.updates.restartNeeded, "an unreadable kernel release says nothing");
        const none = make(answer("up-to-date"));
        verify(!none.updates.restartNeeded && !none.updates.logoutPending);
        verify(!row(none.page, "Log out to finish updating Grassfield"));
    }

    // The runner's state file, and the process it names (field 22 of /proc/<pid>/stat is its start time).
    function runState(phase, result, extra) {
        return JSON.stringify(Object.assign({version: 1, op: testCase.runOp, pid: 4242, startTime: "777", phase: phase, result: result || "",
            restart: "", snapshot: "", deferred: [], startedAt: Date.now(), finishedAt: phase === "done" ? Date.now() : 0}, extra || {}));
    }
    readonly property string runnerStat: "4242 (grassfield-upda) S 1 4242 4242 0 -1 4194560 100 0 0 0 0 0 0 0 20 0 1 0 777 1000 100\n"
    readonly property string helperStat: "5151 (bash) S 1 5151 5151 0 -1 4194560 100 0 0 0 0 0 0 0 20 0 1 0 888 1000 100\n"
    function helperFile(ext) {
        return "/run/grassfield-update/" + testCase.runOp + "." + ext;
    }
    // A run going on: the runner alive, its helper started and alive, at `progress`.
    function runningFiles(progress) {
        const f = {};
        f[testCase.runFile] = runState("authorizing");
        f["/proc/4242/stat"] = testCase.runnerStat;
        f[helperFile("started")] = "5151 888\n";
        f["/proc/5151/stat"] = testCase.helperStat;
        f[helperFile("progress")] = progress + "\n";
        return f;
    }

    // U24-U25, U44: Update Now starts the runner, once, then shows the run's phase, the step in plain words, its count and
    // percentage on the shared ring and line, from the files it reads.
    function test_updateNowRunsWithoutATerminal() {
        const t = make(available());
        button(t.page, "Update Now").clicked();
        compare(t.backend.launches, [["/usr/lib/grassfield/grassfield-update-run"]]);
        verify(t.updates.running);
        verify(t.updates.poll.running, "the pane reads the run's files while it goes on");
        const s = status(t.page);
        compare(s.text, "Waiting for permission…");
        compare(s.detail, "Enter an administrator’s password to start the update.");
        verify(s.progress);
        verify(!button(t.page, "Update Now"), "no second Update Now while it runs");
        verify(!button(t.page, "Cancel"), "the dialog has its own Cancel");
        const line = shown(t.page, i => i.objectName === "updateLine");
        verify(line && line.indeterminate, "an indeterminate line until something is counted");
        compare(line.accessibleName, "Waiting for permission…");
        verify(shown(t.page, i => i.objectName === "updateRing").indeterminate, "the ring turns too");
        // The runner writes its state; the helper its progress.
        t.backend.write(testCase.runFile, runState("authorizing"));
        t.backend.write("/proc/4242/stat", testCase.runnerStat);
        t.updates.readRun();
        compare(s.text, "Waiting for permission…", "the password dialog is up");
        t.backend.write(helperFile("started"), "5151 888\n");
        t.backend.write("/proc/5151/stat", testCase.helperStat);
        t.backend.write(helperFile("progress"), "checking\n");
        t.updates.readRun();
        compare(s.text, "Preparing the update…");
        compare(s.step, "Checking what will change, and that it works with this version of Grassfield.");
        verify(button(t.page, "Cancel"), "Cancel while it prepares");
        t.backend.write(helperFile("progress"), "snapshot\n");
        t.updates.readRun();
        compare(s.text, "Saving a snapshot of this computer…");
        compare(s.step, "If something goes wrong, this computer can start from the snapshot.");
        verify(!button(t.page, "Cancel"), "no Cancel once the system changes");
        t.backend.write(helperFile("progress"), "keyring\n");
        t.updates.readRun();
        compare(s.text, "Updating the signing keys…");
        t.backend.write(helperFile("progress"), "downloading 3 10\n");
        t.updates.readRun();
        compare(s.text, "Downloading updates…");
        compare(s.detail, "Package 3 of 10, 17%");
        compare(t.updates.run.percent, 17);
        compare(s.percent, 17);
        verify(!line.indeterminate);
        compare(line.value, 17);
        compare(shown(t.page, i => i.objectName === "updateRing").value, 0.17);
        t.backend.write(helperFile("progress"), "installing 5 10\n");
        t.updates.readRun();
        compare(s.text, "Installing updates…");
        compare(s.detail, "Package 5 of 10, 70%");
        t.backend.write(helperFile("progress"), "finishing\n");
        t.updates.readRun();
        compare(s.text, "Finishing the update…");
        compare(s.step, "Running the last steps, such as preparing the start-up files.");
        t.backend.write(helperFile("progress"), "migrating\n");
        t.updates.readRun();
        compare(s.step, "Running Omarchy’s steps for this update.");
        t.backend.write(helperFile("exit"), "0\nsnapshot made\npackages 10\nrestart kernel\n");
        t.backend.write(testCase.runFile, runState("configuring", "", {userStep: "tools"}));
        t.updates.readRun();
        compare(s.text, "Finishing the update…");
        compare(s.step, "Updating your development tools.");
        compare(s.detail, "You can keep working; the update goes on if you close Settings.");
        // The end: the restart it asks for, once, and the pane's row.
        const finished = [];
        t.updates.runFinished.connect((result, restart) => finished.push(result + ":" + restart));
        t.backend.write(testCase.runFile, runState("done", "done", {restart: "restart", snapshot: "made"}));
        t.updates.readRun();
        compare(finished, ["done:restart"]);
        verify(!t.updates.running);
        verify(!t.updates.poll.running, "nothing read once it ended");
        verify(!s.progress);
        verify(t.updates.restartNeeded);
        verify(row(t.page, "Restart to finish updating"));
        t.updates.readRun();
        compare(finished.length, 1, "a run that ended is announced once");
        verify(button(t.page, "Check Now").enabled);
    }

    // Q-40 (U45): Cancel while the helper prepares writes the one request it looks for, in the runner's folder, named for the
    // run; the button waits; a run that went past the last point says it goes on; a cancelled run says nothing more.
    function test_cancelWhilePreparing() {
        const t = make(available(), {files: runningFiles("checking")});
        verify(t.updates.run.cancellable);
        const cancel = button(t.page, "Cancel");
        verify(cancel && cancel.enabled);
        verify(!cancel.primary, "Cancel is not the primary action");
        cancel.clicked();
        compare(t.backend.writes, [{path: "/run/user/1000/grassfield/software-update-cancel." + testCase.runOp, text: ""}]);
        compare(t.updates.cancelState, "asked");
        const waiting = button(t.page, "Cancelling…");
        verify(waiting && !waiting.enabled, "asked once");
        compare(status(t.page).step, "Stopping before anything changes…");
        t.updates.cancel();
        compare(t.backend.writes.length, 1, "one request");
        // The helper honoured it: the run ends cancelled, and the pane goes back to what it offers.
        t.backend.write(helperFile("exit"), "8\ncancelled\n");
        t.backend.write(testCase.runFile, runState("done", "cancelled"));
        t.updates.readRun();
        compare(t.updates.cancelState, "");
        compare(status(t.page).text, "Updates are available");
        verify(button(t.page, "Update Now").enabled);
        verify(!note(t.page));
        // Too late: the helper had passed its last point; the run goes on, and the pane says so.
        const late = make(available(), {files: runningFiles("checking")});
        button(late.page, "Cancel").clicked();
        late.backend.write(helperFile("progress"), "snapshot\n");
        late.updates.readRun();
        compare(late.updates.cancelState, "late");
        compare(status(late.page).step, "It was too late to cancel: the update had started changing this computer, so it goes on to the end.");
        verify(!button(late.page, "Cancel") && !button(late.page, "Cancelling…"));
        // Never in a dev session; never without a run that prepares.
        const dev = make(available(), {dev: true, files: runningFiles("checking")});
        verify(!dev.updates.cancel());
        compare(dev.backend.writes, []);
        verify(dev.system.suppressedNote);
        const installing = make(available(), {files: runningFiles("installing 1 4")});
        verify(!installing.updates.cancel());
        compare(installing.backend.writes, []);
    }

    // U25: the run outlives the window. Opened again mid-run, the pane shows it; a runner gone with its helper shows nothing.
    function test_aRunIsShownWhenThePaneOpensAgain() {
        const running = runningFiles("installing 2 4");
        const t = make(available(), {files: running});
        verify(t.updates.running);
        verify(t.updates.poll.running);
        compare(status(t.page).text, "Installing updates…");
        compare(status(t.page).detail, "Package 2 of 4, 70%");
        // The runner ended without its last state (a log out): the helper still runs, so the run is shown.
        const orphan = Object.assign({}, running, {"/proc/4242/stat": undefined});
        verify(make(available(), {files: orphan}).updates.running);
        // Neither runs (the runner was killed, a crash): it ended without its last state, which the pane says (U41); Update
        // Now is back.
        const gone = Object.assign({}, orphan, {"/proc/5151/stat": undefined});
        const g = make(available(), {files: gone});
        verify(!g.updates.running);
        compare(status(g.page).text, "The update ended without saying how it went.");
        compare(status(g.page).detail, "Check for updates to see what is left to install.");
        verify(button(g.page, "Update Now").enabled);
        // A pid reused by another process (another start time) is not the runner.
        const reused = Object.assign({}, gone, {"/proc/4242/stat": testCase.runnerStat.replace(" 777 ", " 999 ")});
        verify(!make(available(), {files: reused}).updates.running);
        // Restart… and Log Out… wait for the run's end (the system changes until then).
        const marked = Object.assign({}, running, {"/home/u/.local/state/omarchy/reboot-required": ""});
        const m = make(available(), {files: marked});
        verify(row(m.page, "Restart to finish updating"));
        verify(!button(m.page, "Restart…").enabled, "no restart while the run goes on");
        const after = Object.assign({}, gone, {"/home/u/.local/state/omarchy/reboot-required": ""});
        verify(button(make(available(), {files: after}).page, "Restart…").enabled, "Restart… is back once the run ended");
        // A new session (the log out took the runner's folder): the helper `last` names, while it runs.
        const session = {"/run/grassfield-update/last": testCase.runOp + "\n"};
        session[helperFile("started")] = "5151 888\n";
        session["/proc/5151/stat"] = testCase.helperStat;
        session[helperFile("progress")] = "installing 3 4\n";
        const s = make(available(), {files: session});
        verify(s.updates.running);
        compare(status(s.page).detail, "Package 3 of 4, 83%");
        session[helperFile("exit")] = "0\npackages 4\n";
        verify(!make(available(), {files: session}).updates.running, "an ended helper shows nothing");
        verify(!make(available(), {files: {"/run/grassfield-update/last": "../../etc\n"}}).updates.running, "only an operation id");
    }

    // ADR-0041 step 2a: the hold on system updates Grassfield hasn't tested. The state is read at start (hold-state, read-only);
    // "Allow…" runs `unhold`, "Hold Again" runs `hold`, each through its own polkit tag; once the toolkit moved past the
    // hold's bounds, holding again is greyed with the reason.
    function test_theHoldRow() {
        const t0 = make(available(), {hold: undefined});
        compare(t0.backend.queries.filter(q => q.tag === "update.hold").length, 1);
        compare(t0.backend.queries.filter(q => q.tag === "update.hold")[0].argv, ["/usr/lib/grassfield/grassfield-channel-set", "hold-state"]);
        verify(!row(t0.page, "System updates Grassfield hasn’t tested"), "nothing is shown until the state is read");
        for (const none of ["none", "garbage"])
            verify(!row(make(available(), {hold: none}).page, "System updates Grassfield hasn’t tested"), none + " shows no row");
        // A question that got no answer in time (a busy computer) takes nothing away, and is asked once more (A2a-50).
        const slow = make(available(), {hold: "held"});
        slow.backend.finished("update.hold", false, "");
        verify(row(slow.page, "System updates Grassfield hasn’t tested"), "the row stays");
        verify(slow.updates.holdAgain.running);
        slow.updates.holdAgain.triggered();
        slow.backend.finished("update.hold", false, "");
        slow.updates.holdAgain.stop();
        verify(row(slow.page, "System updates Grassfield hasn’t tested"));
        // Held: Allow…
        const t = make(available(), {hold: "held"});
        verify(row(t.page, "System updates Grassfield hasn’t tested"));
        verify(!button(t.page, "Hold Again"));
        const allow = button(t.page, "Allow…");
        verify(allow && allow.enabled);
        allow.clicked();
        compare(t.backend.actions, [{argv: ["/usr/lib/grassfield/grassfield-channel-set", "unhold"], tag: "update.hold.act"}]);
        verify(t.updates.waitingForPermission);
        compare(row(t.page, "System updates Grassfield hasn’t tested").subtitle, "Waiting for permission…");
        verify(status(t.page).detail !== "Waiting for permission…", "the hold's wait is said on its row");
        verify(!button(t.page, "Allow…").enabled, "one change at a time");
        // A refusal: one written line, the state read again.
        t.backend.endAction("update.hold.act", false, testCase.refused, "grassfield-channel-set: not allowed");
        verify(failureNote(t.page, "System updates were not allowed: not allowed: the system refused the request"));
        compare(t.backend.queries.filter(q => q.tag === "update.hold").length, 2, "the state read again");
        t.backend.finished("update.hold", true, "allowed\n");
        // Allowed: Hold Again, which runs `hold`.
        verify(!button(t.page, "Allow…"));
        const again = button(t.page, "Hold Again");
        verify(again && again.enabled);
        again.clicked();
        compare(t.backend.actions[t.backend.actions.length - 1], {argv: ["/usr/lib/grassfield/grassfield-channel-set", "hold"], tag: "update.hold.act"});
        t.backend.endAction("update.hold.act", false, "-", "");
        verify(failureNote(t.page, "System updates were not held back."), "no reason given: the sentence alone");
        // Moved past the bounds: greyed, with the reason.
        const m = make(available(), {hold: "allowed-moved"});
        verify(!button(m.page, "Hold Again").enabled);
        compare(row(m.page, "System updates Grassfield hasn’t tested").subtitle,
            "Your system already moved past the versions this Grassfield was built for. Holding comes back with the next Grassfield update.");
    }

    // A refused system update while Grassfield lags says the session's sentence, with Allow… one click away (held only).
    function test_aHeldUpdateOffersAllow() {
        const files = {};
        files[testCase.runFile] = runState("done", "incompatible");
        // Within the 7 days of the first refusal (R7-INS-03): a compatible update is expected soon; Allow… is the hold row's alone.
        const day = 24 * 60 * 60 * 1000;
        for (const age of [0, 3 * day, 7 * day - 60000]) {
            const soon = make(Object.assign(available(), {holdRefusedAt: Date.now() - age}), {hold: "held", files: files});
            compare(status(soon.page).text, "This update needs a newer version of Grassfield, which isn’t available yet.");
            compare(status(soon.page).detail, "A compatible Grassfield update is expected soon. You’ll be told when it’s ready.");
            const only = [];
            find(soon.page, i => { if (i.visible && i.text === "Allow…" && i.push === true && only.indexOf(i) < 0) only.push(i); return false; });
            compare(only.length, 1, "within 7 days only the hold row offers Allow…");
        }
        // No record at all: not over either.
        compare(status(make(available(), {hold: "held", files: files}).page).detail,
            "A compatible Grassfield update is expected soon. You’ll be told when it’s ready.");
        // From the 7th day on: Allow… comes forward, beside Update Now.
        const held = make(Object.assign(available(), {holdRefusedAt: Date.now() - 7 * day - 60000}), {hold: "held", files: files});
        compare(status(held.page).detail, "It’s taking longer than expected. You can allow system updates Grassfield hasn’t tested.");
        const buttons = [];
        find(held.page, i => { if (i.visible && i.text === "Allow…" && i.push === true && buttons.indexOf(i) < 0) buttons.push(i); return false; });
        compare(buttons.length, 2, "the status's and the hold row's");
        compare(status(held.page).secondaryText, "Allow…");
        status(held.page).secondaryTriggered();
        compare(held.backend.actions[0].argv, ["/usr/lib/grassfield/grassfield-channel-set", "unhold"]);
        // Not held (allowed, no hold installed): the sentence alone.
        for (const h of ["allowed", "none", "allowed-moved"]) {
            const t = make(Object.assign(available(), {holdRefusedAt: Date.now() - 30 * day}), {hold: h, files: files});
            compare(status(t.page).detail, "Grassfield checks again later and tells you when it’s ready.");
        }
    }

    // U26-U30, U44: what an ended run says: a written sentence for each kind of failure, the programs' text behind Show Details
    // (the end of the helper's and the runner's logs), Update Now to try again; never the programs' words on the status.
    function test_whatARunSays() {
        const cases = [
            ["incompatible", "This update needs a newer version of Grassfield, which isn’t available yet."],
            ["failed", "The update could not be installed. Nothing was changed."],
            ["failed-partial", "The update stopped before it finished."],
            ["space", "This computer needs 10 GB of free space to update."],
            ["power", "Connect this computer to power to update."],
            ["busy", "Another update is running."],
            ["denied", "Updating this computer was not allowed."],
            // U41: the password request, said as such; the runs that stopped making progress; a run that ended unsaid.
            ["noauth", "No one answered the password request."],
            ["noagent", "The password request could not be shown."],
            ["stalled", "The download stopped making progress."]
        ];
        for (const c of cases) {
            const files = {};
            files[testCase.runFile] = runState("done", c[0]);
            const t = make(available(), {files: files});
            compare(status(t.page).text, c[1], c[0]);
            compare(status(t.page).glyph, "exclamationmark-triangle", c[0]);
            verify(status(t.page).alert, c[0] + " is announced");
            verify(!note(t.page), c[0] + " offers no terminal");
            verify(button(t.page, "Update Now").enabled, c[0] + ": Update Now can be tried again");
        }
        // Each kind of failure the helper names is its own sentence (Q-40, U44).
        const reasons = {
            servers: "The package servers could not be reached. Check that this computer is online, then try again.",
            dependencies: "Some updates need packages the servers don’t offer yet. This usually sorts itself out within a day; try again later.",
            grassfield: "Only Grassfield’s own server could not be reached. The rest can be installed without it.",
            plan: "The package manager could not work out this update. Try again later, or update in Omarchy’s terminal.",
            download: "A package could not be downloaded. Check that this computer is online, then try again.",
            signature: "A package could not be verified, so nothing was installed from it. Try again later.",
            keyring: "The keys that verify packages could not be updated. Try again later.",
            space: "There isn’t enough free space for the packages. Free some space, then try again.",
            config: "The system’s package settings could not be read. Omarchy’s update in its terminal says what is wrong with them.",
            stopped: "The update was stopped before it changed anything. You can try again.",
            pacman: "The package manager refused it. Try again later, or update in Omarchy’s terminal, which shows why.",
            "": "Check that this computer is online, then try Update Now again."
        };
        for (const r in reasons) {
            const files = {};
            files[testCase.runFile] = runState("done", "failed", {reason: r});
            const t = make(available(), {files: files});
            compare(status(t.page).detail, reasons[r], "reason " + r);
            // What the package manager itself refused is never blamed on the connection, and Omarchy's terminal is offered (A1-15).
            compare(status(t.page).secondaryText, ["plan", "config", "pacman"].indexOf(r) >= 0 ? "Update in Terminal…"
                : r === "grassfield" ? "Update Without Grassfield" : "", "the way out of " + r);
        }
        // Show Details: the end of the two logs, read only when asked.
        const logs = {};
        logs[testCase.runFile] = runState("done", "failed", {reason: "signature"});
        logs[helperFile("log")] = "grassfield-helper: pacman -Su\nerror: gu-app: signature from \"Someone\" is unknown trust\n";
        logs["/run/user/1000/grassfield/software-update-run.log"] = "grassfield-update-run: the helper failed\n";
        const d = make(available(), {files: logs});
        const s = status(d.page);
        verify(s.hasDetails);
        compare(s.detailsText, "", "nothing read before Show Details");
        verify(s.detail.indexOf("unknown trust") < 0, "the programs' words are never the sentence");
        shown(s, i => i.objectName === "updateDisclose").clicked();
        const text = shown(s, i => i.objectName === "updateDetails").text;
        verify(text.indexOf("signature from \"Someone\" is unknown trust") >= 0, text);
        verify(text.indexOf("the helper failed") > text.indexOf("unknown trust"), "the helper's log, then the runner's");
        // Once the checked databases were the system's, "Nothing was changed" is not said.
        const synced = {};
        synced[testCase.runFile] = runState("done", "failed", {synced: true});
        compare(status(make(available(), {files: synced}).page).text, "The update could not be installed.");
        const files = {};
        files[testCase.runFile] = runState("done", "failed-partial", {snapshot: "made"});
        compare(status(make(available(), {files: files}).page).detail,
            "Try Update Now again. The snapshot saved before the update can be chosen when the computer starts.");
        // U41: what each says next, and which step stopped; Omarchy's terminal offered beside Update Now where it can help,
        // chosen by the person (Q-40), never opened by itself.
        const said = (result, extra) => {
            const f = {};
            f[testCase.runFile] = runState("done", result, extra);
            return make(available(), {files: f});
        };
        compare(status(said("noauth").page).detail, "Nothing was changed. Try Update Now again, or update in Omarchy’s terminal.");
        compare(status(said("noagent").page).detail,
            "Nothing was changed. Log out and back in, then try Update Now again, or update in Omarchy’s terminal.");
        compare(status(said("stalled", {step: "download"}).page).detail,
            "Nothing was changed. Check that this computer is online, then try Update Now again.");
        compare(status(said("stalled", {step: "download", synced: true}).page).detail,
            "The updates were not installed. Check that this computer is online, then try Update Now again.");
        compare(status(said("stalled", {step: "prepare"}).page).text, "The update stopped responding while it was getting ready.");
        compare(status(said("stalled", {step: "prepare"}).page).detail, "Nothing was changed. Try Update Now again.");
        const na = said("noauth");
        compare(status(na.page).secondaryText, "Update in Terminal…");
        compare(na.backend.launches, [], "nothing opened by itself");
        status(na.page).secondaryTriggered();
        compare(na.backend.launches, [["omarchy-launch-floating-terminal-with-presentation", "omarchy-update"]]);
        compare(status(said("stalled", {step: "download"}).page).secondaryText, "", "no terminal for a download that stalled");
        // Nothing to say after a cancelled dialog or an update with nothing to install.
        for (const quiet of ["cancelled", "up-to-date", "done"]) {
            files[testCase.runFile] = runState("done", quiet);
            const q = make(answer("up-to-date"), {files: files});
            compare(status(q.page).text, "This computer is up to date", quiet + " says nothing more");
            verify(!note(q.page), quiet + ": no terminal");
        }
        // U48: the startup files could not be prepared: the status itself says it, never a row above a tick; no restart is
        // offered, even with Omarchy's marker; Try Again prepares them, and the programs' own words are one click away.
        files[testCase.runFile] = runState("done", "bootimage", {restart: "restart"});
        files["/home/u/.local/state/omarchy/reboot-required"] = "";
        const boot = make(answer("up-to-date"), {files: files});
        compare(status(boot.page).text, "Don’t restart this computer yet");
        compare(status(boot.page).glyph, "exclamationmark-triangle");
        verify(status(boot.page).alert && status(boot.page).hasDetails);
        verify(!shown(boot.page, i => i.text === "This computer is up to date"));
        verify(!boot.updates.restartNeeded);
        verify(!button(boot.page, "Restart…"));
        button(boot.page, "Try Again").clicked();
        compare(boot.backend.launches, [["/usr/lib/grassfield/grassfield-update-run", "--startup-files"]]);
        // Still said after a log out took the runner's folder: the helper's own files stay until the computer restarts.
        const later = {};
        later["/run/grassfield-update/last"] = testCase.runOp + "\n";
        later["/run/grassfield-update/" + testCase.runOp + ".exit"] = "0\nsnapshot none\npackages 3\nbootimage failed\n";
        compare(status(make(answer("up-to-date"), {files: later}).page).text, "Don’t restart this computer yet");
        later["/run/grassfield-update/" + testCase.runOp + ".exit"] = "0\npackages 3\n";
        compare(status(make(answer("up-to-date"), {files: later}).page).text, "This computer is up to date");
        // A log out is enough when only Grassfield changed.
        const logout = {};
        logout[testCase.runFile] = runState("done", "done", {restart: "logout"});
        const l = make(answer("up-to-date"), {files: logout});
        verify(l.updates.logoutNeeded && !l.updates.restartNeeded);
        verify(row(l.page, "Log out to finish updating Grassfield"));
    }

    // U41: a runner that writes no state in time never started: said, with Omarchy's terminal beside Update Now; a run started
    // since that click is shown again.
    function test_aRunnerThatNeverStartsSaysSo() {
        const t = make(available());
        button(t.page, "Update Now").clicked();
        verify(t.updates.running);
        t.updates.runLaunchedAt = Date.now() - Tokens.softwareUpdateRunStartMs - 1;
        t.updates.readRun();
        verify(!t.updates.running);
        verify(!t.updates.poll.running);
        compare(status(t.page).text, "The update could not start.");
        compare(status(t.page).detail, "Nothing was changed. Try Update Now again, or update in Omarchy’s terminal.");
        compare(status(t.page).secondaryText, "Update in Terminal…");
        verify(button(t.page, "Update Now").enabled);
        // An older run's state does not hide it; a run started since that click does.
        t.backend.write(testCase.runFile, runState("done", "up-to-date", {startedAt: Date.now() - 3600 * 1000}));
        t.updates.readRun();
        compare(status(t.page).text, "The update could not start.", "an older run is not this click's");
        t.backend.write(testCase.runFile, runState("authorizing"));
        t.backend.write("/proc/4242/stat", testCase.runnerStat);
        t.updates.readRun();
        verify(t.updates.running);
        verify(status(t.page).text !== "The update could not start.");
        // Update Now again starts afresh.
        t.backend.write(testCase.runFile, runState("done", "noauth"));
        t.updates.readRun();
        button(t.page, "Update Now").clicked();
        compare(t.updates.launchFailedAt, 0);
    }

    // U41: a run that still goes on past the bound of what it waits for says where, with no bar; it is still read, and its end
    // shown. A quiet transaction is never called over: no restart, no Update Now, until it ends.
    function test_aStuckRunSaysWhere() {
        const files = {"/home/u/.local/state/omarchy/reboot-required": ""};
        files[testCase.runFile] = runState("authorizing", "", {phaseAt: Date.now() - Tokens.softwareUpdateRunAuthorizeStallMs - 1000});
        files["/proc/4242/stat"] = testCase.runnerStat;
        const t = make(available(), {files: files});
        compare([t.updates.run.state, t.updates.run.step], ["stalled", "authorization"]);
        compare(status(t.page).text, "The password request is not responding.");
        compare(status(t.page).detail, "Nothing was changed. Log out and back in, then try Update Now again.");
        verify(!status(t.page).progress, "no bar");
        verify(t.updates.poll.running, "still read");
        verify(!button(t.page, "Update Now") || !button(t.page, "Update Now").enabled, "its runner still holds the lock");
        // Within the bound: waiting for permission, as before.
        files[testCase.runFile] = runState("authorizing", "", {phaseAt: Date.now()});
        compare(status(make(available(), {files: files}).page).text, "Waiting for permission…");
        // Its end is shown.
        const finished = [];
        t.updates.runFinished.connect((result, restart) => finished.push(result));
        t.backend.write(testCase.runFile, runState("done", "noauth"));
        t.updates.readRun();
        compare(finished, ["noauth"]);
        compare(status(t.page).text, "No one answered the password request.");
        // The helper never started after the password; Omarchy's steps for the user past their limits.
        files[testCase.runFile] = runState("installing", "", {phaseAt: Date.now() - Tokens.softwareUpdateRunHelperStartStallMs - 1000});
        // polkit said yes: the helper's unit may still start, so "Nothing was changed" is not said (R12 review of 26944e65).
        const st = status(make(available(), {files: files}).page);
        compare(st.text, "The update is not responding.");
        compare(st.detail, "It may still start in the background. Log out and back in, then check for updates before you try again.");
        files[testCase.runFile] = runState("configuring", "", {phaseAt: Date.now() - Tokens.softwareUpdateRunConfigureStallMs - 1000});
        const c = status(make(available(), {files: files}).page);
        compare(c.text, "Omarchy’s last steps are not responding.");
        compare(c.detail, "The updates are installed. Log out and back in to finish.");
        // A quiet transaction (the helper's marker): said, never a restart or Update Now while it lasts.
        files[testCase.runFile] = runState("installing", "", {phaseAt: Date.now() - 3600 * 1000});
        files[helperFile("started")] = "5151 888\n";
        files["/proc/5151/stat"] = testCase.helperStat;
        files[helperFile("progress")] = "installing 3 9\n";
        files[helperFile("stalled")] = "transaction\n";
        const x = make(available(), {files: files});
        compare([x.updates.run.state, x.updates.run.step, x.updates.running], ["stalled", "transaction", true]);
        compare(status(x.page).text, "The update is taking much longer than expected.");
        compare(status(x.page).detail,
            "It is still installing. Keep this computer on and connected to power, and don’t restart it until the update ends.");
        verify(!status(x.page).progress, "no bar");
        verify(!button(x.page, "Restart…").enabled, "no restart while it may still install");
        verify(!button(x.page, "Update Now"));
        // pacman prints again: the marker goes, the run is shown going on.
        x.backend.write(helperFile("stalled"), null);
        x.updates.readRun();
        compare(status(x.page).text, "Installing updates…");
        compare(status(x.page).detail, "Package 3 of 9, 62%");
    }

    // Q-40 (U46): what only Omarchy's terminal can do is said in plain words, with the button that opens it: the exception
    // the person chooses, never a step Update Now takes. Update Now stays available beside it (U30).
    function test_theTerminalIsTheExceptionThePersonChooses() {
        const needs = {
            keyring: "Omarchy’s signing key has to be added first, and you confirm it there. Nothing was changed.",
            conflict: "A package conflicts with one already installed, and you choose what to do there. Nothing was changed.",
            migration: "One of Omarchy’s steps in this update asks you questions. Nothing was changed.",
            password: "One of Omarchy’s steps in this update needs your password there. Nothing was changed.",
            unreviewed: "This version of Omarchy is newer than the ones Grassfield has checked, so its steps run where you can follow them. Nothing was changed.",
            scan: "Omarchy asks questions during this update, so it runs in its terminal and installs everything listed here. Nothing was changed.",
            pending: "Omarchy asks questions during this update, so it runs in its terminal and installs everything listed here. Nothing was changed."
        };
        for (const n in needs) {
            const files = {};
            files[testCase.runFile] = runState("done", "terminal", {need: n});
            const t = make(available(), {files: files});
            const m = note(t.page);
            verify(m, n);
            compare(m.text, "This update runs in Omarchy’s terminal.");
            compare(m.detail, needs[n], n);
            verify(noteButton(t.page, "Update in Terminal…"), n);
            verify(button(t.page, "Update Now").enabled, n + ": Update Now can be tried again");
            compare(t.backend.launches, [], n + ": nothing opened by itself");
        }
        const synced = {};
        synced[testCase.runFile] = runState("done", "terminal", {synced: true, need: "conflict"});
        compare(note(make(available(), {files: synced}).page).detail,
            "A package conflicts with one already installed, and you choose what to do there. The updates were not installed.");
        // A lock an earlier pacman left: said so, with Omarchy's terminal.
        const stale = {};
        stale[testCase.runFile] = runState("done", "stalelock");
        stale["/var/lib/pacman/db.lck"] = "";
        const st = make(available(), {files: stale});
        compare(note(st.page).text, "An earlier update stopped before it finished.");
        verify(noteButton(st.page, "Update in Terminal…"));
        // Update in Terminal…: Omarchy's update in its terminal, then the check that waits for it.
        const files = {};
        files[testCase.runFile] = runState("done", "terminal");
        const term = make(available(), {files: files});
        noteButton(term.page, "Update in Terminal…").clicked();
        compare(term.backend.launches, [["omarchy-launch-floating-terminal-with-presentation", "omarchy-update"]]);
        verify(term.updates.updateRunning);
        verify(!noteButton(term.page, "Update in Terminal…"), "not twice");
        // A migration left: Finish in Terminal… runs Omarchy's migrations there.
        files[testCase.runFile] = runState("done", "done", {deferred: ["migrations", "aur"]});
        const mig = make(answer("up-to-date"), {files: files});
        compare(note(mig.page).text, "Some of Omarchy’s last steps need its terminal.");
        noteButton(mig.page, "Finish in Terminal…").clicked();
        compare(mig.backend.launches, [["omarchy-launch-floating-terminal-with-presentation", "omarchy-migrate"]]);
        files[testCase.runFile] = runState("done", "done", {deferred: ["aur"]});
        compare(note(make(answer("up-to-date"), {files: files}).page).text, "Apps from the AUR are updated in Omarchy’s terminal.");
        // Without Omarchy's launcher the note still says it, with no button.
        files[testCase.runFile] = runState("done", "terminal");
        const bare = make(available(), {omarchy: false, files: files});
        verify(note(bare.page));
        verify(!noteButton(bare.page, "Update in Terminal…"));
    }

    // Without the runner installed (a build before step 3, or no pkexec), there is no Update Now (Q-40: it never opens a
    // terminal): the note says why and offers Omarchy's terminal; once chosen, the check waits for Omarchy's lock (U11).
    function test_withoutTheRunnerTheTerminalIsTheChoice() {
        const t = make(available(), {runner: false});
        verify(!button(t.page, "Update Now"));
        verify(!t.updates.updateNow(), "Update Now does nothing without its runner");
        compare(t.backend.launches, []);
        compare(note(t.page).text, "Updating here needs Grassfield’s update helper, which isn’t installed.");
        compare(note(t.page).detail, "Omarchy’s update can install everything listed here in its terminal. It asks before it starts.");
        noteButton(t.page, "Update in Terminal…").clicked();
        compare(t.backend.launches, [["omarchy-launch-floating-terminal-with-presentation", "omarchy-update"]]);
        verify(t.updates.updateRunning);
        verify(button(t.page, "Check Now").enabled, "Check Now is never held back by the update's state");
        // The check after the launch finds the lock held: update-running, until the waiter's answer.
        t.updates.launchCheck.triggered();
        compare(t.backend.asks.length, 1, "the pane opened on a fresh check: this is the first ask");
        t.backend.finished("update.ask", true, "ok");
        t.backend.write(testCase.stateFile, JSON.stringify(SoftwareUpdateLogic.combine(available(), answer("update-running", {}, Date.now() + 1000))));
        verify(t.updates.updateRunning);
        compare(status(t.page).text, "An update is running in Omarchy’s terminal");
        t.backend.write(testCase.stateFile, JSON.stringify(answer("up-to-date", {grassfield: {installed: "1.0.1-1", available: null}, omarchy: {installed: "4.0.6-1", available: null}}, Date.now() + 2000)));
        verify(!t.updates.updateRunning);
        verify(!note(t.page), "nothing left to update");
    }

    // A dev session: the state is read, nothing is changed or started.
    function test_devGuard() {
        const t = make(available(), {dev: true, channel: "stable"});
        button(t.page, "Update Now").clicked();
        compare(t.backend.launches, [], "nor the runner");
        verify(!t.updates.running);
        verify(!t.updates.updateRunning);
        t.updates.setChannel("beta", "beta");
        t.updates.endSession("logout");
        compare(t.backend.actions, []);
        compare(t.backend.launches, []);
        verify(t.system.suppressedNote);
        verify(shown(t.page, i => i.text === "dev: not applied"));
    }
}
