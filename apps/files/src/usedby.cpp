#include "usedby.h"

#include "workers.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>

#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

namespace UsedBy
{
namespace
{
struct Item {
    QByteArray path;
    quint64 device = 0;
    quint64 inode = 0;
};

// The device and inode behind `path`, its links followed, without asking a server (a link of /proc is followed by the kernel to
// the open file itself: nothing is opened).
bool identity(const QByteArray &path, quint64 *device, quint64 *inode)
{
    struct statx st {};
    if (::statx(AT_FDCWD, path.constData(), AT_STATX_DONT_SYNC, STATX_INO, &st) != 0)
        return false;
    *device = quint64(st.stx_dev_major) << 32 | st.stx_dev_minor;
    *inode = st.stx_ino;
    return true;
}

// Where a link of /proc leads; the kernel's own words for what is no path ("pipe:[123]") stay as they are.
QByteArray linkText(const QByteArray &link)
{
    char text[4096];
    const ssize_t n = ::readlink(link.constData(), text, sizeof text);
    return n > 0 ? QByteArray(text, n) : QByteArray();
}

int itemAt(QByteArray path, const QList<Item> &items)
{
    if (!path.startsWith('/'))
        return -1;
    if (path.endsWith(" (deleted)"))
        path.chop(10);
    for (int i = 0; i < items.size(); ++i) {
        const QByteArray &item = items[i].path;
        if (path == item || (path.startsWith(item) && (item.endsWith('/') || path.at(item.size()) == '/')))
            return i;
    }
    return -1;
}

int heldThrough(const QByteArray &link, const QList<Item> &items)
{
    const QByteArray text = linkText(link);
    const int byPath = itemAt(text, items);
    if (byPath >= 0 || !text.startsWith('/'))
        return byPath;
    quint64 device = 0;
    quint64 inode = 0;
    if (!identity(link, &device, &inode))
        return -1;
    for (int i = 0; i < items.size(); ++i) {
        if (items[i].inode == inode && items[i].device == device)
            return i;
    }
    return -1;
}

QByteArray read(const QByteArray &path)
{
    QFile f(QFile::decodeName(path));
    return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray();
}

int heldBy(const QByteArray &process, const QList<Item> &items)
{
    for (const char *link : {"/cwd", "/root", "/exe"}) {
        const int item = heldThrough(process + link, items);
        if (item >= 0)
            return item;
    }
    const QByteArray descriptors = process + "/fd";
    const QStringList numbers = QDir(QFile::decodeName(descriptors)).entryList(QDir::AllEntries | QDir::System | QDir::NoDotAndDotDot, QDir::NoSort);
    for (const QString &fd : numbers) {
        const int item = heldThrough(descriptors + '/' + fd.toLatin1(), items);
        if (item >= 0)
            return item;
    }
    // A file mapped in memory after its descriptor was closed: the sixth column of maps, a line break in it written "\012".
    const QByteArray maps = read(process + "/maps");
    QByteArray last;
    for (const QByteArray &line : maps.split('\n')) {
        const qsizetype slash = line.indexOf('/');
        const QByteArray path = slash < 0 ? QByteArray() : line.mid(slash);
        if (path.isEmpty() || path == last)
            continue;
        last = path;
        const int item = itemAt(QByteArray(path).replace("\\012", "\n"), items);
        if (item >= 0)
            return item;
    }
    return -1;
}
} // namespace

QString appIdOfUnit(const QString &unit)
{
    const bool scope = unit.endsWith(QLatin1String(".scope"));
    if (!unit.startsWith(QLatin1String("app-")) || !(scope || unit.endsWith(QLatin1String(".service"))))
        return {};
    // "app[-<launcher>]-<id>-<random>.scope" or "app[-<launcher>]-<id>[@<random>].service": "-" separates, one inside a part is
    // written "\x2d".
    QStringList parts = unit.sliced(4, unit.lastIndexOf(QLatin1Char('.')) - 4).section(QLatin1Char('@'), 0, 0).split(QLatin1Char('-'));
    if (scope)
        parts.removeLast();
    if (parts.isEmpty())
        return {};
    QByteArray id;
    const QByteArray last = parts.last().toUtf8();
    for (qsizetype i = 0; i < last.size(); ++i) {
        bool hex = false;
        const int byte = last.mid(i, 2) == "\\x" && i + 4 <= last.size() ? last.mid(i + 2, 2).toInt(&hex, 16) : 0;
        id += hex ? char(byte) : last.at(i);
        i += hex ? 3 : 0;
    }
    return QString::fromUtf8(id);
}

QList<Holder> holders(const QStringList &paths, const QString &proc)
{
    QList<Item> items;
    for (const QString &path : paths) {
        // A link's own place holds nothing: what is in use is the file or folder it leads to.
        const QString canonical = QFileInfo(path).canonicalFilePath();
        Item item{QFile::encodeName(canonical.isEmpty() ? QDir::cleanPath(path) : canonical)};
        identity(item.path, &item.device, &item.inode);
        items.append(item);
    }
    QList<Holder> found;
    const uid_t me = ::getuid();
    for (const QString &entry : QDir(proc).entryList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::NoSort)) {
        bool isPid = false;
        const int pid = entry.toInt(&isPid);
        if (!isPid)
            continue;
        if (Workers::stopping())
            return {};
        const QByteArray process = QFile::encodeName(proc + QLatin1Char('/') + entry);
        struct stat st {};
        if (::stat(process.constData(), &st) != 0 || st.st_uid != me)
            continue;
        const int item = heldBy(process, items);
        if (item < 0)
            continue;
        QString program = QFile::decodeName(linkText(process + "/exe"));
        if (program.endsWith(QLatin1String(" (deleted)")))
            program.chop(10);
        program = program.section(QLatin1Char('/'), -1);
        if (program.isEmpty())
            program = QString::fromUtf8(read(process + "/comm")).trimmed();
        const QString unit = QString::fromUtf8(read(process + "/cgroup")).trimmed().section(QLatin1Char('/'), -1);
        found.append({pid, program, appIdOfUnit(unit), item});
    }
    return found;
}
} // namespace UsedBy
