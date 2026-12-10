// Qt platform-theme plugin keyed "grassfield" (ADR-0054). Qt's xdgdesktopportal theme sends QFileDialog to the desktop
// portal (Grassfield's Open and Save panels) and takes its base theme (palette, font, colour scheme, icons) from the
// first item of XDG_CURRENT_DESKTOP, lower-cased, which is "grassfield" in this session. This plugin answers that name
// with Qt's own gtk3 theme (fonts, icons, dialogs, hints: the look the session had under QT_QPA_PLATFORMTHEME=gtk3, owner
// decision Q3), with one change: the palette is Grassfield's, made from the tokens (QtPaletteTokens.hpp; ADR-0054 amendment of
// 2026-12-10, the UI audit of 2026-12-09, section 9): the window, view, text, button, placeholder, link, tool tip, selection
// (the accent's) and accent roles of the appearance and accent the Settings portal publishes, followed live. Under the
// Grassfield title bar a Qt app then shows no third palette (Fusion's neutral greys and blue, or Breeze's).
// QPA is private API: this file builds against Qt's private headers and is rebuilt with every Qt minor release.
#include "QtPaletteTokens.hpp"

#include <QtCore/QByteArray>
#include <QtCore/QLoggingCategory>
#include <QtCore/QObject>
#include <QtCore/QStringList>
#include <QtDBus/QDBusArgument>
#include <QtDBus/QDBusConnection>
#include <QtDBus/QDBusMessage>
#include <QtDBus/QDBusMetaType>
#include <QtDBus/QDBusVariant>
#include <QtGui/QColor>
#include <QtGui/QPalette>
#include <qpa/qplatformtheme.h>
#include <qpa/qplatformthemefactory_p.h>
#include <qpa/qplatformthemeplugin.h>
#include <qpa/qwindowsysteminterface.h>

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <memory>

Q_LOGGING_CATEGORY(lcGrassfieldTheme, "grassfield.platformtheme")

namespace {

namespace tk = grassfield::qttheme::tokens;

const QString kPortalService = QStringLiteral("org.freedesktop.portal.Desktop");
const QString kPortalPath = QStringLiteral("/org/freedesktop/portal/desktop");
const QString kSettings = QStringLiteral("org.freedesktop.portal.Settings");
const QString kAppearance = QStringLiteral("org.freedesktop.appearance");
// The portal is asked once when the theme is made (Qt's own portal theme asks it right after, blocking); a portal that does
// not answer within this costs the start no more than it.
constexpr int kPortalTimeoutMs = 1000;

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
// window groupFill, views windowBackground, text, buttons the control fill over the window, placeholder fieldPlaceholder, links
// one blue, selection the accent's selection pair (the light accent and its text colour; color.selectionDark in the dark
// appearance), a window that is not active selects in inactiveSelection with the text colour (R-4.1.8), the accent role the
// accent.
static QPalette grassfieldPalette(bool dark, const tk::Accent &accent)
{
    const tk::Neutrals &n = dark ? tk::kDark : tk::kLight;
    const QColor window = colour(n.window);
    const QColor base = colour(n.base);
    const QColor text = colour(n.text);
    const QColor button = mix(n.window, n.fill, n.fillOpacity);
    const QColor border = mix(n.window, n.border, n.borderOpacity);
    const QColor alternate = mix(n.base, n.fill, n.fillOpacity);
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
        p.setColor(group, QPalette::ToolTipBase, base);
        p.setColor(group, QPalette::ToolTipText, text);
        p.setColor(group, QPalette::PlaceholderText, colour(n.placeholder));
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

// Qt's gtk3 theme for everything but the palette and the colour scheme, which follow the Settings portal (color-scheme and
// accent-color of org.freedesktop.appearance: read once when the theme is made, then at each SettingChanged).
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
            call << QStringList{kAppearance};
            const QDBusMessage reply = bus.call(call, QDBus::Block, kPortalTimeoutMs);
            if (reply.type() == QDBusMessage::ReplyMessage && !reply.arguments().isEmpty()) {
                const auto all = qdbus_cast<QMap<QString, QVariantMap>>(reply.arguments().constFirst());
                const QVariantMap appearance = all.value(kAppearance);
                for (auto it = appearance.cbegin(); it != appearance.cend(); ++it)
                    take(it.key(), it.value());
            }
            bus.connect(kPortalService, kPortalPath, kSettings, QStringLiteral("SettingChanged"), this,
                        SLOT(settingChanged(QString, QString, QDBusVariant)));
        }
        rebuild();
    }

    const QPalette *palette(Palette type = SystemPalette) const override
    {
        // Every widget class takes the system palette: no class keeps a palette of the base theme's.
        return type == SystemPalette ? &m_palette : nullptr;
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
    const QFont *font(Font type = SystemFont) const override { return m_base ? m_base->font(type) : QPlatformTheme::font(type); }
    QVariant themeHint(ThemeHint hint) const override
    {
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
        return m_base ? m_base->contrastPreference() : QPlatformTheme::contrastPreference();
    }
    Qt::MotionPreference motionPreference() const override
    {
        return m_base ? m_base->motionPreference() : QPlatformTheme::motionPreference();
    }

private Q_SLOTS:
    void settingChanged(const QString &ns, const QString &key, const QDBusVariant &value)
    {
        if (ns != kAppearance || !take(key, value.variant()))
            return;
        rebuild();
        QWindowSystemInterface::handleThemeChange();
    }

private:
    // One value of org.freedesktop.appearance: true when it is one the palette depends on and it changed.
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
        return false;
    }
    void rebuild() { m_palette = grassfieldPalette(dark(), accentOf(m_accent, m_accentKnown)); }

    std::unique_ptr<QPlatformTheme> m_base;
    QPalette m_palette;
    bool m_schemeKnown = false;
    bool m_dark = false;
    bool m_accentKnown = false;
    uint32_t m_accent = 0;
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
