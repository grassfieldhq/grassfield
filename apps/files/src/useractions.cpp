#include "useractions.h"

#include "filelogic.h"
#include "imagesize.h"
#include "workers.h"

#include <QCollator>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QLocale>
#include <QMimeDatabase>
#include <QRegularExpression>
#include <QStandardPaths>

#include <algorithm>
#include <memory>

#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

namespace
{
// The user's own or the system's, and written by nobody else (their own group is theirs alone).
bool theirs(const struct stat &st)
{
    return (st.st_uid == ::getuid() || st.st_uid == 0) && !(st.st_mode & S_IWOTH) && (!(st.st_mode & S_IWGRP) || (st.st_uid == ::getuid() && st.st_gid == ::getgid()));
}
} // namespace

UserActions::UserActions(const QString &folder, QObject *parent)
    : QObject(parent)
    , m_folder(folder)
{
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, &UserActions::refresh);
}

QString UserActions::userFolder()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/grassfield/actions");
}

UserActions::Action UserActions::declared(const QString &file, const QByteArray &head, const QString &language)
{
    Action action;
    action.file = file;
    static const QRegularExpression line(QStringLiteral("^\\s*(?:#|//)\\s*grassfield-(name|types|items)(?:\\[([A-Za-z_]{2,10})\\])?\\s*:\\s*(.*?)\\s*$"), QRegularExpression::MultilineOption);
    static const QRegularExpression items(QStringLiteral("^(\\d{1,4})(?:(\\+)|-(\\d{1,4}))?$"));
    static const QRegularExpression type(QStringLiteral("^[a-z0-9][a-z0-9!#$&^_.+-]*/(?:\\*|[a-z0-9][a-z0-9!#$&^_.+-]*)$"));
    int best = -1; // how well the name's language fits
    if (head.startsWith("#!")) {
        auto it = line.globalMatch(QString::fromUtf8(head.left(kHeadBytes)));
        while (it.hasNext()) {
            const QRegularExpressionMatch m = it.next();
            const QString value = m.captured(3);
            if (m.captured(1) == QLatin1String("name")) {
                const QString of = m.captured(2);
                const int fits = of.isEmpty() ? 0 : of == language ? 2 : of == language.section(QLatin1Char('_'), 0, 0) ? 1 : -1;
                // One line of a person's words: a name that could be drawn as another one is not taken.
                QString name = value.simplified();
                name.removeIf([](QChar c) { return c.category() == QChar::Other_Control; });
                if (fits > best && !name.isEmpty() && name.size() <= kMaxName && !LaunchGuard::bidiName(name)) {
                    best = fits;
                    action.name = name;
                }
            } else if (m.captured(1) == QLatin1String("types")) {
                for (const QString &one : value.toLower().split(QLatin1Char(','), Qt::SkipEmptyParts)) {
                    if (type.match(one.trimmed()).hasMatch())
                        action.types << one.trimmed();
                }
                // What it says can't be read: it takes nothing, rather than everything.
                if (action.types.isEmpty())
                    action.types << QStringLiteral("none/none");
            } else if (const QRegularExpressionMatch n = items.match(value); n.hasMatch()) {
                action.least = qMax(1, n.captured(1).toInt());
                action.most = !n.captured(2).isEmpty() ? 0 : n.captured(3).isEmpty() ? action.least : qMax(action.least, n.captured(3).toInt());
            }
        }
    }
    if (action.name.isEmpty())
        action.name = file.left(FileLogic::baseNameLength(file, false));
    return action;
}

