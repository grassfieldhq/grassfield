// Qt platform-theme plugin keyed "grassfield" (ADR-0054). Qt's xdgdesktopportal theme sends QFileDialog to the desktop
// portal (Grassfield's Open and Save panels) and takes its base theme (palette, font, colour scheme, icons) from the
// first item of XDG_CURRENT_DESKTOP, lower-cased, which is "grassfield" in this session. This plugin answers that name
// with Qt's own gtk3 theme (fonts, icons, dialogs, hints: the look the session had under QT_QPA_PLATFORMTHEME=gtk3, owner
// decision Q3), with one change: the palette is Grassfield's, made from the tokens (QtPaletteTokens.hpp; ADR-0054 amendment of
// 2026-12-10, the UI audit of 2026-12-09, section 9): the window, view, text, button, placeholder, link, tool tip, selection
// (the accent's) and accent roles of the appearance, accent and contrast the Settings portal publishes, followed live. Under the
// Grassfield title bar a Qt app then shows no third palette (Fusion's neutral greys and blue, or Breeze's). KDE apps also draw
// with KColorScheme, which reads the colour scheme file named by the application property KDE_COLOR_SCHEME_PATH (KF6
// kcolorscheme) and otherwise lets KDE's colour scheme manager apply Breeze: the plugin names Grassfield's scheme of the same
// appearance, accent and contrast (ui/tools/gen-kde-colors.py, installed in grassfield/color-schemes of the data directories)
// and keeps it named, live. The fonts are the base theme's at the session's text size (Accessibility > Display): the portal's
// text-scaling-factor, which GTK and Electron read themselves and Qt does not, multiplies them, live. The widgets are drawn by Grassfield's
// style (ADR-0129, ../style), which the theme names first, with Fusion behind it: Qt takes the first one it finds, unless the application, -style
// or QT_STYLE_OVERRIDE names another. No file of the user's (kdeglobals) is read or written; a scheme the user chose in an app stays.
// QPA is private API: this file builds against Qt's private headers and is rebuilt with every Qt minor release.
#include "QtPaletteTokens.hpp"

#include <QtCore/QByteArray>
#include <QtCore/QCoreApplication>
#include <QtCore/QEvent>
#include <QtCore/QLoggingCategory>
#include <QtCore/QObject>
#include <QtCore/QStandardPaths>
#include <QtCore/QStringList>
#include <QtCore/QVariant>
#include <QtDBus/QDBusArgument>
#include <QtDBus/QDBusConnection>
#include <QtDBus/QDBusMessage>
#include <QtDBus/QDBusMetaType>
#include <QtDBus/QDBusVariant>
#include <QtGui/QColor>
#include <QtGui/QFont>
#include <QtGui/QPalette>
#include <qpa/qplatformtheme.h>
#include <qpa/qplatformthemefactory_p.h>
#include <qpa/qplatformthemeplugin.h>
#include <qpa/qwindowsysteminterface.h>

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <map>
#include <memory>

Q_LOGGING_CATEGORY(lcGrassfieldTheme, "grassfield.platformtheme")

