// What Grassfield Messages makes of the answers of grassfield-connect (org.grassfield.Connect1; docs/specs/messages.md): pure
// functions, tested without a bus. Everything comes from a phone: each text is shown as plain text, never read as markup.
#pragma once

#include <QByteArray>
#include <QDateTime>
#include <QJsonObject>
#include <QLocale>
#include <QString>
#include <QVariantList>

namespace messages {

struct Phone
{
    QString id;
    QString name;
    bool reachable = false;
    // The phone lets its messages be read ("usable"), and the person allowed it here ("allowed").
    bool usable = false;
    bool allowed = false;
    // An iPhone, which gives them over Bluetooth without an app: `id` is its address there, and it writes to e-mail addresses too.
    bool bluetooth = false;

    bool operator==(const Phone &o) const
    {
        return id == o.id && name == o.name && reachable == o.reachable && usable == o.usable && allowed == o.allowed && bluetooth == o.bluetooth;
    }
};

// A message of this app's, until the phone sends it back among its own.
struct Pending
{
    // Given: the phone gave it back, so it is shown with the phone's own. It is kept while another with the same words waits for its turn.
    enum class State { Sending, Unconfirmed, Failed, Given };

    int key = 0;
    QString phone;
    qint64 thread = -1; // -1: a new conversation, `number` says with whom
    QString number;
    QString to; // the person's name, else the number
    QString text;
    qint64 date = 0;   // Unix ms
    qint64 newest = 0; // the date of the last message known when it was sent, by the phone's clock: its own copy comes after it
    State state = State::Sending;
    bool handed = false; // grassfield-connect took it: the phone can give it back from now on
};

// The paired devices of the service's State() that messages can come from: phones, whatever says it has them, and the iPhones that give
// them over Bluetooth. The ones that are here first, then by name.
QList<Phone> phonesOf(const QByteArray &state);

// "Ana", "Ana, Bo", or the numbers of those without a name.
QString titleOf(const QJsonArray &people);

// Now, yesterday, a day of this week, or a date: what a list says beside a conversation.
QString shortTime(qint64 date, const QDateTime &now, const QLocale &locale);
QString dayTitle(qint64 date, const QDateTime &now, const QLocale &locale);

// The conversations of Conversations() whose people, number or last words hold `query`: {key, thread, title, text, time, read}.
QVariantList threadRows(const QJsonObject &answer, const QString &query, const QDateTime &now, const QLocale &locale);

// The messages of Conversation(), the newest first, those of `pending` before them: {key, mine, from, to (whom a new message is for, or ""), text, time, spoken, day (a
// title above the first one of a day, or ""), first (of a run by the same person), state, pending (its key or 0), parts: [{part,
// file, kind ("image", "video", "audio", "other"), picture (a data: address or "")}]}.
QVariantList messageRows(const QJsonObject &answer, const QList<Pending> &pending, const QDateTime &now, const QLocale &locale);

// The phone gives this app's messages back among its own: each of `messages` that was sent from there, with the same words and newer than
// what was known then, is one of `pending`, the oldest first, and never two of them. Those that all came back are taken out.
void settle(QList<Pending> &pending, const QString &phone, qint64 thread, const QJsonArray &messages);

// The contacts of People() whose name or number holds `query`, at most `most`: {name, number}.
QVariantList suggestions(const QJsonArray &people, const QString &query, int most);
// A number that a message can be written to, as typed or a contact's, or an address when `mail`; "" otherwise.
QString numberOf(const QJsonArray &people, const QString &typed, bool mail);
// "06 12 34 56 78" and "+33612345678" are one person; an e-mail address, or a name ("BANK24"), only itself.
bool samePerson(const QString &one, const QString &other);

} // namespace messages
