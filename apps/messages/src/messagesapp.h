// Grassfield Messages' backend (docs/specs/messages.md; ADR-0103 lots C6 and C7, CN-19, CN-21): a phone's messages through grassfield-connect
// (org.grassfield.Connect1 on the session bus). The phone keeps them; nothing of a message is written on this computer, and nothing is
// remembered when the window closes.
#pragma once

#include "appearance.h"
#include "messagelogic.h"
#include "rowmodel.h"

#include <QDBusConnection>
#include <QDBusServiceWatcher>
#include <QHash>
#include <QJsonArray>
#include <QJsonObject>
#include <QLocale>
#include <QTimer>

#include <functional>

class QDBusPendingCallWatcher;

namespace messages {

class MessagesApp : public AppearanceSettings
{
    Q_OBJECT
    // What the window shows for the phone: "off" (Connect is off), "none" (no phone is added), "away", "cannot" (the phone does not
    // give its messages), "closed" (not allowed here), "waiting" (asked, nothing yet), "refused" (an iPhone's owner has not allowed them on
    // it) or "ready".
    Q_PROPERTY(QString state READ state NOTIFY stateChanged)
    // {id, name, reachable}, and the one shown.
    Q_PROPERTY(QVariantList phones READ phones NOTIFY stateChanged)
    Q_PROPERTY(QString phone READ phone WRITE setPhone NOTIFY stateChanged)
    Q_PROPERTY(QString phoneName READ phoneName NOTIFY stateChanged)
    // It is an iPhone, reached over Bluetooth.
    Q_PROPERTY(bool bluetooth READ bluetooth NOTIFY stateChanged)
    Q_PROPERTY(QString query READ query WRITE setQuery NOTIFY queryChanged)
    Q_PROPERTY(QObject *threads READ threads CONSTANT)
    // The conversation shown, "" for none; its messages, the newest first; with whom.
    Q_PROPERTY(QString thread READ thread NOTIFY threadChanged)
    Q_PROPERTY(QString title READ title NOTIFY threadChanged)
    Q_PROPERTY(QObject *messages READ messages CONSTANT)
    // The phone may have older ones than those shown.
    Q_PROPERTY(bool more READ more NOTIFY threadChanged)
    // The conversation shown can be answered from here.
    Q_PROPERTY(bool answers READ answers NOTIFY threadChanged)
    // Whom a call of the conversation shown goes to, "" when it is with several people or has no number, and whether the phone can call from here
    // (docs/specs/connect.md, ADR-0111).
    Q_PROPERTY(QString callee READ callee NOTIFY threadChanged)
    Q_PROPERTY(bool calls READ calls NOTIFY stateChanged)
    // A new message is being written (its recipient, then its messages until the conversation is there).
    Q_PROPERTY(bool composing READ composing NOTIFY threadChanged)
    // The part of a message on its way from the phone, "" for none.
    Q_PROPERTY(QString fetching READ fetching NOTIFY fetchingChanged)

public:
    explicit MessagesApp(const QDBusConnection &bus, QObject *parent = nullptr);

    QString state() const { return m_state; }
    QVariantList phones() const;
    QString phone() const { return m_phone; }
    void setPhone(const QString &id);
    QString phoneName() const;
    bool bluetooth() const;
    QString query() const { return m_query; }
    void setQuery(const QString &query);
    QObject *threads() { return &m_threads; }
    QString thread() const { return m_thread; }
    QString title() const { return m_title; }
    QObject *messages() { return &m_messages; }
    bool more() const { return m_more; }
    bool answers() const { return m_answers; }
    QString callee() const { return m_callee; }
    bool calls() const;
    bool composing() const { return m_composing; }
    QString fetching() const { return m_fetching; }

