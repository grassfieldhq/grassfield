// What the Settings portal backend publishes for the Grassfield settings (ADR-0035 D-8, step 2b). Pure: no bus, no file, no
// clock; unit-tested (tests/unit/portal-settings/tst_portalvalues.cpp).
//
// org.freedesktop.appearance (the portal's own namespace, read by GTK 4, libadwaita, Chromium, Electron, Firefox, Qt):
//   color-scheme   u  1 dark, 2 light (the `appearance` setting; "auto" by the schedule of apps/autoappearance.h)
//   accent-color   (ddd) the accent of `accent.color` in this appearance, sRGB 0..1 (PaletteTokens.hpp, from tokens.json)
//   contrast       u  1 with Increase Contrast, else 0
//   reduced-motion u  1 with Reduce Motion, else 0
// org.gnome.desktop.interface (what GTK 3 reads through the portal when GTK_USE_PORTAL=1, and every Flatpak):
//   gtk-theme         s  Grassfield-<accent>[-hc][-dark]: the generated theme of the accent, Increase Contrast (-hc) and the
//                        appearance (-dark) (ui/tools/gen-gtk-themes.py)
//   color-scheme      s  prefer-dark or prefer-light
//   enable-animations b  not Reduce Motion
//   text-scaling-factor d  accessibility.textSize, 1 to 1.3 (Text Size, docs/design-system.md section 11): GTK multiplies its
//                        font resolution by it
//   cursor-theme      s  the pointer's theme, as the shell asks the compositor for it (shell/platform/Pointer.qml,
//                        ui/Grassfield/Ui/PointerColors.js): grassfield-cursors for the default colours, grassfield-cursors-custom
//                        once its stamps (the theme's and its still twin's) name the stored colours, each with -still under
//                        Reduce Motion (UI audit 2026-12-10, sections 10.3 and 10.5; ADR-0014 amendment 2026-12-10)
//   cursor-size       i  pointer.size, read as the shell reads it (PointerSize.fromStored: rounded, 24 to 96, else 24)
// org.gnome.desktop.peripherals.mouse (GTK 3 and 4, and Qt through its GTK theme):
//   double-click      i  pointer.doubleClickMs, 200 to 1500 (Settings > Mouse > Double-click speed)
// org.gnome.desktop.wm.preferences (GTK 3, GTK 4, libadwaita, Chromium and Firefox through GTK):
//   button-layout     s  windows.controlsSide: "close,minimize,maximize:" on the left (the default), ":close,minimize,maximize"
//                        on the right, the capsule's own order on either side (cahier des charges R-4.1.5, R-4.1.6)
// Every other key falls through to the next backend (x-d-p-gtk): fonts and icons come from the session's dconf.
#pragma once

#include "PaletteTokens.hpp"
#include "autoappearance.h"

#include <QByteArray>
#include <QJsonObject>
#include <QJsonValue>
#include <QRegularExpression>
#include <QString>
#include <QTime>

#include <algorithm>
#include <cmath>
#include <cstdint>