namespace {

namespace tk = grassfield::qttheme::tokens;

const QString kPortalService = QStringLiteral("org.freedesktop.portal.Desktop");
const QString kPortalPath = QStringLiteral("/org/freedesktop/portal/desktop");
const QString kSettings = QStringLiteral("org.freedesktop.portal.Settings");
const QString kAppearance = QStringLiteral("org.freedesktop.appearance");
const QString kContrast = QStringLiteral("contrast");
const QString kReducedMotion = QStringLiteral("reduced-motion");
const QString kInterface = QStringLiteral("org.gnome.desktop.interface");
const QString kTextScale = QStringLiteral("text-scaling-factor");
// What a text size can be: GNOME's own setting goes from half to three times (Grassfield's from 1 to 1.3, portalvalues.h).
constexpr double kTextScaleMin = 0.5;
constexpr double kTextScaleMax = 3.0;
// The application property KColorScheme reads its colour scheme file from (KF6 kcolorscheme: kcolorschemehelpers_p.h
// defaultConfig(), kcolorschememanager.cpp), and where the Grassfield schemes are installed under the data directories.
constexpr char kSchemeProperty[] = "KDE_COLOR_SCHEME_PATH";
const QString kSchemeDir = QStringLiteral("grassfield/color-schemes/");
// The portal is asked once when the theme is made (Qt's own portal theme asks it right after, blocking); a portal that does
// not answer within this costs the start no more than it.
constexpr int kPortalTimeoutMs = 1000;
// The widget styles the theme asks for, the first one that is installed first (ADR-0129).
const QStringList kStyleNames{QStringLiteral("grassfield"), QStringLiteral("Fusion")};

QColor colour(uint32_t rgb)
{
    return QColor::fromRgb(QRgb(0xFF000000u | rgb));
}

// `over` laid on `under` at `amount`, opaque: the shell's overlays (fill, hover, border), as the generated GTK themes make them.
QColor mix(uint32_t under, uint32_t over, double amount)
{
    const QColor a = colour(under);
    const QColor b = colour(over);
    const auto channel = [amount](int x, int y) { return int(std::lround(x * (1 - amount) + y * amount)); };
    return QColor(channel(a.red(), b.red()), channel(a.green(), b.green()), channel(a.blue(), b.blue()));
}

// The accent the portal publishes (the token's exact colour, light or dark), else the default one (multicolor).
const tk::Accent &accentOf(uint32_t rgb, bool known)
{
    for (const tk::Accent &accent : tk::kAccents) {
        if (known && (accent.light == rgb || accent.dark == rgb))
            return accent;
    }
    return tk::kAccents[0];
}

} // namespace

// Grassfield's palette of one appearance and accent (the roles of the generated GTK themes, ui/tools/gen-gtk-themes.py):
// window and views windowBackground (owner decision Q-48: the Grassfield apps' ground) and their alternate rows the fill colour at files.stripeOpacity (Files' stripes), text,
// buttons the control fill over the window, placeholder fieldPlaceholder, links
// one blue, selection the accent's selection pair (the light accent and its text colour; color.selectionDark in the dark
// appearance), a window that is not active selects in inactiveSelection with the text colour (R-4.1.8), the accent role the
// accent. With Increase Contrast, as in the Grassfield apps (Accent.js contrastBoost, TextField.qml): the placeholder is in the
// text colour and the borders at the opacity the token has for it; a disabled text stays quieter than the others.
static QPalette grassfieldPalette(bool dark, bool highContrast, const tk::Accent &accent)
{
    const tk::Neutrals &n = dark ? tk::kDark : tk::kLight;
    const QColor window = colour(n.window);
    const QColor base = colour(n.base);
    const QColor text = colour(n.text);
    const QColor button = mix(n.window, n.fill, n.fillOpacity);
    const QColor border = mix(n.window, n.border, highContrast ? n.borderOpacityContrast : n.borderOpacity);
    const QColor placeholder = highContrast ? text : colour(n.placeholder);
    const QColor alternate = mix(n.base, n.fill, n.stripeOpacity);
    const QColor selection = colour(dark ? accent.selectionDark : accent.light);
    const QColor selectionText = colour(dark ? accent.selectionDarkText : accent.lightText);
    QPalette p;
    for (const QPalette::ColorGroup group : {QPalette::Active, QPalette::Inactive, QPalette::Disabled}) {
        p.setColor(group, QPalette::Window, window);
        p.setColor(group, QPalette::WindowText, text);
        p.setColor(group, QPalette::Base, base);
        p.setColor(group, QPalette::AlternateBase, alternate);
        p.setColor(group, QPalette::Text, text);
        p.setColor(group, QPalette::Button, button);
        p.setColor(group, QPalette::ButtonText, text);
        p.setColor(group, QPalette::BrightText, base);
        p.setColor(group, QPalette::ToolTipBase, colour(n.card));
        p.setColor(group, QPalette::ToolTipText, text);
        p.setColor(group, QPalette::PlaceholderText, placeholder);
        p.setColor(group, QPalette::Link, colour(n.link));
        p.setColor(group, QPalette::LinkVisited, colour(n.link));
        p.setColor(group, QPalette::Light, base);
        p.setColor(group, QPalette::Midlight, button);
        p.setColor(group, QPalette::Mid, border);
        p.setColor(group, QPalette::Dark, border);
        p.setColor(group, QPalette::Shadow, border);
        p.setColor(group, QPalette::Highlight, selection);
        p.setColor(group, QPalette::HighlightedText, selectionText);
        p.setColor(group, QPalette::Accent, colour(dark ? accent.dark : accent.light));
    }
    p.setColor(QPalette::Inactive, QPalette::Highlight, colour(n.inactiveSelection));
    p.setColor(QPalette::Inactive, QPalette::HighlightedText, text);
    for (const QPalette::ColorRole role : {QPalette::WindowText, QPalette::Text, QPalette::ButtonText})
        p.setColor(QPalette::Disabled, role, colour(n.textSecondary));
    p.setColor(QPalette::Disabled, QPalette::Highlight, colour(n.inactiveSelection));
    p.setColor(QPalette::Disabled, QPalette::HighlightedText, text);
    return p;
}

