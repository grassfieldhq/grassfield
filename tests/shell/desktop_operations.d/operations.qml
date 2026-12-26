pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.desktop
import qs.services

// The desktop's operations on the real DesktopFiles and a folder that does not exist at the start (tests/shell/desktop_operations.sh).
// Printed: "desktop-operations: PASS" or the failure.
ShellRoot {
    id: root

    readonly property string dir: Quickshell.env("GRASSFIELD_DESKTOP_DIR")
    property int step: 0
    property var failures: []
    // Every path under the desktop folder, relative, folders with a "/" at their end.
    property var seen: []
    property double since: Date.now()
    property var reported: []
    property string renamed: ""
    readonly property string jeu: "[Desktop Entry]\nType=Application\nName=Facture.pdf\nIcon=application-pdf\nPath=/usr\nExec=jeu %U --level \"2 3\" 100%%d\n"

    function check(name: string, ok: bool): void {
        if (!ok)
            failures.push(name);
    }

    DesktopFiles {
        id: files
        onRenameWanted: name => root.renamed = name
    }

    Connections {
        target: Failures

        function onReported(title: string, body: string, section: string, repair: string): void {
            root.reported = root.reported.concat([title]);
        }
    }

    Process {
        id: sh
        property string script: ""
        command: ["sh", "-c", sh.script, "sh", root.dir]
    }
    function run(script: string): void {
        sh.script = script;
        sh.running = true;
    }

    Process {
        id: lister
        command: ["sh", "-c", "cd \"$1\" 2>/dev/null && find . -mindepth 1 -type d -printf '%P/\\n' -o -mindepth 1 -printf '%P\\n'", "sh", root.dir]
        stdout: StdioCollector {
            onStreamFinished: {
                root.seen = text.trim().split("\n").filter(n => n !== "");
                root.advance();
                wait.restart();
            }
        }
    }

    Timer {
        id: wait
        interval: 100
        onTriggered: lister.running = true
    }

    function holds(names: var): bool {
        return root.seen.slice().sort().join("|") === names.slice().sort().join("|") && files.busy.length === 0;
    }

    function next(): void {
        root.step++;
        root.since = Date.now();
    }

    function advance(): void {
        switch (root.step) {
        case 0:
            if (!files.entriesListed)
                return;
            check("an empty desktop, made and listed", files.names.length === 0);
            files.newFolder();
            return next();
        case 1:
            if (files.names.length !== 1 || files.busy.length > 0)
                return;
            check("the new folder shows and its name is ready to type (" + root.renamed + ")", root.renamed === "untitled folder" && files.isDir("untitled folder"));
            run("mv \"$1/untitled folder\" \"$1/Clients\"; echo new > \"$1/devis.pdf\"; echo photo > \"$1/photo.jpg\"; echo old > \"$1/Clients/devis.pdf\"");
            return next();
        case 2:
            if (!holds(["Clients/", "Clients/devis.pdf", "devis.pdf", "photo.jpg"]) || files.names.length !== 3)
                return;
            files.importInto("Clients", [root.dir + "/photo.jpg"], true);
            return next();
        case 3:
            if (!holds(["Clients/", "Clients/devis.pdf", "Clients/photo.jpg", "devis.pdf"]) || files.lastChange === null || files.lastChange.kind !== "move")
                return;
            files.undo();
            return next();
        case 4:
            if (!holds(["Clients/", "Clients/devis.pdf", "devis.pdf", "photo.jpg"]))
                return;
            check("the move was taken back, and is no longer offered", files.lastChange === null || files.lastChange.kind !== "move");
            files.importInto("Clients", [root.dir + "/devis.pdf"], true);
            return next();
        case 5:
            if (Popups.kind !== "confirm")
                return;
            check("a name the folder holds is asked about (" + Popups.data.title + ")", Popups.data.confirmLabel === "Keep Both" && Popups.data.title.indexOf("devis.pdf") > 0);
            check("and nothing moved meanwhile", root.seen.indexOf("devis.pdf") >= 0);
            Popups.close();
            Power.run("desktopkeepboth", {});
            return next();
        case 6:
            if (!holds(["Clients/", "Clients/devis.pdf", "Clients/devis 2.pdf", "photo.jpg"]))
                return;
            files.duplicate(["photo.jpg"]);
            files.makeAlias(["photo.jpg"]);
            return next();
        case 7:
            if (root.seen.length !== 6)
                return;
            check("the names of a copy and a link", root.seen.indexOf("photo copy.jpg") >= 0 && root.seen.indexOf("photo.jpg link") >= 0);
            files.pasteFromClipboard();
            return next();
        case 8:
            if (files.names.indexOf("Pasted picture.png") < 0 || files.busy.length > 0)
                return;
            check("a pasted picture has its name ready to type", root.renamed === "Pasted picture.png");
            check("nothing failed so far (" + root.reported.join("; ") + ")", root.reported.length === 0);
            // A source that is not there: the copy fails, and is said.
            files.importPaths(["/nowhere/missing.txt"], false, null);
            return next();
        case 9:
            if (root.reported.length !== 1)
                return;
            check("a refused copy is said with its name (" + root.reported[0] + ")", root.reported[0].indexOf("missing.txt") > 0);
            run("printf '[Desktop Entry]\\nType=Application\\nName=Facture.pdf\\nIcon=application-pdf\\nPath=/usr\\nExec=jeu %%U --level \"2 3\" 100%%%%d\\n' > \"$1/jeu.desktop\"");
            return next();
        case 10:
            if (files.names.indexOf("jeu.desktop") < 0)
                return;
            check("a launcher from elsewhere is drawn as a program, under its file name", JSON.stringify(files.launcherLook("jeu.desktop", root.jeu)) === '{"label":"jeu.desktop","icon":"application-x-executable"}');
            files.open("jeu.desktop");
            return next();
        case 11:
            if (Popups.kind !== "confirm")
                return;
            check("a launcher from elsewhere is asked about, under its file name, with its command and its folder (" + Popups.data.title + " " + Popups.data.message + ")", Popups.data.title.indexOf("jeu.desktop") > 0 && Popups.data.message.indexOf("jeu --level \"2 3\" 100%d\n") > 0 && Popups.data.message.indexOf("“/usr”") > 0 && Popups.data.destructive === true);
            // The file says something else while the question is open: what was shown is what starts.
            run("sed -i 's/^Exec=.*/Exec=jeu other/' \"$1/jeu.desktop\"");
            return next();
        case 12:
            if (Date.now() - root.since < 500)
                return;
            Popups.close();
            Power.run("desktoplauncher", {});
            return next();
        case 13:
            if (files.allowedLaunchers.length !== 1)
                return;
            check("an allowed launcher is drawn as it says", JSON.stringify(files.launcherLook("jeu.desktop", root.jeu)) === '{"label":"Facture.pdf","icon":"application-pdf"}');
            run("sed -i 's/^Exec=.*/Exec=jeu %U --level \"2 3\" 100%%d/' \"$1/jeu.desktop\"");
            return next();
        case 14:
            if (Date.now() - root.since < 500)
                return;
            files.open("jeu.desktop");
            return next();
        case 15:
            if (Date.now() - root.since < 1500)
                return;
            check("allowed once, it is not asked about again", Popups.kind === "");
            run("sed -i 's/^Path=.*/Path=\\/tmp/' \"$1/jeu.desktop\"");
            return next();
        case 16:
            if (Date.now() - root.since < 500)
                return;
            files.open("jeu.desktop");
            return next();
        case 17:
            if (Popups.kind !== "confirm")
                return;
            Popups.close();
            // The folder goes and comes back while the session runs.
            run("rm -rf \"$1\"");
            return next();
        case 18:
            if (root.seen.length > 0 || Date.now() - root.since < 500)
                return;
            files.newFolder();
            return next();
        case 19:
            if (files.names.join() !== "untitled folder" || files.busy.length > 0)
                return;
            console.log(root.failures.length === 0 ? "desktop-operations: PASS" : "desktop-operations: FAIL " + root.failures.join("; "));
            return Qt.exit(root.failures.length === 0 ? 0 : 1);
        }
    }

    Component.onCompleted: lister.running = true

    Timer {
        interval: 500
        repeat: true
        running: true
        onTriggered: {
            if (Date.now() - root.since > 15000) {
                console.log("desktop-operations: FAIL (step " + root.step + ", folder " + JSON.stringify(root.seen) + ", listed " + JSON.stringify(files.names) + ", popup " + Popups.kind + ", said " + JSON.stringify(root.reported) + ") " + root.failures.join("; "));
                Qt.exit(1);
            }
        }
    }
}
