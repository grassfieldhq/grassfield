#include "placesmodel.h"

#include "applicationslogic.h"
#include "filelogic.h"
#include "navlogic.h"
#include "phones.h"
#include "placesymbols.h"
#include "recents.h"
#include "runmode.h"
#include "taglogic.h"
#include "volumeactions.h"
#include "workers.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSocketNotifier>
#include <QStandardPaths>

#include <KCoreDirLister>
#include <KProtocolInfo>
#include <Solid/Device>
#include <Solid/DeviceNotifier>
#include <Solid/OpticalDrive>
#include <Solid/StorageAccess>
#include <Solid/StorageDrive>
#include <Solid/StorageVolume>

#include <algorithm>
#include <dirent.h>
#include <memory>
#include <sys/stat.h>
#include <unistd.h>

namespace
{
// A dev session (runmode.h; nested, on the owner's machine) must never see or touch the owner's real trash:
// KIO's trash:/ is served by the session, so the Trash place and its listing are off (ADR-0011).
bool devSession()
{
    return grassfield::apps::runmode::dev();
}

Solid::StorageDrive *driveOf(const Solid::Device &device)
{
    Solid::Device d = device;
    while (d.isValid() && !d.is<Solid::StorageDrive>())
        d = d.parent();
    return d.isValid() ? d.as<Solid::StorageDrive>() : nullptr;
}

std::function<QByteArray()> &mountTableHook()
{
    static std::function<QByteArray()> hook;
    return hook;
}

// The mount table as /proc/self/mountinfo gives it (reading it never touches a mount); the tests' own when they set one.
QByteArray readMountInfo()
{
    if (mountTableHook())
        return mountTableHook()();
    QFile f(QStringLiteral("/proc/self/mountinfo"));
    return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray();
}

// "\040" in a mount point of mountinfo is a space (octal escapes of space, tab, newline and backslash).
QString unescapeMountPoint(const QByteArray &field)
{
    QByteArray out;
    for (int i = 0; i < field.size(); ++i) {
        if (field.at(i) == '\\' && i + 3 < field.size() && field.at(i + 1) >= '0' && field.at(i + 1) <= '7') {
            out.append(char(field.mid(i + 1, 3).toInt(nullptr, 8)));
            i += 3;
        } else {
            out.append(field.at(i));
        }
    }
    return QFile::decodeName(out);
}

// One line of mountinfo: its mount point and file system type (an empty mount point when the line is not one).
std::pair<QString, QByteArray> mountOf(const QByteArray &line)
{
    const int dash = line.indexOf(" - ");
    if (dash < 0)
        return {};
    const QList<QByteArray> pre = line.left(dash).split(' ');
    const QList<QByteArray> post = line.mid(dash + 3).split(' ');
    if (pre.size() < 5 || post.isEmpty() || post.at(0).isEmpty() || !pre.at(4).startsWith('/'))
        return {};
    return {QDir::cleanPath(unescapeMountPoint(pre.at(4))), post.at(0)};
}

// Whether the folder at `path` holds any entry (the first one is enough).
bool holdsEntry(const QString &path)
{
    bool found = false;
    if (DIR *dir = ::opendir(QFile::encodeName(path).constData())) {
        while (const struct dirent *entry = ::readdir(dir)) {
            if (qstrcmp(entry->d_name, ".") != 0 && qstrcmp(entry->d_name, "..") != 0) {
                found = true;
                break;
            }
        }
        ::closedir(dir);
    }
    return found;
}

// A real folder (not a link to one).
bool realFolder(const QString &path, struct stat *st)
{
    return ::lstat(QFile::encodeName(path).constData(), st) == 0 && S_ISDIR(st->st_mode);
}
} // namespace

