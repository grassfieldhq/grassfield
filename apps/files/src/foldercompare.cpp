#include "foldercompare.h"

#include "filelogic.h"
#include "workers.h"

#include <KIO/ListJob>

#include <QDateTime>
#include <QDir>
#include <QRegularExpression>

#include <utility>

using CompareLogic::Aim;
using CompareLogic::Row;
using CompareLogic::State;
using CompareLogic::Take;

namespace
{
// How often the window is told how far it is.
constexpr int kTellMs = 150;

QUrl clean(const QUrl &url)
{
    return url.adjusted(QUrl::StripTrailingSlash | QUrl::NormalizePathSegments);
}

QUrl within(const QUrl &folder, const QString &path)
{
    QUrl url = folder;
    url.setPath((folder.path() == QLatin1String("/") ? QString() : folder.path()) + QLatin1Char('/') + path);
    return url;
}

// The trash of a disk is at its top: it is not a part of what the disk holds.
bool isTrash(const QString &path)
{
    static const QRegularExpression trash(QStringLiteral("^\\.Trash(-[0-9]+)?(/|$)"));
    return path.startsWith(QLatin1String(".Trash")) && trash.match(path).hasMatch();
}
} // namespace

QString FolderCompare::refusal(const QUrl &left, const QUrl &right)
{
    const QUrl a = clean(left);
    const QUrl b = clean(right);
    if (a == b)
        return tr("These are the same folder.");
    if (a.isParentOf(b) || b.isParentOf(a))
        return tr("One of these folders is inside the other.");
    return {};
}

FolderCompare::FolderCompare(const QUrl &left, const QUrl &right, QObject *parent)
    : QAbstractListModel(parent)
    , m_left(clean(left))
    , m_right(clean(right))
{
    const auto [a, b] = CompareLogic::names(m_left.path(), m_right.path());
    const bool same = a == b; // the same place on two computers
    m_leftName = same ? m_left.toDisplayString(QUrl::PreferLocalFile) : a;
    m_rightName = same ? m_right.toDisplayString(QUrl::PreferLocalFile) : b;
    m_sides[0].url = m_left;
    m_sides[1].url = m_right;
    m_tell.setInterval(kTellMs);
    connect(&m_tell, &QTimer::timeout, this, &FolderCompare::changed);
    again();
}

FolderCompare::~FolderCompare()
{
    stop();
}

void FolderCompare::stop()
{
    if (m_progress)
        m_progress->stop = true;
    for (Side &side : m_sides) {
        if (side.job) {
            side.job->disconnect(this);
            side.job->kill(KJob::Quietly);
            side.job = nullptr;
        }
    }
    m_tell.stop();
}

void FolderCompare::again()
{
    if (m_busy)
        return;
    stop();
    m_error.clear();
    m_progress = std::make_shared<Progress>();
    m_phase = Phase::Listing;
    setRows({});
    for (Side &side : m_sides)
        list(side);
    m_tell.start();
    emit changed();
}

void FolderCompare::list(Side &side)
{
    side.tree = std::make_shared<CompareLogic::Tree>();
    side.unread = std::make_shared<QSet<QString>>();
    side.done = false;
    KIO::ListJob *job = KIO::listRecursive(side.url, KIO::HideProgressInfo, KIO::ListJob::ListFlag::IncludeHidden);
    side.job = job;
    job->setDetails(KIO::StatBasic | KIO::StatTime | KIO::StatResolveSymlink);
    connect(job, &KIO::ListJob::entries, this, [this, &side](KIO::Job *, const KIO::UDSEntryList &entries) {
        for (const KIO::UDSEntry &entry : entries) {
            const QString path = entry.stringValue(KIO::UDSEntry::UDS_NAME);
            if (path.isEmpty() || path == QLatin1String(".") || path == QLatin1String("..") || isTrash(path))
                continue;
            CompareLogic::Item item;
            item.link = entry.stringValue(KIO::UDSEntry::UDS_LINK_DEST);
            item.folder = item.link.isEmpty() && entry.isDir();
            if (!item.folder)
                item.size = entry.numberValue(KIO::UDSEntry::UDS_SIZE, -1);
            item.modified = entry.numberValue(KIO::UDSEntry::UDS_MODIFICATION_TIME, -1);
            side.tree->insert(path, item);
        }
        if (side.tree->size() > kMostItems)
            fail(tr("“%1” holds more than %L2 items. Compare folders inside it.").arg(FileLogic::displayName(&side == &m_sides[0] ? m_leftName : m_rightName)).arg(kMostItems));
    });
    connect(job, &KIO::ListJob::subError, this, [this, &side](KIO::ListJob *, KIO::ListJob *failed) {
        const QString path = clean(failed->url()).path();
        const QString top = side.url.path() == QLatin1String("/") ? QStringLiteral("/") : side.url.path() + QLatin1Char('/');
        if (path.startsWith(top))
            side.unread->insert(path.mid(top.size()));
        else // elsewhere than it was asked for: what is missing isn't known
            fail(failed->errorString());
    });
    connect(job, &KJob::result, this, [this, &side](KJob *job) {
        side.job = nullptr;
        side.done = true;
        if (job->error())
            fail(job->errorString());
        else if (m_sides[0].done && m_sides[1].done)
            compare();
    });
}

