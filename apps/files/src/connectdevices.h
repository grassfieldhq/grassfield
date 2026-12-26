#pragma once

#include "filelogic.h"

#include <QByteArray>
#include <QDBusConnection>
#include <QDBusServiceWatcher>
#include <QObject>
#include <QSet>
#include <QVariantList>

// The devices the Share menu can send to (docs/specs/files.md FP-20): those paired with this computer that Grassfield Connect
// (org.grassfield.Connect1, ADR-0093) reaches now and that may exchange files. Files only asks that service: it never starts it (no one
// owns the name while Connect is off, and there is nothing to send to then), and never talks to a device.
//
// And the phones whose own files can be opened here (ADR-0093 lot C6, CN-18), for the sidebar: the service mounts them when asked, in a
// folder of the session, and says where.
class ConnectDevices : public QObject
{
    Q_OBJECT
public:
    explicit ConnectDevices(const QDBusConnection &bus, QObject *parent = nullptr);

    // [{id, name}], in the order of the names.
    QVariantList devices() const { return m_devices; }
    // The same, read from the service's answer to State (JSON); empty for what is not one.
    static QVariantList parse(const QByteArray &state);
    struct Phone {
        QString id;
        QString name;
        bool opening = false;
        // The phone's storages once it is open: a name of the phone's and an absolute path. The first is its own storage.
        QList<FileLogic::Segment> folders;
        bool operator==(const Phone &o) const { return id == o.id && name == o.name && opening == o.opening && folders == o.folders; }
    };
    QList<Phone> phones() const { return m_phones; }
    static QList<Phone> parsePhones(const QByteArray &state);
    // The folders of the open phones by the name to show for them, for the title and the path (their paths are the session's:
    // /run/user/<uid>/<device>/...): the phone's name for its own storage, the storage's for another. In the process, since every
    // listing asks.
    static QList<FileLogic::Segment> namedFolders();
    // Opens a phone's files (opened() once its folders are known here too), and closes them.
    void openPhone(const QString &id);
    void closePhone(const QString &id);
    // Sends local files and folders (absolute paths). failed() tells why nothing left; how it goes is in the menu bar.
    void send(const QString &id, const QStringList &paths);

signals:
    void changed();
    void failed(const QString &message);
    void phonesChanged();
    void opened(const QString &id, const QUrl &folder);

private slots:
    void refresh();

private:
    void set(const QVariantList &devices, const QList<Phone> &phones);
    const Phone *phone(const QString &id) const;

    QDBusConnection m_bus;
    QDBusServiceWatcher m_watcher;
    QVariantList m_devices;
    QList<Phone> m_phones;
    QSet<QString> m_toOpen; // answered open, not in the state read here yet
    int m_asked = 0;
};