PlacesModel::PlacesModel(QObject *parent, const DiskProbe::Options &disk)
    : QAbstractListModel(parent)
    , m_disk(disk)
{
    connect(&m_disk, &DiskProbe::answered, this, [this](int token, const QHash<QString, int> &kinds) {
        if (!m_folderTokens.remove(token))
            return;
        bool changed = false;
        for (auto it = kinds.cbegin(); it != kinds.cend(); ++it) {
            if (m_folderKinds.value(it.key(), 2) != it.value())
                changed = true;
            m_folderKinds.insert(it.key(), it.value());
        }
        if (changed)
            relist();
    });
    // A folder that did not answer comes back when its read returns (the Finder shows a server that is back).
    connect(&m_disk, &DiskProbe::answeredLate, this, [this](const QString &path, int kind) {
        if (!m_folderKinds.contains(path) || m_folderKinds.value(path) == kind)
            return;
        m_folderKinds.insert(path, kind);
        relist();
    });
    qDBusRegisterMetaType<VolumeLogic::InterfaceMap>();
    qDBusRegisterMetaType<VolumeLogic::ObjectMap>();
    m_udisksTimer.setSingleShot(true);
    m_udisksTimer.setInterval(200);
    connect(&m_udisksTimer, &QTimer::timeout, this, [this] { refreshUdisks(); });
    // A dev session may be given a file of volumes in place of the system bus (the visual tests: no real extra disk, no root).
    const QString fake = devSession() ? qEnvironmentVariable("GRASSFIELD_FILES_FAKE_VOLUMES") : QString();
    if (!fake.isEmpty()) {
        m_udisksFake = true;
        QFile file(fake);
        QList<VolumeLogic::Volume> volumes;
        if (file.open(QIODevice::ReadOnly)) {
            for (const QJsonValue &v : QJsonDocument::fromJson(file.readAll()).array()) {
                const QJsonObject o = v.toObject();
                VolumeLogic::Volume volume;
                volume.path = o.value(QLatin1String("path")).toString();
                volume.device = o.value(QLatin1String("device")).toString();
                volume.size = quint64(o.value(QLatin1String("size")).toDouble());
                volume.name = VolumeLogic::volumeName(o.value(QLatin1String("label")).toString(), volume.size);
                volume.icon = o.value(QLatin1String("removable")).toBool() ? QStringLiteral("drive-removable-media") : QStringLiteral("drive-harddisk");
                volume.mountPoint = o.value(QLatin1String("mountPoint")).toString();
                volume.locked = o.value(QLatin1String("locked")).toBool();
                volumes.append(volume);
            }
        }
        m_udisks = volumes;
    } else {
        QDBusConnection bus = QDBusConnection::systemBus();
        if (bus.isConnected()) {
            const QString service = QStringLiteral("org.freedesktop.UDisks2");
            const QString manager = QStringLiteral("org.freedesktop.DBus.ObjectManager");
            bus.connect(service, QStringLiteral("/org/freedesktop/UDisks2"), manager, QStringLiteral("InterfacesAdded"), this, SLOT(onUdisksSignal(QDBusMessage)));
            bus.connect(service, QStringLiteral("/org/freedesktop/UDisks2"), manager, QStringLiteral("InterfacesRemoved"), this, SLOT(onUdisksSignal(QDBusMessage)));
            bus.connect(service, QString(), QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("PropertiesChanged"), this, SLOT(onUdisksSignal(QDBusMessage)));
        }
    }
    rebuild();
    if (!m_udisksFake)
        refreshUdisks();
    auto *notifier = Solid::DeviceNotifier::instance();
    connect(notifier, &Solid::DeviceNotifier::deviceAdded, this, &PlacesModel::rebuild);
    connect(notifier, &Solid::DeviceNotifier::deviceRemoved, this, &PlacesModel::rebuild);

    // Every mount and unmount, whoever makes it (udisks2, udiskie, a mount command, sshfs): poll() reports a change of the
    // mount table as an exception on /proc/self/mountinfo (Solid's own watch of the table works the same way).
    m_mountTimer.setSingleShot(true);
    m_mountTimer.setInterval(100);
    connect(&m_mountTimer, &QTimer::timeout, this, [this] {
        const QStringList points(m_pendingMounts.cbegin(), m_pendingMounts.cend());
        m_pendingMounts.clear();
        if (!points.isEmpty())
            emit mountsChanged(points);
    });
    for (const QString &point : mountPoints(readMountInfo()))
        m_mountPoints.insert(point);
    if (!mountTableHook()) {
        m_mountTable.setFileName(QStringLiteral("/proc/self/mountinfo"));
        if (m_mountTable.open(QIODevice::ReadOnly | QIODevice::Unbuffered)) {
            m_mountNotifier = new QSocketNotifier(m_mountTable.handle(), QSocketNotifier::Exception, this);
            connect(m_mountNotifier, &QSocketNotifier::activated, this, &PlacesModel::readMountTable);
        }
    }

    // trashChanged marks KIO's cached listing of trash:/ out of date, or updates the listings of it that are shown: KIO keeps
    // one cache of listings per process (KCoreDirListerCache), which any lister reaches.
    m_trashLister = new KCoreDirLister(this);
    m_trashLister->setAutoErrorHandlingEnabled(false);
    connect(this, &PlacesModel::trashChanged, m_trashLister, [this] {
        m_trashLister->updateDirectory(QUrl(QStringLiteral("trash:/")));
    });

    // The Trash entry shows full or empty (checkTrash), read again when a trash folder changes.
    if (devSession())
        return;
    m_trashFiles = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/Trash/files");
    m_trashTimer.setSingleShot(true);
    m_trashTimer.setInterval(200);
    connect(&m_trashTimer, &QTimer::timeout, this, &PlacesModel::checkTrash);
    m_trashListTimer.setSingleShot(true);
    m_trashListTimer.setInterval(200);
    connect(&m_trashListTimer, &QTimer::timeout, this, &PlacesModel::trashChanged);
    // At most one check per interval while changes keep coming, never postponed by them: emptying a large Trash removes its items
    // one by one for a long time, and its listing follows as they go instead of waiting for the end. The listings are told only
    // of a change of a trash itself (a files folder, the home Trash folder that holds one): the data folder is watched only
    // until the home Trash is made, and any other save there must not list the Trash again (review of the Trash fix).
    const auto soon = [this](const QString &path) {
        if (!m_trashTimer.isActive())
            m_trashTimer.start();
        if (PlacesModel::trashListingPath(path, m_trashFiles, m_volumeTrashes) && !m_trashListTimer.isActive())
            m_trashListTimer.start();
    };
    connect(&m_trashWatcher, &QFileSystemWatcher::fileChanged, this, soon);
    connect(&m_trashWatcher, &QFileSystemWatcher::directoryChanged, this, soon);
    checkTrash();
}

bool PlacesModel::trashListingPath(const QString &path, const QString &trashFiles, const QStringList &volumeTrashes)
{
    if (path.isEmpty() || trashFiles.isEmpty())
        return false;
    const QString clean = QDir::cleanPath(path);
    if (clean == QDir::cleanPath(trashFiles) || clean == QFileInfo(trashFiles).absolutePath())
        return true;
    return std::any_of(volumeTrashes.cbegin(), volumeTrashes.cend(), [&clean](const QString &files) { return clean == QDir::cleanPath(files); });
}

QStringList PlacesModel::mountPoints(const QByteArray &mountinfo)
{
    QStringList out;
    for (const QByteArray &line : mountinfo.split('\n')) {
        const auto mount = mountOf(line);
        if (!mount.first.isEmpty() && !out.contains(mount.first))
            out.append(mount.first);
    }
    return out;
}

