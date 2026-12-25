#include "gridnode.h"

#include <QMutex>
#include <QQuickWindow>
#include <QSGGeometryNode>
#include <QSGImageNode>
#include <QSGMaterial>
#include <QSGMaterialShader>
#include <QSGTexture>
#include <QVarLengthArray>
#include <algorithm>
#include <cstring>
#include <rhi/qrhi.h>

namespace terminal {

// --- the atlas in the graphics memory: one for each window that shows a font, brought up to date by the panes that use it

class AtlasTexture : public QSGTexture
{
public:
    explicit AtlasTexture(bool color)
        : m_color(color)
    {
        setFiltering(QSGTexture::Nearest); // a glyph's pixels are the screen's
        setHorizontalWrapMode(QSGTexture::ClampToEdge);
        setVerticalWrapMode(QSGTexture::ClampToEdge);
    }
    ~AtlasTexture() override { delete m_texture; }

    static std::shared_ptr<AtlasTexture> of(QQuickWindow *window, const Glyphs *glyphs, bool color)
    {
        struct Known {
            const void *window, *glyphs;
            bool color;
            std::weak_ptr<AtlasTexture> texture;
        };
        static QMutex lock; // each window has a render thread of its own
        static QList<Known> known;
        const QMutexLocker locker(&lock);
        for (qsizetype i = known.size() - 1; i >= 0; --i) {
            const Known &k = known.at(i);
            const std::shared_ptr<AtlasTexture> t = k.texture.lock();
            if (!t)
                known.removeAt(i);
            else if (k.window == window && k.glyphs == glyphs && k.color == color)
                return t;
        }
        auto t = std::make_shared<AtlasTexture>(color);
        known << Known{window, glyphs, color, t};
        return t;
    }

    // Copies what the glyphs' picture has gained. The interface waits, so it does not change meanwhile.
    void take(const Glyphs &glyphs)
    {
        const QImage &from = m_color ? glyphs.colors() : glyphs.masks();
        const QList<QRect> &added = glyphs.added(m_color);
        if (from.size() != m_size || glyphs.evictions() != m_evictions) {
            m_pending = {{from, QPoint()}}; // shared until the glyphs write in theirs again
            m_size = from.size();
            m_evictions = glyphs.evictions();
        } else {
            for (qsizetype i = m_taken; i < added.size(); ++i)
                m_pending.push_back({from.copy(added.at(i)), added.at(i).topLeft()});
        }
        m_taken = added.size();
    }

    qint64 comparisonKey() const override { return qint64(quintptr(this)); }
    QRhiTexture *rhiTexture() const override { return m_texture; }
    QSize textureSize() const override { return m_size; }
    bool hasAlphaChannel() const override { return true; }
    bool hasMipmaps() const override { return false; }

