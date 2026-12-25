#include "filemanager.h"

#include <QSysInfo>

FileManager::FileManager(Start start, QObject *parent)
    : QObject(parent)
    , m_start(std::move(start))
{
}

void FileManager::ShowFolders(const QStringList &URIs, const QString &StartupId)
{
    show(RevealRequest::Method::Folders, URIs, StartupId);
}

void FileManager::ShowItems(const QStringList &URIs, const QString &StartupId)
{
    show(RevealRequest::Method::Items, URIs, StartupId);
}

void FileManager::ShowItemProperties(const QStringList &URIs, const QString &StartupId)
{
    show(RevealRequest::Method::Properties, URIs, StartupId);
}

void FileManager::show(RevealRequest::Method method, const QStringList &addresses, const QString &startupId)
{
    const RevealRequest::Plan plan = RevealRequest::plan(method, addresses, QSysInfo::machineHostName());
    // The journal says that a call was refused, never what it named.
    if (!plan.errorName.isEmpty()) {
        qWarning("grassfield-file-manager: refused: %s", qUtf8Printable(plan.errorText));
        if (calledFromDBus())
            sendErrorReply(plan.errorName, plan.errorText);
        return;
    }
    if (!m_start(RevealRequest::command(plan.arguments, startupId)) && calledFromDBus())
        sendErrorReply(QDBusError::Failed, QStringLiteral("Files could not be started."));
}
