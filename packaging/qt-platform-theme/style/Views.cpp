// Lists, trees and tables (SidebarRow.qml, apps/files/qml/FileList.qml), their headers, frames and group boxes; ADR-0129.
#include "GrassfieldStyle.hpp"
#include "Places.hpp"

#include <QtWidgets/QAbstractItemView>
#include <QtWidgets/QAbstractScrollArea>
#include <QtWidgets/QFrame>
#include <QtWidgets/QTableView>

namespace grassfield::qtstyle {

namespace {

// The round ends of a row's cell: the first and the last one have the plate's corners. In a table with a grid, or whose cells are chosen one by one,
// a cell has square ones.
int endsOf(const QStyleOptionViewItem *o, const QWidget *w, bool branch)
{
    const bool mirrored = o->direction == Qt::RightToLeft;
    const int start = mirrored ? Finish : Start, finish = mirrored ? Start : Finish;
    if (branch)
        return start;
    if (const auto *table = qobject_cast<const QTableView *>(w); table != nullptr && (table->showGrid() || table->selectionBehavior() != QAbstractItemView::SelectRows))
        return NoEnd;
    int ends = NoEnd;
    switch (o->viewItemPosition) {
    case QStyleOptionViewItem::Beginning: ends = start; break;
    case QStyleOptionViewItem::End: ends = finish; break;
    case QStyleOptionViewItem::OnlyOne: ends = BothEnds; break;
    case QStyleOptionViewItem::Middle: break;
    case QStyleOptionViewItem::Invalid: ends = BothEnds; break;
    }
    // The branches before the first cell have the corner.
    return o->features.testFlag(QStyleOptionViewItem::IsDecoratedRootColumn) ? ends & ~start : ends;
}

} // namespace

void GrassfieldStyle::drawRow(const QStyleOptionViewItem *o, QPainter *p, const QWidget *w, bool branch) const
{
    const Inks k = inksOf(o);
    const Brush brush(p);
    const QRectF r = Grid(p).sides(o->rect);
    const int ends = endsOf(o, w, branch);
    const bool selected = o->state.testFlag(State_Selected) && o->showDecorationSelected;
    if (o->features.testFlag(QStyleOptionViewItem::Alternate) && !selected)
        plate(p, r, tokens::radiusRow, o->palette.brush(QPalette::Active, QPalette::AlternateBase), ends, false);
    // The room of the branches is a part of the row: its plate and the pointer's ink begin there.
    if (branch && selected)
        plate(p, r, tokens::radiusRow, o->state.testFlag(State_Active) ? k.selection : k.inactiveSelection, ends, false);
    else if (branch && o->state.testFlag(State_Enabled) && o->state.testFlag(State_MouseOver))
        plate(p, r, tokens::radiusRow, k.hover, ends, false);
}

void GrassfieldStyle::drawItem(const QStyleOptionViewItem *o, QPainter *p, const QWidget *w) const
{
    const Inks k = inksOf(o);
    const Brush brush(p);
    const int ends = endsOf(o, w, false);
    const bool selected = o->state.testFlag(State_Selected);
    // A view that chooses words, not rows, has its plate behind the words.
    const QRect place = o->showDecorationSelected || !selected ? o->rect : proxy()->subElementRect(SE_ItemViewItemText, o, w);
    const QRectF r = Grid(p).sides(place);
    if (o->backgroundBrush.style() != Qt::NoBrush && !(selected && o->showDecorationSelected)) {
        p->save();
        p->setBrushOrigin(o->rect.topLeft());
        p->fillRect(Grid(p).sides(o->rect), o->backgroundBrush);
        p->restore();
    }
    if (selected)
        plate(p, r, tokens::radiusRow, o->state.testFlag(State_Active) ? k.selection : k.inactiveSelection, ends, false);
    else if (o->state.testFlag(State_Enabled) && o->state.testFlag(State_MouseOver))
        plate(p, r, tokens::radiusRow, k.hover, ends, false);
}

void GrassfieldStyle::drawHeader(const QStyleOptionHeader *o, QPainter *p) const
{
    const Inks k = inksOf(o);
    const Brush brush(p);
    const Grid grid(p);
    const QRectF r = grid.sides(o->rect);
    const qreal thin = grid.hairline();
    const bool lying = o->orientation == Qt::Horizontal, mirrored = o->direction == Qt::RightToLeft;
    p->fillRect(r, k.window);
    if (o->state.testFlag(State_Enabled) && (o->state & (State_Sunken | State_MouseOver)))
        p->fillRect(r, o->state.testFlag(State_Sunken) ? k.pressed : k.hover);
    // The line between the header and the rows, and a short one between two columns.
    if (lying) {
        p->fillRect(QRectF(r.x(), r.bottom() - thin, r.width(), thin), k.separator);
        if (o->position != QStyleOptionHeader::End && o->position != QStyleOptionHeader::OnlyOneSection)
            p->fillRect(grid.box({mirrored ? r.x() : r.right() - thin, r.y() + (r.height() - tokens::dividerHeight) / 2, thin, tokens::dividerHeight}), k.separator);
    } else {
        p->fillRect(QRectF(mirrored ? r.x() : r.right() - thin, r.y(), thin, r.height()), k.separator);
    }
}

void GrassfieldStyle::drawFrame(const QStyleOption *o, QPainter *p, const QWidget *w) const
{
    const Inks k = inksOf(o);
    // A frame an application draws on a widget of its own (Dolphin, round its floating status text) says nothing of its state.
    const bool whole = qobject_cast<const QFrame *>(w) != nullptr;
    const Brush brush(p, !whole || o->state.testFlag(State_Enabled));
    const Grid grid(p);
    const QRectF r = grid.sides(o->rect);
    if (whole && isPane(w)) {
        // A view that fills the window from side to side: a line under what is above it, no box.
        if (w->mapTo(w->window(), QPoint()).y() > 0)
            p->fillRect(QRectF(r.x(), r.y(), r.width(), grid.hairline()), k.separator);
        return;
    }
    // The ground of a view goes to its edge, under the corners its square viewport leaves.
    if (const auto *area = qobject_cast<const QAbstractScrollArea *>(w); area != nullptr && area->viewport() != nullptr && area->viewport()->autoFillBackground())
        plate(p, r, tokens::radiusControl, area->viewport()->palette().brush(QPalette::Active, area->viewport()->backgroundRole()));
    edge(p, r, tokens::radiusControl, grid.stroke(tokens::borderWidth), k.edge);
}

void GrassfieldStyle::drawGroupTitle(const QStyleOptionComplex *option, QPainter *p, const QWidget *w) const
{
    const auto *o = qstyleoption_cast<const QStyleOptionGroupBox *>(option);
    const Inks k = inksOf(o);
    const QRect room = proxy()->subControlRect(CC_GroupBox, o, SC_GroupBoxLabel, w);
    const Brush brush(p, o->state.testFlag(State_Enabled));
    p->setFont(titleFont(p->font()));
    p->setPen(o->textColor.isValid() && o->textColor != o->palette.color(QPalette::WindowText) ? o->textColor : k.text);
    const int mnemonic = proxy()->styleHint(SH_UnderlineShortcut, o, w) ? Qt::TextShowMnemonic : Qt::TextHideMnemonic;
    p->drawText(room, int(Qt::AlignCenter) | Qt::TextSingleLine | mnemonic, o->text);
}

} // namespace grassfield::qtstyle