// The same palette on another ground: a surface above the window (a menu, a tool tip) has the cards' (color.*.groupFill), as the GTK themes'.
static QPalette onCard(QPalette p, bool dark)
{
    const QColor card = colour((dark ? tk::kDark : tk::kLight).card);
    for (const QPalette::ColorRole role : {QPalette::Window, QPalette::Base})
        p.setColor(role, card);
    return p;
}

// Qt's gtk3 theme for everything but the widget style, and the palette, the colour scheme, the contrast and the motion preferences, which follow the
// Settings portal (color-scheme, accent-color, contrast and reduced-motion of org.freedesktop.appearance: read once when the theme is made, then at each SettingChanged).
class GrassfieldTheme : public QObject, public QPlatformTheme
{
    Q_OBJECT

public:
    explicit GrassfieldTheme(QPlatformTheme *base)
        : m_base(base)
    {
        qDBusRegisterMetaType<QMap<QString, QVariantMap>>();
        QDBusConnection bus = QDBusConnection::sessionBus();
        if (bus.isConnected()) {
            QDBusMessage call = QDBusMessage::createMethodCall(kPortalService, kPortalPath, kSettings, QStringLiteral("ReadAll"));
            call << QStringList{kAppearance, kInterface};
            const QDBusMessage reply = bus.call(call, QDBus::Block, kPortalTimeoutMs);
            if (reply.type() == QDBusMessage::ReplyMessage && !reply.arguments().isEmpty()) {
                const auto all = qdbus_cast<QMap<QString, QVariantMap>>(reply.arguments().constFirst());
                const QVariantMap appearance = all.value(kAppearance);
                for (auto it = appearance.cbegin(); it != appearance.cend(); ++it)
                    take(it.key(), it.value());
                takeTextScale(all.value(kInterface).value(kTextScale));
            }
            bus.connect(kPortalService, kPortalPath, kSettings, QStringLiteral("SettingChanged"), this,
                        SLOT(settingChanged(QString, QString, QDBusVariant)));
        }
        rebuild();
        // KColorScheme's file is published before any KDE code asks for it (KDE's colour scheme manager applies Breeze when it
        // finds the property empty), and watched: the manager empties it at each change of Qt's colour scheme or contrast
        // preference, and the filter puts Grassfield's back at once, before anything is painted.
        if (QCoreApplication *app = QCoreApplication::instance()) {
            publishScheme(app);
            app->installEventFilter(this);
        }
    }

    const QPalette *palette(Palette type = SystemPalette) const override
    {
        // Every other widget class takes the system palette: no class keeps a palette of the base theme's.
        switch (type) {
        case SystemPalette: return &m_palette;
        case MenuPalette:
        case ToolTipPalette: return &m_cardPalette;
        default: return nullptr;
        }
    }
    Qt::ColorScheme colorScheme() const override
    {
        if (m_schemeKnown)
            return m_dark ? Qt::ColorScheme::Dark : Qt::ColorScheme::Light;
        return m_base ? m_base->colorScheme() : QPlatformTheme::colorScheme();
    }
    bool dark() const { return colorScheme() == Qt::ColorScheme::Dark; }

