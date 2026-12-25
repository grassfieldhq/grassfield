#include "archivefolder.h"

#include "archivejob.h"
#include "archivelogic.h"
#include "workers.h"

#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QProcess>
#include <QStandardPaths>
#include <QStorageInfo>

#include <sys/stat.h>

namespace ArchiveFolder
{
namespace
{
QString schemeOf(const QString &name)
{
    if (!ArchiveLogic::isArchive(name))
        return {};
    return name.endsWith(QLatin1String(".zip"), Qt::CaseInsensitive) ? QStringLiteral("zip")
           : name.endsWith(QLatin1String(".7z"), Qt::CaseInsensitive) ? QStringLiteral("sevenz")
                                                                      : QStringLiteral("tar");
}
}

namespace
{
// Whether an item of a zip is under a password: the first bit of its flags, in the table at the end of the file.
bool lockedZip(const QString &path)
{
    constexpr qint64 kEnd = 22; // the record that closes a zip, a comment of 64 KiB at most after it
    constexpr qint64 kMostTable = qint64(32) * 1024 * 1024;
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly) || file.size() < kEnd || !file.seek(qMax<qint64>(0, file.size() - kEnd - 0xffff)))
        return false;
    const auto number = [](const QByteArray &from, qsizetype at, int bytes) {
        quint32 value = 0;
        for (int i = bytes - 1; i >= 0; --i)
            value = (value << 8) | uchar(from.at(at + i));
        return value;
    };
    const QByteArray last = file.readAll();
    const qsizetype end = last.lastIndexOf("PK\5\6");
    if (end < 0 || last.size() - end < kEnd)
        return false;
    const qint64 size = number(last, end + 12, 4);
    if (size > kMostTable || !file.seek(number(last, end + 16, 4)))
        return false;
    const QByteArray table = file.read(size);
    for (qsizetype at = 0; at + 46 <= table.size() && table.sliced(at, 4) == "PK\1\2"; at += 46 + number(table, at + 28, 2) + number(table, at + 30, 2) + number(table, at + 32, 2)) {
        if (number(table, at + 8, 2) & 1)
            return true;
    }
    return false;
}

// A tar's first block: the sum of its bytes, its own field counted as spaces, is in that field; one that holds nothing starts with zeros. KIO's
// worker shows anything else as an empty folder.
bool startsAsTar(const QByteArray &block)
{
    if (block.size() < 512)
        return false;
    int sum = 0;
    bool zeros = true;
    for (int i = 0; i < 512; ++i) {
        zeros = zeros && block.at(i) == 0;
        sum += i >= 148 && i < 156 ? int(' ') : int(uchar(block.at(i)));
    }
    QByteArray said = block.sliced(148, 8);
    said.replace('\0', ' ');
    bool ok = false;
    return zeros || (said.trimmed().toInt(&ok, 8) == sum && ok);
}
}

bool isInside(const QUrl &url)
{
    const QString scheme = url.scheme();
    return scheme == QLatin1String("zip") || scheme == QLatin1String("tar") || scheme == QLatin1String("sevenz");
}

QUrl urlOf(const QString &path)
{
    const QString scheme = schemeOf(path.section(QLatin1Char('/'), -1));
    if (scheme.isEmpty() || !path.startsWith(QLatin1Char('/')))
        return {};
    QUrl url;
    url.setScheme(scheme);
    url.setPath(path, QUrl::DecodedMode);
    return url;
}

QString archiveOf(const QUrl &url)
{
    if (!isInside(url))
        return {};
    QStringList found;
    QString path;
    for (const QString &name : url.path(QUrl::FullyDecoded).split(QLatin1Char('/'), Qt::SkipEmptyParts)) {
        path += QLatin1Char('/') + name;
        if (schemeOf(name) == url.scheme())
            found << path;
    }
    for (const QString &candidate : std::as_const(found)) {
        if (found.size() == 1 || QFileInfo(candidate).isFile())
            return candidate;
    }
    return {};
}

