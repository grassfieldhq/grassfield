// Test fixture for the Grassfield KDE colour schemes (tests/integration/qt_platform_theme.sh, section K): what a KDE application
// draws with KColorScheme under its platform theme. It does what KWrite, Kate and Dolphin do at start, KColorSchemeManager::instance()
// (KDE's colour scheme manager, which applies Breeze when no scheme is named), then prints `key=value` lines:
//   scheme-path       the application property KDE_COLOR_SCHEME_PATH (the file KColorScheme reads)
//   view-bg, view-fg, view-alt, view-inactive, view-link, view-negative, view-neutral, view-positive, window-bg, window-fg,
//   button-bg, header-bg, tooltip-bg, selection-bg, selection-fg, inactive-selection-bg, inactive-selection-fg, focus, hover
//                     KColorScheme's colours (Active state unless named inactive)
//   palette-window, palette-base, palette-highlight   the application palette
//   --follow SECONDS  then runs the event loop for that long and, at each application palette change, records the view ground
//                     KColorScheme gives at that moment (`palette-change-view-bg=`, a list) and each value the property takes
//                     (`scheme-trace=`, a list, "-" for empty); at the end prints the lines above again after `---`.
#include <KColorScheme>
#include <KColorSchemeManager>
#include <QtCore/QByteArrayView>
#include <QtCore/QDeadlineTimer>
#include <QtCore/QStringList>
#include <QtCore/QThread>
#include <QtGui/QPalette>
#include <QtWidgets/QApplication>
#include <cstdio>

namespace {

QString hex(const QColor &c)
{
    return c.name();
}

void print(const char *key, const QColor &c)
{
    std::printf("%s=%s\n", key, hex(c).toUtf8().constData());
}

void dump()
{
    std::printf("scheme-path=%s\n", qApp->property("KDE_COLOR_SCHEME_PATH").toString().toUtf8().constData());
    const KColorScheme view(QPalette::Active, KColorScheme::View);
    const KColorScheme window(QPalette::Active, KColorScheme::Window);
    const KColorScheme button(QPalette::Active, KColorScheme::Button);
    const KColorScheme header(QPalette::Active, KColorScheme::Header);
    const KColorScheme tooltip(QPalette::Active, KColorScheme::Tooltip);
    const KColorScheme selection(QPalette::Active, KColorScheme::Selection);
    const KColorScheme inactiveSelection(QPalette::Inactive, KColorScheme::Selection);
    print("view-bg", view.background().color());
    print("view-fg", view.foreground().color());
    print("view-alt", view.background(KColorScheme::AlternateBackground).color());
    print("view-inactive", view.foreground(KColorScheme::InactiveText).color());
    print("view-link", view.foreground(KColorScheme::LinkText).color());
    print("view-negative", view.foreground(KColorScheme::NegativeText).color());
    print("view-neutral", view.foreground(KColorScheme::NeutralText).color());
    print("view-positive", view.foreground(KColorScheme::PositiveText).color());
    print("window-bg", window.background().color());
    print("window-fg", window.foreground().color());
    print("button-bg", button.background().color());
    print("header-bg", header.background().color());
    print("tooltip-bg", tooltip.background().color());
    print("selection-bg", selection.background().color());
    print("selection-fg", selection.foreground().color());
    print("inactive-selection-bg", inactiveSelection.background().color());
    print("inactive-selection-fg", inactiveSelection.foreground().color());
    print("focus", view.decoration(KColorScheme::FocusColor).color());
    print("hover", view.decoration(KColorScheme::HoverColor).color());
    const QPalette p = qApp->palette();
    print("palette-window", p.color(QPalette::Window));
    print("palette-base", p.color(QPalette::Base));
    print("palette-highlight", p.color(QPalette::Highlight));
    std::fflush(stdout);
}

// Records what KColorScheme gives at each palette change, and each value of the property.
class Watcher : public QObject
{
public:
    QStringList paletteChanges;
    QStringList trace;

protected:
    bool eventFilter(QObject *watched, QEvent *event) override
    {
        if (watched == qApp && event->type() == QEvent::ApplicationPaletteChange)
            paletteChanges << hex(KColorScheme(QPalette::Active, KColorScheme::View).background().color());
        if (watched == qApp && event->type() == QEvent::DynamicPropertyChange
            && static_cast<QDynamicPropertyChangeEvent *>(event)->propertyName() == "KDE_COLOR_SCHEME_PATH") {
            const QString v = qApp->property("KDE_COLOR_SCHEME_PATH").toString();
            trace << (v.isEmpty() ? QStringLiteral("-") : v.section(QLatin1Char('/'), -1));
        }
        return false;
    }
};

} // namespace

int main(int argc, char **argv)
{
    QApplication app(argc, argv);
    Watcher watcher;
    app.installEventFilter(&watcher);
    KColorSchemeManager::instance();
    // The portal theme and the base theme settle in the first turns of the event loop.
    QDeadlineTimer settle(800);
    while (!settle.hasExpired()) {
        QCoreApplication::processEvents(QEventLoop::AllEvents, 50);
        QThread::msleep(20);
    }
    dump();
    const QStringList args = app.arguments();
    const int follow = args.indexOf(QStringLiteral("--follow"));
    if (follow >= 0 && follow + 1 < args.size()) {
        watcher.paletteChanges.clear();
        watcher.trace.clear();
        QDeadlineTimer deadline(args.at(follow + 1).toInt() * 1000);
        while (!deadline.hasExpired()) {
            QCoreApplication::processEvents(QEventLoop::AllEvents, 50);
            QThread::msleep(20);
        }
        std::printf("---\npalette-change-view-bg=%s\nscheme-trace=%s\n", watcher.paletteChanges.join(QLatin1Char(',')).toUtf8().constData(),
                    watcher.trace.join(QLatin1Char(',')).toUtf8().constData());
        dump();
    }
    return 0;
}