QStringList PlacesModel::volumeTrashCandidates(const QByteArray &mountinfo, uint uid)
{
    // Disk file systems only, fixed or removable (a USB stick's vfat or exfat too): an allowlist, like FsKind's.
    static const QList<QByteArray> disks = {"ext2", "ext3", "ext4", "btrfs", "xfs", "f2fs", "zfs", "jfs", "bcachefs", "reiserfs", "nilfs2",
                                            "vfat", "msdos", "exfat", "ntfs", "ntfs3", "fuseblk", "hfs", "hfsplus", "udf"};
    const QString id = QString::number(uid);
    QStringList out;
    for (const QByteArray &line : mountinfo.split('\n')) {
        const auto mount = mountOf(line);
        if (mount.first.isEmpty() || !disks.contains(mount.second))
            continue;
        const QString top = mount.first == QLatin1String("/") ? QString() : mount.first;
        for (const QString &files : {top + QStringLiteral("/.Trash/") + id + QStringLiteral("/files"), top + QStringLiteral("/.Trash-") + id + QStringLiteral("/files")}) {
            if (!out.contains(files))
                out.append(files);
        }
    }
    return out;
}

void PlacesModel::setMountTableForTest(std::function<QByteArray()> read)
{
    mountTableHook() = std::move(read);
}

void PlacesModel::checkTrash()
{
    // The watches follow the folders made later: the home trash (its Trash folder and files folder appear with the first item
    // ever trashed; until then the data folder that will hold them is watched, so the first item another program trashes is
    // seen at once), and the other volumes' trashes the last check found.
    const QString trashDir = QFileInfo(m_trashFiles).absolutePath();
    const QString dataDir = QFileInfo(trashDir).absolutePath();
    const auto watching = [this](const QString &path) { return m_trashWatcher.directories().contains(path); };
    bool appeared = false;
    for (const QString &path : {trashDir, m_trashFiles}) {
        if (!watching(path) && QFileInfo(path).isDir()) {
            m_trashWatcher.addPath(path);
            appeared = true;
        }
    }
    if (!watching(trashDir) && !watching(dataDir) && QFileInfo(dataDir).isDir())
        m_trashWatcher.addPath(dataDir);
    else if (watching(trashDir) && watching(dataDir))
        m_trashWatcher.removePath(dataDir);
    // A trash folder made since the last check may have had an item before its watch: the listings look once.
    if (appeared && m_trashChecked && !m_trashListTimer.isActive())
        m_trashListTimer.start();
    m_trashChecked = true;

    struct State {
        bool empty = true;
        QStringList volumes;
    };
    auto state = std::make_shared<State>();
    Workers::run(
        this,
        [files = m_trashFiles, state] {
            state->empty = !holdsEntry(files);
            // Another volume's trash, found as KIO finds it: <top>/.Trash/<uid> (the shared .Trash must be a real folder with the
            // sticky bit) or <top>/.Trash-<uid>, a real folder; one on the home's own file system is the home trash for KIO
            // (a bind mount), and the same folder reached through two mount points counts once.
            struct stat home{};
            const bool homeKnown = ::stat(QFile::encodeName(QDir::homePath()).constData(), &home) == 0;
            const QString own = QStringLiteral(".Trash-") + QString::number(::getuid());
            QSet<QPair<qulonglong, qulonglong>> seen;
            for (const QString &candidate : volumeTrashCandidates(readMountInfo(), ::getuid())) {
                const QString trash = QFileInfo(candidate).path();
                struct stat st{};
                if (!realFolder(trash, &st) || (homeKnown && st.st_dev == home.st_dev))
                    continue;
                if (QFileInfo(trash).fileName() != own) {
                    struct stat shared{};
                    if (!realFolder(QFileInfo(trash).path(), &shared) || !(shared.st_mode & S_ISVTX))
                        continue;
                }
                const QPair<qulonglong, qulonglong> key(qulonglong(st.st_dev), qulonglong(st.st_ino));
                struct stat filesStat{};
                if (seen.contains(key) || !realFolder(candidate, &filesStat))
                    continue;
                seen.insert(key);
                state->volumes.append(candidate);
                if (state->empty && holdsEntry(candidate))
                    state->empty = false;
            }
        },
        [this, state] {
            for (const QString &gone : std::as_const(m_volumeTrashes)) {
                if (!state->volumes.contains(gone) && m_trashWatcher.directories().contains(gone))
                    m_trashWatcher.removePath(gone);
            }
            for (const QString &files : std::as_const(state->volumes)) {
                if (!m_trashWatcher.directories().contains(files))
                    m_trashWatcher.addPath(files);
            }
            const bool moved = m_volumeTrashes != state->volumes;
            m_volumeTrashes = state->volumes;
            // A volume's trash came (a volume mounted) or went: the listings of trash:/ show what the trashes hold now.
            if (moved && m_trashVolumesKnown && !m_trashListTimer.isActive())
                m_trashListTimer.start();
            m_trashVolumesKnown = true;
            setTrashEmpty(state->empty);
        });
}

void PlacesModel::trashTouched()
{
    if (!m_trashFiles.isEmpty() && !m_trashTimer.isActive())
        m_trashTimer.start();
}

void PlacesModel::setTrashEmpty(bool empty)
{
    if (empty == m_trashEmpty)
        return;
    m_trashEmpty = empty;
    emit trashEmptyChanged();
    for (int i = 0; i < m_places.size(); ++i) {
        if (m_places[i].kind == QLatin1String("trash")) {
            m_places[i].iconName = PlaceSymbols::trash(empty);
            emit dataChanged(index(i), index(i), {IconNameRole});
        }
    }
}

