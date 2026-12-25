// One Files for all its windows (ADR-0086 A). The pattern of Memos' (apps/memos/src/memosinstance.h, itself Settings', the Store's and
// Activity's): the running app owns a name on the session bus, object /org/grassfield/Files, interface org.grassfield.Files; a second
// start hands it what it was asked to show, with its xdg-activation token, and leaves.
//
// The name: org.grassfield.Files in the session; a run with its own state directory (GRASSFIELD_STATE_HOME) adds a digest of that directory,
// a development run ".Dev" too.
//
// The addresses come from other programs: they are shown, never opened (R-6.13.2). There is no call that opens.
#pragma once

#include "navlogic.h"
#include "runmode.h"

#include <QCryptographicHash>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusContext>
#include <QDBusMessage>
#include <QDir>
#include <QList>
#include <QObject>
#include <QStringList>
#include <QUrl>

#include <optional>

class FilesInstance : public QObject, protected QDBusContext
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.grassfield.Files") // i18n-ignore: a class info key

public:
    using QObject::QObject;

    static constexpr int kMaxAddresses = 1000;
    static constexpr int kMaxAddressLength = 16384; // a path of PATH_MAX bytes, all of them percent-encoded, and a host
    static constexpr int kAnswerMs = 5000;

    static QString serviceName()
    {
        namespace runmode = grassfield::apps::runmode;
        QString name = runmode::dev() ? QStringLiteral("org.grassfield.Files.Dev") : QStringLiteral("org.grassfield.Files");
        const QString stateHome = runmode::stateHomeOverride();
        if (!stateHome.isEmpty()) {
            const QByteArray digest = QCryptographicHash::hash(QDir(stateHome).absolutePath().toUtf8(), QCryptographicHash::Sha256);
            name += QStringLiteral(".s") + QString::fromLatin1(digest.toHex().left(16));
        }
        return name;
    }
    static QString objectPath() { return QStringLiteral("/org/grassfield/Files"); }
    static QString interfaceName() { return QStringLiteral("org.grassfield.Files"); }

    // How the addresses are shown: "windows" (a window for each folder), "select" (each item in its folder), "info" (its card).
    static bool isHow(const QString &how) { return how == QLatin1String("windows") || how == QLatin1String("select") || how == QLatin1String("info"); }

    // The addresses as Files lists them; nothing when one of them is not an absolute address, or there are too many.
    static std::optional<QList<QUrl>> accepted(const QStringList &addresses)
    {
        if (addresses.size() > kMaxAddresses)
            return std::nullopt;
        QList<QUrl> out;
        for (const QString &address : addresses) {
            const QUrl url = address.size() <= kMaxAddressLength ? QUrl(address, QUrl::StrictMode) : QUrl();
            if (!url.isValid() || url.isRelative() || (url.isLocalFile() && !url.toLocalFile().startsWith(QLatin1Char('/'))))
                return std::nullopt;
            out << NavLogic::canonicalUrl(url);
        }
        return out;
    }

    // An xdg-activation token is a short printable string; anything else is dropped (the window still comes).
    static QString cleanToken(const QString &token)
    {
        bool printable = token.size() <= 256;
        for (const QChar ch : token)
            printable = printable && ch.unicode() > 0x20 && ch.unicode() < 0x7f;
        return printable ? token : QString();
    }

public slots:
    Q_SCRIPTABLE void Show(const QStringList &addresses, const QString &how, const QString &token)
    {
        const auto urls = accepted(addresses);
        if (!urls || !isHow(how) || (urls->isEmpty() && how != QLatin1String("windows"))) {
            if (calledFromDBus())
                sendErrorReply(QDBusError::InvalidArgs, QStringLiteral("absolute addresses, and \"windows\", \"select\" or \"info\""));
            return;
        }
        emit showRequested(*urls, how, cleanToken(token));
    }

signals:
    void showRequested(const QList<QUrl> &urls, const QString &how, const QString &token);
};

enum class FilesLaunch {
    Run,   // the name is this process's: later starts reach it
    Leave, // the running Files shows what was asked
    Alone, // it runs without the name: no bus, or a Files that does not answer
};

// A start takes the name, or hands over `urls` to the Files that has it. An answer that does not come within `answerMs` is not waited for.
inline FilesLaunch claimOrHandOver(QDBusConnection &bus, FilesInstance *instance, const QList<QUrl> &urls, const QString &how, const QString &token,
                                   int answerMs = FilesInstance::kAnswerMs)
{
    if (!bus.isConnected())
        return FilesLaunch::Alone;
    bus.registerObject(FilesInstance::objectPath(), instance, QDBusConnection::ExportScriptableSlots);
    // Twice: the Files that had the name may end between the two calls.
    for (int attempt = 0; attempt < 2; ++attempt) {
        if (bus.registerService(FilesInstance::serviceName()))
            return FilesLaunch::Run;
        QDBusMessage call = QDBusMessage::createMethodCall(FilesInstance::serviceName(), FilesInstance::objectPath(), FilesInstance::interfaceName(), QStringLiteral("Show"));
        call.setAutoStartService(false);
        call << QUrl::toStringList(urls, QUrl::FullyEncoded) << how << token;
        const QDBusMessage reply = bus.call(call, QDBus::Block, answerMs);
        if (reply.type() == QDBusMessage::ReplyMessage)
            return FilesLaunch::Leave;
        const QString error = reply.errorName();
        if (error != QLatin1String("org.freedesktop.DBus.Error.ServiceUnknown") && error != QLatin1String("org.freedesktop.DBus.Error.NameHasNoOwner")
            && error != QLatin1String("org.freedesktop.DBus.Error.NoReply"))
            break;
        if (bus.interface() && bus.interface()->isServiceRegistered(FilesInstance::serviceName()).value())
            break; // it is there, and says nothing
    }
    bus.unregisterObject(FilesInstance::objectPath());
    return FilesLaunch::Alone;
}
