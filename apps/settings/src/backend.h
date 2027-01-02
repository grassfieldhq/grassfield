#pragma once

#include <QDir>
#include <QHash>
#include <QDBusMessage>
#include <QFileSystemWatcher>
#include <QSet>
#include <QTimer>
#include <QProcessEnvironment>

#include <atomic>
#include <functional>
#include <memory>

#include "busjobs.h"
#include "systembus.h"

#include "chromecaps.h"
#include "droppedfiles.h"
#include <QObject>
#include <QPointer>
#include <QString>
#include <QStringList>
#include <QUrl>
#include <QVariantList>
#include <QVariantMap>

// File and process access for the Settings QML. Deliberately small and generic: all settings logic
// (validation, merge) lives in qml/Store.js.
class Backend : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString configFile READ configFile CONSTANT)
    Q_PROPERTY(QString qtVersion READ qtVersion CONSTANT)
    // The language other programs' names are read in (translationloader.h entryLocale): one app, one name, as in the Dock.
    Q_PROPERTY(QString entryLanguage READ entryLanguage CONSTANT)
    Q_PROPERTY(QString appVersion READ appVersion CONSTANT)
    Q_PROPERTY(QString bindingsFile READ bindingsFile CONSTANT)
    // The shell's capabilities file (apps/chromecaps.h, ADR-0015 Q4b), read from QML through readText() and watch().
    Q_PROPERTY(QString capabilitiesFile READ capabilitiesFile CONSTANT)
    // Settings > Displays (ADR-0031): the state the shell publishes (shell/platform/DisplaysFile.js), read through readText();
    // "" when its directory is not known.
    Q_PROPERTY(QString displaysStateFile READ displaysStateFile CONSTANT)
    // GRASSFIELD_DEV=1: the system sections show state but never act on the owner's machine (systemguard.h).
    Q_PROPERTY(bool devSession READ devSession CONSTANT)
    // Wallpaper (ADR-0016): the helper, its cache, the folder of the Pictures section and the files the shell and this app
    // share. In a dev session everything is under the worktree's .dev (devRoot is the worktree, "" otherwise).
    Q_PROPERTY(QString wallpaperTool READ wallpaperTool CONSTANT)
    Q_PROPERTY(QString wallpaperCache READ wallpaperCache CONSTANT)
    Q_PROPERTY(QString picturesDir READ picturesDir CONSTANT)
    // The shipped photographs (ADR-0040 step 2c): the folder of <id>.jpg and their photos.json.
    Q_PROPERTY(QString wallpaperPhotosDir READ wallpaperPhotosDir CONSTANT)
    Q_PROPERTY(QString devRoot READ devRoot CONSTANT)
    Q_PROPERTY(QString wallpaperStatusFile READ wallpaperStatusFile CONSTANT)
    Q_PROPERTY(QString wallpaperRecentFile READ wallpaperRecentFile CONSTANT)
    // Login Items: the user's autostart folder and the system's (read-only); the applications one can add ($XDG_DATA_HOME and
    // $XDG_DATA_DIRS, each with applications/, the user's first); the session's desktops (XDG_CURRENT_DESKTOP, for OnlyShowIn).
    Q_PROPERTY(QString autostartDir READ autostartDir CONSTANT)
    Q_PROPERTY(QStringList systemAutostartDirs READ systemAutostartDirs CONSTANT)
    Q_PROPERTY(QStringList applicationDirs READ applicationDirs CONSTANT)
    // Default web browser (ADR-0055 D-6): $XDG_CONFIG_HOME, where the session's grassfield-mimeapps.list and the user's mimeapps.list
    // are; and Grassfield's own state folder (runmode.h), where Files' seed keeps default-apps.state.
    Q_PROPERTY(QString xdgConfigDir READ xdgConfigDir CONSTANT)
    Q_PROPERTY(QString grassfieldStateDir READ grassfieldStateDir CONSTANT)
    Q_PROPERTY(QStringList currentDesktops READ currentDesktops CONSTANT)
    // Storage: the folders whose size the pane shows lie in the home.
    Q_PROPERTY(QString homeDir READ homeDir CONSTANT)
    // The account's own folders by what they are for ({documents, downloads, desktop, pictures, music, videos}), as its
    // user-dirs.dirs names them ("Téléchargements" for an account made in French), and its Trash.
    Q_PROPERTY(QVariantMap userFolders READ userFolders CONSTANT)
    // XDG_STATE_HOME (else ~/.local/state): Battery reads Omarchy's remembered power profiles there (read-only).
    Q_PROPERTY(QString stateDir READ stateDir CONSTANT)
    // The account's login name ($USER, else the home folder's name): Sharing > Remote Login's "ssh <user>@<host>" (ADR-0045).
    Q_PROPERTY(QString userName READ userName CONSTANT)
    // Language & Region: Omarchy's language command is installed (found on PATH, not run; Omarchy 4.0.4 has none).
    Q_PROPERTY(bool omarchyLanguage READ omarchyLanguage CONSTANT)
    // Software Update (ADR-0033 d; docs/specs/updates.md U10): the shell's software-update.json (runmode.h stateDir), read
    // through readText() (bounded) and watch(); the shell is its only writer.
    Q_PROPERTY(QString softwareUpdateFile READ softwareUpdateFile CONSTANT)
    // Update Now (U11): Omarchy's floating-terminal launcher and its update command are installed (found on PATH, not run);
    // without them (not an Omarchy system) the pane disables Update Now and says why.
    Q_PROPERTY(bool omarchyUpdate READ omarchyUpdate CONSTANT)
    // Update Now without a terminal (ADR-0033 "Step 3", U24): grassfield-update-run's state, read through readText(); ""
    // without XDG_RUNTIME_DIR. The runner is its only writer.
    Q_PROPERTY(QString softwareUpdateRunFile READ softwareUpdateRunFile CONSTANT)
    // The runner, its root helper and pkexec are installed (checked, not run); without them Update Now opens Omarchy's
    // terminal, as in step 2.
    Q_PROPERTY(bool updateRunner READ updateRunner CONSTANT)
    // The diagnostic report (ADR-0053, /usr/lib/grassfield/grassfield-report) is installed (checked, not run): About shows
    // "Create Diagnostic Report…".
    Q_PROPERTY(bool reportTool READ reportTool CONSTANT)
    Q_PROPERTY(bool fingerprintSetup READ fingerprintSetup CONSTANT)
    Q_PROPERTY(bool backupTool READ backupTool CONSTANT)
    Q_PROPERTY(bool agendaTool READ agendaTool CONSTANT)
    Q_PROPERTY(bool snapshotTool READ snapshotTool CONSTANT)
    Q_PROPERTY(int runningSnapshot READ runningSnapshot CONSTANT)
    // The actions that may wait for a password and still run, tag -> what (polkit actions of busAct, omarchy-language of act:
    // one per tag, busjobs.h InFlight). A page shows its waiting state from it, also when it is opened again while the dialog
    // is up.
    Q_PROPERTY(QVariantMap pendingActions READ pendingActions NOTIFY pendingActionsChanged)
    // The system services' change signals are followed (followBus): the pages refresh on busChanged and stop their polls.
    Q_PROPERTY(bool busSignals READ busSignals NOTIFY busSignalsChanged)
    // The same for Connect's service on the session bus (followBus("connect")).
    Q_PROPERTY(bool connectSignals READ connectSignals NOTIFY connectSignalsChanged)

