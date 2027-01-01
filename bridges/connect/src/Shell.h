#pragma once

// What the shell sees and asks of Connect (docs/specs/connect.md): the paired devices for Quick Settings, the activities, a copy that
// passed the filters, the lock.

#include "Activities.h"
#include "Calls.h"
#include "Engine.h"
#include "Notices.h"
#include "PhoneTexts.h"
#include "Sender.h"
#include "Sessions.h"
#include "ShellLink.h"
#include "Texts.h"
#include "Transfers.h"

#include <QDBusObjectPath>
#include <QTimer>

namespace gf::connect {

    class Shell : public QObject {
        Q_OBJECT

      public:
        Shell(const QDBusConnection& bus, Engine& engine, ShellLink& link, Activities& activities, Transfers& transfers, Sender& sender, Notices& notices, Calls& calls, Sessions& sessions, Texts& texts, PhoneTexts& phoneTexts, QObject* parent = nullptr);

        static constexpr int kStateMs = 100;

      private slots:
        void onChosen(const QDBusMessage& message);

      private:
        void take(const ShellRequest& request);
        void sendState();
        // The session of a device, for the person to choose from; something to open.
        void sendSession(const QString& device, const QString& id, const QList<ItemDesktop>& desktops);
        void sendOpening(const Opening& opening);
        // The desktop's own file chooser (the portal), then the files go to `device`.
        void choose(const QString& device);
        Engine::Done answer(int seq);
        // Who can be written to and goes with the words, and how many phones give their messages.
        QJsonObject contactsFor(int seq, const QString& words);

        QDBusConnection          m_bus;
        Engine&                  m_engine;
        Notices&                 m_notices;
        ShellLink&               m_link;
        Activities&              m_activities;
        Transfers&               m_transfers;
        Sender&                  m_sender;
        Calls&                   m_calls;
        Sessions&                m_sessions;
        Texts&                   m_texts;
        PhoneTexts&              m_phoneTexts;
        QTimer                   m_state;
        QJsonObject              m_told;
        QHash<QString, QString>  m_choosing; // the portal's request -> the device
        int                      m_requests = 0;
        bool                     m_hello    = false;
    };

} // namespace gf::connect
