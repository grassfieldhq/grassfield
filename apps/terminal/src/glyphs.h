// One font at one size in device pixels (docs/specs/terminal.md TM7, TM8): the measures of a cell, words shaped by Qt (ligatures,
// combining marks, other scripts and emoji from the system's fonts), and the atlas their glyphs are drawn into. Everything here
// runs on the interface thread and on the CPU; each window copies what is new to a texture of its own (AtlasTexture, gridnode.h).
//
// The atlas is two pictures: masks (one byte a pixel, coloured by the text's ink) and colours (emoji). They grow by doubling
// their height; one that cannot grow any more is emptied, which makes every quad built before wrong: evicted() tells the panes.
#pragma once

#include "boxdrawing.h"

#include <QCache>
#include <QElapsedTimer>
#include <QFont>
#include <QHash>
#include <QImage>
#include <QList>
#include <QObject>
#include <QRawFont>
#include <QStringList>
#include <memory>

namespace terminal {

struct FontChoice {
    QStringList families;
    int pixelSize = 13; // device pixels
    double lineHeight = 1.2;
    bool ligatures = true;
    bool operator==(const FontChoice &o) const { return families == o.families && pixelSize == o.pixelSize && lineHeight == o.lineHeight && ligatures == o.ligatures; }
};

struct Glyph {
    QRect source;     // in its picture of the atlas; empty when there is nothing to draw
    QPoint offset;    // from the pen: the cell's left edge on the baseline
    bool color = false;
};

// A glyph of a shaped word: the cell it starts from and how far from that cell's left edge.
struct Placed {
    int cell = 0;
    float dx = 0;
    int glyph = -1;
};

class Glyphs : public QObject
{
    Q_OBJECT
public:
    explicit Glyphs(const FontChoice &choice);
    // The one for this choice, shared by every pane that shows it.
    static std::shared_ptr<Glyphs> shared(const FontChoice &choice);

    const FontChoice &choice() const { return m_choice; }
    int cellWidth = 8, cellHeight = 16;
    int baseline = 12;     // from the cell's top
    int line = 1;          // the thickness of an underline and of a light border
    int underline = 14, strike = 8; // the tops of those lines, from the cell's top

    enum Face { Regular = 0, Bold = 1, Italic = 2 }; // flags
    // A word without spaces. `cellOf` gives the cell of each UTF-16 unit; `cells` is how many the word takes.
    const QList<Placed> &shape(const QString &text, const QList<int> &cellOf, int cells, int face);
    // A symbol of a prompt font (private use area), made smaller when it is wider than the `room` cells it may take.
    int symbol(char32_t character, int room, int face);
    int drawn(char32_t character);
    int underlined(Underline style);
    bool has(int index) const { return index >= 0 && index < m_glyphs.size(); }
    const Glyph &glyph(int index) const { return m_glyphs.at(index); }

    const QImage &masks() const { return m_masks.image; }
    const QImage &colors() const { return m_colors.image; }
    // What was added to a picture since the last eviction, in order: a texture uploads from the last one it has.
    const QList<QRect> &added(bool color) const { return color ? m_colors.added : m_masks.added; }
    int evictions() const { return m_evictions; }
    // True once something did not fit, until evict() empties the atlas: then everything drawn from it is built again. At most once
    // a second: a screen that needs more than the whole atlas misses some glyphs rather than being built for ever.
    bool full() const { return m_full; }
    bool evict();

    static constexpr int kMaxHeight = 4096;

signals:
    void evicted();

private:
    struct Atlas {
        QImage image;
        QList<QRect> added;
        QPoint pen{1, 1};
        int shelf = 0;
    };
    int add(const QImage &picture, QPoint offset, bool color);
    int rasterised(const QRawFont &font, quint32 index, int cells);
    int faceIndex(const QRawFont &font);
    void clear();

    FontChoice m_choice;
    QFont m_fonts[4];
    Atlas m_masks, m_colors;
    QList<QRawFont> m_faces;
    QList<bool> m_colorFace;
    QList<Glyph> m_glyphs;
    QHash<quint64, int> m_index;
    QHash<quint64, int> m_drawn;
    QCache<QString, QList<Placed>> m_words{20000};
    int m_evictions = 0;
    QElapsedTimer m_sinceEviction;
    bool m_full = false;
};

} // namespace terminal
