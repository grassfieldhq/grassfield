#pragma once

// A phone's notifications here (R-6.14.7, CN-11): each under its own app's name with the device it comes from, answered in place when
// the app on the phone offers it, dismissed on both sides. The engine's own notifications are silenced (kdeconnect.notifyrc); this
// reads what it holds and sends one of ours.

#include "Engine.h"
#include "Notices.h"

#include <QList>
#include <QTimer>

#include <optional>

namespace gf::connect {

    // What a phone says of one of its notifications, cleaned and bounded: another machine's text (R12).
    struct NoteText {
        QString key; // the phone's own id, the same after a reconnection
        QString app;
        QString title;
        QString body;
        QString icon; // the picture the engine downloaded, an absolute path or ""
        QString replyId;
        bool    silent      = false;
        bool    dismissable = false;

        bool operator==(const NoteText&) const = default;
    };
    // From the engine's properties; nothing without an app or a text.
    std::optional<NoteText> noteText(const QVariantMap& properties);
    // The engine gives a conversation as markup ("<b>Ada</b>\nHello<br/>…"), escaped: as plain lines ("Ada: Hello").
    QString conversationText(const QString& markup);

    class PhoneNotes : public QObject {
        Q_OBJECT

      public:
        PhoneNotes(Engine& engine, Notices& notices, QObject* parent = nullptr);

        static constexpr int kMaxNotes = 64;
        static constexpr int kMaxReply = 4000;
        // After an answer the app on the phone often posts the conversation again with the answer in it: not news.
        static constexpr int kAfterReplyMs = 3000;
        // What a phone that came back has not posted again by then is no longer on it.
        static constexpr int kReturnMs = 10000;

      private:
        struct Note {
            QString  device;
            QString  number;    // the engine's, "" while the phone is away
            uint     shown = 0; // ours, 0 while it is being sent
            NoteText text;
            QString  answer;    // the last answer sent from here
            qint64   answeredAt = 0;
        };

        void posted(const QString& device, const QString& number);
        void gone(const QString& device, const QString& number);
        void show(Note& note);
        void answered(uint shown, const QString& text);
        void closed(uint shown, uint reason);
        // Drops what belongs to a device that may no longer show anything, and follows the phones that go and come back.
        void review();
        Note* byKey(const QString& device, const QString& key);

        Engine&               m_engine;
        Notices&              m_notices;
        QList<Note>           m_notes; // oldest first
        QHash<QString, QTimer*> m_away; // the phones that were away; their timer runs once they are back
    };

} // namespace gf::connect
