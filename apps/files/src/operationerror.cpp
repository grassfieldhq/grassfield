#include "operationerror.h"

#include "filelogic.h"
#include "navlogic.h"
#include "volumelogic.h"

#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QLocale>
#include <QStorageInfo>

#include <KIO/Global>
#include <KIO/Job>
#include <KJob>

#include <algorithm>

namespace OperationError
{
namespace
{
QString tr(const char *text, int n = -1)
{
    return QCoreApplication::translate("OperationError", text, nullptr, n);
}

QString size(qint64 bytes)
{
    return FileLogic::formatSize(bytes);
}

QString shown(const QString &name)
{
    return FileLogic::displayName(name);
}

QString later(const Facts &f)
{
    return f.advice ? QLatin1Char(' ') + tr("Try again in a moment.") : QString();
}

// What an error leaves of the operation: the originals are where they were (a move takes an item away only once it is written).
QString kept(const Facts &f)
{
    if (f.files > 1 && f.done > 0 && f.done < f.files) {
        return QLatin1Char(' ') + (f.moving ? tr("Files moved before that: %1 of %2; the others are still in their folder.") : tr("Files copied before that: %1 of %2."))
                                      .arg(QLocale().toString(f.done), QLocale().toString(f.files));
    }
    if (f.files > 1 && f.done == 0 && !f.moving)
        return QLatin1Char(' ') + tr("Nothing was copied.");
    return f.moving ? QLatin1Char(' ') + tr("What wasn’t moved is still in its folder.") : QString();
}

QString wentAway(const Place &place, const Facts &f, bool destination)
{
    const QString start = f.moving ? tr("“%1” was taken out, so the move stopped.") : f.to.name.isEmpty() && f.to.root.isEmpty() && !destination && f.files == 0
        ? tr("“%1” was taken out, so this stopped.")
        : tr("“%1” was taken out, so the copy stopped.");
    return start.arg(shown(place.name)) + (destination && !f.moving ? QLatin1Char(' ') + tr("Your originals are all still here.") : kept(f)) + QLatin1Char(' ')
        + (f.retry ? tr("Plug it in again, then press Try Again.") : tr("Plug it in again and start over; next time, eject it before you take it out."));
}
} // namespace

bool Place::gone() const
{
    if (root.isEmpty())
        return false;
    // Pulled out: its device goes at once, its mount a moment later (udisks2 takes it away).
    if (device.startsWith(QLatin1String("/dev/")) && !QFileInfo::exists(device))
        return true;
    const QStorageInfo now(root);
    return !now.isValid() || now.rootPath() != root || QString::fromLocal8Bit(now.device()) != device;
}

Place placeOf(const QUrl &url)
{
    Place place;
    if (!url.isLocalFile()) {
        place.server = !url.host().isEmpty();
        place.name = url.host();
        return place;
    }
    const QStorageInfo volume(url.toLocalFile());
    if (!volume.isValid() || VolumeLogic::isSystemMountPoint(volume.rootPath()))
        return place;
    place.root = volume.rootPath();
    place.device = QString::fromLocal8Bit(volume.device());
    // udisks2 names the mount point after the label; a volume without one gets its number, which says nothing.
    // Its size as the sidebar has it, the device's: the file system on it is a little smaller.
    QFile size(QStringLiteral("/sys/class/block/%1/size").arg(QFileInfo(QFileInfo(place.device).canonicalFilePath()).fileName()));
    const quint64 sectors = size.open(QIODevice::ReadOnly) ? size.readAll().trimmed().toULongLong() : 0;
    place.name = VolumeLogic::volumeName(volume.name(), sectors > 0 ? sectors * 512 : quint64(std::max<qint64>(0, volume.bytesTotal())));
    return place;
}

QString volumeTitle(const QUrl &url)
{
    const QString path = url.isLocalFile() ? QDir::cleanPath(url.toLocalFile()) : QString();
    if (path.isEmpty() || NavLogic::removableRoot(path) != path)
        return QString();
    const Place place = placeOf(url);
    return place.root == path ? place.name : QString();
}

int serverError(int error, const QString &said)
{
    if (error != KIO::ERR_WORKER_DEFINED && error != KIO::ERR_INTERNAL && error != KIO::ERR_UNKNOWN)
        return error;
    return said.contains(QLatin1String("resolve"), Qt::CaseInsensitive) || said.contains(QLatin1String("not known"), Qt::CaseInsensitive) ? KIO::ERR_UNKNOWN_HOST : KIO::ERR_CANNOT_CONNECT;
}

QString sentence(int errorIn, const Facts &f)
{
    const int error = f.to.server || f.from.server ? serverError(errorIn, f.said) : errorIn;
    const QString item = shown(f.item);
    const QString to = shown(f.to.name);
    const bool named = !item.isEmpty();
    if (error == KIO::ERR_USER_CANCELED || error == KIO::ERR_ABORTED || error == KJob::KilledJobError)
        return QString(); // asked for: nothing went wrong
    // The volume first: whatever KIO met then, its cause is that the volume is not there any more.
    if (f.to.gone())
        return wentAway(f.to, f, true);
    if (f.from.gone())
        return wentAway(f.from, f, false);
    switch (error) {
    case KIO::ERR_DISK_FULL: {
        QString start;
        if (f.missing > 0 && f.total > 0)
            start = to.isEmpty() ? tr("This disk lacks %1 to hold these items (%2 in all).").arg(size(f.missing), size(f.total))
                                 : tr("“%3” lacks %1 to hold these items (%2 in all).").arg(size(f.missing), size(f.total), to);
        else
            start = to.isEmpty() ? tr("There is no room left on this disk.") : tr("There is no room left on “%1”.").arg(to);
        return start + kept(f) + QLatin1Char(' ') + tr("Free some space there, then start over.");
    }
    case KIO::ERR_FILE_TOO_LARGE_FOR_FAT32:
        return (to.isEmpty() ? tr("“%1” is larger than 4 GB: this disk can’t hold a file of that size.").arg(item) : tr("“%1” is larger than 4 GB: “%2” can’t hold a file of that size.").arg(item, to))
            + kept(f) + QLatin1Char(' ') + tr("Use another disk, or one in the exFAT format.");
    case KIO::ERR_ACCESS_DENIED:
    case KIO::ERR_CANNOT_READ:
    case KIO::ERR_CANNOT_OPEN_FOR_READING:
        return (named ? tr("“%1” can’t be read: you don’t have permission, or the disk has a problem.").arg(item) : tr("You don’t have permission to do this here.")) + kept(f);
    case KIO::ERR_WRITE_ACCESS_DENIED:
    case KIO::ERR_CANNOT_WRITE:
    case KIO::ERR_CANNOT_OPEN_FOR_WRITING:
    case KIO::ERR_CANNOT_MKDIR:
        return (named ? tr("“%1” can’t be written there: the place is read-only, or you don’t have permission.").arg(item) : tr("Nothing can be written there: the place is read-only, or you don’t have permission."))
            + kept(f) + QLatin1Char(' ') + tr("Choose another folder.");
    case KIO::ERR_DOES_NOT_EXIST:
    case KIO::ERR_CANNOT_STAT:
    case KIO::ERR_CANNOT_ENTER_DIRECTORY:
        return (named ? tr("“%1” isn’t there any more: it was moved, renamed or deleted.").arg(item) : tr("An item isn’t there any more: it was moved, renamed or deleted.")) + kept(f);
    case KIO::ERR_FILE_ALREADY_EXIST:
    case KIO::ERR_DIR_ALREADY_EXIST:
        return (named ? tr("The folder already has an item named “%1”.").arg(item) : tr("The folder already has an item of that name.")) + QLatin1Char(' ') + tr("Rename one of the two, then start over.");
    case KIO::ERR_CANNOT_DELETE:
    case KIO::ERR_CANNOT_RMDIR:
    case KIO::ERR_CANNOT_DELETE_ORIGINAL:
        return named ? tr("“%1” can’t be deleted: you don’t have permission, or an app uses it.").arg(item) : tr("An item can’t be deleted: you don’t have permission, or an app uses it.");
    case KIO::ERR_CANNOT_RENAME:
    case KIO::ERR_CANNOT_RENAME_ORIGINAL:
        return named ? tr("“%1” can’t be renamed or moved: you don’t have permission, or an app uses it.").arg(item) : tr("An item can’t be renamed or moved: you don’t have permission, or an app uses it.");
    case KIO::ERR_CANNOT_SYMLINK:
    case KIO::ERR_SYMLINKS_NOT_SUPPORTED:
        return to.isEmpty() ? tr("This disk can’t hold links.") : tr("“%1” can’t hold links.").arg(to);
    case KIO::ERR_CANNOT_MOVE_INTO_ITSELF:
    case KIO::ERR_DROP_ON_ITSELF:
    case KIO::ERR_CYCLIC_COPY:
    case KIO::ERR_CYCLIC_LINK:
        return tr("A folder can’t be moved or copied into itself.");
    case KIO::ERR_IDENTICAL_FILES:
        return tr("The item is already in this folder.");
    case KIO::ERR_TRASH_FILE_TOO_LARGE:
        return (named ? tr("“%1” is too large for the Trash.").arg(item) : tr("This item is too large for the Trash.")) + QLatin1Char(' ') + tr("File › Delete Immediately deletes it without the Trash.");
    case KIO::ERR_TRASH_NOT_AVAILABLE:
        return tr("This disk has no Trash.") + QLatin1Char(' ') + tr("File › Delete Immediately deletes it without the Trash.");
    case KIO::ERR_UNKNOWN_HOST:
        return (to.isEmpty() ? tr("The server can’t be found.") : tr("The server “%1” can’t be found.").arg(to)) + QLatin1Char(' ') + tr("Check its name and your network connection.") + kept(f);
    case KIO::ERR_CANNOT_CONNECT:
    case KIO::ERR_CONNECTION_BROKEN:
    case KIO::ERR_SERVER_TIMEOUT:
    case KIO::ERR_CANNOT_CREATE_SOCKET:
        return (to.isEmpty() ? tr("The server isn’t responding.") : tr("The server “%1” isn’t responding.").arg(to)) + kept(f) + later(f);
    case KIO::ERR_CANNOT_LOGIN:
    case KIO::ERR_CANNOT_AUTHENTICATE:
    case KIO::ERR_PASSWD_SERVER:
        return tr("The server didn’t accept the name or the password.") + QLatin1Char(' ') + tr("Try again, and check them.");
    case KIO::ERR_UNSUPPORTED_ACTION:
    case KIO::ERR_UNSUPPORTED_PROTOCOL:
        return tr("This can’t be done in this place.");
    case KIO::ERR_CANNOT_LAUNCH_PROCESS:
        return tr("The app could not be started.") + QLatin1Char(' ') + tr("Open it from Apps to see whether it still works.");
    default:
        return (named ? tr("Something went wrong with “%1”.").arg(item) : tr("Something went wrong, and the operation stopped.")) + kept(f) + later(f);
    }
}

QString mountFailure(const QString &name, const QString &errorName, const QString &message)
{
    const QString volume = name.isEmpty() ? tr("This disk") : tr("“%1”").arg(shown(name));
    if (errorName.contains(QLatin1String("NotAuthorized")) || errorName.contains(QLatin1String("Dismissed")))
        return tr("%1 was not opened: an administrator’s password is needed.").arg(volume);
    if (message.contains(QLatin1String("unknown filesystem"), Qt::CaseInsensitive))
        return tr("%1 can’t be opened: its format isn’t known here. Another computer may read it.").arg(volume);
    if (message.contains(QLatin1String("wrong fs type"), Qt::CaseInsensitive) || message.contains(QLatin1String("superblock"), Qt::CaseInsensitive)
        || message.contains(QLatin1String("structure needs cleaning"), Qt::CaseInsensitive) || message.contains(QLatin1String("input/output"), Qt::CaseInsensitive))
        return tr("%1 can’t be opened: it seems damaged. Nothing on it was changed. Unplug it, plug it in again, or try it on another computer before you erase it.").arg(volume);
    return tr("%1 can’t be opened. Unplug it, plug it in again, then try once more.").arg(volume);
}

QString ejectFailure(const QString &name, bool busy)
{
    const QString volume = name.isEmpty() ? tr("This disk") : tr("“%1”").arg(shown(name));
    return busy ? tr("%1 is still in use: close the documents and the Terminal windows open on it, then eject it again.").arg(volume)
                : tr("%1 could not be ejected. Wait a moment, then try again; don’t pull it out before.").arg(volume);
}

Facts factsOf(const KJob *job, const Place &to, const Place &from, const Amounts &amounts)
{
    Facts f;
    f.to = to;
    f.from = from;
    if (!job)
        return f;
    // KIO names the item by its path or its address: its name is enough, the place is said apart.
    const QString text = job->errorText();
    f.said = job->errorString();
    if (text.startsWith(QLatin1Char('/')) || text.contains(QLatin1String("://")) || text.startsWith(QLatin1String("trash:/"))) {
        const QUrl url = text.startsWith(QLatin1Char('/')) ? QUrl::fromLocalFile(text) : QUrl(text);
        f.item = url.adjusted(QUrl::StripTrailingSlash).fileName();
    }
    Amounts a = amounts;
    if (a.files == 0 && a.bytes == 0)
        a = {qint64(job->totalAmount(KJob::Files)), qint64(job->processedAmount(KJob::Files)), qint64(job->totalAmount(KJob::Bytes)), qint64(job->processedAmount(KJob::Bytes))};
    f.files = int(a.files);
    f.done = int(std::min(a.filesDone, a.files));
    f.total = a.bytes;
    if (job->error() == KIO::ERR_DISK_FULL) {
        // KIO names one of the sources, any of them: the first one is seldom the one that does not fit.
        f.item.clear();
        if (!to.server && f.total > 0) {
            const QStorageInfo volume(to.root.isEmpty() ? QStringLiteral("/") : to.root);
            const qint64 left = f.total - a.bytesDone;
            if (volume.isValid() && !to.root.isEmpty() && left > volume.bytesAvailable())
                f.missing = left - volume.bytesAvailable();
        }
    }
    return f;
}

Recognized recognize(const QString &text)
{
    static const QList<int> known = {
        KIO::ERR_CANNOT_WRITE, KIO::ERR_CANNOT_READ, KIO::ERR_CANNOT_OPEN_FOR_READING, KIO::ERR_CANNOT_OPEN_FOR_WRITING, KIO::ERR_WRITE_ACCESS_DENIED, KIO::ERR_ACCESS_DENIED,
        KIO::ERR_DISK_FULL, KIO::ERR_DOES_NOT_EXIST, KIO::ERR_FILE_ALREADY_EXIST, KIO::ERR_DIR_ALREADY_EXIST, KIO::ERR_CANNOT_MKDIR, KIO::ERR_CANNOT_RMDIR,
        KIO::ERR_CANNOT_DELETE_ORIGINAL, KIO::ERR_CANNOT_DELETE, KIO::ERR_CANNOT_RENAME_ORIGINAL, KIO::ERR_CANNOT_RENAME, KIO::ERR_CANNOT_SYMLINK, KIO::ERR_SYMLINKS_NOT_SUPPORTED,
        KIO::ERR_CANNOT_ENTER_DIRECTORY, KIO::ERR_CANNOT_STAT, KIO::ERR_UNKNOWN_HOST, KIO::ERR_CANNOT_CONNECT, KIO::ERR_CONNECTION_BROKEN, KIO::ERR_SERVER_TIMEOUT, KIO::ERR_WORKER_DIED,
        KIO::ERR_TRASH_FILE_TOO_LARGE, KIO::ERR_TRASH_NOT_AVAILABLE, KIO::ERR_IDENTICAL_FILES, KIO::ERR_CYCLIC_COPY,
    };
    // KIO's own sentence with a mark where the item goes: what stands before and after it is the error's, in the language in use.
    const QString mark(QChar(0xE000));
    Recognized best;
    qsizetype fixed = 0;
    for (const int error : known) {
        const QString pattern = KIO::buildErrorString(error, mark);
        const qsizetype at = pattern.indexOf(mark);
        const QString before = at < 0 ? pattern : pattern.left(at);
        const QString after = at < 0 ? QString() : pattern.mid(at + 1);
        if (before.size() + after.size() <= fixed || text.size() < before.size() + after.size() || !text.startsWith(before) || !text.endsWith(after) || (at < 0 && text != pattern))
            continue;
        fixed = before.size() + after.size();
        best = {error, text.mid(before.size(), text.size() - before.size() - after.size())};
    }
    return best;
}

QString refusedCharacters(const QString &name)
{
    QString out;
    for (const QChar c : name) {
        if (QStringView(u"<>:\"/\\|?*").contains(c) && !out.contains(c))
            out += c;
    }
    return out;
}

QString acceptedName(const QString &name)
{
    QString out = name;
    for (const QChar c : refusedCharacters(name))
        out.replace(c, QLatin1Char('_'));
    return out;
}

QString refusedName(const QString &name, const Place &to)
{
    QStringList marks;
    for (const QChar c : refusedCharacters(name))
        marks << tr("“%1”").arg(c);
    const QString where = to.name.isEmpty() ? tr("This disk") : tr("“%1”").arg(shown(to.name));
    if (marks.isEmpty())
        return tr("%1 doesn’t accept a character of this name. Use “_” in its place?").arg(where);
    return tr("%1 doesn’t accept %2 in a name. Use the name “%3” there?").arg(where, marks.join(QLatin1Char(' ')), shown(acceptedName(name)));
}

QString refusedLink(const QString &name, const Place &to)
{
    const QString where = to.name.isEmpty() ? tr("This disk") : tr("“%1”").arg(shown(to.name));
    return (name.isEmpty() ? tr("%1 can’t hold links.").arg(where) : tr("“%1” is a link, and %2 can’t hold links.").arg(shown(name), where)) + QLatin1Char(' ')
        + tr("Copy the item it leads to instead.");
}

QString nameIn(const QString &text, const QString &folder)
{
    const QString start = folder.endsWith(QLatin1Char('/')) ? folder : folder + QLatin1Char('/');
    const qsizetype at = text.indexOf(start);
    if (at < 0)
        return QString();
    // Up to the quotation mark that closes it, on its line: the last one, as a name may hold some.
    const qsizetype line = text.indexOf(QLatin1Char('\n'), at);
    const QString rest = text.mid(at + start.size(), line < 0 ? -1 : line - at - start.size());
    qsizetype end = -1;
    for (qsizetype i = rest.size() - 1; i >= 0 && end < 0; --i) {
        if (QStringView(u"\"”»’'“„").contains(rest.at(i)))
            end = i;
    }
    QString name = end < 0 ? rest : rest.left(end);
    while (!name.isEmpty() && (name.back() == QChar(0x00A0) || name.back() == QChar(0x202F) || name.back() == QLatin1Char(' ')))
        name.chop(1);
    // The item may be deeper than the folder: its own name.
    return name.section(QLatin1Char('/'), -1);
}
} // namespace OperationError
