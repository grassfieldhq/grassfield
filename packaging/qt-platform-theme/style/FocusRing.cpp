// The keyboard focus ring (R-8.3, FocusRing.qml; ADR-0129): outside the control, in a QFocusFrame, which takes no room and no click. A control shows
// it when the keyboard brought the focus, a field of text whenever it is typed in (TextField.qml).
#include "GrassfieldStyle.hpp"
#include "Places.hpp"

#include <QtGui/QFocusEvent>
#include <QtWidgets/QAbstractButton>
#include <QtWidgets/QAbstractItemView>
#include <QtWidgets/QAbstractSlider>
#include <QtWidgets/QApplication>
#include <QtWidgets/QCheckBox>
#include <QtWidgets/QComboBox>
#include <QtWidgets/QDial>
#include <QtWidgets/QFocusFrame>
#include <QtWidgets/QGroupBox>
#include <QtWidgets/QLineEdit>
#include <QtWidgets/QPlainTextEdit>
#include <QtWidgets/QPushButton>
#include <QtWidgets/QRadioButton>
#include <QtWidgets/QSlider>
#include <QtWidgets/QSpinBox>
#include <QtWidgets/QTabBar>
#include <QtWidgets/QTextEdit>
#include <QtWidgets/QToolButton>

#include <cmath>

