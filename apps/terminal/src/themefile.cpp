#include "themefile.h"

#include <ghostty/vt.h>

namespace terminal {

ThemeFile readTheme(const QByteArray &text)
{
    ThemeFile out;
    const QList<QByteArray> lines = text.left(kThemeFileMax).split('\n');
    for (const QByteArray &line : lines) {
        const qsizetype sign = line.indexOf('=');
        const QByteArray key = line.left(sign).trimmed();
        if (sign < 1 || key.startsWith('#'))
            continue;
        QByteArray value = line.mid(sign + 1).trimmed();
        if (value.size() > 1 && value.startsWith('"') && value.endsWith('"'))
            value = value.mid(1, value.size() - 2);
        GhosttyColorRgb c{};
        if (key == "palette") {
            uint8_t index = 0;
            if (ghostty_color_parse_palette_entry(value.constData(), size_t(value.size()), &index, &c) == GHOSTTY_SUCCESS)
                out.palette.insert(index, QColor(c.r, c.g, c.b));
            continue;
        }
        QColor *target = key == "background"         ? &out.background
                       : key == "foreground"         ? &out.foreground
                       : key == "cursor-color"       ? &out.cursor
                       : key == "cursor-text"        ? &out.cursorText
                       : key == "selection-background" ? &out.selection
                       : key == "selection-foreground" ? &out.selectionText
                                                       : nullptr;
        if (target && ghostty_color_parse(value.constData(), size_t(value.size()), &c) == GHOSTTY_SUCCESS)
            *target = QColor(c.r, c.g, c.b); // "cell-foreground" and its like stay invalid: the text's own colour
    }
    return out;
}

} // namespace terminal
