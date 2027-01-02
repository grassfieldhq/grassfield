// Sliders (Slider.qml), progress bars (HorizonProgress.qml) and scroll bars (ScrollBar.qml); ADR-0129.
#include "GrassfieldStyle.hpp"

#include <QtCore/QCoreApplication>
#include <QtCore/QEasingCurve>
#include <QtCore/QLineF>
#include <QtCore/QTimerEvent>
#include <QtCore/QtMath>
#include <QtWidgets/QWidget>

#include <algorithm>

namespace grassfield::qtstyle {

namespace {

// A frame of 60 a second: the passage of a wait.
constexpr int kFrameMs = 16;
// How many frames a wait may miss (a busy application) before its bar is taken for one that has an end.
constexpr int kUnpaintedFrames = 60;

bool horizontal(const QStyleOptionSlider *o)
{
    return o->orientation == Qt::Horizontal;
}

// A rectangle by its place along the control and across it.
QRect along(bool lying, const QRect &r, int from, int length, int across, int thickness)
{
    return lying ? QRect(r.x() + from, r.y() + across, length, thickness) : QRect(r.x() + across, r.y() + from, thickness, length);
}

// A dial is a slider bent round: the circle its line is on, and how far along it a value is, in degrees from the right, as QPainter counts them.
// Where its ends are is Qt's (qstylehelper.cpp): its mouse goes by the same places.
struct Round {
    QPointF centre;
    qreal knob;
    qreal radius;
    qreal first;
    qreal sweep;

