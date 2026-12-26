#include "serverdocumentsmain.h"

#include "desktopnotice.h"
#include "filelogic.h"
#include "kiopromptlogic.h"
#include "operationerror.h"
#include "serverdocuments.h"

#include <QCoreApplication>
#include <QFileInfo>
#include <QHash>
#include <QProcess>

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
    const auto files = [](const QStringList &arguments) { QProcess::startDetached(QCoreApplication::applicationFilePath(), arguments); };
    QObject::connect(&keeper, &ServerDocumentKeeper::notSaved, &app, [&](const QString &path, const QUrl &url, int error, const QString &text) {
        const QString name = FileLogic::displayName(QFileInfo(path).fileName());
        OperationError::Facts facts;
        facts.item = url.fileName();
        facts.to.server = true;
        facts.to.name = url.host();
        facts.said = text;
        const bool asks = asksThePerson(error);
        const QString why = asks ? tr("The server “%1” has a question for you: open it in Files to answer.").arg(serverOf(url)) : OperationError::sentence(error, facts);
        servers.insert(path, asks ? url.adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash) : QUrl());
        notices.show(path, tr("“%1” is not saved on the server yet").arg(name),
                     why + QLatin1Char(' ') + tr("Your work is safe on this computer, in the folder “%1”. Files sends it as soon as it can.").arg(QFileInfo(path).absolutePath()),
                     {asks ? DesktopNotice::Button{QStringLiteral("server"), tr("Open the Server")} : DesktopNotice::Button{QStringLiteral("again"), tr("Try Again")}});
    });
    QObject::connect(&keeper, &ServerDocumentKeeper::savedBeside, &app, [&](const QString &path, const QUrl &url, const QUrl &beside) {
        notices.show(path, tr("“%1” was changed by someone else").arg(FileLogic::displayName(url.fileName())),
                     tr("Both versions are on the server “%1”: yours is “%2”.").arg(serverOf(url), FileLogic::displayName(beside.fileName())));
    });
    QObject::connect(&keeper, &ServerDocumentKeeper::saved, &app, [&](const QString &path, const QUrl &url, bool late) {
        // A save that went as expected needs no word.
        if (late)
            notices.show(path, tr("“%1” is saved on the server").arg(FileLogic::displayName(QFileInfo(path).fileName())), tr("The server “%1” has your last version.").arg(serverOf(url)));
    });
    QObject::connect(&notices, &DesktopNotice::pressed, &app, [&](const QString &path, const QString &button) {
        if (button == QLatin1String("default")) {
            files({QStringLiteral("--select"), QStringLiteral("--"), path});
            return;
        }
        if (button == QLatin1String("server"))
            files({QStringLiteral("--"), servers.value(path).toString(QUrl::FullyEncoded)});
        keeper.tryAgain();
    });
    QObject::connect(&keeper, &ServerDocumentKeeper::nothingLeft, &app, &QCoreApplication::quit);
    if (!keeper.start())
        return 0; // another one is at work
    return app.exec();
}
} // namespace ServerDocuments
