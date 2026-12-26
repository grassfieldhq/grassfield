#pragma once

#include <QStandardPaths>
#include <QString>
#include <QStringList>

// The symbol of each place of Files' sidebar and of its Open and Save panels (docs/specs/files.md, Sidebar; UI audit of
// 2026-12-12, T3): a file of branding/icons/symbolic, without ".svg", drawn on Grassfield's grid and shown by Grassfield.Ui's
// Icon. The sidebar named the third-party icon theme's "-symbolic" icons before (user-home-symbolic, folder-documents-symbolic,
// drive-harddisk-symbolic...), so it wore whatever set was installed. Free of KIO and Solid so the unit tests run it.
namespace PlaceSymbols
{

// A standard folder (Home, Desktop, Documents, Downloads, Pictures, Music, Videos); "folder" for any other location.
QString forLocation(QStandardPaths::StandardLocation location);

// A volume from the icon name its backend gives (Solid's Device::icon(), udisks' IconName hint: "drive-harddisk",
// "drive-removable-media-usb", "media-optical-dvd", "media-flash-sd-mmc", "phone"...): an optical disc, a removable drive or
// card, a phone, a camera, or a fixed drive.
QString forDevice(const QString &backendIcon);
// A phone, a tablet or a player (phones.h), which are not told apart: the same name comes for all those that speak MTP
// ("multimedia-player"). A camera is one.
QString forPhone(const QString &backendIcon);

QString recents();
QString applications();
// A folder the user added; `local` false for a folder on a server.
QString folder(bool local = true);
QString savedSearch();
// The computer's own file system ("/").
QString computer();
QString network();
QString trash(bool empty);
// The eject action of a mounted removable volume.
QString eject();

// Every symbol the functions above can name (the unit test checks each is a drawing of the set).
QStringList all();

} // namespace PlaceSymbols
