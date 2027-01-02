// Menus and their rows (MenuPopup.qml, MenuItem.qml, MenuSeparator.qml, MenuHeader.qml), the list of a combo box, menu bars; ADR-0129.
#include "GrassfieldStyle.hpp"
#include "Places.hpp"

#include <QtGui/QIcon>
#include <QtWidgets/QApplication>
#include <QtWidgets/QComboBox>
#include <QtWidgets/QMenu>

namespace grassfield::qtstyle {

namespace {

// The size of a row's picture: a menu's own, or the one a combo box is set to.
QSize iconSizeOf(const QWidget *w)
{
    const auto *combo = qobject_cast<const QComboBox *>(w);
    return combo != nullptr ? combo->iconSize() : QSize(tokens::menuIcon, tokens::menuIcon);
}

// Where a row's text begins: after the column of the marks, when the menu has one, and the icons'. A combo box says it has both, always.
struct Columns {
    int icon;
    int text;
};

Columns columnsOf(const QStyleOptionMenuItem *o, const QWidget *w)
{
    const bool icons = qobject_cast<const QComboBox *>(w) != nullptr ? !o->icon.isNull() : o->maxIconWidth > 0;
    const int icon = o->menuHasCheckableItems ? tokens::menuCheckInset : tokens::menuItemPadding;
    return {icon, icon + (icons ? iconSizeOf(w).width() + tokens::pad : 0)};
}

} // namespace

QSize GrassfieldStyle::menuItemSize(const QStyleOptionMenuItem *o, const QSize &size, const QWidget *w) const
{
    if (o->menuItemType == QStyleOptionMenuItem::Separator && o->text.isEmpty())
        return {size.width(), tokens::menuSeparator};
    // The list of a combo box hands the room it has, not its text's size.
    if (qobject_cast<const QComboBox *>(w) != nullptr) {
        const int inside = qMax(o->fontMetrics.height(), o->icon.isNull() ? 0 : iconSizeOf(w).height());
        return {size.width(), qMax(inside + tokens::gap, tokens::menuRow)};
    }
    int width = size.width() + columnsOf(o, w).text + tokens::menuItemPadding;
    if (o->menuItemType == QStyleOptionMenuItem::SubMenu)
        width += tokens::menuShortcutGap + tokens::menuIcon;
    else if (o->text.contains(u'\t'))
        width += tokens::menuShortcutGap;
    if (o->menuItemType == QStyleOptionMenuItem::DefaultItem)
        width += QFontMetrics(titleFont(o->font)).horizontalAdvance(o->text) - QFontMetrics(o->font).horizontalAdvance(o->text);
    return {qMax(width, tokens::menuMinWidth - 2 * tokens::menuPadding), qMax(size.height() + tokens::gap, tokens::menuRow)};
}

void GrassfieldStyle::drawMenuItem(const QStyleOptionMenuItem *o, QPainter *p, const QWidget *w) const
{
    const Inks k = inksOf(o);
    const Grid grid(p);
    const QRect all = o->rect;
    const auto place = [&](int x, int width) { return visualRect(o->direction, all, {all.x() + x, all.y(), width, all.height()}); };
    const int trailing = all.width() - tokens::menuItemPadding;
    const int line = int(visualAlignment(o->direction, Qt::AlignLeft | Qt::AlignVCenter)) | Qt::TextSingleLine;

    if (o->menuItemType == QStyleOptionMenuItem::Separator) {
        if (o->text.isEmpty()) {
            const Brush brush(p);
            const qreal thin = grid.hairline();
            p->fillRect(grid.box(QRectF(place(tokens::menuItemPadding, trailing - tokens::menuItemPadding)).adjusted(0, (all.height() - thin) / 2, 0, -(all.height() - thin) / 2)), k.separator);
            return;
        }
        const Brush brush(p);
        const int start = o->menuHasCheckableItems ? tokens::menuCheckInset : tokens::menuItemPadding;
        p->setFont(captionFont(o->font));
        p->setPen(k.secondary);
        p->drawText(place(start, trailing - start), line, o->text);
        return;
    }

    const bool enabled = o->state.testFlag(State_Enabled), chosen = enabled && o->state.testFlag(State_Selected);
    const QColor ink = chosen ? k.accentText : o->palette.color(QPalette::Active, QPalette::ButtonText);
    if (chosen) {
        const Brush brush(p);
        plate(p, grid.sides(all), tokens::radiusRow, k.accent);
    }
    const Brush brush(p, enabled);
    const Columns columns = columnsOf(o, w);
    if (o->checkType != QStyleOptionMenuItem::NotCheckable && o->checked)
        mark(p, place((tokens::menuCheckInset - tokens::menuIcon) / 2, tokens::menuIcon), tokens::menuIcon, Mark::Check, ink);
    if (!o->icon.isNull()) {
        const QSize icon = iconSizeOf(w);
        const QRect room = place(columns.icon, icon.width()), at(room.x(), room.y() + (room.height() - icon.height()) / 2, icon.width(), icon.height());
        o->icon.paint(p, at, Qt::AlignCenter, chosen ? QIcon::Selected : QIcon::Normal, o->checked ? QIcon::On : QIcon::Off);
    }

    const qsizetype tab = o->text.indexOf(u'\t');
    const QString name = tab < 0 ? o->text : o->text.left(tab), keys = tab < 0 ? QString() : o->text.mid(tab + 1);
    int end = trailing;
    p->setFont(o->menuItemType == QStyleOptionMenuItem::DefaultItem ? titleFont(o->font) : o->font);
    if (o->menuItemType == QStyleOptionMenuItem::SubMenu) {
        mark(p, place(trailing - tokens::menuIcon, tokens::menuIcon), tokens::menuIcon, o->direction == Qt::RightToLeft ? Mark::Left : Mark::Right, ink);
        end -= tokens::menuIcon + tokens::gap;
    }
    if (!keys.isEmpty()) {
        const int width = p->fontMetrics().horizontalAdvance(keys);
        p->setPen(chosen ? k.accentText : k.secondary);
        p->drawText(place(trailing - width, width), line, keys);
        end -= width + tokens::pad;
    }
    const int mnemonic = proxy()->styleHint(SH_UnderlineShortcut, o, w) ? Qt::TextShowMnemonic : Qt::TextHideMnemonic;
    p->setPen(ink);
    const QRect room = place(columns.text, qMax(0, end - columns.text));
    p->drawText(room, line | mnemonic, qobject_cast<const QComboBox *>(w) != nullptr ? p->fontMetrics().elidedText(name, Qt::ElideRight, room.width(), mnemonic) : name);
}

void GrassfieldStyle::drawMenuPanel(const QStyleOption *o, QPainter *p, const QWidget *w) const
{
    const Inks k = inksOf(o);
    const Brush brush(p);
    const Grid grid(p);
    const QRectF r = grid.sides(o->rect);
    // A window without transparency (a style set while it was open) has a square panel: no corner shows what is not painted.
    const qreal radius = w == nullptr || w->window()->testAttribute(Qt::WA_TranslucentBackground) ? tokens::radiusMenu : 0;
    // The list of a field has the field's palette, whose ground is the window's: it has a menu's.
    const QPalette menu = QApplication::palette("QMenu"), &own = o->palette;
    const bool list = w != nullptr && !qobject_cast<const QMenu *>(w) && own.color(QPalette::Window) == QApplication::palette().color(QPalette::Window);
    plate(p, r, radius, (list ? menu : own).brush(QPalette::Active, QPalette::Window));
    edge(p, r, radius, k.contrast ? grid.stroke(tokens::borderWidth) : grid.hairline(), k.contrast ? k.edge : k.separator);
}

void GrassfieldStyle::drawMenuBarItem(const QStyleOptionMenuItem *o, QPainter *p, const QWidget *w) const
{
    const Inks k = inksOf(o);
    const bool enabled = o->state.testFlag(State_Enabled);
    const Brush brush(p, enabled);
    if (enabled && o->state.testFlag(State_Selected)) {
        const QRectF r = Grid(p).sides(o->rect).adjusted(0, tokens::borderWidth, 0, -tokens::borderWidth);
        plate(p, r, tokens::radiusControl, o->state.testFlag(State_Sunken) ? k.pressed : k.hover);
    }
    const int mnemonic = proxy()->styleHint(SH_UnderlineShortcut, o, w) ? Qt::TextShowMnemonic : Qt::TextHideMnemonic;
    if (!o->icon.isNull()) {
        o->icon.paint(p, alignedRect(o->direction, Qt::AlignCenter, {tokens::menuIcon, tokens::menuIcon}, o->rect));
        return;
    }
    p->setFont(o->font);
    p->setPen(k.buttonText);
    p->drawText(o->rect, int(Qt::AlignCenter) | Qt::TextSingleLine | mnemonic, o->text);
}

} // namespace grassfield::qtstyle
