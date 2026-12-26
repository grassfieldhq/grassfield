// The notifications of a phone that gives them over Bluetooth by itself (ADR-0093 lot C5; docs/specs/connect.md CN-16): the protocol
// byte by byte, then PhoneAlerts on a private bus with a pretend bluetoothd and a pretend phone behind it.
#include "Advertisement.h"
#include "AlertProtocol.h"
#include "AlertSession.h"
#include "Bluetooth.h"
#include "PhoneAlerts.h"

#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusPendingCallWatcher>
#include <QDBusUnixFileDescriptor>
#include <QDBusVirtualObject>
#include <QDateTime>
#include <QElapsedTimer>
#include <QFile>
#include <QProcess>
#include <QTemporaryDir>
#include <QtEndian>

#include <gtest/gtest.h>

#include <algorithm>
#include <functional>
#include <sys/socket.h>
#include <unistd.h>

using namespace gf::connect;
using alerts::Answer;
using alerts::Question;

namespace {

    bool waitFor(const std::function<bool()>& condition, int ms = 4000) {
        QElapsedTimer clock;
        clock.start();
        while (!condition()) {
            if (clock.hasExpired(ms))
                return false;
            QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
        }
        return true;
    }

    QByteArray packet(int kind, int flags, int category, quint32 id) {
        QByteArray out = QByteArray(1, char(kind)) + char(flags) + char(category) + char(1) + QByteArray(4, 0);
        qToLittleEndian(id, out.data() + 4);
        return out;
    }
    QByteArray tuple(int attribute, const QByteArray& value) {
        QByteArray out = QByteArray(1, char(attribute)) + QByteArray(2, 0);
        qToLittleEndian<quint16>(quint16(value.size()), out.data() + 1);
        return out + value;
    }

    // ---- the protocol ---------------------------------------------------------------------------------------------------------------

    TEST(AlertProtocol, AnEventIsEightBytes) {
        const auto event = alerts::readEvent(QByteArray::fromHex("001d010204030201"));
        ASSERT_TRUE(event);
        EXPECT_EQ(event->kind, alerts::Event::Kind::Added);
        EXPECT_TRUE(event->silent && event->earlier && event->positive && event->negative && event->ringing);
        EXPECT_EQ(event->id, 0x01020304u);
        EXPECT_EQ(alerts::readEvent(QByteArray::fromHex("0200040000000001"))->kind, alerts::Event::Kind::Gone);
        for (const char* bad : {"", "00", "00000000000000", "000000000000000000", "0300000000000000"})
            EXPECT_FALSE(alerts::readEvent(QByteArray::fromHex(bad))) << bad;
    }

    TEST(AlertProtocol, AsksForTheTextsAndTheActions) {
        // Title 512, subtitle 256 and message 4096 at most; then the date and the two labels.
        EXPECT_EQ((Question{0x01020304, {}}).bytes().toHex(), QByteArray("0004030201" "00" "010002" "020001" "030010" "05" "06" "07"));
        EXPECT_EQ((Question{0, QStringLiteral("net.x.Chat")}).bytes(), QByteArray("\x01net.x.Chat\0\0", 13));
        EXPECT_EQ(alerts::action(1, true).toHex(), QByteArray("020100000000"));
        EXPECT_EQ(alerts::action(1, false).toHex(), QByteArray("020100000001"));
        EXPECT_TRUE(alerts::isAppId(QStringLiteral("net.whatsapp.WhatsApp")));
        for (const QString& bad : {QString(), QStringLiteral("a b"), QStringLiteral("a\nb"), QString(QChar(0)), QString(256, QLatin1Char('a'))})
            EXPECT_FALSE(alerts::isAppId(bad));
    }

    QByteArray textsOf(quint32 id, const QByteArray& title, const QByteArray& message) {
        return Question{id, {}}.bytes().first(5) + tuple(0, "net.x.Chat") + tuple(1, title) + tuple(2, "") + tuple(3, message) + tuple(5, "20261226T093000") + tuple(6, "") + tuple(7, "Effacer");
    }

