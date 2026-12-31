pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Grassfield.Ui
import qs.notifications
import qs.search
import qs.services
import qs.widgets

// The harness of tests/shell/day_shown.sh: its part is in $PART.
ShellRoot {
    id: root

    readonly property string part: Quickshell.env("PART")
    property int step: 0
    property var asked: null

    function check(name: string, ok: bool): void {
        console.info((ok ? "PASS: " : "FAIL: ") + name);
    }
    function same(name: string, was: var, wanted: var): void {
        root.check(name + (JSON.stringify(was) === JSON.stringify(wanted) ? "" : " (" + JSON.stringify(was) + ", not " + JSON.stringify(wanted) + ")"), JSON.stringify(was) === JSON.stringify(wanted));
    }
    // The loaded Search, as it is written.
    readonly property var panel: search.item
    function named(item: var, name: string): var {
        if (item === null || item === undefined)
            return null;
        if (item.objectName === name)
            return item;
        for (const c of item.children ?? []) {
            const found = root.named(c, name);
            if (found !== null)
                return found;
        }
        return null;
    }
    function rows(item: var): var {
        const out = item.task !== undefined && item.words !== undefined ? [item] : [];
        for (const c of item.children ?? [])
            out.push(...root.rows(c));
        return out;
    }
    function host(id: string, size: string): var {
        return root.followed(tileComponent.createObject(stage, {entry: {uid: "t", id: id, size: size}}));
    }
    function followed(tile: var): var {
        tile.editorRequested.connect((kind, subject) => root.asked = {kind: kind, subject: subject});
        return tile;
    }

    FloatingWindow {
        implicitWidth: 800
        implicitHeight: 800

        Item {
            id: stage
            anchors.fill: parent
        }
    }
    Component {
        id: tileComponent
        WidgetHost {}
    }
    Component {
        id: editorComponent
        WidgetEditor {}
    }

    Timer {
        interval: 700
        running: true
        repeat: true
        onTriggered: {
            root.step++;
            if (root.part === "tasks" && Tasks.loaded)
                root.tasks();
            else if (root.part === "again" && Tasks.loaded)
                root.again();
            else if (root.part === "agenda")
                root.agenda();
            else if (root.part === "widgets")
                root.widgets();
            else if (root.part === "day" && Tasks.loaded && Day.loaded)
                root.day();
            if (root.step > 40) {
                root.check("the part ended in time", false);
                Qt.quit();
            }
        }
    }
    function end(): void {
        console.info("part done");
        Qt.quit();
    }

    // ---- the widgets that answer where they are: Weather, System, Battery ----
    property var tiles: ({})
    function widgets(): void {
        switch (root.turn++) {
        case 0: {
            const half = {c: 14, f: 57};
            const day = date => ({date: date, code: 113, high: {c: 15, f: 59}, low: {c: 6, f: 43}});
            root.tiles = {weather: root.host("weather", "medium"), system: root.host("system", "large"), battery: root.host("battery", "medium")};
            WeatherSampler.report = {current: {code: 113, night: false, tempC: 14, tempF: 57}, high: half, low: {c: 7, f: 45}, area: "Yaoundé",
                hours: [{minutes: 720, code: 113, night: false, c: 14, f: 57}], days: [day("2026-12-31"), day("2027-01-01")]};
            return;
        }
        case 1: {
            const tile = root.tiles.weather, w = tile.widget;
            root.same("Weather shows the hours first", [root.named(w, "weatherSlots").visible, root.named(w, "weatherDaysBeside").visible], [true, false]);
            root.check("a click on it does something", tile.opens && tile.opensByKey);
            w.openRequested();
            root.same("then the next days in their place, said too", [root.named(w, "weatherSlots").visible, root.named(w, "weatherDaysBeside").visible, w.Accessible.name.indexOf("Tomorrow") > 0], [false, true, true]);
            w.openRequested();
            root.check("and the hours again", root.named(w, "weatherSlots").visible && !root.named(w, "weatherDaysBeside").visible);
            w.openRequested();
            tile.entry = {uid: "t", id: "weather", size: "large"};
            root.check("large has both, and a click there does nothing", root.named(w, "weatherSlots").visible && root.named(w, "weatherDays").visible && !root.named(w, "weatherDaysBeside").visible && !tile.opens);
            tile.entry = {uid: "t", id: "weather", size: "small"};
            root.check("nor on a small one", !tile.opens);
            return;
        }
        case 4: {
            const w = root.tiles.system.widget;
            root.same("the large System widget asks for the disks", [SystemSampler.users, SystemSampler.spaceUsers], [1, 1]);
            root.check("the time since the start is said", StatsSampler.uptimeSeconds > 60 && /^Up /.test(w.upText));
            root.check("and no program of the popover runs for it", StatsSampler.detailUsers === 0 && StatsSampler.topProcesses.length === 0 && StatsSampler.loadAverage.length === 0);
            root.same("a disk is named by its place", [w.diskName("/"), w.diskName("/home"), w.diskName("/run/media/ewa/Photos")], ["Storage", "home", "Photos"]);
            root.same("what is free is said in words", w.freeText({mount: "/", size: 512e9, used: 300e9, free: 212e9}), "212 GB free of 512 GB");
            root.tiles.system.entry = {uid: "t", id: "system", size: "medium"};
            root.same("medium asks for them no more", [SystemSampler.users, SystemSampler.spaceUsers, StatsSampler.uptimeSeconds], [1, 0, 0]);
            // No battery here: nothing to turn on, nowhere to go.
            const b = root.tiles.battery;
            root.check("without a battery the widget has no switch and leads nowhere", b.widget.present || (!root.named(b.widget, "batteryLowPower").visible && !b.opensByKey));
            root.tiles.system.destroy();
            return;
        }
        case 5:
            root.same("the last one gone, nothing is read", [SystemSampler.users, StatsSampler.sampling], [0, false]);
            root.end();
        }
    }

    // ---- the tasks ----
    property int turn: 0
    function tasks(): void {
        switch (root.turn++) {
        case 0: {
            root.same("the list is empty", Tasks.ordered, []);
            const e = editorComponent.createObject(stage, {edit: {kind: "task", subject: {task: 0, day: ""}}});
            const field = root.named(e, "taskField");
            field.text = "Call Ewa tomorrow";
            root.same("a typed day is the one chosen", root.named(e, "taskDays").value, Tasks.tomorrow);
            root.named(e, "taskSave").clicked();
            root.same("the task is there, without its day in its words", Tasks.ordered.map(t => [t.text, t.day]), [["Call Ewa", Tasks.tomorrow]]);
            // The day chosen under the words comes before the day typed.
            const f = editorComponent.createObject(stage, {edit: {kind: "task", subject: {task: 0, day: ""}}});
            root.named(f, "taskField").text = "Pay the rent tomorrow";
            root.named(f, "taskDays").picked(Tasks.today);
            root.named(f, "taskFirst").checked = true;
            root.named(f, "taskSave").clicked();
            root.same("the choice wins", Tasks.ordered.map(t => [t.text, t.day, t.first]), [["Pay the rent", Tasks.today, true], ["Call Ewa", Tasks.tomorrow, false]]);
            e.destroy();
            f.destroy();
            return;
        }
        case 1: {
            const list = editorComponent.createObject(stage, {edit: {kind: "tasks", subject: ""}});
            const add = root.named(list, "taskAdd");
            for (let i = 1; i <= 12; i++) {
                add.text = "Thing " + i;
                add.accepted();
            }
            root.same("Return after Return, each is added and the field is empty again", [Tasks.open.length, add.text], [14, ""]);
            add.text = "   ";
            add.accepted();
            root.same("nothing is not a task", Tasks.open.length, 14);
            list.destroy();
            return;
        }
        case 2:
            for (const size of ["small", "medium", "large"]) {
                const tile = root.host("tasks", size);
                root.check("the Tasks widget is made, " + size, tile.widget !== null);
                const rows = root.rows(tile);
                root.asked = null;
                if (size === "small") {
                    root.same("small: how many", root.named(tile, "tasksCount").text, "14");
                    tile.widget.openRequested();
                    root.same("small: a click opens the list", root.asked.kind, "tasks");
                } else {
                    root.check(size + ": the rows and the line of the others fit (" + rows.length + ")", rows.length > 1 && rows.length < 14 && rows[0].words === "Pay the rent" && rows.every(r => r.mapToItem(tile, 0, r.height).y <= tile.height));
                    rows[0].opened();
                    root.same(size + ": a task opens", root.asked, {kind: "task", subject: {task: rows[0].task, day: ""}});
                    root.named(tile, "tasksAdd").clicked();
                    root.same(size + ": + asks for a new one", root.asked, {kind: "task", subject: {task: 0, day: ""}});
                }
                tile.destroy();
            }
            return;
        case 3: {
            const rent = Tasks.ordered[0];
            Tasks.toggle(rent.id);
            root.same("done, it is the last one", [Tasks.ordered[Tasks.ordered.length - 1].text, Tasks.doneToday, Tasks.open.length], ["Pay the rent", 1, 13]);
            const call = Tasks.ordered.find(t => t.text === "Call Ewa");
            const e = editorComponent.createObject(stage, {edit: {kind: "task", subject: {task: call.id, day: ""}}});
            root.same("the editor has its words and its day", [root.named(e, "taskField").text, root.named(e, "taskDays").value], ["Call Ewa", Tasks.tomorrow]);
            e.destroy();
            const tile = root.host("calendar", "large");
            root.check("the Calendar widget is made, large", tile.widget !== null);
            tile.destroy();
            return;
        }
        case 5:
            root.end();
        }
    }

    function again(): void {
        root.same("a new session finds the tasks, done ones too", [Tasks.open.length, Tasks.doneToday], [13, 1]);
        root.end();
    }

    // ---- the agenda ----
    Process {
        id: accounts
        property int round: 0
        command: ["sh", "-c", "printf '{\"accounts\":[{\"id\":\"x\",\"read\":%s}]}' \"$2\" > \"$1.new\" && mv \"$1.new\" \"$1\"", "sh", Quickshell.env("ACCOUNTS"), String(accounts.round)]
    }
    Process {
        id: retitle
        command: ["sh", "-c", "echo Moved > \"$1\"; touch \"$1.partial\"", "sh", Quickshell.env("TITLE")]
    }
    function agenda(): void {
        switch (root.turn) {
        case 0:
            root.same("no account: nothing", [Agenda.present, Agenda.rest, Agenda.meeting], [false, [], null]);
            accounts.running = true;
            root.turn++;
            return;
        case 1:
            if (Agenda.rest.length === 0)
                return;
            root.same("today's events, without the refused one and the one that is over", Agenda.rest.map(e => e.id), ["c", "a"]);
            root.same("the day has the one that is over too", Agenda.on(Agenda.today).map(e => e.id), ["c", "b", "a"]);
            root.same("a meeting goes on, and one can join it", [Agenda.meeting.id, Agenda.joinable(Agenda.meeting)], ["a", true]);
            for (const size of ["small", "medium", "large"]) {
                const tile = root.host("calendar", size);
                root.check("the Calendar widget says today's events, " + size, tile.widget.Accessible.name.indexOf(size === "large" ? "Stand-up" : "Holiday") > 0);
                if (size === "large")
                    root.check("large: today's list is under the month", root.named(tile, "todayList").visible && root.named(tile, "eventJoin") !== null);
                root.asked = null;
                tile.widget.openRequested();
                root.same("Return opens today, " + size, root.asked, {kind: "day", subject: Agenda.today});
                tile.destroy();
            }
            {
                const day = editorComponent.createObject(stage, {edit: {kind: "day", subject: Agenda.today}});
                const add = root.named(day, "taskAdd");
                root.check("nothing is said to be missing", !root.named(day, "taskNote").visible && !Agenda.gapsOn(Agenda.today));
                add.text = "Bring the badge";
                add.accepted();
                day.destroy();
            }
            retitle.running = true;
            root.turn++;
            return;
        case 2:
            accounts.round = 1;
            accounts.running = true;
            root.turn++;
            return;
        case 3:
            if (Agenda.on(Agenda.today).find(e => e.id === "a").title !== "Moved")
                return;
            root.check("the accounts were read again: what is shown follows", true);
            {
                const day = editorComponent.createObject(stage, {edit: {kind: "day", subject: Agenda.today}});
                root.check("some events were left out: the day says so", root.named(day, "taskNote").visible && root.named(day, "taskNote").text === "Some events could not be read.");
                // (in the evening it says tomorrow too: on the last day of a month that is another month, of which nothing was left out)
                const other = Day.evening && Agenda.tomorrow.slice(0, 7) !== Agenda.today.slice(0, 7);
                root.check("and so does Your Day, once", Day.summary.split("Some events could not be read.").length === 2 && Day.summary.split("Nothing").length === (other ? 2 : 1) && (!other || Day.summary.indexOf("Nothing in the agenda tomorrow.") > 0));
                day.destroy();
            }
            root.same("a task added on a day has that day, before the tasks' file was read too", Tasks.on(Agenda.today).filter(t => t.done === 0).map(t => t.text), ["Bring the badge"]);
            root.turn++;
            return;
        case 5:
            root.end();
            return;
        default:
            root.turn++;
        }
    }

    // ---- the day in short ----
    Component {
        id: cardComponent
        FeedDay {
            width: 360
            active: true
        }
    }
    LazyLoader {
        id: search
        Search {
            ipcEnabled: false
        }
    }
    property var card: null
    property var wantedSettings: ({})
    Process {
        id: say
        command: ["sh", "-c", "mkdir -p \"$1\" && printf '%s' \"$2\" > \"$1/grassfield.json\"", "sh", Quickshell.env("GRASSFIELD_CONFIG_HOME"), JSON.stringify({schemaVersion: 1, day: root.wantedSettings})]
    }
    function wantSettings(day: var): void {
        root.wantedSettings = day;
        say.running = true;
    }
    function notices(): var {
        return Notifications.history.map(e => e.summary);
    }
    function day(): void {
        switch (root.turn) {
        case 0:
            root.same("nothing of the person's: no card", [Day.known, Day.shown, Day.summary], [false, false, "Nothing is planned today."]);
            root.card = cardComponent.createObject(stage);
            root.same("a card that is not there takes no room", [root.card.visible, root.card.height], [false, 0]);
            Tasks.add({text: "Pay the rent", day: Tasks.today, first: false});
            Tasks.add({text: "Someday", day: "", first: false});
            root.turn++;
            return;
        case 1:
            root.check("a task for today: the card is there", root.card.visible && root.card.height > 0);
            root.check("it says so (" + Day.summary + ")", Day.summary.indexOf("One task for today: Pay the rent.") === 0);
            root.same("the card has its row, with its box", root.rows(root.card).map(r => r.words), ["Pay the rent"]);
            Tasks.add({text: "Call Ewa", day: "2026-01-02", first: false});
            root.check("two, one late", Day.summary.indexOf("2 tasks for today, one of them late.") === 0);
            Tasks.toggle(Tasks.ordered.find(t => t.text === "Call Ewa").id);
            root.card.editorRequested.connect((kind, subject) => root.asked = {kind: kind, subject: subject});
            root.named(root.card, "dayOpen").clicked();
            root.same("Open the Day", root.asked, {kind: "day", subject: Day.today});
            root.named(root.card, "dayFold").clicked();
            root.check("folded: its name alone", Day.folded && !root.named(root.card, "daySummary").visible && root.rows(root.card).length === 0 && root.card.lastStop === root.card.firstStop);
            root.named(root.card, "dayFold").clicked();
            root.check("unfolded", !Day.folded && root.named(root.card, "daySummary").visible);
            root.check("no button for a model nobody found", !root.named(root.card, "dayWords").visible);
            root.same("no notice before it is asked for", root.notices(), []);
            accounts.running = true;
            root.turn++;
            return;
        case 2:
            if (Agenda.rest.length === 0)
                return;
            root.check("the agenda first (" + Day.summary + ")", Day.summary.indexOf("Stand-up is on until ") === 0 && Day.summary.indexOf("All day: Holiday.") > 0);
            root.check("the text has it all", ["Stand-up", "Holiday", "Over", "Pay the rent", "Someday"].every(w => Day.text().indexOf(w) > 0) && Day.text().indexOf("Refused") < 0);
            root.check("its first line is the day, without the hour", Day.text().split("\n")[0] === Qt.locale().toString(new Date(), Qt.locale().dateFormat(Locale.LongFormat)));
            // The hour of the notice is now; the event is told only when its own time comes.
            root.wantSettings({card: true, notice: true, at: Math.max(0, Day.minutes - 5), meetings: 10});
            root.turn++;
            return;
        case 3:
            // Ready once the settings were read: it looks at that moment, else at the next minute.
            Day.ready = Settings.dayNotice;
            if (root.notices().length === 0)
                return;
            root.same("the notice, once", root.notices(), ["Your Day"]);
            Day.look();
            root.same("not twice the same day", root.notices().length, 1);
            Day.remind(Object.assign({}, Agenda.meeting, {title: "Review"}), 10);
            Day.remind(Object.assign({}, Agenda.meeting, {title: "Lunch", link: ""}), 1);
            root.same("the reminders", root.notices().slice(0, 2), ["Lunch in one minute", "Review in 10 minutes"]);
            root.same("Join where there is something to join", Notifications.history.slice(0, 2).map(e => Notifications.isAlarm(e.key)), [false, true]);
            search.active = true;
            root.turn++;
            return;
        case 4:
            root.panel.show("");
            root.panel.setQuery("point du jour");
            root.check("Search finds it", root.panel.items.some(i => i.command === "sys.day"));
            root.panel.hide();
            root.panel.openDay();
            root.turn++;
            return;
        case 6: {
            const d = root.panel.detail;
            root.check("Search shows the day, and nothing that could send it", root.panel.open && d !== null && d.id === "day" && d.text.indexOf("Stand-up") > 0 && d.actions.map(a => a.id).join() === "copy");
            root.wantSettings({card: false, notice: false, at: 480, meetings: 0});
            root.turn++;
            return;
        }
        case 7:
            if (Day.shown)
                return;
            root.check("turned off in Settings: no card", !root.card.visible);
            root.end();
            return;
        default:
            root.turn++;
        }
    }
}