Trouble look(const QString &path, const std::function<bool()> &stopped, qint64 most, qint64 room)
{
    if (!QFileInfo(path).isFile() || !QFileInfo(path).isReadable())
        return Trouble::Gone;
    const QString scheme = schemeOf(path.section(QLatin1Char('/'), -1));
    if (scheme != QLatin1String("tar"))
        return scheme == QLatin1String("zip") && lockedZip(path) ? Trouble::Locked : Trouble::None;
    if (path.endsWith(QLatin1String(".tar"), Qt::CaseInsensitive)) {
        QFile plain(path);
        return plain.open(QIODevice::ReadOnly) && startsAsTar(plain.read(512)) ? Trouble::None : Trouble::Damaged;
    }
    if (room < 0) {
        const QStorageInfo temporary(QDir::tempPath());
        room = temporary.isValid() ? temporary.bytesAvailable() - ArchiveJob::kFreeMargin : 0;
    }
    QProcess unpack;
    unpack.setProgram(QStandardPaths::findExecutable(QStringLiteral("bsdcat")));
    unpack.setArguments({path});
    unpack.setStandardInputFile(QProcess::nullDevice());
    unpack.setStandardErrorFile(QProcess::nullDevice());
    unpack.start(QIODevice::ReadOnly);
    qint64 size = 0;
    QByteArray first;
    const auto count = [&] {
        const QByteArray chunk = unpack.readAll();
        size += chunk.size();
        if (first.size() < 512)
            first += chunk.first(qMin<qsizetype>(chunk.size(), 512 - first.size()));
    };
    Trouble trouble = Trouble::None;
    while (trouble == Trouble::None && (unpack.waitForReadyRead(200) || unpack.state() != QProcess::NotRunning)) {
        count();
        if (size > most)
            trouble = Trouble::TooLarge;
        else if (size > room)
            trouble = Trouble::NoRoom;
        else if (stopped && stopped())
            trouble = Trouble::Gone;
    }
    if (trouble != Trouble::None) {
        unpack.kill();
        unpack.waitForFinished();
        return trouble;
    }
    count();
    return unpack.exitStatus() == QProcess::NormalExit && unpack.exitCode() == 0 && startsAsTar(first) ? Trouble::None : Trouble::Damaged;
}

QString sentence(Trouble trouble)
{
    switch (trouble) {
    case Trouble::None:
        break;
    case Trouble::Gone:
        return QCoreApplication::translate("FolderModel", "This archive can’t be found, or you don’t have permission to read it.");
    case Trouble::Damaged:
        return QCoreApplication::translate("FolderModel", "This archive can’t be read to its end: it may be damaged.");
    case Trouble::Locked:
        return QCoreApplication::translate("FolderModel", "This archive is protected by a password: it can’t be opened as a folder. Expand it instead.");
    case Trouble::TooLarge:
        return QCoreApplication::translate("FolderModel", "This archive holds too much to be opened as a folder. Expand it instead.");
    case Trouble::NoRoom:
        return QCoreApplication::translate("FolderModel", "There isn’t enough room for this archive to be opened as a folder. Expand it instead.");
    }
    return {};
}
} // namespace ArchiveFolder

namespace
{
QString stampOf(const QString &path)
{
    struct stat st{};
    if (::stat(QFile::encodeName(path).constData(), &st) != 0)
        return {};
    return QStringLiteral("%1 %2 %3 %4.%5").arg(st.st_dev).arg(st.st_ino).arg(st.st_size).arg(st.st_mtim.tv_sec).arg(st.st_mtim.tv_nsec);
}
}

ArchiveGate *ArchiveGate::instance()
{
    static auto *gate = new ArchiveGate(QCoreApplication::instance());
    return gate;
}

std::shared_ptr<std::atomic_bool> ArchiveGate::ask(const QUrl &url, QObject *context, std::function<void(ArchiveFolder::Trouble)> answer)
{
    struct Look {
        QString path;
        QString stamp;
        ArchiveFolder::Trouble trouble = ArchiveFolder::Trouble::Gone;
    };
    const auto stop = std::make_shared<std::atomic_bool>(false);
    const auto look = std::make_shared<Look>();
    Workers::run(
        context,
        [look, stop, url, known = m_known] {
            look->path = ArchiveFolder::archiveOf(url);
            look->stamp = look->path.isEmpty() ? QString() : stampOf(look->path);
            if (look->stamp.isEmpty())
                return;
            look->trouble = known.value(look->path) == look->stamp ? ArchiveFolder::Trouble::None
                                                                   : ArchiveFolder::look(look->path, [stop] { return stop->load() || Workers::stopping(); });
        },
        [this, look, stop, answer = std::move(answer)] {
            if (stop->load())
                return;
            if (look->trouble == ArchiveFolder::Trouble::None)
                m_known.insert(look->path, look->stamp);
            answer(look->trouble);
        });
    return stop;
}