    QPlatformMenuItem *createPlatformMenuItem() const override
    {
        return m_base ? m_base->createPlatformMenuItem() : QPlatformTheme::createPlatformMenuItem();
    }
    QPlatformMenu *createPlatformMenu() const override
    {
        return m_base ? m_base->createPlatformMenu() : QPlatformTheme::createPlatformMenu();
    }
    QPlatformMenuBar *createPlatformMenuBar() const override
    {
        return m_base ? m_base->createPlatformMenuBar() : QPlatformTheme::createPlatformMenuBar();
    }
    void showPlatformMenuBar() override
    {
        if (m_base)
            m_base->showPlatformMenuBar();
    }
    bool usePlatformNativeDialog(DialogType type) const override
    {
        return m_base ? m_base->usePlatformNativeDialog(type) : QPlatformTheme::usePlatformNativeDialog(type);
    }
    QPlatformDialogHelper *createPlatformDialogHelper(DialogType type) const override
    {
        return m_base ? m_base->createPlatformDialogHelper(type) : QPlatformTheme::createPlatformDialogHelper(type);
    }
#ifndef QT_NO_SYSTEMTRAYICON
    QPlatformSystemTrayIcon *createPlatformSystemTrayIcon() const override
    {
        return m_base ? m_base->createPlatformSystemTrayIcon() : QPlatformTheme::createPlatformSystemTrayIcon();
    }
#endif
    // The base theme's font at the text size. The scaled copies live as long as the theme: Qt keeps the pointer, and asks again
    // after a theme change.
    const QFont *font(Font type = SystemFont) const override
    {
        const QFont *plain = m_base ? m_base->font(type) : QPlatformTheme::font(type);
        // A kind of widget whose font is the application's has none of its own: Qt Widgets keeps those it is given for a kind (a label's, a button's)
        // from the start to the end, and a text size that changes later would not reach them.
        if (m_base && plain != nullptr && type != SystemFont && type != FixedFont) {
            const QFont *system = m_base->font(SystemFont);
            if (system != nullptr && *plain == *system)
                return nullptr;
        }
        if (plain == nullptr || m_textScale == 1.0)
            return plain;
        // Never a default QFont: its constructor asks for the application's font, under the lock Qt holds while it asks for this one.
        QFont &scaled = m_fonts.insert_or_assign(type, *plain).first->second;
        if (plain->pointSizeF() > 0)
            scaled.setPointSizeF(plain->pointSizeF() * m_textScale);
        else if (plain->pixelSize() > 0)
            scaled.setPixelSize(int(std::lround(plain->pixelSize() * m_textScale)));
        return &scaled;
    }
    QVariant themeHint(ThemeHint hint) const override
    {
        if (hint == StyleNames)
            return kStyleNames;
        return m_base ? m_base->themeHint(hint) : QPlatformTheme::themeHint(hint);
    }
    QPixmap standardPixmap(StandardPixmap sp, const QSizeF &size) const override
    {
        return m_base ? m_base->standardPixmap(sp, size) : QPlatformTheme::standardPixmap(sp, size);
    }
    QIcon fileIcon(const QFileInfo &fileInfo, IconOptions iconOptions = {}) const override
    {
        return m_base ? m_base->fileIcon(fileInfo, iconOptions) : QPlatformTheme::fileIcon(fileInfo, iconOptions);
    }
    QIconEngine *createIconEngine(const QString &iconName) const override
    {
        return m_base ? m_base->createIconEngine(iconName) : QPlatformTheme::createIconEngine(iconName);
    }
#if QT_CONFIG(shortcut)
    QList<QKeySequence> keyBindings(QKeySequence::StandardKey key) const override
    {
        return m_base ? m_base->keyBindings(key) : QPlatformTheme::keyBindings(key);
    }
    QKeySequence standardButtonShortcut(int button) const override
    {
        return m_base ? m_base->standardButtonShortcut(button) : QPlatformTheme::standardButtonShortcut(button);
    }
#endif
    QString standardButtonText(int button) const override
    {
        return m_base ? m_base->standardButtonText(button) : QPlatformTheme::standardButtonText(button);
    }
    void requestColorScheme(Qt::ColorScheme scheme) override
    {
        if (m_base)
            m_base->requestColorScheme(scheme);
    }
    Qt::ContrastPreference contrastPreference() const override
    {
        if (m_highContrast)
            return Qt::ContrastPreference::HighContrast;
        return m_base ? m_base->contrastPreference() : QPlatformTheme::contrastPreference();
    }
    // Qt::MotionPreference is Qt 6.12; keep the plugin building on Qt 6.11.
#if QT_VERSION >= QT_VERSION_CHECK(6, 12, 0)
    Qt::MotionPreference motionPreference() const override
    {
        if (m_reducedMotion)
            return Qt::MotionPreference::ReducedMotion;
        return m_base ? m_base->motionPreference() : QPlatformTheme::motionPreference();
    }
#endif

