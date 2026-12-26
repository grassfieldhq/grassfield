#pragma once

// A pretend bluetoothd with one adapter and one phone, a pretend obexd with that phone's messages and contacts, and a pretend notification
// server, each on a private bus: what tst_alerts.cpp and tst_iphone.cpp share.

#include "Advertisement.h"
#include "AlertProtocol.h"
#include "AlertSession.h"
#include "Bluetooth.h"
#include "PhoneAlerts.h"
#include "PhoneTexts.h"

#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusPendingCallWatcher>
#include <QDBusUnixFileDescriptor>
#include <QDBusVariant>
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

namespace gf::connect::pretend {

    inline bool waitFor(const std::function<bool()>& condition, int ms = 4000) {
        QElapsedTimer clock;
        clock.start();
        while (!condition()) {
            if (clock.hasExpired(ms))
                return false;
            QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
        }
        return true;
    }

    inline QByteArray packet(int kind, int flags, int category, quint32 id) {
        QByteArray out = QByteArray(1, char(kind)) + char(flags) + char(category) + char(1) + QByteArray(4, 0);
        qToLittleEndian(id, out.data() + 4);
        return out;
    }
    inline QByteArray tuple(int attribute, const QByteArray& value) {
        QByteArray out = QByteArray(1, char(attribute)) + QByteArray(2, 0);
        qToLittleEndian<quint16>(quint16(value.size()), out.data() + 1);
        return out + value;
    }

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
            QByteArray app, title, message, date, positive, negative, subtitle = {};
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