public:
    explicit Backend(QObject *parent = nullptr);
    ~Backend() override;

    QString configFile() const { return m_configFile; }
    QString qtVersion() const;
    QString entryLanguage() const;
    QString appVersion() const;
    QString bindingsFile() const { return m_bindingsFile; }
    QString capabilitiesFile() const { return grassfield::apps::capabilitiesFile(); }
    QString displaysStateFile() const;
    bool devSession() const { return m_dev; }
    QString wallpaperTool() const { return m_wallpaperTool; }
    QString wallpaperCache() const { return m_wallpaperCache; }
    QString picturesDir() const { return m_picturesDir; }
    QString wallpaperPhotosDir() const { return m_wallpaperPhotosDir; }
    QString devRoot() const { return m_devRoot; }
    QString wallpaperStatusFile() const;
    QString wallpaperRecentFile() const;
    QString autostartDir() const;
    QStringList systemAutostartDirs() const;
    QStringList applicationDirs() const;
    QString xdgConfigDir() const;
    QString grassfieldStateDir() const;
    QStringList currentDesktops() const;
    QVariantMap userFolders() const;
    QString homeDir() const { return QDir::cleanPath(QDir::homePath()); }
    QString stateDir() const
    {
        const QString xdg = qEnvironmentVariable("XDG_STATE_HOME");
        return QDir::cleanPath(xdg.startsWith(QLatin1Char('/')) ? xdg : homeDir() + QStringLiteral("/.local/state"));
    }
    QString userName() const
    {
        const QString user = qEnvironmentVariable("USER");
        return user.isEmpty() ? QDir(homeDir()).dirName() : user;
    }
    bool omarchyLanguage() const;
    QString softwareUpdateFile() const;
    bool omarchyUpdate() const;
    QString softwareUpdateRunFile() const;
    bool updateRunner() const;
    bool reportTool() const;
    QVariantMap pendingActions() const { return m_actions.map(); }
    bool busSignals() const { return m_busSignals; }
    bool connectSignals() const { return m_connectSignals; }

    // Instead of reading the system services every few seconds (the notes of the 2026 audit: wifi.state alone is a round trip
    // per access point and per saved profile, every 4 s), Settings follows their change signals on the system bus:
    // NetworkManager's and UPower's PropertiesChanged, BlueZ's PropertiesChanged, InterfacesAdded and InterfacesRemoved,
    // AccountsService's UserAdded, UserDeleted and Changed (Users, ADR-0077), and on the session bus Connect's Changed and its
    // coming and going (ADR-0103, connectSignals). `what` is "nm", "bt", "power", "accounts" or "connect"; the first call subscribes (the connection is made on a worker; the match rules are added from
    // this thread, which waits for nothing). busChanged(what) follows a change: at once, then at most once per kBusChangeMs while
    // changes keep coming (an access point's strength changes at every scan; kConnectChangeMs for Connect, where someone waits for a
    // code to compare). busSignals turns true once subscribed; until
    // then (no system bus, a test's backend) the pages keep their polls.
    Q_INVOKABLE void followBus(const QString &what);
    // The Edit menu's Emoji & Characters… (apps/shellcall.h).
    Q_INVOKABLE void openEmojiPanel();

    // {exists: bool, ok: bool, text: string}. Reads at most 4 MiB.
    Q_INVOKABLE QVariantMap readText(const QString &path) const;
    // Atomic replace (QSaveFile); creates the directory. Returns "" on success, else an error message.
    Q_INVOKABLE QString writeText(const QString &path, const QString &text) const;
    // writeText for a file another program writes too (grassfield.json: the shell, shell/store/SettingsStore.qml writeScript), whose
    // change between this program's read and its write was lost (stability audit 2026-12-30, ST-F08). The text replaces the file
    // only while the file still is what was read (`existed`, `expected`: readText's exists and text); the check and the replace
    // are one step under the lock both writers take on the file's folder (flock; no lock file). Returns staleText when the file
    // changed, and writes nothing: the caller reads again and puts its change into the new file (ConfigStore.qml change).
    Q_INVOKABLE QString replaceText(const QString &path, bool existed, const QString &expected, const QString &text) const;
    Q_PROPERTY(QString staleText READ staleText CONSTANT)
    QString staleText() const { return QStringLiteral("\x1f" "stale"); } // i18n-ignore: no message is this: never shown
    // Keyboard > Keyboard Shortcuts… (ShortcutChangeSheet.qml): while its field records, the session's own shortcuts wait and their keys reach the
    // window that has the keyboard (shortcutinhibitor.h, handed over by main.cpp). Whether they wait: false where the compositor does
    // not offer it, and in tests.
    Q_INVOKABLE bool holdShortcuts(bool on) const { return m_holdShortcuts && m_holdShortcuts(on); }
    void setShortcutHolder(std::function<bool(bool)> holder) { m_holdShortcuts = std::move(holder); }
    // Run one of the read-only queries of systemguard.h::isReadOnlyQuery synchronously (no shell, 3 s timeout, C locale).
    // Returns stdout, "" on any failure and for any command outside that list, in dev and real sessions alike. No page calls
    // it since the review of ce69dc6 (About's lspci and pacman -Q are queries: nothing waits on the GUI thread);
    // tests/shell/settings_system_guard.sh still holds its allow-list.
    Q_INVOKABLE QString run(const QStringList &argv) const;
    // Every command (query, act, run) runs with LC_ALL=C and LANG=C (LANGUAGE unset): the parsers expect English output.
    // Read-only query without blocking the window: runs argv (no shell), emits finished(tag, ok, stdout). In a dev
    // session only the queries of systemguard.h::isReadOnlyQuery run; anything else is refused (logged, finished(false)).
    // Every call gets its own finished (a page may count its requests: WallpaperPage's thumbnails). With `shared`, the same
    // command still running under the same tag is not started again and its one answer comes under that tag (Storage's counts,
    // which a page shown again asks for while they run).
    Q_INVOKABLE void query(const QStringList &argv, const QString &tag, int timeoutMs = 5000, bool shared = false);
    // query() held to systemguard.h::isReadOnlyQuery in every session, as run() is: About's lspci and pacman -Q (the re-review
    // of c6cf328 kept that backstop when they left run() for the GUI thread's sake); and, in a real session only, to
    // isPrivateQuery (Share Network's QR code, ADR-0045 OC-10: never in a dev session). Anything else is refused (logged,
    // finished(tag, false)).
    Q_INVOKABLE void readOnlyQuery(const QStringList &argv, const QString &tag, int timeoutMs = 5000, bool shared = false);
    // Storage: the size of the installed packages, in bytes, as finished(tag, ok, "<bytes>"): `pacman -Qi` (shared under `tag`,
    // as query's `shared`) with its "Installed Size" lines added up here, so the page never takes its megabyte of text (the
    // audit's notes: it was parsed in JS on the GUI thread, after being handed to every handler of finished).
    Q_INVOKABLE void installedSize(const QString &tag, int timeoutMs = 5000);
    // The sum of the "Installed Size" lines of `pacman -Qi` (C locale), in bytes (the tests read it).
    static qint64 installedBytes(const QByteArray &pacmanQi);
    // State-changing action (Wi-Fi, Bluetooth, volume). Only nmcli, bluetoothctl and wpctl run. In a dev session
    // nothing runs: one "dev guard: <what> suppressed" line is logged, suppressed(what) is emitted, false returned.
    // Otherwise finished(tag, ok, stdout) follows the command and true is returned when it started. An action that may wait
    // for a password is refused (false) while one of its tag still runs (pendingActions); busAct does the same for polkit.
    Q_INVOKABLE bool act(const QString &what, const QStringList &argv, const QString &tag, int timeoutMs = 15000);
    // A program started and left running (systemguard.h isLaunch: Software Update's Update Now, Log Out…, Restart…): detached,
    // in the session's own environment and language, never stopped by Settings. In a dev session nothing runs (one "dev
    // guard: <what> suppressed" line, suppressed(what), false). Returns true when it started.
    Q_INVOKABLE bool launch(const QString &what, const QStringList &argv);
    // Software Update's check (docs/specs/updates.md U8, U10). askShellToCheck asks the running shell over its IPC
    // (`qs ipc -p <shell> call update check user`, runmode.h shellIpcArgs; QS_* variables removed): finished(tag, true, "ok")
    // when the shell runs (or joins) a check, whose answer then reaches software-update.json; anything else (no shell, a dev
    // session without GRASSFIELD_SHELL_DIR, a refusal) is finished(tag, false, ...). runUpdateChecker runs the checker itself
    // (no shell, U10): finished(tag, ok, its one JSON line); in a dev session GRASSFIELD_UPDATE_FIXTURE is the answer,
    // GRASSFIELD_UPDATE_CHECK_CMD the checker, and its cache lies under the dev state (ADR-0033 "Dev sessions").
    // General > Backups (ADR-0104): runs a verb of grassfield-backup (systemguard.h isBackupCall) and emits finished(tag, ok, its JSON
    // answer). `request`, when not empty, goes to its standard input: it may hold a key, and is neither logged nor kept. A verb that
    // changes something is a pending action of its tag. A dev session reads `state` only (GRASSFIELD_BACKUP_FIXTURE: a canned one).
    // False when nothing was started.
    Q_INVOKABLE bool backup(const QString &verb, const QStringList &args, const QVariantMap &request, const QString &tag);
    // The program and restic are installed.
    bool backupTool() const;
    // For the unit tests: another program in the place of the installed one. Not reachable from QML.
    void setBackupTool(const QString &program) { m_backupTool = program; }
    static QString backupFixture();
    // Agenda (ADR-0113): runs a verb of grassfield-agenda (systemguard.h isAgendaCall), in the same way: `request` may hold a password. A
    // dev session reads `accounts` only (GRASSFIELD_AGENDA_FIXTURE: a canned one).
    Q_INVOKABLE bool agenda(const QString &verb, const QStringList &args, const QVariantMap &request, const QString &tag);
    bool agendaTool() const;
    void setAgendaTool(const QString &program) { m_agendaTool = program; }
    static QString agendaFixture();
    // Backups > System Snapshots… (ADR-0105): runs a verb of the root helper (systemguard.h snapshotCommand), which asks for an
    // administrator's password, and emits finished(tag, ok, its JSON answer; {"reason":"cancelled"} or "denied" when polkit refused).
    // A pending action of its tag. In a dev session nothing runs: `list` answers GRASSFIELD_SNAPSHOT_FIXTURE when it is set.
    Q_INVOKABLE bool snapshots(const QString &verb, int number, const QString &tag);
    // The helper, pkexec and snapper are installed, and snapper has a configuration of the system.
    bool snapshotTool() const;
    // For the unit tests: a program in the place of pkexec. Not reachable from QML.
    void setElevator(const QString &program) { m_elevator = program; }
    // As much for what runs as grassfield-connect-set.
    void setConnectSet(const QString &program) { m_connectSet = program; }
    // The snapshot this computer runs from, 0 for none.
    int runningSnapshot() const;
    static QString snapshotFixture();
    Q_INVOKABLE void askShellToCheck(const QString &tag);
    // The models of this computer that Search can ask (docs/specs/command-palette.md section 3.8): `call search localModels`,
    // the same way; finished(tag, true, its JSON).
    Q_INVOKABLE void askShellForModels(const QString &tag);
    // The services Search can send a question to (docs/specs/ask-services.md section 4): `call search askServices`, the same way.
    Q_INVOKABLE void askShellForServices(const QString &tag);
    // Settings > José: what she keeps, and some of it forgotten (`which`: its number, or "all"). Both answer with the list, as JSON (shell/jose/Jose.qml).
    Q_INVOKABLE void askShellForKept(const QString &tag);
    Q_INVOKABLE void askShellToForget(const QString &which, const QString &tag);
    Q_INVOKABLE void runUpdateChecker(const QString &tag);
    // Airplane Mode is the shell's (services/Connectivity.qml: it remembers which radios to bring back): it is asked to switch it,
    // as Quick Settings' tile does. The answer ("ok", "unavailable") comes as finished(tag, ...).
    Q_INVOKABLE void askShellAirplane(bool on, const QString &tag);
    // Accessibility > Screen Reader > Install…: Orca, by Grassfield Store's own installer and polkit dialog (grassfield-store-helper,
    // ADR-0037 b.1), one fixed package. False when nothing was started (a dev session, one already running).
    Q_INVOKABLE bool installScreenReader(const QString &tag);
    // Windows › Edit Layouts… (docs/specs/tiling.md TL37): the shell opens the Layout Editor on the active display (`layouts edit`).
    // finished(tag, true, "ok") when it did; "locked" or "unavailable" when it did not, and finished(tag, false, ...) without a shell.
    Q_INVOKABLE void askShellForLayoutEditor(const QString &tag);
    // Displays › Wireless display (docs/specs/wireless-display.md): the shell opens its panel (`wirelessDisplay open`), or ends the connection
    // (`wirelessDisplay disconnect`). finished() answers as above.
    Q_INVOKABLE void askShellForWirelessDisplay(bool on, const QString &tag);
    // The shell's panel of the phone's camera (docs/specs/phone-camera.md). `use`: "camera" or "documents".
    Q_INVOKABLE void askShellForPhoneCamera(const QString &use, const QString &tag);
    // Whether a live process holds Omarchy's update lock ($XDG_RUNTIME_DIR/omarchy-update.lock, a flock): read from
    // /proc/locks, never by taking the lock (a test would make `omarchy update` say "already running"). The pane does not
    // wait on an `update-running` answer whose lock nobody holds any more (docs/specs/updates.md U41). False when the file is
    // missing; true when it cannot tell (no runtime folder, no /proc/locks).
    Q_INVOKABLE bool updateLockHeld() const;
    // The rule behind it: a FLOCK line of `procLocks` (the text of /proc/locks) on the file `path` (its device and inode),
    // not a waiter's ("->"). tst_backend holds it on a real lock.
    static bool flockHeld(const QString &path, const QByteArray &procLocks);
    // What runUpdateChecker runs: the installed checker, or in a dev session GRASSFIELD_UPDATE_CHECK_CMD when set; and the canned
    // answer it reads instead in a dev session (GRASSFIELD_UPDATE_FIXTURE, "" otherwise). Outside a dev session neither variable
    // counts (ADR-0019); tst_backend holds both without running anything.
    static QString updateCheckerProgram();
    static QString updateFixture();
    // The canned `power.state` answer busQuery gives in a dev session (GRASSFIELD_POWER_FIXTURE, "" otherwise): the visual tests
    // show Battery, or Energy, whatever battery the machine has (tests/visual/energy-pane.sh). Inert outside a dev session.
    static QString powerFixture();
    // The canned `accounts.state` answer busQuery gives in a dev session (GRASSFIELD_ACCOUNTS_FIXTURE, "" otherwise): the visual
    // tests show Users without AccountsService and never the owner's own accounts (tests/visual/users-pane.sh, ADR-0077).
    static QString accountsFixture();
    // The same for Connect (GRASSFIELD_CONNECT_FIXTURE, ADR-0103): {"way": grassfield-connect-set's two words, "state": the
    // service's answer}, for `connect.state` and for the query of grassfield-connect-set.
    static QString connectFixture();
    // Wi-Fi and Bluetooth over D-Bus (systembus.h): NetworkManager and BlueZ on the system bus, on a worker thread each, the
    // answer as finished(tag, ok, json) (failed(tag, reason) first when it did not work). `what`: "wifi.state" or "bt.state"
    // (read-only, also in a dev session); for General "host.state", "time.state", "time.zones", "locale.state" (system bus) and
    // "user.units" (the session bus: the user's own services); for the network panes "net.state" (devices, addresses, VPNs);
    // for Privacy & Security "privacy.state" (the session bus: the portal permission store). busAct is the state-changing counterpart of act(): `op` is {op: "wifi.radio", on: true}
    // and the like (systembus.h runAction); in a dev session nothing is sent (one "dev guard: <what> suppressed" line,
    // suppressed(what), false returned); an op that is not well formed is refused (false).
    // ADR-0045 (OC-0.7) adds the read-only "sharing.state" (sshd.service), "disk.state" (UDisks2's LUKS device under the root
    // file system) and "fprint.state" (fprintd's reader and enrolled fingers), and the actions ssh.enable, disk.passphrase,
    // fprint.delete and fprint.enroll. ADR-0077 (Users) adds the read-only "accounts.state" (AccountsService's person accounts,
    // logind's signed-in users) and the account.* actions (accounts.h), each of which AccountsService asks polkit for. An enrolment sends each status fprintd gives as progress(tag, status) before its
    // finished(tag, ...); ADR-0103 (Connect) adds "connect.state" and the connect.* actions, on the session bus (connectbus.h); stopEnroll() ends the one under way (the sheet closed), which then answers "enroll-stopped".
    Q_INVOKABLE void busQuery(const QString &what, const QString &tag);
    Q_INVOKABLE bool busAct(const QString &what, const QVariantMap &op, const QString &tag);
    Q_INVOKABLE void stopEnroll();
    // The first fingerprint set-up without a terminal (audit 2, A11-57): Omarchy's helper for a desktop, behind Omarchy's own polkit
    // action, with one finger as fprintd names it. Each line it says comes as progress(tag, line), its end as finished(tag, ...);
    // stopEnroll() ends it (the helper finishes the step it is in). fingerprintSetup: the helper and its action are installed.
    Q_INVOKABLE bool setUpFingerprint(const QString &finger, const QString &tag);
    bool fingerprintSetup() const;
    // VPN > Add from File… (audit 2, A2a-09): `path`, a WireGuard or OpenVPN configuration file (systemguard.h vpnFileKind, at most
    // 1 MiB), handed to NetworkManager's own import, `nmcli connection import type <kind> file <path>` (no password in the session);
    // then finished(tag, ok, the new profile's uuid). A WireGuard file whose name cannot name a network interface is copied first
    // to a private folder of $XDG_RUNTIME_DIR under a name that can, which goes with the import. Returns "" when it started, else
    // the written reason. vpnFile: {kind, name} of a file without importing it ({} when it is neither). In a dev session nothing
    // runs.
    Q_INVOKABLE QString importVpn(const QString &path, const QString &tag);
    // Network > Proxy (A2a-10), the session's, written where the apps look for it: GNOME's org.gnome.system.proxy settings (Firefox,
    // the GTK apps, the desktop portal; at once) through `dconf load`, and, for the programs that read the environment (Chromium,
    // curl, git), $XDG_CONFIG_HOME/uwsm/env.d/60-grassfield-proxy (from the next login; removed for "none"). `proxy`: {mode ("none",
    // "auto", "manual"), host, port, script, exceptions}, each value held to systemguard.h's rules. Returns "" when it started, then
    // finished(tag, ok), else the written reason. The page reads the settings with `gsettings list-recursively` (isReadOnlyQuery).
    // In a dev session nothing is written.
    Q_INVOKABLE QString setProxy(const QVariantMap &proxy, const QString &tag);
    // What setProxy writes: dconf's text and the environment file's ("" for none), "" and "" for values it refuses.
    static QPair<QString, QString> proxyTexts(const QVariantMap &proxy);
    // A program of that plain name is on PATH (QStandardPaths::findExecutable: nothing runs), asked when a pane needs it, so a
    // setup done meanwhile in Omarchy's terminal counts at once (ADR-0045 OC-0.3). false for anything but 1 to 64 of
    // [A-Za-z0-9._+-] starting with a letter or a digit.
    Q_INVOKABLE bool hasCommand(const QString &name) const;
    // Whether a program exists as GLib resolves it: an absolute path to an executable regular file, or a name found in $PATH
    // (Default web browser: a desktop entry whose program is gone is never offered).
    Q_INVOKABLE bool programExists(const QString &program) const;
    // The outputs the compositor reports to this client (Qt screens): [{name, model, manufacturer, x, y, width,
    // height, scale, pixelWidth, pixelHeight, refreshRate, physicalWidth, physicalHeight (mm), primary}]. Read-only; never
    // talks to Hyprland.
    Q_INVOKABLE QVariantList screens() const;
    // Mounted local volumes (Storage, About): [{root, name, device, type, total, available, free, readOnly, isRoot, holdsHome}],
    // the start-up volume first. Read-only; never a network or FUSE mount, whose statfs could block this thread
    // (systemguard.h isLocalVolume).
    Q_INVOKABLE QVariantList volumes() const;
    // Date & Time: a zone's names in the UI language {longName, shortName, offset, offsetSeconds, territory (the country's name by
    // iso-codes, "Cameroun"; Qt's English one without it)}; {} for a zone Qt does not know.
    Q_INVOKABLE QVariantMap zoneInfo(const QString &zone) const;
    // The zone's offset east of UTC, in seconds, at an instant (milliseconds since the epoch): a date set by hand takes the
    // offset of that date. 0 for a zone Qt does not know.
    Q_INVOKABLE int zoneOffsetAt(const QString &zone, double ms) const;
    // Language & Region: the regions of the UI language, as [{name: "fr_CH", territory: "Suisse"}] sorted by the territory's
    // name (Qt's locale data: what region.formats can hold for this language).
    Q_INVOKABLE QVariantList regionLocales() const;
    // The dates and the numbers of Settings itself follow `region.formats` too, as every app's (translationloader.h applyRegion):
    // Main.qml calls it with the stored value, at the start and at every change.
    Q_INVOKABLE void applyRegion(const QString &formats) const;
    // Language & Region: the languages Grassfield itself speaks, as catalogue names ("en", its source, and "fr" for
    // grassfield_fr.qm); and the names of languages in the app's language, one for each of `english` ("German" -> "allemand"; "Chinese
    // (Simplified)" -> its language alone; "" when iso-codes has none, and in English): iso-codes' own translations.
    Q_INVOKABLE QStringList interfaceLanguages() const;
    Q_INVOKABLE QStringList languageNames(const QStringList &english) const;
    // Keyboard > Input Sources: xkeyboard-config's own translations of the layouts' names into the app's language, {English: translated}
    // ({} in English, or without its catalogue for that language).
    Q_INVOKABLE QVariantMap layoutNames() const;
    // Login Items (XDG autostart): the .desktop file names of a folder; the user's folder ($XDG_CONFIG_HOME/autostart) and the
    // system's ($XDG_CONFIG_DIRS/autostart). Writes go only to the user's folder, one plain <name>.desktop at a time, and in a dev
    // session only when that folder lies under the worktree's .dev (writeAutostart, removeAutostart: "" or a reason).
    Q_INVOKABLE QStringList desktopEntries(const QString &dir) const;
    // The same files read off the GUI thread (SP-05: hundreds of entries hitched the window at each visit of Desktop & Dock and at
    // Login Items' +): the .desktop files of each folder of `dirs` (no recursion, regular files, at most kMaxEntryBytes each and
    // kMaxEntries in all) are read on a worker, which keeps what it read per run and reads again only a file whose size or time
    // changed; the answer is desktopEntriesRead(tag, [{dir, file, text}]) on this thread, in the order of `dirs`. With `needle`,
    // only the names one of whose copies contains it come back (every copy of such a name, so a user's override still hides a
    // system entry): Desktop & Dock asks for "WebBrowser".
    Q_INVOKABLE void readDesktopEntries(const QStringList &dirs, const QString &tag, const QString &needle = QString());
    // General > Fonts (fontfiles.h): the faces of the person's own fonts, or of one file (fc-scan reads them: "file<TAB>family<TAB>
    // style" a line, finished(tag)); one added, one moved to the Trash ("" when done, else why).
    Q_INVOKABLE void readFonts(const QString &path, const QString &tag);
    Q_INVOKABLE QString installFont(const QString &path);
    Q_INVOKABLE QString removeFont(const QString &path);
    QString fontsDir() const;
    // Sharing > Share the Connection: a password to offer, from the system's random source: three groups of four letters and figures, without
    // those that look alike (l and 1, o and 0), said out loud and typed on a phone.
    Q_INVOKABLE QString newPassword() const;
    Q_INVOKABLE QString writeAutostart(const QString &path, const QString &text) const;
    Q_INVOKABLE QString removeAutostart(const QString &path) const;
    // Default web browser (ADR-0055 D-6): writes the session's list or the record, and nothing else (isDefaultAppsWrite); "" or a
    // reason. A dev session writes only under <worktree>/.dev, never the owner's ~/.config.
    Q_INVOKABLE QString writeDefaultAppsFile(const QString &path, const QString &text) const;
    // Default Apps (owner report 2026-11-22): `types` (MIME types, mailto's scheme handler) open with `desktopId` in this session,
    // written to the session's list by Files' Change All… writer (DefaultApps::writeSessionDefaults, apps/files/src), under the
    // same guard as writeDefaultAppsFile; "" or a reason.
    Q_INVOKABLE QString setDefaultApps(const QStringList &types, const QString &desktopId) const;
    // Default Apps > Terminal: <configDir>/grassfield-xdg-terminals.list names `desktopId` alone (xdg-terminal-exec reads it first
    // in this session); same guard; "" or a reason.
    Q_INVOKABLE QString setDefaultTerminal(const QString &desktopId) const;
    // Emit fileChanged(path) whenever the file is created, replaced, changed or removed.
    Q_INVOKABLE bool watch(const QString &path);
    // Settings > Displays (ADR-0031). displays.conf holds the kept choices (read at every parse by
    // config/hypr/grassfield/displays.lua); the trial file a change on trial, which the shell applies and takes back. Only
    // lines systemguard.h::isDisplayLine accepts are read or written, at most 16 and one per display; in a dev session only
    // under GRASSFIELD_CONFIG_HOME and GRASSFIELD_STATE_HOME, never the owner's own files. The writes return "" or a reason.
    Q_INVOKABLE QStringList displaysConf() const;
    // Displays > Colour profile (colorprofiles.h): the file copied among the person's profiles: {"path", "error"}.
    Q_INVOKABLE QVariantMap installColorProfile(const QString &path);
    Q_INVOKABLE QString writeDisplaysConf(const QStringList &lines) const;
    // `until`: the trial's deadline in Unix seconds, at most a minute ahead.
    Q_INVOKABLE QString writeDisplayTrial(const QString &id, qint64 until, const QStringList &lines) const;
    // `state`: "kept" or "revert".
    Q_INVOKABLE QString markDisplayTrial(const QString &state, const QString &id) const;
    // Keep (SP-14): marks the trial kept, and the Backend, not the page, writes displays.conf with `lines` once the shell's state
    // (displaysStateFile) says it kept that trial: whatever page is shown then, also when the window closes meanwhile (~Backend
    // waits up to kKeepAtExitMs for the shell's answer). displayKeepSettled(id, state, error) follows once: "kept" (`error`: why
    // displays.conf could not be written, else ""), "reverted" (the shell took it back first: nothing is written) or "silent"
    // (no answer within answerMs: nothing is written yet). After "silent" a late answer is still taken and told the same way, once
    // more: a trial the shell keeps in the end is written too (audit 2, A2a-16). Returns "" when Keep
    // was taken, else why not (another Keep waits, a malformed trial, the mark could not be written).
    Q_INVOKABLE QString keepDisplayTrial(const QString &id, const QStringList &lines, int answerMs);
    // The first file of the drop being delivered, given to `page`'s dropped(path): "" when nothing names one. Now, or once the documents
    // portal has said which it is (apps/droppedfiles.h); nothing is waited for. `urls`: what Qt read of the drop.
    Q_INVOKABLE void dropFile(const QList<QUrl> &urls, QObject *page);

