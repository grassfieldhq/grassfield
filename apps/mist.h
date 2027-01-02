// The Mist of the session for what an app draws in Mist over what is behind its window (grassfield-portal's print sheet: cahier des charges
// R-4.4.1, docs/design-system.md section 4): `material.level` ("mist", the default, "light" or "opaque"), `material.transparency` and
// `accessibility.reduceTransparency`, as the shell's SettingsStore reads them (config/schema/grassfield.schema.json). An app's own
// windows stay opaque.
#pragma once

#include <QJsonObject>
#include <QString>

namespace grassfield::apps {

inline QString mistLevelName(const QJsonObject &root)
{
    const QString stored = root.value(QLatin1String("material")).toObject().value(QLatin1String("level")).toString();
    if (stored == QLatin1String("light") || stored == QLatin1String("opaque"))
        return stored;
    return QStringLiteral("mist");
}

// 0 (opaque: the level, or Reduce Transparency) to 1; -1 when none is stored: the token's default.
inline qreal mistTransparency(const QJsonObject &root)
{
    if (mistLevelName(root) == QLatin1String("opaque") || root.value(QLatin1String("accessibility")).toObject().value(QLatin1String("reduceTransparency")).toBool(false))
        return 0;
    const QJsonValue stored = root.value(QLatin1String("material")).toObject().value(QLatin1String("transparency"));
    return stored.isDouble() ? qBound(0.0, stored.toDouble(), 1.0) : -1;
}

} // namespace grassfield::apps
