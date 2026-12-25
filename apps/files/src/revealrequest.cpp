#include "revealrequest.h"

#include <QDir>
#include <QUrl>

#include <algorithm>

namespace RevealRequest
{
namespace
{
// The address of a file or folder of this computer, cleaned; empty for anything else.
QUrl localAddress(const QString &address, const QString &host)
{
    if (address.isEmpty() || address.size() > kMaxAddressLength)
        return {};
    const QUrl url(address, QUrl::TolerantMode); // a space an application did not encode
    if (!url.isValid() || url.scheme() != QLatin1String("file") || !url.userInfo().isEmpty() || url.port() != -1)
        return {};
    const QString name = url.host();
    if (!name.isEmpty() && name.compare(QLatin1String("localhost"), Qt::CaseInsensitive) != 0 && name.compare(host, Qt::CaseInsensitive) != 0)
        return {};
    // A "#" or "?" an application forgot to encode belongs to the name.
    QString path = url.path(QUrl::FullyDecoded);
    if (url.hasQuery())
        path += QLatin1Char('?') + url.query(QUrl::FullyDecoded);
    if (url.hasFragment())
        path += QLatin1Char('#') + url.fragment(QUrl::FullyDecoded);
    if (!path.startsWith(QLatin1Char('/')) || path.contains(QChar(u'\0')))
        return {};
    return QUrl::fromLocalFile(QDir::cleanPath(path));
}

bool isToken(const QString &text)
{
    return !text.isEmpty() && text.size() <= kMaxTokenLength
        && std::all_of(text.cbegin(), text.cend(), [](QChar c) { return c > QLatin1Char(' ') && c < QChar(0x7f); });
}

Plan refused(const char *name, const QString &text)
{
    return {{}, QStringLiteral("org.freedesktop.DBus.Error.") + QLatin1String(name), text};
}
} // namespace

Plan plan(Method method, const QStringList &addresses, const QString &host)
{
    if (addresses.size() > kMaxAddresses)
        return refused("LimitsExceeded", QStringLiteral("At most %1 addresses a call.").arg(kMaxAddresses));
    QStringList kept;
    QStringList windows;
    for (const QString &address : addresses) {
        const QUrl url = localAddress(address, host);
        if (url.isEmpty())
            continue;
        const QString encoded = url.toString(QUrl::FullyEncoded);
        if (kept.contains(encoded))
            continue;
        kept.append(encoded);
        // One window a folder: the items' folder, the folder itself, or a card for each item.
        const QString window = method == Method::Items ? url.adjusted(QUrl::RemoveFilename).toString(QUrl::FullyEncoded) : encoded;
        if (!windows.contains(window))
            windows.append(window);
    }
    if (kept.isEmpty())
        return refused("InvalidArgs", QStringLiteral("No file or folder of this computer in the request."));
    if (windows.size() > kMaxWindows)
        return refused("LimitsExceeded", QStringLiteral("At most %1 windows a call.").arg(kMaxWindows));
    Plan out;
    if (method == Method::Items)
        out.arguments << QStringLiteral("--select");
    else if (method == Method::Properties)
        out.arguments << QStringLiteral("--info");
    out.arguments << QStringLiteral("--") << kept;
    return out;
}

QStringList command(const QStringList &arguments, const QString &startupId)
{
    // --expand-environment=no: a "$" in a file's name is a character.
    QStringList argv{QStringLiteral("systemd-run"), QStringLiteral("--user"), QStringLiteral("--quiet"), QStringLiteral("--collect"),
                     QStringLiteral("--slice=app-graphical.slice"), QStringLiteral("--expand-environment=no"), QStringLiteral("--description=Files")};
    if (isToken(startupId))
        argv << QStringLiteral("--setenv=XDG_ACTIVATION_TOKEN=") + startupId;
    return argv << QStringLiteral("--") << QStringLiteral("grassfield-files") << arguments;
}

} // namespace RevealRequest
