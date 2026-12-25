#include "gridbuilder.h"

#include <cmath>

namespace terminal {

namespace {

QRgb opaque(GhosttyColorRgb c)
{
    return qRgb(c.r, c.g, c.b);
}

QRgb faded(QRgb c, double a)
{
    return qRgba(qRound(qRed(c) * a), qRound(qGreen(c) * a), qRound(qBlue(c) * a), qRound(qAlpha(c) * a));
}

double luminance(QRgb c)
{
    const auto linear = [](int v) {
        const double s = v / 255.0;
        return s <= 0.04045 ? s / 12.92 : std::pow((s + 0.055) / 1.055, 2.4);
    };
    return 0.2126 * linear(qRed(c)) + 0.7152 * linear(qGreen(c)) + 0.0722 * linear(qBlue(c));
}

double contrastOf(QRgb a, QRgb b)
{
    const double la = luminance(a), lb = luminance(b);
    return (qMax(la, lb) + 0.05) / (qMin(la, lb) + 0.05);
}

// The symbols of a prompt font: a cell of their own, and more when the next one is empty.
bool isSymbol(char32_t c)
{
    return (c >= 0xE000 && c <= 0xF8FF) || (c >= 0xF0000 && c <= 0x10FFFD);
}

// Shapes that continue a ground or a border: their colour is that of what they touch.
bool isShape(char32_t c)
{
    return isDrawn(c) || (c >= 0xE0B0 && c <= 0xE0D7);
}

bool isNamed(const GhosttyStyleColor &c)
{
    return c.tag == GHOSTTY_STYLE_COLOR_NONE || (c.tag == GHOSTTY_STYLE_COLOR_PALETTE && c.value.palette < 16);
}

} // namespace

QRgb readable(QRgb ink, QRgb ground, double contrast)
{
    if (contrast <= 1 || contrastOf(ink, ground) >= contrast)
        return ink;
    const QRgb white = qRgb(255, 255, 255), black = qRgb(0, 0, 0);
    const QRgb end = contrastOf(white, ground) >= contrastOf(black, ground) ? white : black;
    double low = 0, high = 1; // how far towards `end`
    const auto mixed = [&](double t) {
        return qRgb(qRound(qRed(ink) + (qRed(end) - qRed(ink)) * t), qRound(qGreen(ink) + (qGreen(end) - qGreen(ink)) * t), qRound(qBlue(ink) + (qBlue(end) - qBlue(ink)) * t));
    };
    for (int i = 0; i < 8; ++i) {
        const double t = (low + high) / 2;
        (contrastOf(mixed(t), ground) >= contrast ? high : low) = t;
    }
    return mixed(high);
}

GridBuilder::GridBuilder()
{
    ghostty_render_state_row_iterator_new(nullptr, &m_rows);
    ghostty_render_state_row_cells_new(nullptr, &m_cells);
}

GridBuilder::~GridBuilder()
{
    ghostty_render_state_row_cells_free(m_cells);
    ghostty_render_state_row_iterator_free(m_rows);
}

void GridBuilder::begin(GhosttyRenderState frame, const std::shared_ptr<Glyphs> &glyphs, const GridColors &colors, const GridCursor &cursor, const GridOverlay &overlay)
{
    if (m_colors.contrast != colors.contrast || m_colors.namedContrast != colors.namedContrast || m_readable.size() > 4096)
        m_readable.clear();
    m_frame = frame;
    m_glyphs = glyphs;
    m_colors = colors;
    m_cursor = cursor;
    m_overlay = overlay;
    m_frameColors = GHOSTTY_INIT_SIZED(GhosttyRenderStateColors);
    ghostty_render_state_get(frame, GHOSTTY_RENDER_STATE_DATA_COLORS, &m_frameColors);
    m_ground = opaque(m_frameColors.background);
    m_ink = opaque(m_frameColors.foreground);
    ghostty_render_state_get(frame, GHOSTTY_RENDER_STATE_DATA_ROW_ITERATOR, &m_rows);
}

bool GridBuilder::nextRow()
{
    if (!ghostty_render_state_row_iterator_next(m_rows))
        return false;
    int32_t y = 0;
    ghostty_render_state_row_get(m_rows, GHOSTTY_RENDER_STATE_ROW_DATA_VIEWPORT_Y, &y);
    ghostty_render_state_row_get(m_rows, GHOSTTY_RENDER_STATE_ROW_DATA_DIRTY, &m_rowDirty);
    m_y = y;
    return true;
}

QRgb GridBuilder::inkOn(QRgb ink, QRgb ground, bool named)
{
    const double contrast = named ? qMax(m_colors.contrast, m_colors.namedContrast) : m_colors.contrast;
    if (contrast <= 1 || ink == ground) // the same twice hides a text on purpose
        return ink;
    const quint64 key = quint64(named) << 63 | quint64(ink & 0xffffff) << 32 | (ground & 0xffffff);
    const auto it = m_readable.constFind(key);
    return it != m_readable.constEnd() ? *it : *m_readable.insert(key, readable(ink, ground, contrast));
}

void GridBuilder::readCells()
{
    m_line.clear();
    ghostty_render_state_row_get(m_rows, GHOSTTY_RENDER_STATE_ROW_DATA_CELLS, &m_cells);
    while (ghostty_render_state_row_cells_next(m_cells)) {
        m_line.emplace_back();
        Cell &c = m_line.back();
        GhosttyCell raw{};
        uint32_t length = 0;
        bool styled = false;
        const GhosttyRenderStateRowCellsData keys[] = {GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_RAW, GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_GRAPHEMES_LEN, GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_HAS_STYLING};
        void *values[] = {&raw, &length, &styled};
        ghostty_render_state_row_cells_get_multi(m_cells, 3, keys, values, nullptr);
        ghostty_cell_get(raw, GHOSTTY_CELL_DATA_WIDE, &c.wide);
        GhosttyColorRgb color{};
        c.hasGround = ghostty_render_state_row_cells_get(m_cells, GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_BG_COLOR, &color) == GHOSTTY_SUCCESS;
        c.ground = c.hasGround ? opaque(color) : m_ground;
        c.ink = m_ink;
        if (styled) {
            GhosttyStyle style{};
            if (ghostty_render_state_row_cells_get(m_cells, GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_FG_COLOR, &color) == GHOSTTY_SUCCESS)
                c.ink = opaque(color);
            ghostty_render_state_row_cells_get(m_cells, GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_STYLE, &style);
            c.flags = style.flags;
            c.underline = GHOSTTY_STYLE_UNDERLINE(style);
            c.named = isNamed(style.fg_color) && isNamed(style.bg_color);
            if (c.flags & GHOSTTY_STYLE_FLAG_INVERSE) {
                std::swap(c.ink, c.ground);
                c.hasGround = true;
            }
            if (style.underline_color.tag == GHOSTTY_STYLE_COLOR_RGB)
                c.underlineInk = opaque(style.underline_color.value.rgb);
            else if (style.underline_color.tag == GHOSTTY_STYLE_COLOR_PALETTE)
                c.underlineInk = opaque(m_frameColors.palette[style.underline_color.value.palette]);
        }
        if (length > 0 && c.wide != GHOSTTY_CELL_WIDE_SPACER_TAIL) {
            GhosttyCodepointBuffer buffer{};
            buffer.ptr = reinterpret_cast<uint32_t *>(c.text);
            buffer.cap = sizeof c.text / sizeof c.text[0];
            ghostty_render_state_row_cells_get(m_cells, GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_GRAPHEMES_BUF, &buffer);
            c.length = int(qMin(buffer.len, buffer.cap));
            c.blank = c.length == 0 || (c.length == 1 && (c.text[0] == U' ' || c.text[0] == 0 || c.text[0] == 0xA0));
        }
    }
}

void GridBuilder::put(Row *out, int glyph, float x, QRgb ink) const
{
    if (glyph < 0)
        return;
    const Glyph &g = m_glyphs->glyph(glyph);
    // A picture keeps its own colours and only fades with its ink.
    const QRgb color = g.color ? faded(qRgb(255, 255, 255), qAlpha(ink) / 255.0) : ink;
    out->marks.push_back({x + float(g.offset.x()), float(m_y * m_glyphs->cellHeight + m_glyphs->baseline + g.offset.y()), float(g.source.width()), float(g.source.height()), color, glyph});
}

void GridBuilder::word(Row *out, int from, int to, int face)
{
    QString text;
    QList<int> cellOf;
    for (int x = from; x < to; ++x) {
        const Cell &c = m_line[size_t(x)];
        if (c.wide == GHOSTTY_CELL_WIDE_SPACER_TAIL)
            continue;
        const QString t = QString::fromUcs4(c.text, c.length);
        cellOf.insert(cellOf.size(), t.size(), x - from);
        text += t;
    }
    const QList<Placed> &glyphs = m_glyphs->shape(text, cellOf, to - from, face);
    for (const Placed &g : glyphs)
        put(out, g.glyph, float((from + g.cell) * m_glyphs->cellWidth) + g.dx, m_line[size_t(from + g.cell)].ink);
}

void GridBuilder::build(Row *out)
{
    out->grounds.clear();
    out->marks.clear();
    out->blinks = false;
    readCells();
    const int columns = int(m_line.size());
    const float cw = float(m_glyphs->cellWidth), ch = float(m_glyphs->cellHeight), top = float(m_y) * ch;

    // What lies over the text: matches, then the selection, then the cursor; the text of the input method in the cursor's place.
    for (const RowSpan &m : std::as_const(m_overlay.matches)) {
        for (int x = m.from; m.row == m_y && x <= m.to && x < columns; ++x) {
            Cell &c = m_line[size_t(x)];
            c.ground = m.current ? m_colors.currentMatch : m_colors.match;
            c.hasGround = c.named = true;
            if (const QRgb ink = m.current ? m_colors.currentMatchText : m_colors.matchText; qAlpha(ink))
                c.ink = ink;
        }
    }
    GhosttyRenderStateRowSelection selection = GHOSTTY_INIT_SIZED(GhosttyRenderStateRowSelection);
    if (ghostty_render_state_row_get(m_rows, GHOSTTY_RENDER_STATE_ROW_DATA_SELECTION, &selection) == GHOSTTY_SUCCESS) {
        for (int x = selection.start_x; x <= selection.end_x && x < columns; ++x) {
            Cell &c = m_line[size_t(x)];
            c.ground = m_colors.selection;
            c.hasGround = true;
            if (qAlpha(m_colors.selectionText))
                c.ink = m_colors.selectionText;
        }
    }
    const bool cursorHere = m_cursor.shown && m_cursor.y == m_y && m_cursor.x >= 0 && m_cursor.x < columns;
    int cursorCells = 1, cursorX = m_cursor.x;
    if (m_cursor.y == m_y && m_cursor.x >= 0 && !m_overlay.preedit.isEmpty()) {
        const auto characters = m_overlay.preedit.toUcs4();
        int x = m_cursor.x;
        for (const uint character : characters) {
            const bool wide = character >= 0x1100 && QChar::script(character) != QChar::Script_Common && QChar::script(character) >= QChar::Script_Hangul && QChar::script(character) <= QChar::Script_Yi;
            const int cells = wide ? 2 : 1;
            if (x + cells > columns)
                break;
            for (int i = 0; i < cells; ++i) {
                Cell &c = m_line[size_t(x + i)];
                c = Cell();
                c.ink = m_ink;
                c.ground = m_ground;
                c.hasGround = true;
                c.underline = GHOSTTY_SGR_UNDERLINE_SINGLE;
                if (i == 0) {
                    c.text[0] = character;
                    c.length = 1;
                    c.blank = character == U' ';
                    c.wide = wide ? GHOSTTY_CELL_WIDE_WIDE : GHOSTTY_CELL_WIDE_NARROW;
                } else {
                    c.wide = GHOSTTY_CELL_WIDE_SPACER_TAIL;
                }
            }
            x += cells;
        }
        cursorX = qMin(x, columns - 1);
    } else if (cursorHere && m_line[size_t(cursorX)].wide == GHOSTTY_CELL_WIDE_WIDE) {
        cursorCells = 2;
    }
    const bool block = cursorHere && m_cursor.full && m_cursor.shape == GHOSTTY_CURSOR_STYLE_BLOCK;
    if (block) {
        for (int x = cursorX; x < qMin(cursorX + cursorCells, columns); ++x) {
            m_line[size_t(x)].ground = m_colors.cursor;
            m_line[size_t(x)].ink = m_colors.cursorText;
            m_line[size_t(x)].hasGround = true;
        }
    }

    // Grounds and lines, one rectangle for a stretch of cells that share them.
    const auto stretch = [](std::vector<Quad> &quads, float x, float y, float w, float h, QRgb color) {
        if (!quads.empty()) {
            Quad &last = quads.back();
            if (last.glyph < 0 && last.color == color && last.y == y && last.h == h && last.x + last.w == x) {
                last.w += w;
                return;
            }
        }
        quads.push_back({x, y, w, h, color, -1});
    };
    for (int x = 0; x < columns; ++x) {
        Cell &c = m_line[size_t(x)];
        if (!c.blank && !(block && x >= cursorX && x < cursorX + cursorCells) && !(c.length == 1 && isShape(c.text[0])))
            c.ink = inkOn(c.ink, c.ground, c.named);
        if (c.hasGround)
            stretch(out->grounds, float(x) * cw, top, cw, ch, c.ground);
        if (c.flags & GHOSTTY_STYLE_FLAG_FAINT)
            c.ink = faded(c.ink, m_colors.faint);
        if (c.flags & GHOSTTY_STYLE_FLAG_BLINK) {
            out->blinks = true;
            if (m_overlay.blinkOff)
                c.flags |= GHOSTTY_STYLE_FLAG_INVISIBLE;
        }
        if (c.flags & GHOSTTY_STYLE_FLAG_INVISIBLE)
            c.blank = true;
    }
    for (const RowSpan &link : std::as_const(m_overlay.links)) {
        for (int x = link.from; link.row == m_y && x <= link.to && x < columns; ++x) {
            m_line[size_t(x)].underline = GHOSTTY_SGR_UNDERLINE_SINGLE;
            m_line[size_t(x)].underlineInk = 0;
        }
    }
    const float t = float(m_glyphs->line), underline = top + float(m_glyphs->underline);
    for (int x = 0; x < columns; ++x) {
        const Cell &c = m_line[size_t(x)];
        if (c.underline == GHOSTTY_SGR_UNDERLINE_NONE)
            continue;
        const QRgb ink = qAlpha(c.underlineInk) ? inkOn(c.underlineInk, c.ground, false) : c.ink;
        const float left = float(x) * cw;
        switch (c.underline) {
        case GHOSTTY_SGR_UNDERLINE_DOUBLE: {
            const float second = qMin(underline + 2 * t, top + ch - t);
            stretch(out->marks, left, second - 2 * t, cw, t, ink);
            out->marks.push_back({left, second, cw, t, ink, -1});
            break;
        }
        case GHOSTTY_SGR_UNDERLINE_CURLY:
            put(out, m_glyphs->underlined(Underline::Curly), left, ink);
            break;
        case GHOSTTY_SGR_UNDERLINE_DOTTED:
            put(out, m_glyphs->underlined(Underline::Dotted), left, ink);
            break;
        case GHOSTTY_SGR_UNDERLINE_DASHED:
            put(out, m_glyphs->underlined(Underline::Dashed), left, ink);
            break;
        default:
            stretch(out->marks, left, underline, cw, t, ink);
        }
    }

    // The text, a word at a time; the cell under a full cursor alone, so a ligature opens where the cursor stands.
    int from = -1, face = 0;
    const auto flush = [&](int to) {
        if (from >= 0)
            word(out, from, to, face);
        from = -1;
    };
    for (int x = 0; x < columns; ++x) {
        const Cell &c = m_line[size_t(x)];
        if (c.wide == GHOSTTY_CELL_WIDE_SPACER_TAIL)
            continue;
        if (c.blank) {
            flush(x);
            continue;
        }
        const int f = (c.flags & GHOSTTY_STYLE_FLAG_BOLD ? Glyphs::Bold : 0) | (c.flags & GHOSTTY_STYLE_FLAG_ITALIC ? Glyphs::Italic : 0);
        if (c.length == 1 && isDrawn(c.text[0])) {
            flush(x);
            put(out, m_glyphs->drawn(c.text[0]), float(x) * cw, c.ink);
            continue;
        }
        if (c.length == 1 && isSymbol(c.text[0])) {
            flush(x);
            const bool free = c.wide == GHOSTTY_CELL_WIDE_NARROW && x + 1 < columns && m_line[size_t(x + 1)].blank && m_line[size_t(x + 1)].ground == c.ground;
            put(out, m_glyphs->symbol(c.text[0], c.wide == GHOSTTY_CELL_WIDE_WIDE || free ? 2 : 1, f), float(x) * cw, c.ink);
            continue;
        }
        const bool atCursor = block && (x == cursorX || x == cursorX + cursorCells);
        if (from >= 0 && (f != face || atCursor || x - from > 64))
            flush(x);
        if (from < 0) {
            from = x;
            face = f;
        }
    }
    flush(columns);

    for (int x = 0; x < columns; ++x) {
        const Cell &c = m_line[size_t(x)];
        if (c.flags & GHOSTTY_STYLE_FLAG_STRIKETHROUGH)
            stretch(out->marks, float(x) * cw, top + float(m_glyphs->strike), cw, t, c.ink);
    }
    for (int x = 0; x < columns; ++x) {
        const Cell &c = m_line[size_t(x)];
        if (c.flags & GHOSTTY_STYLE_FLAG_OVERLINE)
            stretch(out->marks, float(x) * cw, top, cw, t, c.ink);
    }

    if (cursorHere && !block) {
        const float x = float(cursorX) * cw, w = float(cursorCells) * cw, thick = float(m_cursor.thickness), o = float(m_cursor.outline);
        const QRgb color = m_colors.cursor;
        if (!m_cursor.full || m_cursor.shape == GHOSTTY_CURSOR_STYLE_BLOCK_HOLLOW) {
            out->marks.push_back({x, top, w, o, color, -1});
            out->marks.push_back({x, top + ch - o, w, o, color, -1});
            out->marks.push_back({x, top + o, o, ch - 2 * o, color, -1});
            out->marks.push_back({x + w - o, top + o, o, ch - 2 * o, color, -1});
        } else if (m_cursor.shape == GHOSTTY_CURSOR_STYLE_UNDERLINE) {
            out->marks.push_back({x, top + ch - thick, w, thick, color, -1});
        } else {
            out->marks.push_back({x, top, thick, ch, color, -1});
        }
    }
}

void composeGrid(QImage *image, const std::vector<Row> &rows, int shift, const Glyphs &glyphs)
{
    Q_ASSERT(image->format() == QImage::Format_ARGB32_Premultiplied || image->format() == QImage::Format_RGB32);
    const auto over = [](QRgb below, QRgb c) {
        const uint keep = 255 - uint(qAlpha(c));
        const auto mix = [&](uint a, uint b) { return qMin(255u, a + (b * keep + 127) / 255); };
        return qRgba(int(mix(uint(qRed(c)), uint(qRed(below)))), int(mix(uint(qGreen(c)), uint(qGreen(below)))), int(mix(uint(qBlue(c)), uint(qBlue(below)))), int(mix(uint(qAlpha(c)), uint(qAlpha(below)))));
    };
    const auto draw = [&](const Quad &q) {
        const Glyph g = q.glyph >= 0 ? glyphs.glyph(q.glyph) : Glyph();
        const QImage &from = g.color ? glyphs.colors() : glyphs.masks();
        const int x0 = int(std::lround(q.x)), y0 = int(std::lround(q.y)) + shift, w = int(std::lround(q.w)), h = int(std::lround(q.h));
        for (int y = qMax(0, y0); y < qMin(image->height(), y0 + h); ++y) {
            QRgb *line = reinterpret_cast<QRgb *>(image->scanLine(y));
            for (int x = qMax(0, x0); x < qMin(image->width(), x0 + w); ++x) {
                QRgb c = q.color;
                if (q.glyph >= 0 && g.color) {
                    const uchar *p = from.constScanLine(g.source.y() + y - y0) + (g.source.x() + x - x0) * 4;
                    c = faded(qRgba(p[0], p[1], p[2], p[3]), qAlpha(q.color) / 255.0);
                } else if (q.glyph >= 0) {
                    c = faded(q.color, from.constScanLine(g.source.y() + y - y0)[g.source.x() + x - x0] / 255.0);
                }
                line[x] = over(line[x], c);
            }
        }
    };
    for (const Row &r : rows) {
        for (const Quad &q : r.grounds)
            draw(q);
    }
    for (const Row &r : rows) {
        for (const Quad &q : r.marks)
            draw(q);
    }
}

} // namespace terminal
