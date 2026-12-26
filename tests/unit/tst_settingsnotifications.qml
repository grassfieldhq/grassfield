import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/settings/qml" as SettingsQml
import "../../apps/settings/qml/Calm.js" as CalmJs
import "../../apps/settings/qml/Senders.js" as Senders

// Settings > Notifications and Calm (docs/audits/settings-parity-2026-10-26.md § Notifications,
// § Focus): the header card at the measured places, Notification Center's pop-ups, the apps as rows that open their sub-pane
// (an untrusted name never becomes a path to an icon), the app's sub-pane writing its keys, and Calm, the one mode of Q-42 (its switch, schedule and allowed apps).
TestCase {
    id: testCase
    name: "SettingsNotifications"
    width: 508
    height: 1400
    visible: true
    when: windowShown

    Component {
        id: storeComponent
        QtObject {
            property var values: Object.assign({}, SettingsContract.ALL_DEFAULTS)
            property var writes: []
            function value(key: string): var {
                return values[key];
            }
            function setMany(entries: var): bool {
                writes.push(entries);
                values = Object.assign({}, values, entries);
                return true;
            }
            function set(key: string, v: var): bool {
                const e = {};
                e[key] = v;
                return setMany(e);
            }
        }
    }

    Component {
        id: backendComponent
        QtObject {
            property string configFile: "/home/u/.config/grassfield/grassfield.json"
            property var files: ({})
            property var applicationDirs: ["/usr/share/applications"]
            property string entriesTag: ""
            signal fileChanged(string path)
            signal desktopEntriesRead(string tag, var entries)
            function readDesktopEntries(dirs: var, tag: string): void {
                entriesTag = tag;
            }
            function readText(p: string): var {
                return files[p] !== undefined ? {exists: true, ok: true, text: files[p]} : {exists: false, ok: true, text: ""};
            }
            function watch(p: string): bool {
                return true;
            }
        }
    }

    Component {
        id: notificationsComponent
        SettingsQml.NotificationsPage {
            width: 508
            height: 1400
        }
    }

    Component {
        id: appComponent
        SettingsQml.NotificationAppPage {
            width: 508
            height: 800
        }
    }

    Component {
        id: calmComponent
        SettingsQml.FocusPage {
            width: 508
            height: 1200
        }
    }

    function make(apps) {
        const files = {};
        files["/home/u/.config/grassfield/notification-apps.json"] = JSON.stringify({apps: apps || ["Mail", "Terminal"]});
        const store = createTemporaryObject(storeComponent, testCase);
        const backend = createTemporaryObject(backendComponent, testCase, {files: files});
        const page = createTemporaryObject(notificationsComponent, testCase, {store: store, backend: backend});
        verify(page);
        return {store: store, backend: backend, page: page};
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

    function all(item, pred, out) {
        out = out || [];
        if (!item)
            return out;
        if (pred(item))
            out.push(item);
        for (const k of (item.children || []))
            all(k, pred, out);
        return out;
    }

    function named(root, name) {
        return find(root, i => i.accessibleName === name);
    }

    function last(store) {
        return store.writes[store.writes.length - 1];
    }

    // A command a script signs with is no app; an app has its own picture, whatever language it signed in (usage audit, D11).
    function test_senders() {
        compare(Senders.names(JSON.stringify({apps: ["Mail", "notify-send", 3, "Files"]})), ["Mail", "Files"]);
        compare(Senders.names("not json"), []);
        compare(Senders.names("null"), []);
        // Omarchy's own notices, whatever command signs them, are one row with its name (audit 2, A2b-32).
        compare(Senders.rows(["Mail", "omarchy-update", "Omarchy", "omarchy-theme"]),
                [{title: "Mail", names: ["Mail"]}, {title: "Omarchy", names: ["omarchy-update", "Omarchy", "omarchy-theme"]}]);
        const entry = (file, lines) => ({dir: "/a", file: file, text: ["[Desktop Entry]", "Type=Application"].concat(lines).join("\n")});
        const known = Senders.pictures([
            entry("org.grassfield.Files.desktop", ["Name=Files", "Name[fr]=Fichiers", "Exec=grassfield-files %U", "Icon=org.grassfield.Files"]),
            entry("org.gnome.Nautilus.desktop", ["Name=Files", "Exec=nautilus", "Icon=org.gnome.Nautilus"]),
            entry("hidden.desktop", ["Name=Ghost", "Exec=ghost", "Icon=ghost-icon", "NoDisplay=true"]),
            entry("odd.desktop", ["Name=Odd", "Exec=odd", "Icon=/tmp/x.png"])]);
        compare(Senders.iconFor("Files", known), "org.grassfield.Files");
        compare(Senders.iconFor("fichiers", known), "org.grassfield.Files");
        compare(Senders.iconFor("grassfield-files", known), "org.grassfield.Files");
        compare(Senders.iconFor("nautilus", known), "org.gnome.Nautilus");
        compare(Senders.iconFor("Ghost", known), "ghost");
        compare(Senders.iconFor("Odd", known), "", "a path is never looked up");
        compare(Senders.iconFor("../x", known), "");
        compare(Senders.iconFor("constructor", known), "constructor", "no name of a JavaScript object is taken for an app");
        const t = make(["Files", "notify-send"]);
        compare(t.page.apps, ["Files"]);
        compare(t.backend.entriesTag, "notifications.apps");
        t.backend.desktopEntriesRead("other", []);
        compare(t.page.iconFor("Files"), "files");
        t.backend.desktopEntriesRead("notifications.apps", [entry("org.grassfield.Files.desktop", ["Name=Files", "Exec=x", "Icon=org.grassfield.Files"])]);
        compare(t.page.iconFor("Files"), "org.grassfield.Files");
    }

    // The one pane header form (UI audit of 2026-12-09, 5.10): the pane says its name once, in its heading (R-5.3.2), and what it
    // holds in the line under it; no header card, no coloured tile.
    function test_paneHeader() {
        const t = make();
        waitForRendering(t.page);
        const heading = find(t.page.contentItem, i => i.objectName === "paneHeading");
        verify(heading);
        compare(heading.text, "Notifications");
        const detail = find(t.page.contentItem, i => i.objectName === "paneHeadingDetail");
        verify(detail && detail.visible);
        compare(detail.text, "Choose how notifications appear, how long they are kept, and how each app’s notifications show.");
        verify(detail.mapToItem(t.page.contentItem, 0, 0).y >= heading.mapToItem(t.page.contentItem, 0, 0).y + heading.height);
        verify(t.page.groupsTop >= detail.mapToItem(t.page.contentItem, 0, 0).y + detail.height);
        verify(!find(t.page.contentItem, i => i.icon === "bell" && i.hasTitle !== undefined), "no header card");
    }

    function test_notificationCenter() {
        const t = make();
        const previews = named(t.page.contentItem, "Show previews");
        verify(previews.inline);
        previews.picked("never");
        compare(last(t.store), {"notifications.previews": "never"});
        const history = named(t.page.contentItem, "Keep history");
        verify(history.inline);
        history.picked("day");
        compare(last(t.store), {"notifications.history": "day"});
        // Quiet is in Calm now (the lexicon's names, cahier R-4.8.5).
        verify(!named(t.page.contentItem, "Quiet"));
        verify(!named(t.page.contentItem, "Do Not Disturb"));
    }

    function test_appRows() {
        const t = make(["Mail", "/etc/passwd", "Chat App"]);
        waitForRendering(t.page);
        const rows = all(t.page.contentItem, i => i.useAppIcon === true && i.text !== undefined);
        compare(rows.map(r => r.text), ["/etc/passwd", "Chat App", "Mail"].sort());
        for (const r of rows) {
            compare(r.height, Tokens.settingsRowHeightTall + (r === rows[0] ? 0 : 1));
            compare(r.subtitle, "Banners");
        }
        // A name that is not an icon name is never handed to the icon provider (it could be a path).
        compare(t.page.iconFor("/etc/passwd"), "");
        compare(t.page.iconFor("Chat App"), "chat-app");
        compare(t.page.iconFor("Mail"), "mail");
        // Its own settings show under its name.
        t.store.set("notifications.appStyles", NotificationPrefs.withStyle(t.page.styles, "Mail", "alerts"));
        t.store.set("notifications.appPreviews", NotificationPrefs.withValue(t.page.overrides, "Mail", "never"));
        compare(rows.find(r => r.text === "Mail").subtitle, "Alerts, previews: Never");
        let asked = "";
        t.page.appRequested.connect(name => asked = name);
        const mail = rows.find(r => r.text === "Mail");
        mail.forceActiveFocus();
        keyClick(Qt.Key_Space);
        compare(asked, "Mail");
    }

    function test_noApps() {
        const t = make([]);
        verify(find(t.page.contentItem, i => i.text === "Apps appear here after they send a notification."));
    }

    function test_appSubPane() {
        const store = createTemporaryObject(storeComponent, testCase);
        const page = createTemporaryObject(appComponent, testCase, {store: store, app: "Mail"});
        compare(page.title, "Mail");
        const style = named(page.contentItem, "Alert style for Mail");
        compare(style.value, "banners");
        style.picked("none");
        compare(NotificationPrefs.styleFor(store.value("notifications.appStyles"), "Mail"), "none");
        const previews = named(page.contentItem, "Show previews for Mail");
        compare(previews.value, "default");
        previews.picked("unlocked");
        compare(NotificationPrefs.valueFor(store.value("notifications.appPreviews"), "Mail"), "unlocked");
    }

    // Q-42: Calm is one pane with the mode's switch, its schedule and its allowed apps; no Quiet sub-pane, no Quiet word.
    function test_calmIsOneModeWithItsScheduleAndItsAllowedApps() {
        const files = {};
        files["/home/u/.config/grassfield/notification-apps.json"] = JSON.stringify({apps: ["Mail", "Calendar"]});
        const store = createTemporaryObject(storeComponent, testCase);
        const backend = createTemporaryObject(backendComponent, testCase, {files: files});
        const calm = createTemporaryObject(calmComponent, testCase, {store: store, backend: backend});
        compare(calm.title, "Calm", "the lexicon's name (R-4.8.5, Q-42)");
        verify(!find(calm.contentItem, i => i.text === "Quiet" || i.title === "Quiet"), "no Quiet anywhere");
        named(calm.contentItem, "Calm").toggled(true);
        compare(last(store), {"calm.on": true});

        // The schedule: its times and days wait for "Turn on automatically".
        const from = named(calm.contentItem, "Calm starts at");
        verify(from && !from.enabled);
        named(calm.contentItem, "Turn on automatically").toggled(true);
        compare(last(store), {"calm.scheduled": true});
        verify(from.enabled);
        compare(from.value, "1320", "22:00 by default");
        from.picked("1290");
        compare(last(store), {"calm.from": 1290});
        named(calm.contentItem, "Calm ends at").picked("480");
        compare(last(store), {"calm.until": 480});
        named(calm.contentItem, "Calm days").picked("weekdays");
        compare(last(store), {"calm.days": "weekdays"});

        // The allowed apps: the senders seen, each with its switch.
        const mail = named(calm.contentItem, "Allow Mail during Calm");
        verify(mail && !mail.checked);
        mail.toggled(true);
        compare(last(store), {"calm.allowedApps": ["Mail"]});
        verify(mail.checked);
        named(calm.contentItem, "Allow Calendar during Calm").toggled(true);
        compare(last(store), {"calm.allowedApps": ["Mail", "Calendar"]});
        mail.toggled(false);
        compare(last(store), {"calm.allowedApps": ["Calendar"]});
    }

    // The schedule's times: every half hour, a hand-edited minute in its place, ids the store takes back as minutes.
    function test_calmTimes() {
        const label = m => "t" + m;
        const half = CalmJs.timeChoices(1320, label);
        compare(half.length, 48);
        compare(half[0], {id: "0", text: "t0"});
        compare(half[44], {id: "1320", text: "t1320"});
        const odd = CalmJs.timeChoices(1295, label);
        compare(odd.length, 49);
        compare(odd[43].id, "1290");
        compare(odd[44].id, "1295");
        compare(CalmJs.timeChoices("22:00", label).length, 48, "not a minute: nothing added");
        compare(CalmJs.minuteOf("480"), 480);
        compare(CalmJs.minuteOf("1440"), -1);
        compare(CalmJs.minuteOf("-5"), -1);
        compare(CalmJs.minuteOf("4.5"), -1);
    }
}
