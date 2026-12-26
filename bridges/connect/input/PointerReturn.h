#pragma once

// Brings the pointer back from another computer (ADR-0093, lot C6). The engine captures it through the InputCapture portal and gives it back
// with Release, without the number of the capture; xdg-desktop-portal-hyprland 1.5.0 requires that number and does nothing ("Release missing
// activation_id"), so the pointer would stay away for good. This hears the engine's call and says it again with the number. When the engine or
// that portal is mended, it finds nothing to do.
//
// It hears one method of one interface on the session bus (org.freedesktop.DBus.Monitoring), and only the engine's.

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusVirtualObject>
#include <QHash>
#include <QObject>

#include <functional>

namespace gf::connect {

    class PointerReturn : public QObject {
        Q_OBJECT

      public:
        explicit PointerReturn(const QString& engine, const QString& backend = QStringLiteral("org.freedesktop.impl.portal.desktop.hyprland"), QObject* parent = nullptr);
        ~PointerReturn() override;

        bool start();

      private slots:
        void onActivated(const QDBusMessage& message);
        void onOver(const QDBusMessage& message);

      private:
        // Takes every message that is heard, and answers none: a monitor that speaks is sent away.
        class Ear : public QDBusVirtualObject {
          public:
            std::function<void(const QDBusMessage&)> heard;
            QString introspect(const QString&) const override { return {}; }
            bool    handleMessage(const QDBusMessage& message, const QDBusConnection&) override {
                if (heard)
                    heard(message);
                return true;
            }
        };
        void onRelease(const QDBusMessage& message);

        QString              m_engine;
        QString              m_backend;
        Ear                  m_ear;
        QHash<QString, uint> m_captures; // by the path of the session
    };

} // namespace gf::connect
