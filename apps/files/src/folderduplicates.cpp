#include "folderduplicates.h"

#include "filelogic.h"
#include "fskind.h"
#include "workers.h"

#include <QDateTime>
#include <QFile>

#include <algorithm>
#include <utility>

using DuplicateLogic::File;
using DuplicateLogic::Group;
using DuplicateLogic::Keep;

namespace
{
// How often the window is told how far it is.
constexpr int kTellMs = 150;
} // namespace

QString FolderDuplicates::refusal(const QList<QUrl> &folders)
{
    if (folders.isEmpty())
        return tr("Select a folder to look for duplicates in it.");
    for (const QUrl &folder : folders) {
        if (!folder.isLocalFile())
            return tr("Duplicates are looked for on this computer’s disks only.");
    }
    return {};
}

FolderDuplicates::FolderDuplicates(const QList<QUrl> &folders, QObject *parent)
    : QAbstractListModel(parent)
{
    for (const QUrl &folder : folders)
        m_folders << folder.adjusted(QUrl::StripTrailingSlash | QUrl::NormalizePathSegments).toLocalFile();
    if (m_folders.size() == 1)
        m_name = m_folders.constFirst() == QLatin1String("/") ? QStringLiteral("/") : m_folders.constFirst().section(QLatin1Char('/'), -1);
    m_tell.setInterval(kTellMs);
    connect(&m_tell, &QTimer::timeout, this, &FolderDuplicates::changed);
    again();
}

FolderDuplicates::~FolderDuplicates()
{
    stop();
}

void FolderDuplicates::stop()
{
    if (m_progress)
        m_progress->stop = true;
    m_tell.stop();
}

void FolderDuplicates::again()
{
    if (m_busy)
        return;
    stop();
    m_error.clear();
    m_leftOut = 0;
    m_spared = 0;
    m_progress = std::make_shared<DuplicateLogic::Progress>();
    m_progress->quitting = &Workers::stopping;
    m_phase = Phase::Looking;
    setGroups({});
    m_tell.start();
    emit changed();

    const auto found = std::make_shared<DuplicateLogic::Found>();
    const auto groups = std::make_shared<QList<Group>>();
    const auto progress = m_progress;
    const auto mine = [this, progress] { return progress == m_progress && !progress->stop; };
    const auto read = [this, found, groups, progress, mine] {
        if (!mine())
            return;
        if (found->tooMany) {
            stop();
            m_phase = Phase::Failed;
            m_error = tr("There are more than %L1 files here. Look in the folders inside.").arg(DuplicateLogic::kMostFiles);
            emit changed();
            return;
        }
        m_phase = Phase::Reading;
        emit changed();
        Workers::run(
            this, [found, groups, progress] { *groups = DuplicateLogic::same(std::move(found->files), *progress, found->leftOut); },
            [this, found, groups, mine] {
                if (!mine())
                    return;
                m_tell.stop();
                m_leftOut = found->leftOut;
                m_phase = Phase::Done;
                setGroups(std::move(*groups));
                emit changed();
            });
    };
    Workers::run(
        this,
        [found, progress, folders = m_folders] {
            *found = DuplicateLogic::walk(folders, *progress, [](const QByteArray &folder) { return FsKind::probe(QFile::decodeName(folder)).kind == FsKind::Kind::Disk; });
        },
        read);
}

QString FolderDuplicates::phase() const
{
    switch (m_phase) {
    case Phase::Looking:
        return QStringLiteral("looking");
    case Phase::Reading:
        return QStringLiteral("reading");
    case Phase::Done:
        return QStringLiteral("done");
    case Phase::Failed:
        break;
    }
    return QStringLiteral("failed");
}

int FolderDuplicates::percent() const
{
    const qint64 all = m_progress->toRead;
    return m_phase != Phase::Reading || all <= 0 ? -1 : int(qMin<qint64>(100, m_progress->read * 100 / all));
}

QString FolderDuplicates::keep() const
{
    return m_keep == Keep::Oldest ? QStringLiteral("oldest") : m_keep == Keep::Newest ? QStringLiteral("newest") : QStringLiteral("every");
}

void FolderDuplicates::setKeep(const QString &keep)
{
    if (m_busy)
        return;
    m_keep = keep == QLatin1String("oldest") ? Keep::Oldest : keep == QLatin1String("newest") ? Keep::Newest : Keep::Every;
    propose();
    if (!m_rows.isEmpty())
        emit dataChanged(index(0), index(rowCount() - 1), {MarkedRole, LastRole});
    emit changed();
}

QString FolderDuplicates::copiesSize() const
{
    return FileLogic::formatSize(m_copiesBytes);
}

QString FolderDuplicates::markedSize() const
{
    return FileLogic::formatSize(m_markedBytes);
}

void FolderDuplicates::setGroups(QList<Group> groups)
{
    beginResetModel();
    m_groups = std::move(groups);
    m_rows.clear();
    for (int g = 0; g < m_groups.size(); ++g) {
        for (int f = 0; f < m_groups.at(g).files.size(); ++f)
            m_rows << Row{g, f, false};
    }
    propose();
    endResetModel();
}

void FolderDuplicates::propose()
{
    int stays = -1;
    for (Row &row : m_rows) {
        if (row.file == 0)
            stays = DuplicateLogic::kept(m_groups.at(row.group), m_keep);
        row.marked = stays >= 0 && row.file != stays;
    }
    count();
}