    // The connection cuts an answer anywhere, a letter in two included.
    TEST(AlertProtocol, AnAnswerIsPutTogether) {
        const QByteArray whole = textsOf(7, "Ewa", "Déjà là ? 🙂");
        for (int size : {1, 2, 3, 7, 20, 200}) {
            Answer        answer(Question{7, {}});
            Answer::State state = Answer::State::Partial;
            for (qsizetype at = 0; at < whole.size(); at += size) {
                ASSERT_EQ(state, Answer::State::Partial) << size << " " << at;
                state = answer.add(whole.mid(at, size));
            }
            ASSERT_EQ(state, Answer::State::Complete) << size;
            EXPECT_EQ(answer.texts().message, QStringLiteral("Déjà là ? 🙂"));
            EXPECT_EQ(answer.texts().title, QStringLiteral("Ewa"));
            EXPECT_EQ(answer.texts().subtitle, QString());
            EXPECT_EQ(answer.texts().negative, QStringLiteral("Effacer"));
        }
        Answer app(Question{0, QStringLiteral("net.x.Chat")});
        EXPECT_EQ(app.add(QByteArray("\x01net.x.Chat\0", 12) + tuple(0, "Chat")), Answer::State::Complete);
        EXPECT_EQ(app.appName(), QStringLiteral("Chat"));
    }

    TEST(AlertProtocol, WhatIsNotTheAnswerIsRefused) {
        const QByteArray whole = textsOf(7, "Ewa", "x");
        Answer           answer(Question{7, {}});
        // Another notification's, before the first piece: this one can still come.
        EXPECT_EQ(answer.add(textsOf(8, "Ewa", "x")), Answer::State::Wrong);
        EXPECT_FALSE(answer.begun());
        EXPECT_EQ(answer.add(whole.first(9)), Answer::State::Partial);
        EXPECT_EQ(answer.add("\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff"), Answer::State::Wrong);
        EXPECT_TRUE(answer.begun());
        for (const QByteArray& bad : {whole + "x", QByteArray(whole.first(5) + tuple(1, "a")), QByteArray(whole.first(5) + tuple(0, QByteArray(9000, 'a'))), QByteArray()})
            EXPECT_EQ(Answer(Question{7, {}}).add(bad), Answer::State::Wrong) << bad.size();
        Answer long_(Question{7, {}});
        EXPECT_EQ(long_.add(whole.first(5) + tuple(0, "a") + QByteArray::fromHex("01ffff")), Answer::State::Wrong);
    }

    // Any bytes: an answer or a refusal, never a read past the end (ASan).
    TEST(AlertProtocol, HoldsAgainstAnyBytes) {
        quint32 seed = 1;
        for (int round = 0; round < 3000; ++round) {
            Answer     answer(Question{7, {}});
            QByteArray bytes = textsOf(7, "Ewa", "message");
            for (int n = 0; n < 3; ++n) {
                seed = seed * 1103515245 + 12345;
                bytes[int((seed >> 8) % uint(bytes.size()))] = char(seed >> 16);
            }
            for (qsizetype at = 0; at < bytes.size(); at += 20) {
                if (answer.add(bytes.mid(at, 20)) != Answer::State::Partial)
                    break;
            }
            (void)answer.texts();
            alerts::readEvent(bytes.first(8));
        }
    }

    // ---- with bluetoothd ------------------------------------------------------------------------------------------------------------

    class FakeNotices : public QDBusVirtualObject {
      public:
        QString introspect(const QString&) const override { return {}; }
        bool    handleMessage(const QDBusMessage& call, const QDBusConnection& bus) override {
            if (call.member() == QLatin1String("Notify")) {
                shown.append(call.arguments());
                const uint replaced = call.arguments().value(1).toUInt();
                return bus.send(call.createReply(replaced ? replaced : uint(shown.size())));
            }
            closed.append(call.arguments().value(0).toUInt());
            return bus.send(call.createReply());
        }
        QStringList actions(int at) const { return shown.value(at).value(5).toStringList(); }
        QString     text(int at, int field) const { return shown.value(at).value(field).toString(); }

        QList<QVariantList> shown;
        QList<uint>         closed;
    };

    // bluetoothd with one adapter, and a phone with the service when it is connected.
    class FakeBluez : public QDBusVirtualObject {
      public:
        using Interfaces = QMap<QString, QVariantMap>;
        using Objects    = QMap<QDBusObjectPath, Interfaces>;

        struct News {
            QByteArray app, title, message, date, positive, negative;
        };

        explicit FakeBluez(const QDBusConnection& bus) : m_bus(bus) {
            qDBusRegisterMetaType<Interfaces>();
            qDBusRegisterMetaType<Objects>();
            m_bus.registerVirtualObject(QStringLiteral("/"), this);
            m_bus.registerVirtualObject(QStringLiteral("/org/bluez"), this, QDBusConnection::SubPath);
        }
        ~FakeBluez() override {
            hangUp();
            m_bus.unregisterObject(QStringLiteral("/"));
            m_bus.unregisterObject(QStringLiteral("/org/bluez"), QDBusConnection::UnregisterTree);
        }

