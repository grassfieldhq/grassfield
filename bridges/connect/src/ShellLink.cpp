#include "ShellLink.h"

#include "EngineConfig.h"
#include "Log.h"
#include "PhoneTexts.h"
#include "Safety.h"

#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QRegularExpression>

namespace gf::connect {

    namespace {
        constexpr int kMaxAddress = 320; // an email address's

        OpenWindow openWindow(const QJsonObject& object) {
            return {object.value(QStringLiteral("app")).toString().left(128), cleanText(object.value(QStringLiteral("name")).toString(), 64),
                    object.value(QStringLiteral("title")).toString().left(1000), object.value(QStringLiteral("pid")).toInteger(), object.value(QStringLiteral("url")).toString().left(8192)};
        }
    }

    std::optional<ShellRequest> shellRequest(const QByteArray& line) {
        using Kind = ShellRequest::Kind;
        static const QHash<QString, Kind> kinds{{QStringLiteral("hello"), Kind::Hello},          {QStringLiteral("lock"), Kind::Lock},
                                                {QStringLiteral("changed"), Kind::Changed},
                                                {QStringLiteral("copied"), Kind::Copied},        {QStringLiteral("ring"), Kind::Ring},
                                                {QStringLiteral("send-clipboard"), Kind::SendClipboard},
                                                {QStringLiteral("choose-files"), Kind::ChooseFiles},     {QStringLiteral("ongoing-action"), Kind::Action},
                                                {QStringLiteral("send-files"), Kind::SendFiles},
                                                {QStringLiteral("continue"), Kind::Continue},            {QStringLiteral("page"), Kind::Page},
                                                {QStringLiteral("ask-session"), Kind::AskSession},
                                                {QStringLiteral("take"), Kind::Take},                    {QStringLiteral("windows"), Kind::Windows},
                                                {QStringLiteral("people"), Kind::People},                {QStringLiteral("call"), Kind::Call},
                                                {QStringLiteral("contacts"), Kind::Contacts},            {QStringLiteral("write"), Kind::Write}};
        static const QRegularExpression id(QRegularExpression::anchoredPattern(QStringLiteral("[0-9a-f]{16}")));
        const QJsonObject object = QJsonDocument::fromJson(line).object();
        const auto        kind   = kinds.constFind(object.value(QStringLiteral("type")).toString());
        if (kind == kinds.cend())
            return std::nullopt;
        ShellRequest request;
        request.kind = *kind;
        request.seq = object.value(QStringLiteral("seq")).toInt();
        if (request.seq < 0)
            return std::nullopt;
        switch (request.kind) {
            case Kind::Hello:
                if (object.value(QStringLiteral("v")).toString() != QLatin1String("connect/1"))
                    return std::nullopt;
                break;
            case Kind::Lock:
                if (!object.value(QStringLiteral("locked")).isBool())
                    return std::nullopt;
                request.locked      = object.value(QStringLiteral("locked")).toBool();
                request.authorizing = object.value(QStringLiteral("authorizing")).toBool();
                break;
            case Kind::Changed: break;
            case Kind::Copied: request.pid = object.value(QStringLiteral("pid")).toInt(); break;
            case Kind::Action: {
                static const QRegularExpression action(QRegularExpression::anchoredPattern(QStringLiteral("[a-z][a-z0-9-]{0,31}")));
                request.id     = object.value(QStringLiteral("id")).toString();
                request.action = object.value(QStringLiteral("action")).toString();
                if (!id.match(request.id).hasMatch() || !action.match(request.action).hasMatch())
                    return std::nullopt;
                break;
            }
            case Kind::People:
            case Kind::Contacts: request.words = object.value(QStringLiteral("words")).toString().left(64); break;
            case Kind::Call:
                request.phone = object.value(QStringLiteral("phone")).toString();
                request.words = object.value(QStringLiteral("number")).toString();
                // Cut, it would be another number.
                if (!PhoneTexts::isOne(request.phone) || request.words.size() > 64)
                    return std::nullopt;
                break;
            case Kind::Write:
                request.device = object.value(QStringLiteral("device")).toString();
                request.words  = object.value(QStringLiteral("number")).toString();
                request.text   = object.value(QStringLiteral("text")).toString();
                // Cut, it would be somebody else's, or another message: the phone's own rules say the rest (Texts, PhoneTexts).
                if ((!isDeviceId(request.device) && !PhoneTexts::isOne(request.device)) || request.words.size() > kMaxAddress)
                    return std::nullopt;
                break;
            case Kind::Windows: {
                const QJsonArray desktops = object.value(QStringLiteral("desktops")).toArray();
                request.id                = object.value(QStringLiteral("id")).toString();
                if (!id.match(request.id).hasMatch() || desktops.size() > kMaxPeerDesktops)
                    return std::nullopt;
                for (const QJsonValue& value : desktops) {
                    OpenDesktop desktop;
                    desktop.name = cleanText(value.toObject().value(QStringLiteral("name")).toString(), 64);
                    for (const QJsonValue& window : value.toObject().value(QStringLiteral("windows")).toArray()) {
                        if (desktop.windows.size() < kMaxPeerItems)
                            desktop.windows.append(openWindow(window.toObject()));
                    }
                    request.desktops.append(desktop);
                }
                break;
            }
            default:
                request.device = object.value(QStringLiteral("device")).toString();
                if (!isDeviceId(request.device))
                    return std::nullopt;
                if (request.kind == Kind::Continue)
                    request.window = openWindow(object.value(QStringLiteral("window")).toObject());
                if (request.kind == Kind::Page)
                    request.url = pageAddress(object.value(QStringLiteral("url")).toString());
                // Whole or not at all: a file left out would go unseen. The sender checks each path again.
                if (request.kind == Kind::SendFiles) {
                    const QJsonArray paths = object.value(QStringLiteral("paths")).toArray();
                    if (paths.isEmpty() || paths.size() > ShellLink::kMaxFiles)
                        return std::nullopt;
                    for (const QJsonValue& path : paths) {
                        if (!path.toString().startsWith(QLatin1Char('/')))
                            return std::nullopt;
                        request.paths.append(path.toString());
                    }
                }
                if (request.kind != Kind::Take)
                    break;
                request.id = object.value(QStringLiteral("id")).toString();
                if (!id.match(request.id).hasMatch())
                    return std::nullopt;
                for (const QJsonValue& item : object.value(QStringLiteral("items")).toArray()) {
                    if (request.items.size() < kMaxPeerItems)
                        request.items.append(item.toInt(-1));
                }
        }
        return request;
    }

