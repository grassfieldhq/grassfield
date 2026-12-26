import QtQuick
import QtTest
import Grassfield.Ui
import "../../shell/platform/MenuBridge.js" as Bridge
import "../../shell/platform/Ongoing.js" as Ongoing

// Ongoing activities, the shell's side (ADR-0052; shell/platform/Ongoing.js and the menu/1 lines of MenuBridge.js): what the
// bridge forwards is checked again, kept in a bounded state, ordered for the menu bar, redacted while locked, and shown as a
// compact time or percent. The In Progress capsule's model (ADR-0074, owner decision Q-51): which lines make a moment, the
// queue, the gates (lock, full screen, an open menu, Calm), the lingering item, what the capsule shows, its place and its
// popup on the device grid at 1, 1.25 and 2. The menu bar items, the capsule and the popover are NOT rendered here (no
// Quickshell runtime).
TestCase {
    name: "Ongoing"

    readonly property string keyA: "00000000000000a1"
    readonly property string keyB: "00000000000000b2"

    function line(fields) {
        return JSON.stringify(Object.assign({
            type: "ongoing",
            id: keyA,
            app: "org.grassfield.Files",
            kind: "transfer",
            title: "Copying 3 items to “Docs”",
            subtitle: "1 MB of 2 MB",
            progress: 0.5,
            started: null,
            ends: null,
            actions: [{id: "stop", label: "Stop"}],
            redacted: false
        }, fields));
    }

    function parsed(fields) {
        const msg = Bridge.parseBridgeLine(line(fields));
        return msg && msg.type === "ongoing" ? Ongoing.parse(msg.msg) : null;
    }

    function test_bridgeLines() {
        const msg = Bridge.parseBridgeLine(line({}));
        compare(msg.type, "ongoing");
        compare(Bridge.parseBridgeLine(JSON.stringify({type: "ongoing-end", id: keyA})), {type: "ongoing-end", id: keyA});
        compare(Bridge.parseBridgeLine(JSON.stringify({type: "ongoing-end", id: "zz"})), null);
    }

    function test_parse() {
        const it = parsed({});
        compare(it.id, keyA);
        compare(it.app, "org.grassfield.Files");
        compare(it.kind, "transfer");
        compare(it.title, "Copying 3 items to “Docs”");
        compare(it.progress, 0.5);
        compare(it.started, null);
        compare(it.actions, [{id: "stop", label: "Stop"}]);
        compare(it.redacted, false);
        // Refused: a bad key, an unknown kind, a progress out of range.
        compare(parsed({id: "x"}), null);
        compare(parsed({kind: "island"}), null);
        compare(parsed({progress: 1.5}), null);
        compare(parsed({progress: "50"}), null);
        // Cleaned: one plain line, capped; an app id that is not one is dropped.
        compare(parsed({title: "a\nb\u0007c"}).title, "a b c");
        compare(parsed({title: "x".repeat(200)}).title.length, Ongoing.limits.title);
        compare(parsed({app: "../etc"}).app, "");
        // Buttons: at most three, valid ids, no duplicates, labels capped.
        const many = [{id: "a", label: "A"}, {id: "a", label: "Again"}, {id: "Bad", label: "B"}, {id: "b", label: "B"}, {id: "c", label: "C"}, {id: "d", label: "D"}];
        compare(parsed({actions: many}).actions.map(a => a.id), ["a", "b", "c"]);
        compare(parsed({actions: [{id: "stop", label: "x".repeat(40)}]}).actions[0].label.length, Ongoing.limits.label);
        compare(parsed({actions: [{id: "stop", label: "  "}]}).actions, []);
        // Times: whole positive numbers only.
        compare(parsed({started: 1700000000000}).started, 1700000000000);
        compare(parsed({ends: -5}).ends, null);
        compare(parsed({ends: 1.5}).ends, null);
    }

    function test_redactedLinesCarryNothingTheAppWrote() {
        const it = parsed({redacted: true});
        compare(it.redacted, true);
        compare(it.app, "");
        compare(it.title, "");
        compare(it.subtitle, "");
        compare(it.actions, []);
        compare(it.progress, 0.5);
    }

    function test_stateOrderAndCap() {
        let s = Ongoing.empty();
        s = Ongoing.apply(s, parsed({}));
        s = Ongoing.apply(s, parsed({id: keyB, title: "Second"}));
        compare(Ongoing.ordered(s).map(i => i.id), [keyA, keyB]);
        // An update keeps the item's place.
        s = Ongoing.apply(s, parsed({title: "Moving"}));
        compare(Ongoing.ordered(s).map(i => i.id), [keyA, keyB]);
        compare(Ongoing.find(s, keyA).title, "Moving");
        // The bar shows the most recently started, in the order they started.
        for (let i = 0; i < 3; i++)
            s = Ongoing.apply(s, parsed({id: "00000000000000c" + i}));
        compare(Ongoing.barItems(s, 3).map(i => i.id), ["00000000000000c0", "00000000000000c1", "00000000000000c2"]);
        s = Ongoing.end(s, "00000000000000c2");
        compare(Ongoing.barItems(s, 3).map(i => i.id), [keyB, "00000000000000c0", "00000000000000c1"]);
        compare(Ongoing.end(s, "ffffffffffffffff"), s);
        // At most limits.activities.
        let full = Ongoing.empty();
        for (let i = 0; i < Ongoing.limits.activities + 4; i++)
            full = Ongoing.apply(full, parsed({id: ("0000000000000000" + (1000 + i).toString(16)).slice(-16)}));
        compare(Ongoing.ordered(full).length, Ongoing.limits.activities);
    }

    function test_lockRedaction() {
        const it = parsed({});
        const locked = Ongoing.view(it, true);
        compare(locked.redacted, true);
        compare(locked.title, "");
        compare(locked.subtitle, "");
        compare(locked.app, "");
        compare(locked.actions, []);
        compare(locked.kind, "transfer");
        compare(Ongoing.view(it, false), it);
        compare(it.title, "Copying 3 items to “Docs”"); // the original is not changed
        compare(Ongoing.view(null, true), null);
    }

    function test_compactText() {
        const now = 1700000000000;
        compare(Ongoing.duration(5), "0:05");
        compare(Ongoing.duration(245), "4:05");
        compare(Ongoing.duration(3723), "1:02:03");
        compare(Ongoing.duration(-3), "0:00");
        const timer = parsed({kind: "timer", progress: null, ends: now + 4500});
        compare(Ongoing.compact(timer, now), {kind: "time", text: "0:05"}); // a countdown rounds up
        compare(Ongoing.compact(timer, now + 60000), {kind: "time", text: "0:00"});
        const call = parsed({kind: "call", progress: null, started: now - 65000});
        compare(Ongoing.compact(call, now), {kind: "time", text: "1:05"});
        compare(Ongoing.compact(parsed({progress: 0.426}), now), {kind: "percent", value: 42});
        compare(Ongoing.compact(parsed({progress: null}), now), {kind: "none"});
        verify(Ongoing.ticking([timer]));
        verify(!Ongoing.ticking([parsed({})]));
        compare(Ongoing.symbolOf("recording"), "record");
        compare(Ongoing.symbolOf("nonsense"), "activity");
    }

    function test_shellLines() {
        compare(JSON.parse(Ongoing.lockLine(true)), {type: "lock", locked: true});
        compare(JSON.parse(Ongoing.lockLine(false)), {type: "lock", locked: false});
        compare(JSON.parse(Ongoing.lockLine("no")), {type: "lock", locked: false});
        compare(JSON.parse(Ongoing.actionLine(keyA, "stop")), {type: "ongoing-action", id: keyA, action: "stop"});
        compare(Ongoing.actionLine("x", "stop"), "");
        compare(Ongoing.actionLine(keyA, "Stop!"), "");
        verify(Ongoing.lockLine(true).endsWith("\n"));
    }
    // ---- the In Progress capsule (ADR-0074) ----

    readonly property real now: 1700000000000
    readonly property int fresh: 4000

    function kept(state, fields) {
        return Ongoing.apply(state, parsed(fields));
    }

    function test_momentsFromTheLines() {
        let s = Ongoing.empty();
        // A transfer whose progress reached 1, then ended: done (the mark stays when a later update tells no amount).
        s = kept(s, {progress: 0.4});
        s = kept(s, {progress: 1});
        s = kept(s, {progress: null, subtitle: "Finishing…"});
        verify(Ongoing.find(s, keyA).reached);
        let m = Ongoing.momentOfEnd(Ongoing.find(s, keyA), now);
        compare(m.outcome, "done");
        compare(m.id, keyA);
        compare(m.item.title, "Copying 3 items to “Docs”");
        // Ended under 1: stopped. Ended without ever telling an amount: no moment (done and stopped cannot be told apart).
        compare(Ongoing.momentOfEnd(Ongoing.find(kept(Ongoing.empty(), {progress: 0.6}), keyA), now).outcome, "stopped");
        compare(Ongoing.momentOfEnd(Ongoing.find(kept(Ongoing.empty(), {progress: null}), keyA), now), null);
        compare(Ongoing.momentOfEnd(null, now), null);
        // An install and a task end the same way; a call or a recording that ends is no moment.
        compare(Ongoing.momentOfEnd(Ongoing.find(kept(Ongoing.empty(), {kind: "install", progress: 1}), keyA), now).outcome, "done");
        compare(Ongoing.momentOfEnd(Ongoing.find(kept(Ongoing.empty(), {kind: "progress", progress: 0.2}), keyA), now).outcome, "stopped");
        compare(Ongoing.momentOfEnd(Ongoing.find(kept(Ongoing.empty(), {kind: "call", progress: null, started: now - 1000}), keyA), now), null);
        compare(Ongoing.momentOfEnd(Ongoing.find(kept(Ongoing.empty(), {kind: "recording", progress: 0.5}), keyA), now), null);
        // A redacted item (the session locked) makes no moment.
        compare(Ongoing.momentOfEnd(Ongoing.find(kept(Ongoing.empty(), {progress: 1, redacted: true}), keyA), now), null);
    }

    function test_timersAndCalls() {
        // A timer rings once at its end (dueTimers, then ring); its End afterwards is no second moment.
        let s = kept(Ongoing.empty(), {kind: "timer", progress: null, started: now - 60000, ends: now + 2000});
        compare(Ongoing.dueTimers(s, now, fresh), []);
        compare(Ongoing.dueTimers(s, now + 2500, fresh).map(i => i.id), [keyA]);
        s = Ongoing.ring(s, keyA);
        compare(Ongoing.dueTimers(s, now + 2600, fresh), []);
        compare(Ongoing.momentOfEnd(Ongoing.find(s, keyA), now + 3000), null);
        // Moving the end clears the mark: it rings again at the new end.
        s = kept(s, {kind: "timer", progress: null, started: now - 60000, ends: now + 9000});
        verify(!Ongoing.find(s, keyA).rang);
        // An End before the timer's end: stopped; an End after it that the clock had not rung yet: done.
        const t = kept(Ongoing.empty(), {kind: "timer", progress: null, ends: now + 5000});
        compare(Ongoing.momentOfEnd(Ongoing.find(t, keyA), now).outcome, "stopped");
        compare(Ongoing.momentOfEnd(Ongoing.find(t, keyA), now + 5000).outcome, "done");
        // A timer that ended long before the shell learned of it (a replay) rings no more.
        compare(Ongoing.dueTimers(kept(Ongoing.empty(), {kind: "timer", progress: null, ends: now - 60000}), now, fresh), []);
        // A call that starts is incoming; an update of it, or a call already running for a while (a replay), is not.
        const call = Ongoing.find(kept(Ongoing.empty(), {kind: "call", progress: null, started: now - 500}), keyA);
        compare(Ongoing.momentOfUpdate(null, call, now, fresh).outcome, "incoming");
        compare(Ongoing.momentOfUpdate(call, call, now, fresh), null);
        const old = Ongoing.find(kept(Ongoing.empty(), {kind: "call", progress: null, started: now - 60000}), keyA);
        compare(Ongoing.momentOfUpdate(null, old, now, fresh), null);
        const noStart = Ongoing.find(kept(Ongoing.empty(), {kind: "call", progress: null}), keyA);
        compare(Ongoing.momentOfUpdate(null, noStart, now, fresh).outcome, "incoming");
        // A transfer that starts is no moment (owner decision Q-51.1: moments only).
        compare(Ongoing.momentOfUpdate(null, Ongoing.find(kept(Ongoing.empty(), {}), keyA), now, fresh), null);
    }

    function test_gates() {
        const done = {id: keyA, outcome: "done"};
        const call = {id: keyB, outcome: "incoming"};
        const open = {locked: false, fullscreen: false, menuOpen: false, calm: false, calmAllows: false};
        verify(Ongoing.admits(done, open));
        verify(!Ongoing.admits(done, Object.assign({}, open, {locked: true})));
        verify(!Ongoing.admits(done, Object.assign({}, open, {fullscreen: true})));
        verify(!Ongoing.admits(done, Object.assign({}, open, {menuOpen: true})));
        verify(!Ongoing.admits(null, open));
        // Calm (owner decision Q-51.2): no moment, but an incoming call from an app Calm lets through.
        const calm = Object.assign({}, open, {calm: true});
        verify(!Ongoing.admits(done, calm));
        verify(!Ongoing.admits(done, Object.assign({}, calm, {calmAllows: true})));
        verify(!Ongoing.admits(call, calm));
        verify(Ongoing.admits(call, Object.assign({}, calm, {calmAllows: true})));
        verify(!Ongoing.admits(call, Object.assign({}, calm, {calmAllows: true, locked: true})));
        // What folds a shown capsule at once: the lock, full screen, an open menu; Calm does not.
        verify(Ongoing.blocks({locked: true}));
        verify(Ongoing.blocks({fullscreen: true}));
        verify(Ongoing.blocks({menuOpen: true}));
        verify(!Ongoing.blocks(calm));
        verify(!Ongoing.blocks(null));
    }

    function test_queue() {
        const m = (id, outcome) => ({id: id, outcome: outcome, item: {id: id}, at: 0});
        let q = Ongoing.noMoments();
        compare(Ongoing.offer(q, m("a", "done"), false, 3, now), q); // not admitted
        q = Ongoing.offer(q, m("a", "done"), true, 3, now);
        compare(q.shown.id, "a");
        compare(q.shown.at, now);
        // Others wait their turn, the newest last, at most three; the oldest waiting gives way.
        for (const id of ["b", "c", "d", "e"])
            q = Ongoing.offer(q, m(id, "done"), true, Tokens.ongoingMomentQueueMax, now + 10);
        compare(q.shown.id, "a");
        compare(q.queue.map(x => x.id), ["c", "d", "e"]);
        // A new moment of the shown activity replaces it in place, its time again; one of a waiting activity replaces it there.
        q = Ongoing.offer(q, m("a", "stopped"), true, 3, now + 20);
        compare(q.shown.outcome, "stopped");
        compare(q.shown.at, now + 20);
        q = Ongoing.offer(q, m("d", "stopped"), true, 3, now + 30);
        compare(q.queue.map(x => x.id + ":" + x.outcome), ["c:done", "d:stopped", "e:done"]);
        // Its time: ongoing.momentMs (4 s), then the next comes forward from then.
        verify(!Ongoing.due(q, now + 20 + Tokens.ongoingMomentMs - 1, Tokens.ongoingMomentMs));
        verify(Ongoing.due(q, now + 20 + Tokens.ongoingMomentMs, Tokens.ongoingMomentMs));
        q = Ongoing.next(q, now + 5000);
        compare(q.shown.id, "c");
        compare(q.shown.at, now + 5000);
        q = Ongoing.next(Ongoing.next(Ongoing.next(q, 1), 2), 3);
        compare(q, Ongoing.noMoments());
        verify(!Ongoing.due(q, now, 0));
        compare(Tokens.ongoingMomentMs, 4000);
        compare(Tokens.ongoingMomentQueueMax, 3);
    }

    // ---- a phone's call (docs/specs/connect.md CN-12) ----

    function phoneCall(id: string, phase: string, extra: var): var {
        const msg = Object.assign({id: id.repeat(16), kind: "call", title: "Ewa", phase: phase, here: false, phone: "AA:BB:CC:DD:EE:0F",
            actions: [{id: "decline", label: "Decline"}, {id: "answer", label: "Answer"}, {id: "other", label: "Other"}]}, extra ?? {});
        return Object.assign(Ongoing.parse(msg), {source: "connect"}, Ongoing.callOf(msg));
    }

    function test_aPhonesCallIsToldByConnectOnly() {
        compare(Ongoing.parse({id: "a".repeat(16), kind: "call", phase: "ringing"}).phase, undefined, "an application says nothing of it");
        compare(Ongoing.callOf({kind: "call", phase: "ringing", here: 1, phone: "x"}), {phase: "ringing", here: false, phone: ""});
        compare(Ongoing.callOf({kind: "call", phase: "singing"}), {});
        compare(Ongoing.callOf({kind: "timer", phase: "active"}), {});
        verify(!Ongoing.isPhoneCall(Ongoing.parse({id: "a".repeat(16), kind: "call"})));
        compare(["5", "*", "#", "55", "a", ""].map(Ongoing.toneOf), ["tone-5", "tone-star", "tone-hash", "", "", ""]);
        const ring = phoneCall("a", "ringing");
        compare(Ongoing.capsuleButtons(ring).map(a => a.id), ["decline", "answer"]);
        compare(Ongoing.capsuleButtons(phoneCall("a", "active")), []);
        compare(Ongoing.capsuleButtons(Ongoing.redact(ring)), [], "locked");
        compare(Ongoing.lineOf(ring, "incoming", 0).kind, "none");
        let all = Ongoing.apply(Ongoing.empty(), ring);
        all = Ongoing.apply(all, Ongoing.parse({id: "b".repeat(16), kind: "timer"}));
        compare(Ongoing.phonesWithCalls(all), ["AA:BB:CC:DD:EE:0F"]);
    }

    // The mute of a phone's microphone goes with its call, and with nothing else: Connect can go away in the middle of one.
    function test_aMicrophoneStaysMutedAsLongAsItsCall() {
        const a = "AA:BB:CC:DD:EE:0F", b = "AA:BB:CC:DD:EE:10";
        compare(Ongoing.mutesKept([a], [a], [a], []), [a], "muted before the sound comes");
        compare(Ongoing.mutesKept([a, b], [a, b], [b], [a, b]), [b], "a call that ended, though its sound is still here");
        // Connect is gone: no call is known, but the microphone is still taken to the phone.
        compare(Ongoing.mutesKept([a, b], [], [], [a]), [a]);
        compare(Ongoing.mutesKept([a], [], [a], [a]), [a], "it is back, and says the call again");
        compare(Ongoing.mutesKept([a], [], [b], [a]), [a], "it says another one first");
        compare(Ongoing.mutesKept([a], [], [], []), [], "the sound ended while it was gone");
    }

    function test_aCallThatRingsIsAMomentUntilItStops() {
        const ring = phoneCall("a", "ringing"), active = phoneCall("a", "active"), done = {id: "b".repeat(16), outcome: "done", item: Ongoing.parse({id: "b".repeat(16), kind: "transfer"}), at: 0};
        compare(Ongoing.momentOfUpdate(null, ring, 5, 4000).outcome, "incoming");
        compare(Ongoing.momentOfUpdate(ring, ring, 5, 4000), null, "once");
        compare(Ongoing.momentOfUpdate(null, phoneCall("a", "dialing"), 5, 4000), null);
        compare(Ongoing.momentOfUpdate(null, active, 5, 4000), null);
        compare(Ongoing.momentOfEnd(ring, 5), null);
        // It comes before what is shown, which comes back after it.
        const m = Ongoing.momentOfUpdate(null, ring, 5, 4000);
        let state = Ongoing.offer(Ongoing.offer(Ongoing.noMoments(), done, true, 3, 1), m, true, 3, 5);
        compare([state.shown.id, state.queue.map(q => q.id)], [ring.id, [done.id]]);
        const second = Ongoing.momentOfUpdate(null, phoneCall("c", "ringing"), 6, 4000);
        state = Ongoing.offer(state, second, true, 3, 6);
        compare([state.shown.id, state.queue.length], [ring.id, 2], "the first call keeps its place");
        const both = Ongoing.apply(Ongoing.apply(Ongoing.empty(), ring), phoneCall("c", "ringing"));
        compare(Ongoing.settle(state, both, 7), state, "nothing changed");
        state = Ongoing.settle(state, Ongoing.apply(both, active), 8);
        compare([state.shown.id, state.queue.map(q => q.id)], [done.id, ["c".repeat(16)]]);
        state = Ongoing.settle(state, Ongoing.apply(Ongoing.empty(), active), 9);
        compare([state.shown.id, state.queue], [done.id, []], "a moment that is no call stays");
        compare(Ongoing.ringing(both, 9).map(x => x.id), [ring.id, "c".repeat(16)]);
        compare(Ongoing.ringing(Ongoing.apply(Ongoing.empty(), Ongoing.parse({id: "a".repeat(16), kind: "call"})), 9), [], "an application's call");
    }

    function test_lingeringItem() {
        // A transfer that ended keeps its item, in its place, while its moment is out; then it goes.
        let s = kept(Ongoing.empty(), {progress: 1});
        s = kept(s, {id: keyB, title: "Second"});
        const m = Ongoing.momentOfEnd(Ongoing.find(s, keyA), now);
        s = Ongoing.end(s, keyA);
        let q = Ongoing.offer(Ongoing.noMoments(), m, true, 3, now);
        const drawn = Ongoing.withLingering(s, q);
        compare(Ongoing.barItems(drawn, 3).map(i => i.id), [keyA, keyB]);
        compare(Ongoing.find(drawn, keyA).ended, true);
        compare(Ongoing.find(drawn, keyA).outcome, "done");
        compare(Ongoing.find(s, keyA), null); // the state itself is not changed
        compare(Ongoing.withLingering(s, Ongoing.next(q, now)), s);
        // A live activity is drawn as it is.
        compare(Ongoing.withLingering(s, Ongoing.offer(Ongoing.noMoments(), {id: keyB, outcome: "incoming", item: Ongoing.find(s, keyB)}, true, 3, now)), s);
    }

    function test_capsuleShows() {
        // The item the pointer rests on wins; on the moment's own item the moment keeps its word.
        const shown = {id: keyA, outcome: "done"};
        compare(Ongoing.capsuleOf(shown, ""), {id: keyA, outcome: "done"});
        compare(Ongoing.capsuleOf(shown, keyB), {id: keyB, outcome: null});
        compare(Ongoing.capsuleOf(shown, keyA), {id: keyA, outcome: "done"});
        compare(Ongoing.capsuleOf(null, keyB), {id: keyB, outcome: null});
        compare(Ongoing.capsuleOf(null, ""), null);
        // After the title: a check (done), the word (stopped), else the item's time or percent.
        const half = parsed({progress: 0.5});
        compare(Ongoing.trailingOf(half, "done", now), {kind: "check"});
        compare(Ongoing.trailingOf(half, "stopped", now), {kind: "word", word: "stopped"});
        compare(Ongoing.trailingOf(half, null, now), {kind: "percent", value: 50});
        compare(Ongoing.trailingOf(parsed({kind: "call", progress: null, started: now - 5000}), "incoming", now), {kind: "time", text: "0:05"});
        // The horizon line: its length the progress; full when done; a timer's span as its time passes; pale and pulsing without
        // an amount; none for a call.
        compare(Ongoing.lineOf(half, null, now), {kind: "fill", value: 0.5});
        compare(Ongoing.lineOf(half, "done", now), {kind: "fill", value: 1});
        compare(Ongoing.lineOf(parsed({kind: "timer", progress: null, started: now - 1000, ends: now + 3000}), null, now), {kind: "fill", value: 0.25});
        compare(Ongoing.lineOf(parsed({progress: null}), null, now), {kind: "pulse"});
        compare(Ongoing.lineOf(parsed({progress: null}), "stopped", now), {kind: "none"});
        compare(Ongoing.lineOf(parsed({kind: "call", progress: null, started: now - 5000}), "incoming", now), {kind: "none"});
    }

    function test_capsulePlace() {
        // Its own tokens (ADR-0074, "Tokens to add"): the menus' corner, never a pill; one row with the menu's padding.
        compare(Tokens.ongoingCapsuleRadius, Tokens.radiusMenu);
        compare(Tokens.ongoingCapsuleRadius, 12);
        verify(Tokens.ongoingCapsuleRadius < Tokens.ongoingCapsuleHeight / 2);
        compare(Tokens.ongoingCapsuleHeight, Tokens.menubarHeight + Tokens.spacingMd);
        compare(Tokens.ongoingCapsuleGap, 4);
        compare(Tokens.ongoingCapsuleMaxWidth, Tokens.ongoingPopoverWidth);
        compare(Tokens.ongoingCapsuleIconSize, 20);
        compare(Tokens.ongoingCapsuleLineThickness, Tokens.dockLineThickness);
        // Width: the row's, at least the item's, at most the popover's.
        compare(Ongoing.capsuleWidth(180, 60, 300), 180);
        compare(Ongoing.capsuleWidth(40, 60, 300), 60);
        compare(Ongoing.capsuleWidth(420, 60, 300), 300);
        // Its leading edge under the item's; shifted only to stay on screen; never centred.
        compare(Ongoing.capsuleX(900, 200, 1920, 19, 18.5), 900);
        compare(Ongoing.capsuleX(1800, 200, 1920, 19, 18.5), 1701.5);
        compare(Ongoing.capsuleX(4, 200, 1920, 19, 18.5), 19);
        verify(Ongoing.capsuleX(900, 200, 1920, 19, 18.5) !== (1920 - 200) / 2);
        // It grows from under the item's centre, on the bar's lower edge.
        compare(Ongoing.sproutOrigin(1800, 40, 1701.5, 200, 4), {x: 118.5, y: -4});
        compare(Ongoing.sproutOrigin(900, 40, 900, 200, 4), {x: 20, y: -4});
        compare(Ongoing.sproutOrigin(100, 40, 300, 200, 4).x, 0);
        // The blur region follows the scale (O6): at 1 it is the capsule; at 0.85 about the origin it shrinks toward it.
        compare(Ongoing.scaledRect(10, 28, 200, 36, {x: 20, y: -4}, 1), {x: 10, y: 28, width: 200, height: 36});
        const r = Ongoing.scaledRect(10, 28, 200, 36, {x: 20, y: -4}, 0.85);
        fuzzyCompare(r.x, 13, 1e-9);
        fuzzyCompare(r.y, 27.4, 1e-9);
        fuzzyCompare(r.width, 170, 1e-9);
        fuzzyCompare(r.height, 30.6, 1e-9);
    }

    // The popup holding the capsule: within the screen, from the bar's top, the shadow's reach round it, and its left edge and
    // the capsule's on the device grid at 1, 1.25 and 2 (ADR-0073; tst_pixelgrid's walk of positions).
    function test_capsuleFrameOnTheGrid() {
        compare(Ongoing.gridStep(1), 1);
        compare(Ongoing.gridStep(1.25), 4);
        compare(Ongoing.gridStep(1.5), 2);
        compare(Ongoing.gridStep(2), 1);
        compare(Ongoing.gridStep(0), 1);
        const margin = Tokens.shadowMenuBlur + Tokens.shadowMenuOffsetY;
        const top = Tokens.menubarHeight + Tokens.ongoingCapsuleGap;
        for (const ratio of [1, 1.25, 2]) {
            for (let item = 0; item < 1920; item += 37) {
                // The bar's items are on the device grid (ADR-0073 P2); so is the capsule's width.
                const itemX = PixelGrid.snap(item, ratio);
                const w = PixelGrid.snapUp(173.3, ratio);
                const x = PixelGrid.snap(Ongoing.capsuleX(itemX, w, 1920, Tokens.menubarInsetLeft, Tokens.menubarInsetRight), ratio);
                const f = Ongoing.frame(x, w, top, Tokens.ongoingCapsuleHeight, 1920, margin, ratio);
                const where = " (ratio " + ratio + ", item " + item + ")";
                verify(f.left >= 0 && f.left + f.width <= 1920, "within the screen" + where);
                verify(Number.isInteger(f.left) && Number.isInteger(f.width) && Number.isInteger(f.height), "whole logical pixels" + where);
                verify(PixelGrid.onGrid(f.left, ratio), "the popup's edge on the grid" + where);
                verify(PixelGrid.onGrid(f.left + f.capsuleX, ratio), "the capsule's edge on the grid" + where);
                verify(PixelGrid.onGrid(top, ratio) && PixelGrid.onGrid(top + Tokens.ongoingCapsuleHeight, ratio), "its top and bottom on the grid" + where);
                verify(f.capsuleX >= 0 && f.capsuleX + w <= f.width, "the capsule inside its popup" + where);
                verify(f.height >= top + Tokens.ongoingCapsuleHeight + margin, "room for the shadow under it" + where);
                // The shadow's reach on each side, unless the screen's edge comes first.
                verify(f.capsuleX >= Math.min(margin, x) - 1e-9, "room for the shadow on the left" + where);
                verify(f.width - f.capsuleX - w >= Math.min(margin, 1920 - x - w) - 1, "room for the shadow on the right" + where);
            }
        }
    }
}