        void comes(const QString& service = QStringLiteral("service0010")) {
            connected = true;
            m_service = service;
            changed(kPhone, QStringLiteral("org.bluez.Device1"), {{QStringLiteral("Connected"), true}});
            const Objects all = objects();
            for (auto it = all.cbegin(); it != all.cend(); ++it) {
                if (it.key().path().contains(QLatin1String("/service")))
                    signal("InterfacesAdded", {QVariant::fromValue(it.key()), QVariant::fromValue(it.value())});
            }
        }
        void leaves() {
            hangUp();
            const Objects all = objects();
            for (auto it = all.cbegin(); it != all.cend(); ++it) {
                if (it.key().path().contains(QLatin1String("/service")))
                    signal("InterfacesRemoved", {QVariant::fromValue(it.key()), QStringList(it.value().keys())});
            }
            connected = false;
            changed(kPhone, QStringLiteral("org.bluez.Device1"), {{QStringLiteral("Connected"), false}});
        }
        void pairs() {
            paired = true;
            changed(kPhone, QStringLiteral("org.bluez.Device1"), {{QStringLiteral("Paired"), true}, {QStringLiteral("UUIDs"), QStringList{alerts::kService.toUpper()}}});
        }

        void tell(int kind, int flags, quint32 id, int category = 4) {
            const QByteArray bytes = packet(kind, flags, category, id);
            ASSERT_EQ(::send(m_ends.value(source(), -1), bytes.constData(), size_t(bytes.size()), 0), ssize_t(bytes.size()));
        }
        bool listens() const { return m_ends.contains(source()) && m_ends.contains(data()); }

        QString introspect(const QString&) const override { return {}; }
        bool    handleMessage(const QDBusMessage& asked, const QDBusConnection& bus) override {
            const QString what = asked.member();
            if (what == QLatin1String("GetManagedObjects"))
                return bus.send(asked.createReply(QVariant::fromValue(objects())));
            if (what == QLatin1String("RegisterAdvertisement") || what == QLatin1String("UnregisterAdvertisement")) {
                const QString path = asked.arguments().value(0).value<QDBusObjectPath>().path();
                if (what == QLatin1String("UnregisterAdvertisement")) {
                    announced.clear();
                    return bus.send(asked.createReply());
                }
                // As bluetoothd: the properties first, the answer after.
                QDBusMessage ask = QDBusMessage::createMethodCall(asked.service(), path, QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("GetAll"));
                ask.setArguments({QStringLiteral("org.bluez.LEAdvertisement1")});
                advertiser                 = asked.service();
                auto* const          later = new QDBusPendingCallWatcher(m_bus.asyncCall(ask), this);
                const QDBusMessage   call  = asked;
                asked.setDelayedReply(true);
                connect(later, &QDBusPendingCallWatcher::finished, this, [this, later, call, path] {
                    later->deleteLater();
                    if (later->isError() || refusesAdvertisement) {
                        m_bus.send(call.createErrorReply(QStringLiteral("org.bluez.Error.NotPermitted"), QString()));
                        return;
                    }
                    announced     = qdbus_cast<QVariantMap>(later->reply().arguments().value(0));
                    announcedPath = path;
                    m_bus.send(call.createReply());
                });
                return true;
            }
            if (what == QLatin1String("AcquireNotify")) {
                ++acquired;
                if (refuses)
                    return bus.send(asked.createErrorReply(QStringLiteral("org.bluez.Error.NotPermitted"), QString()));
                int ends[2];
                if (::socketpair(AF_UNIX, SOCK_SEQPACKET | SOCK_CLOEXEC, 0, ends) != 0)
                    return false;
                if (m_ends.contains(asked.path()))
                    ::close(m_ends.take(asked.path()));
                m_ends.insert(asked.path(), ends[0]);
                const bool sent = bus.send(asked.createReply({QVariant::fromValue(QDBusUnixFileDescriptor(ends[1])), QVariant::fromValue(ushort(185))}));
                ::close(ends[1]);
                return sent;
            }
            if (what == QLatin1String("WriteValue")) {
                const QByteArray bytes = asked.arguments().value(0).toByteArray();
                written.append(bytes.toHex());
                return answer(bytes, asked, bus);
            }
            return false;
        }

        bool                  connected = false, paired = false, refuses = false, refusesAdvertisement = false, mute = false;
        int                   acquired = 0;
        QMap<quint32, News>   news;
        QList<QByteArray>     written;
        QVariantMap           announced;
        QString               announcedPath, advertiser;

        const QString kAdapter = QStringLiteral("/org/bluez/hci0"), kPhone = kAdapter + QStringLiteral("/dev_AA_BB_CC_DD_EE_0F"), kAddress = QStringLiteral("AA:BB:CC:DD:EE:0F");

