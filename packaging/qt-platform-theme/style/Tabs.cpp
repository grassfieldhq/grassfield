// Tabs (ADR-0129): a pill in a track, as SegmentedControl.qml; the tabs of documents (documentMode) as Files' (apps/files/qml/TabBar.qml), in capsules.
#include "GrassfieldStyle.hpp"

#include <QtWidgets/QTabBar>

namespace grassfield::qtstyle {

namespace {

bool upright(const QStyleOptionTab *o)
{
    return o->shape == QTabBar::RoundedWest || o->shape == QTabBar::RoundedEast || o->shape == QTabBar::TriangularWest || o->shape == QTabBar::TriangularEast;
}

} // namespace

void GrassfieldStyle::drawTab(const QStyleOptionTab *o, QPainter *p) const
{
    const Inks k = inksOf(o);
    const bool selected = o->state.testFlag(State_Selected), enabled = o->state.testFlag(State_Enabled), document = o->documentMode;
    const Brush brush(p);
    const Grid grid(p);
    const QRectF r = grid.sides(o->rect);
    const qreal radius = document ? qMin(r.width(), r.height()) / 2 : tokens::radiusControl;
    // Each tab draws its part of the track; the first and the last one have its ends.
    int ends = NoEnd;
    const bool mirrored = o->direction == Qt::RightToLeft && !upright(o);
    if (o->position == QStyleOptionTab::Beginning || o->position == QStyleOptionTab::OnlyOneTab)
        ends |= mirrored ? Finish : Start;
    if (o->position == QStyleOptionTab::End || o->position == QStyleOptionTab::OnlyOneTab)
        ends |= mirrored ? Start : Finish;
    const QColor track = document ? k.tabTrack : k.fill;
    plate(p, r, radius, track, ends, upright(o));
    if (k.contrast) {
        // The track's edge, without a line between two tabs.
        p->save();
        p->setClipRect(r, Qt::IntersectClip);
        const qreal start = ends & Start ? 0 : -2 * radius, finish = ends & Finish ? 0 : 2 * radius;
        edge(p, upright(o) ? r.adjusted(0, start, 0, finish) : r.adjusted(start, 0, finish, 0), radius, grid.stroke(tokens::borderWidth), k.edge);
        p->restore();
    }

    const qreal in = grid.length(tokens::segmentInset);
    const QRectF pill = r.adjusted(in, in, -in, -in);
    if (selected) {
        const Brush dimmed(p, enabled);
        if (!k.dark && !document)
            softShadow(p, pill, radius - in, k.shadow);
        plate(p, pill, radius - in, document ? k.tabPill : k.dark ? k.fill : k.window);
        if (!document || k.contrast)
            edge(p, pill, radius - in, grid.stroke(tokens::borderWidth), k.contrast ? k.edge : k.separator);
    } else if (enabled && (o->state & (State_MouseOver | State_Sunken))) {
        plate(p, pill, radius - in, o->state.testFlag(State_Sunken) ? k.pressed : k.hover);
    }
}

void GrassfieldStyle::drawTabLabel(const QStyleOptionTab *o, QPainter *p, const QWidget *w) const
{
    const Inks k = inksOf(o);
    QStyleOptionTab label = undimmed(*o);
    label.state.setFlag(State_HasFocus, false); // the ring is round the pill
    label.palette.setColor(QPalette::WindowText, o->documentMode && !o->state.testFlag(State_Selected) ? k.onTrack : k.text);
    const Brush brush(p, o->state.testFlag(State_Enabled));
    QProxyStyle::drawControl(CE_TabBarTabLabel, &label, p, w);
}

} // namespace grassfield::qtstyle
