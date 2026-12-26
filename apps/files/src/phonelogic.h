#pragma once

#include "filelogic.h"

#include <QList>
#include <QString>
#include <QStringList>
#include <QUrl>

// Phones, tablets and players among the places of the sidebar (R-6.13.11; docs/specs/files.md, "Phones"): their addresses, their
// names, and what Files says of one that gives nothing. No phone is needed to test it; phones.h finds them.
namespace PhoneLogic
{
struct Phone {
    QString udi; // Solid's name for it, the same as long as it is plugged in
    QString name; // the person's name for it, or its model
    QString icon; // the icon name its backend gives
    QUrl url; // where Files opens it
    bool operator==(const Phone &o) const { return udi == o.udi && name == o.name && icon == o.icon && url == o.url; }
};

// How many phones a list can hold, and how long a name can be: more is not a list of phones.
constexpr int kMostPhones = 16;
constexpr int kLongestName = 120;

// The address of a device from the protocols it speaks: mtp (a phone, a tablet, a player: kio-extras' worker takes the device's udi
// and answers with its name) or afc (`serial`, the device's own number). Invalid for any other: a disk is a volume, a camera has none.
QUrl address(const QStringList &protocols, const QString &udi, const QString &serial);
// Whether `url` is on such a device.
bool isPhone(const QUrl &url);
// The address of the whole device `url` is on; invalid when `url` names none (mtp:/, the list of them).
QUrl root(const QUrl &url);
// The udi an address made by address() carries, "" for one that has the device's name already.
QString udiOf(const QUrl &url);

// The names the devices have, by their addresses: a number is what one of them has in place of a name (afc).
void setNames(const QList<Phone> &phones);
// The name of the device `url` is on: the one it has in its address, else the list's, else "Device".
QString nameOf(const QUrl &url);
// The path bar's segments of an address on a device: the device by its name, then its folders. Empty for any other address.
QList<FileLogic::Segment> segments(const QUrl &url);

// What Files says of a device's folder it could not list; "" when the usual sentence says it better (a folder that is gone of a device
// that is there, a file). A locked phone, one that has not allowed its files to be read and one that was unplugged all answer in their
// own way.
QString trouble(int kioError, const QUrl &url);

// The child's list (Phones::childMain) on its way to Files, and back: what is no address of a device, or has no udi, is left out.
QByteArray write(const QList<Phone> &phones);
QList<Phone> read(const QByteArray &json);
} // namespace PhoneLogic
