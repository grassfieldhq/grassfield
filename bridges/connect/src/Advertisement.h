#pragma once

// This computer says over Bluetooth Low Energy that it takes a phone's notifications (a service solicitation, org.bluez.LEAdvertisement1):
// the only way a phone comes and gives them. With its name and visible to all for the time the person adds a phone, and silently, without a
// name, while a phone that was added is not there.

#include <QDBusConnection>
#include <QDBusVirtualObject>
#include <QTimer>

namespace gf::connect {

    class Advertisement : public QDBusVirtualObject {
        Q_OBJECT

      public:
        explicit Advertisement(const QDBusConnection& systemBus, QObject* parent = nullptr);
        ~Advertisement() override;

        struct Wish {
            QString owner;   // bluetoothd, "" when there is none
            QString adapter; // "" for no advertisement
            bool    open = false;

            bool operator==(const Wish&) const = default;
        };
        void set(const Wish& wish);

        QString introspect(const QString& path) const override;
        bool    handleMessage(const QDBusMessage& message, const QDBusConnection& connection) override;

        static constexpr int kRetryMs = 30000;

      private:
        void put();
        QVariantMap properties() const;

        QDBusConnection m_bus;
        Wish            m_wish;
        Wish            m_there;  // what bluetoothd has, or is asked to take
        QString         m_path;   // the object it knows it by
        int             m_number = 0;
        QTimer          m_retry;
    };

} // namespace gf::connect
