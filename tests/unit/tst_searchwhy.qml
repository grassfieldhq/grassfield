import QtQuick
import QtTest
import "../../shell/search/Why.js" as Why

// Why.js (ADR-0094 D-11, docs/specs/diagnosis.md): the diagnosis, from the text why-measure.sh prints.
TestCase {
    name: "SearchWhy"

    readonly property var calm: ({windows: [], notResponding: [], lowPower: false, network: "online", wifi: null})

    // A machine of 4 cores that was measured over 800 ticks (2 s). `o` changes one thing.
    function text(o) {
        const v = Object.assign({idle: 700, procs1: [], procs2: [], hot1: "4", hot2: "4", available: 8000000, memory: "0.00", io: "0.00", pressure: true, space: "90000000 250000000 /", crashes: "[]", end: "@end"}, o ?? {});
        const list = rows => rows.join("\n");
        return ["@cpu1", "cpu  1000 0 0 5000 0 0 0 0 0 0", "@procs1", list(v.procs1), "@hot1", v.hot1, "@cpu2", "cpu  " + (1000 + 800 - v.idle) + " 0 0 " + (5000 + v.idle) + " 0 0 0 0 0 0",
            "@procs2", list(v.procs2), "@hot2", v.hot2, "@cores", "4", "@pagesize", "4096", "@memory", "MemTotal: 16000000 kB", "MemAvailable: " + v.available + " kB", "@pressure"].concat(
            v.pressure ? ["cpu some avg10=1.00 avg60=0.00 avg300=0.00 total=1", "memory some avg10=" + v.memory + " avg60=0.00 avg300=0.00 total=1", "io some avg10=" + v.io + " avg60=0.00 avg300=0.00 total=1"] : [],
            ["@space", v.space, "@crashes", v.crashes, v.end]).join("\n") + "\n";
    }

    function found(o, ctx) {
        return Why.findings(Why.parse(text(o), 2), Object.assign({}, calm, ctx ?? {}));
    }

    function kinds(o, ctx) {
        return found(o, ctx).map(f => f.kind);
    }

    function test_asks_data() {
        const yes = ["why is it slow?", "Why is my computer so slow", "pourquoi ça rame ?", "pourquoi c’est lent", "mon ordi est très lent", "everything freezes", "WHY SO LAGGY"];
        const no = ["slow", "lent", "", "?", "why", "slowmotion clip", "pourquoi", "open firefox", "volume 40", "a slow line that goes on and on and on and is a whole text that nobody asks"];
        return yes.map(q => ({tag: q, q: q, yes: true})).concat(no.map(q => ({tag: "not: " + q, q: q, yes: false})));
    }

    function test_asks(data) {
        compare(Why.asks(data.q), data.yes);
    }

    function test_parse() {
        const s = Why.parse(text({procs1: ["10 1 5 100 - init"], procs2: ["10 1 5 100 - init", "11 10 7 200 300 a b) c"]}), 2);
        compare([s.cores, s.pageKb, s.ticks, Math.round(s.busy), s.seconds], [4, 4, 800, 13, 2]);
        compare(s.now.get(11).name, "a b) c");
        compare([s.now.get(10).io, s.now.get(11).io], [null, 300]);
        compare(Why.parse(text({end: ""}), 2), null, "a script cut before its end says nothing");
        compare(Why.parse("", 2), null);
        compare(Why.parse("@cpu1\ncpu 1 2 3 4 5\n@cpu2\ncpu 1 2 3 4 5\n@end\n", 2), null, "no time passed");
        compare(Why.parse(text({crashes: "not json"}), 2).crashes, []);
        compare(Why.parse(text({space: "10 100 /\n10 100 /home/a"}), 2).space.length, 1, "one disk is said once");
        compare(Why.parse(text({space: "10 100 /\n20 200 /home/a b"}), 2).space[1].path, "/home/a b");
    }

    function test_nothing() {
        compare(kinds(), []);
    }

    // Each finding at its limit, and not just under it.
    function test_limits_data() {
        return [
            {tag: "processor", at: {idle: 120}, under: {idle: 121}, kind: "cpu"},
            {tag: "memory", at: {memory: "10.00"}, under: {memory: "9.99"}, kind: "memoryWait"},
            {tag: "memory without pressure", at: {pressure: false, available: 799999}, under: {pressure: false, available: 800000}, kind: "memoryFull"},
            {tag: "disk", at: {io: "20.00"}, under: {io: "19.99"}, kind: "diskWait"},
            {tag: "space, small disk", at: {space: "4999 100000 /"}, under: {space: "5000 100000 /"}, kind: "space"},
            {tag: "space, large disk", at: {space: "10485759 900000000 /"}, under: {space: "10485760 900000000 /"}, kind: "space"},
            {tag: "heat", at: {hot2: "5"}, under: {hot2: "4"}, kind: "heat"},
            {tag: "crash", at: {crashes: '[{"exe":"/usr/lib/firefox/firefox"}]'}, under: {crashes: "[]"}, kind: "crashed"}
        ];
    }

    function test_limits(data) {
        compare(kinds(data.at), [data.kind]);
        compare(kinds(data.under), []);
    }

    function test_theMachineDoesNotSay() {
        compare(kinds({hot1: "", hot2: "", pressure: false}), [], "no heat counter, no pressure");
        compare(kinds({pressure: false}, {network: "none"}), [], "no network service");
    }

    function test_context() {
        compare(kinds({}, {lowPower: true}), ["lowPower"]);
        compare(kinds({}, {network: "offline", wifi: 10}), ["offline"], "not weak too");
        compare([kinds({}, {wifi: 34}), kinds({}, {wifi: 35})], [["weakWifi"], []]);
        compare(found({}, {notResponding: ["org.x"]})[0].program, {app: "org.x"});
    }

    // The app of a window owns the processes it started; a command typed in a terminal is itself; a thread of the kernel is the system.
    function test_programs() {
        const before = ["2 0 0 0 - kthreadd", "50 2 0 0 - kworker/0:1", "100 1 10 1000 0 firefox", "101 100 10 1000 0 Isolated Web Co", "102 101 0 1000 0 Web Content",
            "200 1 0 100 0 foot", "201 200 0 100 0 fish", "202 201 0 100 0 make", "203 202 0 100 0 cc1plus", "300 1 0 100 - backupd"];
        const after = before.map(l => l.replace("101 100 10 1000 0", "101 100 170 1000 4000000").replace("102 101 0", "102 101 40").replace("203 202 0", "203 202 80").replace("50 2 0", "50 2 8"));
        const windows = [{pid: 100, cls: "firefox"}, {pid: 200, cls: "foot"}];
        const all = Why.programs(Why.parse(text({procs1: before, procs2: after}), 2), windows);
        const by = k => all.find(p => p.key === k);
        compare([by("app firefox").cpu, by("app firefox").core, by("app firefox").memoryKb, by("app firefox").io], [25, 80, 12000, 2000000]);
        compare([by("name make").cpu, by("name make").memoryKb], [10, 800]);
        compare(by("app foot").cpu, 0);
        compare([by("kernel").cpu, by("kernel").kernel], [1, true]);
        compare(by("name backupd").name, "backupd");
        // The heaviest is named.
        const busy = found({idle: 100, procs1: before, procs2: after, io: "30.00", memory: "12.00"}, {windows: windows});
        compare(busy.map(f => [f.kind, f.program.app]), [["memoryWait", "firefox"], ["cpu", "firefox"], ["diskWait", "firefox"]]);
        // Another user's program is counted for the processor, and never for the disk (its bytes cannot be read).
        compare(by("name backupd").io, 0);
    }

    function test_oneCore() {
        const p = {procs1: ["9 1 0 10 0 solver"], procs2: ["9 1 180 10 0 solver"]};
        const f = found(p)[0];
        compare([f.kind, Math.round(f.value), f.program.name], ["oneCore", 90, "solver"]);
        compare(kinds({procs1: ["9 1 0 10 0 solver"], procs2: ["9 1 179 10 0 solver"]}), []);
        compare(kinds(Object.assign({idle: 50}, p)), ["cpu"], "not said twice when the whole processor is busy");
        compare(kinds({procs1: ["9 2 0 10 0 kworker"], procs2: ["9 2 200 10 0 kworker"]}), [], "a thread of the kernel is not a program");
    }

    // A process that started during the sample has no measure of its own yet; a reused number never counts backwards.
    function test_newAndReused() {
        const all = Why.programs(Why.parse(text({procs1: ["9 1 500 10 90 old"], procs2: ["9 1 3 10 5 new", "12 1 300 10 80 fresh"]}), 2), []);
        compare(all.map(p => [p.name, p.cpu, p.io]), [["new", 0, 0], ["fresh", 0, 0]]);
    }

    function test_crashes() {
        const c = found({crashes: JSON.stringify(["/usr/bin/a", "/opt/b", "/opt/b (deleted)", "", "/x/c", "/x/d"].map(e => ({exe: e})).concat([null, {}]))});
        compare(c.map(f => [f.program.name, f.value]), [["b", 2], ["a", 1], ["c", 1]], "the three that closed the most");
    }

    function test_command() {
        compare(Why.command([]), "");
        compare(Why.command([{kind: "heat"}, {kind: "crashed"}]), "");
        compare(Why.command([{kind: "heat"}, {kind: "space"}, {kind: "cpu"}]), "storage", "the first finding that has one");
        compare(Why.command([{kind: "lowPower"}]), "power");
        // Every kind the diagnosis finds is known here, or has nothing to open.
        for (const kind of ["notResponding", "memoryWait", "memoryFull", "cpu", "diskWait", "oneCore", "offline", "weakWifi"])
            verify(Why.command([{kind: kind}]) !== "", kind);
    }

    // A loop in the parents (a file read while numbers are reused) ends.
    function test_loop() {
        const s = Why.parse(text({procs2: ["7 8 0 1 0 a", "8 7 0 1 0 b"]}), 2);
        compare(Why.owner(7, s.now, []).name, "a");
    }

    // ---- in plain words ----

    function test_explainsOnlyWhatIsFoundAndNeverShortOfMemory() {
        verify(!Why.explains([]));
        verify(Why.explains([{kind: "cpu"}, {kind: "crashed"}]));
        verify(!Why.explains([{kind: "cpu"}, {kind: "memoryWait"}]));
        verify(!Why.explains([{kind: "memoryFull"}]));
    }

    function test_requestHoldsTheFindingsOnly() {
        const text = Why.request(["The disk is almost full.", "x is not responding."]);
        compare(text.split("\n").filter(l => l.startsWith("- ")), ["- The disk is almost full.", "- x is not responding."]);
        verify(text.indexOf("Use only what was measured") > 0);
    }
}
