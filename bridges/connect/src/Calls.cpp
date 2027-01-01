#include "Calls.h"

#include "Device.h"
#include "Log.h"
#include "Timers.h"

#include <QDateTime>
#include <QDeadlineTimer>
#include <QJsonObject>
#include <QRegularExpression>

#include <algorithm>

namespace gf::connect {

    namespace {
        const QString kPrefix = QStringLiteral("call:");
        const QString kWho    = QStringLiteral("calls");
        constexpr int kMaxText = 64;

        qint64 monotonicMs() { return QDeadlineTimer::current().deadline(); }

        QString digitsOf(const QString& number) {
            QString out;
            for (const QChar c : number) {
                if (c >= QLatin1Char('0') && c <= QLatin1Char('9'))
                    out += c;
            }
            return out;
        }

        // "tone-5", "tone-star", "tone-hash".
        QChar toneOf(const QString& action) {
            const QString what = action.mid(5);
            if (!action.startsWith(QLatin1String("tone-")))
                return {};
            if (what == QLatin1String("star"))
                return QLatin1Char('*');
            if (what == QLatin1String("hash"))
                return QLatin1Char('#');
            return what.size() == 1 && what.front() >= QLatin1Char('0') && what.front() <= QLatin1Char('9') ? what.front() : QChar();
        }

        // Without its accents and its capitals: "Éwa" is found by "ewa".
        QString plain(const QString& text) {
            QString out;
            for (const QChar c : text.normalized(QString::NormalizationForm_KD)) {
                if (!c.isMark())
                    out += c;
            }
            return out.toCaseFolded();
        }

        QStringList wordsOf(const QString& text) {
            static const QRegularExpression between(QStringLiteral("[^\\p{L}\\p{N}]+"));
            return plain(text).split(between, Qt::SkipEmptyParts);
        }

        bool rings(const Call& call) { return call.phase == Call::Phase::Ringing || call.phase == Call::Phase::Waiting; }
    }

    // The same last nine digits (a country code and a leading zero change with who writes the number), or the same short number.
    bool sameNumber(const QString& a, const QString& b) {
        constexpr int kTail = 9;
        const QString x = digitsOf(a), y = digitsOf(b);
        if (x.isEmpty() || y.isEmpty())
            return false;
        return x == y || (std::min(x.size(), y.size()) >= 7 && (x.right(kTail).endsWith(y.right(kTail)) || y.right(kTail).endsWith(x.right(kTail))));
    }

    // Seventeen digits hold any number of the world with its "00". Of the numbers of two digits a phone calls those that begin with 1 (15, 17 and
    // 18 are emergency numbers), and sends the others as codes. "+44 (0)20…": the zero is not dialled from abroad. "/" follows an area's code;
    // elsewhere it stands between two numbers.
    QString dialable(const QString& typed) {
        static const QRegularExpression trunk(QStringLiteral("^(\\s*\\+[0-9]{1,3})\\s*\\(0\\)"), QRegularExpression::UseUnicodePropertiesOption);
        static const QRegularExpression area(QStringLiteral("^(\\s*0[0-9]{2,5})\\s*/\\s*(?=[0-9])"), QRegularExpression::UseUnicodePropertiesOption);
        static const QRegularExpression between(QStringLiteral("[\\s.()\u2010\u2011\u2012\u2013-]+"), QRegularExpression::UseUnicodePropertiesOption);
        static const QRegularExpression number(QRegularExpression::anchoredPattern(QStringLiteral("\\+?[0-9]{3,17}|1[0-9]")));
        const QString                   out = QString(typed).replace(trunk, QStringLiteral("\\1")).replace(area, QStringLiteral("\\1")).remove(between);
        return number.match(out).hasMatch() ? out : QString();
    }

    bool goesWith(const QString& typed, const QString& name, const QString& number) {
        const QStringList wanted = wordsOf(typed), own = wordsOf(name);
        const QString     digits = digitsOf(dialable(typed));
        if (wanted.isEmpty())
            return false;
        return (digits.size() >= 3 && digitsOf(number).contains(digits))
            || std::all_of(wanted.cbegin(), wanted.cend(), [&own](const QString& w) { return std::any_of(own.cbegin(), own.cend(), [&w](const QString& o) { return o.startsWith(w); }); });
    }