namespace grassfield::qtstyle {

namespace {

bool isText(const QWidget *w)
{
    const auto *combo = qobject_cast<const QComboBox *>(w);
    return qobject_cast<const QLineEdit *>(w) != nullptr || qobject_cast<const QAbstractSpinBox *>(w) != nullptr || (combo != nullptr && combo->isEditable())
        || qobject_cast<const QTextEdit *>(w) != nullptr || qobject_cast<const QPlainTextEdit *>(w) != nullptr;
}

bool byKeyboard(Qt::FocusReason reason)
{
    return reason == Qt::TabFocusReason || reason == Qt::BacktabFocusReason || reason == Qt::ShortcutFocusReason;
}

bool inPopup(const QWidget *w)
{
    return w != nullptr && w->window()->windowType() == Qt::Popup;
}

QStyleOptionSlider optionOf(const QAbstractSlider *slider)
{
    QStyleOptionSlider o;
    o.initFrom(slider);
    o.orientation = slider->orientation();
    o.minimum = slider->minimum();
    o.maximum = slider->maximum();
    o.sliderPosition = slider->sliderPosition();
    o.sliderValue = slider->value();
    o.upsideDown = slider->orientation() == Qt::Horizontal ? slider->invertedAppearance() != (o.direction == Qt::RightToLeft) : !slider->invertedAppearance();
    return o;
}

// The band the ring is in: the frame's window is no larger, so what is under the control's middle is not painted again with it.
QRegion band(const QRect &shape, qreal radius)
{
    const int room = ringRoom();
    const int clear = int(std::ceil(radius - (radius + tokens::focusGap) / std::sqrt(2.0))) + 1;
    const QRect inside = shape.adjusted(clear, clear, -clear, -clear);
    const QRegion outside(shape.adjusted(-room, -room, room, room));
    return inside.isValid() ? outside - QRegion(inside) : outside;
}

} // namespace

// The part of a control the ring is round, in the control's own place; empty for what shows the keyboard by itself.
GrassfieldStyle::Shape GrassfieldStyle::focusShape(const QWidget *w) const
{
    const QStyle *style = w->style();
    const qreal control = tokens::radiusControl;
    if (qobject_cast<const QCheckBox *>(w) != nullptr || qobject_cast<const QRadioButton *>(w) != nullptr) {
        QStyleOptionButton o;
        o.initFrom(w);
        const bool round = qobject_cast<const QRadioButton *>(w) != nullptr;
        return {style->subElementRect(round ? SE_RadioButtonIndicator : SE_CheckBoxIndicator, &o, w), round ? tokens::boxSize / 2.0 : tokens::radiusSmall};
    }
    if (const auto *group = qobject_cast<const QGroupBox *>(w)) {
        if (!group->isCheckable())
            return {};
        QStyleOptionGroupBox o;
        o.initFrom(w);
        o.text = group->title();
        o.textAlignment = group->alignment();
        o.subControls = SC_GroupBoxFrame | SC_GroupBoxCheckBox | SC_GroupBoxLabel;
        return {style->subControlRect(CC_GroupBox, &o, SC_GroupBoxCheckBox, w), qreal(tokens::radiusSmall)};
    }
    if (const auto *slider = qobject_cast<const QSlider *>(w)) {
        const QStyleOptionSlider o = optionOf(slider);
        return {style->subControlRect(CC_Slider, &o, SC_SliderHandle, w), tokens::knobHeight / 2.0};
    }
    if (const auto *dial = qobject_cast<const QDial *>(w)) {
        QStyleOptionSlider o = optionOf(dial);
        o.upsideDown = !dial->invertedAppearance();
        o.dialWrapping = dial->wrapping();
        const QRect knob = style->subControlRect(CC_Dial, &o, SC_DialHandle, w);
        return {knob, knob.height() / 2.0};
    }
    if (const auto *tabs = qobject_cast<const QTabBar *>(w)) {
        const QRect tab = tabs->tabRect(tabs->currentIndex());
        return {tab, tabs->documentMode() ? qMin(tab.width(), tab.height()) / 2.0 : control};
    }
    if (const auto *edit = qobject_cast<const QLineEdit *>(w))
        return edit->hasFrame() ? Shape{w->rect(), control} : Shape{};
    if (const auto *spin = qobject_cast<const QAbstractSpinBox *>(w))
        return spin->hasFrame() ? Shape{w->rect(), control} : Shape{};
    if (const auto *area = qobject_cast<const QAbstractScrollArea *>(w)) {
        const bool holds = isText(w) || qobject_cast<const QAbstractItemView *>(w) != nullptr;
        return holds && area->frameShape() != QFrame::NoFrame && !isPane(w) ? Shape{w->rect(), control} : Shape{};
    }
    if (qobject_cast<const QPushButton *>(w) != nullptr || qobject_cast<const QToolButton *>(w) != nullptr || qobject_cast<const QComboBox *>(w) != nullptr)
        return {w->rect(), control};
    return {};
}

void GrassfieldStyle::focusIn(QWidget *w, Qt::FocusReason reason)
{
    if (inPopup(w))
        return; // the list of a combo box, a menu: the control they belong to keeps its ring
    const bool back = reason == Qt::ActiveWindowFocusReason || reason == Qt::PopupFocusReason || reason == Qt::MenuBarFocusReason;
    const bool shown = w != nullptr && (isText(w) || byKeyboard(reason) || (back && m_ringBefore == w));
    m_ringBefore = nullptr;
    const Shape shape = shown ? focusShape(w) : Shape{};
    if (shape.rect.isEmpty()) {
        focusOut(Qt::NoFocusReason);
        return;
    }
    if (m_ring.isNull())
        m_ring = new QFocusFrame(w);
    for (const QMetaObject::Connection &c : std::as_const(m_ringMoves))
        disconnect(c);
    m_ringMoves.clear();
    m_ring->setPalette(w->palette());
    m_ring->setWidget(w);
    // What moves inside a control whose own place does not change: the knob of a slider, the pill of the tabs.
    const auto follow = [this] {
        if (m_ring.isNull() || m_ring->widget() == nullptr)
            return;
        const Shape s = focusShape(m_ring->widget());
        const int room = ringRoom();
        m_ring->setMask(band(s.rect.translated(room, room), s.radius));
        m_ring->update();
    };
    follow();
    if (const auto *slider = qobject_cast<const QAbstractSlider *>(w)) {
        m_ringMoves = {connect(slider, &QAbstractSlider::valueChanged, this, follow), connect(slider, &QAbstractSlider::sliderMoved, this, follow),
                       connect(slider, &QAbstractSlider::rangeChanged, this, follow)};
    } else if (const auto *tabs = qobject_cast<const QTabBar *>(w)) {
        m_ringMoves = {connect(tabs, &QTabBar::currentChanged, this, follow, Qt::QueuedConnection), connect(tabs, &QTabBar::tabMoved, this, follow, Qt::QueuedConnection)};
    }
}

void GrassfieldStyle::focusOut(Qt::FocusReason reason)
{
    QWidget *ringed = m_ring.isNull() ? nullptr : m_ring->widget();
    // Its own menu or its list has the keyboard, or gives it back. Qt names the next one before it says that this one lost it.
    QWidget *next = QApplication::focusWidget();
    if (reason == Qt::PopupFocusReason || inPopup(next) || (next != nullptr && next == ringed)) {
        m_ringBefore = ringed;
        return;
    }
    if (reason == Qt::ActiveWindowFocusReason || reason == Qt::MenuBarFocusReason)
        m_ringBefore = ringed;
    for (const QMetaObject::Connection &c : std::as_const(m_ringMoves))
        disconnect(c);
    m_ringMoves.clear();
    if (!m_ring.isNull())
        m_ring->setWidget(nullptr);
}

void GrassfieldStyle::drawFocusFrame(const QStyleOption *o, QPainter *p, const QWidget *w) const
{
    const auto *frame = qobject_cast<const QFocusFrame *>(w);
    const QWidget *control = frame != nullptr ? frame->widget() : nullptr;
    const Brush brush(p);
    if (control == nullptr) {
        // Painted by something else (KDE's QML controls): the ring of a rectangle, inside it.
        innerRing(p, Grid(p).sides(o->rect), tokens::radiusControl, inksOf(o).ring);
        return;
    }
    const Shape shape = focusShape(control);
    const int room = ringRoom();
    ring(p, Grid(p).sides(shape.rect.translated(room, room)), shape.radius, inksOf(control->window()->palette()).ring);
}

bool GrassfieldStyle::event(QEvent *event)
{
    if (event->type() == QEvent::FocusIn)
        focusIn(QApplication::focusWidget(), static_cast<QFocusEvent *>(event)->reason());
    else if (event->type() == QEvent::FocusOut)
        focusOut(static_cast<QFocusEvent *>(event)->reason());
    return QProxyStyle::event(event);
}

QRegion GrassfieldStyle::focusMask(const QWidget *frame) const
{
    const auto *ring = qobject_cast<const QFocusFrame *>(frame);
    if (ring == nullptr || ring->widget() == nullptr)
        return {};
    const Shape shape = focusShape(ring->widget());
    const int room = ringRoom();
    return band(shape.rect.translated(room, room), shape.radius);
}

} // namespace grassfield::qtstyle
