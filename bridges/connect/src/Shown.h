#pragma once

// Asks the apps that say it what each of their windows shows (docs/specs/connect.md; apps/shownwindows.h is the other side):
// org.grassfield.Shown1.Windows() at org.grassfield.Shown.p<pid>, a JSON text. An app that does not say has no such name.

#include <QDBusConnection>
#include <QHash>
#include <QList>
#include <QObject>

#include <functional>

namespace gf::connect {

    struct ShownWindow {
        QString title;
        QString url;      // a file:, http: or https: address
        int     page = 0; // from 1; 0 unknown
        bool    key  = false;

        bool operator==(const ShownWindow&) const = default;
    };
    QList<ShownWindow> shownWindows(const QString& json);

    class Shown : public QObject {
        Q_OBJECT

      public:
        explicit Shown(const QDBusConnection& bus, QObject* parent = nullptr) : QObject(parent), m_bus(bus) {}

        using Answer = std::function<void(const QHash<qint64, QList<ShownWindow>>& windows)>;
        // Answers once every one has answered, or after kWaitMs for those that did not.
        void ask(const QList<qint64>& pids, const Answer& answer);

        static constexpr int kWaitMs    = 700;
        static constexpr int kMaxWindows = 64;

      private:
        QDBusConnection m_bus;
    };

} // namespace gf::connect