signals:
    void fileChanged(const QString &path);
    void finished(const QString &tag, bool ok, const QString &output);
    // Emitted just before finished(tag, false, ...): a short, written, translated reason, a clause the pages put in their own
    // sentence ("timed out", "not allowed: the system refused the request", "that network is no longer in range"). Never a
    // tool's or a service's own words (UI audit 2026-12-09, section 10.6): those go to the journal and to failureDetail.
    void failed(const QString &tag, const QString &reason);
    // Emitted just before failed() when the tool or the service said something of its own (stderr, a D-Bus error message,
    // CUPS's status): that text as it was, at most 400 characters, already in the journal. Plain text: a page shows it only
    // behind its Show Details (StateMessage.details).
    void failureDetail(const QString &tag, const QString &detail);
    void suppressed(const QString &what);
    void displayKeepSettled(const QString &id, const QString &state, const QString &error);
    void desktopEntriesRead(const QString &tag, const QVariantList &entries);
    void pendingActionsChanged();
    void busSignalsChanged();
    void connectSignalsChanged();
    void busChanged(const QString &what);
    // One status of fprintd's enrolment under way (fprint.enroll), as fprintd names it ("enroll-stage-passed", ...).
    void progress(const QString &tag, const QString &status);

private Q_SLOTS:
    // The change signals of followBus (Qt D-Bus delivers them here, on this thread).
    void nmSignal(const QDBusMessage &message);
    void bluezSignal(const QDBusMessage &message);
    void upowerSignal(const QDBusMessage &message);
    // Users (ADR-0077): AccountsService's UserAdded, UserDeleted and each account's Changed.
    void accountsSignal(const QDBusMessage &message);
    // Connect (ADR-0103): its service's Changed, and the service coming or going (NameOwnerChanged for its name alone).
    void connectSignal(const QDBusMessage &message);