    bool isNamed(const QString& typed, const QString& name) {
        const QStringList wanted = wordsOf(typed), own = wordsOf(name);
        return !wanted.isEmpty() && std::all_of(wanted.cbegin(), wanted.cend(), [&own](const QString& w) { return own.contains(w); });
    }

    Calls::Calls(Telephony& telephony, Activities& activities, Notices& notices, Grants& grants, Bluetooth& bluetooth, MediaPause& media, CallLink& link, PhoneBooks& books, QObject* parent)
        : QObject(parent), m_telephony(telephony), m_activities(activities), m_notices(notices), m_grants(grants), m_bluetooth(bluetooth), m_media(media), m_link(link), m_books(books) {
        m_resume.setSingleShot(true);
        m_resume.setInterval(kResumeMs);
        connect(&m_resume, &QTimer::timeout, &m_media, &MediaPause::resume);
        m_forget.setSingleShot(true);
        connect(&m_forget, &QTimer::timeout, this, &Calls::forget);
        connect(&m_telephony, &Telephony::gatewayAdded, this, &Calls::arrived);
        connect(&m_telephony, &Telephony::gatewayChanged, this, [this](const QString& gateway) {
            // It came: taken back by the phone a moment later, it is not asked again.
            Sound& sound = m_sound[gateway];
            if (sound.waiting && m_telephony.gateway(gateway)->sound)
                retire(std::exchange(sound.waiting, nullptr));
            if (m_telephony.gateway(gateway)->sound && !sound.wanted)
                unasked(gateway);
            showAll(gateway);
        });
        connect(&m_telephony, &Telephony::gatewayRemoved, this, [this](const QString& gateway) {
            const Sound sound = m_sound.take(gateway);
            retire(sound.waiting);
            retire(sound.placing);
            // It left before it called.
            if (sound.placing)
                sound.say(QStringLiteral("gone"));
            meet();
            emit changed();
        });
        connect(&m_telephony, &Telephony::callChanged, this, [this](const QString& path) {
            if (const Call* call = m_telephony.call(path)) {
                came(*call);
                follow();
            }
        });
        connect(&m_link, &CallLink::changed, this, &Calls::changed);
        connect(&m_books, &PhoneBooks::changed, this, [this](const QString& address) {
            m_entries.remove(address);
            for (const Gateway& gateway : m_telephony.gateways()) {
                if (gateway.address == address)
                    showAll(gateway.path);
            }
            emit changed();
        });
        connect(&m_telephony, &Telephony::callEnded, this, &Calls::ended);
        connect(&m_bluetooth, &Bluetooth::changed, this, [this] {
            meet();
            for (const Gateway& gateway : m_telephony.gateways())
                showAll(gateway.path);
            emit changed();
        });
    }

    Calls::~Calls() {
        for (const Gateway& gateway : m_telephony.gateways())
            m_telephony.refuse(gateway.path, false);
    }

    void Calls::arrived(const QString& path) {
        const Gateway* gateway = m_telephony.gateway(path);
        if (!gateway)
            return;
        // A call whose sound is here already (this service has just started) stays here.
        const bool stays     = gateway->sound && !m_link.fresh(gateway->address);
        m_sound[path].wanted = stays;
        m_telephony.refuse(path, !stays);
        if (gateway->sound && !stays)
            unasked(path);
        meet();
        emit changed();
    }

    void Calls::meet() {
        QSet<QString> here;
        for (const Gateway& gateway : m_telephony.gateways()) {
            // What this phone is says how often it is asked.
            if (may(gateway.path) && m_bluetooth.phone(gateway.address))
                here.insert(gateway.address);
        }
        const QSet<QString> before = std::exchange(m_met, here);
        for (const QString& address : before - here)
            m_books.need(address, kWho, false);
        for (const QString& address : here - before) {
            m_books.need(address, kWho, true, m_bluetooth.phone(address)->iphone() ? PhoneBooks::kTries : 1);
        }
    }

