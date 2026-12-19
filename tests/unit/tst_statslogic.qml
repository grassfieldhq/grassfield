import QtQuick
import QtTest
import "../../shell/services/StatsLogic.js" as Logic

// The System Stats readings (shell/services/StatsLogic.js; docs/specs/menubar.md item 6, "System Stats"): the parsers of /proc
// and of the tools the sampler streams, and the arithmetic between two samples. Pure, headless.
TestCase {
    name: "StatsLogic"

    function test_cpu() {
        const a = Logic.parseCpu("cpu  100 20 30 800 50 0 10 0 0 0\ncpu0 1 2 3 4\n");
        compare(a.user, 120);
        compare(a.system, 40);
        compare(a.idle, 850);
        compare(a.total, 1010);
        const b = Logic.parseCpu("cpu  160 20 50 900 50 0 10 0 0 0\n");
        const s = Logic.cpuShares(a, b);
        fuzzyCompare(s.user, 60 / 180, 1e-9);
        fuzzyCompare(s.system, 20 / 180, 1e-9);
        compare(Logic.cpuShares(a, a).user, 0);
        compare(Logic.cpuShares(null, b).system, 0);
        compare(Logic.parseCpu("intr 1 2 3"), null);
        compare(Logic.parseCpu("cpu  1 2 x 4"), null);
        compare(Logic.parseCpu(undefined), null);
    }

    function test_memory() {
        const m = Logic.parseMemory("MemTotal:       32000000 kB\nMemFree:         1000000 kB\nMemAvailable:   20000000 kB\nCached:          8000000 kB\nSwapTotal:       4000000 kB\nSwapFree:        3000000 kB\n");
        compare(m.total, 32000000);
        compare(m.used, 12000000);
        compare(m.cached, 8000000);
        compare(m.swapTotal, 4000000);
        compare(m.swapUsed, 1000000);
        const noSwap = Logic.parseMemory("MemTotal: 1000 kB\nMemAvailable: 400 kB\nSwapTotal: 0 kB\nSwapFree: 0 kB\n");
        compare(noSwap.swapUsed, 0);
        compare(Logic.parseMemory("MemFree: 10 kB\n"), null);
    }

    // Virtual interfaces (loopback, container bridges, veths, VPN tunnels) are not counted: their packets cross a physical one.
    function test_netCountsTheMachinesOwnInterfaces() {
        const text = "Inter-|   Receive                                                |  Transmit\n"
            + " face |bytes    packets errs drop fifo frame compressed multicast|bytes    packets errs drop fifo colls carrier compressed\n"
            + "    lo: 5000 10 0 0 0 0 0 0 5000 10 0 0 0 0 0 0\n"
            + "enp5s0: 1000 10 0 0 0 0 0 0 200 3 0 0 0 0 0 0\n"
            + "wlan0: 300 2 0 0 0 0 0 0 40 1 0 0 0 0 0 0\n"
            + "docker0: 7000 1 0 0 0 0 0 0 7000 1 0 0 0 0 0 0\n"
            + "vethab12: 7000 1 0 0 0 0 0 0 7000 1 0 0 0 0 0 0\n"
            + "wg0: 7000 1 0 0 0 0 0 0 7000 1 0 0 0 0 0 0\n";
        const n = Logic.parseNet(text);
        compare(n.rx, 1300);
        compare(n.tx, 240);
        compare(Logic.parseNet("    lo: 1 1 0 0 0 0 0 0 1 1 0 0 0 0 0 0\n"), null);
    }

    // Whole disks only: a partition's sectors are already its disk's.
    function test_disksCountWholeDisksOnly() {
        const text = " 259       0 nvme0n1 100 0 2000 0 50 0 1000 0 0 0 0\n"
            + " 259       1 nvme0n1p1 100 0 2000 0 50 0 1000 0 0 0 0\n"
            + "   8       0 sda 10 0 10 0 10 0 10 0 0 0 0\n"
            + "   8       1 sda1 10 0 10 0 10 0 10 0 0 0 0\n"
            + "   7       0 loop0 10 0 999 0 10 0 999 0 0 0 0\n";
        const d = Logic.parseDisks(text);
        compare(d.read, (2000 + 10) * 512);
        compare(d.written, (1000 + 10) * 512);
        compare(Logic.parseDisks("   7       0 loop0 10 0 10 0 10 0 10 0 0 0 0\n"), null);
    }

    function test_rate() {
        compare(Logic.rate(1000, 3000, 2), 1000);
        compare(Logic.rate(3000, 1000, 2), 0, "a counter that went back (an interface went away) is no negative rate");
        compare(Logic.rate(0, 1000, 0), 0);
    }

    function test_gpu() {
        const g = Logic.parseGpu("37, 2048, 16376, 54, 81.25, NVIDIA GeForce RTX 5080");
        fuzzyCompare(g.load, 0.37, 1e-9);
        compare(g.memUsed, 2048);
        compare(g.memTotal, 16376);
        compare(g.temperature, 54);
        compare(g.power, 81.25);
        compare(g.name, "NVIDIA GeForce RTX 5080");
        const na = Logic.parseGpu("12, 100, 200, 40, [N/A], Some, Card");
        verify(isNaN(na.power));
        compare(na.name, "Some,Card");
        compare(Logic.parseGpu("[N/A], 1, 2, 3, 4, Card"), null);
        compare(Logic.parseGpu("not a line"), null);
    }

    function test_top() {
        const rows = ["   1234 user      20   0 1000000 200000  10000 R  85.3   1.2   1:23.45 firefox",
            "   5678 user      20   0 1000000 200000  10000 S  12.0   0.5   0:01.00 Web Content",
            "garbage",
            "     42 root      20   0       0      0      0 I   1.0   0.0   0:00.10 kworker/0:1\u0007"];
        const p = Logic.parseTop(rows, 5);
        compare(p.length, 3);
        compare(p[0].pid, 1234);
        compare(p[0].name, "firefox");
        compare(p[0].cpu, 85.3);
        compare(p[1].name, "Web Content");
        compare(p[2].name, "kworker/0:1", "control characters are dropped from a name");
        compare(Logic.parseTop(rows, 1).length, 1);
        compare(p[0].resident, 200000, "RES in KiB");
        compare(Logic.parseTop(["  9 user 20 0 3448956   1.8g  27812 R 101.2 5.8 0:45.31 v3"], 1)[0].resident, 1.8 * 1048576, "a scaled RES");
        compare(Logic.residentKib("842480"), 842480);
        compare(Logic.residentKib("2.5m"), 2560);
        verify(isNaN(Logic.residentKib("-")));
    }

    function test_df() {
        const d = Logic.parseDf(["Filesystem 1-blocks Used Available Capacity Mounted on",
            "tmpfs 6520434688 2998272 6517436416 1% /run",
            "/dev/nvme0n1p5 983151079424 745345806336 187788849152 80% /",
            "/dev/nvme0n1p5 983151079424 745345806336 187788849152 80% /home",
            "/dev/nvme0n1p1 205520896 6588416 198932480 4% /boot/efi",
            "/dev/loop0 450887680 450887680 0 100% /snap/blender/7998",
            "/dev/sdb1 1000 500 500 50% /media/My Disk"]);
        compare(d.map(x => x.mount), ["/", "/boot/efi", "/media/My Disk"], "own disks once, a mount point with a space kept");
        compare(d[0].used, 745345806336);
        compare(d[0].free, 187788849152);
        compare(d[0].size, 983151079424);
        compare(Logic.parseDf(null), []);
    }

    function test_topBy() {
        const ps = [{pid: 1, cpu: 50, gpu: 0, memory: 1}, {pid: 2, cpu: 10, gpu: 80, memory: 2}, {pid: 3, cpu: 10, gpu: null, memory: 9}];
        compare(Logic.topBy(ps, "cpu", 3).map(p => p.pid), [1, 2, 3], "ties keep top's order");
        compare(Logic.topBy(ps, "gpu", 2).map(p => p.pid), [2, 1], "an unknown share counts as 0");
        compare(Logic.topBy(ps, "memory", 1).map(p => p.pid), [3]);
        compare(Logic.topBy(ps, "bogus", 1).map(p => p.pid), [1], "an unknown key sorts by processor");
        compare(Logic.topBy(ps, "memory", 3, true).map(p => p.pid), [1, 2, 3], "reversed: lowest first");
        compare(Logic.topBy(null, "cpu", 3), []);
    }

    function test_history() {
        let h = [];
        for (let i = 0; i < 5; i++)
            h = Logic.push(h, i, 3);
        compare(h, [2, 3, 4]);
        compare(Logic.peak([1, 5, 2], 0), 5);
        compare(Logic.peak([1, 2], 10), 10, "a quiet history keeps the floor as its full height");
        compare(Logic.peak([], 0), 0);
    }

    function test_scaled() {
        compare(Logic.scaled(0).unit, "B");
        compare(Logic.scaled(999).value, 999);
        const k = Logic.scaled(1500);
        compare(k.unit, "KB");
        compare(k.value, 1.5);
        compare(k.decimals, 1);
        const m = Logic.scaled(250e6);
        compare(m.unit, "MB");
        compare(m.value, 250);
        compare(m.decimals, 0);
        compare(Logic.scaled(-5).value, 0);
        compare(Logic.scaled(NaN).value, 0);
    }

    // nvidia-smi pmon's per-process share of the card, joined to top's rows by pid.
    function test_gpuShares() {
        compare(Logic.parsePmon("# gpu         pid   type     sm    mem    enc    dec    jpg    ofa    command"), null);
        compare(Logic.parsePmon("# Idx           #    C/G      %      %      %      %      %      %    name"), null);
        compare(Logic.parsePmon("    0       4632     G     28      2      -      -      -      -    Hyprland"), {pid: 4632, load: 28});
        compare(Logic.parsePmon("    0       2900     C      -      -      -      -      -      -    vscribe"), {pid: 2900, load: 0}, "no sample reads 0");
        compare(Logic.parsePmon("    0          -     -      -      -      -      -      -      -    -"), null, "an idle card's empty line");
        compare(Logic.parsePmon(""), null);
        const top = [{pid: 4632, name: "Hyprland", cpu: 12, memory: 1.5}, {pid: 9, name: "bash", cpu: 1, memory: 0.1}];
        compare(Logic.withGpu(top, {4632: 28}).map(p => p.gpu), [28, 0], "a process the card does not list uses none of it");
        compare(Logic.withGpu(top, null).map(p => p.gpu), [null, null], "no card reading, no figure");
        compare(Logic.withGpu(top, {4632: 28})[0].memory, 1.5, "top's fields are kept");
    }
}
