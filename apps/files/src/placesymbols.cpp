#include "placesymbols.h"

namespace PlaceSymbols
{

QString forLocation(QStandardPaths::StandardLocation location)
{
    switch (location) {
    case QStandardPaths::HomeLocation:
        return QStringLiteral("home");
    case QStandardPaths::DesktopLocation:
        return QStringLiteral("desktop");
    case QStandardPaths::DocumentsLocation:
        return QStringLiteral("document");
    case QStandardPaths::DownloadLocation:
        return QStringLiteral("download");
    case QStandardPaths::PicturesLocation:
        // The framed landscape: one drawing for a picture, the wallpaper's (R-4.9.2: one drawing per symbol).
        return QStringLiteral("wallpaper");
    case QStandardPaths::MusicLocation:
        return QStringLiteral("music-note");
    case QStandardPaths::MoviesLocation:
        return QStringLiteral("film");
    default:
        return QStringLiteral("folder");
    }
}

QString forDevice(const QString &backendIcon)
{
    const QString icon = backendIcon.toLower();
    if (icon.startsWith(QLatin1String("media-optical")) || icon.contains(QLatin1String("optical")))
        return QStringLiteral("disc");
    if (icon.startsWith(QLatin1String("phone")) || icon.contains(QLatin1String("-phone")))
        return QStringLiteral("phone");
    if (icon.startsWith(QLatin1String("camera")))
        return QStringLiteral("camera");
    if (icon.contains(QLatin1String("removable")) || icon.contains(QLatin1String("usb")) || icon.startsWith(QLatin1String("media-flash"))
        || icon.contains(QLatin1String("pendrive")) || icon.startsWith(QLatin1String("media-removable")))
        return QStringLiteral("drive-external");
    return QStringLiteral("drive");
}

QString forPhone(const QString &backendIcon)
{
    return backendIcon.startsWith(QLatin1String("camera"), Qt::CaseInsensitive) ? QStringLiteral("camera") : QStringLiteral("phone");
}

QString recents()
{
    return QStringLiteral("clock");
}

QString applications()
{
    return QStringLiteral("apps");
}

QString folder(bool local)
{
    return local ? QStringLiteral("folder") : QStringLiteral("globe");
}

QString savedSearch()
{
    return QStringLiteral("search");
}

QString computer()
{
    return QStringLiteral("drive");
}

QString network()
{
    return QStringLiteral("globe");
}

QString trash(bool empty)
{
    return empty ? QStringLiteral("trash") : QStringLiteral("trash-full");
}

QString eject()
{
    return QStringLiteral("eject");
}

QStringList all()
{
    QStringList out;
    for (const auto location : {QStandardPaths::HomeLocation, QStandardPaths::DesktopLocation, QStandardPaths::DocumentsLocation,
                                QStandardPaths::DownloadLocation, QStandardPaths::PicturesLocation, QStandardPaths::MusicLocation,
                                QStandardPaths::MoviesLocation, QStandardPaths::TempLocation})
        out << forLocation(location);
    for (const char *icon : {"media-optical", "phone", "camera-photo", "drive-removable-media", "drive-harddisk"})
        out << forDevice(QLatin1String(icon));
    out << recents() << applications() << folder(true) << folder(false) << savedSearch() << computer() << network() << trash(true)
        << trash(false) << eject();
    out.removeDuplicates();
    return out;
}

} // namespace PlaceSymbols
