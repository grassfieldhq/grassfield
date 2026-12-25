// The colours of a theme file in Ghostty's format (docs/specs/terminal.md TM11): "background = #1f2722", "palette = 1=#dd8a72"… Only
// colours are read; every other line of the file is passed over, so a file taken from elsewhere can change nothing else.
#pragma once

#include <QByteArray>
#include <QColor>
#include <QMap>

namespace terminal {

struct ThemeFile {
    QColor foreground, background, cursor, cursorText, selection, selectionText; // invalid where the file says nothing
    QMap<int, QColor> palette;                                                  // 0 to 255
    bool isEmpty() const { return !foreground.isValid() && !background.isValid() && palette.isEmpty(); }
};

constexpr qint64 kThemeFileMax = 256 * 1024;

ThemeFile readTheme(const QByteArray &text);

} // namespace terminal