    // The phone was in a call when this service opened the link, and gave it the sound before it was told not to. Nothing but the end of
    // the link gives it back.
    void Calls::unasked(const QString& path) {
        const QString address = addressOf(path);
        // Somebody has just answered it here, and waits for it.
        if (!m_link.fresh(address) || m_answers.contains(address))
            return;
        log(QStringLiteral("the sound of a call came unasked: its link is closed"));
        m_link.close(address);
    }

    QString Calls::addressOf(const QString& path) const {
        const Gateway* gateway = m_telephony.gateway(path);
        return gateway ? gateway->address : QString();
    }

    bool Calls::may(const QString& path) const {
        const Gateway* gateway = m_telephony.gateway(path);
        return gateway && m_grants.calls(gateway->address);
    }

    bool Calls::showsFrom(const QString& address) const {
        const QList<Gateway> gateways = m_telephony.gateways();
        return std::any_of(gateways.cbegin(), gateways.cend(), [&](const Gateway& g) { return g.address == address && may(g.path); });
    }

    bool Calls::ringing(const QString& address) const {
        const QList<Gateway> gateways = m_telephony.gateways();
        return std::any_of(gateways.cbegin(), gateways.cend(), [&](const Gateway& g) {
            const QList<Call> calls = m_telephony.calls(g.path);
            return g.address == address && may(g.path) && std::any_of(calls.cbegin(), calls.cend(), rings);
        });
    }

    QString Calls::phoneName(const QString& path) const {
        const QString name = m_bluetooth.name(addressOf(path));
        return name.isEmpty() ? tr("Phone") : name;
    }

    QList<Calls::Phone> Calls::phones() const {
        QList<Phone> out;
        for (const Gateway& gateway : m_telephony.gateways())
            out.append({gateway.address, phoneName(gateway.path), m_grants.calls(gateway.address), CallLink::State::Open, !m_books.refused(gateway.address), int(m_books.of(gateway.address).people().size())});
        // Those whose calls do not come now: what the person sees when nothing rings here.
        for (const Bluetooth::Phone& phone : m_bluetooth.phones()) {
            const bool there = std::any_of(out.cbegin(), out.cend(), [&phone](const Phone& p) { return p.address == phone.address; });
            if (phone.gives() && !there)
                out.append({phone.address, phone.name.isEmpty() ? tr("Phone") : phone.name, m_grants.calls(phone.address), m_link.state(phone.address), true, 0});
        }
        std::sort(out.begin(), out.end(), [](const Phone& a, const Phone& b) { return std::pair(a.name, a.address) < std::pair(b.name, b.address); });
        return out;
    }

    QString Calls::setAllowed(const QString& address, bool on) {
        const QList<Gateway> gateways = m_telephony.gateways();
        const auto           found    = std::find_if(gateways.cbegin(), gateways.cend(), [&address](const Gateway& g) { return g.address == address; });
        if (found == gateways.cend() && m_link.state(address) == CallLink::State::None)
            return QStringLiteral("unknown");
        if (!m_grants.setCalls(address, on))
            return QStringLiteral("failed");
        if (on)
            m_link.hurry(address);
        else
            m_link.close(address);
        if (found == gateways.cend()) {
            emit changed();
            return {};
        }
        if (!on)
            unwant(found->path);
        meet();
        showAll(found->path);
        follow();
        emit changed();
        return {};
    }

    // ---- what is shown ---------------------------------------------------------------------------------------------------------

    QString Calls::caller(const Call& call) {
        for (const Known& known : std::as_const(m_known)) {
            if (!known.name.isEmpty() && sameNumber(known.number, call.number))
                return m_callers[call.path] = known.name;
        }
        if (const QString name = m_callers.value(call.path); !name.isEmpty())
            return name;
        if (const QString who = m_rings.value(call.path).who; !who.isEmpty())
            return who;
        if (const QString name = m_books.nameOf(addressOf(call.gateway), call.number); !name.isEmpty())
            return name;
        return !call.name.isEmpty() ? call.name : !call.number.isEmpty() ? call.number : tr("Unknown Number");
    }

