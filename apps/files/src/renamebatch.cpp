#include "renamebatch.h"

#include "filefacts.h"
#include "filelogic.h"
#include "folderstylestore.h"
#include "imagesize.h"
#include "workers.h"

#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QMimeDatabase>

#include <algorithm>

#include <sys/stat.h>
#include <unistd.h>

RenameBatch::RenameBatch(const QList<Item> &items, QObject *parent)
    : QAbstractListModel(parent)
    , m_items(items)
{
    for (const Item &item : items) {
        m_from << item.url.fileName();
        m_folders << item.url.adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash).toString();
        m_isFolder << item.folder;
    }
    compute();
}

RenameBatch::~RenameBatch()
{
    *m_stop = true;
}

RenameLogic::Options RenameBatch::optionsOf(const QVariantMap &map)
{
    const auto choice = [&map](const char *key, int last) {
        return qBound(0, map.value(QLatin1String(key)).toInt(), last);
    };
    RenameLogic::Options o;
    o.mode = RenameLogic::Mode(choice("mode", 3));
    o.find = map.value(QStringLiteral("find")).toString();
    o.replaceWith = map.value(QStringLiteral("replaceWith")).toString();
    o.expression = map.value(QStringLiteral("expression")).toBool();
    o.matchCase = map.value(QStringLiteral("matchCase"), true).toBool();
    o.part = RenameLogic::Part(choice("part", 2));
    o.addText = map.value(QStringLiteral("addText")).toString();
    o.where = RenameLogic::Where(choice("where", 1));
    o.format = RenameLogic::Format(choice("format", 3));
    o.customFormat = map.value(QStringLiteral("customFormat")).toString();
    o.startAt = qBound(0, map.value(QStringLiteral("startAt"), 1).toInt(), 1000000000);
    o.letters = RenameLogic::Case(choice("letters", 3));
    return o;
}

QString RenameBatch::textOf(RenameLogic::Problem problem, const QString &name)
{
    switch (problem) {
    case RenameLogic::Problem::None:
        break;
    case RenameLogic::Problem::InvalidName:
        return tr("The name “%1” can’t be used. Names can’t be empty, “.” or “..”, contain “/”, or be longer than 255 bytes.").arg(FileLogic::displayName(name));
    case RenameLogic::Problem::Duplicate:
        return tr("Two items would both be named “%1”.").arg(FileLogic::displayName(name));
    case RenameLogic::Problem::Taken:
        return tr("The name “%1” is already taken. Please choose a different name.").arg(FileLogic::displayName(name));
    case RenameLogic::Problem::NothingChanges:
        return tr("No name would change.");
    }
    return {};
}

QDateTime RenameBatch::takenAt(const QString &path)
{
    // As FactsReader looks at a file: a regular one on a local disk, by the descriptor of the one that was checked.
    struct stat checked{};
    QString resolved;
    if (ImageSize::check(path, FolderStyleStore::Mounts::system(), &checked, &resolved) != ImageSize::Refusal::None)
        return {};
    if (FileFacts::readerFor(QMimeDatabase().mimeTypeForFile(path, QMimeDatabase::MatchExtension).name()) != FileFacts::Reader::Picture)
        return {};
    const int fd = ImageSize::openChecked(resolved, checked);
    if (fd < 0)
        return {};
    QDateTime taken;
    QFile file;
    if (file.open(fd, QIODevice::ReadOnly))
        taken = FileFacts::ofPicture(&file).taken;
    file.close();
    ::close(fd);
    return taken;
}

void RenameBatch::lookAround()
{
    QStringList folders;
    for (int i = 0; i < m_items.size(); ++i) {
        if (m_items.at(i).url.isLocalFile() && !folders.contains(m_folders.at(i)))
            folders << m_folders.at(i);
    }
    const auto present = std::make_shared<QSet<QString>>();
    Workers::run(
        this,
        [present, folders, stop = m_stop] {
            for (const QString &folder : folders) {
                QDirIterator it(QUrl(folder).toLocalFile(), QDir::AllEntries | QDir::Hidden | QDir::System | QDir::NoDotAndDotDot);
                while (it.hasNext() && !*stop && !Workers::stopping()) {
                    it.next();
                    present->insert(folder + QLatin1Char('/') + it.fileName());
                }
            }
        },
        [this, present] {
            m_present = *present;
            compute();
        });
}

int RenameBatch::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : int(m_items.size());
}

