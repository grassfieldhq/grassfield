// A deleted memo's text in the user's Trash (ADR-0051 D-5 as amended on 2026-12-24): a plain text file named after the memo's
// first line, with the record every file manager reads (freedesktop.org Trash specification 1.0: files/<name> and
// info/<name>.trashinfo), so that Files lists it, opens it, and puts it back in the Documents folder. Written straight into
// the home Trash: nothing passes through another folder. Pure but for the files it writes; tests/unit/memos/tst_memotrash.cpp.
#pragma once

#include <QByteArray>
#include <QDateTime>
#include <QString>

namespace memos {

// The file's name for a memo titled `title`: no "/", no control character, no leading dot, one space for a run of blanks, at
// most 120 bytes before ".txt"; `fallback` when nothing is left.
QString trashFileName(const QString &title, const QString &fallback);

// The home Trash: $XDG_DATA_HOME/Trash (or ~/.local/share/Trash); in a dev session a folder of its own state (ADR-0019), never the
// person's.
QString trashDir();

// Writes `text` as `name` ("name 2" and on when taken) into `trash` (files and info made when missing, 0700; the files 0600), recorded
// as deleted from `folder` at `when`. False, with nothing left behind, when it could not be written whole.
bool putInTrash(const QString &trash, const QString &folder, const QString &name, const QByteArray &text, const QDateTime &when);

} // namespace memos
