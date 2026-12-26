#pragma once

// The name the person gave a phone in Bluetooth settings, from BlueZ on the system bus: PipeWire knows a phone by its address only.

#include <QDBusConnection>
#include <QHash>
#include <QObject>

namespace gf::connect {

    class BluetoothNames : public QObject {
        Q_OBJECT

      public:
        explicit BluetoothNames(const QDBusConnection& systemBus, QObject* parent = nullptr);

        // "" until it is known; `known` says when it is. Asked again each time: the person can change it.
        QString of(const QString& address) const { return m_names.value(address); }
        void    ask(const QString& address);

      signals:
        void known(const QString& address);

      private:
        QDBusConnection         m_bus;
        QHash<QString, QString> m_names;
    };

} // namespace gf::connect
