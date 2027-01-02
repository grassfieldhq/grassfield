#include "Inks.hpp"

#include "Places.hpp"

#include <QtCore/QtGlobal>
#include <QtGui/QAccessibilityHints>
#include <QtGui/QGuiApplication>
#include <QtGui/QStyleHints>
#include <QtWidgets/QStyleOption>

#include <algorithm>
#include <array>
#include <cmath>

namespace grassfield::qtstyle {

namespace {

QColor colour(uint32_t rgb)
{
    return QColor::fromRgb(QRgb(0xFF000000u | rgb));
}

double luminance(const QColor &c)
{
    const auto channel = [](double v) { return v <= 0.04045 ? v / 12.92 : std::pow((v + 0.055) / 1.055, 2.4); };
    return 0.2126 * channel(c.redF()) + 0.7152 * channel(c.greenF()) + 0.0722 * channel(c.blueF());
}

double of(const tokens::Level &level, bool contrast)
{
    return contrast ? level.contrast : level.normal;
}

// Our accent of this colour in an appearance, or nullptr: an application's or another session's. KDE's colour schemes have no accent apart from the
// selection, and one of the dark appearance may be an accent of the light one (yellow's, green's).
const tokens::Accent *known(const QColor &accent, bool dark)
{
    for (const tokens::Accent &a : tokens::kAccents) {
        if (a.dark != dark)
            continue;
        if (colour(a.accent).rgb() == accent.rgb() || colour(a.selection).rgb() == accent.rgb())
            return &a;
    }
    return nullptr;
}

Inks make(const QPalette &p, bool contrast)
{
    Inks k;
    k.contrast = contrast;
    k.window = p.color(QPalette::Active, QPalette::Window);
    k.base = p.color(QPalette::Active, QPalette::Base);
    k.button = p.color(QPalette::Active, QPalette::Button);
    k.text = p.color(QPalette::Active, QPalette::WindowText);
    k.buttonText = p.color(QPalette::Active, QPalette::ButtonText);
    k.dark = luminance(k.window) < luminance(k.text);
    const tokens::Appearance &a = k.dark ? tokens::kDark : tokens::kLight;
    // The quieter text is the token's with our own text colour, and the one the application leaves in an empty field otherwise; with Increase Contrast
    // there is none (Appearance.qml windowSecondary).
    const bool ours = k.text.rgb() == colour(a.text).rgb();
    k.secondary = contrast ? k.text : ours ? colour(a.textSecondary) : p.color(QPalette::Active, QPalette::PlaceholderText);
    k.onTrack = contrast || !ours ? k.text : colour(a.textOnFill);

    const QColor fill = colour(a.fill), over = colour(a.hover), border = colour(a.border), shadow = colour(a.shadow);
    k.fill = Inks::at(fill, a.fillOpacity);
    k.fillOn = Inks::at(fill, a.fillOpacity * tokens::onFactor);
    k.inactive = Inks::at(fill, a.inactiveFillOpacity);
    // The tabs of documents (apps/files/qml/TabBar.qml).
    k.tabTrack = k.dark ? k.fill : Inks::at(fill, tokens::tabTrackOpacityLight);
    k.tabPill = Inks::at(colour(a.chip), k.dark ? a.fillOpacity : tokens::tabPillOpacityLight);
    k.hover = Inks::at(over, tokens::hoverOpacity);
    k.pressed = Inks::at(over, tokens::pressedOpacity);
    k.edge = Inks::at(border, of(tokens::borderOpacity, contrast));
    k.offEdge = Inks::at(border, of(tokens::offEdgeOpacity, contrast));
    k.separator = Inks::at(colour(a.separator), of(a.separatorOpacity, contrast));
    k.thumb = Inks::at(k.text, contrast ? tokens::thumbPressedOpacity : tokens::thumbOpacity);
    k.thumbPressed = Inks::at(k.text, tokens::thumbPressedOpacity);

    k.selection = p.color(QPalette::Active, QPalette::Highlight);
    k.selectionText = p.color(QPalette::Active, QPalette::HighlightedText);
    k.inactiveSelection = p.color(QPalette::Inactive, QPalette::Highlight);
    k.accent = p.color(QPalette::Active, QPalette::Accent);
    if (const tokens::Accent *one = known(k.accent, k.dark)) {
        k.accent = colour(one->accent);
        k.accentText = colour(one->text);
        k.line = colour(one->line);
    } else {
        // An accent that is not ours: the selection's text where it holds on it, else the palette's text or ground, and the line in
        // the accent while it shows on the window.
        const QColor onAccent = contrastOf(k.text, k.accent) > contrastOf(k.base, k.accent) ? k.text : k.base;
        k.accentText = contrastOf(k.selectionText, k.accent) >= tokens::focusMinContrast ? k.selectionText : onAccent;
        k.line = contrastOf(k.accent, k.window) >= tokens::focusMinContrast ? k.accent : k.text;
    }
    k.track = Inks::at(k.line, of(tokens::trackOpacity, contrast));
    k.ring = contrastOf(k.accent, k.window) >= tokens::focusMinContrast ? k.accent : k.text; // Accent.js focusRing

    k.knob = colour(a.knob);
    k.knobPressed = colour(a.knobPressed);
    k.knobEdge = Inks::at(shadow, of(tokens::borderOpacity, contrast));
    k.shadow = Inks::at(shadow, tokens::knobShadowOpacity);
    k.stop = Inks::at(k.text, tokens::stopOpacity);
    return k;
}

} // namespace

QColor Inks::at(const QColor &colour, double opacity)
{
    QColor c = colour;
    c.setAlphaF(float(colour.alphaF() * std::clamp(opacity, 0.0, 1.0)));
    return c;
}

double contrastOf(const QColor &a, const QColor &b)
{
    const double x = luminance(a), y = luminance(b);
    return (std::max(x, y) + 0.05) / (std::min(x, y) + 0.05);
}

bool increaseContrast()
{
    return qGuiApp != nullptr && QGuiApplication::styleHints()->accessibility()->contrastPreference() == Qt::ContrastPreference::HighContrast;
}

bool reduceMotion()
{
    // Qt::MotionPreference is Qt 6.12; on Qt 6.11 a wait moves.
#if QT_VERSION >= QT_VERSION_CHECK(6, 12, 0)
    return qGuiApp != nullptr && QGuiApplication::styleHints()->accessibility()->motionPreference() == Qt::MotionPreference::ReducedMotion;
#else
    return false;
#endif
}

Inks inksOf(const QPalette &palette)
{
    // A window has a few palettes (its own, its views', a coloured button's); the last ones are kept, the oldest gives its place.
    struct Kept {
        qint64 key = 0;
        bool contrast = false;
        bool filled = false;
        Inks inks;
    };
    thread_local std::array<Kept, 8> kept;
    thread_local size_t next = 0;
    const qint64 key = palette.cacheKey();
    const bool contrast = increaseContrast();
    for (const Kept &k : kept) {
        if (k.filled && k.key == key && k.contrast == contrast)
            return k.inks;
    }
    Kept &k = kept[next];
    next = (next + 1) % kept.size();
    k = {key, contrast, true, make(palette, contrast)};
    return k.inks;
}

Inks inksOf(const QStyleOption *option)
{
    // KDE's QML controls hand one colour for the three groups, the quieter one when the control is disabled: dimmed again it would be too faint.
    const QPalette &p = option->palette;
    const bool quiet = !option->state.testFlag(QStyle::State_Enabled) && isQml(option)
        && p.color(QPalette::Active, QPalette::WindowText) == p.color(QPalette::Disabled, QPalette::WindowText);
    return inksOf(quiet ? QGuiApplication::palette() : p);
}

} // namespace grassfield::qtstyle
