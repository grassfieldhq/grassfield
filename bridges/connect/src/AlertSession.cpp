#include "AlertSession.h"

#include "Log.h"

#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusUnixFileDescriptor>

#include <algorithm>
#include <cerrno>
#include <fcntl.h>
#include <sys/socket.h>
#include <unistd.h>

namespace gf::connect {

    namespace {
        const QString kCharacteristic = QStringLiteral("org.bluez.GattCharacteristic1");
        // The largest value a characteristic can have.
        constexpr int kPacket = 512;
    }

    void AlertSession::Channel::close() {
        notifier.reset();
        if (fd >= 0)
            ::close(fd);
        fd = -1;
    }

    AlertSession::AlertSession(const QDBusConnection& systemBus, const QString& owner, const Bluetooth::Phone& phone, QObject* parent)
        : QObject(parent), m_bus(systemBus), m_owner(owner), m_phone(phone) {
        m_retry.setSingleShot(true);
        connect(&m_retry, &QTimer::timeout, this, &AlertSession::retry);
        m_late.setSingleShot(true);
        m_late.setInterval(kAnswerMs);
        connect(&m_late, &QTimer::timeout, this, &AlertSession::finish);
        open();
    }

    AlertSession::~AlertSession() { release(); }

    void AlertSession::release() {
        m_source.close();
        m_data.close();
    }

    // The answers' channel first: the phone speaks as soon as the other one is open.
    void AlertSession::open() {
        acquire(m_phone.data, m_data, &AlertSession::readData, [this] { acquire(m_phone.source, m_source, &AlertSession::readSource, [] {}); });
        m_retry.start(m_retryMs);
        m_retryMs = std::min(m_retryMs * 2, m_hurried ? 4 * kFirstRetryMs : kLastRetryMs);
    }

    void AlertSession::retry() {
        if (m_live)
            return;
        if (m_opening > 0)
            return m_retry.start(kFirstRetryMs);
        release();
        open();
    }

    void AlertSession::hurry(bool on) {
        m_hurried = on;
        m_retryMs = kFirstRetryMs;
        if (on && !m_live && m_retry.remainingTime() > kFirstRetryMs)
            m_retry.start(kFirstRetryMs);
    }

