// The plan check (ADR-0037 e.4; spec SR15, SR22): what an install or an uninstall from a repository would do, read as the
// user before anything is queued (S10: pacman -S --print and -Rs --print need no root and no lock), and why it cannot run.
// grassfield-store-helper checks again under its lock (b.1), grassfield-store-run for a setup (b.2), and the queue checks
// the locks again before each operation. The parsers are pure; the checks run pacman (childprocess.h) and one HEAD request
// (fetch.h), and a setup's read the installed Omarchy's pinned files, on a worker thread.
#pragma once

#include "aur.h"
#include "flatpakpermissions.h"
#include "removal.h"

#include <QByteArray>
#include <QDateTime>
#include <QHash>
#include <QList>
#include <QString>
#include <QStringList>
#include <QUrl>

#include <functional>

namespace grassfield::store {

struct PlannedPackage {
    QString name, version, repo;
    qint64 downloadSize = -1; // bytes
    QString url;              // where pacman downloads it from
};

// pacman -Qu: the packages whose update did not finish, those the user holds with IgnorePkg ("[ignored]") left out (S12).
QStringList unfinishedUpdates(const QByteArray &pacmanQu);
// pacman -S --print --print-format '%n %v %r %s %l': one package per line; a malformed line makes the whole plan empty.
QList<PlannedPackage> parsePlan(const QByteArray &out);
// pacman -Si of several packages: name -> installed size in bytes.
QHash<QString, qint64> installedSizes(const QByteArray &pacmanSi);

enum class Refusal {
    None,
    Busy,       // pacman's db.lck, or Omarchy's update lock held by someone else
    Unfinished, // pacman -Qu lists packages: the last system update did not finish
    Outdated,   // the plan upgrades an installed package, does not resolve, or its first file is gone from the mirror
    Offline,    // an install needs the network
    NoSpace,    // what it downloads and installs does not fit on the disk
    Dependency, // (uninstall) other installed packages need it
    Protected,  // (uninstall) the plan takes a protected package along; (AUR) it would build one
    OmarchyChanged, // (setup, AUR) the installed Omarchy lacks the recipe, or a pinned file differs from the catalog's pin
    Repository, // (AUR) a repository has the package: it is installed from there
    NotOnAur,   // (AUR) the AUR does not know the package, or a dependency is on neither the repositories nor the AUR
    Failed,     // pacman (or the AUR) could not be asked
};

struct InstallPlan {
    Refusal refusal = Refusal::None;
    QStringList asked; // the names it was asked for: the app's, then its translation and dictionary (translations.h)
    QList<PlannedPackage> packages; // what pacman would add, the app's own first
    // (AUR) what yay would build from the AUR, the app's own first (repo "aur", the AUR's version), and whether a
    // dependency the AUR gave could not be read (the plan may then miss a package the build pulls in).
    QList<PlannedPackage> built;
    bool incomplete = false;
    qint64 downloadSize = 0;
    qint64 installedSize = 0;
    QStringList unfinished; // Unfinished: pacman -Qu's lines
    QStringList upgrades;   // Outdated: the installed packages the plan would upgrade
    QString protectedPackage; // Protected (AUR): the name of the deny list it would build
    qint64 needed = 0, room = 0; // NoSpace: what it needs and what is free, in bytes
    QStringList access;     // (Flatpak) what its metadata lets it reach (flatpak.h flatpakAccess)
    QList<FlatpakGrant> permissions; // (Flatpak) the same, grant by grant (flatpakpermissions.h), and how many more
    int morePermissions = 0;
    QString detail;         // pacman's own message, for Details
};

struct RemovePlan {
    Refusal refusal = Refusal::None;
    QStringList asked; // the names to remove: the app's, and its installed translations, which need it
    QList<PlannedPackage> packages; // what pacman -Rns would remove (name, version)
    QStringList dependents;         // Dependency: the installed packages that need it
    QString protectedPackage;       // Protected: the first one the plan would take along
    QString detail;
};

struct PlanTools {
    QString pacman;     // the program (a fake one through dev plumbing)
    QString dbLock;     // pacman's <DBPath>/db.lck
    QString updateLock; // Omarchy's update lock (${XDG_RUNTIME_DIR:-/tmp}/omarchy-update.lock)
    bool devPlumbing = false;
    // The HTTP statuses of HEAD requests for a plan's files, in order (fetch.h headStatuses: all at once, one deadline);
    // unset: the mirror is not asked.
    std::function<QList<int>(const QList<QUrl> &)> heads;
    // "" unless the system's sync databases are older than the mirror's (databasesBehind): then what Software Update said.
    // An install goes on only when the mirror says that it still has every file of its plan (`heads`); else Outdated,
    // before anything downloads (ADR-0080 s2).
    QString behind;
    // The bytes free where pacman installs and where it keeps what it downloads (its cache), and whether both are one disk;
    // unset, or a negative number: not checked.
    struct Room {
        qint64 system = -1, cache = -1;
        bool oneDisk = true;
    };
    std::function<Room()> room;
};

// Whether the system's sync databases are older than the mirror's, by Software Update's own answer (ADR-0033's
// software-update.json as the shell writes it; ADR-0037 e.4, SD29). Its checker runs checkupdates, which compares what is
// installed with a fresh copy of the mirror's databases: an update it lists means the mirror moved on. Its last successful
// answer counts, whatever its state (up-to-date, available or not-set-up, the three that list the system's updates; after a
// failed check, the one the shell keeps as `previous`), when it lists other updates or an Omarchy release (Grassfield's own
// release is not the mirror's) and came after pacman last synced the databases (`lastSync`: an answer from before a sync
// says nothing of the databases now). The mirror then no longer has some of the old files (the owner's rc1-7: 404s
// mid-download): it is asked for each file of a plan, and when one is gone the system is updated first, never its databases
// alone (a partial upgrade, S4). "" when not
// behind or not known; else a line for the log.
QString databasesBehind(const QByteArray &softwareUpdate, const QDateTime &lastSync);
// When pacman last completed a sync of the databases: the newest status-change time (ctime) of its sync databases
// (<dir>/*.db), invalid when there is none. pacman writes a database only when it has the mirror's newer copy, and that
// write is the file's ctime; a sync the mirror answers "not modified" and one that fails (offline, a mirror that does not
// exist, even forced with -Syy) leave it as it was, while pacman.log says "synchronizing package lists" for all three, and
// the mtime is the mirror's Last-Modified (S27; the integrator's merge note on PR #54, and the review of ff2fd83). A sync
// that wrote one database and failed another counts for the one it wrote: the plan's HEADs answer for the rest.
// checkupdates syncs a copy of its own elsewhere.
QDateTime lastSync(const QString &syncDir);
// pacman's messages of a download whose file the mirror no longer serves (404, 410, or an error page larger than pacman
// lets a file be: "Exceeded the maximum allowed file size"), as grassfield-store-helper logs them: the databases were older
// than the mirror (S5).
bool downloadGone(const QString &log);
// The disk was full, or a download failed for another reason than a missing file (no name, no answer, a connection cut), as
// pacman (LC_ALL=C) and flatpak write them.
bool diskFull(const QString &log);
bool downloadFailed(const QString &log);

// A setup's recipe and the catalog's pins (ADR-0037 g), checked against the installed Omarchy at `root`.
struct SetupCheck {
    QString root;   // ${OMARCHY_PATH:-/usr/share/omarchy}
    QString recipe; // omarchy-install-… or omarchy-remove-…
    QList<std::pair<QString, QString>> pins; // (path in Omarchy's folder, SHA-256): the recipe's (recipePins)
};

// The first pinned file that is missing or differs from its pin in Omarchy's folder `root` (its path, in pin order), ""
// when every one matches; "(no pins)" for an empty list (nothing says the files are the ones read).
QString omarchyDifference(const QString &root, const QList<std::pair<QString, QString>> &pins);

// What Grassfield read of a supported Omarchy release for the commands the Store runs (ADR-0080): the files each command
// reaches, and every such file's SHA-256. /usr/share/grassfield/store/omarchy-setups.json, written by
// scripts/dev/omarchy-setup-pins.py. "" of what is not in the rules is dropped (a broken file: no release).
struct OmarchyRelease {
    QString omarchy; // the package's version, 4.6.3-1
    QHash<QString, QStringList> commands;
    QHash<QString, QString> files;
};
QList<OmarchyRelease> parseOmarchyReleases(const QByteArray &json);

// The pins one command runs under: those of the first source whose files for it all match the installed Omarchy at `root`,
// a release of `releases` (newest first), else the catalog's, narrowed to what the command reaches (the files a verified
// script names, transitively: usedPins). `differs`: "" when they match; else the first file that does not ("" pins then).
// `known`: some source names the command and what it calls first (requiredPins).
struct RecipePins {
    QList<std::pair<QString, QString>> pins;
    QString differs;
    bool known = false;
};
RecipePins recipePins(const QString &root, const QString &recipe, const QList<std::pair<QString, QString>> &catalog,
                      const QList<OmarchyRelease> &releases);
// Of `pins`, the ones `recipe` reaches in the installed Omarchy at `root`: its own file; then, for each pinned script that
// matches its pin, the pinned files its lines name (an `omarchy-*` command, a path of Omarchy's folder, every pinned file
// under a folder it names, a helper sourced from its own folder). A line that is only a comment names nothing, and a script
// that does not match is kept, and not read: what differs is found by omarchyDifference.
QList<std::pair<QString, QString>> usedPins(const QString &root, const QString &recipe, const QList<std::pair<QString, QString>> &pins);

// The files of Omarchy's folder the catalog must pin for a recipe, one of the AUR's two commands or Get Flatpak's
// omarchy-pkg-add: its own, and for omarchy-pkg-aur-add and omarchy-pkg-add the omarchy-pkg-missing they call first
// (grassfield-packages pins the whole closure; a catalog that does not is treated as one that does not pin the command).
QStringList requiredPins(const QString &recipe);

// Someone holds `path` with flock (Omarchy's update lock): asked by taking it without waiting and letting it go at once.
// A missing file is free.
bool lockHeld(const QString &path);

// `ownOperation`: the Store's queue runs one now (it holds Omarchy's lock itself; the queue checks the locks again before
// this one starts), so the locks are not read.
InstallPlan checkInstall(const QStringList &packages, const PlanTools &tools, bool online, bool ownOperation);
RemovePlan checkRemove(const QStringList &packages, const DenyList &deny, const PlanTools &tools, bool ownOperation);
// A setup (b.2): the recipe and the pins first (OmarchyChanged, the file in `detail`), then its packages as above: what
// pacman would add (the recipe may add more, our catalog's text says what), what -Rns would remove (the recipe's
// omarchy-pkg-drop).
InstallPlan checkSetupInstall(const QStringList &packages, const SetupCheck &setup, const PlanTools &tools, bool online, bool ownOperation);
RemovePlan checkSetupRemove(const QStringList &packages, const SetupCheck &setup, const DenyList &deny, const PlanTools &tools, bool ownOperation);
// An AUR package (b.2, step 3b2): no name of the deny list, the app's or any it would build (Protected, the name in
// `protectedPackage`); the AUR's command (setup.recipe, omarchy-pkg-aur-add) and the pins, as a setup's; then no
// repository may have the name (yay would take the repository's), the AUR must know it, and the dependencies
// (depends, makedepends, checkdepends) the system lacks (pacman -T) come from the repositories (pacman -S --print: what
// pacman adds, never an upgrade) or from the AUR, whose own are read in turn: at most 25 packages to build, in 6 rounds.
// `info` asks the AUR (aur.h aurInfo). The repositories' packages are in `packages`, the AUR's in `built`.
InstallPlan checkAurInstall(const QString &name, const SetupCheck &setup, const std::function<AurAnswer(const QStringList &)> &info,
                            const DenyList &deny, const PlanTools &tools, bool online, bool ownOperation);

} // namespace grassfield::store
