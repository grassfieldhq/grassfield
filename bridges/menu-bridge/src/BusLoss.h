#pragma once

// The bridge's session bus going away (a bus daemon restarted), as an event. QtDBus has no signal of its own for a closed
// connection, but libdbus delivers the local signal org.freedesktop.DBus.Local.Disconnected (path
// /org/freedesktop/DBus/Local) to the connection's own handlers when it reads the hang-up, and QtDBus hands it to a
// receiver connected to it like any other signal: this object turns it into a call. Checked on QtDBus 6.12: the call
// comes within milliseconds of the bus daemon's death.

#include <QObject>

#include <functional>
#include <utility>

namespace gf::menubridge {

    class BusLoss : public QObject
    {
        Q_OBJECT

    public:
        explicit BusLoss(std::function<void()> onLoss, QObject* parent = nullptr)
            : QObject(parent), m_onLoss(std::move(onLoss)) {}

    public Q_SLOTS:
        void disconnected()
        {
            if (m_onLoss)
                m_onLoss();
        }

    private:
        std::function<void()> m_onLoss;
    };

} // namespace gf::menubridge
