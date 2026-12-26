#pragma once

// The input that the engine sends, received the way the RemoteDesktop portal says: one end of a private socket is given to it (EIS, the
// server side of libei), and what comes there moves the virtual pointer and types on the virtual keyboards (CN-20).

#include "Typist.h"
#include "VirtualInput.h"

#include <QList>
#include <QObject>

struct eis;
struct eis_client;
struct eis_device;
struct eis_event;
struct eis_seat;
class QSocketNotifier;

namespace gf::connect {

    class InputServer : public QObject {
        Q_OBJECT

      public:
        InputServer(VirtualInput& input, Typist& typist, QObject* parent = nullptr);
        ~InputServer() override;

        // One more end of a socket for one program that sends, or -1. The caller owns it.
        int connectClient();

        // Closed, it reads what comes and does nothing with it. The engine does not notice that a session of the portal has ended (kdeconnect
        // 26.12.0 listens for that with the wrong signature), and would speak to nobody until it starts again: so its session stays, and this
        // is what the lock and the permission close.
        void setOpen(bool open);
        bool isOpen() const { return m_open; }
        // Nothing stays pressed.
        void releaseAll();

      private:
        struct Client {
            eis_client* client   = nullptr;
            eis_seat*   seat     = nullptr;
            eis_device* pointer  = nullptr;
            eis_device* absolute = nullptr; // moves to a place: made again when the screens change
            eis_device* keyboard = nullptr;
            eis_device* writer   = nullptr; // takes text
        };

        void    read();
        void    take(eis_event* event);
        void    act(eis_event* event);
        void    offer(Client& client);
        void    offerAbsolute(Client& client);
        void    drop(eis_client* client);
        Client* of(eis_client* client);

        VirtualInput&         m_input;
        Typist&               m_typist;
        eis*                  m_eis = nullptr;
        QSocketNotifier*      m_notifier = nullptr;
        QList<Client>         m_clients;
        bool                  m_open = false;
    };

} // namespace gf::connect
