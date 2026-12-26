#include "navlogic.h"

#include <QDir>
#include <QFileInfo>
#include <QHash>
#include <QRegularExpression>

#include <algorithm>

namespace NavLogic
{

CompletionTarget completionTarget(const QString &text, const QString &base, const QString &home)
{
    CompletionTarget out;
    if (text.isEmpty() || text.contains(QLatin1Char('\0')))
        return out;
    // A URL other than file:// is completed by nobody (remote folders are listed by KIO, never synchronously here).
    if (text.contains(QStringLiteral("://")) && !text.startsWith(QStringLiteral("file://")))
        return out;
    const QString t = text.startsWith(QStringLiteral("file://")) ? QUrl(text).toLocalFile() : text;
    const int slash = t.lastIndexOf(QLatin1Char('/'));
    const int typedSlash = text.lastIndexOf(QLatin1Char('/'));
    out.typedFolder = typedSlash >= 0 ? text.left(typedSlash + 1) : QString();
    out.prefix = slash >= 0 ? t.mid(slash + 1) : t;
    QString folder = slash >= 0 ? t.left(slash + 1) : QString();
    if (folder == QStringLiteral("~/") || folder.startsWith(QStringLiteral("~/")))
        folder = home + folder.mid(1);
    else if (t == QStringLiteral("~"))
        return out;
    if (folder.isEmpty())
        folder = base;
    else if (!folder.startsWith(QLatin1Char('/')))
        folder = base.isEmpty() ? QString() : base + QLatin1Char('/') + folder;
    if (folder.isEmpty())
        return out;
    out.folder = QDir::cleanPath(folder);
    return out;
}

QStringList folderMatches(QStringList names, const QString &prefix, bool showHidden, int max)
{
    const bool hidden = showHidden || prefix.startsWith(QLatin1Char('.'));
    QStringList out;
    for (const QString &name : std::as_const(names)) {
        if (name == QStringLiteral(".") || name == QStringLiteral(".."))
            continue;
        if (!hidden && name.startsWith(QLatin1Char('.')))
            continue;
        if (name.startsWith(prefix, Qt::CaseInsensitive))
            out.append(name);
    }
    std::sort(out.begin(), out.end(), [](const QString &a, const QString &b) {
        const int c = a.compare(b, Qt::CaseInsensitive);
        return c != 0 ? c < 0 : a < b;
    });
    if (max >= 0 && out.size() > max)
        out.resize(max);
    return out;
}

QString completedText(const CompletionTarget &target, const QString &match)
{
    return target.typedFolder + match + QLatin1Char('/');
}

QUrl serverUrl(const QString &text)
{
    QString t = text.trimmed();
    if (t.isEmpty())
        return {};
    // The way Windows, a NAS and an office write a share: \\nas\photos, //nas/photos.
    if (t.startsWith(QLatin1String("\\\\")) || t.startsWith(QLatin1String("//")))
        t = QStringLiteral("smb://") + t.mid(2);
    if (!t.contains(QStringLiteral("://")) || t.startsWith(QLatin1String("smb://")))
        t.replace(QLatin1Char('\\'), QLatin1Char('/'));
    if (!t.contains(QStringLiteral("://"))) {
        // "trash:/", "file:/etc": another kind of location, not a host ("nas:445/share" is a host and its port).
        static const QRegularExpression kSchemeOnly(QStringLiteral("^[A-Za-z][A-Za-z0-9+.-]*:/"));
        if (kSchemeOnly.match(t).hasMatch())
            return {};
        t.prepend(QStringLiteral("smb://"));
    }
    // Tolerant: a share is often called "Documents communs", and nobody types %20.
    QUrl url(t, QUrl::TolerantMode);
    if (!url.isValid())
        return {};
    QString scheme = url.scheme().toLower();
    if (scheme == QLatin1String("http"))
        scheme = QStringLiteral("webdav");
    else if (scheme == QLatin1String("https"))
        scheme = QStringLiteral("webdavs");
    // Other programs' names for the same servers.
    static const QHash<QString, QString> kSame = {{QStringLiteral("cifs"), QStringLiteral("smb")}, {QStringLiteral("dav"), QStringLiteral("webdav")},
                                                  {QStringLiteral("davs"), QStringLiteral("webdavs")}, {QStringLiteral("ssh"), QStringLiteral("sftp")}};
    scheme = kSame.value(scheme, scheme);
    static const QStringList kSchemes = {QStringLiteral("smb"), QStringLiteral("sftp"), QStringLiteral("fish"), QStringLiteral("ftp"),
                                         QStringLiteral("ftps"), QStringLiteral("webdav"), QStringLiteral("webdavs"), QStringLiteral("nfs")};
    if (!kSchemes.contains(scheme))
        return {};
    if (url.host().isEmpty() || url.host().contains(QLatin1Char(' ')))
        return {};
    url.setScheme(scheme);
    url.setPassword(QString());
    if (url.path().isEmpty())
        url.setPath(QStringLiteral("/"));
    return url;
}

QString removableRoot(const QString &path)
{
    static const QRegularExpression root(QStringLiteral("^(/run/media/[^/]+/[^/]+|/media/[^/]+/[^/]+)(/|$)"));
    return root.match(QDir::cleanPath(path)).captured(1);
}

QStringList pushRecent(QStringList list, const QString &item, int max)
{
    if (item.isEmpty())
        return list;
    list.removeAll(item);
    list.prepend(item);
    if (list.size() > max)
        list.resize(max);
    return list;
}

QString placeShortcut(const QString &kind, const QString &path, const QString &home, const QStringList &xdg)
{
    if (kind == QLatin1String("recents"))
        return QStringLiteral("Ctrl+Shift+F");
    if (kind == QLatin1String("applications"))
        return QStringLiteral("Ctrl+Shift+A");
    if (kind == QLatin1String("network"))
        return QStringLiteral("Ctrl+Shift+K");
    if (path.isEmpty())
        return {};
    const QString clean = QDir::cleanPath(path);
    if (kind == QLatin1String("volume") && clean == QStringLiteral("/"))
        return QStringLiteral("Ctrl+Shift+C");
    if (clean == QDir::cleanPath(home))
        return QStringLiteral("Ctrl+Shift+H");
    static const char *kShortcuts[] = {"Ctrl+Shift+D", "Ctrl+Shift+O", "Ctrl+Alt+L"};
    for (int i = 0; i < 3 && i < xdg.size(); ++i) {
        // A missing XDG folder falls back to the home folder (xdg-user-dirs): never give home a second shortcut.
        if (!xdg.at(i).isEmpty() && QDir::cleanPath(xdg.at(i)) != QDir::cleanPath(home) && clean == QDir::cleanPath(xdg.at(i)))
            return QString::fromLatin1(kShortcuts[i]);
    }
    return {};
}

GoToTarget goToTarget(const QUrl &location)
{
    if (!location.isValid() || location.isEmpty())
        return {};
    if (!location.isLocalFile())
        return {location, {}};
    const QFileInfo info(QDir::cleanPath(location.toLocalFile()));
    if (info.isDir())
        return {QUrl::fromLocalFile(info.absoluteFilePath()), {}};
    // A file, or a link whose target is gone (it is shown, so it can be selected).
    if (info.exists() || info.isSymLink())
        return {QUrl::fromLocalFile(info.absolutePath()), QUrl::fromLocalFile(info.absoluteFilePath())};
    return {};
}

QList<StartWindow> startWindows(const QList<QUrl> &locations, bool select)
{
    QList<StartWindow> windows;
    for (const QUrl &location : locations) {
        const QUrl item = location.adjusted(QUrl::StripTrailingSlash | QUrl::NormalizePathSegments);
        // A root has no folder above it: it is shown itself.
        if (!select || item.path().isEmpty() || item.path() == QLatin1String("/")) {
            windows.append({location, {}});
            continue;
        }
        const QUrl parent = item.adjusted(QUrl::RemoveFilename);
        const QUrl folder = parent.path() == QLatin1String("/") ? parent : parent.adjusted(QUrl::StripTrailingSlash);
        const auto it = std::find_if(windows.begin(), windows.end(), [&folder](const StartWindow &w) { return w.folder == folder && !w.select.isEmpty(); });
        if (it == windows.end())
            windows.append({folder, {item}});
        else if (!it->select.contains(item))
            it->select.append(item);
    }
    return windows;
}

QUrl canonicalUrl(const QUrl &url)
{
    if (url.scheme() != QLatin1String("trash") || !url.host().isEmpty() || !url.userInfo().isEmpty() || url.port() != -1)
        return url;
    QUrl out = url.adjusted(QUrl::RemoveAuthority);
    if (!out.path().startsWith(QLatin1Char('/')))
        out.setPath(QLatin1Char('/') + out.path());
    return out;
}

QUrl sidebarUrl(const QUrl &url)
{
    if (url.isLocalFile())
        return QUrl::fromLocalFile(QDir::cleanPath(url.toLocalFile()));
    return canonicalUrl(url).adjusted(QUrl::StripTrailingSlash | QUrl::NormalizePathSegments);
}

bool sidebarCandidate(const QUrl &url)
{
    if (!url.isValid() || url.isRelative() || url.scheme().isEmpty())
        return false;
    if (url.isLocalFile())
        return QDir::isAbsolutePath(url.toLocalFile());
    static const QStringList refused = {QStringLiteral("grassfield-search"), QStringLiteral("grassfield-tag"), QStringLiteral("grassfield-recents"),
                                        QStringLiteral("grassfield-apps"), QStringLiteral("grassfield-app"), QStringLiteral("trash"), QStringLiteral("remote"),
                                        QStringLiteral("recentlyused"), QStringLiteral("http"), QStringLiteral("https"), QStringLiteral("data")};
    return !refused.contains(url.scheme());
}

QList<QUrl> sidebarList(const QStringList &stored)
{
    QList<QUrl> out;
    for (const QString &text : stored) {
        const QUrl url = sidebarUrl(QUrl(text));
        if (sidebarCandidate(url) && !out.contains(url))
            out.append(url);
        if (out.size() == kMaxSidebarFavorites)
            break;
    }
    return out;
}

QStringList sidebarStored(const QList<QUrl> &list)
{
    QStringList out;
    for (const QUrl &url : list)
        out << url.toString();
    return out;
}

QList<QUrl> withSidebarFolders(QList<QUrl> list, const QList<QUrl> &added, int position)
{
    if (position < 0 || position > list.size())
        position = list.size();
    for (const QUrl &raw : added) {
        const QUrl url = sidebarUrl(raw);
        if (!sidebarCandidate(url) || list.contains(url) || list.size() >= kMaxSidebarFavorites)
            continue;
        list.insert(position++, url);
    }
    return list;
}

QList<QUrl> movedInSidebar(QList<QUrl> list, const QUrl &raw, int position)
{
    const QUrl url = sidebarUrl(raw);
    const int from = list.indexOf(url);
    if (from < 0)
        return list;
    if (position < 0 || position > list.size())
        position = list.size();
    list.removeAt(from);
    if (position > from)
        --position;
    list.insert(position, url);
    return list;
}

} // namespace NavLogic
