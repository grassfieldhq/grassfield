#include "libadwaitasheet.h"

#include <QFile>

#include <cerrno>

#include <sys/stat.h>
#include <unistd.h>

namespace grassfield::portal {

bool placeLibadwaitaSheet(const QString &dir, const QString &accentName)
{
    if (!dir.startsWith(QLatin1Char('/')) || accentName.isEmpty() || accentName.contains(QLatin1Char('/')))
        return false;
    struct stat st {};
    if (::stat(QFile::encodeName(dir).constData(), &st) != 0 || !S_ISDIR(st.st_mode))
        return false;
    const QByteArray target = QFile::encodeName(libadwaitaSheet(accentName));
    const QByteArray link = QFile::encodeName(dir + QStringLiteral("/gtk.css"));
    // Already there: nothing to write.
    if (::lstat(link.constData(), &st) == 0) {
        if (!S_ISLNK(st.st_mode))
            return false;
        char current[4096];
        const ssize_t n = ::readlink(link.constData(), current, sizeof current);
        if (n == target.size() && QByteArray(current, int(n)) == target)
            return true;
    } else if (errno != ENOENT) {
        return false;
    }
    const QByteArray fresh = QFile::encodeName(dir + QStringLiteral("/.gtk.css.new"));
    ::unlink(fresh.constData());
    if (::symlink(target.constData(), fresh.constData()) != 0)
        return false;
    if (::rename(fresh.constData(), link.constData()) != 0) {
        ::unlink(fresh.constData());
        return false;
    }
    return true;
}

} // namespace grassfield::portal
