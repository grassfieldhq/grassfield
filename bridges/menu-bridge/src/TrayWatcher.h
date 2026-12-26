#pragma once

// org.kde.StatusNotifierWatcher at /StatusNotifierWatcher (ADR-0008 amendment 2026-12-25): the list of the applications' status
// items. Quickshell has one of its own, which takes every item whose name begins like the one that left (":1.7" and ":1.73") off its
// list and tells the menu bar about the last one only: the others stayed in the bar, dead, until the session ended (A4-40). The
// bridge owns the name when it is free, and Quickshell's host then reads this list; when the bridge goes, Quickshell's own takes the
// name and the applications register there again.
//
// Items and handle() are pure (QtCore only), unit-tested in tests/unit/menu-bridge/tst_pictures.cpp.

#include <QDBusConnection>
#include <QDBusVirtualObject>
#include <QString>
#include <QStringList>
#include <QVariantList>

#include <functional>

class QDBusServiceWatcher;

namespace gf::menubridge::tray {

    inline constexpr char kService[]   = "org.kde.StatusNotifierWatcher";
    inline constexpr char kInterface[] = "org.kde.StatusNotifierWatcher";
    inline constexpr char kPath[]      = "/StatusNotifierWatcher";
    inline constexpr int  kMaxItems    = 128;
    inline constexpr int  kMaxHosts    = 16;

    // The items and hosts registered, in their order. An item is "<bus name>/<object path>", as Quickshell's host reads it.
    class Items {
      public:
        // The item `argument` names in a call by `sender`: an object path of the sender's, a bus name (its item is at
        // /StatusNotifierItem) or both. "" for anything else.
        static QString qualified(const QString& argument, const QString& sender);
        // The bus name of an item.
        static QString serviceOf(const QString& item) {
            return item.section(QLatin1Char('/'), 0, 0);
        }

        // False when it is there already, or past the cap.
        bool        add(const QString& item);
        bool        addHost(const QString& host);
        // `service` left the bus: its items, and only its own, in their order.
        QStringList serviceGone(const QString& service);
        // True when it was a host.
        bool        hostGone(const QString& service);
        void        clear() {
            m_items.clear();
            m_hosts.clear();
        }
        const QStringList& items() const {
            return m_items;
        }
        const QStringList& hosts() const {
            return m_hosts;
        }

      private:
        QStringList m_items;
        QStringList m_hosts;
    };

    // What to do with one call on the watcher's interface or on org.freedesktop.DBus.Properties for it.
    struct Answer {
        bool         reply = false; // a reply with `values`, else the error `error`
        QVariantList values;
        QString      error;
        QString      message;
        QString      item; // a new item: announce it
        QString      host; // a new host: announce it
    };
    Answer handle(Items& items, const QString& interface, const QString& member, const QString& signature, const QVariantList& args, const QString& sender);

    QString interfaceXml();

    class WatcherObject : public QDBusVirtualObject {
      public:
        // Runs after every change of the items.
        using Changed = std::function<void(const QStringList& items)>;

        explicit WatcherObject(Changed changed);

        // Attaches the watch of the applications' names to `connection` (call once, before the object is registered).
        void    setConnection(const QDBusConnection& connection);
        void    clear();
        QString introspect(const QString& path) const override;
        bool    handleMessage(const QDBusMessage& message, const QDBusConnection& connection) override;

        const Items& items() const {
            return m_items;
        }
        // `service` left the bus.
        void gone(const QString& service);

      private:
        void announce(const char* signal, const QVariantList& args);
        void follow(const QString& service);

        QDBusConnection      m_bus;
        Items                m_items;
        Changed              m_changed;
        QDBusServiceWatcher* m_watcher = nullptr;
    };

} // namespace gf::menubridge::tray
