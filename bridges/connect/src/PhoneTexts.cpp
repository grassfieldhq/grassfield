#include "PhoneTexts.h"

#include "Device.h"
#include "Timers.h"

#include <QDBusConnectionInterface>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDeadlineTimer>
#include <QDir>
#include <QPointer>
#include <QRegularExpression>

#include <algorithm>
#include <utility>

namespace gf::connect {

    namespace {
        const QString kWindow = QStringLiteral("org.grassfield.Messages");
        const QString kWho    = QStringLiteral("messages");

        qint64 now() { return QDeadlineTimer::current().deadline(); }
    }

    PhoneTexts::PhoneTexts(Bluetooth& bluetooth, Grants& grants, Obex& obex, PhoneBooks& books, const QDBusConnection& sessionBus, const QString& folder, const Units& units,
                           QObject* parent)
        : QObject(parent), m_bluetooth(bluetooth), m_grants(grants), m_obex(obex), m_books(books), m_bus(sessionBus), m_folder(folder), m_handsFree(bluetooth, units),
          m_window(kWindow, sessionBus, QDBusServiceWatcher::WatchForOwnerChange) {
        QDir(m_folder).removeRecursively();
        connect(&m_bluetooth, &Bluetooth::changed, this, &PhoneTexts::review);
        connect(&m_obex, &Obex::changed, this, &PhoneTexts::review);
        connect(&m_books, &PhoneBooks::changed, this, [this](const QString& address) {
            const auto phone = m_phones.find(address);
            if (phone == m_phones.end())
                return;
            phone->contacts = m_books.of(address);
            search(address);
            emit changed(address, -1);
        });
        // A phone that does not say when a message comes is asked while somebody reads them.
        m_poll.setInterval(kPollMs);
        connect(&m_poll, &QTimer::timeout, this, [this] {
            for (const Phone& phone : std::as_const(m_phones)) {
                if (phone.session)
                    phone.session->list();
            }
        });
        const auto open = [this](bool on) {
            if (on == m_poll.isActive())
                return;
            on ? m_poll.start() : m_poll.stop();
        };
        connect(&m_window, &QDBusServiceWatcher::serviceOwnerChanged, this, [open](const QString&, const QString&, const QString& owner) { open(!owner.isEmpty()); });
        auto* asked = new QDBusPendingCallWatcher(m_bus.interface()->asyncCall(QStringLiteral("NameHasOwner"), kWindow), this);
        connect(asked, &QDBusPendingCallWatcher::finished, this, [asked, open] {
            asked->deleteLater();
            if (const QDBusPendingReply<bool> reply = *asked; !reply.isError() && reply.value())
                open(true);
        });
    }

    PhoneTexts::~PhoneTexts() {
        QDir(m_folder).removeRecursively();
    }

    bool PhoneTexts::isOne(const QString& id) {
        static const QRegularExpression pattern(QRegularExpression::anchoredPattern(QStringLiteral("([0-9A-F]{2}:){5}[0-9A-F]{2}")));
        return pattern.match(id).hasMatch();
    }

    PhoneTexts::State PhoneTexts::state(const QString& address) const {
        const auto phone = m_phones.constFind(address);
        if (phone == m_phones.cend())
            return State::Away;
        if (!phone->session)
            return State::Waiting;
        switch (phone->session->state()) {
            case TextSession::State::Ready: return State::Ready;
            case TextSession::State::Refused: return State::Refused;
            case TextSession::State::Waiting: break;
        }
        return State::Waiting;
    }

    QMap<QString, QString> PhoneTexts::phones() const {
        QMap<QString, QString> out;
        for (const QString& address : m_grants.texts()) {
            if (state(address) == State::Ready)
                out.insert(address, m_bluetooth.name(address));
        }
        return out;
    }

    bool PhoneTexts::setAllowed(const QString& address, bool on) {
        if (!m_grants.setTexts(address, on))
            return false;
        review();
        emit stateChanged();
        return true;
    }

    void PhoneTexts::invite(bool on) {
        m_inviting = on;
        review();
    }

