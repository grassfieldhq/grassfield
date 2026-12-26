#pragma once

// The messages an iPhone gives and takes over Bluetooth (the Message Access Profile, through BlueZ's obexd; ADR-0093 lot C7), without any
// bus: a line of its list, the text of one message, and the letter in which an answer is handed to it. All of it is another machine's
// data (R12): each text is cleaned and bounded, and what is not a message is dropped.

#include <QByteArray>
#include <QDateTime>
#include <QString>
#include <QStringList>
#include <QVariantMap>

#include <optional>

namespace gf::connect::mail {

    struct Entry {
        QString     path;      // obexd's object, for this session only
        qint64      number = 0; // the phone's own, unique there
        bool        sent   = false;
        QString     name;      // the other one's, as the phone writes it
        QStringList addresses; // a number, an e-mail address, or the name under which a company writes; several in a group
        QString     text;
        bool        cut  = false; // the list gives the beginning of a text
        bool        file = false; // it has a picture or another file, which the phone keeps
        bool        read = true;
        qint64      date = 0; // Unix ms

        bool operator==(const Entry&) const = default;
    };

    // Of obexd's Message1 properties; nothing for what is not a message between people (an e-mail, a notice).
    std::optional<Entry> entryOf(const QString& path, const QVariantMap& properties, bool sent);

    // A number or an e-mail address as it is written to, "" for what cannot be answered.
    QString writtenTo(const QString& address);
    // The letter that carries `text` to `to` (writtenTo); empty when there is nobody or nothing.
    QByteArray letterTo(const QString& to, const QString& text);
    // The whole text of a letter.
    std::optional<QString> textIn(const QByteArray& letter);

    // One conversation for each person or group, the same number each time: a window that shows one never finds another in its place.
    qint64 threadOf(const QStringList& addresses);

    // What a notification says of a message: who, the text (the phone cuts it), and when by the phone's clock.
    struct Heard {
        QString   title;
        QString   text;
        QDateTime date;
    };
    // The entry is the message of this notification. `names`: what the one who wrote is called in the contacts.
    bool isThat(const Entry& entry, const Heard& heard, const QStringList& names);

    // What obexd is asked for; its field is one byte.
    inline constexpr int       kListed   = 255;
    inline constexpr int       kMaxText  = 20000;
    inline constexpr int       kMaxTo    = 20;
    inline constexpr qsizetype kMaxBytes = 256 * 1024; // of a letter
    // The notification and the message are dated by the same clock.
    inline constexpr int kSameSeconds = 120;

} // namespace gf::connect::mail
