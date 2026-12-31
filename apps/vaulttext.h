// A secret as every Vault gives it back. One without a password (Omarchy's own) is a text file: from one session to the next "\" is an escape there, spaces at the start
// are gone, and a line break ends the secret, so that the file is refused whole. Header-only, for the apps and bridges/prompter (docs/specs/passwords.md).
#pragma once

#include <QByteArray>
#include <QFile>
#include <QStandardPaths>
#include <QString>

#include <algorithm>
#include <utility>

namespace grassfield::apps {

inline constexpr QByteArrayView kVaultMark("base64url:");

// A text file gives it back as it is.
inline bool keptByText(QByteArrayView secret)
{
    return !secret.startsWith(' ') && std::none_of(secret.cbegin(), secret.cend(), [](char c) { return c == '\\' || static_cast<unsigned char>(c) < 0x20; });
}

// What it gives back from one session to the next, as GLib's key files read a value: spaces and their like at the start go, and so does a line break at the end;
// "\" is an escape, and one that is none of theirs leaves nothing. (A "\n" is a line break then, and the file that is written next is refused whole.)
inline QByteArray readByText(QByteArrayView secret)
{
    while (!secret.isEmpty() && QByteArrayView(" \t\n\r\f\v").contains(secret.front()))
        secret = secret.sliced(1);
    while (secret.endsWith('\n'))
        secret.chop(1);
    if (secret.endsWith('\r'))
        secret.chop(1);
    QByteArray out;
    out.reserve(secret.size());
    for (qsizetype i = 0; i < secret.size(); ++i) {
        if (secret.at(i) != '\\') {
            out.append(secret.at(i));
            continue;
        }
        constexpr QByteArrayView names("sntr\\"), what(" \n\t\r\\");
        const qsizetype at = ++i < secret.size() ? names.indexOf(secret.at(i)) : -1;
        if (at < 0) {
            out.fill(0);
            return {};
        }
        out.append(what.at(at));
    }
    return out;
}

// Whether it makes `now` of `secret`, after one session or several.
inline bool madeByText(QByteArrayView secret, QByteArrayView now)
{
    QByteArray last = secret.toByteArray();
    for (;;) {
        QByteArray next = readByText(last);
        const bool same = next == last, found = !same && next == now;
        last.fill(0);
        last = std::exchange(next, {});
        if (same || found) {
            last.fill(0);
            return found;
        }
    }
}

inline QString keyringFolder()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/keyrings/");
}

// Whether this keyring has no password. gnome-keyring has no word for it on the bus: its files say it (a text one starts with the name of a group, one with a
// password with "GnomeKeyring").
inline bool keyringIsText(const QString &name)
{
    QFile file(keyringFolder() + name + QStringLiteral(".keyring"));
    if (name.contains(QLatin1Char('/')) || !file.open(QIODevice::ReadOnly))
        return false;
    for (QByteArray line = file.readLine(4096); !line.isEmpty(); line = file.readLine(4096))
        if (const QByteArray text = line.trimmed(); !text.isEmpty() && !text.startsWith('#'))
            return text == "[keyring]";
    return false;
}

// Whether the Vault, where new secrets go, is such a one.
inline bool vaultIsText()
{
    QFile named(keyringFolder() + QStringLiteral("default"));
    QString name = named.open(QIODevice::ReadOnly) ? QString::fromUtf8(named.read(256)).trimmed() : QString();
    if (name.isEmpty())
        name = QStringLiteral("login");
    return keyringIsText(name);
}

// The keyring that an item of the Secret Service is in: its path has the name, where any other sign than a letter or a digit is "_" and its code.
inline QString keyringOf(const QString &item)
{
    const QString folder = QStringLiteral("/org/freedesktop/secrets/collection/");
    if (!item.startsWith(folder))
        return {};
    return QString::fromUtf8(QByteArray::fromPercentEncoding(item.sliced(folder.size()).section(QLatin1Char('/'), 0, 0).toLatin1(), '_'));
}

// For what only Grassfield reads: a secret that a text file would change is written in base64url, after a mark.
inline QByteArray toVault(const QByteArray &secret)
{
    return keptByText(secret) && !secret.startsWith(kVaultMark) ? secret : kVaultMark + secret.toBase64(QByteArray::Base64UrlEncoding | QByteArray::OmitTrailingEquals);
}

inline QByteArray fromVault(const QByteArray &text)
{
    return text.startsWith(kVaultMark) ? QByteArray::fromBase64(text.sliced(kVaultMark.size()), QByteArray::Base64UrlEncoding) : text;
}

} // namespace grassfield::apps