bool PlacesModel::networkAvailable() const
{
    return KProtocolInfo::isKnownProtocol(QStringLiteral("smb")) || KProtocolInfo::isKnownProtocol(QStringLiteral("sftp"));
}

void PlacesModel::rebuild()
{
    relist();
    probeFolders();
}

void PlacesModel::probeFolders()
{
    QStringList folders;
    for (const Place &p : m_places + m_standard)
        if ((p.kind == QLatin1String("folder") || p.kind == QLatin1String("pinned")) && p.url.isLocalFile() && !folders.contains(p.url.toLocalFile()))
            folders << p.url.toLocalFile();
    // The standard folders the list may not show (one answered missing before) are asked again too. One call each: a hung
    // one keeps no other from its answer.
    for (auto it = m_folderKinds.cbegin(); it != m_folderKinds.cend(); ++it)
        if (!folders.contains(it.key()))
            folders << it.key();
    m_folderTokens.clear();
    for (const QString &folder : std::as_const(folders))
        m_folderTokens.insert(m_disk.probe({folder}));
}

void PlacesModel::relist()
{
    QList<Place> places;
    m_standard.clear();
    // A place of Files' own, listed unless it was removed from the sidebar.
    const auto addStandard = [this, &places](const Place &place) {
        m_standard.append(place);
        if (!m_hidden.contains(NavLogic::sidebarUrl(place.url)))
            places.append(place);
    };
    const QString home = QDir::homePath();
    // Recents first, under no heading (decision F-5).
    Place recents;
    recents.section = QStringLiteral("recents");
    recents.name = tr("Recents");
    recents.url = Recents::locationUrl();
    recents.iconName = PlaceSymbols::recents();
    recents.kind = QStringLiteral("recents");
    addStandard(recents);
    struct Standard {
        QStandardPaths::StandardLocation location;
        QString name;
    };
    // Each with Grassfield's own symbol (PlaceSymbols; UI audit of 2026-12-12, T3), never the installed icon theme's.
    const QList<Standard> standard = {
        {QStandardPaths::HomeLocation, tr("Home")},
        {QStandardPaths::DesktopLocation, tr("Desktop")},
        {QStandardPaths::DocumentsLocation, tr("Documents")},
        {QStandardPaths::DownloadLocation, tr("Downloads")},
        {QStandardPaths::PicturesLocation, tr("Pictures")},
        {QStandardPaths::MusicLocation, tr("Music")},
        {QStandardPaths::MoviesLocation, tr("Videos")},
    };
    for (const Standard &s : standard) {
        // Finder's Favorites: the Applications folder comes before Desktop, Documents and Downloads.
        if (s.location == QStandardPaths::DesktopLocation) {
            Place apps;
            apps.section = QStringLiteral("favorites");
            apps.name = tr("Applications");
            apps.url = ApplicationsLogic::locationUrl();
            apps.iconName = PlaceSymbols::applications();
            apps.kind = QStringLiteral("applications");
            addStandard(apps);
        }
        const QString path = QDir::cleanPath(QStandardPaths::writableLocation(s.location));
        // Only folders that exist (the disk's answer; a folder not asked yet is listed); xdg-user-dirs maps missing ones to
        // $HOME, which is listed once (compared as paths: the disk is not read on this thread).
        if (path.isEmpty() || path == QLatin1String(".") || (s.location != QStandardPaths::HomeLocation && path == QDir::cleanPath(home)))
            continue;
        const int kind = m_folderKinds.value(path, 2);
        if (kind == 0 || kind == 1)
            continue;
        Place p;
        p.section = QStringLiteral("favorites");
        p.name = s.name;
        p.url = QUrl::fromLocalFile(path);
        p.iconName = PlaceSymbols::forLocation(s.location);
        p.kind = QStringLiteral("folder");
        p.unavailable = kind == DiskProbe::kNotResponding;
        addStandard(p);
    }

    // The folders the user added, after the standard places, in their order (the Finder's Favorites). Never read here: a
    // local one is asked about off the GUI thread with the standard folders (DiskProbe), and one that is gone or does not
    // answer stays listed, dimmed, as the Finder shows a missing sidebar item.
    m_firstPinnedRow = int(places.size());
    for (const QUrl &url : std::as_const(m_pinned)) {
        Place p;
        p.section = QStringLiteral("favorites");
        const QString path = url.isLocalFile() ? url.toLocalFile() : QString();
        p.name = path == QLatin1String("/") ? tr("Computer") : !url.fileName().isEmpty() ? url.fileName() : url.host().isEmpty() ? url.toDisplayString() : url.host();
        p.url = url;
        p.iconName = PlaceSymbols::folder(url.isLocalFile());
        p.kind = QStringLiteral("pinned");
        const int kind = path.isEmpty() ? 2 : m_folderKinds.value(path, 2);
        p.unavailable = kind == 0 || kind == 1 || kind == DiskProbe::kNotResponding;
        places.append(p);
    }

    // Saved searches the user added to the sidebar, after the folders (the Finder's Favorites).
    for (const SavedSearch &search : std::as_const(m_savedSearches)) {
        Place p;
        p.section = QStringLiteral("favorites");
        p.name = search.name;
        p.url = search.url;
        p.iconName = PlaceSymbols::savedSearch();
        p.kind = QStringLiteral("savedSearch");
        p.tag = search.file;
        places.append(p);
    }

    Place computer;
    computer.section = QStringLiteral("locations");
    computer.name = tr("Computer");
    computer.url = QUrl::fromLocalFile(QStringLiteral("/"));
    computer.iconName = PlaceSymbols::computer();
    computer.kind = QStringLiteral("volume");
    addStandard(computer);
    places += devicePlaces();
    places += phonePlaces();

    if (networkAvailable()) {
        Place network;
        network.section = QStringLiteral("locations");
        network.name = tr("Network");
        network.url = QUrl(QStringLiteral("remote:/"));
        network.iconName = PlaceSymbols::network();
        network.kind = QStringLiteral("network");
        addStandard(network);
    }

    if (!devSession()) {
        Place trash;
        trash.section = QStringLiteral("locations");
        trash.name = tr("Trash");
        trash.url = QUrl(QStringLiteral("trash:/"));
        trash.iconName = PlaceSymbols::trash(m_trashEmpty);
        trash.kind = QStringLiteral("trash");
        addStandard(trash);
    }

    for (const QString &tag : std::as_const(m_tags)) {
        Place p;
        p.section = QStringLiteral("tags");
        p.name = TagLogic::displayName(tag);
        p.kind = QStringLiteral("tag");
        p.tag = tag;
        p.tagColor = TagLogic::colorIndex(tag);
        places.append(p);
    }

    apply(places);
    emit favoritesChanged();
}

