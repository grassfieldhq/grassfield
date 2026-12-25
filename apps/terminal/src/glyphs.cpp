#include "glyphs.h"

#include <QFontMetricsF>
#include <QGlyphRun>
#include <QPainter>
#include <QTextLayout>
#include <cmath>
#include <cstring>

namespace terminal {

namespace {

constexpr int kMaskWidth = 2048, kColorWidth = 1024;
constexpr int kGlyphMax = 1024; // a glyph wider than this is not drawn

QImage emptyAtlas(int width, int height, bool color)
{
    QImage image(width, height, color ? QImage::Format_RGBA8888_Premultiplied : QImage::Format_Alpha8);
    image.fill(0);
    return image;
}

// The part of a picture that is not empty.
QRect inked(const QImage &image)
{
    QRect r;
    for (int y = 0; y < image.height(); ++y) {
        const QRgb *l = reinterpret_cast<const QRgb *>(image.constScanLine(y));
        for (int x = 0; x < image.width(); ++x) {
            if (qAlpha(l[x]) > 8)
                r |= QRect(x, y, 1, 1);
        }
    }
    return r;
}

QImage drawGlyph(const QRawFont &font, quint32 index, QRect *box)
{
    *box = font.boundingRect(index).toAlignedRect().adjusted(-1, -1, 1, 1);
    if (box->width() <= 2 || box->height() <= 2 || box->width() > kGlyphMax || box->height() > kGlyphMax)
        return {};
    QImage image(box->size(), QImage::Format_ARGB32_Premultiplied);
    image.fill(Qt::transparent);
    QPainter p(&image);
    p.setPen(Qt::white);
    QGlyphRun run;
    run.setRawFont(font);
    run.setGlyphIndexes({index});
    run.setPositions({QPointF(0, 0)});
    p.drawGlyphRun(-box->topLeft(), run);
    return image;
}

} // namespace

std::shared_ptr<Glyphs> Glyphs::shared(const FontChoice &choice)
{
    static QList<std::weak_ptr<Glyphs>> known;
    for (qsizetype i = known.size() - 1; i >= 0; --i) {
        const std::shared_ptr<Glyphs> g = known.at(i).lock();
        if (!g)
            known.removeAt(i);
        else if (g->choice() == choice)
            return g;
    }
    auto g = std::make_shared<Glyphs>(choice);
    known << g;
    return g;
}

Glyphs::Glyphs(const FontChoice &choice)
    : m_choice(choice)
{
    for (int i = 0; i < 4; ++i) {
        QFont &f = m_fonts[i];
        f.setFamilies(choice.families);
        f.setPixelSize(qMax(1, choice.pixelSize));
        f.setBold(i & Bold);
        f.setItalic(i & Italic);
        f.setKerning(false); // every character keeps its cell
        f.setHintingPreference(QFont::PreferVerticalHinting);
        if (!choice.ligatures) {
            for (const QFont::Tag feature : {QFont::Tag("calt"), QFont::Tag("liga"), QFont::Tag("clig"), QFont::Tag("dlig")})
                f.setFeature(feature, 0);
        }
    }
    const QRawFont raw = QRawFont::fromFont(m_fonts[0]);
    const double natural = raw.ascent() + raw.descent() + raw.leading();
    cellWidth = qMax(1, qRound(QFontMetricsF(m_fonts[0]).horizontalAdvance(QLatin1Char('0'))));
    cellHeight = qMax(1, qRound(natural * choice.lineHeight));
    baseline = qRound(raw.ascent() + (cellHeight - natural) / 2);
    // The font's own thickness, read at a size where it is not rounded yet, and never thinner than it says.
    QFont large = m_fonts[0];
    large.setPixelSize(1000);
    line = qMax(1, int(std::ceil(QRawFont::fromFont(large).lineThickness() * choice.pixelSize / 1000.0)));
    underline = qBound(0, baseline + qMax(1, qRound(raw.underlinePosition() - line / 2.0)), cellHeight - line);
    strike = qBound(0, baseline - qRound(raw.xHeight() / 2 + line / 2.0), cellHeight - line);
    clear();
}

bool Glyphs::evict()
{
    if (m_sinceEviction.isValid() && m_sinceEviction.elapsed() < 1000)
        return false;
    m_sinceEviction.start();
    clear();
    ++m_evictions;
    emit evicted();
    return true;
}

void Glyphs::clear()
{
    m_masks = {emptyAtlas(kMaskWidth, 128, false), {}, {1, 1}, 0};
    m_colors = {emptyAtlas(kColorWidth, 64, true), {}, {1, 1}, 0};
    m_faces.clear();
    m_colorFace.clear();
    m_glyphs.clear();
    m_index.clear();
    m_drawn.clear();
    m_words.clear();
    m_full = false;
}

int Glyphs::add(const QImage &picture, QPoint offset, bool color)
{
    Atlas &atlas = color ? m_colors : m_masks;
    const int w = picture.width(), h = picture.height();
    if (atlas.pen.x() + w + 1 > atlas.image.width()) {
        atlas.pen = QPoint(1, atlas.pen.y() + atlas.shelf + 1);
        atlas.shelf = 0;
    }
    while (atlas.pen.y() + h + 1 > atlas.image.height()) {
        if (atlas.image.height() * 2 > kMaxHeight || w + 2 > atlas.image.width()) {
            m_full = true;
            return -1;
        }
        QImage taller = emptyAtlas(atlas.image.width(), atlas.image.height() * 2, color);
        std::memcpy(taller.bits(), atlas.image.constBits(), size_t(atlas.image.sizeInBytes()));
        atlas.image = taller;
    }
    const QRect at(atlas.pen, picture.size());
    const QImage in = picture.convertToFormat(color ? QImage::Format_RGBA8888_Premultiplied : QImage::Format_Alpha8);
    const int bytes = color ? 4 : 1;
    for (int y = 0; y < h; ++y)
        std::memcpy(atlas.image.scanLine(at.y() + y) + at.x() * bytes, in.constScanLine(y), size_t(w * bytes));
    atlas.added << at;
    atlas.shelf = qMax(atlas.shelf, h);
    atlas.pen.rx() += w + 1;
    m_glyphs << Glyph{at, offset, color};
    return int(m_glyphs.size()) - 1;
}

int Glyphs::faceIndex(const QRawFont &font)
{
    qsizetype i = m_faces.indexOf(font);
    if (i < 0) {
        i = m_faces.size();
        m_faces << font;
        // The tables of a font whose glyphs carry their own colours; the small one of each kind.
        m_colorFace << (!font.fontTable("CBLC").isEmpty() || !font.fontTable("COLR").isEmpty() || !font.fontTable("SVG ").isEmpty());
    }
    return int(i);
}

int Glyphs::rasterised(const QRawFont &font, quint32 index, int cells)
{
    const int face = faceIndex(font);
    const bool color = m_colorFace.at(face);
    const quint64 key = quint64(face) << 40 | quint64(color ? qMin(cells, 15) : 0) << 32 | index;
    if (const auto it = m_index.constFind(key); it != m_index.constEnd())
        return *it;
    QRect box;
    QImage image = drawGlyph(font, index, &box);
    QPoint offset = box.topLeft();
    int id = -1;
    if (!image.isNull() && color) {
        // An emoji fills its cells and stands in their middle; a picture strike comes with wide empty margins.
        const QSize room(cells * cellWidth, cellHeight);
        image = image.copy(inked(image));
        if (!image.isNull() && (image.width() > room.width() || image.height() > room.height()))
            image = image.scaled(room, Qt::KeepAspectRatio, Qt::SmoothTransformation);
        offset = QPoint((room.width() - image.width()) / 2, (room.height() - image.height()) / 2 - baseline);
    }
    if (!image.isNull())
        id = add(image, offset, color);
    if (!m_full)
        m_index.insert(key, id);
    return id;
}

const QList<Placed> &Glyphs::shape(const QString &text, const QList<int> &cellOf, int cells, int face)
{
    const QString key = QChar(char16_t(0x20 + (face & 3) + 4 * qMin(cells, 4096))) + text;
    if (const QList<Placed> *known = m_words.object(key))
        return *known;
    auto *out = new QList<Placed>;
    QTextLayout layout(text, m_fonts[face & 3]);
    layout.beginLayout();
    QTextLine whole = layout.createLine();
    whole.setLineWidth(1e6);
    layout.endLayout();
    const QList<QGlyphRun> runs = layout.glyphRuns(-1, -1, QTextLayout::RetrieveAll);
    for (const QGlyphRun &run : runs) {
        const QList<quint32> indexes = run.glyphIndexes();
        const QList<QPointF> positions = run.positions();
        const QList<qsizetype> strings = run.stringIndexes();
        for (qsizetype i = 0; i < indexes.size(); ++i) {
            const int at = i < strings.size() ? int(strings.at(i)) : 0;
            const int cell = cellOf.value(at, 0);
            int next = cells; // where the following character starts: how many cells this one takes
            for (qsizetype j = at + 1; j < cellOf.size(); ++j) {
                if (cellOf.at(j) != cell) {
                    next = cellOf.at(j);
                    break;
                }
            }
            const int glyph = rasterised(run.rawFont(), indexes.at(i), qMax(1, next - cell));
            // The character starts on its cell, whatever the font's own advance; a mark keeps its place over its letter.
            if (glyph >= 0)
                *out << Placed{cell, m_glyphs.at(glyph).color ? 0.f : float(std::round(positions.at(i).x() - whole.cursorToX(at))), glyph};
        }
    }
    if (m_full) { // some of it is missing: not to be found again
        static thread_local QList<Placed> partial;
        partial = *out;
        delete out;
        return partial;
    }
    m_words.insert(key, out);
    return *out;
}

int Glyphs::symbol(char32_t character, int room, int face)
{
    const quint64 key = quint64(1) << 40 | quint64(face & 3) << 36 | quint64(room & 7) << 32 | character;
    if (const auto it = m_drawn.constFind(key); it != m_drawn.constEnd())
        return *it;
    int id = -1;
    QTextLayout layout(QString::fromUcs4(&character, 1), m_fonts[face & 3]);
    layout.beginLayout();
    layout.createLine().setLineWidth(1e6);
    layout.endLayout();
    const QList<QGlyphRun> runs = layout.glyphRuns();
    if (!runs.isEmpty() && !runs.constFirst().glyphIndexes().isEmpty()) {
        QRawFont font = runs.constFirst().rawFont();
        const quint32 index = runs.constFirst().glyphIndexes().constFirst();
        const QRectF natural = font.boundingRect(index);
        const double fits = qMin(room * cellWidth / qMax(1.0, natural.width()), cellHeight / qMax(1.0, natural.height()));
        if (fits < 1)
            font.setPixelSize(font.pixelSize() * fits);
        QRect box;
        const QImage image = drawGlyph(font, index, &box);
        // Smaller, it keeps the middle it had; it never starts left of its cell.
        const int middle = qRound(natural.center().y());
        if (!image.isNull())
            id = add(image, fits < 1 ? QPoint(qMax(0, (room * cellWidth - box.width()) / 2), middle - box.height() / 2) : QPoint(qMax(-1, box.left()), box.top()), false);
    }
    if (!m_full)
        m_drawn.insert(key, id);
    return id;
}

int Glyphs::drawn(char32_t character)
{
    if (const auto it = m_drawn.constFind(character); it != m_drawn.constEnd())
        return *it;
    const int id = add(drawnCharacter(character, cellWidth, cellHeight, line), QPoint(0, -baseline), false);
    if (!m_full)
        m_drawn.insert(character, id);
    return id;
}

int Glyphs::underlined(Underline style)
{
    const quint64 key = quint64(2) << 40 | quint64(style);
    if (const auto it = m_drawn.constFind(key); it != m_drawn.constEnd())
        return *it;
    const QImage image = drawnUnderline(style, cellWidth, line);
    const int top = qMin(underline - (image.height() - line) / 2, cellHeight - image.height());
    const int id = add(image, QPoint(0, top - baseline), false);
    if (!m_full)
        m_drawn.insert(key, id);
    return id;
}

} // namespace terminal
