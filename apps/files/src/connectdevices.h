#pragma once

#include <QByteArray>
#include <QDBusConnection>
#include <QDBusServiceWatcher>
#include <QObject>
#include <QVariantList>

// The devices the Share menu can send to (docs/specs/files.md FP-20): those paired with this computer that Grassfield Connect
// (org.grassfield.Connect1, ADR-0093) reaches now and that may exchange files. Files only asks that service: it never starts it (no one
// owns the name while Connect is off, and there is nothing to send to then), and never talks to a device.
class ConnectDevices : public QObject
{
    Q_OBJECT
public:
    explicit ConnectDevices(const QDBusConnection &bus, QObject *parent = nullptr);

    // [{id, name}], in the order of the names.
    QVariantList devices() const { return m_devices; }
    // The same, read from the service's answer to State (JSON); empty for what is not one.
    static QVariantList parse(const QByteArray &state);
    // Sends local files and folders (absolute paths). failed() tells why nothing left; how it goes is in the menu bar.
    void send(const QString &id, const QStringList &paths);

signals:
    void changed();
    void failed(const QString &message);

private slots:
    void refresh();

private:
    void set(const QVariantList &devices);

    QDBusConnection m_bus;
    QDBusServiceWatcher m_watcher;
    QVariantList m_devices;
    int m_asked = 0;
};
