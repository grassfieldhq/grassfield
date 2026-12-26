#pragma once

#include <QDateTime>
#include <QList>
#include <QString>
#include <QPair>
#include <QStringList>

#include <functional>

// Rename several items at once (docs/specs/files.md, "Renaming several items"): Replace Text, Add Text, Format, Change Case. Pure: the new
// names of a list of names, what is wrong with them, and the order the renames go in; the sheet shows every name before it is given
// (RenameBatch) and FilesApp renames. Unit-tested in tests/unit/files/tst_renamelogic.cpp.
namespace RenameLogic
{

enum class Mode { Replace = 0, Add = 1, Format = 2, Case = 3 };
// Add Text: before or after the name (after the name means before its extension, as the Finder).
enum class Where { AfterName = 0, BeforeName = 1 };
// Format: the custom text and an index (1, 2…), a counter (00001…), the date and time, or those the picture was taken at.
enum class Format { NameAndIndex = 0, NameAndCounter = 1, NameAndDate = 2, NameAndTaken = 3 };
// What Replace and Change Case change: a file's name before its extension, its extension (without the dot), or all of it.
enum class Part { Name = 0, Extension = 1, All = 2 };
enum class Case { Lower = 0, Upper = 1, Words = 2, First = 3 };

struct Options {
    Mode mode = Mode::Replace;
    QString find;
    QString replaceWith;
    QString addText;
    Where where = Where::AfterName;
    Format format = Format::NameAndIndex;
    QString customFormat;
    int startAt = 1;
    // Replace: `find` is a regular expression, and `replaceWith` may name its groups (\1…).
    bool expression = false;
    bool matchCase = true;
    Part part = Part::Name;
    Case letters = Case::Lower;
};

// A regular expression may look for longer than anyone waits, on a name of a few letters: it stops there, and says so.
constexpr int kMatchSteps = 100000;
// Why Replace's expression can't be used: where it goes wrong (0 for its first character), or -1 when it can.
int expressionError(const Options &options);

// The new names of `names` (in their order; `isDir` says which are folders, whose whole name is the name). Replace
// changes every occurrence of `find` in the part asked for; Add puts the text before the name or before the extension; Format replaces the name
// with the custom text and the index, counter or date, keeping the extension. `now` dates Name and Date, and `taken` holds each item's date for
// Name and Date Taken: two of the same second get an index. `tooLong`: the expression was given up (kMatchSteps), and no name changes.
QStringList newNames(const QStringList &names, const QList<bool> &isDir, const Options &options, const QDateTime &now, const QList<QDateTime> &taken = {}, bool *tooLong = nullptr);

// What is wrong with each new name: one a file can't take, or that two items would have in one folder. `folders` holds each item's folder (items
// of a search come from several). Taken, by an item that is not one of them, is for who knows the folder. The texts are translated by the caller from the code.
enum class Problem { None = 0, InvalidName, Duplicate, Taken, NothingChanges };
QList<Problem> problems(const QStringList &newNames, const QStringList &folders);
// The first of them and its name, or NothingChanges.
Problem check(const QStringList &oldNames, const QStringList &newNames, const QStringList &folders, QString *name = nullptr);

// The renames from each of `from` to its `to` (paths), in an order where no name is taken when its turn comes: an item that has the name
// another one gets goes first ("1" becomes "2" after "2" became "3"), and of those that exchange their names one passes through `through`, a
// name of its own for each number, in the folder of the path given. The items that keep their name are left out.
QList<QPair<QString, QString>> inOrder(const QStringList &from, const QStringList &to, const std::function<QString(const QString &path, int number)> &through);

} // namespace RenameLogic
