// The side of a window the Grassfield apps draw their capsule on, from the stored `windows.controlsSide` setting (cahier des
// charges R-4.1.5; docs/specs/ui.md, the capsule): "left" (the default) or "right"; anything else reads as "left", as the
// shell's SettingsStore reads it (config/schema/grassfield.schema.json). Each app hands the name to Grassfield.Ui's
// Appearance.controlsSide; the compositor plugin's titlebar follows the same setting (pushed by the shell).
#pragma once

#include <QJsonObject>
#include <QString>

namespace grassfield::apps {

inline QString controlsSideName(const QJsonObject &root)
{
    const QString stored = root.value(QStringLiteral("windows")).toObject().value(QStringLiteral("controlsSide")).toString();
    return stored == QLatin1String("right") ? stored : QStringLiteral("left");
}

} // namespace grassfield::apps