      private:
        QString service() const { return kPhone + QLatin1Char('/') + m_service; }
        QString source() const { return service() + QStringLiteral("/char0011"); }
        QString control() const { return service() + QStringLiteral("/char0014"); }
        QString data() const { return service() + QStringLiteral("/char0016"); }

        void hangUp() {
            for (const int end : std::as_const(m_ends))
                ::close(end);
            m_ends.clear();
        }

        Objects objects() const {
            Objects out;
            out[QDBusObjectPath(kAdapter)] = {{QStringLiteral("org.bluez.Adapter1"), {{QStringLiteral("Powered"), true}, {QStringLiteral("Alias"), QStringLiteral("atelier")}}},
                                              {QStringLiteral("org.bluez.LEAdvertisingManager1"), {{QStringLiteral("SupportedInstances"), uchar(4)}}}};
            out[QDBusObjectPath(kPhone)][QStringLiteral("org.bluez.Device1")] = {{QStringLiteral("Address"), kAddress}, {QStringLiteral("Alias"), QStringLiteral("Ewa’s\u202E phone")},
                                                                                {QStringLiteral("Paired"), paired}, {QStringLiteral("Connected"), connected},
                                                                                {QStringLiteral("UUIDs"), paired ? QStringList{alerts::kService} : QStringList()}};
            if (!connected)
                return out;
            const auto characteristic = [&](const QString& path, const QString& uuid) {
                out[QDBusObjectPath(path)][QStringLiteral("org.bluez.GattCharacteristic1")] = {{QStringLiteral("UUID"), uuid}, {QStringLiteral("Service"), QVariant::fromValue(QDBusObjectPath(service()))}};
            };
            out[QDBusObjectPath(service())][QStringLiteral("org.bluez.GattService1")] = {{QStringLiteral("UUID"), alerts::kService}, {QStringLiteral("Device"), QVariant::fromValue(QDBusObjectPath(kPhone))}};
            characteristic(source(), alerts::kSource);
            characteristic(control(), alerts::kControl);
            characteristic(data(), alerts::kData);
            return out;
        }

        bool answer(const QByteArray& bytes, const QDBusMessage& asked, const QDBusConnection& bus) {
            const quint32 id = bytes.size() >= 5 ? qFromLittleEndian<quint32>(bytes.constData() + 1) : 0;
            if (bytes[0] != 1 && !news.contains(id))
                return bus.send(asked.createErrorReply(QStringLiteral("org.bluez.Error.Failed"), QStringLiteral("0xa2")));
            QByteArray out;
            if (bytes[0] == 0) {
                const News& n = news[id];
                out = bytes.first(5) + tuple(0, n.app) + tuple(1, n.title) + tuple(2, "") + tuple(3, n.message) + tuple(5, n.date) + tuple(6, n.positive) + tuple(7, n.negative);
            } else if (bytes[0] == 1) {
                if (!bytes.contains("Chat"))
                    return bus.send(asked.createErrorReply(QStringLiteral("org.bluez.Error.Failed"), QStringLiteral("0xa2")));
                out = bytes.chopped(1) + tuple(0, "Chat");
            }
            // The answer comes on its channel before the write is said to be done, in pieces.
            for (qsizetype at = 0; !mute && at < out.size(); at += 20) {
                const QByteArray piece = out.mid(at, 20);
                ::send(m_ends.value(data(), -1), piece.constData(), size_t(piece.size()), 0);
            }
            return bus.send(asked.createReply());
        }

        void changed(const QString& path, const QString& interface, const QVariantMap& values) {
            QDBusMessage message = QDBusMessage::createSignal(path, QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("PropertiesChanged"));
            message.setArguments({interface, values, QStringList()});
            m_bus.send(message);
        }
        void signal(const char* name, const QVariantList& arguments) {
            QDBusMessage message = QDBusMessage::createSignal(QStringLiteral("/"), QStringLiteral("org.freedesktop.DBus.ObjectManager"), QLatin1String(name));
            message.setArguments(arguments);
            m_bus.send(message);
        }

        QDBusConnection    m_bus;
        QString            m_service = QStringLiteral("service0010");
        QHash<QString, int> m_ends;
    };