QString PlacesModel::identity(const Place &p)
{
    const QChar sep(0x1f);
    return p.section + sep + p.kind + sep + p.url.toString() + sep + p.tag + sep + p.udi;
}

void PlacesModel::apply(const QList<Place> &places)
{
    QStringList keys;
    QSet<QString> wanted;
    keys.reserve(places.size());
    for (const Place &p : places) {
        const QString key = identity(p);
        if (wanted.contains(key)) {
            // Two rows alike (none of the lists makes one): no diff can tell them apart.
            beginResetModel();
            m_places = places;
            endResetModel();
            return;
        }
        wanted.insert(key);
        keys.append(key);
    }
    // The rows that went, a run of neighbours at a time, from the end.
    for (int i = int(m_places.size()) - 1; i >= 0; --i) {
        if (wanted.contains(identity(m_places.at(i))))
            continue;
        int first = i;
        while (first > 0 && !wanted.contains(identity(m_places.at(first - 1))))
            --first;
        beginRemoveRows(QModelIndex(), first, i);
        m_places.remove(first, i - first + 1);
        endRemoveRows();
        i = first;
    }
    // Then in the new order: a row in place may have changed, one further down moves up, a new one comes in.
    for (int i = 0; i < places.size(); ++i) {
        if (i < m_places.size() && identity(m_places.at(i)) == keys.at(i)) {
            if (!(m_places.at(i) == places.at(i))) {
                m_places[i] = places.at(i);
                emit dataChanged(index(i), index(i));
            }
            continue;
        }
        int from = -1;
        for (int j = i + 1; j < m_places.size(); ++j) {
            if (identity(m_places.at(j)) == keys.at(i)) {
                from = j;
                break;
            }
        }
        if (from >= 0) {
            beginMoveRows(QModelIndex(), from, from, QModelIndex(), i);
            m_places.move(from, i);
            endMoveRows();
            if (!(m_places.at(i) == places.at(i))) {
                m_places[i] = places.at(i);
                emit dataChanged(index(i), index(i));
            }
        } else {
            beginInsertRows(QModelIndex(), i, i);
            m_places.insert(i, places.at(i));
            endInsertRows();
        }
    }
}

void PlacesModel::setFavorites(const QList<QUrl> &pinned, const QList<QUrl> &hidden)
{
    if (pinned == m_pinned && hidden == m_hidden)
        return;
    const bool newFolders = pinned != m_pinned;
    m_pinned = pinned;
    m_hidden = hidden;
    // A new folder is asked about (rebuild probes the folders listed); a removed one only leaves the list.
    if (newFolders)
        rebuild();
    else
        relist();
}

bool PlacesModel::inFavorites(const QUrl &url) const
{
    const QUrl clean = NavLogic::sidebarUrl(url);
    for (const Place &p : m_places) {
        if (p.section == QLatin1String("favorites") && p.kind != QLatin1String("savedSearch") && NavLogic::sidebarUrl(p.url) == clean)
            return true;
    }
    return false;
}

QVariantList PlacesModel::standardPlaces() const
{
    QVariantList out;
    for (const Place &p : m_standard)
        out.append(QVariantMap{{QStringLiteral("url"), p.url}, {QStringLiteral("name"), p.name}, {QStringLiteral("kind"), p.kind},
                               {QStringLiteral("shown"), !m_hidden.contains(NavLogic::sidebarUrl(p.url))}});
    return out;
}

bool PlacesModel::isStandard(const QUrl &url) const
{
    return std::any_of(m_standard.cbegin(), m_standard.cend(), [clean = NavLogic::sidebarUrl(url)](const Place &p) { return NavLogic::sidebarUrl(p.url) == clean; });
}