    void PhoneTexts::review() {
        const QList<Bluetooth::Phone> known = m_bluetooth.phones();
        QStringList                   here;
        bool                          wanted = false;
        for (const Bluetooth::Phone& phone : known) {
            const bool may = phone.paired && allowed(phone.address);
            wanted         = wanted || may;
            if (may && phone.connected)
                here.append(phone.address);
        }
        m_handsFree.want(m_inviting || wanted);
        m_obex.want(kWho, !here.isEmpty());

        // obexd's objects are worth nothing once it is gone.
        const bool other = std::exchange(m_owner, m_obex.owner()) != m_obex.owner();
        bool       news  = false;
        for (const QString& address : m_phones.keys()) {
            if (other || !here.contains(address)) {
                drop(address);
                news = true;
            }
        }
        for (const QString& address : std::as_const(here)) {
            Phone& phone = m_phones[address];
            if (phone.session || m_owner.isEmpty())
                continue;
            news          = true;
            phone.session = new TextSession(m_bus, m_owner, address, m_folder, this);
            connect(phone.session, &TextSession::changed, this, [this, address] {
                // Its owner allows the messages first, then the contacts.
                if (state(address) == State::Ready)
                    m_books.need(address, kWho, true, PhoneBooks::kTries);
                else
                    search(address); // nobody can be found in a list that is not read
                emit stateChanged();
                emit changed(address, -1);
            });
            connect(phone.session, &TextSession::listed, this, [this, address](const QList<mail::Entry>& entries, bool whole) { listed(address, entries, whole); });
        }
        if (news)
            emit stateChanged();
    }

    void PhoneTexts::drop(const QString& address) {
        Phone phone = m_phones.take(address);
        m_books.need(address, kWho, false);
        retire(phone.look);
        for (const Search& one : std::as_const(phone.searches))
            one.found({});
        if (phone.session) {
            // It may be the one that is speaking.
            phone.session->disconnect(this);
            phone.session->deleteLater();
        }
        emit changed(address, -1);
    }

    void PhoneTexts::listed(const QString& address, const QList<mail::Entry>& entries, bool whole) {
        Phone&       phone = m_phones[address];
        QSet<qint64> threads;
        bool         met = phone.entries.isEmpty() || whole;
        if (whole) {
            // What the phone does not have any more goes; what was sent from here is still to be found there.
            phone.entries.removeIf([](const std::pair<const Key&, mail::Entry&>& e) { return e.second.number >= 0; });
            phone.dates.removeIf([](const std::pair<const qint64&, qint64&>& d) { return d.first >= 0; });
            phone.asked.clear();
        }
        for (const mail::Entry& entry : entries) {
            // The phone's own copy of what was sent from here takes its place.
            if (entry.sent) {
                const auto mine = std::find_if(phone.entries.begin(), phone.entries.end(), [&entry](const mail::Entry& e) {
                    return e.number < 0 && std::abs(e.date - entry.date) < kSameMs && mail::threadOf(e.addresses) == mail::threadOf(entry.addresses)
                        && (e.text == entry.text || (entry.cut && e.text.startsWith(entry.text.left(200))));
                });
                if (mine != phone.entries.end()) {
                    phone.dates.remove(mine->number);
                    phone.entries.erase(mine);
                }
            }
            const auto  date = phone.dates.constFind(entry.number);
            mail::Entry next = entry;
            if (date != phone.dates.cend()) {
                met                   = true;
                const mail::Entry was = phone.entries.value({*date, entry.number});
                // Its whole text was read already.
                if (was.cut == false && entry.cut) {
                    next.text = was.text;
                    next.cut  = false;
                }
                if (next == was)
                    continue;
                phone.entries.remove({*date, entry.number});
            }
            phone.entries.insert({next.date, next.number}, next);
            phone.dates.insert(next.number, next.date);
            threads.insert(mail::threadOf(next.addresses));
        }
        while (phone.entries.size() > 4 * TextSession::kMany) {
            phone.dates.remove(phone.entries.firstKey().second);
            phone.entries.erase(phone.entries.begin());
        }
        // Nothing of the last ones was known: there may be more between them and what is.
        if (!met && entries.size() >= TextSession::kFew)
            phone.session->list(true);
        search(address);
        for (const qint64 thread : std::as_const(threads))
            emit changed(address, thread);
        if (whole)
            emit changed(address, -1);
    }

    QStringList PhoneTexts::namesOf(const Phone& phone, const mail::Entry& entry, const QString& address) const {
        QStringList   names;
        const Person* person = phone.contacts.whose(address);
        if (person)
            names << person->name << person->nickname;
        if (entry.addresses.size() == 1 && entry.name != address)
            names << entry.name;
        names.removeAll(QString());
        return names;
    }

    QJsonArray PhoneTexts::peopleOf(const Phone& phone, const mail::Entry& entry) const {
        QJsonArray out;
        for (const QString& address : entry.addresses)
            out.append(QJsonObject{{QStringLiteral("number"), address}, {QStringLiteral("name"), namesOf(phone, entry, address).value(0)}});
        return out;
    }

    Text PhoneTexts::textOf(const mail::Entry& entry) const {
        Text text;
        text.thread    = mail::threadOf(entry.addresses);
        text.number    = entry.number;
        text.date      = entry.date;
        text.body      = entry.cut ? entry.text + QChar(0x2026) : entry.text;
        text.state     = entry.sent ? Text::State::Sent : Text::State::Received;
        text.read      = entry.read;
        text.addresses = entry.addresses;
        // It says that there is one, on the phone.
        if (entry.file)
            text.parts.append(TextPart());
        return text;
    }