    void AlertSession::acquire(const QString& characteristic, Channel& channel, void (AlertSession::*read)(const QByteArray&), const std::function<void()>& then) {
        QDBusMessage message = QDBusMessage::createMethodCall(m_owner, characteristic, kCharacteristic, QStringLiteral("AcquireNotify"));
        message.setArguments({QVariantMap()});
        ++m_opening;
        auto* watcher = new QDBusPendingCallWatcher(m_bus.asyncCall(message), this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher, &channel, read, then] {
            watcher->deleteLater();
            --m_opening;
            const QDBusPendingReply<QDBusUnixFileDescriptor, ushort> reply = *watcher;
            // Refused: the phone is not ready, or its owner has not allowed it. Tried again.
            if (reply.isError() || !reply.argumentAt<0>().isValid())
                return;
            channel.close();
            channel.fd = ::fcntl(reply.argumentAt<0>().fileDescriptor(), F_DUPFD_CLOEXEC, 3);
            if (channel.fd < 0)
                return;
            channel.notifier = std::make_unique<QSocketNotifier>(channel.fd, QSocketNotifier::Read);
            connect(channel.notifier.get(), &QSocketNotifier::activated, this, [this, &channel, read] {
                char bytes[kPacket];
                // One packet of the phone at a time; what follows wakes this again.
                const ssize_t length = ::recv(channel.fd, bytes, sizeof(bytes), MSG_DONTWAIT);
                if (length > 0)
                    return (this->*read)(QByteArray(bytes, length));
                if (length < 0 && (errno == EAGAIN || errno == EINTR))
                    return;
                // Gone with the connection, or with what the phone allowed: BlueZ says so of its objects in a moment, else it is tried again.
                channel.notifier->setEnabled(false);
                m_live    = false;
                m_retryMs = kFirstRetryMs;
                m_retry.start(m_retryMs);
            });
            then();
        });
    }

    void AlertSession::readSource(const QByteArray& packet) {
        const std::optional<alerts::Event> event = alerts::readEvent(packet);
        if (!event)
            return;
        if (!m_live) {
            m_live = true;
            m_retry.stop();
            emit heard();
        }
        const auto same = [&event](const Wanted& wanted) { return wanted.event.id == event->id; };
        if (event->kind == alerts::Event::Kind::Gone) {
            // The one being asked stays until its answer, and says nothing then.
            const auto first = m_queue.begin() + (m_answer && !m_queue.isEmpty() ? 1 : 0);
            m_queue.erase(std::remove_if(first, m_queue.end(), same), m_queue.end());
            if (m_answer && !m_queue.isEmpty() && same(m_queue.first()))
                m_queue.first().event.kind = alerts::Event::Kind::Gone;
            emit gone(event->id);
            return;
        }
        if (std::any_of(m_queue.cbegin() + (m_answer && !m_queue.isEmpty() ? 1 : 0), m_queue.cend(), same))
            return; // its texts are asked later: they will be the new ones
        // What is new goes before what was there already.
        auto at = m_queue.end();
        if (!event->earlier)
            at = std::find_if(m_queue.begin() + (m_answer && !m_queue.isEmpty() ? 1 : 0), m_queue.end(), [](const Wanted& wanted) { return wanted.event.earlier; });
        if (m_queue.size() >= kMaxWaiting) {
            if (event->earlier)
                return;
            m_queue.removeLast();
            at = std::min(at, m_queue.end());
        }
        m_queue.insert(at, {*event, std::nullopt});
        next();
    }

    void AlertSession::next() {
        if (m_answer || m_queue.isEmpty())
            return;
        const Wanted&          wanted = m_queue.first();
        const alerts::Question question{wanted.event.id, wanted.texts ? wanted.texts->app : QString()};
        // The answer can come before BlueZ says that the question was sent.
        m_answer.emplace(question);
        m_late.start();
        write(question.bytes(), [this, number = ++m_question](const QString& error) {
            // The notification left, or the app is unknown to the phone.
            if (!error.isEmpty() && m_answer && number == m_question)
                finish();
        });
    }

    void AlertSession::readData(const QByteArray& packet) {
        if (!m_answer)
            return; // the end of an answer that was given up
        switch (m_answer->add(packet)) {
            case alerts::Answer::State::Partial: m_late.start(); return;
            case alerts::Answer::State::Wrong:
                // The end of an earlier answer can come before the first piece of this one.
                if (m_answer->begun())
                    finish();
                return;
            case alerts::Answer::State::Complete: break;
        }
        Wanted& wanted = m_queue.first();
        if (!wanted.texts) {
            wanted.texts = m_answer->texts();
            if (alerts::isAppId(wanted.texts->app) && !m_apps.contains(wanted.texts->app) && wanted.event.kind != alerts::Event::Kind::Gone) {
                m_answer.reset();
                m_late.stop();
                return next();
            }
        } else if (m_apps.size() < kMaxApps) {
            m_apps.insert(wanted.texts->app, m_answer->appName());
        }
        finish();
    }

    void AlertSession::finish() {
        m_answer.reset();
        m_late.stop();
        const Wanted wanted = m_queue.takeFirst();
        if (wanted.texts && wanted.event.kind != alerts::Event::Kind::Gone)
            emit came(wanted.event, *wanted.texts, m_apps.value(wanted.texts->app));
        next();
    }

    void AlertSession::act(quint32 id, bool positive, const std::function<void(const QString&)>& done) { write(alerts::action(id, positive), done); }

    void AlertSession::write(const QByteArray& bytes, const std::function<void(const QString&)>& done) {
        QDBusMessage message = QDBusMessage::createMethodCall(m_owner, m_phone.control, kCharacteristic, QStringLiteral("WriteValue"));
        message.setArguments({bytes, QVariantMap{{QStringLiteral("type"), QStringLiteral("request")}}});
        auto* watcher = new QDBusPendingCallWatcher(m_bus.asyncCall(message), this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [watcher, done] {
            watcher->deleteLater();
            done(watcher->isError() ? watcher->error().name() : QString());
        });
    }

} // namespace gf::connect
