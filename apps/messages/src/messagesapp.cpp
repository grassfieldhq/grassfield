#include "messagesapp.h"

#include "appscope.h"
#include "runmode.h"
#include "shellcall.h"
#include "translationloader.h"

#include <QClipboard>
#include <QCoreApplication>
#include <QDBusError>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QFileInfo>
#include <QGuiApplication>
#include <QJsonDocument>

#include <algorithm>

namespace messages {

namespace {
const QString kService = QStringLiteral("org.grassfield.Connect1");
const QString kPath = QStringLiteral("/org/grassfield/Connect1");
constexpr int kAskMs = 5000;
constexpr int kSendMs = 30000;
// grassfield-connect waits 20 s for the phone's file.
constexpr int kFileMs = 25000;
constexpr int kMaxCount = 1000;

QString numberAlone(const QJsonObject &thread)
{
    const QJsonArray people = thread.value(QLatin1String("people")).toArray();
    return people.size() == 1 ? people.first().toObject().value(QLatin1String("number")).toString() : QString();
}

qint64 newestOf(const QJsonArray &list)
{
    qint64 newest = 0;
    for (const QJsonValue &one : list)
        newest = qMax(newest, one.toObject().value(QLatin1String("date")).toInteger());
    return newest;
}

// A program of Grassfield's: next to this one (a build tree), or on the PATH.
QString program(const QString &name)
{
    const QString sibling = QCoreApplication::applicationDirPath() + QLatin1Char('/') + name;
    return QFileInfo(sibling).isExecutable() ? sibling : name;
}
} // namespace

MessagesApp::MessagesApp(const QDBusConnection &bus, QObject *parent)
    : AppearanceSettings(parent)
    , start(&grassfield::apps::startApplication)
    , m_bus(bus)
    , m_watcher(kService, bus, QDBusServiceWatcher::WatchForOwnerChange)
{
    connect(&m_watcher, &QDBusServiceWatcher::serviceOwnerChanged, this, &MessagesApp::refresh);
    m_bus.connect(kService, kPath, kService, QStringLiteral("Changed"), this, SLOT(refresh()));
    m_bus.connect(kService, kPath, kService, QStringLiteral("MessagesChanged"), this, SLOT(onMessages(QString, qlonglong)));
    connect(this, &AppearanceSettings::appearanceChanged, this, &MessagesApp::show);
    m_askAgain.setInterval(kAskAgainMs);
    connect(&m_askAgain, &QTimer::timeout, this, &MessagesApp::readThreads);
    connect(&m_midnight, &QTimer::timeout, this, [this, day = QDate::currentDate()]() mutable {
        if (day == QDate::currentDate())
            return;
        day = QDate::currentDate();
        show();
    });
    m_midnight.start(60 * 1000);
    refresh();
}

void MessagesApp::call(const QString &method, const QVariantList &arguments, int timeout, Answered answered)
{
    QDBusMessage message = QDBusMessage::createMethodCall(kService, kPath, kService, method);
    message.setAutoStartService(false);
    message.setArguments(arguments);
    auto *watcher = new QDBusPendingCallWatcher(m_bus.asyncCall(message, timeout), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [answered = std::move(answered)](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        const QDBusMessage reply = w->reply();
        if (reply.type() == QDBusMessage::ErrorMessage)
            answered(reply.errorName(), {});
        else
            answered({}, reply.arguments().value(0).toString());
    });
}

const Phone *MessagesApp::current() const
{
    const auto it = std::find_if(m_phones.cbegin(), m_phones.cend(), [this](const Phone &p) { return p.id == m_phone; });
    return it == m_phones.cend() ? nullptr : &*it;
}

QVariantList MessagesApp::phones() const
{
    QVariantList out;
    for (const Phone &p : m_phones)
        out.append(QVariantMap{{QStringLiteral("id"), p.id}, {QStringLiteral("name"), p.name}, {QStringLiteral("reachable"), p.reachable}});
    return out;
}

QString MessagesApp::phoneName() const
{
    const Phone *phone = current();
    return phone ? phone->name : QString();
}

bool MessagesApp::bluetooth() const
{
    const Phone *phone = current();
    return phone && phone->bluetooth;
}

bool MessagesApp::calls() const
{
    const Phone *phone = current();
    return phone && !phone->caller.isEmpty();
}

void MessagesApp::placeCall()
{
    if (calls() && !m_callee.isEmpty())
        call(QStringLiteral("Call"), {current()->caller, m_callee}, kSendMs, [](const QString &, const QString &) {});
}

void MessagesApp::refresh()
{
    const int asked = ++m_askedState;
    call(QStringLiteral("State"), {}, kAskMs, [this, asked](const QString &error, const QString &text) {
        // Nobody answers while Connect is off.
        if (asked == m_askedState)
            setPhones(error.isEmpty() ? phonesOf(text.toUtf8()) : QList<Phone>(), error.isEmpty());
    });
}

void MessagesApp::setPhones(const QList<Phone> &phones, bool on)
{
    if (on == m_on && phones == m_phones)
        return;
    m_on = on;
    m_phones = phones;
    // The one asked for; without a choice, the first that gives its messages, else the first.
    const auto has = [this](const QString &id) { return std::any_of(m_phones.cbegin(), m_phones.cend(), [&](const Phone &p) { return p.id == id; }); };
    if (!current() || (m_wanted != m_phone && has(m_wanted))) {
        const auto giving = std::find_if(m_phones.cbegin(), m_phones.cend(), [](const Phone &p) { return p.reachable && p.usable && p.allowed; });
        leaveThread();
        m_ready = m_refused = false;
        m_list = {};
        m_people = {};
        m_phone = has(m_wanted) ? m_wanted : giving != m_phones.cend() ? giving->id : m_phones.isEmpty() ? QString() : m_phones.first().id;
        emit threadChanged();
    }
    updateState();
    emit stateChanged();
}

void MessagesApp::setPhone(const QString &id)
{
    m_wanted = id;
    if (id == m_phone || std::none_of(m_phones.cbegin(), m_phones.cend(), [&](const Phone &p) { return p.id == id; }))
        return;
    leaveThread();
    m_phone = id;
    m_ready = m_refused = false;
    m_list = {};
    m_people = {};
    emit threadChanged();
    updateState();
    emit stateChanged();
}

void MessagesApp::updateState()
{
    const Phone *phone = current();
    const QString before = m_state;
    if (!m_on)
        m_state = QStringLiteral("off");
    else if (!phone)
        m_state = QStringLiteral("none");
    else if (!phone->reachable)
        m_state = QStringLiteral("away");
    else if (!phone->usable)
        m_state = QStringLiteral("cannot");
    else if (!phone->allowed)
        m_state = QStringLiteral("closed");
    else
        m_state = m_ready ? QStringLiteral("ready") : m_refused ? QStringLiteral("refused") : QStringLiteral("waiting");
    const bool open = m_state == QLatin1String("ready") || m_state == QLatin1String("waiting") || m_state == QLatin1String("refused");
    if (!open) {
        // grassfield-connect forgets a phone's messages when it goes, and so does this window. The conversation stays chosen.
        m_ready = m_refused = false;
        m_list = {};
        m_open = {};
        m_people = {};
        m_askAgain.stop();
        show();
    } else if (!m_ready && !m_askAgain.isActive()) {
        m_askAgain.start();
        readThreads();
    }
    if (m_state != before)
        emit stateChanged();
}

void MessagesApp::onMessages(const QString &device, qlonglong thread)
{
    if (device != m_phone)
        return;
    readThreads();
    if (!m_thread.isEmpty() && (thread < 0 || QString::number(thread) == m_thread))
        readThread();
}

void MessagesApp::readThreads()
{
    const int asked = ++m_askedThreads;
    call(QStringLiteral("Conversations"), {m_phone}, kAskMs, [this, asked, phone = m_phone](const QString &error, const QString &text) {
        if (asked != m_askedThreads || phone != m_phone || !error.isEmpty())
            return;
        const QJsonObject answer = QJsonDocument::fromJson(text.toUtf8()).object();
        const QString state = answer.value(QLatin1String("state")).toString();
        if (state == QLatin1String("refused") && !m_refused) {
            // It may be allowed on the phone at any time: it is asked again, as one that has not answered.
            m_refused = true;
            m_ready = false;
            m_list = {};
            m_open = {};
            m_people = {};
            show();
            updateState();
        }
        if (state != QLatin1String("ready"))
            return;
        const bool first = !m_ready;
        m_list = answer;
        m_ready = true;
        m_refused = false;
        m_askAgain.stop();
        if (first) {
            call(QStringLiteral("People"), {m_phone}, kAskMs, [this, phone](const QString &, const QString &people) {
                if (phone == m_phone)
                    m_people = QJsonDocument::fromJson(people.toUtf8()).array();
            });
            if (!m_thread.isEmpty())
                readThread();
        }
        settle();
        show();
        updateState();
    });
}

void MessagesApp::readThread()
{
    const int asked = ++m_askedThread;
    call(QStringLiteral("Conversation"), {m_phone, m_thread.toLongLong(), m_count}, kAskMs, [this, asked](const QString &error, const QString &text) {
        if (asked != m_askedThread || !error.isEmpty())
            return;
        const QJsonObject answer = QJsonDocument::fromJson(text.toUtf8()).object();
        if (answer.isEmpty())
            return;
        m_open = answer;
        settle();
        show();
    });
}

// The rows of both lists, from what is known now.
void MessagesApp::show()
{
    const QLocale locale = grassfield::i18n::formatsLocale(grassfield::i18n::systemLanguage(), formats());
    const QDateTime now = QDateTime::currentDateTime();
    const QJsonArray list = m_list.value(QLatin1String("threads")).toArray();
    QHash<QString, qint64> dates;
    QString title;
    QString callee;
    for (const QJsonValue &value : list) {
        const QJsonObject one = value.toObject();
        const QString thread = QString::number(one.value(QLatin1String("thread")).toInteger());
        dates.insert(thread, one.value(QLatin1String("date")).toInteger());
        if (thread == m_thread) {
            m_seen.insert(seen(thread), dates.value(thread));
            title = titleOf(one.value(QLatin1String("people")).toArray());
            callee = callable(numberAlone(one));
        }
    }
    QVariantList rows = threadRows(m_list, m_query, now, locale);
    for (QVariant &value : rows) {
        QVariantMap row = value.toMap();
        const QString thread = row.value(QStringLiteral("thread")).toString();
        if (m_seen.contains(seen(thread)) && dates.value(thread) <= m_seen.value(seen(thread))) {
            row.insert(QStringLiteral("read"), true);
            value = row;
        }
    }
    m_threads.setRows(rows);

    QList<Pending> mine;
    for (const Pending &p : std::as_const(m_pending)) {
        if (p.phone == m_phone && p.state != Pending::State::Given && (m_composing ? p.thread < 0 : p.thread >= 0 && QString::number(p.thread) == m_thread))
            mine.append(p);
    }
    m_messages.setRows(messageRows(m_open, mine, now, locale));
    const bool more = !m_thread.isEmpty() && m_open.value(QLatin1String("more")).toBool() && m_count < kMaxCount;
    if (title.isEmpty())
        title = m_title;
    // Only the service knows (a group on an iPhone, a company's name for a number); until it says, the field is there.
    const bool answers = m_open.value(QLatin1String("answers")).toBool(true);
    if (title != m_title || more != m_more || answers != m_answers || callee != m_callee) {
        m_title = title;
        m_callee = callee;
        m_answers = answers;
        m_more = more;
        emit threadChanged();
    }
}

void MessagesApp::setQuery(const QString &query)
{
    if (query == m_query)
        return;
    m_query = query;
    emit queryChanged();
    show();
}

void MessagesApp::leaveThread()
{
    ++m_askedThread;
    m_thread.clear();
    m_title.clear();
    m_callee.clear();
    m_open = {};
    m_count = kPage;
    m_more = false;
    m_answers = true;
    m_composing = false;
    m_writing = 0;
    m_messages.setRows({});
}

void MessagesApp::openThread(const QString &thread)
{
    if (thread == m_thread)
        return;
    leaveThread();
    m_thread = thread;
    show();
    emit threadChanged();
    if (!thread.isEmpty() && m_ready)
        readThread();
}

void MessagesApp::compose()
{
    if (m_composing)
        return;
    leaveThread();
    m_composing = true;
    show();
    emit threadChanged();
}

void MessagesApp::older()
{
    if (!m_more || m_thread.isEmpty() || m_open.value(QLatin1String("messages")).toArray().size() < m_count)
        return;
    m_count = qMin(m_count + kPage, kMaxCount);
    readThread();
}

void MessagesApp::answer(const QString &text)
{
    if (m_thread.isEmpty() || m_state != QLatin1String("ready") || text.trimmed().isEmpty())
        return;
    Pending p;
    p.key = ++m_lastPending;
    p.phone = m_phone;
    p.thread = m_thread.toLongLong();
    p.to = m_title;
    p.text = text;
    p.newest = newestIn(m_thread);
    m_pending.append(p);
    send(p.key);
}

bool MessagesApp::writeTo(const QString &to, const QString &text)
{
    const QString number = messages::numberOf(m_people, to, bluetooth());
    if (number.isEmpty() || m_state != QLatin1String("ready") || text.trimmed().isEmpty())
        return false;
    Pending p;
    p.key = ++m_lastPending;
    p.phone = m_phone;
    p.number = number;
    p.to = number;
    for (const QJsonValue &value : std::as_const(m_people)) {
        const QJsonObject person = value.toObject();
        if (samePerson(person.value(QLatin1String("number")).toString(), number)) {
            p.to = titleOf(QJsonArray{person});
            break;
        }
    }
    p.text = text;
    p.newest = newestOf(m_list.value(QLatin1String("threads")).toArray());
    m_writing = p.key;
    m_pending.append(p);
    send(p.key);
    return true;
}

// Hands a message to the phone; it stays "Sending…" until the phone sends it back among its own (settle()).
void MessagesApp::send(int key)
{
    const auto find = [this, key] { return std::find_if(m_pending.begin(), m_pending.end(), [key](const Pending &p) { return p.key == key; }); };
    const auto it = find();
    if (it == m_pending.end())
        return;
    it->state = Pending::State::Sending;
    it->handed = false;
    it->date = QDateTime::currentMSecsSinceEpoch();
    const auto becomes = [this, find](Pending::State state) {
        const auto p = find();
        if (p == m_pending.end() || p->state != Pending::State::Sending)
            return;
        p->state = state;
        // What did not leave is said where the person is now.
        const bool here = p->phone == m_phone && (p->thread < 0 ? m_composing : QString::number(p->thread) == m_thread);
        const QString to = p->to;
        const bool isNew = p->thread < 0;
        show();
        if (state == Pending::State::Failed && !here)
            emit failed((isNew ? tr("Your message to %1 was not sent. It is in New Message.") : tr("Your message to %1 was not sent. It is in its conversation.")).arg(to));
    };
    const auto answered = [this, find, becomes](const QString &error, const QString &) {
        // No answer in time is not a refusal: it may have left.
        const bool silent = error == QLatin1String("org.freedesktop.DBus.Error.NoReply");
        if (!error.isEmpty() && !silent)
            return becomes(Pending::State::Failed);
        const auto p = find();
        if (p == m_pending.end())
            return;
        p->handed = true;
        settle();
        show();
        if (silent)
            becomes(Pending::State::Unconfirmed);
        else
            QTimer::singleShot(m_confirmMs, this, [becomes] { becomes(Pending::State::Unconfirmed); });
    };
    if (it->thread < 0)
        call(QStringLiteral("WriteTo"), {it->phone, QStringList{it->number}, it->text}, kSendMs, answered);
    else
        call(QStringLiteral("Answer"), {it->phone, it->thread, it->text}, kSendMs, answered);
    show();
}

// The messages the phone gave back are no longer this app's: they are in the conversation. A new message goes to its conversation once
// there is one, and that one opens when it is what was just written.
void MessagesApp::settle()
{
    QString found;
    const QJsonArray list = m_list.value(QLatin1String("threads")).toArray();
    for (const QJsonValue &value : list) {
        const QJsonObject one = value.toObject();
        const qint64 thread = one.value(QLatin1String("thread")).toInteger();
        for (Pending &p : m_pending) {
            if (p.phone != m_phone || p.thread >= 0 || one.value(QLatin1String("date")).toInteger() <= p.newest || !samePerson(p.number, numberAlone(one)))
                continue;
            p.thread = thread;
            if (p.key == m_writing)
                found = QString::number(thread);
        }
        // The last message of a conversation is known without opening it.
        messages::settle(m_pending, m_phone, thread, QJsonArray{one});
    }
    if (!m_thread.isEmpty())
        messages::settle(m_pending, m_phone, m_thread.toLongLong(), m_open.value(QLatin1String("messages")).toArray());
    if (m_composing && !found.isEmpty())
        openThread(found);
}

qint64 MessagesApp::newestIn(const QString &thread) const
{
    qint64 newest = newestOf(m_open.value(QLatin1String("messages")).toArray());
    const QJsonArray list = m_list.value(QLatin1String("threads")).toArray();
    for (const QJsonValue &value : list) {
        if (QString::number(value.toObject().value(QLatin1String("thread")).toInteger()) == thread)
            newest = qMax(newest, value.toObject().value(QLatin1String("date")).toInteger());
    }
    return newest;
}

QString MessagesApp::threadWith(const QString &number) const
{
    const QJsonArray list = m_list.value(QLatin1String("threads")).toArray();
    for (const QJsonValue &value : list) {
        if (samePerson(numberAlone(value.toObject()), number))
            return QString::number(value.toObject().value(QLatin1String("thread")).toInteger());
    }
    return {};
}

void MessagesApp::again(int pending)
{
    send(pending);
}

void MessagesApp::discard(int pending)
{
    m_pending.removeIf([pending](const Pending &p) { return p.key == pending; });
    show();
}

void MessagesApp::openPart(const QString &part, const QString &file)
{
    if (!m_fetching.isEmpty())
        return;
    m_fetching = part;
    emit fetchingChanged();
    call(QStringLiteral("MessageFile"), {m_phone, part.toLongLong(), file}, kFileMs, [this](const QString &error, const QString &path) {
        m_fetching.clear();
        emit fetchingChanged();
        if (!error.isEmpty()) {
            emit failed(tr("The phone didn’t send this file. Try again while it is on and near."));
            return;
        }
        QStringList command = grassfield::apps::runmode::devValue("PREVIEW_CMD").split(QLatin1Char(' '), Qt::SkipEmptyParts);
        if (command.isEmpty())
            command << program(QStringLiteral("grassfield-preview"));
        const QString viewer = command.takeFirst();
        if (!start(viewer, command + QStringList{QStringLiteral("--"), path}))
            emit failed(tr("The Viewer could not be started."));
    });
}

void MessagesApp::allow()
{
    const bool near = bluetooth();
    call(near ? QStringLiteral("SetTexts") : QStringLiteral("SetPermission"), near ? QVariantList{m_phone, true} : QVariantList{m_phone, QStringLiteral("messages"), true}, kAskMs, [this](const QString &error, const QString &) {
        if (!error.isEmpty())
            emit failed(tr("The phone could not be asked for its messages. Try again."));
        refresh();
    });
}

void MessagesApp::openConnectSettings()
{
    if (!start(program(QStringLiteral("grassfield-settings")), {QStringLiteral("--section=connect")}))
        emit failed(tr("Settings could not be opened."));
}

void MessagesApp::copy(const QString &text) const
{
    QGuiApplication::clipboard()->setText(text);
}

void MessagesApp::askJoseBeside(const QString &what, const QString &selected, double x, double y, double top, bool writes) const
{
    grassfield::apps::askJoseBeside(what, selected, x, y, top, writes);
}

} // namespace messages