    Q_INVOKABLE void openThread(const QString &thread);
    Q_INVOKABLE void compose();
    // Asks for older messages of the conversation (its top was reached).
    Q_INVOKABLE void older();
    // Into the conversation shown.
    Q_INVOKABLE void answer(const QString &text);
    // To a number, a contact's whole name, or an e-mail address when the phone takes one; false when it is none of them.
    Q_INVOKABLE bool writeTo(const QString &to, const QString &text);
    // The conversation there is already with this number alone, "" for none.
    Q_INVOKABLE QString threadWith(const QString &number) const;
    Q_INVOKABLE QString numberOf(const QString &typed) const { return messages::numberOf(m_people, typed, bluetooth()); }
    Q_INVOKABLE QVariantList suggestions(const QString &query) const { return messages::suggestions(m_people, query, kSuggestions); }
    // A message that did not leave, or was not confirmed: again, or away.
    Q_INVOKABLE void again(int pending);
    Q_INVOKABLE void discard(int pending);
    // A picture, a film or a sound of a message: in the Viewer.
    Q_INVOKABLE void openPart(const QString &part, const QString &file);
    Q_INVOKABLE void allow();
    Q_INVOKABLE void openConnectSettings();
    // The phone calls the person of the conversation shown. The menu bar shows the call, and grassfield-connect says it when it could not be placed.
    Q_INVOKABLE void placeCall();
    Q_INVOKABLE void copy(const QString &text) const;
    // A button of José's capsule beside the selection (ADR-0127 D-7, apps/shellcall.h). A message goes to no company: a model of this computer answers (Q-184).
    Q_INVOKABLE void askJoseBeside(const QString &what, const QString &selected, double x, double y, double top, bool writes) const;

    // Messages of a conversation, asked at a time.
    static constexpr int kPage = 40;
    static constexpr int kSuggestions = 8;
    // A phone gives a message back once its network took it.
    static constexpr int kConfirmMs = 30000;
    // The phone is asked again for its conversations while it has said nothing (grassfield-connect's own rhythm).
    static constexpr int kAskAgainMs = 21000;

    // Tests only.
    void setConfirmMs(int ms) { m_confirmMs = ms; }
    std::function<bool(const QString &program, const QStringList &args)> start;

public slots:
    void refresh();

signals:
    void stateChanged();
    void queryChanged();
    void threadChanged();
    void fetchingChanged();
    // One sentence to show.
    void failed(const QString &message);

private slots:
    void onMessages(const QString &device, qlonglong thread);

private:
    using Answered = std::function<void(const QString &error, const QString &text)>;
    void call(const QString &method, const QVariantList &arguments, int timeout, Answered answered);
    void setPhones(const QList<Phone> &phones, bool on);
    void updateState();
    void readThreads();
    void readThread();
    void show();
    // Without a word: who calls it says threadChanged() once it is where it goes.
    void leaveThread();
    void send(int pending);
    void settle();
    // The date of the last message known of this conversation.
    qint64 newestIn(const QString &thread) const;
    QString seen(const QString &thread) const { return m_phone + QLatin1Char('\n') + thread; }
    const Phone *current() const;

    QDBusConnection m_bus;
    QDBusServiceWatcher m_watcher;
    bool m_on = false;
    QList<Phone> m_phones;
    QString m_phone;
    // The phone the person chose, which may not be known yet (--phone).
    QString m_wanted;
    QString m_state = QStringLiteral("off");
    // The phone answered with its conversations, or that it does not give them.
    bool m_ready = false;
    bool m_refused = false;
    QString m_query;
    QJsonObject m_list;
    QJsonObject m_open;
    QJsonArray m_people;
    QString m_thread;
    QString m_title;
    int m_count = kPage;
    bool m_more = false;
    bool m_answers = true;
    QString m_callee;
    bool m_composing = false;
    // The message just written in New Message: its conversation opens once there is one.
    int m_writing = 0;
    // The conversations opened in this window (seen()), by the date of their last message then: shown as read here.
    QHash<QString, qint64> m_seen;
    QList<Pending> m_pending;
    int m_lastPending = 0;
    int m_confirmMs = kConfirmMs;
    QString m_fetching;
    RowModel m_threads;
    RowModel m_messages;
    // Each question's number: an answer that a later one overtook is dropped.
    int m_askedState = 0;
    int m_askedThreads = 0;
    int m_askedThread = 0;
    QTimer m_askAgain;
    // The words "Today" and "Yesterday" follow the calendar.
    QTimer m_midnight;
};

} // namespace messages
