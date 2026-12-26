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
    Tree right = given;
    QSet<QString> unread = unreadRight;
    for (auto it = spelt.cbegin(); it != spelt.cend(); ++it) {
        right.insert(it.key(), right.take(it.value()));
        if (unread.remove(it.value()))
            unread.insert(it.key());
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
            if (row.state == State::OnlyLeft || row.state == State::OnlyRight) {
                const Item item = l != left.cend() ? *l : r != right.cend() ? *r : Item();
                ++row.holds;
                row.weight += item.folder ? 0 : qMax<qint64>(0, item.size);
            }
            continue;
        }
        Row row;
        row.path = path;
        row.otherPath = spelt.value(path);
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