    void Calls::forget() {
        m_known.removeIf([](const Known& known) { return monotonicMs() - known.at >= kKnownMs; });
        if (!m_known.isEmpty())
            m_forget.start(kKnownMs - static_cast<int>(monotonicMs() - m_known.constLast().at));
    }

    // ---- a call that the phone notifies ------------------------------------------------------------------------------------------

    void Calls::notified(const QString& address, quint32 id, const QString& who, const QString& app) {
        const Ring ring{cleanText(who, kMaxText), cleanText(app, kMaxText), id, monotonicMs()};
        for (const Gateway& gateway : m_telephony.gateways()) {
            for (const Call& call : m_telephony.calls(gateway.path)) {
                if (gateway.address != address || !rings(call))
                    continue;
                // Said again of the same call, it stays as it was.
                if (!m_rings.contains(call.path)) {
                    m_rings.insert(call.path, ring);
                    show(call);
                }
                return;
            }
        }
        m_ringing.insert(address, ring);
        m_link.hurry(address);
    }

    void Calls::unnotified(const QString& address, std::optional<quint32> id) {
        const auto ring = m_ringing.constFind(address);
        // Answered here, its call is still to come, and its name with it.
        if (ring != m_ringing.cend() && (!id || ring->id == *id) && !m_answers.contains(address))
            m_ringing.erase(ring);
    }

    void Calls::answers(const QString& address) {
        // Its calls do not show here: the phone does what its notification says, and nothing else.
        if (!m_grants.calls(address))
            return;
        retire(m_answers.take(address).timer);
        Answer answer;
        auto*  timer = answer.timer = new QTimer(this);
        for (const Gateway& gateway : m_telephony.gateways()) {
            for (const Call& call : m_telephony.calls(gateway.path)) {
                if (gateway.address == address && !rings(call))
                    answer.before.insert(call.path);
            }
        }
        timer->setSingleShot(true);
        connect(timer, &QTimer::timeout, this, [this, address] {
            retire(m_answers.take(address).timer);
            m_ringing.remove(address);
            const QString own = m_bluetooth.name(address), name = own.isEmpty() ? tr("Phone") : own;
            m_notices.say(tr("The sound of the call stayed on the phone"), m_link.state(address) == CallLink::State::None
                              ? tr("“%1” was added without its calls. In Bluetooth settings, forget it, then add it again.").arg(name)
                              : tr("“%1” did not take it. Use the phone.").arg(name));
            // The person was just told that it stayed there: a sound that came by itself goes back.
            for (const Gateway& gateway : m_telephony.gateways()) {
                if (gateway.address == address && gateway.sound && !m_sound.value(gateway.path).wanted)
                    unasked(gateway.path);
            }
        });
        m_answers.insert(address, answer);
        timer->start(kAnswerMs);
        m_link.hurry(address);
        for (const Gateway& gateway : m_telephony.gateways()) {
            if (gateway.address == address)
                bring(gateway.path);
        }
    }

    void Calls::answerFailed(const QString& address) {
        retire(m_answers.take(address).timer);
        m_ringing.remove(address);
    }

    void Calls::bring(const QString& gateway) {
        const QString     address = addressOf(gateway);
        const QList<Call> calls   = m_telephony.calls(gateway);
        const auto        answer  = m_answers.constFind(address);
        if (answer == m_answers.cend() || !may(gateway)
            || std::none_of(calls.cbegin(), calls.cend(), [&answer](const Call& c) { return c.phase == Call::Phase::Active && !answer->before.contains(c.path); }))
            return;
        retire(m_answers.take(address).timer);
        m_ringing.remove(address);
        // The phone answered by itself, so it keeps the sound until it is asked.
        want(gateway);
        m_telephony.bringSound(gateway, {});
    }

