// Push buttons (Button.qml), tool buttons (ToolButton.qml), check boxes and radio buttons (CheckBox.qml, RadioButton.qml); ADR-0129.
#include "GrassfieldStyle.hpp"
#include "Places.hpp"

#include <QtWidgets/QWidget>

#include <cmath>

namespace grassfield::qtstyle {

namespace {

bool has(const QStyleOption *o, QStyle::StateFlag flag)
{
    return o->state.testFlag(flag);
}

// The pointer's ink on a control that answers it.
QColor pointerInk(const QStyleOption *o, const Inks &k)
{
    if (!has(o, QStyle::State_Enabled))
        return Qt::transparent;
    return has(o, QStyle::State_Sunken) ? k.pressed : has(o, QStyle::State_MouseOver) ? k.hover : Qt::transparent;
}

// The button a KDE QML app puts forward: it has no name for it in the option, which says only that it has the focus.
bool putForward(const QStyleOption *o)
{
    if (!isQml(o))
        return false;
    const auto *control = o->styleObject->property("control").value<QObject *>();
    return control != nullptr && control->property("highlighted").toBool();
}

// What the button is filled with in the selection's colour: the default one, and one that is on, while the window is active.
bool filled(const QStyleOptionButton *o)
{
    const bool primary = (o->features.testFlag(QStyleOptionButton::DefaultButton) || putForward(o)) && !o->features.testFlag(QStyleOptionButton::Flat);
    return has(o, QStyle::State_Active) && (primary || has(o, QStyle::State_On));
}

template <typename Option> void ink(Option *o, const QColor &text)
{
    o->palette.setColor(QPalette::ButtonText, text);
    o->palette.setColor(QPalette::WindowText, text);
}

} // namespace

void GrassfieldStyle::drawButton(const QStyleOptionButton *o, QPainter *p, const QWidget *w) const
{
    const Inks k = inksOf(o);
    const Brush brush(p, has(o, State_Enabled));
    const Grid grid(p);
    const QRectF r = grid.sides(o->rect);
    const bool accent = filled(o), flat = o->features.testFlag(QStyleOptionButton::Flat);
    if (accent || !flat)
        plate(p, r, tokens::radiusControl, accent ? k.selection : k.button);
    if (has(o, State_On) && !accent)
        plate(p, r, tokens::radiusControl, k.inactive);
    plate(p, r, tokens::radiusControl, pointerInk(o, k));
    if (k.contrast && (accent || !flat))
        edge(p, r, tokens::radiusControl, grid.stroke(tokens::borderWidth), k.edge);
    if (o->features.testFlag(QStyleOptionButton::HasMenu)) {
        const QRect lane(o->rect.right() + 1 - tokens::pad - tokens::chevronSize, o->rect.y(), tokens::chevronSize, o->rect.height());
        mark(p, visualRect(o->direction, o->rect, lane), tokens::chevronSize, Mark::Down, accent ? k.selectionText : k.buttonText);
    }
    if (w == nullptr && keyboardHere(o))
        innerRing(p, r, tokens::radiusControl, accent ? k.selectionText : k.ring);
}

void GrassfieldStyle::drawButtonLabel(const QStyleOptionButton *o, QPainter *p, const QWidget *w) const
{
    const Inks k = inksOf(o);
    QStyleOptionButton label = undimmed(*o);
    ink(&label, filled(o) ? k.selectionText : k.buttonText);
    const Brush brush(p, has(o, State_Enabled));
    QProxyStyle::drawControl(CE_PushButtonLabel, &label, p, w);
}

void GrassfieldStyle::drawToolPlate(const QStyleOption *o, QPainter *p) const
{
    const Inks k = inksOf(o);
    const Brush brush(p, has(o, State_Enabled));
    const Grid grid(p);
    const QRectF r = grid.sides(o->rect);
    const bool raised = !has(o, State_AutoRaise), on = has(o, State_On);
    // One that looks like a button at rest shows that it is on as a button does; one in a bar with the quieter plate of ToolButton.
    const bool accent = raised && on && has(o, State_Active);
    if (raised)
        plate(p, r, tokens::radiusControl, accent ? k.selection : k.button);
    if (on && !accent)
        plate(p, r, tokens::radiusControl, k.fillOn);
    plate(p, r, tokens::radiusControl, pointerInk(o, k));
    if (k.contrast && (raised || on))
        edge(p, r, tokens::radiusControl, grid.stroke(tokens::borderWidth), k.edge);
}

void GrassfieldStyle::drawToolButton(const QStyleOptionToolButton *o, QPainter *p, const QWidget *w) const
{
    const Inks k = inksOf(o);
    const bool split = o->features.testFlag(QStyleOptionToolButton::MenuButtonPopup);
    const bool menu = split || o->features.testFlag(QStyleOptionToolButton::HasMenu);
    const bool enabled = has(o, State_Enabled), down = has(o, State_Sunken);
    const QRect button = proxy()->subControlRect(CC_ToolButton, o, SC_ToolButton, w);
    const QRect lane = proxy()->subControlRect(CC_ToolButton, o, SC_ToolButtonMenu, w);

    // One plate for the two halves; only the half under the finger is pressed.
    QStyleOption whole(*o);
    if (split)
        whole.state.setFlag(State_Sunken, false);
    drawToolPlate(&whole, p);
    const bool accent = !has(o, State_AutoRaise) && has(o, State_On) && has(o, State_Active);
    const QColor text = accent ? k.selectionText : k.buttonText;
    {
        const Brush brush(p, enabled);
        const Grid grid(p);
        const QRectF r = grid.sides(o->rect);
        if (split && down) {
            p->save();
            p->setClipRect(grid.sides(o->activeSubControls.testFlag(SC_ToolButtonMenu) ? lane : button), Qt::IntersectClip);
            plate(p, r, tokens::radiusControl, k.pressed);
            p->restore();
        }
        if (split && (!has(o, State_AutoRaise) || (enabled && has(o, State_MouseOver)))) {
            const qreal x = o->direction == Qt::RightToLeft ? lane.right() + 1 : lane.left();
            p->fillRect(grid.box({x, o->rect.y() + (o->rect.height() - tokens::dividerHeight) / 2.0, grid.hairline(), tokens::dividerHeight}), k.separator);
        }
        if (menu && lane.width() >= tokens::chevronSize / 2)
            mark(p, lane, qMin(lane.width(), tokens::chevronSize), Mark::Down, text);
        if (w == nullptr && keyboardHere(o))
            innerRing(p, r, tokens::radiusControl, k.ring);
    }

    QStyleOptionToolButton label = undimmed(*o);
    ink(&label, text);
    label.rect = button;
    const Brush brush(p, enabled);
    QProxyStyle::drawControl(CE_ToolButtonLabel, &label, p, w);
}

void GrassfieldStyle::drawBox(const QStyleOption *o, QPainter *p, const QWidget *w, bool round, bool onRow) const
{
    const Inks k = inksOf(o);
    const bool some = has(o, State_NoChange), on = has(o, State_On) || some;
    // A view without the keyboard says that its rows are not active; its boxes are, while the window is.
    const bool active = onRow && w != nullptr ? w->isActiveWindow() : has(o, State_Active);
    const bool onPlate = onRow && has(o, State_Selected) && has(o, State_Active); // a selected row: in its text colour
    const bool accent = on && active;
    const Brush brush(p, has(o, State_Enabled));
    const Grid grid(p);
    const QRectF r = grid.centred(o->rect, {tokens::boxSize, tokens::boxSize});
    const qreal radius = round ? r.width() / 2 : tokens::radiusSmall, line = grid.stroke(tokens::borderWidth);
    plate(p, r, radius, accent ? k.selection : onPlate ? Inks::at(k.selectionText, k.fill.alphaF()) : k.fill);
    plate(p, r, radius, pointerInk(o, k));
    if (onPlate)
        edge(p, r, radius, line, on ? k.selectionText : Inks::at(k.selectionText, k.offEdge.alphaF()));
    else if (!accent || k.contrast)
        edge(p, r, radius, line, accent ? k.edge : k.offEdge);
    const QColor sign = accent || onPlate ? k.selectionText : k.text;
    if (on && !round) {
        mark(p, r, tokens::boxSize - 2 * tokens::markInset, some ? Mark::Dash : Mark::Check, sign);
    } else if (on) {
        // A third of the disc, with the same room on every side (RadioButton.qml).
        const int disc = int(std::lround(r.width() / grid.hairline()));
        const int third = int(std::lround(disc / 3.0)), dot = third + (disc - third) % 2;
        const qreal size = dot * grid.hairline();
        plate(p, {r.x() + (r.width() - size) / 2, r.y() + (r.height() - size) / 2, size, size}, size / 2, sign);
    }
    if (w == nullptr && !onRow && keyboardHere(o))
        innerRing(p, r, radius, k.ring);
}

void GrassfieldStyle::drawBoxLabel(ControlElement element, const QStyleOptionButton *o, QPainter *p, const QWidget *w) const
{
    const QStyleOptionButton label = undimmed(*o);
    const Brush brush(p, has(o, State_Enabled));
    QProxyStyle::drawControl(element, &label, p, w);
}

} // namespace grassfield::qtstyle
