import QtQuick
import QtTest
import "../../shell/notifications/CountdownsLogic.js" as Logic

// Timers and reminders (docs/specs/notifications.md): what is typed is read in both languages, the file read back keeps only
// what was written, nothing outlives its hour, and the shell wakes once for the next thing to do.
TestCase {
    name: "Countdowns"

    // Wednesday 25 December 2030, 14:00.
    readonly property double now: new Date(2030, 11, 25, 14, 0, 0).getTime()

    function at(day: int, h: int, m: int): double {
        return new Date(2030, 11, day, h, m, 0).getTime();
    }

    function test_timers_data() {
        return [
            {tag: "minuteur 10 min", ms: 600000, label: ""},
            {tag: "a 10 minute timer for the tea", ms: 600000, label: "The tea"},
            {tag: "set a 10-minute timer", ms: 600000, label: ""},
            {tag: "10 minutes de minuteur pour le riz", ms: 600000, label: "Le riz"},
            {tag: "Minuteur 10", ms: 600000, label: ""},
            {tag: "minuteur de 10 minutes pour les pâtes", ms: 600000, label: "Les pâtes"},
            {tag: "minuterie 1 h 30", ms: 5400000, label: ""},
            {tag: "minuteur 1h30 gâteau", ms: 5400000, label: "Gâteau"},
            {tag: "minuteur 5:30", ms: 330000, label: ""},
            {tag: "lance un minuteur de 2 min 15 s", ms: 135000, label: ""},
            {tag: "minuteur une demi-heure", ms: 1800000, label: ""},
            {tag: "minuteur un quart d’heure", ms: 900000, label: ""},
            {tag: "minuteur 1 heure et demie", ms: 5400000, label: ""},
            {tag: "minuteur 1,5 h", ms: 5400000, label: ""},
            {tag: "compte à rebours 90 s", ms: 90000, label: ""},
            {tag: "timer 10 min", ms: 600000, label: ""},
            {tag: "10 min timer", ms: 600000, label: ""},
            {tag: "set a timer for 1 hour and 5 minutes", ms: 3900000, label: ""},
            {tag: "timer 10 min tea", ms: 600000, label: "Tea"},
            {tag: "timer half an hour", ms: 1800000, label: ""},
            {tag: "set a timer for ten minutes", ms: 600000, label: ""},
            {tag: "mets un minuteur de deux heures", ms: 7200000, label: ""},
            {tag: "minuteur pour les pâtes, 10 min", ms: 600000, label: "Les pâtes"},
            {tag: "minuteur quarante-cinq minutes", ms: 2700000, label: ""}
        ];
    }
    function test_timers(d) {
        const r = Logic.parse(d.tag, now, {hours12: false, morning: 8});
        verify(r !== null, d.tag);
        compare(r.kind, "timer");
        compare(r.ms, d.ms);
        compare(r.label, d.label);
    }

    function test_reminders_data() {
        return [
            {tag: "rappel 15 h appeler Awa", at: at(25, 15, 0), label: "Appeler Awa"},
            {tag: "rappel 15h30 appeler Awa", at: at(25, 15, 30), label: "Appeler Awa"},
            {tag: "rappelle-moi à 15 h d’appeler Awa", at: at(25, 15, 0), label: "Appeler Awa"},
            {tag: "rappel 9 h dentiste", at: at(26, 9, 0), label: "Dentiste"},
            {tag: "rappel demain 9 h dentiste", at: at(26, 9, 0), label: "Dentiste"},
            {tag: "rappel demain dentiste", at: at(26, 8, 0), label: "Dentiste"},
            {tag: "rappel vendredi à 10h15 train", at: at(27, 10, 15), label: "Train"},
            {tag: "rappel mercredi 15 h bibliothèque", at: at(25, 15, 0), label: "Bibliothèque"},
            {tag: "rappel dans 20 min sortir le pain", at: at(25, 14, 20), label: "Sortir le pain"},
            {tag: "rappel midi manger", at: at(26, 12, 0), label: "Manger"},
            {tag: "réveil 6h45", at: at(26, 6, 45), label: ""},
            {tag: "remind me at 3 pm to call Awa", at: at(25, 15, 0), label: "Call Awa"},
            {tag: "remind me in 2 hours to call Awa", at: at(25, 16, 0), label: "Call Awa"},
            {tag: "reminder 3:30 pm call Awa", at: at(25, 15, 30), label: "Call Awa"},
            {tag: "reminder tomorrow at 9 am dentist", at: at(26, 9, 0), label: "Dentist"},
            {tag: "reminder in 2 days pay the rent", at: at(27, 14, 0), label: "Pay the rent"},
            {tag: "remind me at 3 to call Awa", at: at(25, 15, 0), label: "Call Awa", half: true},
            {tag: "remind me at 8 to eat", at: at(25, 20, 0), label: "Eat", half: true},
            {tag: "remind me tomorrow at 3 to call Awa", at: at(26, 15, 0), label: "Call Awa", half: true},
            // What it is for first, its time last.
            {tag: "rappelle-moi de sortir les poubelles ce soir à 20 h", at: at(25, 20, 0), label: "Sortir les poubelles"},
            {tag: "rappelle-moi d’appeler Awa demain à 10 h", at: at(26, 10, 0), label: "Appeler Awa"},
            {tag: "rappelle-moi d’acheter 3 kilos de riz vendredi soir à 7 h", at: at(27, 19, 0), label: "Acheter 3 kilos de riz"},
            {tag: "rappelle-moi de payer le loyer dans deux heures", at: at(25, 16, 0), label: "Payer le loyer"},
            {tag: "rappel dentiste le 3 décembre à 9 h", at: new Date(2031, 11, 3, 9, 0).getTime(), label: "Dentiste"},
            {tag: "rappel impôts le 2 janvier", at: new Date(2031, 0, 2, 8, 0).getTime(), label: "Impôts"},
            {tag: "remind me to call the bank at 3pm", at: at(25, 15, 0), label: "Call the bank"},
            {tag: "remind me to call mom the day after tomorrow at 9 am", at: at(27, 9, 0), label: "Call mom"},
            {tag: "remind me of the concert on December 5th at 8 pm", at: new Date(2031, 11, 5, 20, 0).getTime(), label: "The concert"},
            {tag: "wake me up at 7 tomorrow", at: at(26, 7, 0), label: ""}
        ];
    }
    function test_reminders(d) {
        const r = Logic.parse(d.tag, now, {hours12: d.half === true, morning: 8});
        verify(r !== null, d.tag);
        compare(r.kind, "reminder");
        compare(new Date(r.at).toString(), new Date(d.at).toString());
        compare(r.label, d.label);
    }

    // "Do not forget" takes nothing back.
    function test_do_not_forget(): void {
        for (const s of ["Rappel : n\u2019oublie pas la r\u00e9union demain \u00e0 9 h", "Rappelle-moi : n\u2019oublie pas d\u2019appeler Ana \u00e0 17 h", "rappelle-moi demain \u00e0 9 h n\u2019oublie pas le pain", "rappel : ne pas oublier le pain \u00e0 17 h"]) {
            const r = Logic.parse(s, now, {hours12: false, morning: 8});
            verify(r !== null && r.kind === "reminder", s);
        }
    }

    // Words that ask for neither: Search answers something else.
    function test_nothing_data() {
        return ["10 min", "15 h", "minuteur", "rappel", "timeline 10", "timers.txt", "rappels", "minuteur 0 min", "minuteur 48 h", "rappel 32 h", "remind", "10 min en s", "rappel appeler Awa", "rappel 1.5.2027", "", "   ",
            // Taken back in the same breath, or not one length.
            "minuteur 12 minutes n'a pas sonn\u00e9", "timer 12 minutes, actually no", "timer for 12 minutes for the rice, never mind", "timer 12 minutes forget it", "minuteur 12 minutes, en fait non", "minuteur de 12 minutes pour le riz, laisse tomber",
            "set a 12 minute timer for the rice, never mind", "timer 12 minutes, please don't", "minuteur 12 minutes, ah non", "minuteur 12 minutes, finalement non", "timer 12 to 15 minutes", "set a 12 to 15 minute timer", "minuteur 12 \u00e0 15 minutes",
            "alarm at 7 did not ring", "timer 12 or 15 minutes", "minuteur 12 ou 15 minutes", "rappel demain \u00e0 9 h appeler Awa, annule"].map(t => ({tag: t}));
    }
    function test_nothing(d) {
        compare(Logic.parse(d.tag, now, {hours12: false, morning: 8}), null);
    }

    // The Feed's field: the word may be left out.
    function test_field_data() {
        return [
            {tag: "10 min", kind: "timer", ms: 600000, label: ""},
            {tag: "10 min pâtes", kind: "timer", ms: 600000, label: "Pâtes"},
            {tag: "2 h", kind: "timer", ms: 7200000, label: ""},
            {tag: "15 h appeler Awa", kind: "reminder", at: at(25, 15, 0), label: "Appeler Awa"},
            {tag: "7h30 réveil", kind: "reminder", at: at(26, 7, 30), label: "Réveil"},
            {tag: "demain 9 h dentiste", kind: "reminder", at: at(26, 9, 0), label: "Dentiste"},
            {tag: "15:45 train", kind: "reminder", at: at(25, 15, 45), label: "Train"},
            {tag: "minuteur 3 min", kind: "timer", ms: 180000, label: ""}
        ];
    }
    function test_field(d) {
        const r = Logic.parse(d.tag, now, {hours12: false, morning: 8, field: true});
        verify(r !== null, d.tag);
        compare(r.kind, d.kind);
        if (d.kind === "timer")
            compare(r.ms, d.ms);
        else
            compare(new Date(r.at).toString(), new Date(d.at).toString());
        compare(r.label, d.label);
        compare(Logic.parse("appeler Awa", now, {field: true}), null);
    }

    function test_state(): void {
        let s = Logic.empty();
        s = Logic.added(s, {kind: "reminder", at: now + 7200000, label: "B"}, now);
        s = Logic.added(s, {kind: "timer", ms: 600000, label: "A"}, now);
        compare(s.items.map(i => i.label), ["A", "B"]);
        // The reminder is in the Feed only until its last hour; the shell wakes for that too.
        compare(s.items.map(i => Logic.inBar(i, now)), [true, false]);
        verify(Logic.inBar(s.items[1], now + 3600000));
        compare(Logic.nextWait(Logic.removed(s, s.items[0].id), now, 1e9), 3600000);
        compare(Logic.nextWait(Logic.removed(s, s.items[0].id), now + 3600000, 1e9), 3600000);
        compare(Logic.nextWait(s, now, 1e9), 600000);
        compare(Logic.nextWait(s, now, 3600), 3600);
        compare(Logic.due(s, now + 599999).length, 0);
        const d = Logic.due(s, now + 600000);
        compare(d.length, 1);
        verify(!Logic.late(d[0], now + 600500));
        verify(Logic.late(d[0], now + 600000 + 60000));
        s = Logic.removed(s, d[0].id);
        compare(s.items.length, 1);
        compare(Logic.nextWait(Logic.empty(), now, 1e9), 0);
        // The list is bounded.
        for (let i = 0; i < 100; i++)
            s = Logic.added(s, {kind: "timer", ms: 1000 * (i + 1), label: ""}, now);
        compare(s.items.length, Logic.MAX_ITEMS);
        compare(new Set(s.items.map(i => i.id)).size, Logic.MAX_ITEMS);
    }

    // A timer waits where it was and goes on from there, over a restart too; nothing rings and nothing wakes meanwhile.
    function test_pause(): void {
        let s = Logic.added(Logic.empty(), {kind: "timer", ms: 600000, label: "A"}, now);
        s = Logic.added(s, {kind: "reminder", at: now + 7200000, label: "B"}, now);
        const id = s.items[0].id;
        const held = Logic.paused(s, id, now + 200000);
        compare(held.items.map(i => i.label), ["B", "A"]);
        verify(Logic.isPaused(held.items[1]) && Logic.inBar(held.items[1], now));
        compare(held.items[1].left, 400000);
        compare(Logic.due(held, now + 3600000).length, 0);
        compare(Logic.nextWait(held, now, 1e9), 3600000);
        compare(Logic.restore(Logic.serialize(held), now + 5000000).items[1].left, 400000);
        const again = Logic.resumed(held, id, now + 5000000);
        compare(again.items[0].ends, now + 5400000);
        // Its line goes on from where it was: a third is gone.
        compare(again.items[0].started, now + 4800000);
        verify(!Logic.isPaused(again.items[0]));
        // A minute more, while it waits: a minute more is left.
        const longer = Logic.longer(held, id, 60000);
        compare([longer.items[1].left, longer.items[1].ends - longer.items[1].started], [460000, 660000]);
        compare(Logic.restore(Logic.serialize(longer), now).items[1].left, 460000);
        // Not a reminder, not twice, not one that is over; nor what is not paused.
        compare(Logic.paused(s, s.items[1].id, now), s);
        compare(Logic.paused(held, id, now), held);
        compare(Logic.paused(s, id, now + 600000), s);
        compare(Logic.resumed(s, id, now), s);
        // A file that says more is left than there was: as if it ran.
        const o = JSON.parse(Logic.serialize(held));
        o.items[1].left = 600001;
        verify(!Logic.restore(JSON.stringify(o), now).items.some(i => Logic.isPaused(i)));
    }

    // After a restart: what was written comes back, a passed one too (it then rings, late); anything else is left out.
    function test_restore(): void {
        let s = Logic.added(Logic.empty(), {kind: "timer", ms: 600000, label: "Pâtes"}, now);
        const back = Logic.restore(Logic.serialize(s), now + 700000);
        compare(back.items, s.items);
        for (const bad of ["", "null", "[]", "{\"items\":3}", "{\"items\":[{\"id\":1}]}", "{\"items\":[{\"id\":1,\"kind\":\"timer\",\"label\":\"x\",\"started\":1,\"ends\":\"2\"}]}"])
            compare(Logic.restore(bad, now), Logic.empty());
    }
}
