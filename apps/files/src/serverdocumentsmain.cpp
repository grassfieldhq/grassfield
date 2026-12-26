#include "serverdocumentsmain.h"

#include "desktopnotice.h"
#include "filelogic.h"
#include "kiopromptlogic.h"
#include "operationerror.h"
#include "runmode.h"
#include "serverdocuments.h"

#include <QCoreApplication>
#include <QDBusConnection>
#include <QFileInfo>
#include <QHash>
#include <QProcess>
#include <QStandardPaths>

#include <KIO/JobUiDelegateFactory>
#include <KJobUiDelegate>

namespace ServerDocuments
{
namespace
{
QString tr(const char *text)
{
    return QCoreApplication::translate("ServerDocuments", text);
}

// KIO gives the jobs a job starts a delegate of its own (widgets, in this process without any): a plain one, which asks nothing.
class PlainDelegates : public KIO::JobUiDelegateFactory
{
public:
    KJobUiDelegate *createDelegate() const override { return new KJobUiDelegate(KJobUiDelegate::AutoHandlingDisabled); }
    KJobUiDelegate *createDelegate(KJobUiDelegate::Flags flags, QWidget *) const override { return new KJobUiDelegate(flags); }
};

// Files in a scope of its own, as the Dock starts an app: the window it opens must not live under this unit's limits, nor end with it.
void openInFiles(const QStringList &arguments)
{
    const QString self = QCoreApplication::applicationFilePath();
    const QString run = grassfield::apps::runmode::session() ? QStandardPaths::findExecutable(QStringLiteral("systemd-run")) : QString();
    if (run.isEmpty()) {
        QProcess::startDetached(self, arguments);
        return;
    }
    QProcess::startDetached(run, sessionCommand(self, arguments, !QStandardPaths::findExecutable(QStringLiteral("uwsm-app")).isEmpty()));
}

QString serverOf(const QUrl &url)
{
    return url.host().isEmpty() ? tr("the device") : url.host();
}
} // namespace

int keep(QCoreApplication &app)
{
    // KIO's jobs hold a quit lock each: the end of the first one would end the process, and the next saves would go nowhere.
    QCoreApplication::setQuitLockEnabled(false);
    KIO::setDefaultJobUiDelegateFactory(new PlainDelegates);
    ServerDocumentKeeper keeper(root(), currentSession());
    DesktopNotice notices;
    QHash<QString, QUrl> servers; // the folder to open for its question, by the path that is each notification's key
    QObject::connect(&keeper, &ServerDocumentKeeper::notSaved, &app, [&](const QString &path, const QUrl &url, int error, const QString &text) {
        const QString name = FileLogic::displayName(QFileInfo(path).fileName());
        OperationError::Facts facts;
        facts.item = url.fileName();
        facts.to.server = true;
        facts.to.name = url.host();
        facts.said = text;
        facts.advice = false;
        const bool asks = asksThePerson(error);
        const QString why = asks ? tr("The server “%1” has a question for you: open it in Files to answer.").arg(serverOf(url)) : OperationError::sentence(error, facts);
        servers.insert(path, asks ? url.adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash) : QUrl());
        // Where it is: Show Document, and a press on the notification, open its folder (a path would not fit in it).
        notices.show(path, tr("Not saved on the server yet"), why + QLatin1Char(' ') + tr("“%1” is safe on this computer: Files sends it as soon as it can.").arg(name),
                     {DesktopNotice::Button{QStringLiteral("show"), tr("Show Document")}, asks ? DesktopNotice::Button{QStringLiteral("server"), tr("Open the Server")} : DesktopNotice::Button{QStringLiteral("again"), tr("Try Again")}});
    });
    QObject::connect(&keeper, &ServerDocumentKeeper::waits, &app, [&](const QString &path, const QUrl &url) {
        notices.show(path, tr("Waiting for its own network"),
                     tr("On this network, another computer could pass for “%1”. “%2” waits, safe on this computer, until you are back on its network.")
                         .arg(serverOf(url), FileLogic::displayName(QFileInfo(path).fileName())),
                     {DesktopNotice::Button{QStringLiteral("show"), tr("Show Document")}, DesktopNotice::Button{QStringLiteral("send"), tr("Send to %1 Anyway").arg(serverOf(url))}});
    });
    // NetworkManager says when a connection comes or goes.
    QDBusConnection::systemBus().connect(QStringLiteral("org.freedesktop.NetworkManager"), QStringLiteral("/org/freedesktop/NetworkManager"), QStringLiteral("org.freedesktop.DBus.Properties"),
                                         QStringLiteral("PropertiesChanged"), &keeper, SLOT(networkMoved()));
    QObject::connect(&keeper, &ServerDocumentKeeper::savedBeside, &app, [&](const QString &path, const QUrl &url, const QUrl &beside) {
        notices.show(path, tr("Someone else changed this document"),
                     tr("Both versions of “%1” are on the server “%2”. Yours is “%3”.").arg(FileLogic::displayName(url.fileName()), serverOf(url), FileLogic::displayName(beside.fileName())));
    });
    QObject::connect(&keeper, &ServerDocumentKeeper::saved, &app, [&](const QString &path, const QUrl &url, bool late) {
        // A save that went as expected needs no word.
        if (late)
            notices.show(path, tr("Saved on the server"), tr("The server “%1” has your last version of “%2”.").arg(serverOf(url), FileLogic::displayName(QFileInfo(path).fileName())));
    });
    QObject::connect(&notices, &DesktopNotice::pressed, &app, [&](const QString &path, const QString &button) {
        if (button == QLatin1String("default") || button == QLatin1String("show")) {
            openInFiles({QStringLiteral("--select"), QStringLiteral("--"), path});
            return;
        }
        if (button == QLatin1String("send")) {
            keeper.sendHere(path);
            return;
        }
        if (button == QLatin1String("server"))
            openInFiles({QStringLiteral("--"), servers.value(path).toString(QUrl::FullyEncoded)});
        keeper.tryAgain();
    });
    QObject::connect(&keeper, &ServerDocumentKeeper::nothingLeft, &app, &QCoreApplication::quit);
    if (!keeper.start())
        return 0; // another one is at work
    return app.exec();
}
} // namespace ServerDocuments
