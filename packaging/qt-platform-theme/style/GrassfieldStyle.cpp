#include "GrassfieldStyle.hpp"
#include "Places.hpp"

#include <QtGui/QIconEngine>
#include <QtGui/QKeyEvent>
#include <QtGui/QWindow>
#include <QtWidgets/QAbstractItemView>
#include <QtWidgets/QApplication>
#include <QtWidgets/QComboBox>
#include <QtWidgets/QFocusFrame>
#include <QtWidgets/QHeaderView>
#include <QtWidgets/QLabel>
#include <QtWidgets/QLineEdit>
#include <QtWidgets/QMenu>
#include <QtWidgets/QMenuBar>
#include <QtWidgets/QSpinBox>
#include <QtWidgets/QSplitter>
#include <QtWidgets/QStyleFactory>
#include <QtWidgets/QTabBar>

#include <cmath>

namespace grassfield::qtstyle {

namespace {

// The property of a widget whose window polish() made translucent, so that unpolish() gives back that and nothing the application set.
constexpr char kClear[] = "_grassfield_clear";

// The windows with round corners: menus, the lists of combo boxes, tool tips.
bool isTip(const QWidget *w)
{
    return w->inherits("QTipLabel");
}

bool isComboList(const QWidget *w)
{
    return w->inherits("QComboBoxPrivateContainer");
}

// The small symbols of Qt's own buttons (a dock's, a tool bar's), which fill the size they are asked for, in the text's colour.
class SymbolEngine : public QIconEngine {
public:
    explicit SymbolEngine(Mark which)
        : m_mark(which)
    {
    }
    void paint(QPainter *painter, const QRect &rect, QIcon::Mode mode, QIcon::State) override
    {
        const Brush brush(painter, mode != QIcon::Disabled);
        // A cross and a square have their room round them already in a control; here, as little as a check mark's.
        const bool bare = m_mark == Mark::Close || m_mark == Mark::Square;
        const qreal box = bare ? tokens::closeSpan + 2 * tokens::markInset : tokens::chevronSize, size = qMin(rect.width(), rect.height());
        painter->translate(QRectF(rect).center() - QPointF(size / 2, size / 2));
        painter->scale(size / box, size / box);
        mark(painter, {0, 0, box, box}, box, m_mark, inksOf(QGuiApplication::palette()).text);
    }
    QPixmap pixmap(const QSize &size, QIcon::Mode mode, QIcon::State state) override
    {
        QPixmap pixmap(size);
        pixmap.fill(Qt::transparent);
        QPainter painter(&pixmap);
        paint(&painter, QRect(QPoint(), size), mode, state);
        return pixmap;
    }
    QIconEngine *clone() const override { return new SymbolEngine(m_mark); }

private:
    Mark m_mark;
};

// The room a rounded box leaves at its corner for a square one inside it: the edge, then the part of the arc.
int insideCorner(int radius)
{
    return tokens::borderWidth + int(std::ceil((radius - tokens::borderWidth) * (1 - 1 / std::sqrt(2.0))));
}

} // namespace

GrassfieldStyle::GrassfieldStyle()
    : QProxyStyle(QStyleFactory::create(QStringLiteral("Fusion")))
{
}

GrassfieldStyle::~GrassfieldStyle()
{
    delete m_ring.data();
}

void GrassfieldStyle::drawPrimitive(PrimitiveElement element, const QStyleOption *o, QPainter *p, const QWidget *w) const
{
    switch (element) {
    case PE_PanelButtonCommand:
        if (const auto *button = qstyleoption_cast<const QStyleOptionButton *>(o))
            return drawButton(button, p, w);
        return drawToolPlate(o, p);
    case PE_PanelButtonTool:
    case PE_PanelButtonBevel:
    case PE_FrameButtonTool:
        return drawToolPlate(o, p);
    case PE_IndicatorCheckBox: return drawBox(o, p, w, false, false);
    case PE_IndicatorRadioButton: return drawBox(o, p, w, true, false);
    case PE_IndicatorItemViewItemCheck: return drawBox(o, p, w, false, true);
    case PE_PanelLineEdit:
        // A combo box and a spin box draw the field round their line edit.
        if (w != nullptr && (qobject_cast<const QComboBox *>(w->parentWidget()) != nullptr || qobject_cast<const QAbstractSpinBox *>(w->parentWidget()) != nullptr))
            return;
        if (const auto *frame = qstyleoption_cast<const QStyleOptionFrame *>(o); frame != nullptr && frame->lineWidth <= 0) {
            p->fillRect(o->rect, o->palette.brush(QPalette::Base));
            return;
        }
        return drawField(o, p, w);
    case PE_FrameLineEdit: return; // with the field
    case PE_Frame: return drawFrame(o, p, w);
    case PE_FrameGroupBox: {
        const Inks k = inksOf(o);
        const Brush brush(p, o->state.testFlag(State_Enabled));
        const Grid grid(p);
        if (const auto *frame = qstyleoption_cast<const QStyleOptionFrame *>(o); frame != nullptr && frame->features.testFlag(QStyleOptionFrame::Flat)) {
            p->fillRect(grid.box({qreal(o->rect.x()), qreal(o->rect.y()), qreal(o->rect.width()), grid.hairline()}), k.separator);
            return;
        }
        return edge(p, grid.sides(o->rect), tokens::radiusGroup, grid.stroke(tokens::borderWidth), k.edge);
    }
    case PE_FrameTabWidget: {
        const Brush brush(p, o->state.testFlag(State_Enabled));
        const Grid grid(p);
        return edge(p, grid.sides(o->rect), tokens::radiusGroup, grid.stroke(tokens::borderWidth), inksOf(o).edge);
    }
    case PE_FrameMenu:
    case PE_FrameStatusBarItem:
    case PE_FrameTabBarBase:
    case PE_PanelToolBar:
    case PE_PanelMenuBar:
    case PE_PanelScrollAreaCorner:
    case PE_IndicatorTabTearLeft:
    case PE_IndicatorTabTearRight:
        return;
    case PE_PanelMenu: return drawMenuPanel(o, p, w);
    case PE_PanelTipLabel: {
        const Inks k = inksOf(o);
        const Brush brush(p);
        const Grid grid(p);
        const QRectF r = grid.sides(o->rect);
        const qreal radius = w == nullptr || w->testAttribute(Qt::WA_TranslucentBackground) ? qMin(qreal(tokens::radiusMenu), r.height() / 2) : 0;
        plate(p, r, radius, o->palette.brush(QPalette::ToolTipBase));
        return edge(p, r, radius, k.contrast ? grid.stroke(tokens::borderWidth) : grid.hairline(), k.contrast ? k.edge : k.separator);
    }
    case PE_PanelStatusBar: {
        const Brush brush(p);
        const Grid grid(p);
        p->fillRect(grid.box({qreal(o->rect.x()), qreal(o->rect.y()), qreal(o->rect.width()), grid.hairline()}), inksOf(o).separator);
        return;
    }
    case PE_FrameDockWidget: {
        const Brush brush(p);
        const Grid grid(p);
        return edge(p, grid.sides(o->rect), 0, grid.hairline(), inksOf(o).separator);
    }
    case PE_PanelItemViewRow:
        if (const auto *item = qstyleoption_cast<const QStyleOptionViewItem *>(o))
            return drawRow(item, p, w, item->features.testFlag(QStyleOptionViewItem::IsDecorationForRootColumn));
        break;
    case PE_PanelItemViewItem:
        if (const auto *item = qstyleoption_cast<const QStyleOptionViewItem *>(o))
            return drawItem(item, p, w);
        break;
    case PE_IndicatorBranch:
        if (o->state.testFlag(State_Children)) {
            const Inks k = inksOf(o);
            const bool onPlate = o->state.testFlag(State_Selected) && o->state.testFlag(State_Active);
            const Mark way = o->state.testFlag(State_Open) ? Mark::Down : o->direction == Qt::RightToLeft ? Mark::Left : Mark::Right;
            mark(p, o->rect, qMin(tokens::chevronSize, qMin(o->rect.width(), o->rect.height())), way, onPlate ? k.selectionText : k.secondary);
        }
        return;
    case PE_IndicatorArrowUp:
    case PE_IndicatorArrowDown:
    case PE_IndicatorArrowLeft:
    case PE_IndicatorArrowRight: {
        const Mark way = element == PE_IndicatorArrowUp ? Mark::Up : element == PE_IndicatorArrowDown ? Mark::Down : element == PE_IndicatorArrowLeft ? Mark::Left : Mark::Right;
        const Brush brush(p, o->state.testFlag(State_Enabled));
        return mark(p, o->rect, qMin(tokens::chevronSize, qMax(o->rect.width(), o->rect.height())), way, inksOf(o).buttonText);
    }
    case PE_IndicatorHeaderArrow:
        if (const auto *header = qstyleoption_cast<const QStyleOptionHeader *>(o); header != nullptr && header->sortIndicator != QStyleOptionHeader::None) {
            // Up for a list from A to Z, as Files' header; Qt's own name for that order is SortDown.
            return mark(p, o->rect, tokens::chevronSize, header->sortIndicator == QStyleOptionHeader::SortDown ? Mark::Up : Mark::Down, inksOf(o).secondary);
        }
        return;
    case PE_IndicatorToolBarSeparator:
    case PE_IndicatorToolBarHandle: {
        // A short line between two groups; the handle of a bar that moves is a thicker one with round ends, as the handle between two windows.
        const Inks k = inksOf(o);
        const Brush brush(p);
        const Grid grid(p);
        const bool handle = element == PE_IndicatorToolBarHandle;
        const qreal thick = handle ? grid.stroke(tokens::lineThickness) : grid.hairline();
        const QSizeF size = o->state.testFlag(State_Horizontal) ? QSizeF(thick, tokens::dividerHeight) : QSizeF(tokens::dividerHeight, thick);
        const QPointF at = QRectF(o->rect).center() - QPointF(size.width() / 2, size.height() / 2);
        return plate(p, grid.box({at, size}), handle ? thick / 2 : 0, handle ? k.stop : k.separator);
    }
    case PE_IndicatorDockWidgetResizeHandle: return drawDivider(o, p, !o->state.testFlag(State_Horizontal));
    case PE_IndicatorTabClose: {
        const Inks k = inksOf(o);
        const Brush brush(p, o->state.testFlag(State_Enabled));
        const QRectF r = Grid(p).centred(o->rect, {tokens::tabCloseSize, tokens::tabCloseSize});
        if (o->state.testFlag(State_Enabled) && (o->state & (State_MouseOver | State_Sunken)))
            plate(p, r, r.width() / 2, o->state.testFlag(State_Sunken) ? k.pressed : k.hover);
        return mark(p, r, r.width(), Mark::Close, k.onTrack);
    }
    case PE_FrameFocusRect: return drawFocusRect(o, p, w);
    default: break;
    }
    QProxyStyle::drawPrimitive(element, o, p, w);
}

void GrassfieldStyle::drawControl(ControlElement element, const QStyleOption *o, QPainter *p, const QWidget *w) const
{
    switch (element) {
    case CE_PushButtonBevel:
        if (const auto *button = qstyleoption_cast<const QStyleOptionButton *>(o))
            return drawButton(button, p, w);
        break;
    case CE_PushButtonLabel:
        if (const auto *button = qstyleoption_cast<const QStyleOptionButton *>(o))
            return drawButtonLabel(button, p, w);
        break;
    case CE_CheckBoxLabel:
    case CE_RadioButtonLabel:
        if (const auto *button = qstyleoption_cast<const QStyleOptionButton *>(o))
            return drawBoxLabel(element, button, p, w);
        break;
    case CE_ComboBoxLabel:
        if (const auto *combo = qstyleoption_cast<const QStyleOptionComboBox *>(o))
            return drawComboLabel(combo, p, w);
        break;
    case CE_ProgressBar:
        if (const auto *bar = qstyleoption_cast<const QStyleOptionProgressBar *>(o))
            return drawProgress(bar, p, w);
        break;
    case CE_ProgressBarGroove:
    case CE_ProgressBarLabel:
        return; // with the line
    case CE_ProgressBarContents:
        if (const auto *bar = qstyleoption_cast<const QStyleOptionProgressBar *>(o))
            return drawProgress(bar, p, w);
        break;
    case CE_MenuItem:
        if (const auto *item = qstyleoption_cast<const QStyleOptionMenuItem *>(o))
            return drawMenuItem(item, p, w);
        break;
    case CE_MenuEmptyArea:
    case CE_MenuHMargin:
    case CE_MenuVMargin:
    case CE_MenuBarEmptyArea:
    case CE_ToolBar:
    case CE_SizeGrip:
        return;
    case CE_MenuScroller: {
        const Brush brush(p);
        return mark(p, o->rect, tokens::chevronSize, o->state.testFlag(State_DownArrow) ? Mark::Down : Mark::Up, inksOf(o).text);
    }
    case CE_MenuBarItem:
        if (const auto *item = qstyleoption_cast<const QStyleOptionMenuItem *>(o))
            return drawMenuBarItem(item, p);
        break;
    case CE_TabBarTabShape:
        if (const auto *tab = qstyleoption_cast<const QStyleOptionTab *>(o))
            return drawTab(tab, p);
        break;
    case CE_TabBarTabLabel:
        if (const auto *tab = qstyleoption_cast<const QStyleOptionTab *>(o))
            return drawTabLabel(tab, p, w);
        break;
    case CE_HeaderSection:
        if (const auto *header = qstyleoption_cast<const QStyleOptionHeader *>(o))
            return drawHeader(header, p);
        break;
    case CE_HeaderLabel:
        if (const auto *header = qstyleoption_cast<const QStyleOptionHeader *>(o)) {
            QStyleOptionHeaderV2 label;
            if (const auto *v2 = qstyleoption_cast<const QStyleOptionHeaderV2 *>(o))
                label = *v2;
            else
                static_cast<QStyleOptionHeader &>(label) = *header;
            // The names of the columns are quieter than the rows, unless the application gave one a colour.
            const Inks k = inksOf(o);
            if (k.buttonText == k.text)
                label.palette.setColor(QPalette::ButtonText, k.secondary);
            QProxyStyle::drawControl(element, &label, p, w);
            return;
        }
        break;
    case CE_HeaderEmptyArea: {
        const Brush brush(p);
        const Grid grid(p);
        const QRectF r = grid.sides(o->rect);
        const Inks k = inksOf(o);
        p->fillRect(r, k.window);
        if (o->state.testFlag(State_Horizontal))
            p->fillRect(QRectF(r.x(), r.bottom() - grid.hairline(), r.width(), grid.hairline()), k.separator);
        return;
    }
    case CE_Splitter: return drawDivider(o, p, o->state.testFlag(State_Horizontal));
    case CE_ShapedFrame:
        if (const auto *frame = qstyleoption_cast<const QStyleOptionFrame *>(o)) {
            if (w != nullptr && isComboList(w)) {
                // All of the window: the option has what is inside its margins.
                QStyleOption panel(*o);
                panel.rect = w->rect();
                return drawMenuPanel(&panel, p, w);
            }
            if (frame->frameShape == QFrame::HLine || frame->frameShape == QFrame::VLine) {
                const Brush brush(p);
                const Grid grid(p);
                const qreal thin = grid.hairline();
                const QPointF c = QRectF(o->rect).center();
                const QRectF line = frame->frameShape == QFrame::HLine ? QRectF(o->rect.x(), c.y(), o->rect.width(), thin) : QRectF(c.x(), o->rect.y(), thin, o->rect.height());
                p->fillRect(grid.box(line), inksOf(o).separator);
                return;
            }
            if (frame->frameShape != QFrame::NoFrame)
                return drawFrame(o, p, w);
            return;
        }
        break;
    case CE_DockWidgetTitle:
        if (const auto *dock = qstyleoption_cast<const QStyleOptionDockWidget *>(o); dock != nullptr && !dock->verticalTitleBar) {
            const Brush brush(p, o->state.testFlag(State_Enabled));
            const QRect room = proxy()->subElementRect(SE_DockWidgetTitleBarText, o, w);
            p->setFont(titleFont(p->font()));
            p->setPen(inksOf(o).text);
            p->drawText(room, int(visualAlignment(o->direction, Qt::AlignLeft | Qt::AlignVCenter)) | Qt::TextSingleLine, p->fontMetrics().elidedText(dock->title, Qt::ElideRight, room.width()));
            return;
        }
        break;
    case CE_RubberBand: {
        const Inks k = inksOf(o);
        const Brush brush(p);
        const Grid grid(p);
        const QRectF r = grid.sides(o->rect);
        p->fillRect(r, Inks::at(k.accent, tokens::bandOpacity));
        return edge(p, r, 0, grid.hairline(), k.accent);
    }
    case CE_FocusFrame: return drawFocusFrame(o, p, w);
    default: break;
    }
    QProxyStyle::drawControl(element, o, p, w);
}

void GrassfieldStyle::drawComplexControl(ComplexControl control, const QStyleOptionComplex *o, QPainter *p, const QWidget *w) const
{
    switch (control) {
    case CC_ToolButton:
        if (const auto *button = qstyleoption_cast<const QStyleOptionToolButton *>(o))
            return drawToolButton(button, p, w);
        break;
    case CC_SpinBox:
        if (const auto *spin = qstyleoption_cast<const QStyleOptionSpinBox *>(o))
            return drawSpinBox(spin, p, w);
        break;
    case CC_ComboBox:
        if (const auto *combo = qstyleoption_cast<const QStyleOptionComboBox *>(o))
            return drawComboBox(combo, p, w);
        break;
    case CC_Slider:
        if (const auto *slider = qstyleoption_cast<const QStyleOptionSlider *>(o))
            return drawSlider(slider, p, w);
        break;
    case CC_Dial:
        if (const auto *dial = qstyleoption_cast<const QStyleOptionSlider *>(o))
            return drawDial(dial, p, w);
        break;
    case CC_ScrollBar:
        if (const auto *bar = qstyleoption_cast<const QStyleOptionSlider *>(o))
            return drawScrollBar(bar, p);
        break;
    case CC_GroupBox:
        if (const auto *group = qstyleoption_cast<const QStyleOptionGroupBox *>(o)) {
            if (group->subControls.testFlag(SC_GroupBoxFrame)) {
                QStyleOptionFrame frame;
                frame.QStyleOption::operator=(*group);
                frame.features = group->features;
                frame.rect = proxy()->subControlRect(CC_GroupBox, o, SC_GroupBoxFrame, w);
                proxy()->drawPrimitive(PE_FrameGroupBox, &frame, p, w);
            }
            if (group->subControls.testFlag(SC_GroupBoxLabel) && !group->text.isEmpty())
                drawGroupTitle(o, p, w);
            if (group->subControls.testFlag(SC_GroupBoxCheckBox)) {
                QStyleOptionButton box;
                box.QStyleOption::operator=(*group);
                box.rect = proxy()->subControlRect(CC_GroupBox, o, SC_GroupBoxCheckBox, w);
                if (!(group->activeSubControls & (SC_GroupBoxCheckBox | SC_GroupBoxLabel)))
                    box.state.setFlag(State_Sunken, false);
                proxy()->drawPrimitive(PE_IndicatorCheckBox, &box, p, w);
            }
            return;
        }
        break;
    default: break;
    }
    QProxyStyle::drawComplexControl(control, o, p, w);
}

// A line between two panes; the pointer's ink on the room that answers it.
void GrassfieldStyle::drawDivider(const QStyleOption *o, QPainter *p, bool upright) const
{
    const Inks k = inksOf(o);
    const Brush brush(p);
    const Grid grid(p);
    const QRectF r = grid.sides(o->rect);
    const qreal thin = grid.hairline();
    if (o->state.testFlag(State_Enabled) && (o->state & (State_MouseOver | State_Sunken)))
        p->fillRect(r, o->state.testFlag(State_Sunken) ? k.pressed : k.hover);
    const QPointF c = r.center();
    p->fillRect(grid.box(upright ? QRectF(c.x() - thin / 2, r.y(), thin, r.height()) : QRectF(r.x(), c.y() - thin / 2, r.width(), thin)), k.separator);
}

// The row the keyboard is on, in a view whose focus no ring outside shows: where it is not the chosen row, which says it already. Every other
// control has the ring of QFocusFrame, or draws it itself when it has no widget.
void GrassfieldStyle::drawFocusRect(const QStyleOption *o, QPainter *p, const QWidget *w) const
{
    const auto *view = qobject_cast<const QAbstractItemView *>(w);
    if (w != nullptr && (view == nullptr || !w->window()->testAttribute(Qt::WA_KeyboardFocusChange)))
        return;
    if (w == nullptr && !keyboardHere(o))
        return;
    const auto *focus = qstyleoption_cast<const QStyleOptionFocusRect *>(o);
    const Inks k = inksOf(o);
    const bool onPlate = focus != nullptr && focus->backgroundColor.rgb() == k.selection.rgb();
    if (view != nullptr && o->state.testFlag(State_Selected)) {
        // One row chosen: its plate is where the keyboard is. Among several, the ring says which.
        const QItemSelection chosen = view->selectionModel() != nullptr ? view->selectionModel()->selection() : QItemSelection();
        if (chosen.size() == 1 && chosen.first().height() == 1)
            return;
    }
    const Brush brush(p);
    innerRing(p, Grid(p).sides(o->rect), view != nullptr ? tokens::radiusRow : tokens::radiusControl, onPlate ? k.selectionText : k.ring);
}

QRect GrassfieldStyle::subElementRect(SubElement element, const QStyleOption *o, const QWidget *w) const
{
    switch (element) {
    case SE_LineEditContents:
        if (const auto *frame = qstyleoption_cast<const QStyleOptionFrame *>(o)) {
            // QLineEdit keeps 2 px of its own before the text.
            const int side = frame->lineWidth > 0 ? tokens::fieldPadding - kLineEditMargin : 0;
            return visualRect(o->direction, o->rect, o->rect.adjusted(side, 0, -side, 0));
        }
        break;
    case SE_ItemViewItemCheckIndicator:
    case SE_ItemViewItemDecoration:
    case SE_ItemViewItemText:
        // What is in a row stands clear of the round ends of its plate.
        if (const auto *item = qstyleoption_cast<const QStyleOptionViewItem *>(o)) {
            QStyleOptionViewItem inside(*item);
            inside.rect.adjust(tokens::gap, 0, -tokens::gap, 0);
            return QProxyStyle::subElementRect(element, &inside, w);
        }
        break;
    case SE_ProgressBarGroove:
    case SE_ProgressBarContents:
        if (const auto *bar = qstyleoption_cast<const QStyleOptionProgressBar *>(o))
            return progressPart(bar, false);
        break;
    case SE_ProgressBarLabel:
        if (const auto *bar = qstyleoption_cast<const QStyleOptionProgressBar *>(o))
            return progressPart(bar, true);
        break;
    case SE_HeaderLabel:
    case SE_HeaderArrow:
        if (const auto *header = qstyleoption_cast<const QStyleOptionHeader *>(o)) {
            const int margin = proxy()->pixelMetric(PM_HeaderMargin, o, w);
            const bool sorted = header->sortIndicator != QStyleOptionHeader::None;
            QRect r = o->rect.adjusted(margin, 0, -margin, 0);
            if (element == SE_HeaderArrow)
                r.setLeft(r.right() + 1 - tokens::chevronSize);
            else if (sorted)
                r.setRight(r.right() - tokens::chevronSize);
            return visualRect(o->direction, o->rect, r);
        }
        break;
    default: break;
    }
    return QProxyStyle::subElementRect(element, o, w);
}

QRect GrassfieldStyle::subControlRect(ComplexControl control, const QStyleOptionComplex *o, SubControl part, const QWidget *w) const
{
    switch (control) {
    case CC_Slider:
        if (const auto *slider = qstyleoption_cast<const QStyleOptionSlider *>(o))
            return sliderPart(slider, part);
        break;
    case CC_Dial:
        if (const auto *dial = qstyleoption_cast<const QStyleOptionSlider *>(o))
            return part == SC_DialHandle ? dialKnob(dial) : dial->rect;
        break;
    case CC_ScrollBar:
        if (const auto *bar = qstyleoption_cast<const QStyleOptionSlider *>(o))
            return visualRect(o->direction, o->rect, scrollBarPart(bar, part));
        break;
    case CC_SpinBox:
        if (const auto *spin = qstyleoption_cast<const QStyleOptionSpinBox *>(o)) {
            const int lane = spin->buttonSymbols == QAbstractSpinBox::NoButtons ? 0 : tokens::stepperWidth + tokens::gap, half = o->rect.height() / 2;
            const int side = spin->frame ? tokens::fieldPadding - kLineEditMargin : 0;
            QRect r = o->rect;
            if (part == SC_SpinBoxUp || part == SC_SpinBoxDown) {
                if (lane == 0)
                    return {};
                r.setLeft(r.right() + 1 - lane);
                part == SC_SpinBoxUp ? r.setHeight(half) : r.setTop(r.bottom() + 1 - half);
            } else if (part == SC_SpinBoxEditField) {
                r.adjust(side, 0, lane == 0 ? -side : -lane, 0);
            }
            return visualRect(o->direction, o->rect, r);
        }
        break;
    case CC_ComboBox:
        if (const auto *combo = qstyleoption_cast<const QStyleOptionComboBox *>(o)) {
            const int lane = combo->editable ? tokens::stepperWidth + tokens::gap : tokens::pad + tokens::chevronSize + tokens::gap;
            QRect r = o->rect;
            if (part == SC_ComboBoxArrow) {
                r.setLeft(r.right() + 1 - lane);
                if (!combo->editable)
                    r.adjust(tokens::gap, 0, -tokens::pad, 0); // the symbol's place
            } else if (part == SC_ComboBoxEditField) {
                r.adjust(combo->editable ? (combo->frame ? tokens::fieldPadding - kLineEditMargin : 0) : tokens::comboPadding, 0, -lane, 0);
            }
            return visualRect(o->direction, o->rect, r);
        }
        break;
    case CC_ToolButton:
        if (const auto *button = qstyleoption_cast<const QStyleOptionToolButton *>(o)) {
            const bool split = button->features.testFlag(QStyleOptionToolButton::MenuButtonPopup), menu = split || button->features.testFlag(QStyleOptionToolButton::HasMenu);
            // The chevron has its own lane where the button is wide enough for it, and is small in the corner of a square one.
            const int lane = tokens::chevronSize;
            const bool wide = split || o->rect.width() >= o->rect.height() + lane / 2;
            QRect r = o->rect;
            if (part == SC_ToolButtonMenu) {
                if (!menu)
                    return {};
                r.setLeft(r.right() + 1 - (wide ? lane : lane / 2));
                if (!wide)
                    r.setTop(r.bottom() + 1 - lane / 2);
            } else if (part == SC_ToolButton && menu && wide) {
                r.setRight(r.right() - lane);
            }
            return visualRect(o->direction, o->rect, r);
        }
        break;
    case CC_GroupBox:
        if (const auto *group = qstyleoption_cast<const QStyleOptionGroupBox *>(o)) {
            const int width = QFontMetrics(titleFont(w != nullptr ? w->font() : QApplication::font())).size(Qt::TextShowMnemonic, group->text).width();
            const int height = qMax(o->fontMetrics.height(), group->subControls.testFlag(SC_GroupBoxCheckBox) ? tokens::boxSize : 0);
            const bool box = group->subControls.testFlag(SC_GroupBoxCheckBox), title = box || !group->text.isEmpty();
            const int frameTop = title ? height + tokens::gap : 0;
            if (part == SC_GroupBoxFrame)
                return o->rect.adjusted(0, frameTop, 0, 0);
            if (part == SC_GroupBoxContents) {
                const int line = group->features.testFlag(QStyleOptionFrame::Flat) ? 0 : tokens::borderWidth;
                return o->rect.adjusted(line, frameTop + tokens::borderWidth, -line, -line);
            }
            const int boxed = box ? tokens::boxSize + int(std::ceil(tokens::boxGap)) : 0, all = boxed + width;
            int x = o->rect.x();
            const Qt::Alignment across = visualAlignment(o->direction, group->textAlignment) & Qt::AlignHorizontal_Mask;
            if (across & Qt::AlignHCenter)
                x += (o->rect.width() - all) / 2;
            else if (across & Qt::AlignRight)
                x += o->rect.width() - all;
            const QRect whole(x, o->rect.y(), all, height);
            const QRect r = part == SC_GroupBoxCheckBox ? QRect(x, o->rect.y() + (height - tokens::boxSize) / 2, tokens::boxSize, tokens::boxSize) : QRect(x + boxed, o->rect.y(), width, height);
            return visualRect(o->direction, whole, r);
        }
        break;
    default: break;
    }
    return QProxyStyle::subControlRect(control, o, part, w);
}

QSize GrassfieldStyle::sizeFromContents(ContentsType type, const QStyleOption *o, const QSize &size, const QWidget *w) const
{
    switch (type) {
    case CT_PushButton:
        if (const auto *button = qstyleoption_cast<const QStyleOptionButton *>(o)) {
            if (button->text.isEmpty())
                return {qMax(size.width() + 2 * tokens::gap, tokens::buttonHeight), qMax(size.height() + 2 * tokens::gap, tokens::buttonHeight)};
            return {qMax(size.width() + 2 * tokens::buttonPadding, tokens::buttonMinWidth), qMax(size.height() + tokens::gap, tokens::buttonHeight)};
        }
        break;
    case CT_ToolButton: {
        // Text alone stands in the height of a button; an icon has the same room on its four sides.
        const auto *button = qstyleoption_cast<const QStyleOptionToolButton *>(o);
        const bool text = button != nullptr && !button->text.isEmpty() && button->toolButtonStyle != Qt::ToolButtonIconOnly;
        const bool menu = button != nullptr && button->features.testFlag(QStyleOptionToolButton::HasMenu) && !button->features.testFlag(QStyleOptionToolButton::MenuButtonPopup);
        // (Qt adds a space at both ends of a text: enough beside an icon.)
        return {size.width() + (text && button->icon.isNull() ? 2 * tokens::pad : 2 * tokens::gap) + (menu ? tokens::chevronSize : 0), qMax(size.height() + (text && button->icon.isNull() ? tokens::gap : 2 * tokens::gap), tokens::buttonHeight)};
    }
    case CT_LineEdit:
        if (const auto *frame = qstyleoption_cast<const QStyleOptionFrame *>(o)) {
            if (frame->lineWidth <= 0)
                return size;
            const int ends = isQml(o) ? kQmlFieldPadding : tokens::borderWidth;
            return {size.width() + 2 * (tokens::fieldPadding - kLineEditMargin), qMax(size.height() + ends * 2, tokens::fieldHeight)};
        }
        break;
    case CT_SpinBox:
        if (const auto *spin = qstyleoption_cast<const QStyleOptionSpinBox *>(o)) {
            const bool steps = spin->buttonSymbols != QAbstractSpinBox::NoButtons;
            const int side = spin->frame ? tokens::fieldPadding - kLineEditMargin : 0;
            return {size.width() + side + (steps ? tokens::stepperWidth + tokens::gap : side), qMax(size.height() + tokens::borderWidth * 2, tokens::fieldHeight)};
        }
        break;
    case CT_ComboBox:
        if (const auto *combo = qstyleoption_cast<const QStyleOptionComboBox *>(o)) {
            if (combo->editable)
                return {size.width() + 2 * tokens::fieldPadding + tokens::stepperWidth + tokens::gap, qMax(size.height() + tokens::borderWidth * 2, tokens::fieldHeight)};
            return {size.width() + tokens::comboPadding + tokens::gap + tokens::chevronSize + tokens::pad, qMax(size.height() + tokens::gap, tokens::buttonHeight)};
        }
        break;
    case CT_MenuItem:
        if (const auto *item = qstyleoption_cast<const QStyleOptionMenuItem *>(o))
            return menuItemSize(item, size, w);
        break;
    case CT_ProgressBar: return {size.width(), qMax(size.height(), tokens::gap)}; // a QML one hands no height
    case CT_MenuBarItem:
        return size.isEmpty() ? size : QSize(size.width() + 2 * tokens::barItemPadding, qMax(size.height() + tokens::gap, tokens::barHeight));
    case CT_TabBarTab:
        if (const auto *tab = qstyleoption_cast<const QStyleOptionTab *>(o)) {
            const bool upright = tab->shape == QTabBar::RoundedWest || tab->shape == QTabBar::RoundedEast || tab->shape == QTabBar::TriangularWest || tab->shape == QTabBar::TriangularEast;
            const int height = tab->documentMode ? tokens::tabHeight : tokens::buttonHeight;
            return upright ? QSize(qMax(size.width(), height), size.height()) : QSize(size.width(), qMax(size.height(), height));
        }
        break;
    case CT_HeaderSection: {
        QSize section = QProxyStyle::sizeFromContents(type, o, size, w);
        if (const auto *header = qstyleoption_cast<const QStyleOptionHeader *>(o); header != nullptr && header->orientation == Qt::Horizontal)
            section.setHeight(qMax(section.height(), tokens::headerHeight));
        return section;
    }
    case CT_ItemViewItem: {
        const QSize item = QProxyStyle::sizeFromContents(type, o, size, w);
        return {item.width() + 2 * tokens::gap, qMax(item.height(), tokens::rowHeight)};
    }
    case CT_GroupBox: {
        QSize group = QProxyStyle::sizeFromContents(type, o, size, w);
        if (const auto *box = qstyleoption_cast<const QStyleOptionGroupBox *>(o))
            group.setWidth(qMax(group.width(), subControlRect(CC_GroupBox, box, SC_GroupBoxLabel, w).width() + (box->subControls.testFlag(SC_GroupBoxCheckBox) ? tokens::boxSize + tokens::pad : 0)));
        return group;
    }
    default: break;
    }
    return QProxyStyle::sizeFromContents(type, o, size, w);
}

int GrassfieldStyle::pixelMetric(PixelMetric metric, const QStyleOption *o, const QWidget *w) const
{
    switch (metric) {
    case PM_ButtonShiftHorizontal:
    case PM_ButtonShiftVertical:
    case PM_ButtonDefaultIndicator:
    case PM_MenuPanelWidth:
    case PM_MenuBarPanelWidth:
    case PM_MenuBarVMargin:
    case PM_MenuBarItemSpacing:
    case PM_ToolBarFrameWidth:
    case PM_TabBarTabShiftHorizontal:
    case PM_TabBarTabShiftVertical:
    case PM_TabBarTabOverlap:
    case PM_TabBarBaseHeight:
    case PM_TabBarTabVSpace:
    case PM_ScrollView_ScrollBarSpacing:
    case PM_ScrollView_ScrollBarOverlap:
    case PM_DockWidgetFrameWidth:
        return 0;
    case PM_MenuButtonIndicator: return tokens::chevronSize;
    // A view keeps its square viewport inside the round corners of its frame.
    case PM_DefaultFrameWidth: return qobject_cast<const QAbstractScrollArea *>(w) != nullptr ? insideCorner(tokens::radiusControl) : tokens::borderWidth;
    case PM_SpinBoxFrameWidth:
    case PM_ComboBoxFrameWidth: return tokens::borderWidth;
    case PM_IndicatorWidth:
    case PM_IndicatorHeight:
    case PM_ExclusiveIndicatorWidth:
    case PM_ExclusiveIndicatorHeight: return tokens::boxSize;
    case PM_CheckBoxLabelSpacing:
    case PM_RadioButtonLabelSpacing: return int(std::ceil(tokens::boxGap));
    case PM_ScrollBarExtent: return tokens::thumbWidth + 2 * tokens::thumbInset;
    case PM_ScrollBarSliderMin: return tokens::thumbMinLength;
    case PM_SliderThickness: return tokens::sliderHeight;
    case PM_SliderControlThickness: return tokens::knobHeight;
    case PM_SliderLength: return tokens::knobWidth;
    case PM_SliderSpaceAvailable:
        if (const auto *slider = qstyleoption_cast<const QStyleOptionSlider *>(o))
            return (slider->orientation == Qt::Horizontal ? o->rect.width() : o->rect.height()) - tokens::knobWidth;
        break;
    case PM_TabBarTabHSpace: return 2 * tokens::segmentPadding;
    // A tab widget's page stands a little under its tabs.
    case PM_TabBarBaseOverlap: return -tokens::gap;
    case PM_TabBarScrollButtonWidth: return tokens::buttonHeight;
    case PM_TabCloseIndicatorWidth:
    case PM_TabCloseIndicatorHeight: return tokens::tabCloseSize;
    case PM_MenuHMargin:
    case PM_MenuVMargin: return tokens::menuPadding;
    case PM_SubMenuOverlap: return tokens::menuOverlap;
    case PM_MenuScrollerHeight: return tokens::menuScroller;
    // Round the controls of a bar, the room of their ring.
    case PM_ToolBarItemMargin: return tokens::focusGap + tokens::focusOutline;
    case PM_ToolBarItemSpacing: return tokens::gap;
    case PM_ToolBarSeparatorExtent: return tokens::pad;
    case PM_HeaderMargin: return tokens::pad;
    case PM_DockWidgetTitleMargin: return tokens::gap;
    case PM_MenuBarHMargin: return tokens::gap;
    case PM_ToolTipLabelFrameWidth: return tokens::tipPaddingY - kTipMargin;
    // Asked for something that is no splitter (Dolphin takes the margins of its floating status text from it), it is the line's width, as in Breeze.
    case PM_SplitterWidth:
        if (w != nullptr && qobject_cast<const QSplitter *>(w) == nullptr && qobject_cast<const QSplitterHandle *>(w) == nullptr)
            return tokens::borderWidth;
        break;
    case PM_FocusFrameHMargin:
    case PM_FocusFrameVMargin:
        if (qobject_cast<const QFocusFrame *>(w) != nullptr)
            return ringRoom();
        break;
    default: break;
    }
    return QProxyStyle::pixelMetric(metric, o, w);
}

int GrassfieldStyle::styleHint(StyleHint hint, const QStyleOption *o, const QWidget *w, QStyleHintReturn *returned) const
{
    switch (hint) {
    case SH_FocusFrame_AboveWidget: return 1;
    case SH_FocusFrame_Mask:
        if (auto *mask = qstyleoption_cast<QStyleHintReturnMask *>(returned)) {
            mask->region = focusMask(w);
            return !mask->region.isEmpty();
        }
        return 0;
    // The underlined letters show while Alt is held, as in the other apps of the session.
    case SH_UnderlineShortcut: return w != nullptr && m_altHeld;
    // Grassfield's buttons are words.
    case SH_DialogButtonBox_ButtonsHaveIcons: return 0;
    // The list of a combo box is a menu: its panel is drawn with PE_PanelMenu. One under a field has the same panel, drawn as its frame.
    case SH_ComboBox_PopupFrameStyle: {
        const auto *combo = qstyleoption_cast<const QStyleOptionComboBox *>(o);
        return combo != nullptr && combo->editable ? int(QFrame::StyledPanel) | int(QFrame::Plain) : int(QFrame::NoFrame);
    }
    case SH_ToolTipLabel_Opacity: return 255;
    case SH_TabBar_CloseButtonPosition: return QTabBar::LeftSide; // as Files' tabs
    case SH_Table_GridLineColor: {
        const Inks k = inksOf(o != nullptr ? o->palette : QGuiApplication::palette());
        const float a = k.separator.alphaF();
        return int(QColor::fromRgbF(k.base.redF() * (1 - a) + k.separator.redF() * a, k.base.greenF() * (1 - a) + k.separator.greenF() * a, k.base.blueF() * (1 - a) + k.separator.blueF() * a).rgba());
    }
    default: break;
    }
    return QProxyStyle::styleHint(hint, o, w, returned);
}

QIcon GrassfieldStyle::standardIcon(StandardPixmap icon, const QStyleOption *o, const QWidget *w) const
{
    const bool mirrored = o != nullptr ? o->direction == Qt::RightToLeft : QGuiApplication::layoutDirection() == Qt::RightToLeft;
    switch (icon) {
    case SP_TitleBarCloseButton:
    case SP_DockWidgetCloseButton: return QIcon(new SymbolEngine(Mark::Close));
    case SP_TitleBarNormalButton:
    case SP_TitleBarMaxButton: return QIcon(new SymbolEngine(Mark::Square));
    case SP_ToolBarHorizontalExtensionButton: return QIcon(new SymbolEngine(mirrored ? Mark::Left : Mark::Right));
    case SP_ToolBarVerticalExtensionButton: return QIcon(new SymbolEngine(Mark::Down));
    default: return QProxyStyle::standardIcon(icon, o, w);
    }
}

// A control that is off is dimmed as a whole (Button.qml, TextField.qml); what Qt writes by itself, in a field or a label, is as quiet.
void GrassfieldStyle::polish(QPalette &palette)
{
    QProxyStyle::polish(palette);
    for (const auto &[role, ground] : {std::pair(QPalette::WindowText, QPalette::Window), std::pair(QPalette::Text, QPalette::Base), std::pair(QPalette::ButtonText, QPalette::Window),
                                       std::pair(QPalette::PlaceholderText, QPalette::Base)}) {
        const QColor text = palette.color(QPalette::Active, role), under = palette.color(QPalette::Active, ground);
        const auto channel = [](float over, float below) { return float(tokens::disabledOpacity) * over + float(1 - tokens::disabledOpacity) * below; };
        palette.setColor(QPalette::Disabled, role, QColor::fromRgbF(channel(text.redF(), under.redF()), channel(text.greenF(), under.greenF()), channel(text.blueF(), under.blueF())));
    }
}

void GrassfieldStyle::polish(QWidget *w)
{
    QProxyStyle::polish(w);
    // The pointer's ink, where Fusion does not ask for it.
    if (qobject_cast<QTabBar *>(w) != nullptr || qobject_cast<QHeaderView *>(w) != nullptr)
        w->setAttribute(Qt::WA_Hover);
    if (auto *view = qobject_cast<QAbstractItemView *>(w); view != nullptr && view->viewport() != nullptr)
        view->viewport()->setAttribute(Qt::WA_Hover);
    // The pages of a KDE application's settings (KPageView): KDE writes their names in bold and leaves it to the style to take that back, as Breeze
    // does. A row of a sidebar is in the regular weight (SidebarRow.qml).
    if (w->inherits("KDEPrivate::KPageListView") && w->font().bold()) {
        QFont plain = w->font();
        plain.setBold(false);
        w->setFont(plain);
    }
    // The list of a combo box lies on the panel its window has.
    if (auto *list = qobject_cast<QAbstractItemView *>(w); list != nullptr && w->inherits("QComboBoxListView"))
        list->viewport()->setAutoFillBackground(false);
    // Round corners: a window that lets what is under it show there, one that is not made yet or was made so (Qt takes the style away and gives it
    // back at each change of the theme). An application that made its own menu translucent keeps it.
    const bool tip = isTip(w), list = isComboList(w);
    const bool clear = !w->testAttribute(Qt::WA_WState_Created) || (w->windowHandle() != nullptr && w->windowHandle()->format().hasAlpha());
    if ((tip || list || qobject_cast<QMenu *>(w) != nullptr) && clear && !w->testAttribute(Qt::WA_TranslucentBackground)) {
        w->setAttribute(Qt::WA_TranslucentBackground);
        w->setProperty(kClear, true);
    }
    if (tip)
        w->setContentsMargins(tokens::tipPaddingX - tokens::tipPaddingY, 0, tokens::tipPaddingX - tokens::tipPaddingY, 0);
    if (list) {
        // Above and under the rows a menu's list has PM_MenuVMargin; a field's has none of its own.
        const auto *combo = qobject_cast<const QComboBox *>(w->parentWidget());
        const int ends = combo != nullptr && combo->isEditable() ? tokens::menuPadding : 0;
        w->setContentsMargins(tokens::menuPadding, ends, tokens::menuPadding, ends);
    }
}

void GrassfieldStyle::unpolish(QWidget *w)
{
    if (w->property(kClear).toBool()) {
        w->setAttribute(Qt::WA_TranslucentBackground, false);
        w->setAttribute(Qt::WA_NoSystemBackground, false); // the other attribute the first one sets
        w->setProperty(kClear, QVariant());
    }
    if (isTip(w) || isComboList(w))
        w->setContentsMargins(0, 0, 0, 0);
    if (auto *list = qobject_cast<QAbstractItemView *>(w); list != nullptr && w->inherits("QComboBoxListView"))
        list->viewport()->setAutoFillBackground(true);
    QProxyStyle::unpolish(w);
}

void GrassfieldStyle::polish(QApplication *app)
{
    QProxyStyle::polish(app);
    app->installEventFilter(this);
}

void GrassfieldStyle::unpolish(QApplication *app)
{
    app->removeEventFilter(this);
    QProxyStyle::unpolish(app);
}

// Two things are read, nothing is kept and nothing is taken from the application: Alt, for the underlined letters, and a list or a menu that closes.
bool GrassfieldStyle::eventFilter(QObject *watched, QEvent *event)
{
    switch (event->type()) {
    case QEvent::KeyPress:
    case QEvent::KeyRelease:
        if (watched->isWidgetType() && static_cast<QKeyEvent *>(event)->key() == Qt::Key_Alt)
            showShortcuts(static_cast<QWidget *>(watched)->window(), event->type() == QEvent::KeyPress);
        break;
    case QEvent::WindowDeactivate:
        if (watched->isWidgetType())
            showShortcuts(static_cast<QWidget *>(watched)->window(), false);
        break;
    case QEvent::Hide:
        // Qt never tells a control under an open list that the pointer left it: it would keep the pointer's ink. If the pointer is still on it, its next
        // move says so.
        if (watched->isWidgetType() && static_cast<QWidget *>(watched)->windowType() == Qt::Popup) {
            const QWidget *owner = static_cast<QWidget *>(watched)->parentWidget();
            const QList<QWidget *> inside = owner != nullptr ? owner->window()->findChildren<QWidget *>() : QList<QWidget *>();
            for (QWidget *w : inside) {
                if (w->testAttribute(Qt::WA_UnderMouse) && !w->isWindow()) {
                    w->setAttribute(Qt::WA_UnderMouse, false);
                    w->update();
                }
            }
        }
        break;
    default: break;
    }
    return false;
}

void GrassfieldStyle::showShortcuts(QWidget *window, bool shown)
{
    if (shown == m_altHeld)
        return;
    m_altHeld = shown;
    const QList<QWidget *> inside = window->findChildren<QWidget *>();
    for (QWidget *w : inside) {
        if (w->isVisible())
            w->update();
    }
}

} // namespace grassfield::qtstyle
