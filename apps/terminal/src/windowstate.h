// terminal-windows.json: the windows to bring back at the next launch (docs/specs/terminal.md TM6; ADR-0078 section 10). Written while
// windows are open, so the end of the session, a crash or a lost compositor leave it as it was; closing the last window empties
// it. The file is private (0600): it holds folders, and the text of the panes when the person asked for it.
//
// [{width, height, current, tabs: [{name, focus, tree}]}]; a tree is a pane {directory, text?} or a split {direction: "row" or
// "column", ratio, first, second}; focus: the place of the pane with the keyboard, in the tree's order.
#pragma once

#include <QString>
#include <QVariantList>

namespace terminal {

class WindowState
{
public:
    explicit WindowState(const QString &file)
        : m_file(file)
    {
    }

    // The windows to bring back, each value checked. Every call counts as an attempt until save(): after two that never came to a
    // save (the app fell over while it brought them back) there are none.
    QVariantList load();
    // Writes nothing when nothing has changed since the last time.
    bool save(const QVariantList &windows);

    static constexpr int kAttempts = 2;
    static constexpr int kWindows = 32, kTabs = 64, kDepth = 12, kPanes = 256; // panes: of all the windows
    static constexpr qsizetype kTextMax = 512 * 1024; // of one pane
    static constexpr qint64 kFileMax = 64 * 1024 * 1024;

    static QVariantList clean(const QVariantList &windows, bool texts = true);

private:
    // Without the texts when the file would be too large to be read again.
    bool write(const QVariantList &windows, int attempts);
    QString m_file;
    QByteArray m_written; // the digest of what is in the file
};

} // namespace terminal
