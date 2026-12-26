#pragma once

// The notification service that iPhones offer over Bluetooth (its specification: ADR-0093, Sources; lot C5), without any bus: eight
// bytes for each notification that comes, changes or goes, a question for its texts, an answer cut into pieces, and two actions. All of
// it is another machine's data (R12): what is not exactly as specified is dropped.

#include <QByteArray>
#include <QHash>
#include <QString>

#include <optional>

namespace gf::connect::alerts {

    inline const QString kService = QStringLiteral("7905f431-b5ce-4e99-a40f-4b1e122d00d0");
    inline const QString kSource  = QStringLiteral("9fbf120d-6301-42d9-8c58-25e699a21dbd");
    inline const QString kControl = QStringLiteral("69d1d8f3-45e1-49a8-9821-9bbdfdaad9d9");
    inline const QString kData    = QStringLiteral("22eac6e9-24d6-4bb5-be44-b36ace7c7bfb");

    struct Event {
        enum class Kind { Added, Changed, Gone };

        Kind    kind     = Kind::Added;
        bool    silent   = false;
        bool    earlier  = false; // it was on the phone before this connection
        bool    positive = false; // it has this action
        bool    negative = false;
        bool    ringing  = false; // an incoming call
        quint32 id       = 0;     // the phone's, for this connection only
    };
    std::optional<Event> readEvent(const QByteArray& packet);

    struct Texts {
        QString app; // its identifier
        QString title;
        QString subtitle;
        QString message;
        QString date; // the phone's own clock, "20261226T093000"
        QString positive;
        QString negative;
    };

    // One question to the phone; one at a time.
    struct Question {
        quint32 id = 0;  // the notification, or
        QString app;     // the app whose name is asked

        QByteArray bytes() const;
    };
    QByteArray action(quint32 id, bool positive);

    // The answer to one question, put together from the pieces the connection carries.
    class Answer {
      public:
        explicit Answer(const Question& question);

        enum class State { Partial, Complete, Wrong };
        State add(const QByteArray& packet);

        // Its first piece has come.
        bool begun() const { return !m_bytes.isEmpty(); }

        Texts   texts() const;
        QString appName() const;

        // More than was asked for: the texts asked for are cut by the phone.
        static constexpr qsizetype kMaxBytes = 8 * 1024;

      private:
        QByteArray                m_head; // what the answer begins with
        QByteArray                m_wanted; // the attributes asked for, in their order
        QByteArray                m_bytes;
        QHash<int, QByteArray>    m_values;
        QString                   m_app;
    };

    // An app's identifier can be asked for only when it cannot end the question early.
    bool isAppId(const QString& id);

} // namespace gf::connect::alerts
