pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.lib
import qs.platform

// Session power actions behind confirmation dialogs. In the nested dev session
// (GRASSFIELD_DEV=1) sleep, restart and shut down never reach systemctl: they would act on the
// owner's real machine. Log out only ends the nested compositor.
Singleton {
    id: root

    readonly property bool dev: Mode.dev

    function systemctl(verb: string): void {
        if (dev) {
            console.warn("grassfield-shell: dev session, suppressed `systemctl " + verb + "`");
            return;
        }
        Quickshell.execDetached(["systemctl", verb]);
    }

    // Hibernate (A11-41): offered only where the computer can (systemd's own answer, CanHibernate) and hibernation is set up (Omarchy's
    // check: swap as large as the memory, the resume hook; Settings > Battery sets it up). Read at the start and each time the Grassfield
    // menu opens, for the next one.
    property bool canHibernate: false
    function readHibernate(): void {
        if (!dev && !hibernateCheck.running)
            hibernateCheck.running = true;
    }
    Component.onCompleted: root.readHibernate()
    readonly property Process hibernateCheck: Process {
        command: ["sh", "-c", "command -v omarchy-hibernation-available >/dev/null && omarchy-hibernation-available && ! omarchy-sleep-disabled && [ \"$(timeout 5 busctl --system call org.freedesktop.login1 /org/freedesktop/login1 org.freedesktop.login1.Manager CanHibernate)\" = 's \"yes\"' ]"]
        // qmllint disable signal-handler-parameters
        onExited: code => root.canHibernate = code === 0
        // qmllint enable signal-handler-parameters
    }

    // The lock before sleep locks before this one too (security process). A refusal is said.
    function hibernateNow(): void {
        if (dev) {
            Popups.notice(qsTr("Hibernate"), qsTr("Development session: Hibernate is disabled here so it cannot turn off your real computer."), "moon");
            return;
        }
        hibernate.running = true;
    }
    readonly property Process hibernate: Process {
        command: ["systemctl", "hibernate"]
        // qmllint disable signal-handler-parameters
        onExited: code => {
            // qmllint enable signal-handler-parameters
            if (code !== 0)
                Failures.report("hibernate", "", "systemctl hibernate exited with " + code);
        }
    }

    // Log out, restart and shut down first ask every application to close and wait for the ones that keep their window
    // open to save work (packaging/bin/grassfield-session-end, GF-025). The session only ends when all windows are gone,
    // or when the user chooses "... Anyway" in the notice that names the applications still open. The helper waits up to its
    // timeout for the apps: it runs in a scope of its own (Apps.helperScoped), so a restart of the shell meanwhile, which stops
    // every process left in the shell's unit, never cancels the logout (the stability audit of 2026-11-30, G5).
    function endSession(action: string): void {
        if (dev) {
            console.warn("grassfield-shell: dev session, suppressed grassfield-session-end " + action);
            return;
        }
        ReopenApps.freeze();
        Quickshell.execDetached(Apps.helperScoped(["/usr/lib/grassfield/grassfield-session-end", action], "Grassfield session end"));
    }

    function sleepNow(): void {
        if (dev)
            Popups.notice(qsTr("Sleep"), qsTr("Development session: Sleep is disabled here so it cannot suspend your real computer."), "moon");
        systemctl("suspend");
    }

    // Executes a confirmed action id (see the system menu).
    function run(action: string, args: var): void {
        switch (action) {
        case "restart":
            if (dev)
                Popups.notice(qsTr("Restart"), qsTr("Development session: Restart is disabled here so it cannot reboot your real computer."), "power");
            endSession("restart");
            return;
        case "shutdown":
            if (dev)
                Popups.notice(qsTr("Shut Down"), qsTr("Development session: Shut Down is disabled here so it cannot power off your real computer."), "power");
            endSession("shutdown");
            return;
        case "logout":
            if (dev)
                Compositor.exitSession();
            else
                endSession("logout");
            return;
        case "emptytrash":
            Trash.emptyNow();
            return;
        case "desktopkeepboth":
        case "desktoplauncher":
            // The desktop's own questions (shell/desktop/DesktopFiles.qml).
            DesktopState.confirmed(action);
            return;
        case "clearclipboard":
            // Search's More menu > Clear History… once confirmed (owner decision Q-37): every unpinned item.
            Clipboard.clearHistory();
            return;
        case "forcequit": {
            // One pid (the Force Quit panel) or every process of an app (the Dock menu). Each must still own a window of the
            // class the user chose (ADR-0035 D-3): a pid reused by another process since then is never killed.
            const pids = args.pids ? args.pids : [args.pid];
            const owned = pids.filter(p => NotResponding.stillOwns(p, args.cls ?? ""));
            if (owned.length < pids.length) {
                console.warn("grassfield-shell: force quit refused for a process that no longer owns the app's window");
                Popups.notice(qsTr("Stop an App"), qsTr("The application had already quit."), "close-glyph");
            }
            owned.forEach(p => forceQuit(p));
            return;
        }
        }
        Popups.close();
    }

    // SIGKILL a client by PID (taken from Hyprland window data). Refuses PIDs that are not
    // plain client processes.
    function forceQuit(pid: int): void {
        if (!(pid > 1)) {
            console.warn("grassfield-shell: force quit refused, invalid pid", pid);
            return;
        }
        Quickshell.execDetached(["kill", "-9", String(pid)]);
    }
}