QList<PlacesModel::Place> PlacesModel::devicePlaces()
{
    QList<Place> out;
    QSet<QString> listed;
    const QList<Solid::Device> devices = Solid::Device::listFromType(Solid::DeviceInterface::StorageAccess);
    for (const Solid::Device &device : devices) {
        const auto *access = device.as<Solid::StorageAccess>();
        const auto *volume = device.as<Solid::StorageVolume>();
        if (!access || access->isIgnored())
            continue;
        if (volume && (volume->isIgnored() || volume->usage() != Solid::StorageVolume::FileSystem))
            continue;
        // The root is Computer, listed above or taken off the sidebar: Solid lists it as a volume when it is an overlay (a live
        // image, a container).
        if (access->isAccessible() && access->filePath() == QLatin1String("/"))
            continue;
        const auto *drive = driveOf(device);
        Place p;
        p.section = QStringLiteral("locations");
        p.name = volume && !volume->label().isEmpty() ? volume->label() : device.description();
        p.udi = device.udi();
        p.mounted = access->isAccessible();
        p.url = p.mounted ? QUrl::fromLocalFile(access->filePath()) : QUrl();
        p.iconName = PlaceSymbols::forDevice(device.icon());
        p.kind = QStringLiteral("volume");
        p.ejectable = p.mounted && drive && (drive->isRemovable() || drive->isHotpluggable());
        p.unmountable = p.mounted && !p.ejectable && !VolumeLogic::isSystemMountPoint(access->filePath());
        p.busy = m_busy.contains(p.udi);
        out.append(p);
        listed.insert(p.udi);
        // Follow mounts and unmounts done elsewhere.
        connect(access, &Solid::StorageAccess::accessibilityChanged, this, &PlacesModel::rebuild, Qt::UniqueConnection);
    }
    // The internal drives' filesystems (and any other udisks2 volume) Solid does not list.
    for (const VolumeLogic::Volume &volume : std::as_const(m_udisks)) {
        if (listed.contains(volume.path))
            continue;
        Place p;
        p.section = QStringLiteral("locations");
        p.name = volume.name;
        p.udi = volume.path;
        p.mounted = !volume.mountPoint.isEmpty();
        p.url = p.mounted ? QUrl::fromLocalFile(volume.mountPoint) : QUrl();
        p.iconName = PlaceSymbols::forDevice(volume.icon);
        p.kind = QStringLiteral("volume");
        p.locked = volume.locked;
        p.unmountable = p.mounted; // VolumeLogic leaves the system's out
        p.udisks = true;
        p.busy = m_busy.contains(p.udi);
        out.append(p);
    }
    return out;
}

void PlacesModel::followPhones()
{
    if (!m_phoneWatch) {
        m_phoneWatch = new Phones(this);
        connect(m_phoneWatch, &Phones::changed, this, [this] { setPhones(m_phoneWatch->list()); });
    }
    m_phoneWatch->follow();
}

QList<PlacesModel::Place> PlacesModel::phonePlaces() const
{
    QList<Place> out;
    for (const PhoneLogic::Phone &phone : m_phones) {
        // Nothing to eject: what is copied to it is there when the copy ends.
        Place p;
        p.section = QStringLiteral("locations");
        p.name = phone.name;
        p.url = phone.url;
        p.iconName = PlaceSymbols::forPhone(phone.icon);
        p.kind = QStringLiteral("phone");
        p.udi = phone.udi;
        out.append(p);
    }
    return out;
}

void PlacesModel::setPhones(const QList<PhoneLogic::Phone> &phones)
{
    QList<PhoneLogic::Phone> next = phones;
    QList<QUrl> gone;
    for (const PhoneLogic::Phone &known : std::as_const(m_phones)) {
        const auto same = std::find_if(next.begin(), next.end(), [&known](const PhoneLogic::Phone &p) { return p.udi == known.udi; });
        if (same == next.end())
            gone.append(PhoneLogic::root(known.url));
        else if (PhoneLogic::udiOf(known.url).isEmpty() && !PhoneLogic::udiOf(same->url).isEmpty())
            *same = known; // it has told its name since
    }
    if (next == m_phones)
        return;
    m_phones = next;
    PhoneLogic::setNames(m_phones);
    relist();
    emit phonesChanged(gone);
}

void PlacesModel::phoneSentTo(const QUrl &from, const QUrl &to)
{
    const QString udi = PhoneLogic::udiOf(from);
    const QUrl device = PhoneLogic::root(to);
    if (udi.isEmpty() || !device.isValid() || !PhoneLogic::udiOf(to).isEmpty())
        return;
    for (PhoneLogic::Phone &phone : m_phones) {
        if (phone.udi != udi || phone.url == device)
            continue;
        phone.url = device;
        phone.name = PhoneLogic::nameOf(to);
        PhoneLogic::setNames(m_phones);
        relist();
        return;
    }
}

void PlacesModel::setUdisksVolumes(const QList<VolumeLogic::Volume> &volumes)
{
    if (volumes == m_udisks && m_udisksKnown)
        return;
    const auto pointsOf = [](const QList<VolumeLogic::Volume> &list) {
        QSet<QString> out;
        for (const VolumeLogic::Volume &v : list) {
            if (!v.mountPoint.isEmpty())
                out.insert(QDir::cleanPath(v.mountPoint));
        }
        return out;
    };
    const QSet<QString> before = pointsOf(m_udisks);
    const QSet<QString> after = pointsOf(volumes);
    const bool first = !m_udisksKnown;
    m_udisksKnown = true;
    m_udisks = volumes;
    relist();
    // A volume mounted or unmounted (udiskie, the sidebar, another app): only rebuild() asked the folders about, so a favorite on
    // a stick stayed dimmed after the stick was mounted until Files started again (audit 2026-11-30, 3.5). The first list is
    // what was there already.
    if (first)
        return;
    QStringList moved;
    for (const QString &p : after) {
        if (!before.contains(p))
            moved.append(p);
    }
    for (const QString &p : before) {
        if (!after.contains(p))
            moved.append(p);
    }
    if (!moved.isEmpty())
        mountPointsMoved(moved);
}

void PlacesModel::readMountTable()
{
    // The table as it is now, from the start of the file whose poll() reported the change (reading it touches no mount).
    QByteArray table;
    if (m_mountTable.isOpen() && m_mountTable.seek(0))
        table = m_mountTable.readAll();
    const QStringList now = mountPoints(table.isEmpty() ? readMountInfo() : table);
    const QSet<QString> current(now.cbegin(), now.cend());
    QStringList moved;
    for (const QString &p : current) {
        if (!m_mountPoints.contains(p))
            moved.append(p);
    }
    for (const QString &p : std::as_const(m_mountPoints)) {
        if (!current.contains(p))
            moved.append(p);
    }
    m_mountPoints = current;
    if (!moved.isEmpty())
        mountPointsMoved(moved);
}