namespace grassfield::portal {

// accessibility.textSize's range in config/schema/grassfield.schema.json (Text Size, 1 to 1.3).
inline constexpr double kTextSizeMin = 1.0;
inline constexpr double kTextSizeMax = 1.3;

// pointer.doubleClickMs' range and default in the schema.
inline constexpr int kDoubleClickMin = 200;
inline constexpr int kDoubleClickMax = 1500;
inline constexpr int kDoubleClickDefault = 400;

// The pointer's rules, shared with the shell (ui/Grassfield/Ui/PointerSize.js and PointerColors.js; tst_portalvalues holds them
// to the same cases).
namespace pointer {
inline constexpr int kMinSize = 24;     // PointerSize.MIN (config/schema/grassfield.schema.json pointer.size)
inline constexpr int kMaxSize = 96;     // PointerSize.MAX
inline constexpr int kDefaultSize = 24; // PointerSize.DEFAULT
inline const QString kDefaultOutline = QStringLiteral("#ffffff"); // PointerColors.DEFAULT_OUTLINE (cursor.outline)
inline const QString kDefaultFill = QStringLiteral("#000000");    // PointerColors.DEFAULT_FILL (cursor.fill)
inline const QString kBaseTheme = QStringLiteral("grassfield-cursors");
inline const QString kCustomTheme = QStringLiteral("grassfield-cursors-custom");
inline const QString kStillSuffix = QStringLiteral("-still");

// A stored colour: lower-case #rrggbb, anything else the fallback (PointerColors.normalize).
inline QString colour(const QJsonValue &value, const QString &fallback)
{
    static const QRegularExpression valid(QStringLiteral("^#[0-9a-fA-F]{6}$"));
    return value.isString() && valid.match(value.toString()).hasMatch() ? value.toString().toLower() : fallback;
}

// The colour key of a pair ("" for the default pair, which has no custom theme; PointerColors.key).
inline QString key(const QString &outline, const QString &fill)
{
    return outline == kDefaultOutline && fill == kDefaultFill ? QString() : outline + QLatin1Char('|') + fill;
}

// The key of the custom theme on disk from its two stamps (PointerColors.parseStamps): both there, one line "#outline #fill"
// each, the same pair; "" otherwise.
inline QString stampKey(const QByteArray &theme, const QByteArray &still)
{
    static const QRegularExpression line(QStringLiteral("^(#[0-9a-fA-F]{6}) (#[0-9a-fA-F]{6})\\s*$"));
    const QString a = QString::fromUtf8(theme).trimmed();
    if (a.isEmpty() || a != QString::fromUtf8(still).trimmed())
        return {};
    const QRegularExpressionMatch m = line.match(a);
    return m.hasMatch() ? key(m.captured(1).toLower(), m.captured(2).toLower()) : QString();
}
} // namespace pointer

// The settings that the portal values depend on, as grassfield.json holds them (config/schema/grassfield.schema.json).
struct Input {
    QString appearance = QStringLiteral("dark");   // dark, light, auto (schema default: dark)
    QString accent = QStringLiteral("multicolor"); // Accent.js NAMES (schema default: multicolor)
    bool controlsRight = false;                    // windows.controlsSide is "right" (schema default: left)
    double textSize = 1.0;                         // accessibility.textSize, kept within the schema's 1 to 1.3
    bool increaseContrast = false;                 // accessibility.increaseContrast
    bool reduceMotion = false;                     // accessibility.reduceMotion
    int pointerSize = pointer::kDefaultSize;       // pointer.size
    QString pointerOutline = pointer::kDefaultOutline; // pointer.outlineColor
    QString pointerFill = pointer::kDefaultFill;       // pointer.fillColor
    int doubleClickMs = kDoubleClickDefault;           // pointer.doubleClickMs
};

struct Values {
    bool dark = true;
    uint32_t accentRgb = 0;  // 0xRRGGBB
    QString accentName;      // the accent the theme name uses (an unknown name reads as multicolor)
    bool controlsRight = false;
    double textScale = 1.0;
    bool increaseContrast = false;
    bool reduceMotion = false;
    QString cursorTheme = pointer::kBaseTheme;
    int cursorSize = pointer::kDefaultSize;
    int doubleClickMs = kDoubleClickDefault;