    explicit Round(const QStyleOptionSlider *o)
    {
        const qreal side = qMin(o->rect.width(), o->rect.height());
        centre = QRectF(o->rect).center();
        knob = qMin<qreal>(tokens::knobHeight, side / 2);
        radius = (side - knob - 2 * tokens::borderWidth) / 2;
        first = o->dialWrapping ? 270 : 240;
        sweep = o->dialWrapping ? -360 : -300;
    }
    QRectF line() const { return {centre.x() - radius, centre.y() - radius, 2 * radius, 2 * radius}; }
    QPointF at(qreal part, qreal from) const { return QLineF::fromPolar(from, first + part * sweep).translated(centre).p2(); }
    static qreal part(const QStyleOptionSlider *o)
    {
        const qreal range = qreal(o->maximum) - o->minimum;
        return range <= 0 ? 0 : (o->upsideDown ? qreal(o->sliderPosition) - o->minimum : qreal(o->maximum) - o->sliderPosition) / range;
    }
};

} // namespace

QRect GrassfieldStyle::sliderPart(const QStyleOptionSlider *o, SubControl part) const
{
    if (part != SC_SliderHandle)
        return o->rect;
    const bool lying = horizontal(o);
    const int length = lying ? o->rect.width() : o->rect.height(), across = lying ? o->rect.height() : o->rect.width();
    const int at = sliderPositionFromValue(o->minimum, o->maximum, o->sliderPosition, qMax(0, length - tokens::knobWidth), o->upsideDown);
    return along(lying, o->rect, at, tokens::knobWidth, (across - tokens::knobHeight) / 2, tokens::knobHeight);
}

void GrassfieldStyle::drawSlider(const QStyleOptionSlider *o, QPainter *p, const QWidget *w) const
{
    const Inks k = inksOf(o);
    const bool enabled = o->state.testFlag(State_Enabled), active = o->state.testFlag(State_Active), lying = horizontal(o);
    const QRect handle = proxy()->subControlRect(CC_Slider, o, SC_SliderHandle, w);
    const QRectF all = o->rect;
    const Brush brush(p);
    const Grid grid(p);
    const qreal thick = grid.stroke(tokens::lineThickness);
    const QPointF middle = QRectF(handle).center(); // the line goes through the knob, whatever the height
    if (o->subControls.testFlag(SC_SliderGroove)) {
        const QRectF line = lying ? QRectF(all.x(), middle.y() - thick / 2, all.width(), thick) : QRectF(middle.x() - thick / 2, all.y(), thick, all.height());
        const QRectF r = grid.box(line);
        plate(p, r, thick / 2, k.track);
        // From the start to the middle of the knob.
        QRectF fill = r;
        if (lying)
            o->upsideDown ? fill.setLeft(grid.sides({middle, all.bottomRight()}).left()) : fill.setRight(grid.sides({all.topLeft(), middle}).right());
        else
            o->upsideDown ? fill.setTop(grid.sides({middle, all.bottomRight()}).top()) : fill.setBottom(grid.sides({all.topLeft(), middle}).bottom());
        const Brush dimmed(p, enabled);
        if (o->sliderPosition != o->minimum)
            plate(p, fill, thick / 2, active ? k.line : k.inactive);
    }
    if (o->subControls.testFlag(SC_SliderTickmarks) && o->tickPosition != QSlider::NoTicks) {
        const Brush dimmed(p, enabled);
        const int step = qMax(1, o->tickInterval > 0 ? o->tickInterval : o->pageStep);
        const int room = (lying ? o->rect.width() : o->rect.height()) - tokens::knobWidth;
        const qreal size = grid.stroke(tokens::stopSize), from = tokens::knobWidth / 2.0;
        // No more stops than places for them.
        if (room > 0 && (qint64(o->maximum) - o->minimum) / step <= room / (2 * tokens::stopSize)) {
            for (qint64 v = o->minimum; v <= o->maximum; v += step) {
                const qreal at = from + sliderPositionFromValue(o->minimum, o->maximum, int(v), room, o->upsideDown);
                for (const int side : {-1, 1}) {
                    if (!(o->tickPosition & (side < 0 ? QSlider::TicksAbove : QSlider::TicksBelow)))
                        continue;
                    const qreal off = side * tokens::stopOffset;
                    const QPointF c = lying ? QPointF(all.x() + at, middle.y() + off) : QPointF(middle.x() + off, all.y() + at);
                    plate(p, grid.box({c.x() - size / 2, c.y() - size / 2, size, size}), size / 2, k.stop);
                }
            }
        }
    }
    if (!o->subControls.testFlag(SC_SliderHandle))
        return;
    drawKnob(o, p, grid.box(handle), SC_SliderHandle, w);
}

// Called with the brush of the control it is on.
void GrassfieldStyle::drawKnob(const QStyleOptionSlider *o, QPainter *p, const QRectF &knob, SubControl part, const QWidget *w) const
{
    const Inks k = inksOf(o);
    const Grid grid(p);
    const bool enabled = o->state.testFlag(State_Enabled);
    const qreal radius = qMin(knob.width(), knob.height()) / 2;
    const bool down = enabled && o->state.testFlag(State_Sunken);
    softShadow(p, knob, radius, k.shadow);
    plate(p, knob, radius, down ? k.knobPressed : k.knob);
    if (enabled && !down && o->state.testFlag(State_MouseOver) && o->activeSubControls.testFlag(part))
        plate(p, knob, radius, Inks::at(k.shadow, tokens::hoverOpacity / tokens::knobShadowOpacity));
    edge(p, knob, radius, k.contrast ? grid.stroke(tokens::borderWidth) : grid.hairline(), k.knobEdge);
    if (w == nullptr && keyboardHere(o))
        innerRing(p, knob, radius, k.ring);
}

QRect GrassfieldStyle::dialKnob(const QStyleOptionSlider *o) const
{
    const Round round(o);
    const QPointF c = round.at(Round::part(o), round.radius);
    return QRectF(c.x() - round.knob / 2, c.y() - round.knob / 2, round.knob, round.knob).toRect();
}

void GrassfieldStyle::drawDial(const QStyleOptionSlider *o, QPainter *p, const QWidget *w) const
{
    const Inks k = inksOf(o);
    const bool enabled = o->state.testFlag(State_Enabled), active = o->state.testFlag(State_Active);
    const Round round(o);
    if (round.radius <= 0)
        return;
    const Brush brush(p);
    const Grid grid(p);
    const qreal part = Round::part(o), thick = grid.stroke(tokens::lineThickness);
    // QPainter's arcs are in sixteenths of a degree.
    const auto arc = [&](const QColor &ink, qreal from, qreal length) {
        p->setBrush(Qt::NoBrush);
        p->setPen(QPen(ink, thick, Qt::SolidLine, Qt::RoundCap));
        p->drawArc(round.line(), qRound((round.first + from * round.sweep) * 16), qRound(length * round.sweep * 16));
        p->setPen(Qt::NoPen);
    };
    arc(k.track, 0, 1);
    {
        const Brush dimmed(p, enabled);
        const qreal from = o->upsideDown ? 0 : part, length = o->upsideDown ? part : 1 - part;
        if (length > 0)
            arc(active ? k.line : k.inactive, from, length);
        const qint64 range = qint64(o->maximum) - o->minimum;
        const qreal size = grid.stroke(tokens::stopSize), inside = round.radius - tokens::stopOffset;
        const qreal room = inside * qDegreesToRadians(-round.sweep);
        if (o->subControls.testFlag(SC_DialTickmarks) && o->tickInterval > 0 && range / o->tickInterval <= room / (2 * tokens::stopSize)) {
            for (qint64 v = 0; v <= range; v += o->tickInterval) {
                const QPointF c = round.at(qreal(v) / qMax<qint64>(1, range), inside);
                plate(p, {c.x() - size / 2, c.y() - size / 2, size, size}, size / 2, k.stop);
            }
        }
    }
    drawKnob(o, p, grid.box(dialKnob(o)), SC_DialHandle, w);
}

QRect GrassfieldStyle::scrollBarPart(const QStyleOptionSlider *o, SubControl part) const
{
    const bool lying = horizontal(o);
    const int length = lying ? o->rect.width() : o->rect.height(), across = lying ? o->rect.height() : o->rect.width();
    const int room = qMax(0, length - 2 * tokens::thumbInset);
    const qint64 range = qint64(o->maximum) - o->minimum;
    int size = room;
    if (range > 0)
        size = qBound(qMin(tokens::thumbMinLength, room), int(qint64(o->pageStep) * room / (range + o->pageStep)), room);
    const int at = tokens::thumbInset + sliderPositionFromValue(o->minimum, o->maximum, o->sliderPosition, room - size, o->upsideDown);
    switch (part) {
    case SC_ScrollBarSlider: return along(lying, o->rect, at, size, 0, across);
    case SC_ScrollBarGroove: return along(lying, o->rect, tokens::thumbInset, room, 0, across);
    case SC_ScrollBarSubPage: return along(lying, o->rect, 0, at, 0, across);
    case SC_ScrollBarAddPage: return along(lying, o->rect, at + size, qMax(0, length - at - size), 0, across);
    default: return {}; // no arrows
    }
}

void GrassfieldStyle::drawScrollBar(const QStyleOptionSlider *o, QPainter *p) const
{
    // Nothing to scroll, no thumb.
    if (o->maximum <= o->minimum || !o->subControls.testFlag(SC_ScrollBarSlider))
        return;
    const Inks k = inksOf(o);
    const Brush brush(p);
    const bool lying = horizontal(o), down = o->state.testFlag(State_Sunken) && o->activeSubControls.testFlag(SC_ScrollBarSlider);
    const QRect thumb = visualRect(o->direction, o->rect, scrollBarPart(o, SC_ScrollBarSlider)); // where subControlRect says it is
    const QRectF r = Grid(p).centred(thumb, lying ? QSizeF(thumb.width(), tokens::thumbWidth) : QSizeF(tokens::thumbWidth, thumb.height()));
    plate(p, r, qMin(r.width(), r.height()) / 2, down ? k.thumbPressed : k.thumb);
}

QRect GrassfieldStyle::progressPart(const QStyleOptionProgressBar *o, bool label) const
{
    // The text beside the line, never on it: the line is 2 px high.
    const bool wait = o->minimum == 0 && o->maximum == 0;
    int room = 0;
    if (o->textVisible && !o->text.isEmpty() && o->state.testFlag(State_Horizontal) && !wait) {
        // The room of the longest number a percentage has, so the line's end stays where it is while it fills.
        const int text = o->fontMetrics.horizontalAdvance(o->text), all = o->fontMetrics.horizontalAdvance(QStringLiteral("100%"));
        room = qMin(tokens::pad + qMax(text, all), qMax(0, o->rect.width() - tokens::thumbMinLength));
    }
    if (label)
        return room == 0 ? QRect() : visualRect(o->direction, o->rect, {o->rect.right() + 1 - room + tokens::pad, o->rect.y(), room - tokens::pad, o->rect.height()});
    return visualRect(o->direction, o->rect, o->rect.adjusted(0, 0, -room, 0));
}

void GrassfieldStyle::drawProgress(const QStyleOptionProgressBar *o, QPainter *p, const QWidget *w) const
{
    const Inks k = inksOf(o);
    const bool lying = o->state.testFlag(State_Horizontal), wait = o->minimum == 0 && o->maximum == 0;
    const QRectF all = progressPart(o, false);
    const Brush brush(p, o->state.testFlag(State_Enabled));
    const Grid grid(p);
    const qreal thick = grid.stroke(tokens::lineThickness);
    const QRectF line = grid.box(lying ? QRectF(all.x(), all.y() + (all.height() - thick) / 2, all.width(), thick) : QRectF(all.x() + (all.width() - thick) / 2, all.y(), thick, all.height()));
    plate(p, line, thick / 2, k.track);

    const qreal length = lying ? line.width() : line.height();
    // From the left, or from the bottom; the other way for a bar that is mirrored.
    const bool backwards = lying ? (o->direction == Qt::RightToLeft) != o->invertedAppearance : !o->invertedAppearance;
    const auto part = [&](qreal from, qreal size) {
        const qreal at = backwards ? length - from - size : from;
        return lying ? QRectF(line.x() + at, line.y(), size, line.height()) : QRectF(line.x(), line.y() + at, line.width(), size);
    };
    if (wait && !reduceMotion()) {
        followWait(o->styleObject != nullptr ? o->styleObject : const_cast<QWidget *>(w));
        static const QEasingCurve curve = [] {
            QEasingCurve c(QEasingCurve::BezierSpline);
            c.addCubicBezierSegment({tokens::curveStandard[0], tokens::curveStandard[1]}, {tokens::curveStandard[2], tokens::curveStandard[3]}, {1, 1});
            return c;
        }();
        const qreal passage = tokens::sweepFraction * length;
        const qreal done = curve.valueForProgress(qreal(m_waitClock.isValid() ? m_waitClock.elapsed() % tokens::sweepDuration : 0) / tokens::sweepDuration);
        p->save();
        p->setClipRect(line, Qt::IntersectClip);
        plate(p, part(-passage + done * (length + passage), passage), thick / 2, k.line);
        p->restore();
    } else {
        const qint64 range = qint64(o->maximum) - o->minimum;
        const qreal share = wait ? 1 : range <= 0 ? 0 : qBound(0.0, double(qint64(o->progress) - o->minimum) / double(range), 1.0);
        if (share > 0)
            plate(p, part(0, qMax(thick, grid.length(share * length))), thick / 2, k.line);
    }
    if (const QRect text = progressPart(o, true); !text.isEmpty()) {
        p->setPen(k.text);
        p->drawText(text, int(visualAlignment(o->direction, Qt::AlignRight | Qt::AlignVCenter)) | Qt::TextSingleLine, o->fontMetrics.elidedText(o->text, Qt::ElideRight, text.width()));
    }
}

void GrassfieldStyle::followWait(QObject *bar) const
{
    if (bar == nullptr)
        return;
    const auto known = std::find_if(m_waiting.begin(), m_waiting.end(), [bar](const Wait &wait) { return wait.bar == bar; });
    if (known != m_waiting.end())
        known->unpainted = 0;
    else
        m_waiting.append({bar, 0});
    if (!m_waitTimer.isActive()) {
        m_waitClock.start();
        m_waitTimer.start(kFrameMs, const_cast<GrassfieldStyle *>(this));
    }
}

void GrassfieldStyle::timerEvent(QTimerEvent *event)
{
    if (event->timerId() != m_waitTimer.timerId()) {
        QProxyStyle::timerEvent(event);
        return;
    }
    // A bar says by painting itself that it still waits (followWait). One that is gone or hidden, or that has painted no wait for a while (it has an end
    // now), is not asked again; with the last one the timer stops.
    m_waiting.removeIf([](const Wait &wait) {
        if (wait.bar.isNull() || ++wait.unpainted > kUnpaintedFrames)
            return true;
        QEvent update(QEvent::StyleAnimationUpdate);
        update.setAccepted(false);
        QCoreApplication::sendEvent(wait.bar, &update);
        return !update.isAccepted();
    });
    if (m_waiting.isEmpty())
        m_waitTimer.stop();
}

} // namespace grassfield::qtstyle