    class OnBluetooth : public ::testing::Test {
      protected:
        void SetUp() override {
            m_daemon.start(QStringLiteral("dbus-daemon"), {QStringLiteral("--session"), QStringLiteral("--nofork"), QStringLiteral("--nopidfile"), QStringLiteral("--print-address=1"),
                                                           QStringLiteral("--address=unix:path=") + m_dir.path() + QStringLiteral("/bus")});
            if (!m_daemon.waitForStarted(2000) || !m_daemon.waitForReadyRead(3000))
                GTEST_SKIP() << "no private dbus-daemon here";
            const QString address = QString::fromUtf8(m_daemon.readLine()).trimmed();
            m_theirs.emplace(QDBusConnection::connectToBus(address, QStringLiteral("alerts-theirs")));
            m_ours.emplace(QDBusConnection::connectToBus(address, QStringLiteral("alerts-ours")));
            ASSERT_TRUE(m_theirs->isConnected() && m_ours->isConnected());
            bluez = std::make_unique<FakeBluez>(*m_theirs);
            ASSERT_TRUE(m_theirs->registerService(QStringLiteral("org.bluez")));
            ASSERT_TRUE(m_theirs->registerVirtualObject(QStringLiteral("/org/freedesktop/Notifications"), &server));
            ASSERT_TRUE(m_theirs->registerService(QStringLiteral("org.freedesktop.Notifications")));
        }
        void start() {
            notices    = std::make_unique<Notices>(*m_ours, [](const QStringList&) {});
            grants     = std::make_unique<Grants>(m_dir.path());
            activities = std::make_unique<Activities>();
            telephony  = std::make_unique<Telephony>(*m_ours);
            bluetooth  = std::make_unique<Bluetooth>(*m_ours);
            media      = std::make_unique<MediaPause>(*m_ours);
            calls      = std::make_unique<Calls>(*telephony, *activities, *notices, *grants, *bluetooth, *media);
            phones     = std::make_unique<PhoneAlerts>(*bluetooth, *calls, *notices, *grants);
            bluetooth->start();
            ASSERT_TRUE(waitFor([this] { return phones->available(); }));
        }
        void TearDown() override {
            phones.reset();
            calls.reset();
            media.reset();
            bluetooth.reset();
            telephony.reset();
            notices.reset();
            bluez.reset();
            for (const char* name : {"alerts-theirs", "alerts-ours"})
                QDBusConnection::disconnectFromBus(QLatin1String(name));
            m_daemon.terminate();
            m_daemon.waitForFinished(2000);
        }

        // A phone that was added, connected and heard.
        void added() {
            bluez->paired = true;
            start();
            ASSERT_TRUE(waitFor([this] { return phones->phones().size() == 1; }));
            ASSERT_EQ(phones->setAllowed(bluez->kAddress, true), QString());
            comes();
        }
        void comes(const QString& service = QStringLiteral("service0010")) {
            bluez->comes(service);
            ASSERT_TRUE(waitFor([this] { return bluez->listens(); }));
        }
        bool is(PhoneAlerts::Phone::State state) {
            return waitFor([&] { return phones->phones().size() == 1 && phones->phones().first().state == state; });
        }
        bool shown(int count) {
            return waitFor([&] { return server.shown.size() == count; });
        }
        void says(const char* signal, const QVariantList& arguments) {
            QDBusMessage message = QDBusMessage::createSignal(QStringLiteral("/org/freedesktop/Notifications"), QStringLiteral("org.freedesktop.Notifications"), QLatin1String(signal));
            message.setArguments(arguments);
            m_theirs->send(message);
        }
        static QByteArray at(int seconds) { return QDateTime::currentDateTime().addSecs(seconds).toString(QStringLiteral("yyyyMMdd'T'HHmmss")).toLatin1(); }

        QTemporaryDir                  m_dir;
        QProcess                       m_daemon;
        std::optional<QDBusConnection> m_theirs, m_ours;
        FakeNotices                    server;
        std::unique_ptr<FakeBluez>     bluez;
        std::unique_ptr<Notices>       notices;
        std::unique_ptr<Grants>        grants;
        std::unique_ptr<Activities>    activities;
        std::unique_ptr<Telephony>     telephony;
        std::unique_ptr<Bluetooth>     bluetooth;
        std::unique_ptr<MediaPause>    media;
        std::unique_ptr<Calls>         calls;
        std::unique_ptr<PhoneAlerts>   phones;
    };

    using State = PhoneAlerts::Phone::State;

    // Nothing is said of this computer, and nothing asked of a phone, before the person adds one.
    TEST_F(OnBluetooth, NothingHappensUnasked) {
        start();
        bluez->paired = true;
        bluez->pairs();
        bluez->comes();
        ASSERT_TRUE(is(State::Away));
        EXPECT_FALSE(phones->phones().first().allowed);
        EXPECT_FALSE(waitFor([this] { return bluez->acquired > 0 || !bluez->announced.isEmpty(); }, 300));
    }

