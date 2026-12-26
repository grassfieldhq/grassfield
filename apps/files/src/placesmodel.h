#pragma once

#include "diskprobe.h"
#include "phonelogic.h"
#include "volumelogic.h"

#include <QAbstractListModel>
#include <QDBusMessage>
#include <QFile>
#include <QFileSystemWatcher>
#include <QHash>
#include <QSet>
#include <QTimer>
#include <QList>
#include <QStringList>
#include <QUrl>

#include <functional>

class KCoreDirLister;
class Phones;
class QSocketNotifier;

// Sidebar entries: Favorites (Home, Applications, the standard user folders that exist), Locations (the system volume and
// Solid storage volumes, Network only when a KIO smb/sftp worker is installed, Trash) and Tags (the tags in use,
// FilesApp: colour tags first; a tag entry has no URL of its own, the sidebar searches it in the shown folder).
// Mount and eject go through Solid::StorageAccess (udisks2 + polkit); nothing is mounted by hand. Solid leaves out the other
// internal drives' filesystems (and any not mounted): those come from udisks2 itself (VolumeLogic: label or size name,
// no swap, EFI, recovery or the system's own mounts), and a click mounts them with udisks2's Filesystem.Mount (polkit asks
// through the session's agent when the disk is a system one). Nothing is formatted, partitioned or written. Whether each standard
// folder exists is asked off the GUI thread (DiskProbe, ADR-0035 4b-18): the list comes at once, a folder that is not there
// leaves it when the disk answers, and one that does not answer is listed dimmed ("unavailable"), as the Finder shows a
// server that went away, until its read returns (DiskProbe::answeredLate); Files and grassfield-portal's panels never wait on
// a hung mount for their sidebar.
class PlacesModel : public QAbstractListModel
{
    Q_OBJECT
    Q_PROPERTY(bool trashEmpty READ trashEmpty NOTIFY trashEmptyChanged)
    Q_PROPERTY(bool networkAvailable READ networkAvailable CONSTANT)
    // Favorites editing (FP-27): the row where the user's own folders start (right after the standard places, also when
    // there are none) and how many there are.
    Q_PROPERTY(int firstPinnedRow READ firstPinnedRow NOTIFY favoritesChanged)
    Q_PROPERTY(int pinnedCount READ pinnedCount NOTIFY favoritesChanged)
    // The places Files lists by itself, in their order, shown in the sidebar or not (FilesSettings.qml): {url, name, kind, shown}. Recents,
    // the user's folders that exist, Applications, Computer, Network, Trash; never a volume or a folder of the user's own.
    Q_PROPERTY(QVariantList standardPlaces READ standardPlaces NOTIFY favoritesChanged)

public:
    enum Roles {
        SectionRole = Qt::UserRole + 1,
        NameRole,
        UrlRole,
        IconNameRole,
        KindRole,
        UdiRole,
        MountedRole,
        EjectableRole,
        UnmountableRole,
        // An encrypted volume still locked: mount() asks for its password.
        LockedRole,
        BusyRole,
        // Tag entries: the stored tag and its palette index (-1 for a tag without a colour).
        TagRole,
        TagColorRole,
        // A standard folder whose disk does not answer (a hung mount): listed, dimmed.
        UnavailableRole,
    };
    Q_ENUM(Roles)

    // `disk`: how the standard folders are asked about (the tests give a slow disk).
    explicit PlacesModel(QObject *parent = nullptr, const DiskProbe::Options &disk = {});

    int rowCount(const QModelIndex &parent = QModelIndex()) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    bool trashEmpty() const { return m_trashEmpty; }
    bool networkAvailable() const;
    int firstPinnedRow() const { return m_firstPinnedRow; }
    int pinnedCount() const { return int(m_pinned.size()); }

    // Row whose URL is `url` or its closest ancestor among the entries (for the sidebar highlight), else -1.
    Q_INVOKABLE int rowForUrl(const QUrl &url) const;
    // Mount an unmounted volume (a locked one: its password is asked for first, by the session's own prompt); mounted(url)
    // follows on success, error(message) on failure, nothing when the person closes the request.
    Q_INVOKABLE void mount(int row);
    // Unmount a mounted volume (ejectable: a removable one, which also leaves its drive when that supports it; unmountable: any
    // other but the system's, R-6.13.11).
    Q_INVOKABLE void eject(int row);
    // Files trashed items (KIO): the full or empty state is read again (the first item trashed on a volume makes a trash
    // folder nothing watched yet).
    void trashTouched();