void FolderCompare::fail(const QString &error)
{
    if (m_phase == Phase::Failed)
        return;
    stop();
    m_phase = Phase::Failed;
    m_error = error;
    emit changed();
}

void FolderCompare::compare()
{
    m_phase = Phase::Comparing;
    emit changed();
    struct Answer {
        QList<Row> rows;
        bool same = false;
    };
    const auto answer = std::make_shared<Answer>();
    const auto progress = m_progress;
    Workers::run(
        this,
        [answer, progress, a = m_sides[0].tree, b = m_sides[1].tree, noA = m_sides[0].unread, noB = m_sides[1].unread, left = m_left, right = m_right, read = m_contents && canReadContents()] {
            // By another way than its address: a link to it, a second mount.
            if (left.isLocalFile() && right.isLocalFile()) {
                const QString x = QDir(left.toLocalFile()).canonicalPath();
                const QString y = QDir(right.toLocalFile()).canonicalPath();
                answer->same = !x.isEmpty() && (x == y || x.startsWith(y + QLatin1Char('/')) || y.startsWith(x + QLatin1Char('/')));
                if (answer->same)
                    return;
            }
            answer->rows = CompareLogic::compare(*a, *b, *noA, *noB);
            if (!read)
                return;
            const QList<int> wanted = CompareLogic::toRead(answer->rows);
            qint64 bytes = 0;
            for (int i : wanted)
                bytes += 2 * answer->rows.at(i).left.size;
            progress->toRead = bytes;
            for (int i : wanted) {
                if (progress->stop || Workers::stopping())
                    return;
                Row &row = answer->rows[i];
                CompareLogic::settle(row, CompareLogic::sameContents(within(left, row.path).toLocalFile(), within(right, row.otherPath.isEmpty() ? row.path : row.otherPath).toLocalFile(), progress->stop, [&progress](qint64 n) { progress->read += 2 * n; }));
            }
        },
        [this, answer, progress] {
            if (progress != m_progress || progress->stop)
                return;
            if (answer->same) {
                fail(tr("These two addresses lead to the same folder, or one is inside the other."));
                return;
            }
            m_tell.stop();
            m_phase = Phase::Done;
            setRows(std::move(answer->rows));
            emit changed();
        });
}

QString FolderCompare::phase() const
{
    switch (m_phase) {
    case Phase::Listing:
        return QStringLiteral("listing");
    case Phase::Comparing:
        return QStringLiteral("comparing");
    case Phase::Done:
        return QStringLiteral("done");
    case Phase::Failed:
        break;
    }
    return QStringLiteral("failed");
}

int FolderCompare::found() const
{
    return int(m_sides[0].tree->size() + m_sides[1].tree->size());
}

int FolderCompare::percent() const
{
    const qint64 all = m_progress->toRead;
    return all <= 0 ? -1 : int(qMin<qint64>(100, m_progress->read * 100 / all));
}

void FolderCompare::setContents(bool on)
{
    if (on == m_contents || !canReadContents())
        return;
    m_contents = on;
    again();
}

