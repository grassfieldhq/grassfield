#pragma once

#include "permissionlogic.h"

#include <QDateTime>
#include <QLocale>
#include <QStringList>

#include <optional>

// What several items have in common: the one card of a selection of several (audit of 25 December 2026, E1.6; cahier des charges
// R-6.13.8; docs/specs/files.md F9). Pure; unit-tested in tests/unit/files/tst_sharedlogic.cpp. FolderModel::sharedInfo gives the
// listing's part, FilesApp::readShared the part read from the disk on a worker.
namespace SharedLogic
{

struct Item {
    QString kind;
    QString where;
    bool folder = false;
    QDateTime created; // invalid when the file system keeps none
    QDateTime modified;
};

struct Span {
    QDateTime first;
    QDateTime last;
};

struct Common {
    int files = 0;
    int folders = 0;
    QString kind; // empty when they differ
    QString where; // empty when they differ
    Span created;
    Span modified;
};

Common common(const QList<Item> &items);

// "1 folder, 64 files": what a selection holds, when its kinds differ.
QString contents(int files, int folders);

// The first and the last date ("3/12/26 at 09:00 – Today at 10:12"), one of them when both read the same, empty when the file
// system keeps none.
QString spanText(const Span &span, const QDateTime &now, const QLocale &locale = QLocale());

// Why the permissions of an item can't be changed here (the sentence is FilesApp's).
enum class Refusal { None, Gone, Link, System, Special, NotOwned };

struct ItemAccess {
    uint owner = 0;
    uint group = 0;
    unsigned mode = 0;
    Refusal refusal = Refusal::None;
};

// Each value is given when every item has it.
struct CommonAccess {
    std::optional<uint> owner;
    std::optional<uint> group;
    std::optional<PermissionLogic::Access> access[3]; // PermissionLogic::Who
    // The first refusal: the card changes all of the items or none.
    Refusal refusal = Refusal::None;
};

CommonAccess commonAccess(const QList<ItemAccess> &items);

// The tags every item has, and those only some have, by their shown names (another application's "red" is Red).
struct CommonTags {
    QStringList all;
    QStringList some;
};

CommonTags commonTags(const QList<QStringList> &items);

} // namespace SharedLogic
