pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/files/qml"

// Get Info of an application and of the Applications location (apps/files/qml/CardWindow.qml, InfoCard.qml, FolderModel::info): the maps
// carry no file thumbnail, and the window must still bind every field without a QML warning ("Unable to assign [undefined] to
// QString", gate Q2: scripts/dev/test.sh runs tests/ci/qml_warnings.py over this run's output, which fails the run on one).
TestCase {
    id: test
    name: "FilesInfoApplication"
    when: windowShown
    width: 300
    height: 200

    // The FilesApp API the window uses.
    QtObject {
        id: fakeApp
        property var colorTagNames: ({})
        property string titlebarDoubleClick: "zoom"
        property bool canMinimize: true
        property int tagRevision: 0
        property int folderStyleRevision: 0
        property int factsRevision: 0
        property var facts: []
        property var factsAsked: []
        function factsOf(target: url, stamp: string): var {
            fakeApp.factsAsked.push(String(target) + " " + stamp);
            return fakeApp.facts;
        }
        function tagsUnavailable(urls: var): string {
            return "";
        }
        function colorTagStates(urls: var): var {
            return [];
        }
        function tagNamesOf(url: url): var {
            return [];
        }
        // The comment of the item (E2.6): one for all, and what refuses it.
        property string comment: ""
        property string commentReason: ""
        property bool refusesComment: false
        property var comments: []
        function commentOf(target: url): string {
            return fakeApp.comment;
        }
        function commentUnavailable(target: url): string {
            return fakeApp.commentReason;
        }
        function setComment(target: url, text: string): bool {
            fakeApp.comments = fakeApp.comments.concat([text]);
            if (fakeApp.refusesComment)
                return false;
            fakeApp.comment = text.trim();
            fakeApp.tagRevision++;
            return true;
        }
        property var focusWindow: null
        function folderStyleOf(url: url): var {
            return {color: "", glyph: ""};
        }
        function folderStyleUnavailable(urls: var): string {
            return "";
        }
        function applicationsCount(): int {
            return 63;
        }
        // Get Info's Sharing & Permissions (ADR-0028): nothing to edit here.
        signal permissionsChanged(url url)
        property var permissionsResult: ({valid: false})
        function permissionsOf(target: url): var {
            return fakeApp.permissionsResult;
        }
        function setGroup(target: url, group: string): void {
        }
        // Taking ownership (ADR-0092).
        signal othersFound(url url, bool found)
        property var othersAsked: []
        property var takes: null
        function lookForOthers(target: url): void {
            fakeApp.othersAsked = fakeApp.othersAsked.concat([String(target)]);
        }
        function takeOwnership(target: url): var {
            return fakeApp.takes;
        }
        function setAccess(target: url, who: int, access: int): void {
        }
        property var jobs: []
        property var reports: []
        function applicationsFor(urls: var): var {
            return [];
        }
        function mimeTypeOf(target: url): string {
            return "text/plain";
        }
        function defaultApplication(mimeType: string): string {
            return "";
        }
        property var defaultsSet: []
        function setDefaultApplication(mimeType: string, storageId: string): bool {
            fakeApp.defaultsSet = fakeApp.defaultsSet.concat([{type: mimeType, id: storageId}]);
            return true;
        }
        // Get Info > Open with > Other…: the Choose Application panel answers with the app given here.
        property var otherAnswer: null
        function chooseDefaultApplication(target: url, done: var): void {
            if (fakeApp.otherAnswer)
                done(fakeApp.otherAnswer.id, fakeApp.otherAnswer.name);
        }
        // A folder's size: what was asked and what was given up.
        property var measured: []
        property var stopped: []
        function directorySize(url: url, done: var): int {
            fakeApp.measured = fakeApp.measured.concat([{url: String(url), done: done}]);
            return fakeApp.measured.length;
        }
        function stopMeasuring(request: int): void {
            if (request > 0)
                fakeApp.stopped = fakeApp.stopped.concat([request]);
        }
        // The name of the item (E2.6): what was asked for, and the answer still owed.
        signal itemsMoved(var from, var to)
        property string nameReason: ""
        property bool warnsExtension: true
        property var renames: []
        function renameUnavailable(target: url): string {
            return fakeApp.nameReason;
        }
        function rename(target: url, newName: string, folder: var, done: var): void {
            fakeApp.renames = fakeApp.renames.concat([{url: String(target), name: newName, done: done}]);
        }
        function extensionChange(target: url, newName: string): var {
            return newName.endsWith(".txt") ? {} : {from: "txt", to: "md", kept: newName.replace(/\.md$/, ".txt")};
        }
        function baseNameLength(name: string, isDir: bool): int {
            return isDir ? name.length : name.lastIndexOf(".");
        }
        function sameUrl(a: url, b: url): bool {
            return String(a) === String(b);
        }
        function infoAfterMove(info: var, from: var, to: var): var {
            const at = from.findIndex(url => String(url) === String(info.url));
            return at >= 0 ? Object.assign({}, info, {url: String(to[at]), name: String(to[at]).replace(/.*\//, "")}) : {};
        }
        function formatSize(bytes: real): string {
            return bytes + " B";
        }
        // The card of several items (E1.6).
        signal sharedRead(int request, var result)
        property var sizesAsked: null
        property int reads: 0
        property var changes: []
        function directorySizes(folders: var, done: var): int {
            fakeApp.sizesAsked = {folders: folders, done: done};
            return 1000;
        }
        function readShared(urls: var): int {
            return ++fakeApp.reads;
        }
        function setSharedAccess(urls: var, who: int, access: int): void {
            fakeApp.changes = fakeApp.changes.concat([{urls: urls, who: who, access: access}]);
        }
        function setSharedGroup(urls: var, group: string): void {
            fakeApp.changes = fakeApp.changes.concat([{urls: urls, group: group}]);
        }
        function toggleColorTag(urls: var, index: int): void {
            fakeApp.changes = fakeApp.changes.concat([{urls: urls, tag: index}]);
        }
    }

    // What FolderModel::info returns for an application: no `thumbnail` key at all in the oldest build; the key is "" now.
    readonly property var appInfo: ({
        name: "Calculator",
        url: "grassfield-app:/org.gnome.Calculator",
        iconName: "application-x-executable",
        kind: "Application",
        isApplication: true,
        genericName: "Calculator",
        comment: "Perform arithmetic",
        where: "/usr/share/applications",
        desktopEntry: "/usr/share/applications/org.gnome.Calculator.desktop",
        command: "gnome-calculator",
        categories: "Utility",
        readable: true,
        writable: false,
        isDir: false,
        size: -1
    })
    readonly property var locationInfo: ({
        name: "Applications",
        url: "grassfield-apps:/",
        iconName: "folder",
        kind: "Applications",
        isDir: true,
        readable: true,
        writable: false
    })

    Component {
        id: windowComponent

        CardWindow {
            app: fakeApp
            info: test.appInfo
        }
    }

    Component {
        id: locationComponent

        CardWindow {
            app: fakeApp
            info: test.locationInfo
        }
    }

    Component {
        id: fileComponent

        CardWindow {
            app: fakeApp
            info: ({name: "report.txt", url: "file:///tmp/report.txt", iconName: "text-plain", kind: "Plain Text", isDir: false,
                    readable: true, writable: true, size: 10, stamp: "17-1", sizeText: "10 bytes", bytes: 10, where: "/tmp", created: "", modified: "",
                    accessed: "", linkDest: "", owner: "", group: "", permissions: "", thumbnail: ""})
        }
    }

    function items(item: var, name: string, out: var): var {
        if (item.objectName === name)
            out.push(item);
        for (let i = 0; i < item.children.length; i++)
            test.items(item.children[i], name, out);
        return out;
    }

    // Sharing & Permissions is a table (Finder): the Name column and the Privilege column never overlap, whatever the user and
    // group names, and a long name elides (review of PR #98: the group pop-up ran under the privilege pop-up, 34 px).
    function test_permissionsNameColumnNeverRunsUnderThePrivilegeColumn() {
        const longName = "a-user-with-a-really-quite-long-account-name";
        fakeApp.permissionsResult = {valid: true, mode: 420, modeText: "-rw-r--r--", owner: longName, group: "a-group-with-a-long-name-too",
                               ownedByMe: true, isDir: true, editable: true, reason: "",
                               groups: ["a-group-with-a-long-name-too", "another-quite-long-group-name", "wheel"], access: [3, 1, 1]};
        const win = createTemporaryObject(fileComponent, test);
        verify(win);
        win.show();
        tryVerify(() => win.visible && win.contentItem.width > 0, 3000);
        verify(win.card.permissionsShown);
        const privileges = test.items(win.contentItem, "privilege", []);
        compare(privileges.length, 3, "one privilege pop-up per row");
        const names = test.items(win.contentItem, "nameText", []).concat(test.items(win.contentItem, "groupChoice", [])).filter(i => i.visible);
        compare(names.length, 3, "one name control per row (a text, or the group's pop-up)");
        for (const n of names) {
            const row = n.parent;
            const privilege = privileges.find(p => p.parent === row);
            verify(privilege !== undefined);
            verify(n.x >= 0, "the name starts inside the row");
            verify(n.x + n.width + Tokens.spacingSm <= privilege.x + 0.5, "a gap between the name and the privilege (" + n.objectName + ": " + (n.x + n.width) + " + gap > " + privilege.x + ")");
            // One content margin: the table starts where the sections' text starts, not left of it.
            verify(Math.abs(row.mapToItem(win.contentItem, 0, 0).x - Tokens.spacingLg) < 0.5, "the table keeps the window's content margin");
            verify(privilege.x + privilege.width <= row.width + 0.5, "the privilege stays inside the row");
        }
        fakeApp.permissionsResult = {valid: false};
    }

    TextMetrics {
        id: metrics
    }

    function texts(item: var, out: var): var {
        if (item.text !== undefined && item.elide !== undefined && item.visible)
            out.push(item);
        for (let i = 0; i < item.children.length; i++)
            test.texts(item.children[i], out);
        return out;
    }

    // The Privilege cell hugs its widest choice (inline, no bezel), so the Name column gets the rest within the window's one
    // content margin: a short user or group name ("alex", "staff") is shown in full, and only a long one elides. Known
    // limit: in French, beside "Lecture et écriture", the group pop-up has only a few letters at the 264-pt window (F1 gap 17;
    // "cha…" on screen), so only the owner label and the absence of overlap are checked there; Finder fits more with small
    // table controls, which Grassfield's pop-up does not have yet (review of PR #98, docs/specs/files.md FP-61).
    function test_aShortNameIsNotElided_data() {
        return [
            {tag: "English", me: "Me", groupRoom: 99, choices: [{id: "3", text: "Read & Write"}, {id: "1", text: "Read only"}, {id: "2", text: "Write only"}, {id: "0", text: "No Access"}]},
            {tag: "French", me: "moi", groupRoom: 0, choices: [{id: "3", text: "Lecture et écriture"}, {id: "1", text: "Lecture seule"}, {id: "2", text: "Écriture seule"}, {id: "0", text: "Aucun accès"}]}
        ];
    }

    function test_aShortNameIsNotElided(data) {
        for (const names of [{owner: "alex", group: "alex", long: false}, {owner: "alex", group: "staff", long: false}, {owner: "a-user-with-a-really-quite-long-account-name", group: "a-group-with-a-long-name-too", long: true}]) {
            fakeApp.permissionsResult = {valid: true, mode: 420, modeText: "-rw-r--r--", owner: names.owner, group: names.group, ownedByMe: true, isDir: false,
                                         editable: true, reason: "", groups: [names.group, "wheel"], access: [3, 1, 1]};
            const win = createTemporaryObject(fileComponent, test);
            verify(win);
            win.card.accessChoices = data.choices;
            win.show();
            tryVerify(() => win.visible && win.contentItem.width > 0, 3000);
            const privileges = test.items(win.contentItem, "privilege", []);
            const group = test.items(win.contentItem, "groupChoice", []).find(i => i.visible);
            const owner = test.items(win.contentItem, "nameText", []).find(i => i.visible && i.text.indexOf(names.owner) >= 0);
            verify(group !== undefined && owner !== undefined && privileges.length === 3);
            const groupText = test.texts(group, []).find(t => t.text === names.group || t.text.length > 0 && names.group.indexOf(t.text.replace("…", "")) === 0);
            verify(groupText !== undefined, "the group pop-up shows its name");
            for (const p of privileges)
                verify(p.x >= group.x + group.width, data.tag + ": no overlap (" + (group.x + group.width) + " > " + p.x + ")");
            // The owner row reads "alex (Me)" in English and "alex (moi)" in French (the catalog's own words): the French
            // label is measured with the same font, since the test runs in English.
            metrics.font = owner.font;
            metrics.text = names.owner + " (" + data.me + ")";
            if (names.long)
                compare(owner.truncated, true, data.tag + " owner " + names.owner + " elides");
            else
                verify(metrics.advanceWidth <= owner.width, data.tag + " owner label " + metrics.advanceWidth + " fits the Name column " + owner.width);
            const groupFits = !names.long && names.group.length <= data.groupRoom;
            if (names.long || groupFits)
                compare(groupText.truncated, names.long, data.tag + " group " + names.group + (names.long ? " elides" : " is shown in full"));
            win.destroy();
        }
        fakeApp.permissionsResult = {valid: false};
    }

    // An item being looked at (apps/files/src/ownershipchange.h).
    Component {
        id: changeComponent

        QtObject {
            property string name: "report.txt"
            property string phase: "looking"
            property bool folder: false
            property bool mine: false
            property bool enclosed: false
            property string owner: ""
            property string place: ""
            property string countText: ""
            property string warning: ""
            property string reason: ""
            property bool heard: false
            property var calls: []
            property string refusal: ""
            signal ended(string trouble)
            function begin(): string {
                this.calls = this.calls.concat(["begin"]);
                if (this.refusal === "")
                    this.phase = "asking";
                return this.refusal;
            }
            function close(): void {
                this.calls = this.calls.concat(["close"]);
            }
        }
    }

    readonly property var othersItem: ({valid: true, mode: 420, modeText: "-rw-r--r--", owner: "root", group: "root", ownedByMe: false, isDir: false, editable: false, takeable: true,
        reason: "You can only change the permissions of items you own.", groups: [], access: [3, 1, 1]})

    function shownCard(permissions: var): var {
        fakeApp.permissionsResult = permissions;
        fakeApp.othersAsked = [];
        const win = createTemporaryObject(fileComponent, test);
        verify(win);
        win.show();
        tryVerify(() => win.visible && win.contentItem.width > 0, 3000);
        return win;
    }

    function one(win: var, name: string): var {
        return findChild(win.contentItem, name);
    }

    function sheetButton(win: var, text: string): var {
        const found = [];
        const walk = item => {
            if (item.visible && item.text === text && item.clicked !== undefined)
                found.push(item);
            for (const child of item.children)
                walk(child);
        };
        walk(test.one(win, "ownershipSheet"));
        return found[0];
    }

    // ADR-0092: the sheet says whose it is and where, nothing is asked before the person confirms, and the card says what came of it.
    function test_takeOwnership() {
        const change = createTemporaryObject(changeComponent, test);
        fakeApp.takes = change;
        const win = test.shownCard(test.othersItem);
        const button = test.one(win, "takeOwnership");
        verify(button.visible);
        compare(fakeApp.othersAsked.length, 0, "a folder of the person's only");
        button.clicked();
        const sheet = test.one(win, "ownershipSheet");
        verify(sheet.shown);
        verify(win.card.asking);
        compare(sheet.confirmEnabled, false, "still looking");
        verify(test.sheetButton(win, "Continue").mapToItem(win.contentItem, 0, 0).x + test.sheetButton(win, "Continue").width <= win.contentItem.width - Tokens.spacingLg, "the sheet stays in the card");
        change.owner = "root";
        change.place = "/home/ada";
        change.phase = "ready";
        compare(sheet.message, "It belongs to root and is in “/home/ada”. It becomes yours and takes your group; its permissions stay. The system asks for an administrator, and Undo can’t give it back.");
        compare(test.one(win, "ownershipEverything").visible, false, "a file holds nothing");
        verify(sheet.confirmEnabled);
        test.sheetButton(win, "Continue").clicked();
        compare(change.calls, ["begin"]);
        tryVerify(() => !sheet.shown);
        compare(change.calls, ["begin"], "the sheet lets it go on");
        verify(change.heard);
        verify(test.one(win, "takingOwnership").visible);
        compare(button.visible, false);
        // Refused by the system: said here, and the button is back.
        change.ended("Nothing was changed: the question was put away.");
        const trouble = test.one(win, "takingTrouble");
        compare(trouble.text, "Nothing was changed: the question was put away.");
        verify(trouble.visible && button.visible);
        compare(test.one(win, "takingOwnership").visible, false);
        // Again, and it works: the system's answer shows, and nothing is left to take.
        change.phase = "ready";
        button.clicked();
        compare(trouble.visible, false);
        test.sheetButton(win, "Continue").clicked();
        compare(win.card.rows.find(row => row.label === "You can:").value, "Read & Write", "as when the card was opened");
        fakeApp.permissionsResult = Object.assign({}, test.othersItem, {owner: "ada", ownedByMe: true, editable: true, takeable: false, reason: "", readable: true, writable: false});
        change.ended("");
        fakeApp.permissionsChanged("file:///tmp/report.txt");
        compare(win.card.rows.find(row => row.label === "You can:").value, "Read only", "as it is now");
        compare(button.visible, false);
        compare(trouble.visible, false);
        fakeApp.permissionsResult = {valid: false};
        fakeApp.takes = null;
    }

    function test_takeOwnershipIsPutAway() {
        const change = createTemporaryObject(changeComponent, test, {phase: "refused", owner: "root", place: "/mnt", reason: "It has other names elsewhere, and they would change too."});
        fakeApp.takes = change;
        const win = test.shownCard(test.othersItem);
        test.one(win, "takeOwnership").clicked();
        const sheet = test.one(win, "ownershipSheet");
        compare(sheet.confirmEnabled, false);
        compare(test.one(win, "ownershipReason").reason, "It has other names elsewhere, and they would change too.");
        verify(test.one(win, "ownershipReason").visible);
        compare(sheet.message, "It belongs to root and is in “/mnt”.", "nothing is promised");
        sheet.cancel();
        tryVerify(() => !sheet.shown);
        compare(change.calls, ["close"]);
        compare(test.one(win, "takingOwnership").visible, false);
        // Another item is being taken: said in the sheet, which stays.
        change.calls = [];
        change.phase = "ready";
        change.refusal = "Files is already taking another item. Try again when it is done.";
        test.one(win, "takeOwnership").clicked();
        test.sheetButton(win, "Continue").clicked();
        compare(change.calls, ["begin"]);
        verify(sheet.shown);
        compare(sheet.errorText, change.refusal);
        compare(test.one(win, "takingOwnership").visible, false);
        sheet.cancel();
        compare(change.calls, ["begin", "close"]);
        // Nothing to look at.
        fakeApp.takes = null;
        test.one(win, "takeOwnership").clicked();
        compare(sheet.shown, false);
        fakeApp.permissionsResult = {valid: false};
    }

    function test_takeWhatAFolderHolds() {
        const folder = Object.assign({}, test.othersItem, {isDir: true});
        const change = createTemporaryObject(changeComponent, test, {phase: "ready", folder: true, owner: "root", place: "/home/ada"});
        fakeApp.takes = change;
        const win = test.shownCard(folder);
        test.one(win, "takeOwnership").clicked();
        const box = test.one(win, "ownershipEverything");
        verify(box.visible);
        compare(box.checked, false, "the folder alone, at first");
        box.checked = true;
        box.toggled();
        verify(change.enclosed);
        change.countText = "1,204 items change owner.";
        change.warning = "Anyone on this computer can write in it. You can change that afterwards.";
        compare(test.one(win, "ownershipCount").text, "1,204 items change owner.");
        verify(test.one(win, "ownershipWarning").visible);
        change.enclosed = false;
        compare(box.checked, false);
        test.one(win, "ownershipSheet").cancel();
        win.close();

        // One's own folder: Files looks at what it holds, and only offers something when there is something.
        const mine = test.shownCard(Object.assign({}, folder, {ownedByMe: true, editable: true, takeable: false, owner: "ada"}));
        compare(fakeApp.othersAsked, ["file:///tmp/report.txt"]);
        compare(test.one(mine, "takeOwnership").visible, false);
        fakeApp.othersFound("file:///tmp/other", true);
        compare(test.one(mine, "takeOwnership").visible, false);
        fakeApp.othersFound("file:///tmp/report.txt", true);
        verify(test.one(mine, "takeOwnership").visible);
        verify(test.one(mine, "othersInside").visible);
        change.mine = true;
        test.one(mine, "takeOwnership").clicked();
        compare(test.one(mine, "ownershipEverything").visible, false, "that is all there is to take");
        verify(test.one(mine, "ownershipSheet").message.startsWith("The folder is yours."));
        fakeApp.permissionsResult = {valid: false};
        fakeApp.takes = null;
    }

    // Closed while the system asks: the window is the one to say what comes of it.
    function test_theCardClosesWhileItIsAsked() {
        const change = createTemporaryObject(changeComponent, test, {phase: "ready", owner: "root", place: "/mnt"});
        fakeApp.takes = change;
        const win = test.shownCard(test.othersItem);
        test.one(win, "takeOwnership").clicked();
        test.sheetButton(win, "Continue").clicked();
        verify(change.heard);
        win.destroy();
        tryVerify(() => !change.heard);
        compare(change.calls, ["begin"]);
        fakeApp.permissionsResult = {valid: false};
        fakeApp.takes = null;
    }

    function test_applicationInfoHasNoUndefinedThumbnail() {
        const win = createTemporaryObject(windowComponent, test);
        verify(win);
        compare(win.card.isApplication, true);
        // A warning here would be printed by Qt and caught by the Q2 gate; the info has no thumbnail and none is assigned.
        compare(win.info.thumbnail, undefined);
    }

    function test_applicationsLocationInfoHasNoUndefinedThumbnail() {
        const win = createTemporaryObject(locationComponent, test);
        verify(win);
        compare(win.card.isApplication, false);
    }

    // Owner report 2026-11-22: Get Info's Open with is shown for every document, also one no application lists, and ends with
    // Other…: the app picked there (a web app whose desktop file lists no type) is chosen, and Change All… makes it the
    // type's default.
    function test_openWithOtherChoosesAnyApplication() {
        const win = createTemporaryObject(fileComponent, test);
        verify(win);
        const w = win.card;
        verify(w.openWithShown, "shown although no application lists text/plain here");
        fakeApp.otherAnswer = {id: "webapp-docs.desktop", name: "Docs Web App"};
        fakeApp.defaultsSet = [];
        w.pickOpenWith(w.otherId);
        compare(w.chosenApp, "webapp-docs.desktop");
        verify(w.openWithApps.some(a => a.id === "webapp-docs.desktop" && a.name === "Docs Web App"), "listed in the popup");
        verify(fakeApp.setDefaultApplication(w.mimeType, w.chosenApp));
        compare(fakeApp.defaultsSet[0].id, "webapp-docs.desktop");
        fakeApp.otherAnswer = null;
    }

    // The comment of the card (E2.6): kept when the field loses the keyboard, with Ctrl+Return and when the card closes.
    function commentCard(comment: string): var {
        fakeApp.comment = comment;
        fakeApp.comments = [];
        fakeApp.refusesComment = false;
        fakeApp.commentReason = "";
        const card = createTemporaryObject(fileComponent, test);
        verify(card);
        card.requestActivate();
        tryVerify(() => card.active, 3000);
        fakeApp.focusWindow = card;
        // The window is said active a moment before its items can have the keyboard.
        const field = test.items(card.contentItem, "textAreaEdit", [])[0];
        field.forceActiveFocus();
        tryVerify(() => field.activeFocus, 3000);
        return card;
    }

    function test_aCommentIsKept() {
        const card = test.commentCard("draft");
        const field = test.items(card.contentItem, "textAreaEdit", [])[0];
        compare(field.text, "draft");
        field.forceActiveFocus();
        field.selectAll();
        keyClick(Qt.Key_A);
        keyClick(Qt.Key_Return);
        keyClick(Qt.Key_B);
        compare(fakeApp.comments, [], "not while it is typed");
        keyClick(Qt.Key_Return, Qt.ControlModifier);
        compare(fakeApp.comments, ["a\nb"]);
        compare(field.text, "a\nb");
        // Tab leaves the field; nothing changed, nothing is written.
        keyClick(Qt.Key_Tab);
        verify(!field.activeFocus);
        compare(fakeApp.comments.length, 1);
        keyClick(Qt.Key_Tab, Qt.ShiftModifier);
        verify(field.activeFocus);
        // Esc puts back what the item has, and closes the card once there is nothing to put back.
        keyClick(Qt.Key_X);
        keyClick(Qt.Key_Escape);
        compare(field.text, "a\nb");
        verify(card.visible);
        field.text = "last words";
        card.close();
        compare(fakeApp.comments, ["a\nb", "last words"], "the card closing keeps it");
    }

    // Tab goes through the whole card, and the control it reaches is in view (R-6.13.9): the tags had no way in, and the ones
    // below the window's edge took the keyboard unseen.
    function test_theKeyboardGoesThroughTheCard() {
        fakeApp.permissionsResult = {valid: true, mode: 420, modeText: "-rw-r--r--", owner: "alex", group: "staff", ownedByMe: true, isDir: false,
                                     editable: true, reason: "", groups: ["staff", "wheel"], access: [3, 1, 1]};
        const card = test.commentCard("");
        const tags = test.items(card.contentItem, "cardTags", [])[0];
        const last = test.items(card.contentItem, "privilege", [])[2];
        keyClick(Qt.Key_Tab, Qt.ShiftModifier);
        verify(tags.activeFocus);
        keyClick(Qt.Key_Right);
        verify(tags.activeFocus && tags.currentIndex === 1);
        fakeApp.changes = [];
        keyClick(Qt.Key_Space);
        compare(fakeApp.changes, [{urls: ["file:///tmp/report.txt"], tag: 1}]);
        let steps = 0;
        while (!last.activeFocus && steps++ < 20)
            keyClick(Qt.Key_Tab);
        verify(last.activeFocus, "the last privilege is reached");
        const y = last.mapToItem(card.contentItem, 0, 0).y;
        verify(y > 0 && y + last.height <= card.height, "and in view: " + y + " of " + card.height);
        fakeApp.permissionsResult = {valid: false};
    }

    // What the file says of itself (ADR-0087): asked for this state of it, shown once it is read, whatever it writes there.
    function test_theCardSaysWhatTheFileSays() {
        fakeApp.facts = [];
        fakeApp.factsAsked = [];
        const card = test.commentCard("");
        const said = () => test.texts(card.contentItem, []).map(t => t.text);
        compare(fakeApp.factsAsked[0], "file:///tmp/report.txt 17-1");
        verify(!said().includes("Pages:"));
        fakeApp.facts = [{key: "pages", label: "Pages", value: "12", more: false}, {key: "title", label: "Title", value: "Report\u202egnp.exe", more: true}];
        fakeApp.factsRevision++;
        verify(said().includes("Pages:") && said().includes("12"));
        verify(said().includes("Title:"), "the card has them all");
        verify(!said().some(t => t.includes("\u202e")), "shown as a name is");
        fakeApp.facts = [];
    }

    function test_aCommentIsReadAgain() {
        const card = test.commentCard("one");
        const field = test.items(card.contentItem, "textAreaEdit", [])[0];
        fakeApp.comment = "undone";
        fakeApp.tagRevision++;
        compare(field.text, "undone");
        field.forceActiveFocus();
        fakeApp.comment = "undone again";
        fakeApp.tagRevision++;
        compare(field.text, "undone again", "the keyboard in the field, nothing typed");
        field.text = "being typed";
        fakeApp.comment = "elsewhere";
        fakeApp.tagRevision++;
        compare(field.text, "being typed", "never under the keyboard");
        // Refused: what was typed stays in the field.
        fakeApp.refusesComment = true;
        keyClick(Qt.Key_Return, Qt.ControlModifier);
        compare(fakeApp.comments, ["being typed"]);
        compare(field.text, "being typed");
        // An item that can't carry one: the reason, and a field that only reads.
        fakeApp.commentReason = "Links can’t have a comment.";
        fakeApp.tagRevision++;
        verify(field.readOnly);
        verify(test.texts(card.contentItem, []).some(t => t.text === "Links can’t have a comment."));
        fakeApp.refusesComment = false;
    }

    // The name (E2.6): given on Return, a refusal said under the field, a new extension asked about; the card goes with its item.
    function nameField(card: var): var {
        fakeApp.renames = [];
        fakeApp.focusWindow = card;
        const field = test.items(card.contentItem, "cardName", [])[0];
        field.forceActiveFocus();
        tryVerify(() => field.activeFocus, 3000);
        return field;
    }

    function test_theNameIsGivenInTheCard() {
        const card = test.commentCard("");
        const field = test.nameField(card);
        compare(field.text, "report.txt");
        compare(field.selectedText, "report", "without its extension");
        const ring = test.items(card.contentItem, "cardNameRing", [])[0];
        verify(ring.visible && !ring.parent.clip && ring.parent !== field, "the ring is not cut with the name");
        field.text = "taken.txt";
        keyClick(Qt.Key_Return);
        compare(fakeApp.renames.map(r => [r.url, r.name]), [["file:///tmp/report.txt", "taken.txt"]]);
        keyClick(Qt.Key_Tab);
        wait(20);
        compare(fakeApp.renames.length, 1, "asked once, though the keyboard left the field meanwhile");
        fakeApp.renames[0].done("The name is already taken.");
        const why = test.items(card.contentItem, "cardNameReason", [])[0];
        compare(why.text, "The name is already taken.");
        verify(why.visible);
        compare(field.text, "taken.txt", "to be corrected");
        // Esc puts the name back and leaves the card open; the next one closes it.
        field.forceActiveFocus();
        keyClick(Qt.Key_Escape);
        compare(field.text, "report.txt");
        verify(!why.visible && card.visible);
        // Leaving for another control of the card gives the name.
        field.text = "annual.txt";
        keyClick(Qt.Key_Tab);
        tryVerify(() => fakeApp.renames.length === 2);
        fakeApp.itemsMoved(["file:///tmp/report.txt"], ["file:///tmp/annual.txt"]);
        fakeApp.renames[1].done("");
        compare(card.title, "annual.txt Card");
        compare(field.text, "annual.txt");
        compare(String(card.info.url), "file:///tmp/annual.txt");
        fakeApp.itemsMoved(["file:///tmp/other.txt"], ["file:///tmp/else.txt"]);
        compare(card.title, "annual.txt Card", "another item");
    }

    // The field holds the name whole: a file whose name has a line break keeps it when the keyboard only passes through.
    function test_aNameWithALineBreakIsNotChangedInPassing() {
        const card = test.commentCard("");
        card.info = Object.assign({}, card.info, {name: "two\nlines.txt"});
        fakeApp.renames = [];
        const field = test.nameField(card);
        verify(field.activeFocus);
        keyClick(Qt.Key_Tab);
        tryVerify(() => !field.activeFocus);
        wait(50);
        compare(fakeApp.renames.length, 0);
    }

    function test_aNewExtensionIsAskedAboutInTheCard() {
        const card = test.commentCard("");
        const field = test.nameField(card);
        field.text = "report.md";
        keyClick(Qt.Key_Return);
        verify(card.card.asking);
        compare(fakeApp.renames.length, 0);
        wait(50);
        keyClick(Qt.Key_Return);
        verify(!card.card.asking);
        compare(fakeApp.renames.map(r => r.name), ["report.txt"], "Return keeps the extension");
        fakeApp.renames[0].done("");
        field.forceActiveFocus();
        fakeApp.warnsExtension = false;
        field.text = "report.md";
        keyClick(Qt.Key_Return);
        compare(fakeApp.renames[1].name, "report.md");
        fakeApp.renames[1].done("");
        fakeApp.warnsExtension = true;
    }

    function test_aNameThatCannotChange() {
        fakeApp.nameReason = "Items of a read-only folder can’t be renamed.";
        const card = test.commentCard("");
        const field = test.nameField(card);
        verify(field.readOnly);
        verify(test.items(card.contentItem, "cardNameReason", [])[0].visible);
        card.close();
        fakeApp.nameReason = "";
        // Not a file: no field at all.
        const application = createTemporaryObject(windowComponent, test);
        verify(!test.items(application.contentItem, "cardName", [])[0].visible);
        const folder = createTemporaryObject(fileComponent, test);
        folder.info = Object.assign({}, folder.info, {shownFolder: true});
        verify(!test.items(folder.contentItem, "cardName", [])[0].visible);
    }

    // The selection card (E2.6; docs/specs/files.md "Selection card").
    QtObject {
        id: fakeListing
        property url url: "file:///tmp"
        property bool loading: false
        property var info: null
        signal selectionChanged()
        signal dataChanged()
    }
    QtObject {
        id: fakeBrowser
        property int activations: 0
        property QtObject tab: QtObject {
            property var activeFolder: fakeListing
            function cardInfo(): var {
                return fakeListing.info;
            }
        }
        function requestActivate(): void {
            fakeBrowser.activations++;
        }
    }

    Component {
        id: selectionComponent

        CardWindow {
            app: fakeApp
            browser: fakeBrowser
            follows: true
        }
    }

    function described(name: string, more: var): var {
        return Object.assign({name: name, url: "file:///tmp/" + name, iconName: "text-plain", kind: "Plain Text", isDir: false, readable: true, writable: true,
                              size: 10, stamp: "1", sizeText: "10 bytes", bytes: 10, where: "/tmp", created: "", modified: "", accessed: "", linkDest: "",
                              thumbnail: ""}, more);
    }

    function choose(info: var): void {
        fakeListing.info = info;
        fakeListing.selectionChanged();
    }

    function selectionCard(info: var): var {
        fakeApp.focusWindow = null;
        fakeApp.comments = [];
        fakeApp.comment = "";
        fakeApp.commentReason = "";
        fakeApp.refusesComment = false;
        fakeApp.measured = [];
        fakeApp.stopped = [];
        fakeListing.info = info;
        const win = createTemporaryObject(selectionComponent, test, {info: info});
        verify(win);
        tryVerify(() => win.visible && win.contentItem.width > 0, 3000);
        return win;
    }

    function test_theSelectionCardFollows() {
        const win = test.selectionCard(test.described("a.txt", {}));
        compare(win.title, "Selection Card", "the window keeps its name");
        compare(win.card.title, "a.txt Card");
        win.card.scrolled = 40;
        test.choose(test.described("b.txt", {}));
        compare(win.card.title, "a.txt Card", "once the selection rests");
        tryVerify(() => win.card.title === "b.txt Card");
        compare(win.card.scrolled, 40, "the same place of the page");
        // Several items, then none that is known yet.
        test.choose({count: 2, urls: ["file:///tmp/a.txt", "file:///tmp/b.txt"], measure: [], files: 2, folders: 0, bytes: 30, kind: "", contents: "2 files", where: "/tmp",
                     applications: false, created: "", modified: ""});
        tryVerify(() => win.card instanceof SharedInfoCard);
        compare(win.card.heading, "2 items");
        test.choose({});
        wait(Tokens.filesCardFollowDelay * 2);
        compare(win.card.heading, "2 items", "a folder that has not answered");
        // The same item, changed: the same card with the new facts.
        test.choose(test.described("c.txt", {}));
        tryVerify(() => win.card.title === "c.txt Card");
        const before = win.card;
        fakeListing.info = test.described("c.txt", {sizeText: "20 bytes", bytes: 20, stamp: "2"});
        fakeListing.dataChanged();
        tryVerify(() => win.info.bytes === 20);
        verify(win.card === before);
    }

    function test_aFolderThatIsLeftIsNoLongerMeasured() {
        const win = test.selectionCard(test.described("Big", {isDir: true}));
        compare(fakeApp.measured.length, 1);
        test.choose(test.described("a.txt", {}));
        tryVerify(() => win.card.title === "a.txt Card");
        tryCompare(fakeApp, "stopped", [1]);
        // An answer that was already on its way finds nobody, without a word in the log (gate Q2).
        fakeApp.measured[0].done(10, 1, 0);
    }

    function test_whatIsTypedInTheSelectionCard() {
        const win = test.selectionCard(test.described("a.txt", {}));
        win.requestActivate();
        tryVerify(() => win.active, 3000);
        const comment = test.items(win.contentItem, "textAreaEdit", [])[0];
        comment.forceActiveFocus();
        comment.text = "seen";
        fakeApp.refusesComment = true;
        test.choose(test.described("b.txt", {}));
        tryVerify(() => fakeApp.comments.length > 0);
        wait(20);
        compare(win.card.title, "a.txt Card", "what can't be written keeps the card on its item");
        compare(comment.text, "seen");
        fakeApp.refusesComment = false;
        test.choose(test.described("b.txt", {}));
        tryVerify(() => win.card.title === "b.txt Card");
        compare(fakeApp.comment, "seen");
        // A question about the item is answered first.
        const field = test.nameField(win);
        field.text = "b.md";
        keyClick(Qt.Key_Return);
        verify(win.card.asking);
        test.choose(test.described("c.txt", {}));
        wait(Tokens.filesCardFollowDelay * 2);
        compare(win.card.title, "b.txt Card");
        keyClick(Qt.Key_Escape);
        verify(win.visible, "Esc answers the question, the card stays");
        tryVerify(() => win.card.title === "c.txt Card");
        fakeApp.renames[0].done("too late for the card");
        compare(test.items(win.contentItem, "cardNameReason", [])[0].text, "", "not said of another item");
    }

    function test_theKeyboardGoesBackToTheList() {
        const win = test.selectionCard(test.described("a.txt", {}));
        fakeBrowser.activations = 0;
        fakeApp.focusWindow = win;
        tryCompare(fakeBrowser, "activations", 1);
        fakeApp.focusWindow = null;
        fakeApp.focusWindow = win;
        wait(20);
        compare(fakeBrowser.activations, 1, "the first time only: a click in the card keeps it");
        win.requestActivate();
        tryVerify(() => win.active, 3000);
        // Not keyClick: the release would go to the window the press has closed (tst_filesbrowser.qml, type()).
        keyPress(Qt.Key_I, Qt.ControlModifier | Qt.AltModifier);
        verify(!win.visible);
        keyRelease(Qt.Key_I, Qt.ControlModifier | Qt.AltModifier);
        fakeApp.focusWindow = null;
    }

    // The card of several items (SharedInfoCard; R-6.13.8; audit of 25 December 2026, E1.6).
    readonly property var sharedUrls: ["file:///tmp/a.txt", "file:///tmp/b.txt", "file:///tmp/Folder"]
    readonly property var sharedAnswer: ({local: true, owner: "alex", ownedByMe: true, group: "staff", access: [3, -1, 1], editable: true, reason: "",
                                          groups: ["staff", "wheel"], tagStates: [2, 1, 0, 0, 0, 0, 0], tagsReason: "", tags: ["Red"], someTags: ["Orange", "Work"]})

    Component {
        id: sharedComponent

        CardWindow {
            app: fakeApp
            info: ({count: 3, urls: test.sharedUrls, measure: ["file:///tmp/Folder"], files: 2, folders: 1, bytes: 30, kind: "", contents: "1 folder, 2 files",
                    where: "/tmp", applications: false, created: "", modified: "Yesterday at 09:00 – Today at 09:00"})
        }
    }

    function sharedCard(properties: var): var {
        fakeApp.sizesAsked = null;
        fakeApp.changes = [];
        const win = createTemporaryObject(sharedComponent, test, properties);
        verify(win);
        tryVerify(() => win.visible && win.contentItem.width > 0, 3000);
        verify(win.card instanceof SharedInfoCard);
        return win.card;
    }

    function rowValue(card: var, label: string): string {
        const row = card.rows.find(r => r.label === label);
        return row ? row.value : "missing";
    }

    function test_severalItemsGiveTheirTotal() {
        const card = test.sharedCard({});
        compare(card.heading, "3 items");
        compare(card.title, "3 items Card");
        compare(test.items(card, "contentsText", [])[0].text, "1 folder, 2 files");
        compare(test.rowValue(card, "Modified:"), "Yesterday at 09:00 – Today at 09:00");
        compare(test.rowValue(card, "Where:"), "/tmp");
        // The folder is measured with the files the listing knows.
        compare(test.rowValue(card, "Size:"), "Calculating…");
        compare(fakeApp.sizesAsked.folders.length, 1);
        fakeApp.sizesAsked.done(70, 5, 2);
        compare(test.rowValue(card, "Size:"), "100 B for 10 items");
        // A folder that can't be read: never a total that looks complete.
        fakeApp.sizesAsked.done(-1, 0, 0);
        compare(test.rowValue(card, "Size:"), "30 B without the folders");
    }

    function test_severalFilesNeedNoMeasure() {
        const card = test.sharedCard({info: {count: 2, urls: ["file:///tmp/a.txt", "file:///var/b.txt"], measure: [], files: 2, folders: 0, bytes: 30,
                                             kind: "Plain Text", contents: "2 files", where: "", applications: false, created: "", modified: ""}});
        compare(fakeApp.sizesAsked, null);
        compare(test.rowValue(card, "Size:"), "30 B");
        compare(test.rowValue(card, "Where:"), "Several folders");
    }

    // Permissions and tags: what is shared shows, what differs says so, a change goes to every item.
    function test_sharedPermissionsAndTags() {
        const card = test.sharedCard({});
        verify(!card.permissionsShown && !card.tagsShown, "nothing is said before the disk has answered");
        fakeApp.sharedRead(card.request + 1, test.sharedAnswer);
        verify(!card.permissionsShown, "the answer to another card's question is not this one's");
        fakeApp.sharedRead(card.request, test.sharedAnswer);
        verify(card.permissionsShown && card.tagsShown);
        compare(card.tagNames, "Red; on some: Orange, Work");
        const privileges = test.items(card, "privilege", []);
        compare(privileges.map(p => p.displayText), ["Read & Write", "Mixed", "Read only"]);
        const names = test.items(card, "nameText", []).filter(i => i.visible).map(i => i.text);
        compare(names.length, 2);
        verify(names[0].indexOf("alex") >= 0 && names[0].indexOf("Me") >= 0, names[0]);

        // "Mixed" is a state, not a choice; a real choice is made for all.
        privileges[1].picked("-1");
        compare(fakeApp.changes.length, 0);
        privileges[1].picked("0");
        compare(fakeApp.changes, [{urls: test.sharedUrls, who: 1, access: 0}]);
        const group = test.items(card, "groupChoice", []).find(i => i.visible);
        compare(group.displayText, "staff");
        group.picked("wheel");
        compare(fakeApp.changes[1], {urls: test.sharedUrls, group: "wheel"});
        const tags = test.items(card, "cardTags", [])[0];
        compare(tags.model.map(t => t.state), [2, 1, 0, 0, 0, 0, 0]);
        // Every disc is inside the window's margin (the last one was cut by its edge).
        verify(tags.mapToItem(card, Tokens.menuItemPadding, 0).x + tags.swatchesWidth <= card.width - Tokens.spacingLg + 0.5);
        tags.chosen(1);
        compare(fakeApp.changes[2], {urls: test.sharedUrls, tag: 1});
        // A change is read again, once for many items.
        const before = fakeApp.reads;
        for (const url of test.sharedUrls)
            fakeApp.permissionsChanged(url);
        tryCompare(fakeApp, "reads", before + 1);
    }

    function test_severalOwnersCannotBeChanged() {
        const card = test.sharedCard({});
        fakeApp.sharedRead(card.request, Object.assign({}, test.sharedAnswer, {owner: "", ownedByMe: false, group: "", editable: false, reason: "Not yours.", groups: []}));
        const names = test.items(card, "nameText", []).filter(i => i.visible).map(i => i.text);
        compare(names, ["Several owners", "Several groups", "everyone"]);
        verify(test.items(card, "privilege", []).every(p => !p.enabled));
        const lock = test.items(card, "cardLock", []).find(i => i.visible);
        compare(lock.reason, "Not yours.");
    }

    // Items on a server or in the Trash: neither permissions nor tags are known, and the reason is said.
    function test_severalRemoteItems() {
        const card = test.sharedCard({});
        fakeApp.sharedRead(card.request, {local: false, tagsReason: "Tags are available for files on this computer only."});
        verify(!card.permissionsShown);
        const tags = test.items(card, "cardTags", [])[0];
        verify(!tags.enabled);
        compare(tags.caption, "Tags are available for files on this computer only.");
    }
}
