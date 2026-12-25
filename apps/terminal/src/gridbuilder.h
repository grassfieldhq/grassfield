// From the engine's frame to rectangles (docs/specs/terminal.md TM7 to TM11, TM14, TM16, TM17): what each row of a pane looks
// like, in device pixels, with no graphics API. The view keeps the rows and rebuilds only those that changed; the scene graph
// copies them (gridnode.h), and composeGrid() paints them on a picture for the software renderer and the tests.
#pragma once

#include "glyphs.h"
#include "session.h"

#include <QHash>
#include <QList>
#include <QRgb>
#include <vector>

namespace terminal {

// A rectangle filled from the atlas: `source` in its picture, or filled plainly when `glyph` is negative.
struct Quad {
    float x = 0, y = 0, w = 0, h = 0;
    QRgb color = 0; // premultiplied
    int glyph = -1;
};

struct Row {
    std::vector<Quad> grounds; // drawn under every row's marks: a letter that leaves its cell is never cut by the next one
    std::vector<Quad> marks;   // underlines, letters, strikes, the cursor's outline
    bool blinks = false;
};

// The view's own colours; those of the text come with the frame. An alpha of 0 leaves the text's colour alone.
struct GridColors {
    QRgb cursor = 0xffffffff, cursorText = 0xff000000;
    QRgb selection = 0xff444444, selectionText = 0;
    QRgb match = 0xff666600, currentMatch = 0xffffff00, matchText = 0xff000000, currentMatchText = 0xff000000;
    double faint = 0.62; // how much of a faint text's ink stays
    // The least contrast of a text on its ground (WCAG): of any text, 1 leaving the program's colours alone; and of a text whose
    // ink and ground a program chose by name ("white on blue"): what those names look like is the Terminal's to choose, so every
    // pair of them reads.
    double contrast = 1.0, namedContrast = 4.5;
    bool operator==(const GridColors &o) const
    {
        return cursor == o.cursor && cursorText == o.cursorText && selection == o.selection && selectionText == o.selectionText && match == o.match
            && currentMatch == o.currentMatch && matchText == o.matchText && currentMatchText == o.currentMatchText && faint == o.faint && contrast == o.contrast && namedContrast == o.namedContrast;
    }
};

struct GridCursor {
    int x = -1, y = -1;
    int shape = GHOSTTY_CURSOR_STYLE_BLOCK;
    bool visible = false; // the program shows it
    bool shown = false;   // and it is not in the half of the time in which it blinks
    bool full = false; // the pane has the keyboard; otherwise an outline
    int thickness = 2; // of a bar or an underline, device pixels
    int outline = 1;
    bool operator==(const GridCursor &o) const
    {
        return x == o.x && y == o.y && shape == o.shape && shown == o.shown && full == o.full && thickness == o.thickness && outline == o.outline;
    }
    bool operator!=(const GridCursor &o) const { return !(*this == o); }
};

// What the view lays over the frame.
struct GridOverlay {
    QList<RowSpan> matches, links;
    QString preedit; // of the input method, at the cursor
    bool blinkOff = false; // the half of the time in which blinking text is hidden
};

// The ink moved towards white or black until it reads on its ground.
QRgb readable(QRgb ink, QRgb ground, double contrast);

class GridBuilder
{
public:
    GridBuilder();
    ~GridBuilder();
    GridBuilder(const GridBuilder &) = delete;
    GridBuilder &operator=(const GridBuilder &) = delete;

    // Reads what is common to the rows of a frame. The frame is not written to while its rows are built.
    void begin(GhosttyRenderState frame, const std::shared_ptr<Glyphs> &glyphs, const GridColors &colors, const GridCursor &cursor, const GridOverlay &overlay);
    // The next row of the frame, from the first overscan row down; false at the end. rowAt() is its place: 0 is the first row of
    // the view. The row is only read by build().
    bool nextRow();
    int rowAt() const { return m_y; }
    bool rowIsDirty() const { return m_rowDirty; }
    void build(Row *out);
    QRgb ground() const { return m_ground; }

private:
    struct Cell {
        char32_t text[24];
        int length = 0; // codepoints; 0 for an empty cell
        GhosttyCellWide wide = GHOSTTY_CELL_WIDE_NARROW;
        GhosttyStyleFlags flags = 0;
        int underline = 0;
        QRgb ink = 0, ground = 0, underlineInk = 0;
        bool hasGround = false, blank = true;
        bool named = false; // its ink and its ground are the default ones or two of the sixteen
    };
    void readCells();
    void word(Row *out, int from, int to, int face);
    void put(Row *out, int glyph, float x, QRgb ink) const;
    QRgb inkOn(QRgb ink, QRgb ground, bool named);

    GhosttyRenderStateRowIterator m_rows = nullptr;
    GhosttyRenderStateRowCells m_cells = nullptr;
    GhosttyRenderState m_frame = nullptr;
    GhosttyRenderStateColors m_frameColors;
    std::shared_ptr<Glyphs> m_glyphs;
    GridColors m_colors;
    GridCursor m_cursor;
    GridOverlay m_overlay;
    QRgb m_ground = 0xff000000, m_ink = 0xffffffff;
    int m_y = 0;
    bool m_rowDirty = false;
    std::vector<Cell> m_line;
    QHash<quint64, QRgb> m_readable;
};

// Paints rows on a picture, `shift` pixels lower than their place.
void composeGrid(QImage *image, const std::vector<Row> &rows, int shift, const Glyphs &glyphs);

} // namespace terminal
