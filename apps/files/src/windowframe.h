// Whether a window of this process has a size of its own (docs/specs/files.md "Tabs and windows": the size is remembered), or one the
// session gave it: zoomed, in full screen, or placed by tiling. A Wayland client cannot tell: Hyprland says to every window that it is
// maximized (ADR-0015, step 4 of the spike), so Qt's state is never read. Hyprland's request socket is asked for the windows and the
// compositor plugin for the ones it placed, read only.
#pragma once

#include <QByteArray>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSet>
#include <QString>

#include <cerrno>
#include <cstring>
#include <poll.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>

namespace WindowFrame
{

// The request socket of the Hyprland instance this process runs in, "" when there is none.
inline QString socketPath(const QString &runtimeDir = qEnvironmentVariable("XDG_RUNTIME_DIR"),
                          const QString &signature = qEnvironmentVariable("HYPRLAND_INSTANCE_SIGNATURE"))
{
    static const QRegularExpression plain(QStringLiteral("^[A-Za-z0-9_]+$"));
    if (runtimeDir.isEmpty() || !plain.match(signature).hasMatch())
        return {};
    const QString path = runtimeDir + QStringLiteral("/hypr/") + signature + QStringLiteral("/.socket.sock");
    return QFileInfo::exists(path) ? path : QString();
}

// Sends `request` and returns the whole answer ("" on any error, after `timeoutMs` without a word, or past 4 MiB). On a worker thread.
inline QByteArray ask(const QString &socket, const QByteArray &request, int timeoutMs = 500)
{
    const QByteArray path = QFile::encodeName(socket);
    sockaddr_un addr{};
    if (path.isEmpty() || size_t(path.size()) >= sizeof(addr.sun_path))
        return {};
    const int fd = ::socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
    if (fd < 0)
        return {};
    addr.sun_family = AF_UNIX;
    std::memcpy(addr.sun_path, path.constData(), size_t(path.size()));
    timeval tv{timeoutMs / 1000, (timeoutMs % 1000) * 1000};
    ::setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof(tv));
    QByteArray answer;
    bool whole = false;
    if (::connect(fd, reinterpret_cast<sockaddr *>(&addr), sizeof(addr)) == 0
        && ::send(fd, request.constData(), size_t(request.size()), MSG_NOSIGNAL) == request.size()) {
        char buffer[16384];
        while (answer.size() <= 4 * 1024 * 1024) {
            pollfd p{fd, POLLIN, 0};
            if (::poll(&p, 1, timeoutMs) <= 0)
                break;
            const ssize_t n = ::recv(fd, buffer, sizeof(buffer), 0);
            if (n < 0 && errno == EINTR)
                continue;
            if (n <= 0) {
                whole = n == 0;
                break;
            }
            answer.append(buffer, n);
        }
    }
    ::close(fd);
    return whole ? answer : QByteArray();
}

// Whether process `pid` has a window of `width` by `height` that floats freely: `clients` is Hyprland's j/clients, `tiling` the plugin's
// grassfield-tiling (anything else, a session without the plugin, places nothing). False when no window of that size is found.
inline bool isFree(const QByteArray &clients, const QByteArray &tiling, qint64 pid, int width, int height)
{
    QSet<qulonglong> placed;
    const QJsonArray outputs = QJsonDocument::fromJson(tiling).object().value(QStringLiteral("outputs")).toArray();
    for (const QJsonValue &output : outputs) {
        const QJsonArray windows = output.toObject().value(QStringLiteral("windows")).toArray();
        for (const QJsonValue &window : windows)
            placed.insert(window.toObject().value(QStringLiteral("address")).toString().toULongLong(nullptr, 16));
    }
    const QJsonArray all = QJsonDocument::fromJson(clients).array();
    for (const QJsonValue &value : all) {
        const QJsonObject window = value.toObject();
        const QJsonArray size = window.value(QStringLiteral("size")).toArray();
        if (window.value(QStringLiteral("pid")).toInteger(-1) != pid || size.size() != 2 || size[0].toInt() != width || size[1].toInt() != height)
            continue;
        QString address = window.value(QStringLiteral("address")).toString();
        if (address.startsWith(QLatin1String("0x")))
            address.remove(0, 2);
        return window.value(QStringLiteral("floating")).toBool() && window.value(QStringLiteral("fullscreen")).toInt() == 0
            && !placed.contains(address.toULongLong(nullptr, 16));
    }
    return false;
}

} // namespace WindowFrame
