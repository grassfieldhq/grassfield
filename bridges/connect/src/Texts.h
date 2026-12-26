#pragma once

// A phone's SMS (ADR-0093 lot C6, CN-19): what the engine says of them, cleaned and bounded, kept in memory while the phone is there and the
// permission is on. The phone keeps them; nothing of a message is written on this computer.

#include "Engine.h"
#include "People.h"

#include <QJsonArray>
#include <QJsonObject>
#include <QMap>
#include <QTimer>

#include <optional>

class QDBusArgument;

namespace gf::connect {

    // One end of a conversation, and a file of a message, as the engine's D-Bus interface has them.
    struct TextAddress {
        QString address;
    };
    struct TextPart {
        qint64  part = 0;
        QString mime;
        QString thumbnail; // base64
        QString file;

        bool operator==(const TextPart&) const = default;
    };
    QDBusArgument&       operator<<(QDBusArgument& argument, const TextAddress& address);
    const QDBusArgument& operator>>(const QDBusArgument& argument, TextAddress& address);

    struct Text {
        enum class State { Received, Sent, Sending, Failed };

        qint64          thread = 0;
        qint64          number = 0; // the phone's own, unique there
        qint64          date   = 0; // Unix ms
        QString         body;
        State           state = State::Received;
        bool            read  = true;
        QStringList     addresses;
        QList<TextPart> parts;

        bool operator==(const Text&) const = default;
    };

    // Of the engine's structure; nothing for a draft, and for what is not one.
    std::optional<Text> textOf(const QVariant& message);
    // What a number may be written with; "" when it is not one that can be written to.
    QString writable(const QString& number);
    // A message of a conversation, and a conversation by its last message, as org.grassfield.Connect1 says them.
    QJsonObject jsonOf(const Text& text);
    QJsonObject lastOf(const Text& text, const QJsonArray& people);

    class Texts : public QObject {
        Q_OBJECT

      public:
        // `runtime`: a folder of the session ($XDG_RUNTIME_DIR/grassfield/messages) for the pictures that are opened.
        Texts(Engine& engine, People& people, const QString& runtime, QObject* parent = nullptr);

        // {"state": "off" | "waiting" | "ready", "threads": [...]}, the newest first. Asks the phone for them the first time.
        QJsonObject conversations(const QString& id);
        // {"thread", "people", "messages": [...], "more": bool, "answers": bool}, the oldest first; asks the phone until there are `count`.
        QJsonObject conversation(const QString& id, qint64 thread, int count);
        QJsonArray  people(const QString& id);

        void answer(const QString& id, qint64 thread, const QString& body, Engine::Done done);
        void write(const QString& id, const QStringList& numbers, const QString& body, Engine::Done done);
        // The path of a picture, a film or a sound of a message.
        using Got = std::function<void(const QString& error, const QString& path)>;
        void file(const QString& id, qint64 part, const QString& name, Got got);

        static constexpr int kMaxThreads  = 1000;
        static constexpr int kMaxMessages = 1000; // of a conversation
        static constexpr int kMaxBody     = 20000;
        static constexpr int kMaxTo       = 20;
        static constexpr int kAskAgainMs  = 20000;
        static constexpr int kFileMs      = 20000;
        static constexpr qint64 kMaxFile  = 64LL << 20;

      signals:
        // `thread`: -1 for the list itself.
        void changed(const QString& id, qint64 thread);

      private slots:
        void onMessage(const QDBusMessage& message);
        void onLoaded(const QDBusMessage& message);
        void onFile(const QDBusMessage& message);

      private:
        using Key = std::pair<qint64, qint64>; // the date, then the number
        struct Thread {
            QMap<Key, Text> texts;
            bool            opened = false; // a window shows it: more than its last message is kept
            bool            whole  = false; // the phone has no older one
            int             asked  = 0;
            int             before = 0; // how many there were when it was asked
            qint64          askedAt = 0;
        };
        struct Phone {
            QHash<qint64, Thread> threads;
            qint64                askedAt = 0;
            bool                  ready   = false;
        };
        struct Wanted {
            QString id;
            QString name;
            Got     got;
            QTimer* patience = nullptr;
        };

        QJsonArray peopleOf(const QString& id, const QStringList& addresses);
        void       clear(const QString& id);

        Engine&               m_engine;
        People&               m_people;
        QString               m_runtime;
        QHash<QString, Phone> m_phones;
        QList<Wanted>         m_wanted;
    };

} // namespace gf::connect

Q_DECLARE_METATYPE(gf::connect::TextAddress)
