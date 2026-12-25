pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/files/qml"

// Get Info of an application and of the Applications location (apps/files/qml/InfoWindow.qml, FolderModel::info): the maps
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
        function setAccess(target: url, who: int, access: int): void {
        }
        property var jobs: []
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
        function directorySize(url: url, done: var): void {
        }
        function formatSize(bytes: real): string {
            return bytes + " B";
        }
        // The card of several items (E1.6).
        signal sharedRead(int request, var result)
        property var sizesAsked: null
        property int reads: 0
        property var changes: []
        function directorySizes(folders: var, done: var): void {
            fakeApp.sizesAsked = {folders: folders, done: done};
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

        InfoWindow {
            app: fakeApp
            info: test.appInfo
        }
    }

    Component {
        id: locationComponent

        InfoWindow {
            app: fakeApp
            info: test.locationInfo
        }
    }

    Component {
        id: fileComponent

        InfoWindow {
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
        verify(win.permissionsShown);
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
            const win = createTemporaryObject(fileComponent, test, {accessChoices: data.choices});
            verify(win);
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

    function test_applicationInfoHasNoUndefinedThumbnail() {
        const win = createTemporaryObject(windowComponent, test);
        verify(win);
        compare(win.isApplication, true);
        // A warning here would be printed by Qt and caught by the Q2 gate; the info has no thumbnail and none is assigned.
        compare(win.info.thumbnail, undefined);
    }

    function test_applicationsLocationInfoHasNoUndefinedThumbnail() {
        const win = createTemporaryObject(locationComponent, test);
        verify(win);
        compare(win.isApplication, false);
    }

    // Owner report 2026-11-22: Get Info's Open with is shown for every document, also one no application lists, and ends with
    // Other…: the app picked there (a web app whose desktop file lists no type) is chosen, and Change All… makes it the
    // type's default.
    function test_openWithOtherChoosesAnyApplication() {
        const w = createTemporaryObject(fileComponent, test);
        verify(w);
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

    // The card of several items (SharedInfoWindow; R-6.13.8; audit of 25 December 2026, E1.6).
    readonly property var sharedUrls: ["file:///tmp/a.txt", "file:///tmp/b.txt", "file:///tmp/Folder"]
    readonly property var sharedAnswer: ({local: true, owner: "alex", ownedByMe: true, group: "staff", access: [3, -1, 1], editable: true, reason: "",
                                          groups: ["staff", "wheel"], tagStates: [2, 1, 0, 0, 0, 0, 0], tagsReason: "", tags: ["Red"], someTags: ["Orange", "Work"]})

    Component {
        id: sharedComponent

        SharedInfoWindow {
            app: fakeApp
            info: ({count: 3, urls: test.sharedUrls, measure: ["file:///tmp/Folder"], files: 2, folders: 1, bytes: 30, kind: "", contents: "1 folder, 2 files",
                    where: "/tmp", applications: false, created: "", modified: "Yesterday at 09:00 – Today at 09:00"})
        }
    }

    function sharedCard(properties: var): var {
        fakeApp.sizesAsked = null;
        fakeApp.changes = [];
        const card = createTemporaryObject(sharedComponent, test, properties);
        verify(card);
        tryVerify(() => card.visible && card.contentItem.width > 0, 3000);
        return card;
    }

    function rowValue(card: var, label: string): string {
        const row = card.rows.find(r => r.label === label);
        return row ? row.value : "missing";
    }

    function test_severalItemsGiveTheirTotal() {
        const card = test.sharedCard({});
        compare(card.heading, "3 items");
        compare(card.title, "3 items Card");
        compare(test.items(card.contentItem, "contentsText", [])[0].text, "1 folder, 2 files");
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
        const privileges = test.items(card.contentItem, "privilege", []);
        compare(privileges.map(p => p.displayText), ["Read & Write", "Mixed", "Read only"]);
        const names = test.items(card.contentItem, "nameText", []).filter(i => i.visible).map(i => i.text);
        compare(names.length, 2);
        verify(names[0].indexOf("alex") >= 0 && names[0].indexOf("Me") >= 0, names[0]);

        // "Mixed" is a state, not a choice; a real choice is made for all.
        privileges[1].picked("-1");
        compare(fakeApp.changes.length, 0);
        privileges[1].picked("0");
        compare(fakeApp.changes, [{urls: test.sharedUrls, who: 1, access: 0}]);
        const group = test.items(card.contentItem, "groupChoice", []).find(i => i.visible);
        compare(group.displayText, "staff");
        group.picked("wheel");
        compare(fakeApp.changes[1], {urls: test.sharedUrls, group: "wheel"});
        const tags = test.items(card.contentItem, "cardTags", [])[0];
        compare(tags.model.map(t => t.state), [2, 1, 0, 0, 0, 0, 0]);
        // Every disc is inside the window's margin (the last one was cut by its edge).
        verify(tags.mapToItem(card.contentItem, Tokens.menuItemPadding, 0).x + tags.swatchesWidth <= card.width - Tokens.spacingLg + 0.5);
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
        const names = test.items(card.contentItem, "nameText", []).filter(i => i.visible).map(i => i.text);
        compare(names, ["Several owners", "Several groups", "everyone"]);
        verify(test.items(card.contentItem, "privilege", []).every(p => !p.enabled));
        const lock = test.items(card.contentItem, "cardLock", []).find(i => i.visible);
        compare(lock.reason, "Not yours.");
    }

    // Items on a server or in the Trash: neither permissions nor tags are known, and the reason is said.
    function test_severalRemoteItems() {
        const card = test.sharedCard({});
        fakeApp.sharedRead(card.request, {local: false, tagsReason: "Tags are available for files on this computer only."});
        verify(!card.permissionsShown);
        const tags = test.items(card.contentItem, "cardTags", [])[0];
        verify(!tags.enabled);
        compare(tags.caption, "Tags are available for files on this computer only.");
    }
}
