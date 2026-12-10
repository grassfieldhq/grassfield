// The libadwaita sheet of the session's accent (owner decision Q-26; ui/tools/gen-gtk-themes.py libadwaita_css). libadwaita
// apps read no GTK theme; GTK 4 lays the user's $XDG_CONFIG_HOME/gtk-4.0/gtk.css over them. grassfield-portal-config links that
// file, once, to <runtime>/grassfield-libadwaita/gtk.css; this backend keeps that second link pointing at the sheet of the
// current accent (/usr/share/themes/Grassfield-<accent>/gtk-4.0/libadwaita.css, which holds both appearances), in the runtime
// directory systemd gives its unit (RuntimeDirectory=grassfield-libadwaita, removed when the unit stops). Outside the Grassfield
// session the user's link dangles and GTK skips it: the Omarchy session is left as it is. Never GTK_THEME.
#pragma once

#include <QString>

namespace grassfield::portal {

// The sheet of an accent, as the packages install it.
inline QString libadwaitaSheet(const QString &accentName)
{
    return QStringLiteral("/usr/share/themes/Grassfield-") + accentName + QStringLiteral("/gtk-4.0/libadwaita.css");
}

// Points <dir>/gtk.css at the sheet of `accentName`: a new link made beside it and renamed over it, so GTK never finds it
// missing; nothing is written when it already points there. A directory that is not absolute or does not exist, a gtk.css
// that is not a link (never ours) and an accent name with a slash are refused. True when the link points at the sheet.
bool placeLibadwaitaSheet(const QString &dir, const QString &accentName);

} // namespace grassfield::portal