    TEST_F(OnBluetooth, APhoneThatComesWhileInvitedIsAdded) {
        start();
        EXPECT_TRUE(phones->phones().isEmpty());
        EXPECT_EQ(phones->here(), QStringLiteral("atelier"));
        phones->invite(true);
        ASSERT_TRUE(waitFor([this] { return !bluez->announced.isEmpty(); }));
        EXPECT_EQ(bluez->announced.value(QStringLiteral("SolicitUUIDs")).toStringList(), QStringList{alerts::kService});
        EXPECT_EQ(bluez->announced.value(QStringLiteral("Type")).toString(), QStringLiteral("peripheral"));
        EXPECT_TRUE(bluez->announced.value(QStringLiteral("Discoverable")).toBool());
        EXPECT_EQ(bluez->announced.value(QStringLiteral("Includes")).toStringList(), QStringList{QStringLiteral("local-name")});
        // One that is not paired could be anybody's.
        bluez->comes();
        EXPECT_FALSE(waitFor([this] { return bluez->acquired > 0; }, 300));
        bluez->pairs();
        ASSERT_TRUE(waitFor([this] { return bluez->listens(); }));
        ASSERT_TRUE(is(State::Waiting));
        EXPECT_EQ(phones->phones().first().name, QStringLiteral("Ewa’s phone"));
        EXPECT_EQ(Grants(m_dir.path()).alerts(), QStringList{bluez->kAddress});
        bluez->tell(0, 0, 1);
        ASSERT_TRUE(is(State::Live));
        // The person closes the sheet; the phone is there: nothing is announced any more.
        phones->invite(false);
        EXPECT_TRUE(waitFor([this] { return bluez->announced.isEmpty(); }));
        // Away, it is waited for: without a name.
        bluez->leaves();
        ASSERT_TRUE(waitFor([this] { return !bluez->announced.isEmpty(); }));
        EXPECT_FALSE(bluez->announced.value(QStringLiteral("Discoverable")).toBool());
        EXPECT_FALSE(bluez->announced.contains(QStringLiteral("Includes")));
        EXPECT_TRUE(is(State::Away));
    }

    TEST_F(OnBluetooth, ANotificationIsShownAndActedOn) {
        added();
        bluez->news[7] = {"net.x.Chat", "Ewa\xe2\x80\xae", "On se voit <b>demain</b> ?\n\nÀ 8 h", at(0), "R\xc3\xa9pondre", "Effacer"};
        bluez->tell(0, 8 | 16, 7);
        ASSERT_TRUE(shown(1));
        EXPECT_EQ(server.text(0, 0), QStringLiteral("Chat"));
        EXPECT_EQ(server.text(0, 3), QStringLiteral("Ewa"));
        EXPECT_EQ(server.text(0, 4), QStringLiteral("On se voit &lt;b&gt;demain&lt;/b&gt; ?\nÀ 8 h"));
        EXPECT_EQ(server.actions(0), (QStringList{QStringLiteral("positive"), QStringLiteral("Répondre"), QStringLiteral("negative"), QStringLiteral("Effacer")}));
        const QVariantMap hints = qdbus_cast<QVariantMap>(server.shown[0].value(6));
        EXPECT_EQ(hints.value(QStringLiteral("x-kde-origin-name")).toString(), QStringLiteral("Ewa’s phone"));
        EXPECT_FALSE(hints.contains(QStringLiteral("suppress-sound")));

        // Changed there: the same notification here. The app's name is asked once.
        bluez->news[7].message = "Plut\xc3\xb4t 9 h";
        bluez->tell(1, 16, 7);
        ASSERT_TRUE(shown(2));
        EXPECT_EQ(server.shown[1].value(1).toUInt(), 1u);
        EXPECT_EQ(server.actions(1), (QStringList{QStringLiteral("negative"), QStringLiteral("Effacer")}));
        EXPECT_EQ(std::count_if(bluez->written.cbegin(), bluez->written.cend(), [](const QByteArray& w) { return w.startsWith("01"); }), 1);

        bluez->written.clear();
        says("ActionInvoked", {1u, QStringLiteral("negative")});
        ASSERT_TRUE(waitFor([this] { return !bluez->written.isEmpty(); }));
        EXPECT_EQ(bluez->written, QList<QByteArray>{"020700000001"});
        // The phone takes it away.
        bluez->tell(2, 0, 7);
        EXPECT_TRUE(waitFor([this] { return server.closed == QList<uint>{1}; }));

        // A call that is not in the menu bar here: as long as it rings, with what the phone proposes.
        bluez->news[6] = {"com.example.Phone", "Ama", "Appel entrant", at(0), "R\xc3\xa9pondre", "Refuser"};
        bluez->tell(0, 8 | 16, 6, 1);
        ASSERT_TRUE(shown(3));
        EXPECT_EQ(server.shown[2].value(7).toInt(), 0);
        // Dismissed here: a change there does not bring it back, and it stays on the phone.
        says("NotificationClosed", {3u, 2u});
        bluez->written.clear();
        bluez->tell(1, 0, 6);
        ASSERT_TRUE(waitFor([this] { return !bluez->written.isEmpty(); }));
        EXPECT_FALSE(waitFor([this] { return server.shown.size() > 3; }, 300));
        EXPECT_FALSE(bluez->written.first().startsWith("02"));

        // Silent there, silent here; and an app the phone does not name is known by the last word of its identifier.
        bluez->news[8] = {"com.example.Weather", "", "Pluie dans 10 minutes", at(0), "", ""};
        bluez->tell(0, 1, 8);
        ASSERT_TRUE(shown(4));
        EXPECT_EQ(server.text(3, 0), QStringLiteral("Weather"));
        EXPECT_EQ(server.text(3, 3), QStringLiteral("Weather"));
        EXPECT_TRUE(qdbus_cast<QVariantMap>(server.shown[3].value(6)).value(QStringLiteral("suppress-sound")).toBool());
        EXPECT_TRUE(server.actions(3).isEmpty());
        // One that left before it was read, one that says nothing.
        bluez->tell(0, 0, 9);
        bluez->news[10] = {"net.x.Chat", "", "", at(0), "", ""};
        bluez->tell(0, 0, 10);
        EXPECT_FALSE(waitFor([this] { return server.shown.size() > 4; }, 300));
    }

