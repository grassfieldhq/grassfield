#pragma once

// The pictures applications attach to their notifications (Pixels.h). Quickshell keeps the image-data hint to itself, so the bridge
// watches the calls the notification server gets: a second connection to the session bus, a monitor
// (org.freedesktop.DBus.Monitoring) that receives a copy of the Notify calls and of the server's answers and can send nothing. Of a
// Notify call only the picture is read, the texts are skipped; the answer gives the notification's id, which is how the shell knows it.
//
// sd-bus, not QtDBus: QtDBus answers every call it receives, which ends a monitor's connection.

#include "Pixels.h"

#include <QHash>
#include <QList>
#include <QObject>
#include <QSocketNotifier>
#include <QString>
#include <QTimer>

#include <functional>
#include <memory>
#include <optional>

struct sd_bus;
struct sd_bus_message;

namespace gf::menubridge::pictures {

    // The picture of a Notify call (susssasa{sv}i): image-data, else image_data, else icon_data, as Quickshell takes them. `attached`:
    // it has one. nullopt: none, or one that does not hold.
    struct Attached {
        bool                  attached = false;
        std::optional<Pixels> pixels;
    };
    Attached attachedTo(sd_bus_message* notify);

    class NotifyWatch : public QObject {
      public:
        // The picture of notification `id`; nullopt for one that is refused.
        using Picture = std::function<void(quint32 id, const std::optional<Pixels>& pixels)>;

        explicit NotifyWatch(Picture picture);
        ~NotifyWatch() override;

        // Watches the notification server whose unique bus name is `owner`; "" stops.
        void watch(const QString& owner);
        bool watching() const {
            return m_bus != nullptr;
        }

      private:
        static constexpr int kMaxPending = 64;
        static constexpr int kRetryMs    = 5000;

        void open();
        void close();
        void process();
        void handle(sd_bus_message* message);

        struct Pending {
            QByteArray            sender;
            quint64               cookie = 0;
            std::optional<Pixels> pixels;
        };
        Picture                          m_picture;
        QString                          m_owner;
        sd_bus*                          m_bus = nullptr;
        std::unique_ptr<QSocketNotifier> m_readable;
        QTimer                           m_retry;
        QList<Pending>                   m_pending; // calls with a picture, waiting for the server's answer
    };

} // namespace gf::menubridge::pictures