void PlacesModel::mountPointsMoved(const QStringList &points)
{
    probeFolders();
    if (!m_trashFiles.isEmpty() && !m_trashTimer.isActive())
        m_trashTimer.start();
    for (const QString &p : points)
        m_pendingMounts.insert(p);
    m_mountTimer.start();
}

void PlacesModel::setUdisksTree(const VolumeLogic::ObjectMap &tree)
{
    setUdisksVolumes(VolumeLogic::volumes(tree));
}

void PlacesModel::onUdisksSignal(const QDBusMessage &message)
{
    if (message.member() == QLatin1String("PropertiesChanged")) {
        // Only what changes a volume: its filesystem (mount points), its block device (label, type), its partition, its lock.
        const QString interface = message.arguments().value(0).toString();
        if (!interface.endsWith(QLatin1String(".Filesystem")) && !interface.endsWith(QLatin1String(".Block")) && !interface.endsWith(QLatin1String(".Partition"))
            && !interface.endsWith(QLatin1String(".Encrypted")))
            return;
    }
    m_udisksTimer.start();
}

void PlacesModel::refreshUdisks(std::function<void()> then)
{
    if (m_udisksFake)
        return;
    QDBusMessage call = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.UDisks2"), QStringLiteral("/org/freedesktop/UDisks2"),
                                                       QStringLiteral("org.freedesktop.DBus.ObjectManager"), QStringLiteral("GetManagedObjects"));
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(call), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, then](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        const QDBusPendingReply<VolumeLogic::ObjectMap> reply = *w;
        // No udisks2 (or no system bus): the list stays what Solid knows.
        if (reply.isError())
            return;
        setUdisksTree(reply.value());
        if (then)
            then();
    });
}

void PlacesModel::mountUdisks(const QString &path)
{
    // Filesystem.Mount with no options: udisks2 picks the mount point under /run/media/<user>, and asks polkit, which our own
    // session agent answers when the disk is a system one. Never anything but a mount.
    QDBusMessage call = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.UDisks2"), path, QStringLiteral("org.freedesktop.UDisks2.Filesystem"),
                                                       QStringLiteral("Mount"));
    call << QVariantMap();
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(call), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, path](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        const QDBusPendingReply<QString> reply = *w;
        setBusy(path, false);
        if (reply.isError()) {
            // "Already mounted" is not a failure: the list was behind (udiskie mounts a stick as it comes, and the click came
            // first). It opens as if mounted here once udisks2 says where (audit 2026-11-30, 3.6: the click did nothing).
            if (reply.error().name() == QLatin1String("org.freedesktop.UDisks2.Error.AlreadyMounted")) {
                refreshUdisks([this, path] {
                    for (const VolumeLogic::Volume &v : std::as_const(m_udisks)) {
                        if (v.path == path && !v.mountPoint.isEmpty()) {
                            emit mounted(QUrl::fromLocalFile(v.mountPoint));
                            return;
                        }
                    }
                });
                return;
            }
            if (VolumeActions::outcomeOf(reply.error().name()) != VolumeActions::Outcome::Dismissed)
                emit error(tr("The volume could not be mounted."));
            return;
        }
        refreshUdisks();
        emit mounted(QUrl::fromLocalFile(reply.value()));
    });
}

QString PlacesModel::inUseText(const QString &name)
{
    return tr("“%1” is in use. Close what uses it, then try again.").arg(FileLogic::displayName(name));
}

void PlacesModel::unlockUdisks(const QString &path, const QString &name)
{
    const auto volume = std::find_if(m_udisks.cbegin(), m_udisks.cend(), [&path](const VolumeLogic::Volume &v) { return v.path == path; });
    if (volume == m_udisks.cend())
        return;
    setBusy(path, true);
    VolumeActions::unlock(volume->device, this, [this, path, name](VolumeActions::Outcome outcome) {
        setBusy(path, false);
        // The volume it holds is another object, mounted by the same command: it opens as a mounted one does.
        refreshUdisks([this, path, outcome] {
            if (outcome != VolumeActions::Outcome::Done)
                return;
            for (const VolumeLogic::Volume &v : std::as_const(m_udisks)) {
                if (v.container == path && !v.mountPoint.isEmpty()) {
                    emit mounted(QUrl::fromLocalFile(v.mountPoint));
                    return;
                }
            }
        });
        if (outcome == VolumeActions::Outcome::Failed)
            emit error(tr("“%1” stays locked. Check its password, then try again.").arg(FileLogic::displayName(name)));
    });
}

void PlacesModel::unmountUdisks(const QString &path, const QString &name)
{
    const auto volume = std::find_if(m_udisks.cbegin(), m_udisks.cend(), [&path](const VolumeLogic::Volume &v) { return v.path == path; });
    setBusy(path, true);
    VolumeActions::unmount(QDBusConnection::systemBus(), path, volume == m_udisks.cend() ? QString() : volume->container, this,
                           [this, path, name](VolumeActions::Outcome outcome) {
                               setBusy(path, false);
                               refreshUdisks();
                               if (outcome == VolumeActions::Outcome::InUse)
                                   emit error(inUseText(name));
                               else if (outcome == VolumeActions::Outcome::Failed)
                                   emit error(tr("The volume could not be unmounted."));
                           });
}

int PlacesModel::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : int(m_places.size());
}

