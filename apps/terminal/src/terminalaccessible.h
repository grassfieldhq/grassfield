// A pane for screen readers (docs/specs/terminal.md TM31): a terminal whose text is the screen, with its caret, and which tells what
// was added when its program prints.
#pragma once

#include <QList>
#include <QString>

class QQuickItem;

namespace terminal {

struct TextChange {
    int at = 0;
    QString removed, inserted;
};

// What turned one screen into the next, as few changes as a reader needs: lines that left at the top and lines that came at the
// bottom when the screen scrolled, else the one stretch that differs.
QList<TextChange> textChanges(const QString &before, const QString &now);

void installAccessibility(); // for every TerminalView
void announce(QQuickItem *view, const QString &before, const QString &now, int caret); // caret -1: it did not move

} // namespace terminal
