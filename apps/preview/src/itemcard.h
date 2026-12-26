#pragma once

#include "previewlogic.h"

#include <QImage>
#include <QString>
#include <QStringList>

#include <functional>

// What Glance and the Viewer say of an item whose content they cannot show (R-6.13.5, ADR-0083): made of what the file system says,
// never of the item's content but its first bytes (its type). Qt Core, Qt Gui (a thumbnail) and POSIX, any thread. tests/unit/preview/tst_itemcard.cpp.
namespace preview {

// The button that opens an item. Glance only names it: Files decides again, by its own check, when it is pressed.
struct Opener {
    // "open": Files opens it as a double-click does (grassfield-files --open); "folder": its window in Files; "show": selected in
    // its folder; "": nothing to offer (an item that is gone, a folder or an archive in the Trash).
    QString action;
    // "open": the type whose application opens it; "" when Files itself does (an archive, which it expands).
    QString mimeType;
};
Opener openerOf(const QString &path);

// An item of the Trash's own folders ($XDG_DATA_HOME/Trash/files, <volume>/.Trash/<uid>/files, <volume>/.Trash-<uid>/files).
bool inTrash(const QString &path);

// The names an icon theme may have for an item, the best first: its type's, or the one of a folder with a role (Documents, Downloads…).
QStringList iconNames(const QString &path);
// The same from a type alone: a file that is not on this computer.
QStringList iconNamesOfType(const QString &mimeType);

// The thumbnail the session keeps of a file (the shared cache of freedesktop.org, which Files fills): the smallest of at least `side`
// px, or the largest there is; null when there is none or it is of an older version of the file. Looked up, never made.
QImage cachedThumbnail(const QString &path, int side);

// A folder's visible items (hidden ones too when Files shows them): how many, and the first `max` in Files' order.
struct FolderItems {
    qint64 count = 0;
    QStringList first;
};
FolderItems folderItems(const QString &path, const SortSpec &sort, bool hidden, int max);

// What a folder holds, in bytes, at every depth: hidden items too, links not followed, a file with several names counted once, other
// file systems left out of it (a share mounted inside may be slow or without end). `cancel` stops it at its next item; past `limitMs`
// it answers what it has, `complete` false.
constexpr int kMeasureLimitMs = 10000;
struct FolderWeight {
    qint64 bytes = 0;
    bool complete = false;
};
FolderWeight folderWeight(const QString &path, const std::function<bool()> &cancel, int limitMs = kMeasureLimitMs);

} // namespace preview