        // Connected, and nothing of its notification service yet.
        void connects() {
            connected = true;
            changed(kPhone, QStringLiteral("org.bluez.Device1"), {{QStringLiteral("Connected"), true}});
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
            if (what == QLatin1String("Set")) {
                const QString property = asked.arguments().value(1).toString();
                const QVariant value   = asked.arguments().value(2).value<QDBusVariant>().variant();
                set.append(property + QLatin1Char(' ') + value.toString());
                bus.send(asked.createReply());
                changed(asked.path(), asked.arguments().value(0).toString(), {{property, value}});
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
        QStringList           set; // the properties that were written, "Discoverable true"
        uint                  kind = 0x6c010c; // a laptop
        QString               modalias, icon;

        const QString kAdapter = QStringLiteral("/org/bluez/hci0"), kPhone = kAdapter + QStringLiteral("/dev_AA_BB_CC_DD_EE_0F"), kAddress = QStringLiteral("AA:BB:CC:DD:EE:0F");

        QStringList uuids{alerts::kService};

        // The adapter's kind changes: by the unit that this service asks for, or by bluetoothd itself.
        void becomes(uint now) {
            kind = now;
            changed(kAdapter, QStringLiteral("org.bluez.Adapter1"), {{QStringLiteral("Class"), kind}});
        }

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
            out[QDBusObjectPath(kAdapter)] = {{QStringLiteral("org.bluez.Adapter1"), {{QStringLiteral("Powered"), true}, {QStringLiteral("Alias"), QStringLiteral("atelier")}, {QStringLiteral("Class"), kind}}},
                                              {QStringLiteral("org.bluez.LEAdvertisingManager1"), {{QStringLiteral("SupportedInstances"), uchar(4)}}}};
            out[QDBusObjectPath(kPhone)][QStringLiteral("org.bluez.Device1")] = {{QStringLiteral("Address"), kAddress}, {QStringLiteral("Alias"), QStringLiteral("Ewa’s\u202E phone")},
                                                                                {QStringLiteral("Paired"), paired}, {QStringLiteral("Connected"), connected},
                                                                                {QStringLiteral("UUIDs"), paired ? uuids : QStringList()}, {QStringLiteral("Modalias"), modalias},
                                                                                {QStringLiteral("Icon"), icon}};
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
                out = bytes.first(5) + tuple(0, n.app) + tuple(1, n.title) + tuple(2, n.subtitle) + tuple(3, n.message) + tuple(5, n.date) + tuple(6, n.positive) + tuple(7, n.negative);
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

    // obexd with the messages and contacts of one phone.
    class FakeObex : public QDBusVirtualObject {
      public:
        using Listing = QMap<QDBusObjectPath, QVariantMap>;

        explicit FakeObex(const QDBusConnection& bus) : m_bus(bus) {
            qDBusRegisterMetaType<Listing>();
            m_bus.registerVirtualObject(kRoot, this, QDBusConnection::SubPath);
        }
        ~FakeObex() override { m_bus.unregisterObject(kRoot, QDBusConnection::UnregisterTree); }
        bool starts() { return m_bus.registerService(QStringLiteral("org.bluez.obex")); }

        struct Message {
            QString who, address, text;
            int     secondsAgo = 60;
            bool    read = true, sent = false;
            QString whole = {}; // when the list gives the beginning only
            QString type  = QStringLiteral("SMS-GSM");
        };
        // A message came: obexd says its number, and the list has it (`listed`: at once).
        void came(quint64 number, const Message& message, bool listed = true) {
            if (listed)
                messages.insert(number, message);
            emitted(number);
        }

        QString introspect(const QString&) const override { return {}; }
        bool    handleMessage(const QDBusMessage& asked, const QDBusConnection& bus) override {
            const QString what = asked.member();
            const auto    failed = [&](const QString& why) { return bus.send(asked.createErrorReply(QStringLiteral("org.bluez.obex.Error.Failed"), why)); };
            if (what == QLatin1String("CreateSession")) {
                const QString target = qdbus_cast<QVariantMap>(asked.arguments().value(1)).value(QStringLiteral("Target")).toString();
                opened.append(target + QLatin1Char(' ') + asked.arguments().value(0).toString());
                if (refuses.contains(target))
                    return failed(QStringLiteral("Forbidden"));
                const QString path = kRoot + QStringLiteral("/client/session%1").arg(m_last++);
                if (target == QLatin1String("map")) {
                    m_session = path;
                    folder.clear();
                }
                return bus.send(asked.createReply(QVariant::fromValue(QDBusObjectPath(path))));
            }
            if (what == QLatin1String("RemoveSession")) {
                closed.append(asked.arguments().value(0).value<QDBusObjectPath>().path());
                return bus.send(asked.createReply());
            }
            if (what == QLatin1String("SetFolder")) {
                folder = asked.arguments().value(0).toString();
                return lost ? failed(QStringLiteral("Not Found")) : bus.send(asked.createReply());
            }
            // obexd hands the name of the folder to the phone as it is: one in the folder that the session is in, never a path.
            if ((what == QLatin1String("ListMessages") && !here(asked.arguments().value(0))) || (what == QLatin1String("PushMessage") && !here(asked.arguments().value(1))))
                return failed(QStringLiteral("Not Found"));
            if (what == QLatin1String("ListMessages")) {
                const bool sent = asked.arguments().value(0).toString() == QLatin1String("sent");
                Listing    out;
                if (!sent)
                    filters.append(qdbus_cast<QVariantMap>(asked.arguments().value(1)));
                for (auto it = messages.cbegin(); it != messages.cend(); ++it) {
                    if (it->sent != sent)
                        continue;
                    emitted(it.key());
                    const QString     subject = it->whole.isEmpty() ? it->text : it->whole.left(255);
                    const QString     at      = QDateTime::currentDateTime().addSecs(-it->secondsAgo).toString(QStringLiteral("yyyyMMdd'T'HHmmss"));
                    out[QDBusObjectPath(place(it.key()))] = {{QStringLiteral("Type"), it->type.toLower()}, {QStringLiteral("Subject"), subject}, {QStringLiteral("Timestamp"), at},
                                                             {sent ? QStringLiteral("Recipient") : QStringLiteral("Sender"), it->who},
                                                             {sent ? QStringLiteral("RecipientAddress") : QStringLiteral("SenderAddress"), it->address}, {QStringLiteral("Read"), it->read}};
                }
                return bus.send(asked.createReply(QVariant::fromValue(out)));
            }
            if (what == QLatin1String("Set")) {
                marked.append(asked.path().section(QLatin1Char('/'), -1));
                return bus.send(asked.createReply());
            }
            if (what == QLatin1String("Select"))
                return bus.send(asked.createReply());
            if (what == QLatin1String("PushMessage")) {
                QFile file(asked.arguments().value(0).toString());
                letters.append(file.open(QIODevice::ReadOnly) ? file.readAll() : QByteArray());
                folders.append(asked.arguments().value(1).toString());
                files.append(file.fileName());
                return transfer(asked, bus);
            }
            if (what == QLatin1String("PullAll")) {
                write(asked, book);
                return transfer(asked, bus);
            }
            if (what == QLatin1String("Get")) {
                const quint64 number = asked.path().section(QStringLiteral("/message"), -1).toULongLong();
                write(asked, mail::letterTo(QStringLiteral("+331"), messages.value(number).whole));
                return transfer(asked, bus);
            }
            return false;
        }

        QMap<quint64, Message> messages;
        QByteArray             book;
        QStringList            refuses, opened, closed, marked, folders, files;
        QList<QByteArray>      letters;
        QList<QVariantMap>     filters;
        QString                end = QStringLiteral("complete"); // of the next transfers; "" for none
        QString                kRoot = QStringLiteral("/org/bluez/obex");
        QString                folder; // the session is in
        bool                   lost = false; // the phone has no such folder

      private:
        bool    here(const QVariant& name) const { return folder == QLatin1String("telecom/msg") && QStringList{QStringLiteral("inbox"), QStringLiteral("sent"), QStringLiteral("outbox")}.contains(name.toString()); }
        QString place(quint64 number) const { return m_session + QStringLiteral("/message%1").arg(number); }
        void    emitted(quint64 number) {
            QDBusMessage message = QDBusMessage::createSignal(QStringLiteral("/"), QStringLiteral("org.freedesktop.DBus.ObjectManager"), QStringLiteral("InterfacesAdded"));
            message.setArguments({QVariant::fromValue(QDBusObjectPath(place(number))), QVariant::fromValue(FakeBluez::Interfaces{{QStringLiteral("org.bluez.obex.Message1"), {}}})});
            m_bus.send(message);
        }
        void write(const QDBusMessage& asked, const QByteArray& bytes) {
            QFile file(asked.arguments().value(0).toString());
            files.append(file.fileName());
            if (file.open(QIODevice::WriteOnly))
                file.write(bytes);
        }
        bool transfer(const QDBusMessage& asked, const QDBusConnection& bus) {
            const QString path = asked.path().section(QStringLiteral("/message"), 0, 0) + QStringLiteral("/transfer%1").arg(m_last++);
            QDBusMessage  reply = asked.createReply();
            reply.setArguments({QVariant::fromValue(QDBusObjectPath(path)), QVariantMap{{QStringLiteral("Status"), QStringLiteral("queued")}}});
            bus.send(reply);
            if (!end.isEmpty()) {
                QDBusMessage message = QDBusMessage::createSignal(path, QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("PropertiesChanged"));
                message.setArguments({QStringLiteral("org.bluez.obex.Transfer1"), QVariantMap{{QStringLiteral("Status"), end}}, QStringList()});
                m_bus.send(message);
            }
            return true;
        }

        QDBusConnection m_bus;
        QString         m_session;
        int             m_last = 0;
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
            obex  = std::make_unique<FakeObex>(QDBusConnection::connectToBus(address, QStringLiteral("alerts-obex")));
            ASSERT_TRUE(m_theirs->registerService(QStringLiteral("org.bluez")));
            ASSERT_TRUE(m_theirs->registerVirtualObject(QStringLiteral("/org/freedesktop/Notifications"), &server));
            ASSERT_TRUE(m_theirs->registerService(QStringLiteral("org.freedesktop.Notifications")));
        }
        void start() {
            notices    = std::make_unique<Notices>(*m_ours, [this](const QStringList& argv) { launched.append(argv.join(QLatin1Char(' '))); });
            grants     = std::make_unique<Grants>(m_dir.path());
            activities = std::make_unique<Activities>();
            telephony  = std::make_unique<Telephony>(*m_ours);
            bluetooth  = std::make_unique<Bluetooth>(*m_ours);
            media      = std::make_unique<MediaPause>(*m_ours);
            calls      = std::make_unique<Calls>(*telephony, *activities, *notices, *grants, *bluetooth, *media);
            texts      = std::make_unique<PhoneTexts>(*bluetooth, *grants, *m_ours, m_dir.path() + QStringLiteral("/letters"),
                                                 [this](const QString& unit, const QString& verb) { units.append(verb + QLatin1Char(' ') + unit); });
            phones     = std::make_unique<PhoneAlerts>(*bluetooth, *calls, *notices, *grants, *texts);
            bluetooth->start();
            ASSERT_TRUE(waitFor([this] { return phones->available(); }));
        }
        void TearDown() override {
            phones.reset();
            texts.reset();
            calls.reset();
            media.reset();
            bluetooth.reset();
            telephony.reset();
            notices.reset();
            bluez.reset();
            obex.reset();
            for (const char* name : {"alerts-theirs", "alerts-ours", "alerts-obex"})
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
        std::unique_ptr<FakeObex>      obex;
        QStringList                    launched;
        QStringList                    units; // what systemd was asked, "StartUnit grassfield-connect-messages.service"
        std::unique_ptr<Notices>       notices;
        std::unique_ptr<Grants>        grants;
        std::unique_ptr<Activities>    activities;
        std::unique_ptr<Telephony>     telephony;
        std::unique_ptr<Bluetooth>     bluetooth;
        std::unique_ptr<MediaPause>    media;
        std::unique_ptr<Calls>         calls;
        std::unique_ptr<PhoneTexts>    texts;
        std::unique_ptr<PhoneAlerts>   phones;
    };

} // namespace gf::connect::pretend
