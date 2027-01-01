pragma ComponentBehavior: Bound
import qs.platform
import qs.lib
import qs.notifications
import qs.search
import qs.widgets
import qs.services
import QtQuick
import Quickshell
import Grassfield.I18n
import Grassfield.Ui
import "Known.js" as Logic
import "../search/Steps.js" as StepsJs
import "../notifications/CountdownsLogic.js" as Hours
import "../notifications/Sanitizer.js" as Sanitizer
import "../services/TasksLogic.js" as Days
import "../widgets/Weather.js" as WeatherLogic
import "../widgets/WorldClockLogic.js" as Clocks

// What José answers and does by herself, without a model (Known.js reads the sentence; ADR-0127 D-1, docs/specs/jose.md section 11): timers, reminders, tasks, the closed list of Search
// (Steps.js), the day, the hour, sums, the weather. It holds nothing of its own: the services the rest of the shell uses do it. What was asked in words the rule read is done at once, and one
// button takes it back; what a model understood is still shown first (Say.qml, Q-81). Nothing of an answer goes to a model.
//
// An answer is a patch of the exchange (Jose.js): {lead, text, card, message, actions, away (it came over the internet), state}. `card`: null or
//   {type: "rows", rows: [{icon, title, detail, state ("", "doing", "done", "failed", "undone"), button: {id, text} or null}]}
//   {type: "timer", id} {type: "appearance"} {type: "scarf"} {type: "weather", …} {type: "day", day}
Scope {
    id: root

    // The window the panel opened over, and whether a text or a file is given: then a sentence is about it.
    property string front: ""
    property bool given: false

    // A part of an answer that comes after it.
    signal came(patch: var)
    // Search takes it from there, with these words.
    signal find(words: string)
    // The panel has nothing more to do: what was asked shows itself.
    signal left
    // What a button of hers asks, as a question that was read already.
    signal asks(asked: string, read: var)
    // What is asked needs a text, a file or a part of the screen.
    signal wanted(what: string)

    readonly property string locale: Qt.locale().name

    // ---- reading ----

    // A message is read and changed before it is sent: in her panel, wherever it was asked.
    function forPanel(text: string): bool {
        return root.read(text)?.what === "message";
    }

    function read(text: string): var {
        return Logic.read(text, {
            now: Date.now(),
            hours12: Countdowns.hours12,
            morning: Tokens.notificationCalmTomorrowHour,
            today: Tasks.today,
            locale: Qt.locale(),
            apps: StepWords.apps(),
            pages: StepWords.pages,
            windows: root.windows(),
            front: root.front,
            volume: Math.round(Audio.deviceVolume * 100),
            louder: 10,
            given: root.given,
            kept: Kept.items
        });
    }

    function windows(): var {
        const all = Compositor.toplevels ? Compositor.toplevels.values : [];
        return all.map(t => ({address: Compositor.addressOf(t), title: String(t.title ?? ""), app: String(t.appId ?? "")})).filter(w => w.address !== "");
    }

    // ---- answering: `answer` says what the panel shows at once, `go` then does it ----

    property var asked: null
    // What an undo takes back besides the steps: [{kind, id | level}].
    property var back: []
    property bool stepped: false
    // The rows of what is being done, and those of the steps, in their order.
    property var rows: []
    property var stepRows: []
    // Those of the last list that ran: what something else changed since does not go back.
    property var ranRows: []
    // The list may end before `Steps.run` gives back.
    property bool starting: false

    function forget(): void {
        root.asked = null;
        root.back = [];
        root.stepped = false;
        root.rows = [];
        root.stepRows = [];
        forecast.drop();
        keysLoader.active = false;
    }

    // null: nothing to say to it here, a model may.
    function answer(r: var): var {
        root.forget();
        const e = root.first(r);
        if (e === null)
            return null;
        root.asked = r;
        return Object.assign({lead: "", text: "", card: null, message: "", actions: [], away: false, state: "done"}, e);
    }

    function first(r: var): var {
        switch (r.what) {
        case "do":
            return root.toDo(r.items);
        case "time":
            return root.time(r.place);
        case "date":
            return root.date(r.day, r.until);
        case "sum":
            return {lead: r.text, text: r.asked};
        case "weather":
            return {state: "waiting", away: true, message: qsTranslate("Known", "Asking for the weather…")};
        case "day":
            return root.day(r.day);
        case "next":
            return root.nextEvent();
        case "missed":
            return root.missed();
        case "latest":
            return root.latest();
        case "playing":
            return root.playing();
        case "hours":
            return root.hours();
        case "keys":
            return {state: "waiting", message: qsTranslate("Known", "Looking at the shortcuts…")};
        case "call":
            return root.call();
        case "message":
            return {state: "waiting", message: qsTranslate("Known", "Looking in your contacts…")};
        case "find":
            return {lead: qsTranslate("Known", "Search is looking for it"), text: r.words};
        case "show":
            return root.show(r.page);
        case "give":
            return root.give(r.want);
        case "scarf":
            return root.scarf(r.color);
        case "keep":
            return root.keeps(r.text);
        case "kept":
            return root.kept();
        case "recall":
            return root.recall(r.ids);
        case "forget":
            return root.forgets(r);
        case "cannot":
            return root.cannot(r.why);
        }
        return null;
    }

    function go(): void {
        const r = root.asked;
        if (r === null)
            return;
        switch (r.what) {
        case "do":
            root.does(r.items);
            return;
        case "weather":
            forecast.ask(r.place);
            return;
        case "day":
            Agenda.ask(r.day.slice(0, 7));
            return;
        case "next":
            if (r.join && root.joinable !== null)
                Agenda.join(root.joinable);
            return;
        case "keys":
            keysLoader.active = true;
            return;
        case "call":
            Connect.people(r.to, found => root.people(r, found));
            return;
        case "message":
            Connect.contacts(r.to, found => root.readers(r, found));
            return;
        case "find":
            root.find(r.words);
            return;
        case "show":
            SettingsApp.openSection(r.page + "+jose");
            root.left();
            return;
        }
    }

    // ---- doing ----

    readonly property var icons: ({appearance: "appearance", volume: "volume-3", mute: "volume-mute", media: "music-note", calm: "moon", nightlight: "sun", open: "apps", settings: "gear", place: "arrange",
            arrange: "arrange", minimize: "minimize-glyph", folder: "folder", memo: "document", capture: "capture-screen"})

    function rowOf(icon: string, title: string, detail: string): var {
        return {icon: icon, title: title, detail: detail, state: "doing", button: null};
    }

    function rowFor(item: var): var {
        switch (item.do) {
        case "timer":
            return root.rowOf("clock", Countdowns.titleOf("timer", item.label), qsTranslate("Known", "%1, until %2", "how long a timer lasts, and its hour").arg(Countdowns.lengthText(item.ms)).arg(Countdowns.hourText(Date.now() + item.ms)));
        case "reminder":
            return root.rowOf("bell", Countdowns.titleOf("reminder", item.label), root.capital(Countdowns.hourText(item.at)));
        case "task":
            return root.rowOf("tasks", item.text, Tasks.askedText(item) || qsTranslate("Known", "In your tasks"));
        case "stop":
            return root.rowOf("clock", qsTranslate("Known", "Stop the Timer"), "");
        case "wait":
            return root.rowOf("clock", qsTranslate("Known", "Pause the Timer"), "");
        case "resume":
            return root.rowOf("clock", qsTranslate("Known", "Resume the Timer"), "");
        case "light":
            return root.rowOf("sun", item.to !== undefined ? qsTranslate("Known", "Set Brightness to %1%").arg(item.to) : item.by > 0 ? qsTranslate("Known", "Brighter") : qsTranslate("Known", "Dimmer"), "");
        case "web":
            return root.rowOf("globe", qsTranslate("Known", "Open %1", "an address of the web").arg(item.url.replace(/^https?:\/\//i, "")), "");
        }
        return root.rowOf(root.icons[item.step.action] ?? "wrench", StepWords.describe(item.step), "");
    }

    function toDo(items: var): var {
        root.rows = items.map(root.rowFor);
        return {lead: "", card: {type: "rows", rows: root.rows}};
    }

    function mark(at: int, state: string, detail: string): void {
        const rows = root.rows.slice();
        rows[at] = Object.assign({}, rows[at], {state: state}, detail !== "" ? {detail: detail} : {});
        root.rows = rows;
    }

    function does(items: var): void {
        const steps = [];
        const at = [];
        items.forEach((item, i) => {
            if (item.do === "step") {
                steps.push(item.step);
                at.push(i);
            } else {
                const why = root.one(item);
                root.mark(i, why === "" ? "done" : "failed", why);
            }
        });
        // A step that cannot run now says why, and the others run.
        const why = Steps.obstacles(steps);
        const run = [], waits = [];
        steps.forEach((step, i) => {
            if (why[i] !== "") {
                root.mark(at[i], "failed", root.missing[why[i]]);
                return;
            }
            run.push(step);
            waits.push(at[i]);
        });
        // At once: what follows it is listened to from here on.
        root.stepRows = waits;
        root.starting = true;
        if (run.length > 0 && !Steps.run(run))
            root.stepRows.forEach(i => root.mark(i, "failed", ""));
        root.starting = false;
        if (root.rows.every(row => row.state !== "doing"))
            root.tell();
        else
            root.came({card: {type: "rows", rows: root.rows}});
    }

    readonly property var missing: ({
            app: qsTranslate("Known", "This app is not installed"),
            window: qsTranslate("Known", "It has no open window"),
            computer: qsTranslate("Known", "Not possible on this computer now")
        })

    // One thing that is not of the closed list: "" when it is done, else why not.
    function one(item: var): string {
        if (SessionState.refuses("jose"))
            return qsTranslate("Known", "The screen is locked");
        switch (item.do) {
        case "timer":
        case "reminder":
            if (!Countdowns.add(item.do === "timer" ? {kind: "timer", ms: item.ms, label: item.label} : {kind: "reminder", at: item.at, label: item.label}))
                return qsTranslate("Known", "The list is full: delete one first");
            root.back = root.back.concat([{kind: "countdown", id: Math.max(...Countdowns.items.map(i => i.id))}]);
            return "";
        case "task":
            if (!Tasks.add({text: item.text, day: item.day, first: item.first}))
                return qsTranslate("Known", "The list is full: finish one first");
            if (Tasks.loaded)
                root.back = root.back.concat([{kind: "task", id: Math.max(...Tasks.items.map(i => i.id))}]);
            return "";
        case "stop":
            const timers = Countdowns.items.filter(i => i.kind === "timer");
            if (timers.length === 0)
                return qsTranslate("Known", "No timer is running");
            Countdowns.remove(timers[timers.length - 1].id);
            return "";
        case "wait":
        case "resume":
            const wait = item.do === "wait";
            const held = Countdowns.items.find(i => i.kind === "timer" && Hours.isPaused(i) !== wait);
            if (!held)
                return wait ? qsTranslate("Known", "No timer is running") : qsTranslate("Known", "No timer is paused");
            Countdowns.hold(held.id, wait);
            root.back = root.back.concat([{kind: "hold", id: held.id, wait: !wait}]);
            return "";
        case "light":
            if (!Brightness.available)
                return qsTranslate("Known", "This display does not let its brightness be set");
            const before = Brightness.level;
            if (!(item.to !== undefined ? Brightness.setLevel(item.to / 100) : Brightness.setLevel(Math.max(0, Math.min(1, before + item.by * Tokens.joseLightStep)))))
                return qsTranslate("Known", "Not possible on this computer now");
            root.back = root.back.concat([{kind: "light", level: before}]);
            return "";
        case "web":
            Apps.openDetached(["xdg-open", item.url]);
            return "";
        }
        return qsTranslate("Known", "Not possible on this computer now");
    }

    Connections {
        target: Steps
        enabled: root.asked?.what === "do" && root.stepRows.length > 0

        function onEnded(results: var): void {
            if (results.length !== root.stepRows.length)
                return;
            results.forEach((r, i) => root.mark(root.stepRows[i], r.done ? "done" : "failed", r.done ? "" : root.missing.computer));
            root.stepped = Steps.undoable.length > 0;
            root.ranRows = root.stepRows;
            root.stepRows = [];
            if (!root.starting)
                root.tell();
        }
    }

    readonly property bool undoes: root.stepped || root.back.length > 0

    // Everything was tried: what is said of it, and the way back.
    function tell(): void {
        const items = root.asked.items;
        const rows = root.rows;
        const failed = rows.filter(r => r.state === "failed").length;
        const only = items.length === 1 ? items[0] : null;
        const patch = {card: {type: "rows", rows: rows}, message: "", actions: root.undoes ? [{id: "undo", text: items.length > 1 ? qsTranslate("Known", "Undo All") : qsTranslate("Known", "Undo")}] : []};
        if (failed === rows.length)
            patch.lead = qsTranslate("Known", "That could not be done");
        else if (failed > 0)
            patch.lead = qsTranslate("Known", "Done, but not all of it");
        else if (only === null)
            patch.lead = qsTranslate("Known", "%n things done", "", items.length);
        else if (only.do === "timer")
            Object.assign(patch, {lead: only.label !== "" ? only.label : qsTranslate("Known", "It is running"), card: {type: "timer", id: root.back[0]?.id ?? 0}});
        else if (only.do === "wait" || only.do === "resume")
            Object.assign(patch, {lead: only.do === "wait" ? qsTranslate("Known", "The timer is paused") : qsTranslate("Known", "It is running"), card: {type: "timer", id: root.back[0]?.id ?? 0}});
        else if (only.do === "reminder")
            Object.assign(patch, {lead: qsTranslate("Known", "You will be reminded"), text: only.event === true ? qsTranslate("Known", "José only reads your calendars: this is a reminder, not an event in them.") : ""});
        else if (only.do === "task")
            patch.lead = qsTranslate("Known", "It is in your tasks");
        else if (only.step?.action === "appearance")
            Object.assign(patch, {lead: rows[0].title, card: {type: "appearance"}});
        else if (only.step?.action === "memo")
            patch.lead = qsTranslate("Known", "It is in your memos");
        else
            patch.lead = qsTranslate("Known", "It is done");
        root.came(patch);
        // An app, a window, a folder, Settings, a capture or a page shows itself: the panel gives its place.
        if (failed === 0 && items.some(i => i.do === "web" || i.do === "step" && StepsJs.SHOWN.includes(i.step.action)))
            root.left();
    }

    function undo(): void {
        if (!root.undoes || SessionState.refuses("jose"))
            return;
        const steps = !root.stepped || Steps.undo();
        root.stepped = false;
        for (const b of root.back.slice().reverse()) {
            if (b.kind === "countdown")
                Countdowns.remove(b.id);
            else if (b.kind === "hold")
                Countdowns.hold(b.id, b.wait);
            else if (b.kind === "task")
                Tasks.remove(b.id);
            else if (b.kind === "scarf")
                Settings.setJoseScarf(b.color);
            else if (b.kind === "keep")
                Kept.remove([b.id]);
            else if (b.kind === "forget")
                Kept.restore(b.items);
            else
                Brightness.setLevel(b.level);
        }
        root.back = [];
        if (root.rows.length === 0) {
            root.came({lead: qsTranslate("Known", "As it was before"), text: "", card: root.asked.what === "scarf" ? {type: "scarf"} : null, actions: []});
            return;
        }
        root.rows = root.rows.map((r, i) => r.state === "done" && (steps || !root.ranRows.includes(i)) ? Object.assign({}, r, {state: "undone"}) : r);
        root.came({lead: steps ? qsTranslate("Known", "As it was before") : qsTranslate("Known", "Something else changed it since"), text: "", card: {type: "rows", rows: root.rows}, actions: []});
    }

    // ---- her headscarf ----

    readonly property var undoButton: ({id: "undo", text: qsTranslate("Known", "Undo")})

    function scarf(color: string): var {
        const before = Settings.joseScarf;
        if (color === "")
            return {lead: qsTranslate("Known", "Her headscarf"), text: qsTranslate("Known", "In six colours."), card: {type: "scarf"}};
        if (color !== before) {
            root.back = [{kind: "scarf", color: before}];
            Settings.setJoseScarf(color);
        }
        return {lead: qsTranslate("Known", "A new headscarf"), card: {type: "scarf"}, actions: color !== before ? [root.undoButton] : []};
    }

    // ---- what she keeps (Kept.qml) ----

    readonly property string keptCount: Kept.items.length === 1 ? qsTranslate("Known", "One thing you told José") : qsTranslate("Known", "%n things you told José", "", Kept.items.length)

    function keeps(text: string): var {
        if (Kept.secret(text))
            return {lead: qsTranslate("Known", "A secret is not for José"), text: qsTranslate("Known", "What she keeps is not encrypted. A password, a code or a card number belongs in a password manager.")};
        const item = Kept.add(text);
        if (item === null)
            return {lead: qsTranslate("Known", "Not kept"), text: Kept.full ? qsTranslate("Known", "The list is full: forget something first.") : ""};
        root.back = [{kind: "keep", id: item.id}];
        return {lead: qsTranslate("Known", "It is kept"), text: item.text, actions: [root.undoButton, {id: "settings:jose#kept", text: qsTranslate("Known", "All She Keeps")}]};
    }

    readonly property var keptItems: Kept.items

    // One of them by its number, or "all".
    function forgetKept(which: string): void {
        Kept.remove(Kept.items.filter(i => which === "all" || i.id === Number(which)).map(i => i.id));
    }

    function along(question: string): var {
        return Kept.along(question);
    }

    function keptRow(item: var): var {
        return {icon: "pin", title: item.text, detail: Qt.locale().toString(new Date(item.at), new Date(item.at).getFullYear() === new Date().getFullYear() ? "d MMMM" : "d MMMM yyyy"), state: "",
            button: {id: "forgetOne:" + item.id, text: qsTranslate("Known", "Forget")}};
    }

    function kept(): var {
        const items = Kept.items;
        if (items.length === 0)
            return {lead: qsTranslate("Known", "Nothing yet"), text: qsTranslate("Known", "José keeps only what you tell her to: “remember that my sister is called Awa”.")};
        return {lead: root.keptCount, text: "", card: {type: "rows", rows: items.slice(0, Tokens.joseRows).map(root.keptRow)},
            actions: [{id: "settings:jose#kept", text: items.length > Tokens.joseRows ? qsTranslate("Known", "All She Keeps") : qsTranslate("Known", "Show in Settings")}]};
    }

    function recall(ids: var): var {
        const items = Kept.items.filter(i => ids.includes(i.id));
        if (items.length === 0)
            return null;
        return items.length === 1 ? {lead: items[0].text, text: qsTranslate("Known", "You told José on %1.", "a date").arg(root.keptRow(items[0]).detail)}
            : {lead: qsTranslate("Known", "You told José"), card: {type: "rows", rows: items.map(root.keptRow)}};
    }

    function forgets(r: var): var {
        const items = r.last ? Kept.items.slice(0, 1) : r.all ? [] : Kept.holding(r.words);
        if (Kept.items.length === 0 || !r.all && items.length === 0)
            return {lead: qsTranslate("Known", "Nothing like that is kept"), text: "", actions: Kept.items.length > 0 ? [{id: "settings:jose#kept", text: qsTranslate("Known", "All She Keeps")}] : []};
        if (r.all)
            return {lead: qsTranslate("Known", "Forget all of it?"), text: root.keptCount, actions: [{id: "forgetAll", text: qsTranslate("Known", "Forget Everything")}]};
        if (items.length > 1)
            return {lead: qsTranslate("Known", "Which one?"), card: {type: "rows", rows: items.slice(0, Tokens.joseRows).map(root.keptRow)}};
        return root.forgotten(items);
    }

    function forgotten(items: var): var {
        Kept.remove(items.map(i => i.id));
        root.back = [{kind: "forget", items: items}];
        return {lead: qsTranslate("Known", "It is forgotten"), text: items.length === 1 ? items[0].text : "", card: null, actions: [root.undoButton]};
    }

    // ---- the hour and the date ----

    function capital(text: string): string {
        return text.charAt(0).toLocaleUpperCase(Qt.locale()) + text.slice(1);
    }

    function time(place: string): var {
        if (place === "")
            return {lead: qsTranslate("Known", "It is %1", "an hour").arg(Appearance.timeText(new Date())), text: root.capital(Qt.locale().toString(new Date(), "dddd d MMMM"))};
        const found = TimeZones.lookup(place, root.locale);
        const there = found.id ? TimeZones.now(found.id, root.locale) : null;
        if (there === null || !there.valid)
            return null;
        const home = TimeZones.now(DayPhase.zone !== "" ? TimeZones.normalizeId(DayPhase.zone) : "UTC", root.locale);
        const city = found.kind === "country" ? found.country : there.cityLocal || there.city;
        const far = Clocks.distance(there.offsetSeconds, home.offsetSeconds);
        const day = Clocks.dayDelta(there, home);
        const gap = Countdowns.lengthText(Math.abs(far.minutes) * 60000);
        return {
            lead: qsTranslate("Known", "%1 in %2", "an hour; a city or a country").arg(Appearance.timeText(new Date(2001, 0, 1, there.hour, there.minute))).arg(city),
            text: [day > 0 ? qsTranslate("Known", "It is tomorrow there already.") : day < 0 ? qsTranslate("Known", "It is still yesterday there.") : "",
                far.minutes === 0 ? qsTranslate("Known", "The same hour as here.") : far.minutes > 0 ? qsTranslate("Known", "%1 ahead of here.", "a length, as 8 h").arg(gap) : qsTranslate("Known", "%1 behind here.", "a length, as 8 h").arg(gap)].filter(t => t !== "").join(" ")
        };
    }

    function date(day: string, until: bool): var {
        const d = Days.dateOf(day);
        const whole = root.capital(Qt.locale().toString(d, "dddd d MMMM yyyy"));
        const away = Days.between(Tasks.today, day);
        if (day === Tasks.today && !until)
            return {lead: whole, text: ""};
        const far = away === 0 ? qsTranslate("Known", "It is today") : away === 1 ? qsTranslate("Known", "It is tomorrow") : qsTranslate("Known", "In %n days", "", away);
        return until ? {lead: far, text: whole} : {lead: whole, text: far};
    }

    // ---- the weather ----

    readonly property bool fahrenheit: Day.fahrenheit
    function degrees(value: var): string {
        return WeatherLogic.tempText(WeatherLogic.pick(value, root.fahrenheit));
    }

    Forecast {
        id: forecast
        onCame: (place, report, why) => {
            if (root.asked?.what !== "weather")
                return;
            if (report === null) {
                root.came({state: "failed", message: why === "offline" ? qsTranslate("Known", "This computer is not connected to the internet.") : why === "place" ? qsTranslate("Known", "The weather service does not know this place.")
                        : qsTranslate("Known", "The weather service did not answer."), actions: [{id: "again", text: qsTranslate("Known", "Try Again")}]});
                return;
            }
            root.came(root.weather(place, report));
        }
    }

    function weather(place: string, report: var): var {
        const today = Tasks.today;
        let day = root.asked.day;
        if (root.asked.weekend && [0, 6].indexOf(Days.dateOf(today).getDay()) < 0)
            day = Days.dayNamed("saturday", today);
        const away = Days.between(today, day);
        const named = d => root.capital(Tasks.dayText(d));
        const next = report.days.map(d => ({title: named(d.date), symbol: WeatherLogic.condition(d.code, false).symbol, name: WeatherLogic.conditionName(WeatherLogic.condition(d.code, false).key, false),
                high: d.high ? root.degrees(d.high) : "", low: d.low ? root.degrees(d.low) : "", on: d.date === day}));
        const card = {type: "weather", place: place, now: null, hours: [], days: next};
        if (away <= 0) {
            const now = WeatherLogic.condition(report.current.code, report.current.night);
            const name = WeatherLogic.conditionName(now.key, report.current.night);
            card.now = {symbol: now.symbol, temp: root.degrees({c: report.current.tempC, f: report.current.tempF}), name: name,
                range: report.high && report.low ? qsTranslate("Known", "%1 to %2", "the lowest and the highest temperature of a day").arg(root.degrees(report.low)).arg(root.degrees(report.high)) : ""};
            card.hours = report.hours.slice(0, 5).map(h => ({text: Appearance.timeText(new Date(2001, 0, 1, Math.floor(h.minutes / 60), h.minutes % 60)), temp: root.degrees({c: h.tempC, f: h.tempF}),
                    symbol: WeatherLogic.condition(h.code, h.night).symbol}));
            const wet = report.hours.slice(0, 5).find(h => root.wet(h.code));
            const rains = root.wet(report.current.code);
            return {state: "done", message: "", card: card, text: "",
                lead: !rains && wet !== undefined ? qsTranslate("Known", "%1 around %2", "a kind of weather, as Rain; an hour").arg(WeatherLogic.conditionName(WeatherLogic.condition(wet.code, false).key, false)).arg(Appearance.timeText(new Date(2001, 0, 1, Math.floor(wet.minutes / 60), 0))) : name};
        }
        const wanted = report.days.find(d => d.date === day);
        if (wanted === undefined)
            return {state: "done", message: "", card: card, lead: qsTranslate("Known", "Too far ahead"), text: qsTranslate("Known", "The weather service tells today and the two days after it.")};
        const c = WeatherLogic.condition(wanted.code, false);
        return {state: "done", message: "", card: card, text: "", lead: qsTranslate("Known", "%1: %2", "a day; its weather").arg(named(day)).arg(WeatherLogic.conditionName(c.key, false).toLocaleLowerCase(Qt.locale()))};
    }
    function wet(code: int): bool {
        return ["drizzle", "freezingDrizzle", "rain", "heavyRain", "freezingRain", "sleet", "snow", "heavySnow", "blizzard", "thunderstorms"].includes(WeatherLogic.condition(code, false).key);
    }

    // ---- the day ----

    Connections {
        target: Agenda

        // The month that was asked for came.
        function onMonthsChanged(): void {
            if (root.asked?.what === "day")
                root.came(root.day(root.asked.day));
            else if (root.asked?.what === "next")
                root.came(root.nextEvent());
        }
    }

    property var holds: null
    function day(day: string): var {
        const events = Agenda.on(day);
        const timed = events.filter(e => !e.allDay);
        const tasks = day === Tasks.today ? Tasks.pressing : Tasks.on(day);
        const here = day === Tasks.today;
        const coming = here ? timed.filter(e => e.end > Date.now()) : timed;
        const parts = [];
        if (!Agenda.present)
            parts.push(qsTranslate("Known", "No calendar is connected: these are your tasks."));
        else if (Agenda.gapsOn(day))
            parts.push(qsTranslate("Known", "Some events could not be read."));
        if (tasks.length > 0)
            parts.push(tasks.length === 1 ? qsTranslate("Known", "One task.") : qsTranslate("Known", "%n tasks, the first: %1.", "", tasks.length).arg(tasks[0].text));
        const gap = Logic.longestGap(coming, here ? Date.now() : 0, day);
        const lead = events.length === 0 ? (Agenda.present ? (here ? qsTranslate("Known", "Nothing is planned today") : qsTranslate("Known", "Nothing is planned that day")) : root.capital(Tasks.dayText(day)))
            : coming.length === 0 ? (timed.length === 0 ? Agenda.titleOf(events[0]) : qsTranslate("Known", "Nothing more today"))
            : gap !== null ? qsTranslate("Known", "Free from %1 to %2", "two hours").arg(Appearance.timeText(new Date(gap.from))).arg(Appearance.timeText(new Date(gap.to)))
            : coming.length === 1 ? Agenda.titleOf(coming[0]) : qsTranslate("Known", "%n events", "", coming.length);
        // The first task of the day has its place in the longest time that is free: a reminder there, at a press.
        const first = tasks.find(t => Days.isOpen(t) && !Countdowns.items.some(i => i.label === t.text)) ?? null;
        root.holds = gap === null || first === null ? null : {at: gap.from, label: first.text, asked: qsTranslate("Known", "%1 at %2", "a task, an hour").arg(first.text).arg(Appearance.timeText(new Date(gap.from)))};
        const hold = root.holds === null ? [] : [{id: "hold", text: root.holds.asked.length <= Tokens.joseButtonChars ? root.holds.asked : qsTranslate("Known", "A Reminder at %1", "an hour").arg(Appearance.timeText(new Date(gap.from)))}];
        return {lead: lead, text: parts.join(" "), card: events.length > 0 || tasks.length > 0 ? {type: "day", day: day} : null, actions: Agenda.present ? hold : [{id: "settings:agenda", text: qsTranslate("Known", "Connect a Calendar…")}]};
    }

    property var joinable: null
    function nextEvent(): var {
        const e = Agenda.meeting ?? Agenda.next;
        root.joinable = e !== null && e.link !== "" && Agenda.joinable(e) ? e : null;
        if (!Agenda.present)
            return {lead: qsTranslate("Known", "No calendar is connected"), actions: [{id: "settings:agenda", text: qsTranslate("Known", "Connect a Calendar…")}]};
        if (e === null)
            return {lead: qsTranslate("Known", "Nothing today or tomorrow"), text: ""};
        const today = Days.dayOf(new Date(e.start)) === Tasks.today;
        return {lead: Agenda.titleOf(e), text: [today ? "" : qsTranslate("Known", "Tomorrow"), Agenda.hoursText(e), e.place].filter(t => t !== "").join(", "), actions: root.joinable !== null ? [{id: "join", text: qsTranslate("Known", "Join", "a meeting")}] : []};
    }

    // ---- what came ----

    // A notification in a row, as the Feed shows it: with its app's name alone when its words are not to show (Settings), and a button when it leads somewhere.
    function notice(e: var, hour: bool): var {
        const title = Notifications.summaryFor(e.summary, e.appName) || e.appName;
        const body = Notifications.previewShown(e.appName) ? Sanitizer.plain(e.body ?? "").replace(/\s+/g, " ").trim() : Notifications.bodyFor("", e.appName);
        return {icon: "message", app: e.desktop, picture: e.appIcon, title: title, detail: [hour ? Countdowns.hourText(e.time) : title === e.appName ? "" : e.appName, body].filter(t => t !== "").join(" \u00b7 "), state: "",
            button: Notifications.opens(e.key) ? {id: "notice:" + e.key, text: qsTranslate("Known", "Open")} : null};
    }

    // Each by itself while they fit, else by app.
    function missed(): var {
        const entries = Notifications.history.filter(e => Notifications.missed[e.key] === true);
        if (entries.length === 0)
            return {lead: qsTranslate("Known", "You missed nothing")};
        const apps = [];
        for (const e of entries) {
            const at = apps.find(a => a.name === e.appName);
            if (at !== undefined)
                at.entries.push(e);
            else
                apps.push({name: e.appName, entries: [e]});
        }
        const several = a => ({icon: "message", app: a.entries[0].desktop, picture: a.entries[0].appIcon, title: qsTranslate("Known", "%1 (%2)", "an app, how many notifications it sent").arg(a.name).arg(a.entries.length),
                detail: Notifications.previewShown(a.name) ? a.entries.slice(0, 2).map(e => e.summary).filter(t => t !== "").join(", ") : "", state: "", button: null});
        return {
            lead: entries.length === 1 ? qsTranslate("Known", "One notification") : qsTranslate("Known", "%n notifications", "", entries.length),
            text: Notifications.calm ? qsTranslate("Known", "Calm is on: they came without a sound.") : "",
            card: {type: "rows", rows: entries.length <= Tokens.joseRows ? entries.map(e => root.notice(e, false)) : apps.slice(0, Tokens.joseRows).map(a => a.entries.length > 1 ? several(a) : root.notice(a.entries[0], false))},
            actions: [{id: "feed", text: qsTranslate("Known", "Open The Feed")}]
        };
    }

    function latest(): var {
        const entries = Notifications.history.slice(0, Tokens.joseRows);
        if (entries.length === 0)
            return {lead: qsTranslate("Known", "Nothing came lately")};
        return {lead: qsTranslate("Known", "The latest"), actions: [{id: "feed", text: qsTranslate("Known", "Open The Feed")}], card: {type: "rows", rows: entries.map(e => root.notice(e, true))}};
    }

    function playing(): var {
        if (!Media.available || Media.title === "")
            return {lead: qsTranslate("Known", "Nothing is playing"), text: qsTranslate("Known", "José knows a song when an app of this computer plays it.")};
        return {lead: Media.title, text: Media.artist};
    }

    // ---- timers and reminders ----

    function hours(): var {
        const items = Countdowns.items;
        if (items.length === 0)
            return {lead: qsTranslate("Known", "No timer and no reminder"), card: null};
        return {lead: items.length === 1 ? Countdowns.titleOf(items[0].kind, items[0].label) : qsTranslate("Known", "%n timers and reminders", "", items.length), card: {type: "rows", rows: items.slice(0, Tokens.joseRows).map(i => ({icon: i.kind === "timer" ? "clock" : "bell", title: Countdowns.titleOf(i.kind, i.label),
                        detail: Hours.isPaused(i) ? qsTranslate("Known", "Paused") : root.capital(Countdowns.hourText(i.ends)), state: "", button: {id: "remove:" + i.id, text: qsTranslate("Known", "Delete")}}))}};
    }

    // ---- the shortcuts ----

    Loader {
        id: keysLoader
        active: false
        sourceComponent: SessionKeys {
            onAnsweredChanged: if (answered)
                root.keys(list)
        }
    }

    function keys(list: var): void {
        if (root.asked?.what !== "keys")
            return;
        const all = Bindings.rows(list, "", t => qsTranslate("Bindings", t), k => MenuShortcut.label(k, Appearance.shortcutStyle));
        const found = SearchIndex.match(all.map(r => ({row: r, title: r.title, keywords: [r.group]})), Logic.subject(root.asked.words)).filter(h => !h.typo).slice(0, Tokens.joseRows);
        keysLoader.active = false;
        if (found.length === 0) {
            root.came({state: "done", lead: qsTranslate("Known", "No shortcut has these words"), text: "", message: "", actions: [{id: "shortcuts", text: qsTranslate("Known", "All Shortcuts")}]});
            return;
        }
        const best = found[0].entry.row;
        root.came({state: "done", lead: best.keys.join(", "), text: best.title, message: "", actions: [{id: "shortcuts", text: qsTranslate("Known", "All Shortcuts")}],
            card: found.length > 1 ? {type: "rows", rows: found.slice(1).map(h => ({icon: "keyboard", title: h.entry.row.title, detail: h.entry.row.keys.join(", "), state: "", button: null}))} : null});
    }

    // ---- a call ----

    property var found: []
    function call(): var {
        root.found = [];
        return Connect.callers.length === 0 ? {lead: qsTranslate("Known", "No phone is connected"), text: qsTranslate("Known", "A phone connected to this computer places the call."), actions: [{id: "settings:connect", text: qsTranslate("Known", "Connect a Phone…")}]}
            : {state: "waiting", message: qsTranslate("Known", "Looking in your contacts…")};
    }
    function people(r: var, found: var): void {
        if (root.asked !== r || Connect.callers.length === 0)
            return;
        root.found = found;
        root.came(found.length === 0 ? {state: "done", lead: qsTranslate("Known", "Nobody has this name"), text: r.to, message: ""}
            : {state: "done", message: "", lead: qsTranslate("Known", "Call %1?", "a person").arg(found[0].name), card: {type: "rows", rows: found.map((p, i) => ({icon: "phone", title: p.name, detail: p.number, state: "", button: {id: "call:" + i, text: qsTranslate("Known", "Call")}}))}});
    }

    // ---- a message: she prepares it, and the button of its card sends it (Letter.qml) ----

    function readers(r: var, answer: var): void {
        if (root.asked !== r)
            return;
        root.found = Logic.named(answer.people, r.to);
        if (answer.phones === 0)
            root.came({state: "done", message: "", lead: qsTranslate("Known", "No phone sends messages from here"), text: qsTranslate("Known", "A phone connected to this computer sends them, once you let it."), actions: [{id: "settings:connect", text: qsTranslate("Known", "Connect a Phone…")}]});
        else if (root.found.length === 0)
            root.came({state: "done", message: "", lead: qsTranslate("Known", "Nobody has this name"), text: r.to});
        else if (root.found.length === 1)
            root.letter(root.found[0]);
        else
            root.came({state: "done", message: "", lead: qsTranslate("Known", "Who is it for?"), card: {type: "rows", rows: root.found.map((p, i) => ({icon: "person", title: p.name, detail: qsTranslate("Known", "%1, by “%2”", "a number; the phone that sends the message").arg(p.number).arg(p.phone), state: "", button: {id: "write:" + i, text: qsTranslate("Known", "Write")}}))}});
    }
    function letter(p: var): void {
        root.came({state: "done", message: "", lead: qsTranslate("Known", "A message to %1", "a person").arg(p.name), card: {type: "message", id: Letter.write(p, root.asked.text), name: p.name, number: p.number}});
    }

    // ---- where a setting is, what has to be given, what she cannot do ----

    function show(page: string): var {
        const p = StepWords.pages.find(x => x.id === page);
        if (p === undefined)
            return null;
        const parent = StepWords.pages.find(x => x.id === p.parent);
        return {lead: p.title, text: qsTranslate("Known", "In Settings, %1.", "where a setting is, as Accessibility › Display").arg([parent?.title, p.title].filter(t => t).join(" › ")), actions: [{id: "settings:" + page, text: qsTranslate("Known", "Show Me Again")}]};
    }

    function give(want: string): var {
        const words = {
            file: [qsTranslate("Known", "Which file?"), qsTranslate("Known", "Drop it on José’s symbol in the menu bar, or choose it.")],
            screen: [qsTranslate("Known", "Which part of the screen?"), qsTranslate("Known", "Draw around it: José reads only that part.")],
            selection: [qsTranslate("Known", "Which text?"), qsTranslate("Known", "Select it in its window, then ask again.")]
        }[want];
        return {lead: words[0], text: words[1], actions: want === "selection" ? [] : [{id: "give:" + want, text: want === "file" ? qsTranslate("Known", "Choose a File…") : qsTranslate("Known", "Draw Around It…")}]};
    }

    function cannot(why: string): var {
        const words = {
            song: [qsTranslate("Known", "The music stays yours to choose"), qsTranslate("Known", "José plays, pauses and skips what an app is playing. She does not look for a song.")],
            event: [qsTranslate("Known", "Your calendars are only read"), qsTranslate("Known", "José does not change an event. She can remind you of something.")],
            power: [qsTranslate("Known", "That one is yours to press"), qsTranslate("Known", "José never turns this computer off.")],
            trash: [qsTranslate("Known", "That one is yours to press"), qsTranslate("Known", "José never deletes anything.")],
            forGood: [qsTranslate("Known", "José never deletes anything"), qsTranslate("Known", "She can find it for you, and the rest is yours.")],
            close: [qsTranslate("Known", "José does not close windows"), qsTranslate("Known", "Something in them may not be saved. She can put them away.")],
            lock: [qsTranslate("Known", "That one is yours to press"), ""],
            stopwatch: [qsTranslate("Known", "There is no stopwatch here"), qsTranslate("Known", "José has timers: say how long.")],
            home: [qsTranslate("Known", "José knows nothing of the house"), qsTranslate("Known", "No lamp, no heating and no shutter goes through this computer.")],
            buy: [qsTranslate("Known", "José orders and books nothing"), qsTranslate("Known", "She can remind you to do it.")]
        }[why];
        const button = {
            power: {id: "power", text: qsTranslate("Known", "Shut Down…")},
            trash: {id: "trash", text: qsTranslate("Known", "Open the Trash")},
            lock: {id: "lock", text: qsTranslate("Known", "Lock the Screen")}
        }[why];
        return words === undefined ? null : {lead: words[0], text: words[1], actions: button !== undefined ? [button] : []};
    }

    // ---- the buttons ----

    // A button of the answer: whether it was one of these.
    function press(id: string): bool {
        const at = id.indexOf(":");
        const name = at < 0 ? id : id.slice(0, at), value = at < 0 ? "" : id.slice(at + 1);
        switch (name) {
        case "undo":
            root.undo();
            return true;
        case "give":
            root.wanted(value);
            return true;
        case "join":
            if (root.joinable !== null)
                Agenda.join(root.joinable);
            root.left();
            return true;
        case "feed":
            root.left();
            Qt.callLater(Day.openCard);
            return true;
        case "notice":
            // (the window comes forward once her panel has given the keyboard back)
            root.left();
            Notifications.activateDefault(value, "grassfield-overlay");
            return true;
        case "hold":
            if (root.holds !== null)
                root.asks(root.holds.asked, {what: "do", items: [{do: "reminder", at: root.holds.at, label: root.holds.label}]});
            return true;
        case "shortcuts":
            Popups.openCentered("shortcuts", {});
            return true;
        case "power":
            Popups.openCentered("power", {});
            return true;
        case "lock":
            root.left();
            SessionState.requestLock("jose");
            return true;
        case "trash":
            root.left();
            Trash.open();
            return true;
        case "settings":
            if (value === "")
                return false;
            root.left();
            SettingsApp.openSection(value + "+jose");
            return true;
        case "remove":
            Countdowns.remove(Number(value));
            root.came(root.hours());
            return true;
        case "forgetOne":
        case "forgetAll":
            root.came(root.forgotten(Kept.items.filter(i => name === "forgetAll" || i.id === Number(value))));
            return true;
        case "call":
            const p = root.found[Number(value)];
            if (p) {
                Connect.call(p.phone, p.number);
                root.left();
            }
            return true;
        case "write":
            if (root.asked?.what === "message" && root.found[Number(value)])
                root.letter(root.found[Number(value)]);
            return true;
        }
        return false;
    }
}