QVariant RenameBatch::data(const QModelIndex &index, int role) const
{
    const int row = index.row();
    if (!index.isValid() || row >= m_items.size())
        return {};
    switch (role) {
    case FromRole:
        return FileLogic::displayName(m_from.at(row));
    case Qt::DisplayRole:
    case ToRole:
        return FileLogic::displayName(m_names.at(row));
    case ChangesRole:
        return m_names.at(row) != m_from.at(row);
    case ProblemRole:
        return textOf(m_problems.at(row), m_names.at(row));
    }
    return {};
}

QHash<int, QByteArray> RenameBatch::roleNames() const
{
    return {{FromRole, "from"}, {ToRole, "to"}, {ChangesRole, "changes"}, {ProblemRole, "problem"}};
}

void RenameBatch::setOptions(const QVariantMap &options)
{
    if (options == m_options)
        return;
    m_options = options;
    if (needsDates() && !m_reading)
        readDates();
    compute();
}

QList<QUrl> RenameBatch::urls() const
{
    QList<QUrl> out;
    for (const Item &item : m_items)
        out << item.url;
    return out;
}

int RenameBatch::modified() const
{
    return needsDates() ? int(std::count(m_fromPicture.cbegin(), m_fromPicture.cend(), false)) : 0;
}

bool RenameBatch::needsDates() const
{
    const RenameLogic::Options o = optionsOf(m_options);
    return o.mode == RenameLogic::Mode::Format && o.format == RenameLogic::Format::NameAndTaken;
}

void RenameBatch::readDates()
{
    m_reading = true;
    struct Read {
        QList<QDateTime> dates;
        QList<bool> fromPicture;
    };
    const auto read = std::make_shared<Read>();
    Workers::run(
        this,
        [read, items = m_items, stop = m_stop] {
            for (const Item &item : items) {
                if (*stop || Workers::stopping())
                    return;
                const QString path = item.url.isLocalFile() ? item.url.toLocalFile() : QString();
                const QDateTime taken = path.isEmpty() || item.folder ? QDateTime() : takenAt(path);
                read->fromPicture << taken.isValid();
                read->dates << (taken.isValid() ? taken : item.modified.isValid() || path.isEmpty() ? item.modified : QFileInfo(path).lastModified());
            }
        },
        [this, read] {
            if (read->dates.size() != m_items.size())
                return;
            m_dates = read->dates;
            m_fromPicture = read->fromPicture;
            m_dated = true;
            compute();
        });
}

void RenameBatch::compute()
{
    const RenameLogic::Options o = optionsOf(m_options);
    bool tooLong = false;
    m_names = RenameLogic::newNames(m_from, m_isFolder, o, QDateTime::currentDateTime(), m_dates, &tooLong);
    m_problems = RenameLogic::problems(m_names, m_folders);
    m_changes = 0;
    m_extensions = 0;
    QSet<QString> freed;
    for (int i = 0; i < m_from.size(); ++i) {
        if (m_names.at(i) != m_from.at(i))
            freed.insert(m_folders.at(i) + QLatin1Char('/') + m_from.at(i));
    }
    for (int i = 0; i < m_from.size(); ++i) {
        if (m_names.at(i) == m_from.at(i))
            continue;
        const QString target = m_folders.at(i) + QLatin1Char('/') + m_names.at(i);
        if (m_problems.at(i) == RenameLogic::Problem::None && m_present.contains(target) && !freed.contains(target))
            m_problems[i] = RenameLogic::Problem::Taken;
        ++m_changes;
        const auto extension = [folder = m_isFolder.at(i)](const QString &name) { return name.mid(FileLogic::baseNameLength(name, folder)); };
        if (extension(m_names.at(i)) != extension(m_from.at(i)))
            ++m_extensions;
    }
    m_problem.clear();
    if (const int at = RenameLogic::expressionError(o); at >= 0) {
        m_problem = tr("This expression isn’t valid, from its character %1.").arg(at + 1);
    } else if (tooLong) {
        m_problem = tr("This expression takes too long to look for.");
    } else if (m_changes > 0) {
        const auto wrong = std::find_if(m_problems.cbegin(), m_problems.cend(), [](RenameLogic::Problem p) { return p != RenameLogic::Problem::None; });
        if (wrong != m_problems.cend())
            m_problem = textOf(*wrong, m_names.at(int(wrong - m_problems.cbegin())));
    }
    if (!m_items.isEmpty())
        emit dataChanged(index(0), index(int(m_items.size()) - 1));
    emit namesChanged();
}
