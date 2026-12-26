// The render type of the Grassfield apps' static text (ADR-0039 Q5, design polish step 19): native by default, set once in
// each app's main before any window. GRASSFIELD_TEXT_RENDER=qt or =curve picks Qt's distance-field or curve rendering
// instead, for a side-by-side check on a real screen (the owner's 1.25-scale panel showed coarse text on rc1-16, and an
// offscreen grab rasterises every type the same, so only a real window can settle it). Any other value keeps native.
#pragma once

#include <QCoreApplication>
#include <QEvent>
#include <QObject>
#include <QQuickWindow>
#include <QString>

#include <dlfcn.h>

namespace grassfield::apps {

inline QQuickWindow::TextRenderType textRenderType(const QString &value)
{
    if (value == QLatin1String("qt"))
        return QQuickWindow::QtTextRendering;
    if (value == QLatin1String("curve"))
        return QQuickWindow::CurveTextRendering;
    return QQuickWindow::NativeTextRendering;
}

// One weight per role whatever the script (docs/design-system.md section 5; the audit of 2026-12-24, A12-03). Qt asks FreeType to darken
// the stems of the fonts in the CFF format, for a blending it does not do here: at 11 to 16 px the ideograms of Noto Sans CJK, a CFF
// font, came out bold beside the regular Latin of Inter, a TrueType one, which nothing darkens. This turns it off for the calling thread:
// Qt keeps one FreeType library per thread. Qt has no setting for it: qt_getFreetype() is an exported, undocumented function of QtGui, looked
// up at run time; without it, or without FreeType's own function, nothing changes. True when it was applied.
inline bool keepStemsEven()
{
    using Library = void *;
    const auto library = reinterpret_cast<Library (*)()>(dlsym(RTLD_DEFAULT, "_Z14qt_getFreetypev"));
    const auto setProperty = reinterpret_cast<int (*)(Library, const char *, const char *, const void *)>(dlsym(RTLD_DEFAULT, "FT_Property_Set"));
    const unsigned char noDarkening = 1; // FT_Bool
    return library && setProperty && library() && setProperty(library(), "cff", "no-stem-darkening", &noDarkening) == 0;
}

// The same in the thread that draws each window: it makes the fonts at the display's scale itself, so with a library of its own. Before
// each frame's items are read (the signal comes from that thread), and once per thread: a window hidden and shown again may draw from
// another one.
class EvenStemsInWindows : public QObject
{
public:
    using QObject::QObject;

    bool eventFilter(QObject *watched, QEvent *event) override
    {
        if (event->type() == QEvent::PlatformSurface) {
            if (auto *window = qobject_cast<QQuickWindow *>(watched); window && !window->property("evenStems").toBool()) {
                window->setProperty("evenStems", true);
                connect(window, &QQuickWindow::beforeSynchronizing, window, [] {
                    static thread_local const bool done = keepStemsEven();
                    Q_UNUSED(done)
                }, Qt::DirectConnection);
            }
        }
        return QObject::eventFilter(watched, event);
    }
};

// After the QGuiApplication and before any window.
inline void applyTextRenderType()
{
    QQuickWindow::setTextRenderType(textRenderType(qEnvironmentVariable("GRASSFIELD_TEXT_RENDER")));
    keepStemsEven();
    if (auto *app = QCoreApplication::instance())
        app->installEventFilter(new EvenStemsInWindows(app));
}

} // namespace grassfield::apps