    QJsonObject PhoneTexts::conversations(const QString& address) {
        const auto said = [](const char* state, const QJsonArray& threads = {}) { return QJsonObject{{QStringLiteral("state"), QLatin1String(state)}, {QStringLiteral("threads"), threads}}; };
        if (!allowed(address))
            return said("off");
        const State state = this->state(address);
        const Phone phone = m_phones.value(address);
        if (state != State::Ready) {
            if (phone.session)
                phone.session->hurry();
            return said(state == State::Refused ? "refused" : "waiting");
        }
        QJsonArray   threads;
        QSet<qint64> seen;
        for (auto it = phone.entries.cend(); it != phone.entries.cbegin();) {
            --it;
            const Text text = textOf(*it);
            if (seen.contains(text.thread))
                continue;
            seen.insert(text.thread);
            threads.append(lastOf(text, peopleOf(phone, *it)));
            if (threads.size() >= Texts::kMaxThreads)
                break;
        }
        return said("ready", threads);
    }

    QJsonObject PhoneTexts::conversation(const QString& address, qint64 thread, int count) {
        if (!allowed(address) || state(address) != State::Ready)
            return {};
        Phone&                    phone = m_phones[address];
        QList<const mail::Entry*> last;
        bool                      more = false;
        count                          = std::clamp(count, 1, Texts::kMaxMessages);
        for (auto it = phone.entries.cend(); it != phone.entries.cbegin();) {
            --it;
            if (mail::threadOf(it->addresses) != thread)
                continue;
            if ((more = last.size() == count))
                break;
            last.prepend(&*it);
        }
        if (last.isEmpty())
            return {};
        // The list gave their beginnings: the rest is asked for once somebody reads them, the last ones first.
        int asking = 0;
        for (auto it = last.crbegin(); it != last.crend() && asking < kMaxFetched; ++it) {
            const mail::Entry& entry = **it;
            if (!entry.cut || phone.asked.contains(entry.number))
                continue;
            ++asking;
            phone.asked.insert(entry.number);
            phone.session->text(entry.path, [this, address, thread, number = entry.number](const QString& text) {
                const auto now = m_phones.find(address);
                if (now == m_phones.end() || text.isEmpty())
                    return;
                const auto it = now->entries.find({now->dates.value(number), number});
                if (it == now->entries.end())
                    return;
                it->text = text;
                it->cut  = false;
                emit changed(address, thread);
            });
        }
        QJsonArray messages;
        for (const mail::Entry* entry : std::as_const(last))
            messages.append(jsonOf(textOf(*entry)));
        const mail::Entry& any = *last.last();
        return {{QStringLiteral("thread"), thread},
                {QStringLiteral("people"), peopleOf(phone, any)},
                {QStringLiteral("messages"), messages},
                {QStringLiteral("answers"), any.addresses.size() == 1 && !mail::writtenTo(any.addresses.first()).isEmpty()},
                {QStringLiteral("more"), more}};
    }

    QJsonArray PhoneTexts::people(const QString& address) {
        QJsonArray out;
        if (!allowed(address))
            return out;
        const Phone phone = m_phones.value(address);
        for (const Person& person : phone.contacts.people()) {
            for (const QString& to : person.numbers + person.emails) {
                if (!mail::writtenTo(to).isEmpty())
                    out.append(QJsonObject{{QStringLiteral("name"), person.name}, {QStringLiteral("number"), to}});
            }
        }
        return out;
    }

    void PhoneTexts::answer(const QString& address, qint64 thread, const QString& text, const std::function<void(const QString& error)>& done) {
        const QJsonObject now = conversation(address, thread, 1);
        if (now.isEmpty())
            return done(QStringLiteral("unknown"));
        // A group cannot be written to: the phone gives no way to say which one.
        if (!now.value(QStringLiteral("answers")).toBool())
            return done(QStringLiteral("invalid"));
        write(address, {now.value(QStringLiteral("people")).toArray().first().toObject().value(QStringLiteral("number")).toString()}, text, done);
    }

    void PhoneTexts::write(const QString& address, const QStringList& numbers, const QString& text, const std::function<void(const QString& error)>& done) {
        if (!allowed(address) || state(address) == State::Away)
            return done(QStringLiteral("unknown"));
        if (numbers.size() != 1 || mail::letterTo(numbers.first(), text).isEmpty())
            return done(QStringLiteral("invalid"));
        send(address, numbers.first(), text, [done](TextSession::End end) { done(end == TextSession::End::Failed ? QStringLiteral("failed") : end == TextSession::End::Done ? QString() : kUnconfirmed); });
    }

