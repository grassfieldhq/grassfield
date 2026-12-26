#pragma once

// Continue on another computer, and resume what is open there (docs/specs/connect.md CN-14, CN-15; ADR-0093 D8, lot C4), between two
// Grassfield computers. This side of it both ways: it says what a window or the whole session shows, and gets, lists and opens what
// the other one said. Nothing opens without a click; a document travels only when someone opens it, and only one that was named to
// that very computer.

#include "Engine.h"
#include "Notices.h"
#include "Peer.h"
#include "Shown.h"
#include "Transfers.h"

#include <QElapsedTimer>

namespace gf::connect {

    // A window as the shell knows it.
    struct OpenWindow {
        QString app;
        QString name; // the app's name
        QString title;
        qint64  pid = 0;
        QString url; // what its player plays, "" unknown
    };
    struct OpenDesktop {
        QString           name;
        QList<OpenWindow> windows;
    };

    // Something to open here, for the shell to do.
    struct Opening {
        QString device;
        QString id;         // the session it comes from; "" for an offer
        int     index = -1; // its number in that session
        Item    item;
        QString path;         // File, Folder: absolute, here
        bool    safe = false; // File: a click may open it with its own app (Notices.h, opensSafely)
    };

    // What becomes of an item on this computer.
    enum class Standing {
        Here,   // it opens as it is: an app, a page, a folder that exists here too, a document that is the same here
        Copy,   // a document that would be copied here
        Absent, // a folder that this computer does not have
    };

    class Sessions : public QObject {
        Q_OBJECT

      public:
        // `home`: the home folder, whose paths mean something on both computers.
        Sessions(Engine& engine, Notices& notices, Shown& shown, const Transfers& transfers, const QString& home, QObject* parent = nullptr);

        // Offers what `window` shows to `device`. "nothing": it shows nothing that another computer could open; "silent": no answer.
        void continueOn(const QString& device, const OpenWindow& window, Engine::Done done);
        // Asks `device` what is open there: listed(), then "". Else "closed" (it does not allow it), "busy", "silent", "unknown".
        void ask(const QString& device, Engine::Done done);
        // Opens these items of the session `id` of `device`: opened() for each, at once or when its document has come.
        void take(const QString& device, const QString& id, const QList<int>& items);

        // A shell is there: only it knows the windows.
        void setShell(bool there) { m_shell = there; }
        // Its answer to windowsWanted().
        void windows(const QString& id, const QList<OpenDesktop>& desktops);

        // Whether this file, just received, is one that was asked for: it is then opened, and nobody else has to speak of it.
        bool arrived(const QString& device, const QString& path);

        Standing standing(const Item& item) const;

        static constexpr int    kAnswerMs   = 6000;
        static constexpr int    kArrivalMs  = 20000; // for a document to come, or to be on its way
        static constexpr int    kMaxGiven   = 8;     // what was named to one computer, the last ones
        static constexpr qint64 kGivenMs    = 12 * 3600 * 1000;

      signals:
        void windowsWanted(const QString& id);
        void listed(const QString& device, const QString& id, const QList<gf::connect::ItemDesktop>& desktops);
        void opened(const gf::connect::Opening& opening);

      private:
        // What was named to a computer: it can ask for these documents and no others.
        struct Given {
            QString     id;
            QStringList paths; // by item; "" for one that is not a document
            bool        session = false;
            qint64      at      = 0;
        };
        struct Waiting { // something said to `device`, that it has to answer
            QString      device;
            Engine::Done done;
            QTimer*      timer = nullptr;
        };
        struct Awaited { // a document asked for
            QString device;
            QString id; // of the offer or the session
            int     index = -1;
            Item    item;
            bool    offer = false;
            QTimer* timer = nullptr;
        };

        void hear(const QString& device, const PeerMessage& message);
        void offered(const QString& device, const PeerMessage& message);
        void answerAsk(const QString& device, const QString& id);
        void fetched(const QString& device, const PeerMessage& message);
        void refused(const QString& device, const PeerMessage& message);
        void tell(const QString& device, const PeerMessage& message, Engine::Done done = [](const QString&) {});
        void wait(const QString& id, const QString& device, Engine::Done done);
        void settle(const QString& id, const QString& device, const QString& error);
        void give(const QString& device, const QString& id, const QStringList& paths, bool session);
        // Opens an item of the offer or the session `id`; its document is asked for first when it is not here.
        void open(const QString& device, const QString& id, int index, const Item& item, bool offer);
        // The document that was asked for as item `index`; `found` tells whether it was still waited for.
        std::optional<Awaited> stopAwaiting(const QString& device, const QString& id, int index);
        void drop(const QString& device); // it is not a paired device any more
        QString here(const Item& item) const; // the same document or folder in this home folder, "" when there is none
        // The item for a window, and the path of its document.
        Item    itemOf(const OpenWindow& window, const ShownWindow* shows, QString* path) const;
        QString nameOf(const QString& device) const;

        Engine&                                  m_engine;
        Notices&                                 m_notices;
        Shown&                                   m_shown;
        const Transfers&                         m_transfers;
        QString                                  m_home;
        bool                                     m_shell = false;
        QElapsedTimer                            m_clock;
        QHash<QString, QList<Given>>             m_given;    // device ->
        QHash<QString, Waiting>                  m_waiting;  // id ->
        QHash<QString, QString>                  m_asking;   // id of a question to the shell -> the device that asks
        QHash<QString, PeerMessage>              m_sessions; // device -> the last session it told
        QList<Awaited>                           m_awaited;
    };

} // namespace gf::connect