void FolderCompare::setShown(const QString &shown)
{
    if (shown == m_shown)
        return;
    m_shown = shown;
    beginResetModel();
    filter();
    endResetModel();
    emit changed();
}

QString FolderCompare::kindOf(State state)
{
    switch (state) {
    case State::Same:
        break;
    case State::OnlyLeft:
        return QStringLiteral("onlyLeft");
    case State::OnlyRight:
        return QStringLiteral("onlyRight");
    case State::NewerLeft:
        return QStringLiteral("newerLeft");
    case State::NewerRight:
        return QStringLiteral("newerRight");
    case State::Other:
    case State::Kinds:
    case State::Unread:
        return QStringLiteral("other");
    }
    return QStringLiteral("same");
}

void FolderCompare::setRows(QList<Row> rows)
{
    beginResetModel();
    m_rows = std::move(rows);
    QHash<QString, int> counts;
    for (const Row &row : std::as_const(m_rows))
        ++counts[kindOf(row.state)];
    m_counts.clear();
    for (const char *kind : {"onlyLeft", "onlyRight", "newerLeft", "newerRight", "other", "same"})
        m_counts.insert(QLatin1String(kind), counts.value(QLatin1String(kind)));
    m_counts.insert(QStringLiteral("all"), int(m_rows.size()));
    m_counts.insert(QStringLiteral("differences"), int(m_rows.size()) - counts.value(QStringLiteral("same")));
    propose();
    filter();
    endResetModel();
}

QString FolderCompare::aim() const
{
    switch (m_aim) {
    case Aim::Compare:
        break;
    case Aim::Both:
        return QStringLiteral("both");
    case Aim::LikeLeft:
        return QStringLiteral("likeLeft");
    case Aim::LikeRight:
        return QStringLiteral("likeRight");
    }
    return QStringLiteral("compare");
}

void FolderCompare::setAim(const QString &aim)
{
    const Aim next = aim == QLatin1String("both") ? Aim::Both : aim == QLatin1String("likeLeft") ? Aim::LikeLeft : aim == QLatin1String("likeRight") ? Aim::LikeRight : Aim::Compare;
    if (next == m_aim || m_busy)
        return;
    m_aim = next;
    decide();
}

void FolderCompare::setRemoves(bool on)
{
    if (on == m_removes || m_busy)
        return;
    m_removes = on;
    decide();
}

void FolderCompare::decide()
{
    propose();
    if (rowCount() > 0)
        emit dataChanged(index(0, 0), index(rowCount() - 1, 0), {TakeRole, TakeTextRole});
    emit changed();
}

void FolderCompare::propose()
{
    m_takes.clear();
    m_takes.reserve(m_rows.size());
    for (const Row &row : std::as_const(m_rows))
        m_takes << CompareLogic::proposed(row.state, m_aim, m_removes);
    tellPlan();
}

void FolderCompare::tellPlan()
{
    m_plan = CompareLogic::plan(m_rows, m_takes);
    const auto side = [](const CompareLogic::Change &change, const QUrl &folder) {
        return QVariantMap{{QStringLiteral("added"), change.added},
                           {QStringLiteral("replaced"), change.replaced},
                           {QStringLiteral("removed"), int(change.removed.size())},
                           {QStringLiteral("newer"), change.newer},
                           {QStringLiteral("server"), !folder.isLocalFile()}};
    };
    const int items = m_plan.left.added + m_plan.left.replaced + int(m_plan.left.removed.size()) + m_plan.right.added + m_plan.right.replaced + int(m_plan.right.removed.size());
    m_planSaid = {{QStringLiteral("left"), side(m_plan.left, m_left)}, {QStringLiteral("right"), side(m_plan.right, m_right)}, {QStringLiteral("bytes"), m_plan.left.bytes + m_plan.right.bytes}, {QStringLiteral("size"), FileLogic::formatSize(m_plan.left.bytes + m_plan.right.bytes)}, {QStringLiteral("items"), items}};
    emit planChanged();
}