    // The udisks2 volumes Solid does not list (the tests and PlacesModel's own read of the bus give them).
    void setUdisksVolumes(const QList<VolumeLogic::Volume> &volumes);
    // The tree udisks2 returned, filtered by VolumeLogic::volumes.
    void setUdisksTree(const VolumeLogic::ObjectMap &tree);

    // Lists the phones, tablets and players plugged in, from now on (Phones): Files' own windows, not the panels of other applications,
    // whose files must be on this computer.
    void followPhones();
    void setPhones(const QList<PhoneLogic::Phone> &phones);
    // A phone opened by its device's name answered with its own (FolderModel::sentTo): its place has that name and that address.
    void phoneSentTo(const QUrl &from, const QUrl &to);

    // The Tags section (stored tag names, display order).
    void setTags(const QStringList &tags);
    // Saved searches shown in Favorites (the Finder's smart folders added to the sidebar): {name, search location, file}.
    struct SavedSearch {
        QString name;
        QUrl url;
        QString file;
    };
    void setSavedSearches(const QList<SavedSearch> &searches);
    // Favorites as the user edited them (NavLogic's lists): their own folders ("pinned" places, after the standard ones, in
    // this order) and the standard places they removed (Home, Applications, a user folder: by URL).
    void setFavorites(const QList<QUrl> &pinned, const QList<QUrl> &hidden);
    // Whether `url` is listed in Favorites now (a standard place not removed, or a folder of the user's).
    bool inFavorites(const QUrl &url) const;
    QVariantList standardPlaces() const;
    bool isStandard(const QUrl &url) const;
    // Whether a change the trash watch reported at `path` is one of a trash itself (the home trash's files folder or the Trash
    // folder that holds it, the files folder of another volume's trash), which the listings of trash:/ follow; a change in the
    // data folder (watched only until the home trash is made) is not.
    static bool trashListingPath(const QString &path, const QString &trashFiles, const QStringList &volumeTrashes = {});
    // The files folders the trashes of the other mounted volumes would have (the freedesktop.org trash specification, as KIO
    // finds them): <mount point>/.Trash/<uid>/files and <mount point>/.Trash-<uid>/files for every mount of a local disk file
    // system in `mountinfo` (/proc/self/mountinfo). Never a network, FUSE or pseudo file system: a look there could hang on a
    // dead server, and KIO's own scan leaves the pseudo ones out. Nothing is looked at here.
    static QStringList volumeTrashCandidates(const QByteArray &mountinfo, uint uid);
    // The mount points of `mountinfo` (/proc/self/mountinfo), unescaped.
    static QStringList mountPoints(const QByteArray &mountinfo);
    // Tests: what the mount table reads (null: /proc/self/mountinfo).
    static void setMountTableForTest(std::function<QByteArray()> read);

signals:
    void trashEmptyChanged();
    // A trash folder changed (the home trash or another mounted volume's; a throttled watch, never in a dev session), or Files
    // emptied the Trash: every listing of trash:/ in the process is updated, and a KIO listing of it kept in KIO's cache is
    // marked out of date (trashChanged is connected to that here); the listings of folders inside the Trash check they are
    // still there (FolderModel::trashChanged).
    void trashChanged();
    // File systems were mounted or unmounted at `points` (udisks2, or any mount: the mount table changed): the listings of
    // local folders on, above or right around them are listed again (FolderModel::mountsChanged).
    void mountsChanged(const QStringList &points);
    // Phones came or went: the folders shown of one that is there no longer (its address among `gone`), or that could not be read, are
    // listed again (FolderModel::phonesChanged).
    void phonesChanged(const QList<QUrl> &gone);
    void favoritesChanged();
    void mounted(const QUrl &url);
    void error(const QString &message);

private slots:
    // udisks2's ObjectManager and Properties signals: a disk came, went, mounted or unmounted (event driven, no polling).
    void onUdisksSignal(const QDBusMessage &message);

private:
    struct Place {
        QString section; // "recents" | "favorites" | "locations" | "tags"
        QString name;
        QUrl url;
        QString iconName;
        QString kind; // "recents" | "folder" | "applications" | "pinned" | "savedSearch" | "volume" | "phone" | "network" | "trash" | "tag"
        QString udi;
        bool mounted = true;
        bool ejectable = false;
        bool unmountable = false;
        bool locked = false;
        bool busy = false;
        QString tag;
        int tagColor = -1;
        bool unavailable = false;
        bool udisks = false; // listed from udisks2 (VolumeLogic), mounted through its Filesystem.Mount
        bool operator==(const Place &o) const
        {
            return section == o.section && name == o.name && url == o.url && iconName == o.iconName && kind == o.kind && udi == o.udi
                && mounted == o.mounted && ejectable == o.ejectable && unmountable == o.unmountable && locked == o.locked && busy == o.busy && tag == o.tag && tagColor == o.tagColor
                && unavailable == o.unavailable && udisks == o.udisks;
        }
    };
    // Which entry a row is (its section, kind, URL, tag, device): kept across lists, so a new list is applied as the rows that
    // came, went, moved or changed (audit F18), never as a reset: the sidebar keeps its delegates, hover and drop target.
    static QString identity(const Place &p);
    void apply(const QList<Place> &places);

