#pragma once

// What every control is drawn with (ADR-0129): whole device pixels (ADR-0073, as ui/Grassfield/Ui/PixelGrid.js), plates, edges, lines and the symbols.
#include "QtStyleTokens.hpp"

#include <QtCore/QRectF>
#include <QtGui/QColor>
#include <QtGui/QPainter>
#include <QtGui/QPainterPath>

namespace grassfield::qtstyle {

// The device pixels of a painter: at 1.25 a side at 12.5 is a blur, and a line of 1 px two half lines.
class Grid {
public:
    explicit Grid(const QPainter *p);

    // A thickness in whole device pixels, one at least.
    qreal stroke(qreal thickness) const;
    // The thinnest line a surface has: one device pixel.
    qreal hairline() const { return 1 / m_sx; }
    // A length in whole device pixels.
    qreal length(qreal v) const;
    // What stands inside a control (a line, a knob): its corner on a pixel, and the same size in every control.
    QRectF box(const QRectF &r) const;
    // A control's own rectangle, each of its sides on a pixel: where Qt clips its widget, and its neighbour begins.
    QRectF sides(const QRectF &r) const;
    // A square or a bar in the middle of `outer`, its size kept or one device pixel less, so that the room is the same on both sides.
    QRectF centred(const QRectF &outer, const QSizeF &size) const;

private:
    bool m_on = true;
    qreal m_sx = 1;
    qreal m_sy = 1;
    qreal m_dx = 0;
    qreal m_dy = 0;
};

// The painter's state, given back at the end: smooth edges, and dimmed as a whole for a control that is disabled.
class Brush {
public:
    Brush(QPainter *p, bool enabled = true);
    ~Brush();
    Brush(const Brush &) = delete;
    Brush &operator=(const Brush &) = delete;

private:
    QPainter *m_painter;
};

enum class Mark { Check, Dash, Down, Up, Left, Right, UpDown, Close, Square };

void plate(QPainter *p, const QRectF &r, qreal radius, const QBrush &fill);
// A plate whose corners of one side only are round: a row's ends, a track's.
enum Ends { NoEnd = 0, Start = 1, Finish = 2, BothEnds = 3 };
void plate(QPainter *p, const QRectF &r, qreal radius, const QBrush &fill, int ends, bool upright);
// A line `width` thick inside the sides of `r`.
void edge(QPainter *p, const QRectF &r, qreal radius, qreal width, const QColor &ink);
// The one keyboard focus ring (R-8.3): outside `shape` at its gap, or, where there is no room for it, inside.
void ring(QPainter *p, const QRectF &shape, qreal radius, const QColor &ink);
void innerRing(QPainter *p, const QRectF &shape, qreal radius, const QColor &ink);
// How far a ring is outside the shape, in whole logical pixels.
int ringRoom();
// A symbol in the middle of `r`, `size` high.
void mark(QPainter *p, const QRectF &r, qreal size, Mark which, const QColor &ink);
// The soft shadow under a knob or a pill.
void softShadow(QPainter *p, const QRectF &r, qreal radius, const QColor &ink);

} // namespace grassfield::qtstyle