void FolderCompare::turn(int row, int step)
{
    if (row < 0 || row >= m_visible.size() || m_busy || m_aim == Aim::Compare)
        return;
    const int at = m_visible.at(row);
    if (!CompareLogic::open(m_rows.at(at).state))
        return;
    // From the left folder's side to the right one's: gets the right one's, nothing, gives its own.
    static const QList<Take> places{Take::Right, Take::Nothing, Take::Left};
    const int now = int(places.indexOf(m_takes.at(at)));
    const int next = step == 0 ? (now + 1) % 3 : qBound(0, now + step, 2);
    if (next == now)
        return;
    m_takes[at] = places.at(next);
    tellPlan();
    emit dataChanged(index(row, 0), index(row, 0), {TakeRole, TakeTextRole});
}

QString FolderCompare::takeText(int row) const
{
    const Row &r = m_rows.at(row);
    const Take take = m_takes.at(row);
    if (m_aim == Aim::Compare || !CompareLogic::open(r.state))
        return {};
    if (take == Take::Nothing)
        return tr("Left as it is");
    const QString folder = FileLogic::displayName(take == Take::Left ? m_rightName : m_leftName);
    if (r.state == (take == Take::Left ? State::OnlyRight : State::OnlyLeft))
        return tr("Removed from “%1”").arg(folder);
    return r.state == State::OnlyLeft || r.state == State::OnlyRight ? tr("Copied to “%1”").arg(folder) : tr("Replaced in “%1”").arg(folder);
}

QList<FolderSync::Step> FolderCompare::steps() const
{
    using Step = FolderSync::Step;
    QList<Step> steps;
    QList<Step> last;
    for (const bool toRight : {true, false}) {
        const CompareLogic::Change &change = toRight ? m_plan.right : m_plan.left;
        const QUrl &from = toRight ? m_left : m_right;
        const QUrl &to = toRight ? m_right : m_left;
        const auto urls = [](const QUrl &folder, const QStringList &paths) {
            QList<QUrl> out;
            for (const QString &path : paths)
                out << within(folder, path);
            return out;
        };
        const bool trash = to.isLocalFile();
        for (const CompareLogic::Change::Copies &copies : change.copies) {
            const QUrl into = copies.into.isEmpty() ? to : within(to, copies.into);
            QStringList added = copies.added;
            QStringList over;
            QStringList away;
            for (qsizetype i = 0; i < copies.replacing.size(); ++i) {
                // Where there is no Trash, a file is written over in one go rather than removed first: it is never missing.
                const bool writeOver = !trash && copies.over.at(i);
                (writeOver ? over : added) << copies.replacing.at(i);
                if (!writeOver)
                    away << copies.replaced.at(i);
            }
            if (!away.isEmpty())
                steps << Step{trash ? Step::Kind::Trash : Step::Kind::Delete, urls(to, away)};
            if (!added.isEmpty())
                steps << Step{Step::Kind::Copy, urls(from, added), into};
            if (!over.isEmpty())
                steps << Step{Step::Kind::Replace, urls(from, over), into};
        }
        if (!change.removed.isEmpty())
            last << Step{trash ? Step::Kind::Trash : Step::Kind::Delete, urls(to, change.removed)};
    }
    // What only goes, goes when the copies are there.
    return steps + last;
}

void FolderCompare::begin()
{
    m_busy = true;
    emit changed();
}

void FolderCompare::end()
{
    m_busy = false;
    again();
}

void FolderCompare::filter()
{
    m_visible.clear();
    for (int i = 0; i < m_rows.size(); ++i) {
        const QString kind = kindOf(m_rows.at(i).state);
        if (m_shown == QLatin1String("all") || m_shown == kind || (m_shown == QLatin1String("differences") && kind != QLatin1String("same")))
            m_visible << i;
    }
}

int FolderCompare::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : int(m_visible.size());
}

QUrl FolderCompare::placeOf(const Row &row, bool left) const
{
    return within(left ? m_left : m_right, left || row.otherPath.isEmpty() ? row.path : row.otherPath);
}

