// The scene graph's side of a pane (docs/specs/terminal.md): the rows' rectangles in two draws, the grounds then the marks, with the
// images of the Kitty protocol between and around them. Everything here runs on the render thread, with the interface stopped
// while a node is updated.
#pragma once

#include "gridbuilder.h"

#include <QHash>
#include <QImage>
#include <QRectF>
#include <QSGNode>
#include <memory>

class QQuickWindow;
class QSGTexture;

namespace terminal {

class AtlasTexture;
class QuadsNode;

struct PlacedImage {
    quint32 id = 0;
    quint64 generation = 0;
    int layer = 0; // GhosttyImageLayer
    int z = 0;
    QRectF target; // device pixels from the grid's corner
    QRectF source; // the image's own pixels
};

class GridNode : public QSGTransformNode
{
public:
    GridNode(QQuickWindow *window, bool software);
    ~GridNode() override;

    // Device pixels from the item's corner to the grid's, and their size in the item's units.
    void place(QPointF origin, double devicePixelRatio);
    void setRows(const std::vector<Row> &rows, const std::shared_ptr<Glyphs> &glyphs);
    // `pixels` holds the images this node does not have yet; those it no longer shows are let go.
    void setImages(const QList<PlacedImage> &images, const QHash<quint32, QImage> &pixels);
    bool hasImage(quint32 id, quint64 generation) const;

private:
    struct Picture {
        quint64 generation = 0;
        QSGTexture *texture = nullptr;
    };
    QQuickWindow *m_window;
    bool m_software;
    QSGNode *m_underGrounds, *m_grounds, *m_underText, *m_marks, *m_overText;
    QuadsNode *m_quads[2] = {nullptr, nullptr};
    std::shared_ptr<AtlasTexture> m_masks, m_colors;
    std::weak_ptr<Glyphs> m_glyphs;
    QHash<quint32, Picture> m_pictures;
};

} // namespace terminal