    void PhoneTexts::send(const QString& address, const QString& to, const QString& text, const std::function<void(TextSession::End end)>& done) {
        const QByteArray letter = mail::letterTo(to, text);
        if (letter.isEmpty() || !allowed(address) || state(address) != State::Ready)
            return done(TextSession::End::Failed);
        m_phones[address].session->send(letter, [self = QPointer(this), address, to, text, done](TextSession::End end) {
            if (self && end == TextSession::End::Done)
                self->sent(address, to, text);
            done(end);
        });
    }

    // The phone does not show it among its own at once, and not always: it is in the conversation here, and what it answers has been read.
    void PhoneTexts::sent(const QString& address, const QString& to, const QString& text) {
        const auto phone = m_phones.find(address);
        if (phone == m_phones.end())
            return;
        mail::Entry mine;
        mine.number    = --m_mine;
        mine.sent      = true;
        mine.addresses = {mail::writtenTo(to)};
        mine.text      = cleanLines(text, mail::kMaxText, 400);
        mine.date      = QDateTime::currentMSecsSinceEpoch();
        const qint64 thread = mail::threadOf(mine.addresses);
        for (mail::Entry& entry : phone->entries) {
            if (entry.read || mail::threadOf(entry.addresses) != thread)
                continue;
            entry.read = true;
            phone->session->markRead(entry.path);
        }
        // Its place is after what is there, whatever the two clocks say.
        if (!phone->entries.isEmpty())
            mine.date = std::max(mine.date, phone->entries.lastKey().first + 1);
        phone->entries.insert({mine.date, mine.number}, mine);
        phone->dates.insert(mine.number, mine.date);
        emit changed(address, thread);
        QTimer::singleShot(kSettleMs, phone->session, [session = phone->session] { session->list(); });
    }

    void PhoneTexts::find(const QString& address, const mail::Heard& heard, const std::function<void(const QString& to)>& found) {
        if (!allowed(address) || state(address) != State::Ready)
            return found({});
        Phone& phone = m_phones[address];
        phone.searches.append({heard, found, now() + kFindMs});
        search(address);
        if (const auto still = m_phones.constFind(address); still != m_phones.cend() && !still->searches.isEmpty())
            still->session->list();
    }

    void PhoneTexts::search(const QString& address) {
        const auto phone = m_phones.find(address);
        if (phone == m_phones.end())
            return;
        const bool                                               ready = state(address) == State::Ready;
        QList<std::pair<std::function<void(const QString&)>, QString>> over;
        phone->searches.removeIf([&](const Search& one) {
            QSet<QString>             who;
            QList<const mail::Entry*> its;
            for (auto it = phone->entries.cend(); it != phone->entries.cbegin();) {
                --it;
                if (it->date < one.heard.date.toMSecsSinceEpoch() - 1000LL * mail::kSameSeconds)
                    break;
                if (!phone->claimed.contains(it->number) && mail::isThat(*it, one.heard, namesOf(*phone, *it, it->addresses.first()))) {
                    who.insert(mail::writtenTo(it->addresses.first()));
                    its.append(&*it);
                }
            }
            if (who.size() == 1) {
                phone->claimed.insert(its.last()->number); // the first of two that say the same
                over.append({one.found, *who.cbegin()});
                return true;
            }
            if (ready && who.isEmpty() && now() < one.until)
                return false;
            over.append({one.found, {}});
            return true;
        });
        if (!phone->searches.isEmpty() && !phone->look) {
            phone->look = new QTimer(this);
            phone->look->setInterval(kLookMs);
            connect(phone->look, &QTimer::timeout, this, [this, address] {
                search(address);
                if (const auto still = m_phones.constFind(address); still != m_phones.cend() && !still->searches.isEmpty())
                    still->session->list();
            });
            phone->look->start();
        } else if (phone->searches.isEmpty()) {
            retire(std::exchange(phone->look, nullptr));
        }
        for (const auto& [found, to] : std::as_const(over))
            found(to);
    }

    QString PhoneTexts::worldNumberOf(const QString& address, const QString& name) const {
        const auto    phone = m_phones.constFind(address);
        QSet<QString> numbers;
        if (phone == m_phones.cend())
            return {};
        for (const Person& person : phone->contacts.people()) {
            if (person.name.compare(name, Qt::CaseInsensitive) != 0)
                continue;
            for (const QString& number : person.numbers) {
                QString digits = writable(number);
                if (digits.startsWith(QLatin1Char('+')))
                    digits.remove(0, 1);
                else if (digits.startsWith(QLatin1String("00")))
                    digits.remove(0, 2);
                else
                    return {}; // which country it is in is not said
                numbers.insert(digits);
            }
        }
        const QString only = numbers.size() == 1 ? *numbers.cbegin() : QString();
        return std::all_of(only.cbegin(), only.cend(), [](QChar c) { return c >= QLatin1Char('0') && c <= QLatin1Char('9'); }) ? only : QString();
    }

} // namespace gf::connect