    void commitTextureOperations(QRhi *rhi, QRhiResourceUpdateBatch *updates) override
    {
        if (m_pending.empty())
            return;
        const bool bytes = !m_color && rhi->isTextureFormatSupported(QRhiTexture::R8);
        if (!m_texture || m_texture->pixelSize() != m_size) {
            delete m_texture;
            m_texture = rhi->newTexture(bytes ? QRhiTexture::R8 : QRhiTexture::RGBA8, m_size);
            if (!m_texture->create()) {
                delete m_texture;
                m_texture = nullptr;
                return;
            }
        }
        QVarLengthArray<QRhiTextureUploadEntry, 64> entries;
        for (const Part &p : m_pending) {
            QImage image = p.image;
            if (!m_color && !bytes) { // an old graphics driver: the mask in every channel
                image.reinterpretAsFormat(QImage::Format_Grayscale8);
                image = image.convertToFormat(QImage::Format_RGBA8888);
            }
            QRhiTextureSubresourceUploadDescription part(image);
            part.setDestinationTopLeft(p.at);
            entries.append(QRhiTextureUploadEntry(0, 0, part));
        }
        QRhiTextureUploadDescription upload;
        upload.setEntries(entries.cbegin(), entries.cend());
        updates->uploadTexture(m_texture, upload);
        m_pending.clear();
    }

private:
    struct Part {
        QImage image;
        QPoint at;
    };
    bool m_color;
    QRhiTexture *m_texture = nullptr;
    QSize m_size;
    std::vector<Part> m_pending;
    qsizetype m_taken = 0;
    int m_evictions = -1;
};

// --- the rectangles

namespace {

struct Vertex {
    float x, y, u, v;
    uchar r, g, b, a;
};

constexpr float kPlain = -8, kColors = 4096; // see glyph.vert

const QSGGeometry::AttributeSet &attributes()
{
    static const QSGGeometry::Attribute list[] = {
        QSGGeometry::Attribute::createWithAttributeType(0, 2, QSGGeometry::FloatType, QSGGeometry::PositionAttribute),
        QSGGeometry::Attribute::createWithAttributeType(1, 2, QSGGeometry::FloatType, QSGGeometry::TexCoordAttribute),
        QSGGeometry::Attribute::createWithAttributeType(2, 4, QSGGeometry::UnsignedByteType, QSGGeometry::ColorAttribute)};
    static const QSGGeometry::AttributeSet set = {3, sizeof(Vertex), list};
    return set;
}

class QuadsMaterial : public QSGMaterial
{
public:
    QuadsMaterial() { setFlag(Blending); }
    QSGMaterialType *type() const override
    {
        static QSGMaterialType t;
        return &t;
    }
    QSGMaterialShader *createShader(QSGRendererInterface::RenderMode) const override;
    int compare(const QSGMaterial *other) const override
    {
        const auto *o = static_cast<const QuadsMaterial *>(other);
        const auto a = quintptr(masks.get()), b = quintptr(o->masks.get());
        return a < b ? -1 : a > b ? 1 : 0;
    }
    std::shared_ptr<AtlasTexture> masks, colors;
};

class QuadsShader : public QSGMaterialShader
{
public:
    QuadsShader()
    {
        setShaderFileName(VertexStage, QStringLiteral(":/grassfield/terminal/glyph.vert.qsb"));
        setShaderFileName(FragmentStage, QStringLiteral(":/grassfield/terminal/glyph.frag.qsb"));
    }
    bool updateUniformData(RenderState &state, QSGMaterial *next, QSGMaterial *) override
    {
        const auto *m = static_cast<const QuadsMaterial *>(next);
        char *data = state.uniformData()->data();
        if (state.isMatrixDirty()) {
            const QMatrix4x4 matrix = state.combinedMatrix();
            std::memcpy(data, matrix.constData(), 64);
        }
        const QSizeF masks = m->masks->textureSize(), colors = m->colors->textureSize();
        const float rest[] = {float(masks.width()), float(masks.height()), float(colors.width()), float(colors.height()), state.opacity()};
        const bool changed = state.isMatrixDirty() || std::memcmp(data + 64, rest, sizeof rest) != 0; // the atlas may have grown for another pane
        std::memcpy(data + 64, rest, sizeof rest);
        return changed;
    }
    void updateSampledImage(RenderState &state, int binding, QSGTexture **texture, QSGMaterial *next, QSGMaterial *) override
    {
        const auto *m = static_cast<const QuadsMaterial *>(next);
        AtlasTexture *t = binding == 1 ? m->masks.get() : m->colors.get();
        t->commitTextureOperations(state.rhi(), state.resourceUpdateBatch());
        *texture = t;
    }
};

QSGMaterialShader *QuadsMaterial::createShader(QSGRendererInterface::RenderMode) const
{
    return new QuadsShader;
}

} // namespace

class QuadsNode : public QSGGeometryNode
{
public:
    QuadsNode()
    {
        auto *g = new QSGGeometry(attributes(), 0, 0, QSGGeometry::UnsignedIntType);
        g->setDrawingMode(QSGGeometry::DrawTriangles);
        setGeometry(g);
        setMaterial(&m_material);
        setFlag(OwnsGeometry);
    }
    void set(const std::vector<Row> &rows, std::vector<Quad> Row::*part, const Glyphs &glyphs, const std::shared_ptr<AtlasTexture> &masks, const std::shared_ptr<AtlasTexture> &colors)
    {
        m_material.masks = masks;
        m_material.colors = colors;
        size_t count = 0;
        for (const Row &r : rows)
            count += (r.*part).size();
        QSGGeometry *g = geometry();
        g->allocate(int(count * 4), int(count * 6));
        auto *v = static_cast<Vertex *>(g->vertexData());
        quint32 *index = g->indexDataAsUInt(), at = 0;
        for (const Row &r : rows) {
            for (const Quad &q : r.*part) {
                float u0 = kPlain, v0 = 0, u1 = kPlain, v1 = 0;
                if (glyphs.has(q.glyph)) {
                    const Glyph &glyph = glyphs.glyph(q.glyph);
                    u0 = float(glyph.source.x()) + (glyph.color ? kColors : 0);
                    v0 = float(glyph.source.y());
                    u1 = u0 + float(glyph.source.width());
                    v1 = v0 + float(glyph.source.height());
                }
                const uchar red = uchar(qRed(q.color)), green = uchar(qGreen(q.color)), blue = uchar(qBlue(q.color)), alpha = uchar(qAlpha(q.color));
                *v++ = {q.x, q.y, u0, v0, red, green, blue, alpha};
                *v++ = {q.x + q.w, q.y, u1, v0, red, green, blue, alpha};
                *v++ = {q.x, q.y + q.h, u0, v1, red, green, blue, alpha};
                *v++ = {q.x + q.w, q.y + q.h, u1, v1, red, green, blue, alpha};
                for (const quint32 corner : {0u, 1u, 2u, 1u, 3u, 2u})
                    *index++ = at + corner;
                at += 4;
            }
        }
        markDirty(DirtyGeometry | DirtyMaterial);
    }

private:
    QuadsMaterial m_material;
};

// --- the pane

GridNode::GridNode(QQuickWindow *window, bool software)
    : m_window(window)
    , m_software(software)
{
    // Transform nodes, though they move nothing: Qt's software renderer forgets where a node is when it comes later under a plain one.
    for (QSGNode **n : {&m_underGrounds, &m_grounds, &m_underText, &m_marks, &m_overText}) {
        *n = new QSGTransformNode;
        appendChildNode(*n);
    }
}

GridNode::~GridNode()
{
    for (const Picture &p : std::as_const(m_pictures))
        delete p.texture;
}

void GridNode::place(QPointF origin, double devicePixelRatio)
{
    QMatrix4x4 m;
    m.scale(float(1 / devicePixelRatio));
    m.translate(float(origin.x()), float(origin.y()));
    if (m != matrix())
        setMatrix(m);
}

void GridNode::setRows(const std::vector<Row> &rows, const std::shared_ptr<Glyphs> &glyphs)
{
    if (m_software) {
        // No shaders: the same rectangles, painted by the processor.
        float right = 1, bottom = 1, top = 0;
        for (const Row &r : rows) {
            for (const auto *quads : {&r.grounds, &r.marks}) {
                for (const Quad &q : *quads) {
                    right = qMax(right, q.x + q.w);
                    bottom = qMax(bottom, q.y + q.h);
                    top = qMin(top, q.y);
                }
            }
        }
        QImage image(qRound(right), qRound(bottom - top), QImage::Format_ARGB32_Premultiplied);
        image.fill(Qt::transparent);
        composeGrid(&image, rows, qRound(-top), *glyphs);
        auto *node = static_cast<QSGImageNode *>(m_marks->firstChild());
        if (!node) {
            node = m_window->createImageNode();
            node->setOwnsTexture(true);
            m_marks->appendChildNode(node);
        }
        node->setTexture(m_window->createTextureFromImage(image));
        node->setRect(QRectF(0, top, image.width(), image.height()));
        return;
    }
    if (m_glyphs.lock() != glyphs || !m_masks) {
        m_glyphs = glyphs;
        m_masks = AtlasTexture::of(m_window, glyphs.get(), false);
        m_colors = AtlasTexture::of(m_window, glyphs.get(), true);
    }
    m_masks->take(*glyphs);
    m_colors->take(*glyphs);
    if (!m_quads[0]) {
        m_grounds->appendChildNode(m_quads[0] = new QuadsNode);
        m_marks->appendChildNode(m_quads[1] = new QuadsNode);
    }
    m_quads[0]->set(rows, &Row::grounds, *glyphs, m_masks, m_colors);
    m_quads[1]->set(rows, &Row::marks, *glyphs, m_masks, m_colors);
}

bool GridNode::hasImage(quint32 id, quint64 generation) const
{
    const auto it = m_pictures.constFind(id);
    return it != m_pictures.constEnd() && it->generation == generation;
}

void GridNode::setImages(const QList<PlacedImage> &images, const QHash<quint32, QImage> &pixels)
{
    for (QSGNode *parent : {m_underGrounds, m_underText, m_overText}) {
        while (QSGNode *child = parent->firstChild()) {
            parent->removeChildNode(child);
            delete child;
        }
    }
    QHash<quint32, Picture> kept;
    QList<PlacedImage> ordered = images;
    std::stable_sort(ordered.begin(), ordered.end(), [](const PlacedImage &a, const PlacedImage &b) { return a.z < b.z; });
    for (const PlacedImage &i : std::as_const(ordered)) {
        if (!kept.contains(i.id)) {
            Picture p = m_pictures.take(i.id);
            if (const auto fresh = pixels.constFind(i.id); fresh != pixels.constEnd() && !fresh->isNull()) {
                delete p.texture;
                p = {i.generation, m_window->createTextureFromImage(*fresh)};
            }
            if (!p.texture)
                continue;
            p.texture->setFiltering(QSGTexture::Linear);
            kept.insert(i.id, p);
        }
        QSGImageNode *node = m_window->createImageNode();
        node->setTexture(kept.value(i.id).texture);
        node->setFiltering(QSGTexture::Linear);
        node->setRect(i.target);
        node->setSourceRect(i.source);
        (i.layer == GHOSTTY_IMAGE_LAYER_ABOVE_TEXT ? m_overText : i.layer == GHOSTTY_IMAGE_LAYER_BELOW_TEXT ? m_underText : m_underGrounds)->appendChildNode(node);
    }
    for (const Picture &p : std::as_const(m_pictures))
        delete p.texture;
    m_pictures = kept;
}

} // namespace terminal
