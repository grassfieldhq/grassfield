// Density of the Grassfield apps for the stored top-level `density` setting (cahier des charges R-5.4, R-8.1; docs/specs/ui.md,
// Density): "comfort" (the default), "compact" or "dense"; anything else reads as "comfort", as the shell's SettingsStore reads
// it (config/schema/grassfield.schema.json). Each app hands the name to Grassfield.Ui's Appearance.density, which picks the
// multiplier from the `density.*` tokens; text keeps its size (Text Size is its own setting).
#pragma once

#include <QString>

namespace grassfield::apps {

inline QString densityName(const QString &stored)
{
    if (stored == QLatin1String("compact") || stored == QLatin1String("dense"))
        return stored;
    return QStringLiteral("comfort");
}

} // namespace grassfield::apps