    uint colorScheme() const { return dark ? 1u : 2u; }
    double red() const { return ((accentRgb >> 16u) & 0xFFu) / 255.0; }
    double green() const { return ((accentRgb >> 8u) & 0xFFu) / 255.0; }
    double blue() const { return (accentRgb & 0xFFu) / 255.0; }
    QString gtkTheme() const
    {
        return QStringLiteral("Grassfield-") + accentName + (increaseContrast ? QStringLiteral("-hc") : QString())
            + (dark ? QStringLiteral("-dark") : QString());
    }
    QString gnomeColorScheme() const { return dark ? QStringLiteral("prefer-dark") : QStringLiteral("prefer-light"); }
    // The capsule's order on its side (R-4.1.5, R-4.1.6): close, minimize, zoom (GTK's "maximize").
    QString buttonLayout() const
    {
        return controlsRight ? QStringLiteral(":close,minimize,maximize") : QStringLiteral("close,minimize,maximize:");
    }
    bool operator==(const Values &other) const
    {
        return dark == other.dark && accentRgb == other.accentRgb && accentName == other.accentName
            && controlsRight == other.controlsRight && textScale == other.textScale
            && increaseContrast == other.increaseContrast && reduceMotion == other.reduceMotion && cursorTheme == other.cursorTheme
            && cursorSize == other.cursorSize && doubleClickMs == other.doubleClickMs;
    }
};

// The settings file's values; a missing or wrong-typed key keeps the schema default, as the shell reads it.
inline Input readInput(const QJsonObject &root)
{
    Input in;
    if (root.value(QStringLiteral("appearance")).isString())
        in.appearance = root.value(QStringLiteral("appearance")).toString();
    const QJsonObject accent = root.value(QStringLiteral("accent")).toObject();
    if (accent.value(QStringLiteral("color")).isString())
        in.accent = accent.value(QStringLiteral("color")).toString();
    // Only "right" moves the controls; any other value keeps the default side, as the shell reads it.
    in.controlsRight = root.value(QStringLiteral("windows")).toObject().value(QStringLiteral("controlsSide")).toString() == QLatin1String("right");
    const QJsonObject accessibility = root.value(QStringLiteral("accessibility")).toObject();
    if (const QJsonValue size = accessibility.value(QStringLiteral("textSize")); size.isDouble() && std::isfinite(size.toDouble()))
        in.textSize = std::clamp(size.toDouble(), kTextSizeMin, kTextSizeMax);
    if (accessibility.value(QStringLiteral("increaseContrast")).isBool())
        in.increaseContrast = accessibility.value(QStringLiteral("increaseContrast")).toBool();
    if (accessibility.value(QStringLiteral("reduceMotion")).isBool())
        in.reduceMotion = accessibility.value(QStringLiteral("reduceMotion")).toBool();
    const QJsonObject pointerObject = root.value(QStringLiteral("pointer")).toObject();
    // PointerSize.fromStored: a number is rounded and kept in the range; anything else (a string, a boolean) is the default.
    const QJsonValue size = pointerObject.value(QStringLiteral("size"));
    if (size.isDouble() && std::isfinite(size.toDouble()))
        in.pointerSize = int(std::clamp(std::round(size.toDouble()), double(pointer::kMinSize), double(pointer::kMaxSize)));
    in.pointerOutline = pointer::colour(pointerObject.value(QStringLiteral("outlineColor")), pointer::kDefaultOutline);
    in.pointerFill = pointer::colour(pointerObject.value(QStringLiteral("fillColor")), pointer::kDefaultFill);
    if (const QJsonValue ms = pointerObject.value(QStringLiteral("doubleClickMs")); ms.isDouble() && std::isfinite(ms.toDouble()))
        in.doubleClickMs = int(std::clamp(std::round(ms.toDouble()), double(kDoubleClickMin), double(kDoubleClickMax)));
    return in;
}

// The pointer's theme: the packaged one for the default colours; the custom one once the theme on disk (`cursorStamp`, its
// stamps' key) is the one of the stored colours (before, the compositor keeps the pointer it had and the apps get the packaged
// theme); the still twin of either under Reduce Motion (PointerColors.themeFor, Pointer.wantedThemeNow).
inline QString cursorTheme(const Input &in, const QString &cursorStamp)
{
    const QString wanted = pointer::key(in.pointerOutline, in.pointerFill);
    const QString theme = !wanted.isEmpty() && wanted == cursorStamp ? pointer::kCustomTheme : pointer::kBaseTheme;
    return in.reduceMotion ? theme + pointer::kStillSuffix : theme;
}

inline Values values(const Input &in, const QTime &now, const QString &cursorStamp = QString())
{
    Values v;
    v.dark = grassfield::apps::isDarkAppearance(in.appearance, now);
    const tokens::Accent *found = &tokens::kAccents[0]; // multicolor: also what an unknown name reads as (Accent.js normalize)
    for (const tokens::Accent &accent : tokens::kAccents) {
        if (in.accent == QLatin1String(accent.name))
            found = &accent;
    }
    v.accentName = QLatin1String(found->name);
    v.accentRgb = v.dark ? found->dark : found->light;
    v.controlsRight = in.controlsRight;
    v.textScale = in.textSize;
    v.increaseContrast = in.increaseContrast;
    v.reduceMotion = in.reduceMotion;
    v.cursorTheme = cursorTheme(in, cursorStamp);
    v.cursorSize = in.pointerSize;
    v.doubleClickMs = in.doubleClickMs;
    return v;
}

// ReadAll's namespace filter: an empty list, or an empty string in it, matches everything; "org.example.*" matches by prefix
// (trailing globbing only, the interface's rule).
inline bool namespaceMatches(const QStringList &patterns, const QString &ns)
{
    if (patterns.isEmpty())
        return true;
    for (const QString &pattern : patterns) {
        if (pattern.isEmpty() || pattern == ns)
            return true;
        if (pattern.endsWith(QLatin1Char('*')) && ns.startsWith(pattern.chopped(1)))
            return true;
    }
    return false;
}

} // namespace grassfield::portal