void FolderDuplicates::count()
{
    m_copies = int(m_rows.size() - m_groups.size());
    m_copiesBytes = 0;
    for (const Group &group : std::as_const(m_groups))
        m_copiesBytes += group.size * (group.files.size() - 1);
    m_marked = 0;
    m_markedBytes = 0;
    for (const Row &row : std::as_const(m_rows)) {
        if (row.marked) {
            ++m_marked;
            m_markedBytes += m_groups.at(row.group).size;
        }
    }
}

int FolderDuplicates::staying(int row) const
{
    const int first = row - m_rows.at(row).file;
    int out = 0;
    for (qsizetype i = 0; i < m_groups.at(m_rows.at(row).group).files.size(); ++i)
        out += m_rows.at(first + i).marked ? 0 : 1;
    return out;
}

bool FolderDuplicates::mark(int row)
{
    if (row < 0 || row >= m_rows.size() || m_busy)
        return true;
    Row &r = m_rows[row];
    if (!r.marked && staying(row) == 1)
        return false;
    r.marked = !r.marked;
    const qint64 size = m_groups.at(r.group).size;
    m_marked += r.marked ? 1 : -1;
    m_markedBytes += r.marked ? size : -size;
    const int first = row - r.file;
    emit dataChanged(index(first), index(first + int(m_groups.at(r.group).files.size()) - 1), {MarkedRole, LastRole});
    emit changed();
    return true;
}

QString FolderDuplicates::groupText(const QString &group) const
{
    const int g = group.toInt();
    if (g < 0 || g >= m_groups.size())
        return {};
    const Group &all = m_groups.at(g);
    return tr("%Ln files of %1", "files that hold the same, and what each weighs", int(all.files.size())).arg(FileLogic::formatSize(all.size));
}

QVariantMap FolderDuplicates::glanceList(int row) const
{
    if (row < 0 || row >= m_rows.size())
        return {};
    QList<QUrl> urls;
    for (const File &file : m_groups.at(m_rows.at(row).group).files)
        urls << QUrl::fromLocalFile(file.path);
    return {{QStringLiteral("urls"), QVariant::fromValue(urls)}, {QStringLiteral("places"), QVariant::fromValue(urls)}, {QStringLiteral("current"), m_rows.at(row).file}, {QStringLiteral("several"), false}, {QStringLiteral("total"), int(urls.size())}};
}

QList<FolderDuplicates::Removal> FolderDuplicates::removals() const
{
    QList<Removal> out;
    Removal now;
    for (qsizetype i = 0; i < m_rows.size(); ++i) {
        const Row &row = m_rows.at(i);
        (row.marked ? now.go : now.stay) << fileOf(row);
        if (i + 1 == m_rows.size() || m_rows.at(i + 1).file == 0) {
            if (!now.go.isEmpty())
                out << now;
            now = {};
        }
    }
    return out;
}

QList<QUrl> FolderDuplicates::ready(const QList<Removal> &removals, int &spared)
{
    QList<QUrl> out;
    for (const Removal &removal : removals) {
        // R-6.13.7: never the last one. One that stays must still be what was read.
        const bool stays = std::any_of(removal.stay.cbegin(), removal.stay.cend(), DuplicateLogic::unchanged);
        for (const File &file : removal.go) {
            if (stays && DuplicateLogic::unchanged(file))
                out << QUrl::fromLocalFile(file.path);
            else
                ++spared;
        }
    }
    return out;
}

void FolderDuplicates::begin()
{
    m_busy = true;
    m_spared = 0;
    emit changed();
}

void FolderDuplicates::end(int spared)
{
    // Those that are gone leave the list; a group of one is no longer a group.
    const auto left = std::make_shared<QList<Group>>();
    Workers::run(
        this,
        [left, groups = m_groups] {
            for (const Group &group : groups) {
                Group now{group.size, {}};
                for (const File &file : group.files) {
                    if (DuplicateLogic::unchanged(file))
                        now.files << file;
                }
                if (now.files.size() > 1)
                    left->append(now);
            }
        },
        [this, left, spared] {
            m_busy = false;
            m_spared = spared;
            m_keep = Keep::Every;
            setGroups(std::move(*left));
            emit changed();
        });
}

int FolderDuplicates::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : int(m_rows.size());
}

QVariant FolderDuplicates::data(const QModelIndex &index, int role) const
{
    if (!checkIndex(index, CheckIndexOption::IndexIsValid | CheckIndexOption::ParentIsInvalid))
        return {};
    const Row &row = m_rows.at(index.row());
    const File &file = fileOf(row);
    switch (role) {
    case PathRole: {
        // From the folder that was looked through; whole when there are several.
        const QString top = m_folders.constFirst() == QLatin1String("/") ? QStringLiteral("/") : m_folders.constFirst() + QLatin1Char('/');
        return m_folders.size() == 1 && file.path.startsWith(top) ? file.path.mid(top.size()) : file.path;
    }
    case UrlRole:
        return QUrl::fromLocalFile(file.path);
    case GroupRole:
        return QString::number(row.group);
    case DateRole:
        return FileLogic::formatDate(QDateTime::fromMSecsSinceEpoch(file.modified / 1000000), QDateTime::currentDateTime());
    case MarkedRole:
        return row.marked;
    case LastRole:
        return !row.marked && staying(index.row()) == 1;
    }
    return {};
}

QHash<int, QByteArray> FolderDuplicates::roleNames() const
{
    return {{PathRole, "path"}, {UrlRole, "url"}, {GroupRole, "group"}, {DateRole, "date"}, {MarkedRole, "marked"}, {LastRole, "last"}};
}
