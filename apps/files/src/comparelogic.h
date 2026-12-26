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
    // Its path in the right folder, or the one it would get there, when it is spelt in another Unicode form (NFC, NFD: a disk written elsewhere),
    // else "".
    QString otherPath = {};
    State state = State::Same;
    Item left = {};
    Item right = {};
    // A folder that only one of them has, or in the place of a file, stands for all it holds: how many items, and what the files weigh, as far as it can be read.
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

// Bringing them together (docs/specs/files.md, "Synchronising two folders"). What is decided of a row: one folder gets what the other one has of
// it. When that is nothing, the item is removed there.
enum class Take { Nothing, Left, Right };
// What is wanted of all the rows: both up to date (nothing is removed, and what differs without one being newer is left to the person), or one
// made the same as the other.
enum class Aim { Compare, Both, LikeLeft, LikeRight };
// `removes`: what only the folder that changes has goes too.
Take proposed(State state, Aim aim, bool removes);
// Whether there is something to decide of it.
bool open(State state);

struct Change {
    // Copies that go in one folder (its path from the top, "" for the top itself), from the other one: new there, or in the place of an item.
    struct Copies {
        QString into;
        QStringList added;
        QStringList replacing; // the sources, one for each of
        QStringList replaced; // the paths in the folder that changes
        // Which of `replaced` can be written over: a file by a file of the very same name.
        QList<bool> over;
    };
    QList<Copies> copies;
    QStringList removed;
    int added = 0;
    int replaced = 0;
    // Of them, the ones newer than what replaces them.
    int newer = 0;
    qint64 bytes = 0;

    bool empty() const { return copies.isEmpty() && removed.isEmpty(); }
};
struct Plan {
    Change left;
    Change right;
};
// `takes`: one for each of `rows`.
Plan plan(const QList<Row> &rows, const QList<Take> &takes);

// How to call the two folders so that they are told apart: their names, with as many of the folders above as it takes. The same twice: as given.
std::pair<QString, QString> names(const QString &left, const QString &right);
} // namespace CompareLogic