    // The list again, then the standard folders asked about.
    void rebuild();
    QList<Place> phonePlaces() const;
    // The standard and pinned folders asked about again (DiskProbe).
    void probeFolders();
    // Mount points that came or went (udisks2's mount points, the mount table): the folders asked about again (a favorite on
    // a volume mounted now stops being dimmed, audit 2026-11-30, 3.5), the trashes read again, mountsChanged after a short
    // debounce (one burst, one signal).
    void mountPointsMoved(const QStringList &points);
    void readMountTable();
    // The list from what is known of the standard folders (no disk read).
    void relist();
    void setBusy(const QString &udi, bool busy);
    // Asks udisks2 for its objects (asynchronously; no udisks2 on the bus leaves the list as it is) and relists; then `then`.
    void refreshUdisks(std::function<void()> then = {});
    void mountUdisks(const QString &path);
    void unlockUdisks(const QString &path, const QString &name);
    void unmountUdisks(const QString &path, const QString &name);
    static QString inUseText(const QString &name);
    QList<Place> devicePlaces();

    QList<Place> m_places;
    QList<Place> m_standard; // hidden ones too
    QStringList m_tags;
    QList<SavedSearch> m_savedSearches;
    QList<QUrl> m_pinned;
    QList<QUrl> m_hidden;
    int m_firstPinnedRow = 0;
    // The Trash's full or empty state without listing it (a listing of trash:/ in every Files and panel process held every
    // item of the Trash): whether the files folder of any trash holds an entry (the home trash and those of the other mounted
    // volumes), read on a worker when one changes. Never KIO's record ([Status] Empty of trashrc): only KIO writes it, so a
    // trash emptied by gio stayed "full" there for ever (audit 2026-11-30, 3.4).
    QFileSystemWatcher m_trashWatcher;
    QTimer m_trashTimer;
    // Throttles trashChanged (the listings of trash:/), started only by a change of a trash itself (trashListingPath).
    QTimer m_trashListTimer;
    QString m_trashFiles;
    // The files folders of the other volumes' trashes the last check found (watched too).
    QStringList m_volumeTrashes;
    // Marks KIO's cached listing of trash:/ out of date (or updates the listings of it shown) on trashChanged: KIO keeps a
    // listing for 3 minutes after the last window left it, and gave it back unchanged (audit 2026-11-30, 3.2).
    KCoreDirLister *m_trashLister = nullptr;
    // A first check done (a home trash folder that appears later is a change); the volumes' trashes known once.
    bool m_trashChecked = false;
    bool m_trashVolumesKnown = false;
    void checkTrash();
    // The mount table (/proc/self/mountinfo: poll reports a change as an exception), the mount points it held, the udisks2
    // mount points, and the mount points that moved and are not told yet.
    QFile m_mountTable;
    QSocketNotifier *m_mountNotifier = nullptr;
    QSet<QString> m_mountPoints;
    QSet<QString> m_pendingMounts;
    QTimer m_mountTimer;
    void setTrashEmpty(bool empty);
    bool m_trashEmpty = true;
    DiskProbe m_disk;
    // What the disk last said of each standard folder (DiskProbe kinds); a folder not asked yet is listed.
    QHash<QString, int> m_folderKinds;
    QSet<int> m_folderTokens;
    QList<VolumeLogic::Volume> m_udisks;
    Phones *m_phoneWatch = nullptr;
    QList<PhoneLogic::Phone> m_phones;
    // Devices at work (a mount, an unmount, a password asked for): kept when the list is made again meanwhile.
    QSet<QString> m_busy;
    // udisks2 answered once (its first list is what was mounted already, not a change).
    bool m_udisksKnown = false;
    QTimer m_udisksTimer;
    bool m_udisksFake = false; // GRASSFIELD_FILES_FAKE_VOLUMES (dev session only): a file, no bus
};
