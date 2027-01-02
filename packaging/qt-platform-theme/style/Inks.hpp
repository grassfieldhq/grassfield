#pragma once

// The colours of a control (ADR-0129), made from the palette the application gives it and the tokens of its appearance: nothing is asked of the
// portal here, so an application's own palette and a KDE colour scheme the user chose hold. Made once for a palette, then kept.
#include "QtStyleTokens.hpp"

#include <QtGui/QColor>
#include <QtGui/QPalette>

class QStyleOption;

namespace grassfield::qtstyle {

struct Inks {
    bool dark = false;
    bool contrast = false; // Increase Contrast

    QColor window;
    QColor base;
    QColor button; // opaque: the control fill laid on the window, or the colour the application gave its buttons
    QColor text;
    QColor buttonText;
    QColor secondary;
    QColor onTrack;   // the name of a tab that is not the current one, and the cross of a tab

    // Laid over what is under them.
    QColor fill;      // a track, a field of the dark appearance, a pill on a track in it
    QColor fillOn;    // a tool button that is on
    QColor tabTrack;  // the tabs of documents
    QColor tabPill;
    QColor inactive;  // what is on in a window that is not active
    QColor hover;
    QColor pressed;
    QColor edge;
    QColor offEdge;   // a check box that is off
    QColor separator;
    QColor thumb;
    QColor thumbPressed;

    QColor selection;
    QColor selectionText;
    QColor inactiveSelection;
    QColor accent;
    QColor accentText;
    QColor line;      // the horizon line
    QColor track;
    QColor ring;      // the keyboard focus

    QColor knob;
    QColor knobPressed;
    QColor knobEdge;
    QColor shadow;
    QColor stop;

    // A colour at an opacity.
    static QColor at(const QColor &colour, double opacity);
};

// The inks of a palette, with Increase Contrast or without.
Inks inksOf(const QPalette &palette);
// Those a control is drawn with, before it is dimmed if it is disabled.
Inks inksOf(const QStyleOption *option);

// The contrast of two opaque colours (WCAG).
double contrastOf(const QColor &a, const QColor &b);
// Whether the session asks for Increase Contrast, and whether things may move (Reduce Motion).
bool increaseContrast();
bool reduceMotion();

} // namespace grassfield::qtstyle