QList<UserActions::Action> UserActions::read(const QString &folder, const FolderStyleStore::Mounts &mounts, const QString &language)
{
    QString resolved;
    if (folder.isEmpty() || ImageSize::check(folder, mounts, nullptr, &resolved, S_IFDIR) != ImageSize::Refusal::None)
        return {};
    QList<Action> found;
    QDirIterator it(resolved, QDir::Files | QDir::System | QDir::NoDotAndDotDot);
    while (it.hasNext() && found.size() < kMax && !Workers::stopping()) {
        it.next();
        const QString file = it.fileName();
        if (file.endsWith(QLatin1Char('~')))
            continue;
        QString path;
        struct stat checked{};
        if (ImageSize::check(it.filePath(), mounts, &checked, &path) != ImageSize::Refusal::None)
            continue;
        QFile program;
        const int fd = ImageSize::openChecked(path, checked);
        if (fd < 0 || !program.open(fd, QIODevice::ReadOnly, QFileDevice::AutoCloseHandle))
            continue;
        const QByteArray head = program.read(kHeadBytes);
        if (!head.startsWith("#!") && !head.startsWith("\x7F" "ELF"))
            continue;
        Action action = declared(file, head, language);
        action.path = path;
        found.append(action);
    }
    QCollator collator;
    collator.setNumericMode(true);
    collator.setCaseSensitivity(Qt::CaseInsensitive);
    std::sort(found.begin(), found.end(), [&collator](const Action &a, const Action &b) {
        const int names = collator.compare(a.name, b.name);
        return names != 0 ? names < 0 : a.file < b.file;
    });
    return found;
}

bool UserActions::takes(const Action &action, const QSet<QString> &types, int count)
{
    if (count < action.least || (action.most > 0 && count > action.most))
        return false;
    if (action.types.isEmpty())
        return true;
    static const QMimeDatabase database;
    return std::all_of(types.cbegin(), types.cend(), [&action](const QString &name) {
        return std::any_of(action.types.cbegin(), action.types.cend(), [&name](const QString &wanted) {
            return wanted.endsWith(QLatin1String("/*")) ? name.startsWith(wanted.chopped(1)) : name == wanted || database.mimeTypeForName(name).inherits(wanted);
        });
    });
}

UserActions::Trouble UserActions::look(const Action &action, const QString &folder, LaunchGuard::Facts *facts)
{
    struct stat place{}, program{};
    const QByteArray path = QFile::encodeName(action.path);
    if (::stat(QFile::encodeName(folder).constData(), &place) != 0 || ::stat(path.constData(), &program) != 0 || !S_ISREG(program.st_mode))
        return Trouble::Gone;
    if (!theirs(place) || !theirs(program))
        return Trouble::Unsafe;
    // By the file's own path: a link of the folder is followed once, here as in the question.
    *facts = LaunchGuard::inspect(QUrl::fromLocalFile(action.path));
    // A script or a program without its bit is one all the same: Run sets it, and the question says so.
    LaunchGuard::Facts allowed = *facts;
    allowed.executable = true;
    const LaunchGuard::Verdict verdict = LaunchGuard::verdict(allowed);
    const bool runs = verdict == LaunchGuard::Verdict::RunProgram || (verdict == LaunchGuard::Verdict::OpenScript && facts->shebang);
    if (!runs || facts->elevated || facts->noexecMount || LaunchGuard::uwsmReadsAsEntry(action.path))
        return Trouble::Refused;
    return Trouble::None;
}

void UserActions::refresh()
{
    if (m_folder.isEmpty())
        return;
    m_again = m_reading;
    if (m_reading)
        return;
    m_reading = true;
    auto found = std::make_shared<QList<Action>>();
    auto local = std::make_shared<bool>(false);
    Workers::run(
        this,
        [found, local, folder = m_folder, mounts = m_mounts, language = QLocale().name()] {
            const FolderStyleStore::Mounts table = mounts ? *mounts : FolderStyleStore::Mounts::system();
            *local = ImageSize::check(folder, table, nullptr, nullptr, S_IFDIR) == ImageSize::Refusal::None;
            *found = read(folder, table, language);
        },
        [this, found, local] {
            m_reading = false;
            // Watched once it is known to be there, on a disk that answers.
            if (*local && m_watcher.directories().isEmpty())
                m_watcher.addPath(m_folder);
            if (*found != m_list) {
                m_list = *found;
                emit changed();
            }
            if (m_again)
                refresh();
        });
}