    void Calls::came(const Call& call) {
        const QString address = addressOf(call.gateway);
        const bool    first   = !m_seen.contains(call.path);
        // The call that was asked for here: its sound is to come. Another one that rings first has the phone.
        if (m_sound.value(call.gateway).placing) {
            if (rings(call))
                unwant(call.gateway);
            else
                want(call.gateway);
        }
        m_seen.insert(call.path);
        // The one that was notified: it rings, or it was answered in its notification. A call that the person makes on the phone is another.
        if (const auto ring = m_ringing.constFind(address); first && ring != m_ringing.cend() && (rings(call) || m_answers.contains(address))) {
            if (monotonicMs() - ring->at < kKnownMs)
                m_rings.insert(call.path, *ring);
            m_ringing.erase(ring);
        }
        show(call);
        // Its owner may have allowed the contacts since the phone refused them.
        if (may(call.gateway) && !call.number.isEmpty() && !m_nameless.contains(call.path) && caller(call) == call.number) {
            m_nameless.insert(call.path);
            m_books.again(address);
        }
        if (first && may(call.gateway))
            emit shown(address);
        bring(call.gateway);
    }

    void Calls::show(const Call& call) {
        const QString key = kPrefix + call.path;
        if (!may(call.gateway)) {
            m_activities.end(key);
            return;
        }
        m_shownAt           = monotonicMs();
        const Sound   sound = m_sound.value(call.gateway);
        const bool    here  = m_telephony.gateway(call.gateway)->sound || sound.waiting;
        const QString phone = phoneName(call.gateway);
        const QString app   = m_rings.value(call.path).app;
        Activity      activity;
        activity.kind    = QStringLiteral("call");
        activity.title   = caller(call);
        activity.address = m_telephony.gateway(call.gateway)->address;
        activity.here    = here;

        const Activity::Button hangUp{QStringLiteral("hang-up"), tr("Hang Up")};
        const Activity::Button move{QStringLiteral("move-here"), tr("Move the Call Here")};
        switch (call.phase) {
            case Call::Phase::Ringing:
            case Call::Phase::Waiting:
                activity.phase    = QStringLiteral("ringing");
                activity.subtitle = app.isEmpty() ? tr("Incoming call on “%1”").arg(phone) : tr("Incoming %1 call on “%2”").arg(app, phone);
                activity.actions  = {{QStringLiteral("decline"), tr("Decline")}, {QStringLiteral("answer"), tr("Answer")}};
                break;
            case Call::Phase::Dialing:
                activity.phase    = QStringLiteral("dialing");
                activity.subtitle = tr("Calling with “%1”").arg(phone);
                activity.actions  = here ? QList{hangUp} : QList{hangUp, move};
                break;
            case Call::Phase::Active:
                if (!m_since.contains(call.path))
                    m_since.insert(call.path, QDateTime::currentMSecsSinceEpoch());
                activity.phase    = QStringLiteral("active");
                activity.subtitle = !here ? tr("The sound is on “%1”.").arg(phone) : app.isEmpty() ? tr("Call on “%1”").arg(phone) : tr("%1 call on “%2”").arg(app, phone);
                activity.actions  = here ? QList{hangUp} : QList{hangUp, move};
                break;
            case Call::Phase::Held:
                activity.phase    = QStringLiteral("held");
                activity.subtitle = tr("On hold on “%1”").arg(phone);
                activity.actions  = {hangUp, {QStringLiteral("resume"), tr("Resume")}};
                break;
        }
        activity.started = m_since.value(call.path);
        m_activities.set(key, activity);
    }

    void Calls::showAll(const QString& gateway) {
        for (const Call& call : m_telephony.calls(gateway))
            show(call);
    }

    void Calls::ended(const QString& path, const QString& gateway) {
        m_since.remove(path);
        m_callers.remove(path);
        m_rings.remove(path);
        m_seen.remove(path);
        m_nameless.remove(path);
        m_activities.end(kPrefix + path);
        // The caller gave up as the person answered: nothing of it is to come. The path of a call that is over is given to another.
        if (const auto answer = m_answers.find(addressOf(gateway)); answer != m_answers.end() && !answer->before.remove(path)) {
            const QList<Call> calls = m_telephony.calls(gateway);
            if (std::all_of(calls.cbegin(), calls.cend(), [&answer](const Call& c) { return answer->before.contains(c.path); }))
                answerFailed(addressOf(gateway));
        }
        if (m_telephony.calls(gateway).isEmpty() && m_sound.contains(gateway)) {
            Sound& sound = m_sound[gateway];
            sound.wanted = false;
            retire(std::exchange(sound.waiting, nullptr));
            m_telephony.refuse(gateway, true);
        }
        follow();
    }