QString FolderCompare::cell(const Row &row, bool left) const
{
    if (row.state == State::Unread)
        return {};
    if (row.state == (left ? State::OnlyRight : State::OnlyLeft))
        return tr("Not there");
    const CompareLogic::Item &item = left ? row.left : row.right;
    if (item.folder && row.state == State::Kinds)
        return tr("Folder");
    if (item.folder) {
        const QString items = row.holds == 0 ? tr("Empty folder") : row.holds == 1 ? tr("1 item") : tr("%Ln items", "", row.holds);
        return row.weight > 0 ? tr("%1, %2", "how many items a folder holds, their size").arg(items, FileLogic::formatSize(row.weight)) : items;
    }
    if (!item.link.isEmpty())
        return tr("Link to “%1”").arg(FileLogic::displayName(item.link));
    const QString size = item.size < 0 ? QString() : FileLogic::formatSize(item.size);
    const QString date = item.modified < 0 ? QString() : FileLogic::formatDate(QDateTime::fromSecsSinceEpoch(item.modified), QDateTime::currentDateTime());
    const QString both = size.isEmpty() ? date : date.isEmpty() ? size : tr("%1, %2", "a file's date, its size").arg(date, size);
    return row.state == (left ? State::NewerLeft : State::NewerRight) ? tr("Newer: %1", "a file's date and size").arg(both) : both;
}

QString FolderCompare::says(const Row &row) const
{
    const QString left = FileLogic::displayName(m_leftName);
    const QString right = FileLogic::displayName(m_rightName);
    switch (row.state) {
    case State::Same:
        return tr("the same");
    case State::OnlyLeft:
        return tr("only in “%1”").arg(left);
    case State::OnlyRight:
        return tr("only in “%1”").arg(right);
    case State::NewerLeft:
        return tr("newer in “%1”").arg(left);
    case State::NewerRight:
        return tr("newer in “%1”").arg(right);
    case State::Other:
        return tr("different");
    case State::Kinds:
        return tr("a folder and a file");
    case State::Unread:
        break;
    }
    return tr("can’t be read");
}

QVariant FolderCompare::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() >= m_visible.size())
        return {};
    const Row &row = m_rows.at(m_visible.at(index.row()));
    const bool onLeft = row.state != State::OnlyRight;
    const bool onRight = row.state != State::OnlyLeft;
    switch (role) {
    case PathRole:
        return row.path;
    case FolderRole:
        return row.left.folder || row.right.folder || row.state == State::Unread;
    case StateRole:
        return row.state == State::Unread ? QStringLiteral("unread") : kindOf(row.state);
    case SaysRole:
        return says(row);
    case LeftTextRole:
        return cell(row, true);
    case RightTextRole:
        return cell(row, false);
    case LeftUrlRole:
        return onLeft ? placeOf(row, true) : QUrl();
    case TakeRole:
        return m_aim == Aim::Compare || !CompareLogic::open(row.state) ? QString()
            : m_takes.at(m_visible.at(index.row())) == Take::Nothing  ? QStringLiteral("nothing")
            : m_takes.at(m_visible.at(index.row())) == Take::Left     ? (row.state == State::OnlyRight ? QStringLiteral("remove") : QStringLiteral("right"))
                                                                      : (row.state == State::OnlyLeft ? QStringLiteral("remove") : QStringLiteral("left"));
    case TakeTextRole:
        return takeText(m_visible.at(index.row()));
    case RightUrlRole:
        return onRight ? placeOf(row, false) : QUrl();
    }
    return {};
}

QVariantMap FolderCompare::glanceList(int row) const
{
    QList<QUrl> urls;
    for (int role : {LeftUrlRole, RightUrlRole}) {
        const QUrl url = data(index(row, 0), role).toUrl();
        if (url.isValid())
            urls << url;
    }
    if (urls.isEmpty())
        return {};
    return {{QStringLiteral("urls"), QVariant::fromValue(urls)}, {QStringLiteral("places"), QVariant::fromValue(urls)}, {QStringLiteral("current"), 0}, {QStringLiteral("several"), urls.size() > 1}, {QStringLiteral("total"), int(urls.size())}};
}

QHash<int, QByteArray> FolderCompare::roleNames() const
{
    return {{PathRole, "path"}, {FolderRole, "folder"}, {StateRole, "state"}, {SaysRole, "says"}, {LeftTextRole, "leftText"}, {RightTextRole, "rightText"}, {LeftUrlRole, "leftUrl"}, {RightUrlRole, "rightUrl"}, {TakeRole, "take"}, {TakeTextRole, "takeText"}};
}
