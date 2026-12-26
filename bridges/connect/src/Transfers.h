#pragma once

// The transfers of the engine, as In Progress activities with Stop (R-6.14, CN-10). The engine reports a transfer the way every KDE
// program does, to the desktop's progress server (org.kde.kuiserver, org.kde.JobViewServerV2 and org.kde.JobViewV3 of KJobWidgets);
// nobody serves it in this session, so this does, **for the engine only**: any other KDE program is told to keep its own progress
// window, as it does today.

#include "Activities.h"
#include "Engine.h"

#include <QDBusVirtualObject>
#include <QMap>

namespace gf::connect {

    class Transfers : public QDBusVirtualObject {
        Q_OBJECT

      public:
        Transfers(const QDBusConnection& bus, Engine& engine, Activities& activities, QObject* parent = nullptr);

        // False when another program is the session's progress server: transfers then show there.
        bool serve();

        QString introspect(const QString& path) const override;
        bool    handleMessage(const QDBusMessage& message, const QDBusConnection& connection) override;

        // `key` as given to Activities.
        void stop(const QString& key);
        bool sending() const;
        bool receiving() const;

        static constexpr int kMaxViews = 8;
        // A transfer shorter than this shows nothing: its notification says it arrived.
        static constexpr int kShowAfterMs = 1000;

        // "3 files, 12 MB of 300 MB"
        static QString amounts(int files, qint64 done, qint64 total);

      signals:
        // A transfer from this computer ended, well or not.
        void sent();

      private:
        struct View {
            QVariantMap state;
            QTimer*     timer = nullptr; // runs until it may be shown
        };
        void show(int number);
        void end(int number);
        static QString key(int number) { return QStringLiteral("transfer-%1").arg(number); }

        QDBusConnection  m_bus;
        Engine&          m_engine;
        Activities&      m_activities;
        QMap<int, View>  m_views;
        int              m_next = 0;
    };

} // namespace gf::connect