    // Only the application's dynamic property changes are looked at (one comparison per event otherwise): when the property is
    // emptied (KDE's colour scheme manager does it at each change of Qt's colour scheme or contrast preference, and for its
    // "Default" entry), Grassfield's scheme is named again, synchronously, so no KColorScheme reads Breeze in between.
    bool eventFilter(QObject *watched, QEvent *event) override
    {
        if (event->type() == QEvent::DynamicPropertyChange && watched == QCoreApplication::instance()
            && static_cast<QDynamicPropertyChangeEvent *>(event)->propertyName() == kSchemeProperty
            && watched->property(kSchemeProperty).toString().isEmpty()) {
            publishScheme(watched);
        }
        return false;
    }

private Q_SLOTS:
    void settingChanged(const QString &ns, const QString &key, const QDBusVariant &value)
    {
        if (ns == kInterface && key == kTextScale) {
            // Qt reads the theme's fonts again on a theme change, for what is made after it; what is on the screen follows an
            // application font change, which Qt sends for a font set by the application only.
            QCoreApplication *app = QCoreApplication::instance();
            if (takeTextScale(value.variant()) && app != nullptr) {
                QWindowSystemInterface::handleThemeChange<QWindowSystemInterface::SynchronousDelivery>();
                QEvent changed(QEvent::ApplicationFontChange);
                QCoreApplication::sendEvent(app, &changed);
            }
            return;
        }
        if (ns != kAppearance || !take(key, value.variant()))
            return;
        rebuild();
        // The new scheme is named before Qt hands the new palette to the widgets, so KDE code reading KColorScheme on the
        // palette change gets the scheme of the same appearance and accent.
        if (QCoreApplication *app = QCoreApplication::instance())
            publishScheme(app);
        QWindowSystemInterface::handleThemeChange();
    }

private:
    // One value of org.freedesktop.appearance: true when the theme follows it and it changed.
    bool take(const QString &key, const QVariant &value)
    {
        if (key == QLatin1String("color-scheme")) {
            const uint scheme = value.toUInt();
            const bool known = scheme == 1 || scheme == 2;
            const bool changed = known != m_schemeKnown || (known && (scheme == 1) != m_dark);
            m_schemeKnown = known;
            m_dark = scheme == 1;
            return changed;
        }
        if (key == QLatin1String("accent-color")) {
            double red = 0, green = 0, blue = 0;
            const QDBusArgument argument = value.value<QDBusArgument>();
            argument.beginStructure();
            argument >> red >> green >> blue;
            argument.endStructure();
            const auto byte = [](double v) { return uint32_t(std::lround(std::clamp(v, 0.0, 1.0) * 255)); };
            const uint32_t rgb = (byte(red) << 16u) | (byte(green) << 8u) | byte(blue);
            const bool changed = !m_accentKnown || rgb != m_accent;
            m_accent = rgb;
            m_accentKnown = true;
            return changed;
        }
        if (key == kContrast) {
            const bool high = value.toUInt() == 1;
            const bool changed = high != m_highContrast;
            m_highContrast = high;
            return changed;
        }
        if (key == kReducedMotion) {
            const bool reduced = value.toUInt() == 1;
            const bool changed = reduced != m_reducedMotion;
            m_reducedMotion = reduced;
            return changed;
        }
        return false;
    }
    // The text size: true when it changed. Anything that is no such number is 1.
    bool takeTextScale(const QVariant &value)
    {
        bool number = false;
        double scale = value.toDouble(&number);
        scale = number && scale >= kTextScaleMin && scale <= kTextScaleMax ? scale : 1.0;
        if (scale == m_textScale)
            return false;
        m_textScale = scale;
        return true;
    }
    void rebuild()
    {
        m_palette = grassfieldPalette(dark(), m_highContrast, accentOf(m_accent, m_accentKnown));
        m_cardPalette = onCard(m_palette, dark());
    }

