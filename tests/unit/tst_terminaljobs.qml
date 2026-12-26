import QtQuick
import QtTest
import "../../shell/overlay/TerminalJobs.js" as Jobs

// The commands named before a restart, a shutdown or a log out (A1-26): those that run in an open terminal.
TestCase {
    name: "TerminalJobs"

    // foot (500) with bash (501) running rsync (540); foot (600) with zsh (601) at its prompt; foot (700) whose only program is btop (701);
    // a terminal of an editor (800, 801) with bash (802) running sudo pacman (820); a service (900) with a tty of its own.
    readonly property string ps: "    1     0     1    -1     1 /sbin/init\n"
        + "  500     1   500    -1   500 foot\n  501   500   501   540   501 bash\n  540   501   540   540   501 rsync -a /home /mnt\n  541   540   540   540   501 rsync -a /home /mnt\n"
        + "  600     1   600    -1   600 foot\n  601   600   601   601   601 -zsh\n"
        + "  700     1   700    -1   700 foot btop\n  701   700   701   701   701 btop\n"
        + "  800     1   800    -1   800 /usr/lib/code/code\n  801   800   800    -1   800 /usr/lib/code/code --type=ptyHost\n  802   801   802   820   802 /usr/bin/bash --init-file x\n  820   802   820   820   802 sudo -E pacman -Syu\n"
        + "  900     1   900   910   900 bash\n  910   900   910   910   900 vim notes\n"

    function test_whatRuns() {
        compare(Jobs.running(ps, [500, 600, 700, 800]).join("|"), "rsync|pacman");
        compare(Jobs.running(ps, [600, 700]).length, 0, "a prompt and a terminal's own program lose no command");
        compare(Jobs.running(ps, []).length, 0);
        compare(Jobs.running(ps, [0, 1, 500]).join(), "rsync", "an unknown process is not every process");
        compare(Jobs.running("", [500]).length, 0);
    }

    function test_names_data() {
        return [
            {tag: "path", args: "/usr/bin/tar -cf a.tar b", want: "tar"},
            {tag: "sudo", args: "sudo -E pacman -Syu", want: "pacman"},
            {tag: "script", args: "/bin/bash ./sauvegarde.sh /mnt", want: "sauvegarde.sh"},
            {tag: "python", args: "python3 -u train.py", want: "train.py"},
            {tag: "env", args: "env LANG=C make", want: "make"},
            {tag: "alone", args: "python3", want: "python3"},
            {tag: "tmux", args: "tmux: client", want: "tmux"},
            {tag: "empty", args: "", want: ""}
        ];
    }

    function test_names(data) {
        compare(Jobs.nameOf(data.args), data.want);
    }

    function test_sentence() {
        compare(Jobs.sentence(["a", "b"]), "a, b");
        compare(Jobs.sentence(["a", "b", "c", "d"]), "a, b, c…");
    }
}
