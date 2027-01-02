pragma Singleton
pragma ComponentBehavior: Bound
import qs.platform
import qs.lib
import qs.widgets
import qs.services
import QtQuick
import Quickshell
import Quickshell.Io
import Grassfield.Ui
import "DayLogic.js" as Logic
import "../widgets/Weather.js" as WeatherLogic

// The day in short (cahier des charges R-6.19.10 to R-6.19.13; ADR-0116; docs/specs/day.md): the agenda, the tasks, the weather the person already shows and
// what they last opened, in a few sentences made here, by rule. The Feed shows it (FeedDay), Search too (Brief), a notice says it in the
// morning if the person wants one, and another comes before a meeting. It reads what the other services hold and asks for nothing itself.
Singleton {
    id: root

    // Settings are read (shell.qml): before that nothing is told.
    property bool ready: false
    property var state: Logic.empty()
    property bool loaded: false
    readonly property string path: Mode.stateDir + "/day.json"

    // The surfaces that show the day now: they count, so the weather is kept fresh for them and the clock runs.
    property int users: 0

    readonly property string today: Tasks.today
    readonly property int minutes: Logic.minutesOf(FixedTime.date(clock.date))
    readonly property bool evening: root.minutes >= Logic.EVENING

    // The Feed's card: there is something of the person's to tell, and they did not turn it off.
    readonly property bool shown: Settings.dayCard && root.known
    readonly property bool known: Agenda.present || Tasks.pressing.length > 0 || root.weatherChosen || (root.evening && Tasks.doneToday > 0)
    // Folded by the person, for the day.
    readonly property bool folded: root.state.folded === root.today
    function setFolded(on: bool): void {
        root.keep(Object.assign({}, root.state, {folded: on ? root.today : ""}));
    }

    // ---- the weather: only where the person placed its widget, so the day never asks for a place by itself ----

    readonly property bool weatherChosen: Widgets.center.concat(Widgets.desktop).some(w => w.id === "weather")
    readonly property bool weatherWanted: root.weatherChosen && root.users > 0
    onWeatherWantedChanged: WeatherSampler.users += root.weatherWanted ? 1 : -1
    readonly property bool fahrenheit: WeatherLogic.fahrenheitFor(Settings.regionFormats, WeatherLogic.measurementLocale(Quickshell.env("LC_ALL"), Quickshell.env("LC_MEASUREMENT"), Quickshell.env("LANG")))
    readonly property var report: root.weatherChosen && WeatherSampler.status !== "unavailable" ? WeatherSampler.report : null
    readonly property string weatherSymbol: root.report?.current ? WeatherLogic.condition(root.report.current.code, root.report.current.night).symbol : "cloud"
    readonly property string weather: {
        const now = root.report?.current;
        if (!now)
            return "";
        const words = [WeatherSampler.place, root.degrees({c: now.tempC, f: now.tempF}), WeatherLogic.conditionName(WeatherLogic.condition(now.code, now.night).key, now.night)];
        if (root.report.high && root.report.low)
            words.push(qsTranslate("Weather", "High %1, low %2").arg(root.degrees(root.report.high)).arg(root.degrees(root.report.low)).toLocaleLowerCase(Qt.locale()));
        return words.filter(w => w !== "").join(", ");
    }
    function degrees(value: var): string {
        return WeatherLogic.tempText(WeatherLogic.pick(value, root.fahrenheit));
    }

    // ---- what the person opened last ----

    readonly property var recent: RecentItems.documents.slice(0, Tokens.dayRecent)
    function fileName(path: string): string {
        return path.slice(path.lastIndexOf("/") + 1);
    }

    // ---- the sentences ----

    function hour(ms: real): string {
        return Appearance.timeText(new Date(ms));
    }
    readonly property var agendaSentences: {
        if (!Agenda.present)
            return [];
        const out = [];
        const timed = Agenda.rest.filter(e => !e.allDay && e.start > Agenda.now);
        const whole = Agenda.rest.filter(e => e.allDay);
        if (Agenda.meeting !== null)
            out.push(qsTr("%1 is on until %2.", "a meeting; an hour").arg(Agenda.titleOf(Agenda.meeting)).arg(root.hour(Agenda.meeting.end)));
        if (timed.length === 1)
            out.push(qsTr("At %1: %2.", "an hour; an event").arg(root.hour(timed[0].start)).arg(Agenda.titleOf(timed[0])));
        else if (timed.length > 1)
            out.push(qsTr("%n events to come, the first at %1: %2.", "an hour; an event", timed.length).arg(root.hour(timed[0].start)).arg(Agenda.titleOf(timed[0])));
        if (whole.length > 0)
            out.push(qsTr("All day: %1.", "one or more events").arg(whole.slice(0, 2).map(e => Agenda.titleOf(e)).join(", ")));
        if (Agenda.gapsOn(Agenda.today) || (root.evening && Agenda.gapsOn(Agenda.tomorrow)))
            out.push(qsTr("Some events could not be read."));
        else if (out.length === 0 && !root.evening)
            out.push(qsTr("Nothing more in the agenda today."));
        return out;
    }
    readonly property var taskSentences: {
        const n = Tasks.pressing.length;
        const late = Tasks.pressing.filter(t => Tasks.late(t)).length;
        if (n === 0)
            return [];
        if (n === 1)
            return [(late === 1 ? qsTr("One task is late: %1.") : qsTr("One task for today: %1.")).arg(Tasks.pressing[0].text)];
        if (late === n)
            return [qsTr("%n tasks are late, the first: %1.", "", n).arg(Tasks.pressing[0].text)];
        if (late === 1)
            return [qsTr("%n tasks for today, one of them late.", "", n)];
        return [late > 1 ? qsTr("%n tasks for today, %1 of them late.", "", n).arg(late) : qsTr("%n tasks for today, the first: %1.", "", n).arg(Tasks.pressing[0].text)];
    }
    readonly property var eveningSentences: {
        if (!root.evening)
            return [];
        const out = [];
        if (Tasks.doneToday === 1)
            out.push(qsTr("One task done today."));
        else if (Tasks.doneToday > 1)
            out.push(qsTr("%n tasks done today.", "", Tasks.doneToday));
        if (Agenda.present) {
            const first = Agenda.on(Agenda.tomorrow).find(e => !e.allDay);
            if (first)
                out.push(qsTr("Tomorrow starts at %1: %2.", "an hour; an event").arg(root.hour(first.start)).arg(Agenda.titleOf(first)));
            else if (!Agenda.gapsOn(Agenda.tomorrow))
                out.push(qsTr("Nothing in the agenda tomorrow."));
        }
        return out;
    }
    readonly property string summary: {
        const all = [...root.agendaSentences, ...root.taskSentences, ...root.eveningSentences];
        return all.length > 0 ? all.join(" ") : qsTr("Nothing is planned today.");
    }

    // The day whole, as Search shows it and as a model of this computer would read it.
    function text(): string {
        const parts = [new Date().toLocaleDateString(Qt.locale(), Locale.LongFormat), root.summary];
        if (root.weather !== "")
            parts.push(qsTr("Weather") + "\n" + root.weather);
        const events = Agenda.on(Agenda.today);
        if (events.length > 0)
            parts.push(qsTr("Agenda") + "\n" + events.map(e => qsTr("%1: %2", "the hours of an event; its title").arg(Agenda.hoursText(e)).arg([Agenda.titleOf(e), e.place].filter(w => w !== "").join(", "))).join("\n"));
        if (Tasks.open.length > 0)
            parts.push(qsTr("Tasks") + "\n" + Tasks.open.slice(0, Tokens.dayTasksInText).map(t => [t.text, Tasks.late(t) ? Tasks.lateText(t) : Tasks.dayText(t.day)].filter(w => w !== "").join(", ")).join("\n"));
        if (root.recent.length > 0)
            parts.push(qsTr("Opened Last") + "\n" + root.recent.map(d => root.fileName(d.path)).join("\n"));
        return parts.join("\n\n");
    }
    function request(): string {
        return Logic.request(root.text());
    }

    // ---- the model of this computer: Search found one (Brief); the card then offers its words ----

    function modelSeen(on: bool): void {
        if (root.loaded && root.state.model !== on)
            root.keep(Object.assign({}, root.state, {model: on}));
    }
    readonly property bool words: Settings.searchLocalModelEnabled && root.state.model
    // The card's button: Search opens on the day (shell.qml).
    signal wordsAsked

    // ---- the notices ----

    readonly property bool watching: root.ready && root.loaded && (Settings.dayNotice || (Settings.dayMeetings > 0 && Agenda.present))
    onWatchingChanged: Qt.callLater(root.look)
    function look(): void {
        if (!root.watching || SessionState.refuses("day")) {
            root.sayNext(null);
            return;
        }
        const now = Date.now();
        root.sayNext(Agenda.present ? Logic.near(Agenda.on(Agenda.today).concat(Agenda.on(Agenda.tomorrow)), now, Settings.dayMeetings, Tokens.agendaJoinMs) : null);
        if (Settings.dayNotice && Logic.noticeDue(root.state.said, root.today, root.minutes, Settings.dayAt)) {
            root.keep(Object.assign({}, root.state, {said: root.today}));
            Notifications.postInternalAction(qsTr("Your Day"), root.weather !== "" ? root.summary + " " + root.weather + "." : root.summary, () => root.openCard());
        }
        const due = Agenda.present ? Logic.remindersDue(Agenda.on(Agenda.today).concat(Agenda.on(Agenda.tomorrow)), now, Settings.dayMeetings, root.state.told) : [];
        if (due.length === 0)
            return;
        root.keep(Logic.told(root.state, due.map(e => Logic.eventKey(e)), now));
        for (const event of due)
            root.remind(event, Logic.minutesLeft(event, now));
    }
    function remind(event: var, minutes: int): void {
        const title = minutes === 1 ? qsTr("%1 in one minute", "an event").arg(Agenda.titleOf(event)) : qsTr("%1 in %n minutes", "an event", minutes).arg(Agenda.titleOf(event));
        const detail = [Agenda.hoursText(event), event.place].filter(w => w !== "").join(", ");
        if (event.link !== "")
            Notifications.postInternalChoice(title, detail, qsTranslate("Agenda", "Join", "a meeting"), () => Agenda.join(event));
        else
            Notifications.postInternalAction(title, detail, () => root.openCard());
    }
    // The next event has its item in the menu bar from the minutes chosen for its reminder to its start, or for as long as one can still
    // join it (docs/specs/menubar.md, ADR-0074 amendment 3). The reminder said it: its capsule does not come forward by itself.
    property string nextKey: ""
    property string nextEntry: ""
    property string joinedKey: ""
    function sayNext(event: var): void {
        const key = event !== null ? Logic.eventKey(event) : "";
        const wanted = key !== root.joinedKey ? key : "";
        if (wanted === root.nextKey)
            return;
        root.nextKey = wanted;
        if (root.nextEntry !== "")
            MenuBridge.endOwn(root.nextEntry);
        root.nextEntry = wanted === "" ? "" : MenuBridge.showOwn({
            kind: "event",
            symbol: "calendar",
            title: Agenda.titleOf(event),
            subtitle: [Agenda.hoursText(event), event.place].filter(w => w !== "").join(", "),
            ends: event.start,
            actions: [event.link !== "" ? {id: "join", label: qsTranslate("Agenda", "Join", "a meeting")} : {id: "day", label: qsTr("Your Day")}]
        }, action => {
            if (action === "join") {
                root.joinedKey = key;
                Agenda.join(event);
                root.sayNext(event);
            } else {
                root.openCard();
            }
        });
    }
    function openCard(): void {
        if (!Notifications.centerOpen)
            Notifications.toggleCenter(Compositor.activeScreenName);
    }

    WallClock {
        id: clock
        enabled: root.watching || root.users > 0
        onDateChanged: Qt.callLater(root.look)
    }
    Connections {
        target: SessionState

        function onLockedChanged(): void {
            Qt.callLater(root.look);
        }
    }
    Connections {
        target: Agenda

        function onMonthsChanged(): void {
            Qt.callLater(root.look);
        }
    }

    // ---- the file: whether today was told, folded, and which meetings; never what they are ----

    function keep(next: var): void {
        root.state = next;
        file.write(JSON.stringify(next));
    }
    Process {
        running: true
        command: ["sh", "-c", "umask 077; mkdir -p -m 700 \"$1\"; [ -e \"$2\" ] || install -m 600 /dev/null \"$2\"; chmod 600 \"$2\"", "sh", Mode.stateDir, root.path]
        onRunningChanged: {
            if (!running)
                file.path = root.path;
        }
    }
    StateFile {
        id: file
        onLoaded: {
            if (root.loaded)
                return;
            root.state = Logic.parse(file.text());
            root.loaded = true;
        }
        onLoadFailed: root.loaded = true
    }
}
