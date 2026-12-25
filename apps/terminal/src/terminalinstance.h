// One Terminal process for every plain window (ADR-0078 section 4). The pattern of Grassfield Memos' (apps/memos/src/memosinstance.h):
// the running Terminal owns a name on the session bus, and a second launch hands its request over, with its xdg-activation token,
// and leaves. Two requests, and no way to name a command: whoever can reach the bus can open a window, not run something in it.
//
// The name: org.grassfield.Terminal in the session; a run with its own state directory (a dev session, an isolated test run:
// GRASSFIELD_STATE_HOME) adds ".Dev" in a dev session and a digest of that directory.
#pragma once

#include "runmode.h"

#include <QCryptographicHash>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusContext>
#include <QDBusMessage>
#include <QDir>
#include <QFileInfo>
#include <QObject>
#include <QString>

namespace terminal {

class TerminalInstance : public QObject, protected QDBusContext
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.grassfield.Terminal") // i18n-ignore: a class info key

public:
    using QObject::QObject;

    static QString serviceName()
    {
        namespace runmode = grassfield::apps::runmode;
        QString name = runmode::dev() ? QStringLiteral("org.grassfield.Terminal.Dev") : QStringLiteral("org.grassfield.Terminal");
        const QString stateHome = runmode::stateHomeOverride();
        if (!stateHome.isEmpty()) {
            const QByteArray digest = QCryptographicHash::hash(QDir(stateHome).absolutePath().toUtf8(), QCryptographicHash::Sha256);
            name += QStringLiteral(".s") + QString::fromLatin1(digest.toHex().left(16));
        }
        return name;
    }
    static QString objectPath() { return QStringLiteral("/org/grassfield/Terminal"); }
    static QString interfaceName() { return QStringLiteral("org.grassfield.Terminal"); }

    // An xdg-activation token is a short printable string; anything else is dropped (the window still opens).
    static QString cleanToken(const QString &token)
    {
        bool printable = token.size() <= 256;
        for (const QChar ch : token)
            printable = printable && ch.unicode() > 0x20 && ch.unicode() < 0x7f;
        return printable ? token : QString();
    }

    // Where a window may be asked to open: nowhere in particular, or a folder that is there.
    static bool usableDirectory(const QString &directory) { return directory.isEmpty() || (QDir::isAbsolutePath(directory) && QFileInfo(directory).isDir()); }

public slots:
    Q_SCRIPTABLE void NewWindow(const QString &directory, const QString &token)
    {
        if (usableDirectory(directory))
            emit windowRequested(directory, cleanToken(token));
        else if (calledFromDBus())
            sendErrorReply(QDBusError::InvalidArgs, QStringLiteral("not the absolute path of a folder"));
    }
    Q_SCRIPTABLE void ToggleDropDown(const QString &token) { emit dropDownRequested(cleanToken(token)); }

signals:
    void windowRequested(const QString &directory, const QString &token);
    void dropDownRequested(const QString &token);
};

enum class Claim { Run, Leave };

// A launch takes the bus name (Run), or hands its request over to the Terminal that holds it and leaves (Leave), whatever the
// answer; it runs only when the name has no owner left, after taking it (Memos' rule). `answerMs` bounds the wait.
inline Claim claimOrHandOver(QDBusConnection &bus, TerminalInstance *instance, bool dropDown, const QString &directory, const QString &token, int answerMs = 25000)
{
    bus.registerObject(TerminalInstance::objectPath(), instance, QDBusConnection::ExportScriptableSlots);
    for (int attempt = 0; attempt < 2; ++attempt) {
        if (bus.registerService(TerminalInstance::serviceName()))
            return Claim::Run;
        QDBusMessage call = QDBusMessage::createMethodCall(TerminalInstance::serviceName(), TerminalInstance::objectPath(), TerminalInstance::interfaceName(),
                                                           dropDown ? QStringLiteral("ToggleDropDown") : QStringLiteral("NewWindow"));
        if (!dropDown)
            call << directory;
        call << token;
        const QDBusMessage reply = bus.call(call, QDBus::Block, answerMs);
        if (reply.type() == QDBusMessage::ReplyMessage)
            return Claim::Leave;
        const QString error = reply.errorName();
        const bool noOwner = error == QLatin1String("org.freedesktop.DBus.Error.ServiceUnknown") || error == QLatin1String("org.freedesktop.DBus.Error.NameHasNoOwner")
            || (bus.interface() && !bus.interface()->isServiceRegistered(TerminalInstance::serviceName()).value());
        if (!noOwner)
            return Claim::Leave;
    }
    return Claim::Leave;
}

} // namespace terminal
