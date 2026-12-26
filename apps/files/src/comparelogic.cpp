#include "comparelogic.h"

#include <QCollator>
#include <QFile>
#include <QStringList>

#include <algorithm>
#include <cerrno>

#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

namespace CompareLogic
{
namespace
{
constexpr int kBlock = 256 * 1024;

// By its parts, so that what a folder holds follows it at once.
bool before(const QCollator &order, QStringView a, QStringView b)
{
    while (true) {
        const qsizetype i = a.indexOf(QLatin1Char('/'));
        const qsizetype j = b.indexOf(QLatin1Char('/'));
        const QStringView x = i < 0 ? a : a.left(i);
        const QStringView y = j < 0 ? b : b.left(j);
        if (x != y) {
            const int c = order.compare(x, y);
            return c != 0 ? c < 0 : x < y;
        }
        if (i < 0 || j < 0)
            return i < 0 && j >= 0;
        a = a.mid(i + 1);
        b = b.mid(j + 1);
    }
}

// The items spelt in another Unicode form in the right folder: the left one's path, the right one's. Two that are the same but for this in one
// folder are left alone: which one is meant is not known.
QHash<QString, QString> otherSpellings(const Tree &left, const Tree &right)
{
    const auto alone = [](const Tree &of, const Tree &other) {
        QHash<QString, QString> out;
        for (auto it = of.cbegin(); it != of.cend(); ++it) {
            if (other.contains(it.key()))
                continue;
            QString &path = out[it.key().normalized(QString::NormalizationForm_C)];
            path = path.isNull() ? it.key() : QStringLiteral("");
        }
        return out;
    };
    const QHash<QString, QString> a = alone(left, right);
    if (a.isEmpty())
        return {};
    const QHash<QString, QString> b = alone(right, left);
    QHash<QString, QString> out;
    for (auto it = a.cbegin(); it != a.cend(); ++it) {
        const QString path = b.value(it.key());
        if (!it.value().isEmpty() && !path.isEmpty())
            out.insert(it.value(), path);
    }
    return out;
}

QHash<QString, QString> inverse(const QHash<QString, QString> &map)
{
    QHash<QString, QString> out;
    for (auto it = map.cbegin(); it != map.cend(); ++it)
        out.insert(it.value(), it.key());
    return out;
}

// `path` with the nearest of the folders above it (or itself) that `spelling` has, spelt that way.
QString respelt(const QString &path, const QHash<QString, QString> &spelling)
{
    for (qsizetype end = path.size(); end > 0; end = path.lastIndexOf(QLatin1Char('/'), end - 1)) {
        if (const auto it = spelling.constFind(path.left(end)); it != spelling.cend())
            return *it + path.mid(end);
    }
    return path;
}

State stateOf(const Item &left, const Item &right)
{
    if (left.folder != right.folder || left.link.isEmpty() != right.link.isEmpty())
        return State::Kinds;
    if (!left.link.isEmpty())
        return left.link == right.link ? State::Same : State::Other;
    const bool dated = left.modified >= 0 && right.modified >= 0;
    const qint64 later = dated ? left.modified - right.modified : 0;
    if (later > kSameDate)
        return State::NewerLeft;
    if (later < -kSameDate)
        return State::NewerRight;
    return left.size == right.size ? State::Same : State::Other;
}

// The file to compare, opened only if it is a regular one.
int openFile(const QString &path)
{
    const int fd = ::open(QFile::encodeName(path).constData(), O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_NOCTTY | O_CLOEXEC);
    struct stat st;
    if (fd >= 0 && (::fstat(fd, &st) != 0 || !S_ISREG(st.st_mode))) {
        ::close(fd);
        return -1;
    }
    return fd;
}

// As many bytes as there are, up to `size`; -1 when it can't be read.
qsizetype fill(int fd, char *to, qsizetype size)
{
    qsizetype done = 0;
    while (done < size) {
        const ssize_t n = ::read(fd, to + done, size_t(size - done));
        if (n < 0 && errno == EINTR)
            continue;
        if (n < 0)
            return -1;
        if (n == 0)
            break;
        done += n;
    }
    return done;
}
} // namespace

QList<Row> compare(const Tree &left, const Tree &given, const QSet<QString> &unreadLeft, const QSet<QString> &unreadRight)
{
    // From here on, everything is by the left folder's spelling.
    const QHash<QString, QString> spelt = otherSpellings(left, given);
    const QHash<QString, QString> speltBack = inverse(spelt);
    Tree right;
    QSet<QString> unread;
    // The items only the right folder has, by the left one's spelling of the folders above them: the right one's own path.
    QHash<QString, QString> own;
    if (spelt.isEmpty()) {
        right = given;
        unread = unreadRight;
    } else {
        for (auto it = given.cbegin(); it != given.cend(); ++it) {
            const QString path = respelt(it.key(), speltBack);
            right.insert(path, *it);
            if (path != it.key())
                own.insert(path, it.key());
        }
        for (const QString &path : unreadRight)
            unread.insert(respelt(path, speltBack));
    }
    unread += unreadLeft;
    QStringList paths = left.keys();
    for (auto it = right.cbegin(); it != right.cend(); ++it) {
        if (!left.contains(it.key()))
            paths << it.key();
    }
    // One that could not be listed may be in neither: its own folder could not say it.
    for (const QString &path : unread) {
        if (!left.contains(path) && !right.contains(path))
            paths << path;
    }
    QCollator order;
    order.setNumericMode(true);
    order.setCaseSensitivity(Qt::CaseInsensitive);
    std::sort(paths.begin(), paths.end(), [&order](const QString &a, const QString &b) { return before(order, a, b); });
    QList<Row> rows;
    // The folder whose row stands for what follows.
    QString closed;
    for (const QString &path : std::as_const(paths)) {
        const auto l = left.constFind(path);
        const auto r = right.constFind(path);
        if (!closed.isEmpty() && path.startsWith(closed)) {
            Row &row = rows.last();
            if (row.state == State::OnlyLeft || row.state == State::OnlyRight || row.state == State::Kinds) {
                const Item item = l != left.cend() ? *l : r != right.cend() ? *r : Item();
                ++row.holds;
                row.weight += item.folder ? 0 : qMax<qint64>(0, item.size);
            }
            continue;
        }
        Row row;
        row.path = path;
        if (!spelt.isEmpty()) {
            const QString there = r != right.cend() ? own.value(path) : respelt(path, spelt);
            row.otherPath = there == path ? QString() : there;
        }
        if (l != left.cend())
            row.left = *l;
        if (r != right.cend())
            row.right = *r;
        row.state = unread.contains(path) ? State::Unread
            : r == right.cend()           ? State::OnlyLeft
            : l == left.cend()            ? State::OnlyRight
                                          : stateOf(*l, *r);
        const bool folder = row.left.folder || row.right.folder || row.state == State::Unread;
        if (folder && row.left.folder && row.right.folder && row.state != State::Unread) {
            closed.clear();
            continue; // both have it: what it holds is compared
        }
        closed = folder ? path + QLatin1Char('/') : QString();
        rows << row;
    }
    return rows;
}

QList<int> toRead(const QList<Row> &rows)
{
    QList<int> out;
    for (int i = 0; i < rows.size(); ++i) {
        const Row &row = rows.at(i);
        const bool both = row.state == State::Same || row.state == State::NewerLeft || row.state == State::NewerRight;
        if (both && row.left.link.isEmpty() && row.left.size > 0 && row.left.size == row.right.size)
            out << i;
    }
    return out;
}

void settle(Row &row, bool same)
{
    if (same)
        row.state = State::Same;
    else if (row.state == State::Same)
        row.state = State::Other;
}

bool sameContents(const QString &left, const QString &right, const std::atomic_bool &stop, const std::function<void(qint64)> &read)
{
    const int a = openFile(left);
    const int b = openFile(right);
    bool same = a >= 0 && b >= 0;
    QByteArray x(kBlock, Qt::Uninitialized);
    QByteArray y(kBlock, Qt::Uninitialized);
    while (same) {
        const qsizetype n = fill(a, x.data(), kBlock);
        const qsizetype m = fill(b, y.data(), kBlock);
        same = !stop && n >= 0 && n == m && std::equal(x.cbegin(), x.cbegin() + n, y.cbegin());
        if (read && n > 0)
            read(n);
        if (n < kBlock)
            break;
    }
    if (a >= 0)
        ::close(a);
    if (b >= 0)
        ::close(b);
    return same;
}

Take proposed(State state, Aim aim, bool removes)
{
    if (aim == Aim::Compare || !open(state))
        return Take::Nothing;
    if (aim == Aim::Both) {
        if (state == State::OnlyLeft || state == State::NewerLeft)
            return Take::Left;
        return state == State::OnlyRight || state == State::NewerRight ? Take::Right : Take::Nothing;
    }
    const Take model = aim == Aim::LikeLeft ? Take::Left : Take::Right;
    const bool extra = state == (model == Take::Left ? State::OnlyRight : State::OnlyLeft);
    return extra && !removes ? Take::Nothing : model;
}

bool open(State state)
{
    return state != State::Same && state != State::Unread;
}

Plan plan(const QList<Row> &rows, const QList<Take> &takes)
{
    Plan plan;
    QHash<QString, qsizetype> places[2];
    for (qsizetype i = 0; i < rows.size() && i < takes.size(); ++i) {
        const Row &row = rows.at(i);
        const Take take = takes.at(i);
        if (take == Take::Nothing || !open(row.state))
            continue;
        const bool toRight = take == Take::Left;
        const QString other = row.otherPath.isEmpty() ? row.path : row.otherPath;
        const QString from = toRight ? row.path : other;
        const QString to = toRight ? other : row.path;
        Change &change = toRight ? plan.right : plan.left;
        if (row.state == (toRight ? State::OnlyRight : State::OnlyLeft)) {
            change.removed << to;
            continue;
        }
        const QString into = to.left(qMax<qsizetype>(0, to.lastIndexOf(QLatin1Char('/'))));
        auto place = places[toRight].constFind(into);
        if (place == places[toRight].cend()) {
            place = places[toRight].insert(into, change.copies.size());
            change.copies << Change::Copies{into, {}, {}, {}, {}};
        }
        Change::Copies &copies = change.copies[*place];
        const Item &item = toRight ? row.left : row.right;
        change.bytes += item.folder ? row.weight : qMax<qint64>(0, item.size);
        if (row.state == (toRight ? State::OnlyLeft : State::OnlyRight)) {
            copies.added << from;
            ++change.added;
            continue;
        }
        copies.replacing << from;
        copies.replaced << to;
        copies.over << (row.state != State::Kinds && item.link.isEmpty() && from == to);
        ++change.replaced;
        change.newer += row.state == (toRight ? State::NewerRight : State::NewerLeft);
    }
    return plan;
}

std::pair<QString, QString> names(const QString &left, const QString &right)
{
    const QStringList a = left.split(QLatin1Char('/'), Qt::SkipEmptyParts);
    const QStringList b = right.split(QLatin1Char('/'), Qt::SkipEmptyParts);
    for (qsizetype n = 1; n <= qMax(a.size(), b.size()); ++n) {
        const QString x = a.mid(qMax<qsizetype>(0, a.size() - n)).join(QLatin1Char('/'));
        const QString y = b.mid(qMax<qsizetype>(0, b.size() - n)).join(QLatin1Char('/'));
        if (x != y)
            return {x.isEmpty() ? left : x, y.isEmpty() ? right : y};
    }
    return {left, right};
}
} // namespace CompareLogic
