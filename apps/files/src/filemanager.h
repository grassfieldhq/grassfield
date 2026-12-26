#pragma once

#include "revealrequest.h"

#include <QDBusContext>
#include <QObject>
#include <QStringList>

#include <functional>

// org.freedesktop.FileManager1 on the session bus (ADR-0082): each call is checked (revealrequest.h) and shown by Files, which
// `start` runs; the caller gets an error when nothing in it can be shown or Files could not be started.
class FileManager : public QObject, protected QDBusContext
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.FileManager1")

public:
    using Start = std::function<bool(const QStringList &command)>;
    explicit FileManager(Start start, QObject *parent = nullptr);

    static constexpr const char *kService = "org.freedesktop.FileManager1";
    static constexpr const char *kPath = "/org/freedesktop/FileManager1";

public slots:
    Q_SCRIPTABLE void ShowFolders(const QStringList &URIs, const QString &StartupId);
    Q_SCRIPTABLE void ShowItems(const QStringList &URIs, const QString &StartupId);
    Q_SCRIPTABLE void ShowItemProperties(const QStringList &URIs, const QString &StartupId);

private:
    void show(RevealRequest::Method method, const QStringList &addresses, const QString &startupId);
    const Start m_start;
};
