#include "memotrash.h"

#include "runmode.h"

#include <QDir>
#include <QFile>
#include <QStandardPaths>
#include <QUrl>

#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

namespace memos {

namespace {

constexpr int kMaxNameBytes = 120;
constexpr int kMaxTries = 1000;

// A new file (never one that exists, never through a link) with these bytes, synced.
bool writeNew(const QString &path, const QByteArray &bytes, bool *taken)
{
    const QByteArray p = QFile::encodeName(path);
    const int fd = ::open(p.constData(), O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0600);
    if (fd < 0) {
        *taken = errno == EEXIST;
        return false;
    }
    *taken = false;
    qsizetype done = 0;
    while (done < bytes.size()) {
        const ssize_t n = ::write(fd, bytes.constData() + done, size_t(bytes.size() - done));
        if (n < 0 && errno == EINTR)
            continue;
        if (n <= 0)
            break;
        done += n;
    }
    const bool ok = done == bytes.size() && ::fsync(fd) == 0;
    if (::close(fd) != 0 || !ok) {
        ::unlink(p.constData());
        return false;
    }
    return true;
}

bool ownFolder(const QString &path)
{
    if (QDir(path).exists())
        return true;
    return QDir().mkpath(path) && ::chmod(QFile::encodeName(path).constData(), 0700) == 0;
}

} // namespace

QString trashFileName(const QString &title, const QString &fallback)
{
    QString clean;
    for (const QChar c : title)
        clean += c == QLatin1Char('/') || c.category() == QChar::Other_Control || c.category() == QChar::Other_Format || c.isSpace() ? QChar(' ') : c;
    clean = clean.simplified();
    while (clean.startsWith(QLatin1Char('.')))
        clean = clean.mid(1).trimmed();
    while (clean.toUtf8().size() > kMaxNameBytes) {
        // Never half of a surrogate pair.
        clean.chop(clean.size() > 1 && clean.back().isLowSurrogate() ? 2 : 1);
    }
    clean = clean.trimmed();
    return (clean.isEmpty() ? fallback : clean) + QStringLiteral(".txt");
}

QString trashDir()
{
    if (grassfield::apps::runmode::dev())
        return grassfield::apps::runmode::stateDir() + QStringLiteral("/Trash");
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/Trash");
}

bool putInTrash(const QString &trash, const QString &folder, const QString &name, const QByteArray &text, const QDateTime &when)
{
    const QString files = trash + QStringLiteral("/files/");
    const QString infos = trash + QStringLiteral("/info/");
    if (!ownFolder(trash) || !ownFolder(files) || !ownFolder(infos))
        return false;
    const qsizetype dot = name.lastIndexOf(QLatin1Char('.'));
    const QString stem = dot > 0 ? name.left(dot) : name, suffix = dot > 0 ? name.mid(dot) : QString();
    for (int i = 1; i <= kMaxTries; ++i) {
        const QString entry = i == 1 ? name : QStringLiteral("%1 %2%3").arg(stem).arg(i).arg(suffix);
        // The record first: it is what reserves the name (Trash specification, "Implementation notes").
        const QByteArray info = "[Trash Info]\nPath=" + QUrl::toPercentEncoding(QDir(folder).absoluteFilePath(name), "/") + "\nDeletionDate="
            + when.toString(QStringLiteral("yyyy-MM-ddThh:mm:ss")).toLatin1() + "\n";
        bool taken = false;
        if (!writeNew(infos + entry + QStringLiteral(".trashinfo"), info, &taken)) {
            if (taken)
                continue;
            return false;
        }
        if (writeNew(files + entry, text, &taken))
            return true;
        QFile::remove(infos + entry + QStringLiteral(".trashinfo"));
        if (!taken)
            return false;
    }
    return false;
}

} // namespace memos
