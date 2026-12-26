// The symbols of Files' sidebar and of its Open and Save panels (PlaceSymbols; UI audit of 2026-12-12, T3): every place names a
// drawing of Grassfield's set (branding/icons/symbolic), never a third-party icon theme's "-symbolic" name.
#include "placesymbols.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>

#include <gtest/gtest.h>

using namespace PlaceSymbols;

namespace
{
// branding/icons/symbolic, from this file's place in the repository (tests/unit/files/).
QString symbolDir()
{
    return QDir::cleanPath(QFileInfo(QString::fromUtf8(__FILE__)).absolutePath() + QStringLiteral("/../../../branding/icons/symbolic"));
}
} // namespace

TEST(PlaceSymbols, TheStandardFoldersWearGrassfieldsSymbols)
{
    EXPECT_EQ(forLocation(QStandardPaths::HomeLocation), QStringLiteral("home"));
    EXPECT_EQ(forLocation(QStandardPaths::DesktopLocation), QStringLiteral("desktop"));
    EXPECT_EQ(forLocation(QStandardPaths::DocumentsLocation), QStringLiteral("document"));
    EXPECT_EQ(forLocation(QStandardPaths::DownloadLocation), QStringLiteral("download"));
    EXPECT_EQ(forLocation(QStandardPaths::PicturesLocation), QStringLiteral("wallpaper"));
    EXPECT_EQ(forLocation(QStandardPaths::MusicLocation), QStringLiteral("music-note"));
    EXPECT_EQ(forLocation(QStandardPaths::MoviesLocation), QStringLiteral("film"));
    EXPECT_EQ(forLocation(QStandardPaths::TempLocation), QStringLiteral("folder"));
}

TEST(PlaceSymbols, TheOtherPlaces)
{
    EXPECT_EQ(recents(), QStringLiteral("clock"));
    EXPECT_EQ(applications(), QStringLiteral("apps"));
    EXPECT_EQ(folder(true), QStringLiteral("folder"));
    EXPECT_EQ(folder(false), QStringLiteral("globe"));
    EXPECT_EQ(savedSearch(), QStringLiteral("search"));
    EXPECT_EQ(computer(), QStringLiteral("drive"));
    EXPECT_EQ(network(), QStringLiteral("globe"));
    EXPECT_EQ(trash(true), QStringLiteral("trash"));
    EXPECT_EQ(trash(false), QStringLiteral("trash-full"));
    EXPECT_EQ(eject(), QStringLiteral("eject"));
}

TEST(PlaceSymbols, APhoneOrACamera)
{
    EXPECT_EQ(forPhone(QStringLiteral("smartphone")), QStringLiteral("phone"));
    EXPECT_EQ(forPhone(QStringLiteral("multimedia-player")), QStringLiteral("phone"));
    EXPECT_EQ(forPhone(QString()), QStringLiteral("phone"));
    EXPECT_EQ(forPhone(QStringLiteral("camera-photo")), QStringLiteral("camera"));
    for (const QString &name : {forPhone(QString()), forPhone(QStringLiteral("camera-photo"))})
        EXPECT_TRUE(QFile::exists(symbolDir() + QLatin1Char('/') + name + QStringLiteral(".svg"))) << name.toStdString();
}

TEST(PlaceSymbols, AVolumeFromItsBackendsIconName)
{
    // Solid's and udisks' names, as they come.
    EXPECT_EQ(forDevice(QStringLiteral("drive-harddisk")), QStringLiteral("drive"));
    EXPECT_EQ(forDevice(QStringLiteral("drive-harddisk-solidstate")), QStringLiteral("drive"));
    EXPECT_EQ(forDevice(QString()), QStringLiteral("drive"));
    EXPECT_EQ(forDevice(QStringLiteral("drive-removable-media")), QStringLiteral("drive-external"));
    EXPECT_EQ(forDevice(QStringLiteral("drive-removable-media-usb-pendrive")), QStringLiteral("drive-external"));
    EXPECT_EQ(forDevice(QStringLiteral("drive-harddisk-usb")), QStringLiteral("drive-external"));
    EXPECT_EQ(forDevice(QStringLiteral("media-flash-sd-mmc")), QStringLiteral("drive-external"));
    EXPECT_EQ(forDevice(QStringLiteral("media-optical-dvd")), QStringLiteral("disc"));
    EXPECT_EQ(forDevice(QStringLiteral("drive-optical")), QStringLiteral("disc"));
    EXPECT_EQ(forDevice(QStringLiteral("phone")), QStringLiteral("phone"));
    EXPECT_EQ(forDevice(QStringLiteral("camera-photo")), QStringLiteral("camera"));
}

TEST(PlaceSymbols, EveryNameIsADrawingOfTheSetNotAThemeName)
{
    const QStringList names = all();
    ASSERT_GE(names.size(), 18);
    for (const QString &name : names) {
        EXPECT_FALSE(name.endsWith(QLatin1String("-symbolic"))) << name.toStdString();
        EXPECT_TRUE(QFile::exists(symbolDir() + QLatin1Char('/') + name + QStringLiteral(".svg")))
            << name.toStdString() << ".svg is not in " << symbolDir().toStdString();
    }
}
