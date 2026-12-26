#pragma once

// The pictures of the status items that send pixels (IconPixmap; Pixels.h), for the shell's menu bar. The items are the watcher's
// (TrayWatcher.h, or another process's); each one is asked for its properties when it registers and when it says that its icon or its
// status changed. The shell gets the whole list, in the watcher's order, after every change that shows.

#include "PictureStore.h"
#include "Pixels.h"

#include <QByteArray>
#include <QDBusConnection>
#include <QHash>
#include <QObject>
#include <QString>
#include <QStringList>
#include <QTimer>
#include <QVariantMap>

#include <functional>
#include <optional>

namespace gf::menubridge::tray {

    inline constexpr int kMaxPixmaps  = 32;  // sizes read of one icon
    inline constexpr int kRefreshMs   = 100; // an animated icon is read again at most this often
    inline constexpr int kRetryMs     = 1000;  // an item that does not answer is asked again after this, twice as long each time
    inline constexpr int kRetryMaxMs  = 30000; // ... and at most this
    inline constexpr int kKeptOfItem  = 3;   // pictures of one item kept: the shell may still be loading the last one

    // What an item shows, of its properties (org.kde.StatusNotifierItem.GetAll).
    struct Shown {
        QString                         id;             // its Id
        // Quickshell draws this item from its pixels (or an overlay): the picture stands for them. The rule is Quickshell's
        // (StatusNotifierItem's icon): the attention icon while it needs attention, else the icon, by its name when it has one and no
        // overlay's name.
        bool                            drawn = false;
        std::optional<pictures::Pixels> pixels;         // checked, the overlay drawn on it; nullopt: none that holds
        QString                         name;           // the icon's name, when only its overlay made it `drawn`
        QString                         directory;      // the icon's own theme directory
    };
    Shown shown(const QVariantMap& properties);

    // The "tray" line: {"type":"tray","items":[{"id":"...","picture":"/...png"|"","name":"...","path":"..."}]}, the drawn items only.
    struct Line {
        QString id;
        QString picture;
        QString name;
        QString directory;
    };
    QByteArray trayMessage(const QList<Line>& items);

    class TrayPictures : public QObject {
        Q_OBJECT

      public:
        TrayPictures(const QDBusConnection& bus, pictures::Store* store, std::function<void(const QByteArray&)> send);

        // The watcher's items now, in its order.
        void       setItems(const QStringList& items);
        // The line as it is now (a shell that connects).
        QByteArray line() const;

      private slots:
        void onChanged(const QDBusMessage& signal);

      private:
        struct Item {
            Shown       shown;
            bool        known  = false; // it answered
            bool        asking = false;
            bool        again  = false; // it changed while it was asked
            int         failed = 0;     // answers that did not come, in a row
            QByteArray  png;
            QStringList files; // newest last
        };
        void subscribe(const QString& item, bool on);
        void ask(const QString& item);
        void answered(const QString& item, const QVariantMap& properties);
        void report();

        static constexpr int kCallTimeoutMs = 3000;

        QDBusConnection                        m_bus;
        pictures::Store*                       m_store;
        std::function<void(const QByteArray&)> m_send;
        QStringList                            m_order;
        QHash<QString, Item>                   m_items;
        QByteArray                             m_reported;
    };

} // namespace gf::menubridge::tray
