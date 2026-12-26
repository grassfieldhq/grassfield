#pragma once

#include <QHash>
#include <QList>
#include <QSet>
#include <QString>

#include <atomic>
#include <functional>

// What differs between two folders and all they hold (docs/specs/files.md, "Comparing two folders"; E3.8). It is given what each one lists
// (foldercompare.h) and reads nothing itself but the files compare() is asked to read. Qt Core only; unit tested.
namespace CompareLogic
{
struct Item {
    bool folder = false;
    QString link = {}; // where a link points, "" for another item; a link is compared by this, never by what it leads to
    qint64 size = -1;
    qint64 modified = -1; // seconds since 1970, -1 not known
};
// By their path from the folder compared.
using Tree = QHash<QString, Item>;

enum class State {
    Same,
    OnlyLeft,
    OnlyRight,
    NewerLeft,
    NewerRight,
    Other, // they differ, and their dates don't say which one is newer
    Kinds, // a folder in one, something else in the other
    Unread, // a folder one of them could not list: nothing is said of what it holds
};

struct Row {
    QString path;
    // Its path in the right folder when it is spelt in another Unicode form there (NFC, NFD: a disk written elsewhere), else "".
    QString otherPath = {};
    State state = State::Same;
    Item left = {};
    Item right = {};
    // A folder that only one of them has stands for all it holds: how many items, and what the files weigh, as far as it can be read.
    int holds = 0;
    qint64 weight = 0;
};

// Two dates this close are the same one: FAT counts in steps of 2 seconds, servers in seconds.
constexpr qint64 kSameDate = 2;

// A row for each item of either, the folders both have aside; two names that only differ by their Unicode form are one item, in the order of a list: each folder before what it holds, numbers by their value.
// `unreadLeft`, `unreadRight`: the folders each could not list. Blocking for large trees: on a worker.
QList<Row> compare(const Tree &left, const Tree &right, const QSet<QString> &unreadLeft = {}, const QSet<QString> &unreadRight = {});

// The rows whose files have to be read to know whether they hold the same: two files of one size, whatever their dates.
QList<int> toRead(const QList<Row> &rows);
// What reading them says: the same whatever the dates, or not the same.
void settle(Row &row, bool same);
// Whether two regular files hold the same bytes; `read` is told how many were. False as soon as one can't be read or `stop` is set.
bool sameContents(const QString &left, const QString &right, const std::atomic_bool &stop, const std::function<void(qint64)> &read = {});

// How to call the two folders so that they are told apart: their names, with as many of the folders above as it takes. The same twice: as given.
std::pair<QString, QString> names(const QString &left, const QString &right);
} // namespace CompareLogic