    // What the phone cannot do is said.
    TEST_F(OnBluetooth, AnActionThatFailsIsSaid) {
        added();
        bluez->news[7] = {"net.x.Chat", "Ewa", "Bonjour", at(0), "", "Effacer"};
        bluez->tell(0, 16, 7);
        ASSERT_TRUE(shown(1));
        bluez->news.clear();
        says("ActionInvoked", {1u, QStringLiteral("negative")});
        ASSERT_TRUE(shown(2));
        EXPECT_EQ(server.text(1, 3), QStringLiteral("“Ewa’s phone” did not do it"));
    }

    // It leaves and comes back: what is still there stays, what left goes, what came meanwhile shows, what is old does not.
    TEST_F(OnBluetooth, APhoneThatComesBackSaysWhatChanged) {
        added();
        // The first time, everything on it was seen there.
        bluez->news[1] = {"net.x.Chat", "Old", "Hier", at(-9000), "", ""};
        bluez->tell(0, 4, 1);
        const QByteArray date = at(0);
        bluez->news[2] = {"net.x.Chat", "Ewa", "Reste", date, "", "Effacer"};
        bluez->tell(0, 16, 2);
        ASSERT_TRUE(shown(1));
        bluez->news[3] = {"net.x.Chat", "Kofi", "Part", at(0), "", ""};
        bluez->tell(0, 0, 3);
        ASSERT_TRUE(shown(2));
        bluez->leaves();
        ASSERT_TRUE(is(State::Away));
        EXPECT_TRUE(server.closed.isEmpty());
        // Its button cannot reach it now.
        says("ActionInvoked", {1u, QStringLiteral("negative")});
        ASSERT_TRUE(shown(3));

        bluez->news.clear();
        bluez->news[11] = {"net.x.Chat", "Old", "Hier", at(-9000), "", ""};
        bluez->news[12] = {"net.x.Chat", "Ewa", "Reste", date, "", "Effacer"};
        bluez->news[14] = {"net.x.Chat", "Ama", "Pendant ce temps", at(20), "", ""};
        comes(QStringLiteral("service0020"));
        for (quint32 id : {11u, 12u, 14u})
            bluez->tell(0, 4 | 16, id);
        ASSERT_TRUE(waitFor([this] { return std::any_of(server.shown.cbegin(), server.shown.cend(), [](const QVariantList& s) { return s.value(3).toString() == QLatin1String("Ama"); }); }));
        EXPECT_FALSE(std::any_of(server.shown.cbegin(), server.shown.cend(), [](const QVariantList& s) { return s.value(3).toString() == QLatin1String("Old"); }));
        // Kofi's was not told again. It leaves once more before that is sure: the time of the first visit is not the second's.
        bluez->leaves();
        ASSERT_TRUE(is(State::Away));
        EXPECT_FALSE(waitFor([this] { return !server.closed.isEmpty(); }, PhoneAlerts::kReturnMs + 500));
        comes(QStringLiteral("service0030"));
        bluez->tell(0, 4 | 16, 12);
        ASSERT_TRUE(is(State::Live));
        EXPECT_TRUE(waitFor([this] { return server.closed.contains(2u); }, PhoneAlerts::kReturnMs + 2000));
        EXPECT_FALSE(server.closed.contains(1u));
    }

