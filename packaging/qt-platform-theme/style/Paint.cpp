#include "Paint.hpp"

#include <QtGui/QTransform>

#include <array>
#include <cmath>
#include <span>

namespace grassfield::qtstyle {

namespace {

// Halves go up, for both signs: two sides a whole number apart stay so.
qreal whole(qreal v)
{
    return std::floor(v + 0.5);
}

QPainterPath outline(std::span<const tokens::Step> steps)
{
    QPainterPath path;
    for (const tokens::Step &s : steps) {
        switch (s.command) {
        case 0: path.moveTo(s.x1, s.y1); break;
        case 1: path.lineTo(s.x1, s.y1); break;
        case 2: path.cubicTo(s.x1, s.y1, s.x2, s.y2, s.x3, s.y3); break;
        default: path.closeSubpath(); break;
        }
    }
    path.setFillRule(Qt::WindingFill);
    return path;
}

// The outline of a symbol in its box. Left and Up are Right and Down turned, as in the apps (the icon `chevron-down` at 180 degrees).
const QPainterPath &outlineOf(Mark which)
{
    static const QPainterPath check = outline(tokens::kCheckmark), dash = outline(tokens::kMinus), down = outline(tokens::kChevronDown),
                              right = outline(tokens::kChevronRight), upDown = outline(tokens::kChevronUpDown);
    static const QTransform half = QTransform::fromTranslate(tokens::kMarkGrid, tokens::kMarkGrid).rotate(180);
    static const QPainterPath up = half.map(down), left = half.map(right);
    switch (which) {
    case Mark::Check: return check;
    case Mark::Dash: return dash;
    case Mark::Up: return up;
    case Mark::Left: return left;
    case Mark::Right: return right;
    case Mark::UpDown: return upDown;
    default: return down;
    }
}

} // namespace

Grid::Grid(const QPainter *p)
{
    const QTransform t = p->deviceTransform();
    m_on = t.type() <= QTransform::TxScale && t.m11() > 0 && t.m22() > 0;
    if (!m_on)
        return;
    m_sx = t.m11();
    m_sy = t.m22();
    m_dx = t.dx();
    m_dy = t.dy();
}

qreal Grid::stroke(qreal thickness) const
{
    return m_on ? qMax<qreal>(1, whole(thickness * m_sx)) / m_sx : thickness;
}

qreal Grid::length(qreal v) const
{
    return m_on ? whole(v * m_sx) / m_sx : v;
}

QRectF Grid::box(const QRectF &r) const
{
    if (!m_on)
        return r;
    return {(whole(r.x() * m_sx + m_dx) - m_dx) / m_sx, (whole(r.y() * m_sy + m_dy) - m_dy) / m_sy, whole(r.width() * m_sx) / m_sx, whole(r.height() * m_sy) / m_sy};
}

QRectF Grid::sides(const QRectF &r) const
{
    if (!m_on)
        return r;
    const auto x = [this](qreal v) { return (whole(v * m_sx + m_dx) - m_dx) / m_sx; };
    const auto y = [this](qreal v) { return (whole(v * m_sy + m_dy) - m_dy) / m_sy; };
    return {QPointF(x(r.left()), y(r.top())), QPointF(x(r.left() + r.width()), y(r.top() + r.height()))};
}

QRectF Grid::centred(const QRectF &outer, const QSizeF &size) const
{
    const QRectF o = box(outer);
    if (!m_on)
        return {o.center() - QPointF(size.width() / 2, size.height() / 2), size};
    const auto fit = [](qreal room, qreal wanted) {
        const qreal got = whole(wanted);
        return std::fmod(whole(room) - got, 2) == 0 ? got : got - 1;
    };
    const qreal w = fit(o.width() * m_sx, size.width() * m_sx), h = fit(o.height() * m_sy, size.height() * m_sy);
    return {o.x() + (whole(o.width() * m_sx) - w) / 2 / m_sx, o.y() + (whole(o.height() * m_sy) - h) / 2 / m_sy, w / m_sx, h / m_sy};
}

Brush::Brush(QPainter *p, bool enabled)
    : m_painter(p)
{
    p->save();
    p->setRenderHint(QPainter::Antialiasing);
    p->setPen(Qt::NoPen);
    p->setBrush(Qt::NoBrush);
    if (!enabled)
        p->setOpacity(p->opacity() * tokens::disabledOpacity);
}

Brush::~Brush()
{
    m_painter->restore();
}

void plate(QPainter *p, const QRectF &r, qreal radius, const QBrush &fill)
{
    if (r.isEmpty() || fill.style() == Qt::NoBrush)
        return;
    const qreal corner = qMin(radius, qMin(r.width(), r.height()) / 2);
    p->setBrush(fill);
    p->drawRoundedRect(r, corner, corner);
}

void plate(QPainter *p, const QRectF &r, qreal radius, const QBrush &fill, int ends, bool upright)
{
    if (ends == BothEnds) {
        plate(p, r, radius, fill);
        return;
    }
    if (ends == NoEnd) {
        p->setBrush(fill);
        p->drawRect(r);
        return;
    }
    // The plate of both ends, longer on the side that stays square and cut there.
    QRectF longer = r;
    if (upright)
        longer.adjust(0, ends == Start ? 0 : -2 * radius, 0, ends == Start ? 2 * radius : 0);
    else
        longer.adjust(ends == Start ? 0 : -2 * radius, 0, ends == Start ? 2 * radius : 0, 0);
    p->save();
    p->setClipRect(r, Qt::IntersectClip);
    plate(p, longer, radius, fill);
    p->restore();
}

void edge(QPainter *p, const QRectF &r, qreal radius, qreal width, const QColor &ink)
{
    if (r.isEmpty() || ink.alpha() == 0)
        return;
    const QRectF inner = r.adjusted(width, width, -width, -width);
    const qreal corner = qMin(radius, qMin(r.width(), r.height()) / 2);
    QPainterPath path;
    path.addRoundedRect(r, corner, corner);
    if (!inner.isEmpty())
        path.addRoundedRect(inner, qMax<qreal>(0, corner - width), qMax<qreal>(0, corner - width));
    p->setBrush(ink);
    p->drawPath(path);
}

void ring(QPainter *p, const QRectF &shape, qreal radius, const QColor &ink)
{
    const Grid grid(p);
    const qreal width = grid.stroke(tokens::focusOutline), out = width + grid.stroke(tokens::focusGap);
    edge(p, shape.adjusted(-out, -out, out, out), radius + out, width, ink);
}

void innerRing(QPainter *p, const QRectF &shape, qreal radius, const QColor &ink)
{
    edge(p, shape, radius, Grid(p).stroke(tokens::focusOutline), ink);
}

int ringRoom()
{
    // A device pixel more: at 1.25 the ring and its gap are 7 device pixels, 5.6 px.
    return tokens::focusOutline + tokens::focusGap + 1;
}

void mark(QPainter *p, const QRectF &r, qreal size, Mark which, const QColor &ink)
{
    const QRectF at = Grid(p).centred(r, {size, size});
    p->save();
    p->setRenderHint(QPainter::Antialiasing);
    if (which == Mark::Close || which == Mark::Square) {
        const qreal span = which == Mark::Close ? tokens::closeSpan : tokens::zoomSpan;
        const QRectF s(at.center() - QPointF(span / 2, span / 2), QSizeF(span, span));
        p->setPen(QPen(ink, tokens::glyphStroke, Qt::SolidLine, Qt::RoundCap));
        p->setBrush(Qt::NoBrush);
        if (which == Mark::Close) {
            p->drawLine(s.topLeft(), s.bottomRight());
            p->drawLine(s.bottomLeft(), s.topRight());
        } else {
            p->drawRoundedRect(s, tokens::zoomRadius, tokens::zoomRadius);
        }
    } else {
        p->setPen(Qt::NoPen);
        p->setBrush(ink);
        p->translate(at.topLeft());
        p->scale(at.width() / tokens::kMarkGrid, at.height() / tokens::kMarkGrid);
        p->drawPath(outlineOf(which));
    }
    p->restore();
}

void softShadow(QPainter *p, const QRectF &r, qreal radius, const QColor &ink)
{
    // The blur as plates laid over each other, each one a device pixel wider: a blurred edge has half of the ink where it was, and less and less
    // until the blur's end.
    const Grid grid(p);
    const int steps = qMax(1, int(std::lround(tokens::knobShadowBlur / grid.hairline())));
    const QRectF under = r.translated(0, tokens::knobShadowOffset);
    const auto held = [steps](int i) { return double(steps - i) * (steps - i) / (2.0 * steps * steps); };
    for (int i = steps; i > 0; --i) {
        const qreal out = i * grid.hairline();
        QColor share = ink;
        share.setAlphaF(float(ink.alphaF() * (held(i - 1) - held(i))));
        plate(p, under.adjusted(-out, -out, out, out), radius + out, share);
    }
}

} // namespace grassfield::qtstyle