    // Music does not play over a call, wherever its sound is; it does while the phone only rings.
    void Calls::follow() {
        bool talking = false;
        for (const Gateway& gateway : m_telephony.gateways()) {
            const QList<Call> calls = m_telephony.calls(gateway.path);
            talking                 = talking || (may(gateway.path) && std::any_of(calls.cbegin(), calls.cend(), [](const Call& c) { return !rings(c); }));
        }
        if (talking) {
            m_resume.stop();
            m_media.pause();
        } else if (m_media.paused() && !m_resume.isActive()) {
            m_resume.start();
        }
    }

    // ---- what the person asks ---------------------------------------------------------------------------------------------------

    Telephony::Done Calls::orSay(const QString& gateway, const QString& title) {
        return [this, name = phoneName(gateway), title](const QString& error) {
            if (!error.isEmpty())
                m_notices.say(title, tr("“%1” did not take it. Use the phone.").arg(name));
        };
    }

    QList<Calls::Phone> Calls::callers() const {
        QList<Phone> out = phones();
        out.removeIf([](const Phone& phone) { return !phone.allowed || phone.link != CallLink::State::Open; });
        return out;
    }

    // Every key typed in Search comes here: the names and the numbers are prepared once.
    const QList<Calls::Entry>& Calls::entries(const QString& address) {
        const auto found = m_entries.constFind(address);
        if (found != m_entries.cend())
            return *found;
        QList<Entry>&  out  = m_entries[address];
        const Contacts book = m_books.of(address);
        for (const Person& person : book.people()) {
            Entry entry{person.name, wordsOf(person.name + QLatin1Char(' ') + person.nickname), {}};
            for (const QString& written : person.numbers) {
                const QString number = dialable(written);
                if (!number.isEmpty() && std::none_of(entry.numbers.cbegin(), entry.numbers.cend(), [&number](const QString& n) { return sameNumber(n, number); }))
                    entry.numbers.append(number);
            }
            if (!entry.numbers.isEmpty())
                out.append(entry);
        }
        return out;
    }

    QList<Calls::Callee> Calls::callees(const QString& words) {
        const QStringList wanted = wordsOf(words);
        const QString     digits = dialable(words).remove(QLatin1Char('+'));
        QList<Callee>     out;
        if (wanted.isEmpty())
            return out;
        for (const Phone& phone : callers()) {
            for (const Entry& entry : entries(phone.address)) {
                const bool named = std::all_of(wanted.cbegin(), wanted.cend(), [&entry](const QString& w) { return std::any_of(entry.words.cbegin(), entry.words.cend(), [&w](const QString& own) { return own.startsWith(w); }); });
                for (const QString& number : entry.numbers) {
                    if (!named && (digits.size() < 3 || !number.contains(digits)))
                        continue;
                    out.append({entry.name, number, phone.address});
                    if (out.size() == kMaxCallees)
                        return out;
                }
            }
        }
        return out;
    }

    QJsonArray Calls::calleesFor(const QString& words) {
        QJsonArray out;
        for (const Callee& callee : callees(words))
            out.append(QJsonObject{{QStringLiteral("name"), callee.name}, {QStringLiteral("number"), callee.number}, {QStringLiteral("phone"), callee.address}});
        return out;
    }