    // The Grassfield KDE colour scheme of the current appearance, accent and contrast (gen-kde-colors.py names them as the GTK
    // themes: Grassfield-<accent>[-hc][-dark].colors), found in the data directories; empty when it is not installed.
    QString schemePath() const
    {
        const QString name = QStringLiteral("Grassfield-") + QLatin1String(accentOf(m_accent, m_accentKnown).name)
            + (m_highContrast ? QStringLiteral("-hc") : QString()) + (dark() ? QStringLiteral("-dark") : QString())
            + QStringLiteral(".colors");
        return QStandardPaths::locate(QStandardPaths::GenericDataLocation, kSchemeDir + name);
    }
    // Names the scheme in the application's property unless the property names a scheme that is not Grassfield's (one the
    // user chose in the app's colour scheme menu, which KDE's manager applies itself): that choice stays.
    void publishScheme(QObject *app)
    {
        const QString current = app->property(kSchemeProperty).toString();
        if (!current.isEmpty() && current != m_schemePath)
            return;
        const QString path = schemePath();
        if (path.isEmpty()) {
            if (!m_schemeMissingSaid)
                qCWarning(lcGrassfieldTheme) << "Grassfield's KDE colour schemes are not installed; KDE apps keep their own colours";
            m_schemeMissingSaid = true;
            return;
        }
        m_schemePath = path;
        if (current != path)
            app->setProperty(kSchemeProperty, path);
    }

    std::unique_ptr<QPlatformTheme> m_base;
    QPalette m_palette;
    QPalette m_cardPalette;
    bool m_schemeKnown = false;
    bool m_dark = false;
    bool m_accentKnown = false;
    uint32_t m_accent = 0;
    bool m_highContrast = false;
    bool m_reducedMotion = false;
    QString m_schemePath;
    bool m_schemeMissingSaid = false;
    double m_textScale = 1.0;
    mutable std::map<Font, QFont> m_fonts;
};

class GrassfieldThemePlugin : public QPlatformThemePlugin
{
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QPlatformThemeFactoryInterface_iid FILE "grassfield-theme.json")

public:
    QPlatformTheme *create(const QString &key, const QStringList &) override
    {
        if (key.compare(QLatin1String("grassfield"), Qt::CaseInsensitive) != 0) {
            return nullptr;
        }
        // Qt appends the platform's theme names (on Wayland the XDG_CURRENT_DESKTOP items) after QT_QPA_PLATFORMTHEME, so every Wayland
        // Qt process of the session asks for "grassfield" when the variable is unset or names a theme that failed. The plugin serves
        // the portal theme only: with any other value it declines before GTK is touched.
        if (qgetenv("QT_QPA_PLATFORMTHEME") != QByteArrayLiteral("xdgdesktopportal")) {
            return nullptr;
        }
        QPlatformTheme *base = QPlatformThemeFactory::create(QStringLiteral("gtk3"));
        if (base == nullptr) {
            // Never silent: the palette stays Grassfield's, the rest falls back to Qt's generic theme ("Sans Serif 9"). The usual
            // cause is the absence of a GDK display, as offscreen or on a bare TTY.
            qCWarning(lcGrassfieldTheme) << "Qt's gtk3 platform theme did not load; the base theme falls back to Qt's generic one";
        }
        return new GrassfieldTheme(base);
    }
};

#include "GrassfieldThemePlugin.moc"