private:
    // Logs `detail` (when there is one) and emits failureDetail, then failed (see the signals).
    void fail(const QString &tag, const QString &reason, const QString &detail);
    void busChange(const QString &what);
    void subscribeBus();
    void followConnect();
    void answerFrom(const QString &tag, const QString &file, const QString &key = {});
    bool m_busSignals = false;
    bool m_subscribing = false;
    bool m_connectSignals = false;
    bool m_connectSubscribing = false;
    QSet<QString> m_followed;
    // The last failure written to the journal per tag (fail()): a repeat of it is not written again.
    QHash<QString, QString> m_loggedFailures;
    QHash<QString, QTimer *> m_changeTimers;
    QSet<QString> m_changedMeanwhile;
    // The fingerprint set-up under way (setUpFingerprint), null otherwise.
    QPointer<QProcess> m_fingerprintSetup;
    // How the running shell is called (runmode.h shellIpcArgs), and the environment for it; empty when this session has none, which
    // is then said for `tag`.
    QStringList shellIpc(const QString &tag, QProcessEnvironment *env);
    QString m_backupTool;
    QString m_agendaTool;
    QString m_elevator;
    QString m_connectSet; // grassfield-connect-set (ADR-0103 D5)
    grassfield::apps::DroppedFiles m_dropped{this};
    // What backup and agenda share. `allowed`: the verb and its arguments are Settings'.
    struct Tool {
        QString what;
        QString program;
        QString fixture;
    };
    bool askTool(const Tool &tool, bool allowed, bool query, const QString &verb, const QStringList &args, const QVariantMap &request, const QString &tag, int timeoutMs);
    // Runs a program whose answer is JSON whatever its exit status (backup, agenda, snapshots): `input` to its standard input, then
    // finished(tag, ok, answer). `pending`: tag is a pending action until then.
    void askProgram(const QString &program, const QStringList &args, const QByteArray &input, const QString &verb, const QString &tag, bool pending, int timeoutMs);
    bool wallpaperAllowed(const QStringList &argv) const;
    void onPath(const QString &path);
    // What a process ends when it finishes: nothing, its query (m_queries) or its action (m_actions).
    enum class Track { None, Query, Action };
    void start(const QStringList &argv, const QString &tag, int timeoutMs, Track track);
    // The same with its own environment (Software Update's check and the shell's IPC).
    // `reduce`: what finished carries instead of the whole output (installedSize).
    void start(const QStringList &argv, const QString &tag, int timeoutMs, Track track, const QProcessEnvironment &env,
               const std::function<QString(const QByteArray &)> &reduce = {});
    // `finish`: a change, which ends before the application quits by itself (busjobs.h Finish::BeforeQuit); never a reading.
    void runBus(const QString &tag, std::function<QString(grassfield::settings::BusCaller &, QString *)> job, int timeoutMs, bool session = false,
                bool action = false, bool finish = false);
    bool beginAction(const QString &tag, const QString &what);
    void endAction(const QString &tag);
    grassfield::settings::InFlight m_actions;
    grassfield::settings::InFlight m_queries;
    QStringList userUnitDirs() const;
    bool autostartWriteAllowed(const QString &path) const;
    // ADR-0031 paths: "" when the directory is not known (or, in a dev session, not one of the dev directories).
    QString displaysConfFile() const;
    QString displayTrialFile() const;
    QString displayLinesProblem(const QStringList &lines) const;
    // The Keep waiting for the shell's answer (keepDisplayTrial): settles it when the state file says so; true once settled.
    bool settleDisplayKeep();
    // readDesktopEntries: the worker posts to this mailbox, which ~Backend closes under its lock (no answer after the Backend went),
    // and its per-run cache of the files read.
    struct EntryReads;
    std::shared_ptr<EntryReads> m_entryReads;
    QString m_keepId;
    QStringList m_keepLines;
    // The page was told that the shell is silent; its answer is still taken, and another Keep takes the place of this one.
    bool m_keepLate = false;
    QTimer *m_keepTimer = nullptr;

    QString m_configFile;
    QString m_bindingsFile;
    std::function<bool(bool)> m_holdShortcuts;
    bool m_dev;
    QString m_wallpaperTool;
    QString m_wallpaperCache;
    QString m_picturesDir;
    QString m_wallpaperPhotosDir;
    QString m_devRoot;
    QFileSystemWatcher m_watcher;
    QStringList m_watched;
    // Per watched file, its state at the last announcement (backend.cpp watchStamp).
    QHash<QString, QString> m_watchStamps;
    struct Bus; // the system bus connection and the D-Bus jobs (busjobs.h), in backend.cpp
    std::unique_ptr<Bus> m_bus;
    // The enrolment under way asks it between two waits for fprintd (stopEnroll, and ~Backend before the jobs go).
    std::shared_ptr<std::atomic<bool>> m_enrollStop;
};
