#include "Calls.h"

#include "Device.h"
#include "Timers.h"

#include <QDateTime>
#include <QDeadlineTimer>

#include <algorithm>

namespace gf::connect {

    namespace {
        const QString kPrefix = QStringLiteral("call:");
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

    Calls::Calls(Telephony& telephony, Activities& activities, Notices& notices, Grants& grants, Bluetooth& bluetooth, MediaPause& media, QObject* parent)
        : QObject(parent), m_telephony(telephony), m_activities(activities), m_notices(notices), m_grants(grants), m_bluetooth(bluetooth), m_media(media) {
        m_resume.setSingleShot(true);
        m_resume.setInterval(kResumeMs);
        connect(&m_resume, &QTimer::timeout, &m_media, &MediaPause::resume);
        m_forget.setSingleShot(true);
        connect(&m_forget, &QTimer::timeout, this, &Calls::forget);
        connect(&m_telephony, &Telephony::gatewayAdded, this, &Calls::arrived);
        connect(&m_telephony, &Telephony::gatewayChanged, this, [this](const QString& gateway) {
            // It came: taken back by the phone a moment later, it is not asked again.
            if (Sound& sound = m_sound[gateway]; sound.waiting && m_telephony.gateway(gateway)->sound)
                retire(std::exchange(sound.waiting, nullptr));
            showAll(gateway);
        });
        connect(&m_telephony, &Telephony::gatewayRemoved, this, [this](const QString& gateway) {
            retire(m_sound.take(gateway).waiting);
            emit changed();
        });
        connect(&m_telephony, &Telephony::callChanged, this, [this](const QString& path) {
            if (const Call* call = m_telephony.call(path)) {
                show(*call);
                follow();
            }
        });
        connect(&m_telephony, &Telephony::callEnded, this, &Calls::ended);
        connect(&m_bluetooth, &Bluetooth::changed, this, [this] {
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
        m_sound[path].wanted = gateway->sound;
        m_telephony.refuse(path, !gateway->sound);
        emit changed();
    }

    bool Calls::may(const QString& path) const {
        const Gateway* gateway = m_telephony.gateway(path);
        return gateway && m_grants.calls(gateway->address);
    }

    bool Calls::showsFrom(const QString& address) const {
        const QList<Gateway> gateways = m_telephony.gateways();
        return std::any_of(gateways.cbegin(), gateways.cend(), [&](const Gateway& g) { return g.address == address && may(g.path); });
    }

    QString Calls::phoneName(const QString& path) const {
        const Gateway* gateway = m_telephony.gateway(path);
        const QString  name    = gateway ? m_bluetooth.name(gateway->address) : QString();
        return name.isEmpty() ? tr("Phone") : name;
    }

    QList<Calls::Phone> Calls::phones() const {
        QList<Phone> out;
        for (const Gateway& gateway : m_telephony.gateways())
            out.append({gateway.address, phoneName(gateway.path), m_grants.calls(gateway.address)});
        std::sort(out.begin(), out.end(), [](const Phone& a, const Phone& b) { return std::pair(a.name, a.address) < std::pair(b.name, b.address); });
        return out;
    }

    QString Calls::setAllowed(const QString& address, bool on) {
        const QList<Gateway> gateways = m_telephony.gateways();
        const auto           found    = std::find_if(gateways.cbegin(), gateways.cend(), [&address](const Gateway& g) { return g.address == address; });
        if (found == gateways.cend())
            return QStringLiteral("unknown");
        if (!m_grants.setCalls(address, on))
            return QStringLiteral("failed");
        if (!on) {
            m_sound[found->path].wanted = false;
            m_telephony.refuse(found->path, true);
        }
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
        return !call.name.isEmpty() ? call.name : !call.number.isEmpty() ? call.number : tr("Unknown Number");
    }

    void Calls::forget() {
        m_known.removeIf([](const Known& known) { return monotonicMs() - known.at >= kKnownMs; });
        if (!m_known.isEmpty())
            m_forget.start(kKnownMs - static_cast<int>(monotonicMs() - m_known.constLast().at));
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
                activity.subtitle = tr("Incoming call on “%1”").arg(phone);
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
                activity.subtitle = here ? tr("Call on “%1”").arg(phone) : tr("The sound is on “%1”.").arg(phone);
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
        m_activities.end(kPrefix + path);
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

    // The phone brings the sound itself to the hands-free set that answers; when it has not, it is asked.
    void Calls::want(const QString& gateway) {
        m_telephony.refuse(gateway, false);
        Sound& sound = m_sound[gateway];
        sound.wanted = true;
        if (sound.waiting)
            return;
        sound.waiting = new QTimer(this);
        sound.waiting->setSingleShot(true);
        connect(sound.waiting, &QTimer::timeout, this, [this, gateway] {
            Sound& now = m_sound[gateway];
            retire(std::exchange(now.waiting, nullptr));
            const Gateway*    phone = m_telephony.gateway(gateway);
            const QList<Call> calls = m_telephony.calls(gateway);
            const bool        going = std::any_of(calls.cbegin(), calls.cend(), [](const Call& c) { return !rings(c); });
            if (phone && !phone->sound && now.wanted && going)
                m_telephony.bringSound(gateway, orSay(gateway, tr("The sound of the call stayed on the phone")));
            showAll(gateway);
        });
        sound.waiting->start(kSoundMs);
        showAll(gateway);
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
