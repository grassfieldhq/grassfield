#pragma once

// What Connect shows as In Progress (ADR-0052, R-6.14): a transfer, a call. The shell is told over our own socket and not
// through org.grassfield.Ongoing1, which knows an application by its unit: this service is not one. Same fields, same limits.

#include <QHash>
#include <QJsonObject>
#include <QList>
#include <QObject>
#include <QTimer>

#include <optional>

namespace gf::connect {

    struct Activity {
        struct Button {
            QString id;    // [a-z][a-z0-9-]{0,31}
            QString label; // at most 24 characters
            bool    operator==(const Button&) const = default;
        };
        QString               kind; // transfer, progress, call
        QString               title;
        QString               subtitle;
        std::optional<double> progress; // 0..1
        qint64                started = 0; // Unix ms, 0 none
        QList<Button>         actions; // at most 3
        // A call: where it stands (ringing, dialing, active, held), whether its sound is on this computer, and the Bluetooth address of its
        // phone, by which the shell finds the sound to mute.
        QString               phase;
        QString               address;
        bool                  here = false;
        bool                  operator==(const Activity&) const = default;
    };

    class Activities : public QObject {
        Q_OBJECT

      public:
        explicit Activities(QObject* parent = nullptr);

        // `key` is the caller's ("transfer-3"). At most two updates a second each, but for a call that moves on; the last one always goes.
        void set(const QString& key, const Activity& activity);
        void end(const QString& key);
        // Everything again, for a shell that has just connected.
        void replay();
        // The key behind an id the shell gave back, "" when unknown.
        QString keyOf(const QString& id) const;

        static constexpr int kIntervalMs = 500;

      signals:
        void message(const QJsonObject& line);

      private:
        struct Shown {
            QString  id; // 16 hexadecimal digits, what the shell sees
            Activity wanted;
            Activity sent;
            bool     told = false;
            qint64   at   = 0;
        };
        void tell(Shown& shown);
        void flush();

        QHash<QString, Shown> m_shown;
        QTimer                m_timer;
    };

} // namespace gf::connect