    void Calls::place(const QString& address, const QString& number, Telephony::Done done) {
        const QList<Gateway> gateways = m_telephony.gateways();
        const auto           found    = std::find_if(gateways.cbegin(), gateways.cend(), [&](const Gateway& g) { return g.address == address && may(g.path); });
        const QString        to       = dialable(number);
        const QString        title    = tr("The call could not be placed");
        if (to.isEmpty())
            return done(QStringLiteral("unknown"));
        if (found == gateways.cend()) {
            const QString name = m_bluetooth.name(address);
            if (std::none_of(gateways.cbegin(), gateways.cend(), [&address](const Gateway& g) { return g.address == address; }))
                m_notices.say(title, tr("“%1” is not connected.").arg(name.isEmpty() ? tr("Phone") : name));
            return done(QStringLiteral("unknown"));
        }
        const QString path = found->path;
        // The same one again: a second click.
        if (const Sound now = m_sound.value(path); now.placing && now.to == to)
            return done(QString());
        // One conversation at a time, whichever phone carries it.
        for (const Gateway& gateway : gateways) {
            if (may(gateway.path) && (!m_telephony.calls(gateway.path).isEmpty() || m_sound.value(gateway.path).placing)) {
                m_notices.say(title, tr("“%1” is in another call.").arg(phoneName(gateway.path)));
                return done(QStringLiteral("busy"));
            }
        }
        const auto say = orSay(path, title);
        // It has not answered the one before, given up since: it would call both.
        if (m_sound.value(path).dial != 0) {
            say(QStringLiteral("busy"));
            return done(QStringLiteral("busy"));
        }
        // A phone gives the sound as soon as it dials.
        m_telephony.refuse(path, false);
        Sound& sound  = m_sound[path];
        sound.wanted  = true;
        sound.dial    = ++m_dials;
        sound.to      = to;
        sound.say     = say;
        sound.placing = new QTimer(this);
        sound.placing->setSingleShot(true);
        connect(sound.placing, &QTimer::timeout, this, [this, path, say] {
            unwant(path);
            say(QStringLiteral("silence"));
        });
        sound.placing->start(m_placedMs);
        m_telephony.dial(path, to, [this, path, done, say, dial = m_dials](const QString& error) {
            // The phone may have left, and come back, since.
            if (const auto now = m_sound.find(path); now != m_sound.end() && now->dial == dial) {
                now->dial = 0;
                if (!error.isEmpty() && now->placing) {
                    unwant(path);
                    say(error);
                }
            }
            done(error.isEmpty() ? QString() : QStringLiteral("failed"));
        });
    }

    void Calls::unwant(const QString& gateway) {
        Sound& sound = m_sound[gateway];
        sound.wanted = false;
        retire(std::exchange(sound.placing, nullptr));
        m_telephony.refuse(gateway, true);
    }

    // The phone brings the sound itself to the hands-free set that answers; when it has not, it is asked.
    void Calls::want(const QString& gateway) {
        m_telephony.refuse(gateway, false);
        Sound& sound = m_sound[gateway];
        sound.wanted = true;
        retire(std::exchange(sound.placing, nullptr));
        if (!sound.waiting)
            await(gateway, kSoundMs, false);
        showAll(gateway);
    }

    void Calls::await(const QString& gateway, int ms, bool asked) {
        auto* timer = m_sound[gateway].waiting = new QTimer(this);
        timer->setSingleShot(true);
        connect(timer, &QTimer::timeout, this, [this, gateway, asked] {
            Sound& now = m_sound[gateway];
            retire(std::exchange(now.waiting, nullptr));
            const Gateway*    phone = m_telephony.gateway(gateway);
            const QList<Call> calls = m_telephony.calls(gateway);
            const bool        going = std::any_of(calls.cbegin(), calls.cend(), [](const Call& c) { return !rings(c); });
            const auto        say   = orSay(gateway, tr("The sound of the call stayed on the phone"));
            if (!phone || phone->sound || !now.wanted || !going) {
                showAll(gateway);
            } else if (asked) {
                // It said yes, and nothing came.
                say(QStringLiteral("silence"));
                showAll(gateway);
            } else {
                await(gateway, 2 * kSoundMs, true);
                m_telephony.bringSound(gateway, [this, gateway, say](const QString& error) {
                    const auto sound = m_sound.find(gateway);
                    if (error.isEmpty() || sound == m_sound.end() || !sound->waiting)
                        return;
                    retire(std::exchange(sound->waiting, nullptr));
                    say(error);
                    showAll(gateway);
                });
            }
        });
        timer->start(ms);
    }

