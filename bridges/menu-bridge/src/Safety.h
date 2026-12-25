#pragma once

// Start-up guards of grassfield-menu-bridge (master-prompt §3 R3, ADR-0008 "Development").
//
// Owning com.canonical.AppMenu.Registrar makes Qt and Chromium hide their in-window menu bars. On the owner's
// real session bus during development that would strip the menus of every Qt/Chromium app of the owner's
// session, so in a development run (devRun below) the bridge refuses the default session bus (/run/user/<uid>/bus).

#include <QByteArray>
#include <QString>

namespace gf::menubridge {

    // The run mode (ADR-0019), the rule every Grassfield component uses, read by the bridge itself (a process boundary):
    // a development run is GRASSFIELD_DEV == "1" while GRASSFIELD_SESSION != "1"; only the exact string "1" counts.
    // A GRASSFIELD_DEV=1 that leaked into a Grassfield session changes nothing: the bridge runs as in any session
    // (before, it took the development branch, refused the session's default bus and global menus stopped). The values
    // are the raw environment strings (unset reads as empty). Shared vectors: tests/fixtures/run-mode-vectors.json.
    bool devRun(const QByteArray& devValue, const QByteArray& sessionValue);

    // A Grassfield session: GRASSFIELD_SESSION == "1".
    bool sessionRun(const QByteArray& sessionValue);

    // The identity of a pid namespace from the target of a /proc/<pid>/ns/pid link ("pid:[4026531836]"): its inode; 0
    // when the text is not of that form.
    quint64 pidNamespaceInode(const QByteArray& linkTarget);

    // A process the bridge may serve a registrar menu for (ADR-0008 amendment 2026-10-25): it is in the bridge's own pid
    // namespace, the same namespace and not merely one as deep (/proc/<pid>/ns/pid and /proc/self/ns/pid name the same
    // inode; review of 9ba1d40). A sandbox with its own pid namespace is refused, and so is a process whose link cannot be read
    // (gone, or not the user's); a Flatpak application is served through its own proxy only (speaksFor).
    bool inBridgePidNamespace(qint64 pid);

    // Whether the process behind a bus name may speak for a window's process: it is that process, or the D-Bus proxy of the same
    // Flatpak application. A sandboxed application reaches the bus through its own xdg-dbus-proxy, so the bus knows the proxy's
    // pid and the compositor the application's: Flatpak puts both in the one transient scope of that run
    // ("app-flatpak-<id>-<instance>.scope"), which nothing outside it can enter. Any other pair is refused.
    bool speaksFor(qint64 busPid, qint64 windowPid);
    // The process runs in the scope Flatpak made for it (its proxy may register a menu later).
    bool inFlatpakRun(qint64 pid);
    // The path of the Flatpak scope a /proc/<pid>/cgroup text names; empty for any other process.
    QByteArray flatpakScope(const QByteArray& cgroup);
    // Pure part of speaksFor: the proxy's executable, and the two processes' cgroup texts.
    bool sameFlatpakRun(const QString& busExe, const QByteArray& busCgroup, const QByteArray& windowCgroup);

    // True when DBUS_SESSION_BUS_ADDRESS `address` is (or falls back to) the user's default session bus: empty
    // (libdbus then uses $XDG_RUNTIME_DIR/bus), any "unix:" entry with path=/run/user/<uid>/bus or runtime=yes,
    // or an "autolaunch:" entry. A private bus (dbus-run-session, dbus-daemon --address=unix:tmpdir=...) is false.
    bool isDefaultSessionBus(const QString& address, uint uid);

    // The bridge socket: `overridePath` (GRASSFIELD_MENU_BRIDGE_SOCKET) when set, else
    // <runtimeDir>/grassfield/menu-bridge.sock; empty when neither is usable (relative paths are refused).
    QString socketPath(const QString& overridePath, const QString& runtimeDir);

    // An AF_UNIX path fits sockaddr_un.sun_path (107 bytes plus the terminating NUL).
    bool fitsSocketPath(const QString& path);

    // Creates the socket's directory with mode 0700 if needed. An existing directory must be a real directory (not
    // a symlink) owned by this user; group/other permission bits are removed. Returns an error text, empty on success.
    QString prepareSocketDirectory(const QString& socketPath);

} // namespace gf::menubridge
