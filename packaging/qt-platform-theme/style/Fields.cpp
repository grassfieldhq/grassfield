// Line edits and the frame of text edits (FieldFrame.qml), spin boxes (SpinBox.qml), combo boxes (ComboBox.qml); ADR-0129.
#include "GrassfieldStyle.hpp"

#include <QtGui/QIcon>

namespace grassfield::qtstyle {

void GrassfieldStyle::drawField(const QStyleOption *o, QPainter *p, const QWidget *w) const
{
    const Inks k = inksOf(o);
    const Brush brush(p, o->state.testFlag(State_Enabled));
    const Grid grid(p);
    const QRectF r = grid.sides(o->rect);
    // The palette's own ground first: an application that turns a field red says something with it.
    plate(p, r, tokens::radiusControl, k.base);
    if (k.dark)
        plate(p, r, tokens::radiusControl, k.fill);
    if (!k.dark || k.contrast)
        edge(p, r, tokens::radiusControl, grid.stroke(tokens::borderWidth), k.edge);
    if (w == nullptr && o->state.testFlag(State_HasFocus))
        innerRing(p, r, tokens::radiusControl, k.ring);
}

void GrassfieldStyle::drawSpinBox(const QStyleOptionSpinBox *o, QPainter *p, const QWidget *w) const
{
    const Inks k = inksOf(o);
    if (o->frame && o->subControls.testFlag(SC_SpinBoxFrame))
        drawField(o, p, w);
    if (o->buttonSymbols == QAbstractSpinBox::NoButtons)
        return;
    const bool enabled = o->state.testFlag(State_Enabled);
    const struct {
        SubControl part;
        QAbstractSpinBox::StepEnabledFlag step;
        Mark sign;
    } steps[] = {{SC_SpinBoxUp, QAbstractSpinBox::StepUpEnabled, Mark::Up}, {SC_SpinBoxDown, QAbstractSpinBox::StepDownEnabled, Mark::Down}};
    for (const auto &[part, step, sign] : steps) {
        if (!o->subControls.testFlag(part))
            continue;
        const bool can = enabled && o->stepEnabled.testFlag(step);
        const QRect half = proxy()->subControlRect(CC_SpinBox, o, part, w);
        const Brush brush(p, can);
        if (can && o->activeSubControls == part && (o->state & (State_MouseOver | State_Sunken))) {
            const QRectF under = Grid(p).sides(half).adjusted(tokens::stepperInset, tokens::stepperInset, -tokens::stepperInset, -tokens::stepperInset);
            plate(p, under, tokens::radiusSmall, o->state.testFlag(State_Sunken) ? k.pressed : k.hover);
        }
        mark(p, half, tokens::chevronSize, sign, k.text);
    }
}

void GrassfieldStyle::drawComboBox(const QStyleOptionComboBox *o, QPainter *p, const QWidget *w) const
{
    const Inks k = inksOf(o);
    const bool enabled = o->state.testFlag(State_Enabled), over = enabled && o->state.testFlag(State_MouseOver);
    const bool open = enabled && (o->state & (State_On | State_Sunken));
    const QRect arrow = proxy()->subControlRect(CC_ComboBox, o, SC_ComboBoxArrow, w);
    if (o->editable) {
        if (o->frame)
            drawField(o, p, w);
        const Brush brush(p, enabled);
        if (open || (over && o->activeSubControls.testFlag(SC_ComboBoxArrow))) {
            const int in = tokens::stepperInset;
            plate(p, Grid(p).sides(arrow).adjusted(in, in, -in, -in), tokens::radiusControl - in, open ? k.pressed : k.hover);
        }
        mark(p, arrow, tokens::chevronSize, Mark::Down, k.text);
        return;
    }
    const Brush brush(p, enabled);
    const Grid grid(p);
    const QRectF r = grid.sides(o->rect);
    if (o->frame)
        plate(p, r, tokens::radiusControl, k.button);
    plate(p, r, tokens::radiusControl, open ? k.pressed : over ? k.hover : QColor(Qt::transparent));
    if (k.contrast && o->frame)
        edge(p, r, tokens::radiusControl, grid.stroke(tokens::borderWidth), k.edge);
    mark(p, arrow, tokens::chevronSize, Mark::UpDown, k.buttonText);
    if (w == nullptr && keyboardHere(o))
        innerRing(p, r, tokens::radiusControl, k.ring);
}

void GrassfieldStyle::drawComboLabel(const QStyleOptionComboBox *o, QPainter *p, const QWidget *w) const
{
    if (o->editable) {
        QProxyStyle::drawControl(CE_ComboBoxLabel, o, p, w); // the icon; the text is the line edit's
        return;
    }
    const Inks k = inksOf(o);
    QRect room = proxy()->subControlRect(CC_ComboBox, o, SC_ComboBoxEditField, w);
    const Brush brush(p, o->state.testFlag(State_Enabled));
    const bool mirrored = o->direction == Qt::RightToLeft;
    if (!o->currentIcon.isNull()) {
        QRect at(room.x(), room.y() + (room.height() - o->iconSize.height()) / 2, o->iconSize.width(), o->iconSize.height());
        o->currentIcon.paint(p, visualRect(o->direction, room, at));
        const int used = o->iconSize.width() + tokens::pad;
        room.adjust(mirrored ? 0 : used, 0, mirrored ? -used : 0, 0);
    }
    p->setPen(k.buttonText);
    p->drawText(room, int(visualAlignment(o->direction, Qt::AlignLeft | Qt::AlignVCenter)) | Qt::TextSingleLine,
                o->fontMetrics.elidedText(o->currentText, Qt::ElideRight, room.width()));
}

} // namespace grassfield::qtstyle