    bool Calls::act(const QString& key, const QString& action) {
        if (!key.startsWith(kPrefix))
            return false;
        const Call* found = m_telephony.call(key.mid(kPrefix.size()));
        if (!found || !may(found->gateway))
            return true;
        const Call call = *found;
        if (action == QLatin1String("answer") && rings(call)) {
            want(call.gateway);
            const Telephony::Done done = [this, call, say = orSay(call.gateway, tr("The call could not be answered"))](const QString& error) {
                const QList<Call> calls = m_telephony.calls(call.gateway);
                if (!error.isEmpty() && std::all_of(calls.cbegin(), calls.cend(), rings)) {
                    m_sound[call.gateway].wanted = false;
                    m_telephony.refuse(call.gateway, true);
                }
                say(error);
            };
            if (call.phase == Call::Phase::Waiting)
                m_telephony.holdAndAnswer(call.gateway, done);
            else
                m_telephony.answer(call.path, done);
        } else if ((action == QLatin1String("decline") && rings(call)) || (action == QLatin1String("hang-up") && !rings(call))) {
            m_telephony.hangUp(call.path, orSay(call.gateway, tr("The call could not be ended")));
        } else if (action == QLatin1String("resume") && call.phase == Call::Phase::Held) {
            m_telephony.swap(call.gateway, orSay(call.gateway, tr("The call could not be resumed")));
        } else if (action == QLatin1String("move-here") && !rings(call) && !m_telephony.gateway(call.gateway)->sound) {
            want(call.gateway);
            m_telephony.bringSound(call.gateway, {});
        } else if (const QChar tone = toneOf(action); !tone.isNull() && call.phase == Call::Phase::Active) {
            m_telephony.tone(call.gateway, tone, {});
        }
        return true;
    }

    // ---- who is calling ---------------------------------------------------------------------------------------------------------

    void Calls::announced(const QString& device, const QString& number, const QString& name) {
        const Known known{cleanText(number, kMaxText), cleanText(name, kMaxText), monotonicMs()};
        // Without the right to read them the engine gives a sentence in the place of both.
        const bool  numbered = digitsOf(known.number).size() >= 3;
        if (numbered && known.name != known.number) {
            m_known.removeIf([&known](const Known& k) { return sameNumber(k.number, known.number); });
            m_known.prepend(known);
            m_known.resize(std::min<qsizetype>(m_known.size(), kMaxKnown));
            forget();
            for (const Gateway& gateway : m_telephony.gateways())
                showAll(gateway.path);
        }
        // It is near: its calls can come before it stops ringing. Over the network it has another identity, and most often the same name.
        for (const Bluetooth::Phone& phone : m_bluetooth.phones()) {
            if (phone.gives() && phone.name == device)
                m_link.hurry(phone.address);
        }
        m_link.look();
        const QString who = !known.name.isEmpty() && (numbered || known.name != known.number) ? known.name : numbered ? known.number : tr("Unknown Number");
        // Here over Bluetooth: said in the menu bar, now or in a moment.
        const QList<Gateway> gateways = m_telephony.gateways();
        if (std::any_of(gateways.cbegin(), gateways.cend(), [this](const Gateway& g) { return may(g.path) && !m_telephony.calls(g.path).isEmpty(); }))
            return;
        QTimer::singleShot(kAloneMs, this, [this, device, who, at = known.at] {
            if (m_shownAt >= at)
                return;
            Post post;
            post.app   = tr("Phone");
            post.icon  = QStringLiteral("org.grassfield.Connect");
            post.title = who;
            post.body  = tr("Incoming call");
            // Nothing to come back to: the phone itself says that a call was missed.
            post.hints = {{QStringLiteral("x-kde-origin-name"), device}, {QStringLiteral("x-kdeconnect-source-device"), device}, {QStringLiteral("transient"), true},
                          {QStringLiteral("category"), QStringLiteral("call.incoming")}};
            m_notices.post(post, [](uint) {});
        });
    }

} // namespace gf::connect