QVariant PlacesModel::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() >= m_places.size())
        return {};
    const Place &p = m_places.at(index.row());
    switch (role) {
    case Qt::DisplayRole:
    case NameRole:
        return p.name;
    case SectionRole:
        return p.section;
    case UrlRole:
        return p.url;
    case IconNameRole:
        return p.iconName;
    case KindRole:
        return p.kind;
    case UdiRole:
        return p.udi;
    case MountedRole:
        return p.mounted;
    case EjectableRole:
        return p.ejectable;
    case UnmountableRole:
        return p.unmountable;
    case LockedRole:
        return p.locked;
    case BusyRole:
        return p.busy;
    case TagRole:
        return p.tag;
    case TagColorRole:
        return p.tagColor;
    case UnavailableRole:
        return p.unavailable;
    }
    return {};
}

QHash<int, QByteArray> PlacesModel::roleNames() const
{
    return {{SectionRole, "section"}, {NameRole, "name"},       {UrlRole, "url"},
            {IconNameRole, "iconName"}, {KindRole, "kind"},     {UdiRole, "udi"},
            {MountedRole, "mounted"},   {EjectableRole, "ejectable"}, {UnmountableRole, "unmountable"}, {LockedRole, "locked"}, {BusyRole, "busy"},
            {TagRole, "tag"},           {TagColorRole, "tagColor"},   {UnavailableRole, "unavailable"}};
}

void PlacesModel::setSavedSearches(const QList<SavedSearch> &searches)
{
    const bool same = searches.size() == m_savedSearches.size()
                      && std::equal(searches.cbegin(), searches.cend(), m_savedSearches.cbegin(), [](const SavedSearch &a, const SavedSearch &b) {
                             return a.name == b.name && a.url == b.url && a.file == b.file;
                         });
    if (same)
        return;
    m_savedSearches = searches;
    relist();
}

void PlacesModel::setTags(const QStringList &tags)
{
    if (tags == m_tags)
        return;
    m_tags = tags;
    relist();
}

int PlacesModel::rowForUrl(const QUrl &url) const
{
    // A tag search highlights its tag.
    if (TagLogic::isSearchUrl(url)) {
        const QString tag = TagLogic::searchTag(url);
        for (int i = 0; i < m_places.size(); ++i) {
            if (m_places[i].kind == QLatin1String("tag") && TagLogic::sameTag(m_places[i].tag, tag))
                return i;
        }
        return -1;
    }
    const QUrl clean = NavLogic::canonicalUrl(url).adjusted(QUrl::StripTrailingSlash);
    for (int i = 0; i < m_places.size(); ++i) {
        if (m_places[i].url.isValid() && m_places[i].url.adjusted(QUrl::StripTrailingSlash) == clean)
            return i;
    }
    return -1;
}

void PlacesModel::setBusy(const QString &udi, bool busy)
{
    if (busy)
        m_busy.insert(udi);
    else
        m_busy.remove(udi);
    for (int i = 0; i < m_places.size(); ++i) {
        if (m_places[i].udi == udi) {
            m_places[i].busy = busy;
            emit dataChanged(index(i), index(i), {BusyRole});
        }
    }
}

void PlacesModel::mount(int row)
{
    if (row < 0 || row >= m_places.size() || m_places[row].udi.isEmpty())
        return;
    const QString udi = m_places[row].udi;
    if (m_places[row].busy)
        return; // a password is being asked for, or the mount is on its way
    if (m_places[row].udisks) {
        if (m_places[row].mounted)
            emit mounted(m_places[row].url);
        else if (m_places[row].locked && !m_udisksFake)
            unlockUdisks(udi, m_places[row].name);
        else if (!m_udisksFake) {
            setBusy(udi, true);
            mountUdisks(udi);
        }
        return;
    }
    Solid::Device device(udi);
    auto *access = device.as<Solid::StorageAccess>();
    if (!access)
        return;
    if (access->isAccessible()) {
        emit mounted(QUrl::fromLocalFile(access->filePath()));
        return;
    }
    connect(
        access, &Solid::StorageAccess::setupDone, this,
        [this, udi](Solid::ErrorType error, const QVariant &errorData, const QString &) {
            setBusy(udi, false);
            Solid::Device d(udi);
            auto *a = d.as<Solid::StorageAccess>();
            // Mounted meanwhile by someone else (udiskie): opened, not an error.
            if (error != Solid::NoError && !(a && a->isAccessible())) {
                emit this->error(errorData.toString().isEmpty() ? tr("The volume could not be mounted.") : errorData.toString());
                return;
            }
            if (a)
                emit mounted(QUrl::fromLocalFile(a->filePath()));
        },
        Qt::SingleShotConnection);
    setBusy(udi, true);
    access->setup();
}

void PlacesModel::eject(int row)
{
    if (row < 0 || row >= m_places.size() || m_places[row].udi.isEmpty())
        return;
    if (m_places[row].unmountable) {
        if (!m_udisksFake)
            unmountUdisks(m_places[row].udi, m_places[row].name);
        return;
    }
    if (!m_places[row].ejectable)
        return;
    const QString udi = m_places[row].udi;
    const QString name = m_places[row].name;
    Solid::Device device(udi);
    auto *access = device.as<Solid::StorageAccess>();
    if (!access)
        return;
    connect(
        access, &Solid::StorageAccess::teardownDone, this,
        [this, udi, name](Solid::ErrorType error, const QVariant &errorData, const QString &) {
            setBusy(udi, false);
            if (error == Solid::UserCanceled)
                return;
            if (error != Solid::NoError) {
                emit this->error(error == Solid::DeviceBusy ? inUseText(name) : errorData.toString().isEmpty() ? tr("The volume could not be ejected.") : errorData.toString());
                return;
            }
            // Optical media also leave the drive.
            Solid::Device d(udi);
            Solid::Device parent = d.parent();
            if (parent.isValid() && parent.is<Solid::OpticalDrive>())
                parent.as<Solid::OpticalDrive>()->eject();
        },
        Qt::SingleShotConnection);
    setBusy(udi, true);
    access->teardown();
}