    // The phone's owner has not allowed it yet: silence, or a refusal. It is tried again.
    TEST_F(OnBluetooth, IsTriedAgainUntilThePhoneAllowsIt) {
        bluez->paired  = true;
        bluez->refuses = true;
        start();
        phones->invite(true);
        phones->setAllowed(bluez->kAddress, true);
        bluez->comes();
        ASSERT_TRUE(is(State::Waiting));
        bluez->refuses = false;
        ASSERT_TRUE(waitFor([this] { return bluez->listens(); }, AlertSession::kFirstRetryMs + 2000));
        const int before = bluez->acquired;
        ASSERT_TRUE(waitFor([&] { return bluez->acquired >= before + 2 && bluez->listens(); }, 2 * AlertSession::kFirstRetryMs + 2000)); // silent: opened again
        QCoreApplication::processEvents(QEventLoop::AllEvents, 50);
        bluez->news[1] = {"net.x.Chat", "Ewa", "Bonjour", at(0), "", ""};
        bluez->tell(0, 0, 1);
        EXPECT_TRUE(shown(1));
        EXPECT_TRUE(is(State::Live));
    }

    // A phone that never answers holds nothing up for ever.
    TEST_F(OnBluetooth, AnAnswerThatDoesNotComeIsGivenUp) {
        added();
        bluez->mute    = true;
        bluez->news[1] = {"net.x.Chat", "Ewa", "Perdu", at(0), "", ""};
        bluez->tell(0, 0, 1);
        ASSERT_TRUE(waitFor([this] { return !bluez->written.isEmpty(); }));
        bluez->mute    = false;
        bluez->news[2] = {"net.x.Chat", "Ewa", "Arrive", at(0), "", ""};
        bluez->tell(0, 0, 2);
        ASSERT_TRUE(waitFor([this] { return server.shown.size() == 1; }, AlertSession::kAnswerMs + 2000));
        EXPECT_EQ(server.text(0, 4), QStringLiteral("Arrive"));
    }

    // Switched off here: what it showed goes, the channels close and nothing is announced.
    TEST_F(OnBluetooth, SwitchedOffNothingStays) {
        added();
        bluez->news[1] = {"net.x.Chat", "Ewa", "Bonjour", at(0), "", ""};
        bluez->tell(0, 0, 1);
        ASSERT_TRUE(shown(1));
        EXPECT_EQ(phones->setAllowed(QStringLiteral("00:00:00:00:00:00"), true), QStringLiteral("unknown"));
        EXPECT_EQ(phones->setAllowed(bluez->kAddress, false), QString());
        EXPECT_TRUE(waitFor([this] { return server.closed == QList<uint>{1} && bluez->announced.isEmpty(); }));
        EXPECT_TRUE(Grants(m_dir.path()).alerts().isEmpty());
        EXPECT_TRUE(is(State::Away));
    }

    // Many at once: all read, the new ones before what was there; and bluetoothd that stops takes all of it along.
    TEST_F(OnBluetooth, ManyAtOnceThenBluetoothStops) {
        added();
        for (quint32 id = 1; id <= 40; ++id)
            bluez->news[id] = {"net.x.Chat", "N" + QByteArray::number(id), "x", at(0), "", ""};
        for (quint32 id = 1; id <= 39; ++id)
            bluez->tell(0, 4, id);
        bluez->tell(0, 0, 40);
        ASSERT_TRUE(waitFor([this] { return server.shown.size() == 40; }, 8000));
        const auto place = std::find_if(server.shown.cbegin(), server.shown.cend(), [](const QVariantList& s) { return s.value(3).toString() == QLatin1String("N40"); }) - server.shown.cbegin();
        EXPECT_LT(place, 39);
        ASSERT_TRUE(m_theirs->unregisterService(QStringLiteral("org.bluez")));
        EXPECT_TRUE(waitFor([this] { return phones->phones().isEmpty() && !phones->available(); }));
    }

    // Refused or released by bluetoothd, the announcement is asked again later, not at once.
    TEST_F(OnBluetooth, AnAnnouncementThatIsRefusedWaits) {
        bluez->refusesAdvertisement = true;
        start();
        phones->invite(true);
        ASSERT_TRUE(waitFor([this] { return !bluez->advertiser.isEmpty(); }));
        bluez->advertiser.clear();
        EXPECT_FALSE(waitFor([this] { return !bluez->advertiser.isEmpty(); }, 500));
        EXPECT_TRUE(phones->inviting());
    }

} // namespace