    ShellLink::ShellLink(const QString& path, QObject* parent) : QObject(parent), m_path(path) {
        m_server.setSocketOptions(QLocalServer::UserAccessOption);
        connect(&m_server, &QLocalServer::newConnection, this, &ShellLink::arrived);
    }

    ShellLink::~ShellLink() {
        // The server deletes the socket with itself, when the members that would hear of it are gone.
        if (m_shell)
            m_shell->disconnect(this);
        if (m_server.isListening())
            QFile::remove(m_path.chopped(5) + QStringLiteral("-ready"));
    }

    QString ShellLink::listen() {
        namespace guard = gf::menubridge;
        if (!guard::fitsSocketPath(m_path) || !m_path.endsWith(QStringLiteral(".sock")))
            return QStringLiteral("no place for the socket");
        if (const QString error = guard::prepareSocketDirectory(m_path); !error.isEmpty())
            return error;
        // This service is alone on its bus name (main.cpp), so what is there is left from a run that was killed.
        QLocalServer::removeServer(m_path);
        if (!m_server.listen(m_path))
            return m_server.errorString();
        QFile::setPermissions(m_path, QFile::ReadOwner | QFile::WriteOwner);
        QFile ready(m_path.chopped(5) + QStringLiteral("-ready"));
        if (!ready.open(QIODevice::WriteOnly | QIODevice::Truncate) || ready.write("connect/1\n") < 0)
            return QStringLiteral("cannot tell the shell");
        return {};
    }

    void ShellLink::arrived() {
        while (QLocalSocket* socket = m_server.nextPendingConnection()) {
            connect(socket, &QLocalSocket::disconnected, socket, &QObject::deleteLater);
            if (m_shell) {
                socket->disconnectFromServer();
                continue;
            }
            m_shell = socket;
            m_buffer.clear();
            m_bad = 0;
            connect(socket, &QLocalSocket::readyRead, this, &ShellLink::read);
            connect(socket, &QLocalSocket::disconnected, this, [this, socket] {
                if (m_shell != socket)
                    return;
                m_shell.clear();
                emit left();
            });
        }
    }

    void ShellLink::read() {
        m_buffer += m_shell->readAll();
        qsizetype end = 0;
        while (m_shell && (end = m_buffer.indexOf('\n')) >= 0) {
            const QByteArray line = m_buffer.left(end);
            m_buffer.remove(0, end + 1);
            if (const auto request = shellRequest(line))
                emit requested(*request);
            else if (++m_bad > kMaxBadLines)
                break;
        }
        if (m_shell && (m_bad > kMaxBadLines || m_buffer.size() > kMaxLine)) {
            log(QStringLiteral("the shell sent what is not understood: disconnected"));
            m_shell->disconnectFromServer();
        }
    }

    void ShellLink::send(const QJsonObject& line) {
        if (m_shell)
            m_shell->write(QJsonDocument(line).toJson(QJsonDocument::Compact) + '\n');
    }

} // namespace gf::connect
