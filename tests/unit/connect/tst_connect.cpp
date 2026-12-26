// Unit tests of grassfield-connect (bridges/connect/src): the permission policy, the engine's files, another machine's text, the
// addresses, what a click may open, and the service against a fake engine on a private bus (skipped without a dbus-daemon).
// The real engine with a pretend phone is tests/integration/connect_engine.sh.

#include "Service.h"

#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusError>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusVariant>
#include <QDBusVirtualObject>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMetaMethod>
#include <QProcess>
#include <QTemporaryDir>
#include <QXmlStreamReader>

#include <gtest/gtest.h>

using namespace gf::connect;

namespace {

    const QString kPhone  = QStringLiteral("0123456789abcdef0123456789abcdef");
    const QString kLaptop = QStringLiteral("fedcba9876543210fedcba9876543210");

    // The plugins of KDE Connect 26.12.0, each with a decision here. A new one in the package is closed until it is added
    // (tests/integration/connect_engine.sh compares this list with the installed engine).
    const QStringList kKnownPlugins = [] {
        QStringList all = alwaysOpen() + reviewedClosed();
        for (const Permission& p : permissions())
            all += p.plugins;
        return all;
    }();

    void writeFile(const QString& path, const QByteArray& content) {
        ASSERT_TRUE(QDir().mkpath(QFileInfo(path).path()));
        QFile file(path);
        ASSERT_TRUE(file.open(QIODevice::WriteOnly));
        file.write(content);
    }

    bool waitFor(const std::function<bool()>& condition, int ms = 4000) {
        QElapsedTimer clock;
        clock.start();
        while (!condition()) {
            if (clock.elapsed() > ms)
                return false;
            QCoreApplication::processEvents(QEventLoop::AllEvents | QEventLoop::WaitForMoreEvents, 20);
        }
        return true;
    }

    // ---- policy ------------------------------------------------------------------------------------------------------------

    TEST(Policy, EveryPluginHasOneDecision) {
        EXPECT_EQ(kKnownPlugins.size(), 31);
        EXPECT_EQ(QSet<QString>(kKnownPlugins.cbegin(), kKnownPlugins.cend()).size(), 31);
    }

    TEST(Policy, ANewDeviceStartsFromTheDefaults) {
        const PluginStates states = policyFor({}, kKnownPlugins);
        QStringList        open;
        for (auto it = states.cbegin(); it != states.cend(); ++it) {
            if (it.value())
                open.append(it.key());
        }
        EXPECT_EQ(open, (QStringList{QStringLiteral("kdeconnect_battery"), QStringLiteral("kdeconnect_findmyphone"), QStringLiteral("kdeconnect_mpriscontrol"),
                                     QStringLiteral("kdeconnect_mprisremote"), QStringLiteral("kdeconnect_notifications"), QStringLiteral("kdeconnect_share")}));
        EXPECT_EQ(states.size(), 31);
    }

    TEST(Policy, KeepsAChoiceAndClosesTheRest) {
        const PluginStates states = policyFor({{QStringLiteral("kdeconnect_share"), false},
                                               {QStringLiteral("kdeconnect_systemvolume"), true},
                                               {QStringLiteral("kdeconnect_mousepad"), true},
                                               {QStringLiteral("kdeconnect_runcommand"), true},
                                               {QStringLiteral("kdeconnect_battery"), false}},
                                              kKnownPlugins);
        EXPECT_FALSE(states.value(QStringLiteral("kdeconnect_share")));
        EXPECT_TRUE(states.value(QStringLiteral("kdeconnect_systemvolume")));
        EXPECT_FALSE(states.value(QStringLiteral("kdeconnect_mousepad")));
        EXPECT_FALSE(states.value(QStringLiteral("kdeconnect_runcommand")));
        EXPECT_TRUE(states.value(QStringLiteral("kdeconnect_battery")));
    }

    TEST(Policy, AnUnknownPluginIsWrittenClosed) {
        const PluginStates states = policyFor({}, kKnownPlugins + QStringList{QStringLiteral("kdeconnect_somethingnew")});
        ASSERT_TRUE(states.contains(QStringLiteral("kdeconnect_somethingnew")));
        EXPECT_FALSE(states.value(QStringLiteral("kdeconnect_somethingnew")));
    }

    TEST(Policy, UsableIsWhatTheDeviceSupports) {
        EXPECT_EQ(usable({QStringLiteral("kdeconnect_mprisremote"), QStringLiteral("kdeconnect_share"), QStringLiteral("kdeconnect_mousepad")}),
                  (QStringList{QStringLiteral("files"), QStringLiteral("media")}));
        EXPECT_EQ(permission(QStringLiteral("mousepad")), nullptr);
    }

    // ---- the engine's files ---------------------------------------------------------------------------------------------------

    TEST(EngineConfig, WritesThePolicyOfThePairedDevices) {
        const QTemporaryDir dir;
        const QString       base = dir.path() + QStringLiteral("/kdeconnect");
        writeFile(base + QStringLiteral("/trusted_devices"), ("[" + kPhone + "]\ncertificate=x\nname=Phone\n\n[../../etc]\nname=evil\n").toUtf8());
        writeFile(base + QLatin1Char('/') + kPhone + QStringLiteral("/config"),
                  "[Plugins]\nkdeconnect_mousepadEnabled=true\nkdeconnect_systemvolumeEnabled=true\n\n[Other]\nkdeconnect_shareEnabled=false\n");
        writeFile(dir.path() + QStringLiteral("/plugins/kdeconnect_somethingnew.so"), "");
        writeFile(dir.path() + QStringLiteral("/plugins/kdeconnect_share.so"), "");

        const EngineConfig config(dir.path(), dir.path() + QStringLiteral("/plugins"));
        EXPECT_EQ(config.pairedDevices(), QStringList{kPhone});
        EXPECT_EQ(config.installedPlugins(), (QStringList{QStringLiteral("kdeconnect_share"), QStringLiteral("kdeconnect_somethingnew")}));
        ASSERT_TRUE(config.applyPolicy(kPhone));
        const PluginStates now = config.recorded(kPhone);
        EXPECT_FALSE(now.value(QStringLiteral("kdeconnect_mousepad"), true));
        EXPECT_FALSE(now.value(QStringLiteral("kdeconnect_somethingnew"), true));
        EXPECT_TRUE(now.value(QStringLiteral("kdeconnect_systemvolume")));
        EXPECT_TRUE(now.value(QStringLiteral("kdeconnect_share"))); // the other group's key is not a choice

        QFile file(base + QLatin1Char('/') + kPhone + QStringLiteral("/config"));
        ASSERT_TRUE(file.open(QIODevice::ReadOnly));
        const QByteArray text = file.readAll();
        EXPECT_TRUE(text.contains("[Other]\nkdeconnect_shareEnabled=false")); // the rest of the file is kept
    }

    TEST(EngineConfig, RefusesAnIdThatIsNotOne) {
        const QTemporaryDir dir;
        const EngineConfig  config(dir.path(), dir.path());
        for (const QString& id : {QString(), QStringLiteral("../../../etc/passwd"), kPhone.left(31), kPhone + QStringLiteral("1234567"), kPhone.left(31) + QLatin1Char('/'),
                                  kPhone + QLatin1Char('\n')}) {
            EXPECT_FALSE(isDeviceId(id)) << id.toStdString();
            EXPECT_FALSE(config.applyPolicy(id));
        }
        EXPECT_TRUE(QDir(dir.path()).isEmpty());
        EXPECT_TRUE(isDeviceId(QStringLiteral("_a1b2c3d4_e5f6_7890_abcd_ef0123456789_")));
    }

    TEST(EngineConfig, SaysWhenItCannotWrite) {
        const QTemporaryDir dir;
        writeFile(dir.path() + QStringLiteral("/kdeconnect/") + kPhone, "a file where the folder goes");
        EXPECT_FALSE(EngineConfig(dir.path(), dir.path()).applyPolicy(kPhone));
    }

    // ---- another machine's text -------------------------------------------------------------------------------------------------

    TEST(Device, TextIsOneCleanLine) {
        EXPECT_EQ(cleanText(QStringLiteral("  Ama's\n\tphone  "), 64), QStringLiteral("Ama's phone"));
        EXPECT_EQ(cleanText(QStringLiteral("abc\u202Etxt.exe\u2069\u200B"), 64), QStringLiteral("abctxt.exe"));
        EXPECT_EQ(cleanText(QString(500, QLatin1Char('a')), 10), QString(9, QLatin1Char('a')) + QChar(0x2026));
        EXPECT_EQ(cleanText(QStringLiteral("😀😀😀😀"), 4), QStringLiteral("😀…"));
        EXPECT_EQ(cleanText(QString(QChar(0xD800)), 4), QString(QChar(QChar::ReplacementCharacter)));
        EXPECT_EQ(codeOf(QStringLiteral("D8A69204")), QStringLiteral("D8A69204"));
        EXPECT_EQ(codeOf(QStringLiteral("Pairing is not in progress")), QString());
        EXPECT_EQ(kindOf(QStringLiteral("phone")), QStringLiteral("phone"));
        EXPECT_EQ(kindOf(QStringLiteral("<b>")), QStringLiteral("other"));
    }

    TEST(Address, AnAddressOrAHostName) {
        for (const char* good : {"192.168.1.20", "fd00::12", "ama-laptop", "ama-laptop.local", "100.64.0.7"})
            EXPECT_TRUE(isAddress(QLatin1String(good))) << good;
        for (const char* bad : {"", " ", "192.168.1", "192.168.1.300", "127.0.0.1", "::1", "0.0.0.0", "255.255.255.255", "224.0.0.1", "http://ama", "ama:1716", "a b", "-ama", "ama_x,y", "fe80::1%eth0"})
            EXPECT_FALSE(isAddress(QLatin1String(bad))) << bad;
    }

    TEST(Notices, OpensDocumentsNotPrograms) {
        const QTemporaryDir dir;
        const auto          at = [&dir](const char* name) { return dir.path() + QLatin1Char('/') + QLatin1String(name); };
        writeFile(at("notes.txt"), "hello");
        writeFile(at("photo.png"), QByteArray::fromHex("89504e470d0a1a0a0000000d49484452"));
        writeFile(at("run.sh"), "#!/bin/sh\necho\n");
        writeFile(at("fake.png"), "#!/bin/sh\necho\n");
        writeFile(at("app.desktop"), "[Desktop Entry]\nType=Application\nExec=true\n");
        writeFile(at("setup.exe"), "MZ");
        writeFile(at("page.html"), "<html><script></script></html>");
        writeFile(at("tool.txt"), "hello");
        QFile::setPermissions(at("tool.txt"), QFile::ReadOwner | QFile::ExeOwner);
        QFile::link(at("notes.txt"), at("link.txt"));
        EXPECT_TRUE(opensSafely(at("notes.txt")));
        EXPECT_TRUE(opensSafely(at("photo.png")));
        for (const char* no : {"run.sh", "fake.png", "app.desktop", "setup.exe", "page.html", "tool.txt", "link.txt", "missing.txt"})
            EXPECT_FALSE(opensSafely(at(no))) << no;
    }

    TEST(Service, TheXmlIsWhatIsServed) {
        QFile xml(QStringLiteral(GRASSFIELD_CONNECT_DBUS_XML));
        ASSERT_TRUE(xml.open(QIODevice::ReadOnly));
        QStringList      declared, served;
        QXmlStreamReader reader(&xml);
        QString          line;
        while (!reader.atEnd()) {
            reader.readNext();
            const QString name = reader.attributes().value(QStringLiteral("name")).toString();
            const bool    member = reader.name() == QLatin1String("method") || reader.name() == QLatin1String("signal");
            if (reader.isStartElement() && member)
                line = name + QLatin1Char('(');
            else if (reader.isStartElement() && reader.name() == QLatin1String("arg") && reader.attributes().value(QStringLiteral("direction")) == QLatin1String("in"))
                line += reader.attributes().value(QStringLiteral("type"));
            else if (reader.isEndElement() && member)
                declared.append(line + QLatin1Char(')'));
        }
        ASSERT_FALSE(reader.hasError());
        const QMetaObject& meta = Service::staticMetaObject;
        for (int i = meta.methodOffset(); i < meta.methodCount(); ++i) {
            const QMetaMethod method = meta.method(i);
            if (!(method.attributes() & QMetaMethod::Scriptable))
                continue;
            QString text = QString::fromLatin1(method.name()) + QLatin1Char('(');
            for (int p = 0; p < method.parameterCount(); ++p)
                text += QLatin1String(QDBusMetaType::typeToSignature(method.parameterMetaType(p)));
            served.append(text + QLatin1Char(')'));
        }
        declared.sort();
        served.sort();
        EXPECT_EQ(declared, served);
    }

    // ---- the service against a fake engine -----------------------------------------------------------------------------------------

    // What the engine does on the bus, for the calls Connect makes: one file per device, the states and the signals.
    class FakeEngine : public QDBusVirtualObject {
      public:
        struct Peer {
            QString name = QStringLiteral("Ama's phone"), type = QStringLiteral("phone");
            int     state     = 0;
            bool    reachable = true;
        };

        FakeEngine(const QDBusConnection& bus, const QString& folder) : m_bus(bus), m_folder(folder) {}

        QString introspect(const QString&) const override { return {}; }

        bool handleMessage(const QDBusMessage& call, const QDBusConnection& bus) override {
            const QVariantList args = call.arguments();
            const QString      path = call.path(), id = path.section(QLatin1Char('/'), 4, 4);
            calls.append(path.section(QLatin1Char('/'), 3) + QLatin1Char(' ') + call.member() + (args.isEmpty() ? QString() : QLatin1Char(' ') + args.value(0).toString()));
            if (refuse.contains(call.member()))
                return bus.send(call.createErrorReply(QDBusError::Failed, QStringLiteral("no")));
            if (call.member() == QLatin1String("devices"))
                return bus.send(call.createReply(QStringList(peers.keys())));
            if (call.member() == QLatin1String("announcedName"))
                return bus.send(call.createReply(QStringLiteral("ama-laptop")));
            if (path == QLatin1String("/modules/kdeconnect") && call.member() == QLatin1String("Get"))
                return bus.send(call.createReply(QVariant::fromValue(QDBusVariant(addresses))));
            if (path == QLatin1String("/modules/kdeconnect") && call.member() == QLatin1String("Set")) {
                addresses = args.value(2).value<QDBusVariant>().variant().toStringList();
                return bus.send(call.createReply());
            }
            if (path == QLatin1String("/modules/kdeconnect"))
                return bus.send(call.createReply());
            if (leaves.remove(id))
                peers.remove(id);
            if (!peers.contains(id) || hidden.contains(id))
                return bus.send(call.createErrorReply(QDBusError::UnknownObject, QStringLiteral("no such object")));
            Peer& peer = peers[id];
            if (call.member() == QLatin1String("GetAll") && path.endsWith(QLatin1String("/battery")))
                return bus.send(call.createReply(QVariantMap{{QStringLiteral("charge"), 64}, {QStringLiteral("isCharging"), true}}));
            if (call.member() == QLatin1String("GetAll"))
                return bus.send(call.createReply(QVariantMap{{QStringLiteral("name"), peer.name},
                                                             {QStringLiteral("type"), peer.type},
                                                             {QStringLiteral("isReachable"), peer.reachable},
                                                             {QStringLiteral("pairState"), peer.state},
                                                             {QStringLiteral("verificationKey"), peer.state == 1 || peer.state == 2 ? QStringLiteral("D8A69204") : QStringLiteral("no")},
                                                             {QStringLiteral("supportedPlugins"), kKnownPlugins}}));
            if (call.member() == QLatin1String("setPluginEnabled")) {
                states[id][args.value(0).toString()] = args.value(1).toBool();
                if (!forgets)
                    save(id);
                return bus.send(call.createReply());
            }
            bus.send(call.createReply());
            if (call.member() == QLatin1String("requestPairing"))
                move(id, 1);
            else if (call.member() == QLatin1String("acceptPairing"))
                move(id, 3);
            else if (call.member() == QLatin1String("cancelPairing") || call.member() == QLatin1String("unpair"))
                move(id, 0);
            return true;
        }

        void move(const QString& id, int state) {
            peers[id].state = state;
            say(id, QStringLiteral("org.kde.kdeconnect.device"), QStringLiteral("pairStateChanged"), {state});
        }

        void say(const QString& id, const QString& interface, const QString& name, const QVariantList& arguments, const QString& plugin = {}) {
            QDBusMessage signal = QDBusMessage::createSignal(QStringLiteral("/modules/kdeconnect/devices/") + id + plugin, interface, name);
            signal.setArguments(arguments);
            m_bus.send(signal);
        }

        // The calls that reached a device's own object, in order, without the reads.
        QStringList acts() const {
            QStringList out = calls;
            out.removeIf([](const QString& c) { return !c.startsWith(QLatin1String("devices/")) || c.contains(QLatin1String(" GetAll")); });
            return out;
        }

        QMap<QString, Peer>         peers;
        QMap<QString, PluginStates> states;
        QSet<QString>               hidden, refuse, leaves; // leaves: gone when it is asked about
        QStringList                 calls, addresses;
        bool                        forgets = false; // answers, and writes nothing

      private:
        void save(const QString& id) {
            QByteArray text = "[Plugins]\n";
            for (auto it = states[id].cbegin(); it != states[id].cend(); ++it)
                text += it.key().toUtf8() + "Enabled=" + (it.value() ? "true" : "false") + "\n";
            writeFile(m_folder + QStringLiteral("/kdeconnect/") + id + QStringLiteral("/config"), text);
        }

        QDBusConnection m_bus;
        QString         m_folder;
    };

    // The notification server's two calls.
    class FakeNotices : public QDBusVirtualObject {
      public:
        QString introspect(const QString&) const override { return {}; }
        bool    handleMessage(const QDBusMessage& call, const QDBusConnection& bus) override {
            if (call.member() == QLatin1String("Notify")) {
                shown.append(call.arguments());
                return bus.send(call.createReply(uint(shown.size())));
            }
            closed.append(call.arguments().value(0).toUInt());
            return bus.send(call.createReply());
        }
        QList<QVariantList> shown;
        QList<uint>         closed;
    };

    class OnABus : public ::testing::Test {
      protected:
        void SetUp() override {
            m_daemon.start(QStringLiteral("dbus-daemon"), {QStringLiteral("--session"), QStringLiteral("--nofork"), QStringLiteral("--nopidfile"), QStringLiteral("--print-address=1"),
                                                           QStringLiteral("--address=unix:path=") + m_dir.path() + QStringLiteral("/bus")});
            if (!m_daemon.waitForStarted(2000) || !m_daemon.waitForReadyRead(3000))
                GTEST_SKIP() << "no private dbus-daemon here";
            m_address = QString::fromUtf8(m_daemon.readLine()).trimmed();
            m_engineBus.emplace(QDBusConnection::connectToBus(m_address, QStringLiteral("engine")));
            m_connectBus.emplace(QDBusConnection::connectToBus(m_address, QStringLiteral("connect")));
            m_userBus.emplace(QDBusConnection::connectToBus(m_address, QStringLiteral("user")));
            ASSERT_TRUE(m_engineBus->isConnected() && m_connectBus->isConnected() && m_userBus->isConnected());
            engine = std::make_unique<FakeEngine>(*m_engineBus, m_dir.path());
            engine->peers.insert(kPhone, {});
            ASSERT_TRUE(m_engineBus->registerVirtualObject(QStringLiteral("/modules/kdeconnect"), engine.get(), QDBusConnection::SubPath));
            ASSERT_TRUE(m_engineBus->registerVirtualObject(QStringLiteral("/org/freedesktop/Notifications"), &server));
            ASSERT_TRUE(m_engineBus->registerService(QStringLiteral("org.freedesktop.Notifications")));
        }

        void TearDown() override {
            service.reset();
            client.reset();
            notices.reset();
            for (const char* name : {"engine", "connect", "user"})
                QDBusConnection::disconnectFromBus(QLatin1String(name));
            if (m_daemon.state() == QProcess::Running) {
                m_daemon.terminate();
                m_daemon.waitForFinished(2000);
            }
        }

        // The service as main.cpp makes it. `running`: the engine is there already.
        void start(bool running = true) {
            if (running)
                engineArrives();
            notices = std::make_unique<Notices>(*m_connectBus, [this](const QStringList& argv) { launched.append(argv); });
            client  = std::make_unique<Engine>(*m_connectBus, EngineConfig(m_dir.path(), m_dir.path()));
            service = std::make_unique<Service>(*client, *notices);
            ASSERT_TRUE(m_connectBus->registerObject(QLatin1String(kConnectPath), service.get(), QDBusConnection::ExportScriptableSlots | QDBusConnection::ExportScriptableSignals));
            ASSERT_TRUE(m_connectBus->registerService(QLatin1String(kConnectService)));
            client->start();
        }

        void engineArrives() { ASSERT_TRUE(m_engineBus->registerService(QStringLiteral("org.kde.kdeconnect"))); }

        // A call from Settings: "" or the error's name.
        QString call(const QString& method, const QVariantList& arguments = {}, QVariant* answer = nullptr) {
            QDBusMessage message = QDBusMessage::createMethodCall(QLatin1String(kConnectService), QLatin1String(kConnectPath), QLatin1String(kConnectService), method);
            message.setArguments(arguments);
            const QDBusPendingCall pending = m_userBus->asyncCall(message);
            if (!waitFor([&pending] { return pending.isFinished(); }))
                return QStringLiteral("no answer");
            if (answer)
                *answer = pending.reply().arguments().value(0);
            return pending.reply().type() == QDBusMessage::ErrorMessage ? pending.reply().errorName().section(QLatin1Char('.'), -1) : QString();
        }

        QJsonObject state() {
            QVariant text;
            EXPECT_EQ(call(QStringLiteral("State"), {}, &text), QString());
            return QJsonDocument::fromJson(text.toString().toUtf8()).object();
        }
        QJsonObject shown(const QString& id = kPhone) {
            for (const QJsonValue& device : state().value(QLatin1String("devices")).toArray()) {
                if (device.toObject().value(QLatin1String("id")).toString() == id)
                    return device.toObject();
            }
            return {};
        }
        bool pairing(const QString& state) {
            return waitFor([&] { return shown().value(QLatin1String("pairing")).toString() == state; });
        }

        QTemporaryDir                  m_dir;
        QProcess                       m_daemon;
        QString                        m_address;
        std::optional<QDBusConnection> m_engineBus, m_connectBus, m_userBus;
        std::unique_ptr<FakeEngine>    engine;
        FakeNotices                    server;
        std::unique_ptr<Notices>       notices;
        std::unique_ptr<Engine>        client;
        std::unique_ptr<Service>       service;
        QList<QStringList>             launched;
    };

    TEST_F(OnABus, ShowsADeviceAndPairsItWithThePolicyFirst) {
        start();
        ASSERT_TRUE(waitFor([this] { return !shown().isEmpty(); }));
        EXPECT_EQ(state().value(QLatin1String("name")).toString(), QStringLiteral("ama-laptop"));
        EXPECT_EQ(shown().value(QLatin1String("pairing")).toString(), QStringLiteral("none"));
        EXPECT_EQ(shown().value(QLatin1String("battery")).toInt(), -1);

        EXPECT_EQ(call(QStringLiteral("RequestPairing"), {kPhone}), QString());
        ASSERT_TRUE(pairing(QStringLiteral("asked")));
        EXPECT_EQ(shown().value(QLatin1String("code")).toString(), QStringLiteral("D8A69204"));
        const QStringList acts = engine->acts();
        EXPECT_EQ(acts.size(), 32);
        EXPECT_TRUE(acts.last().endsWith(QStringLiteral(" requestPairing")));
        EXPECT_EQ(engine->states.value(kPhone), policyFor({}, {}));

        engine->move(kPhone, 3);
        ASSERT_TRUE(waitFor([this] { return shown().value(QLatin1String("battery")).toInt() == 64; }));
        const QJsonObject paired = shown();
        EXPECT_EQ(paired.value(QLatin1String("pairing")).toString(), QStringLiteral("paired"));
        EXPECT_EQ(paired.value(QLatin1String("code")).toString(), QString());
        EXPECT_TRUE(paired.value(QLatin1String("charging")).toBool());
        EXPECT_EQ(paired.value(QLatin1String("allowed")).toObject(),
                  (QJsonObject{{QStringLiteral("notifications"), true}, {QStringLiteral("files"), true}, {QStringLiteral("media"), true}, {QStringLiteral("volume"), false}, {QStringLiteral("mirror"), false}}));
    }

    TEST_F(OnABus, NothingIsAskedWhenThePolicyCannotBeWritten) {
        engine->forgets = true;
        start();
        ASSERT_TRUE(waitFor([this] { return !shown().isEmpty(); }));
        EXPECT_EQ(call(QStringLiteral("RequestPairing"), {kPhone}), QStringLiteral("Failed"));
        EXPECT_FALSE(engine->acts().last().endsWith(QStringLiteral(" requestPairing")));
        EXPECT_EQ(engine->peers.value(kPhone).state, 0);
    }

    TEST_F(OnABus, ADeviceThatAsksIsAnsweredInThePaneOnly) {
        start();
        ASSERT_TRUE(waitFor([this] { return !shown().isEmpty(); }));
        engine->peers[kPhone].name = QStringLiteral("<b>Ama\u202E</b>");
        engine->move(kPhone, 2);
        ASSERT_TRUE(waitFor([this] { return !server.shown.isEmpty(); }));
        const QVariantList notice = server.shown.first();
        EXPECT_EQ(notice.value(3).toString(), QStringLiteral("“<b>Ama</b>” wants to connect"));
        EXPECT_EQ(notice.value(5).toStringList(), (QStringList{QStringLiteral("default"), QStringLiteral("Open Connect")}));
        EXPECT_EQ(engine->states.value(kPhone), policyFor({}, {})); // written before anyone answers

        QDBusMessage click = QDBusMessage::createSignal(QStringLiteral("/org/freedesktop/Notifications"), QStringLiteral("org.freedesktop.Notifications"), QStringLiteral("ActionInvoked"));
        click.setArguments({1u, QStringLiteral("default")});
        m_engineBus->send(click);
        ASSERT_TRUE(waitFor([this] { return !launched.isEmpty(); }));
        EXPECT_EQ(launched.first(), (QStringList{QStringLiteral("grassfield-settings"), QStringLiteral("--section=connect")}));
        EXPECT_EQ(engine->peers.value(kPhone).state, 2);

        EXPECT_EQ(call(QStringLiteral("AnswerPairing"), {kPhone, true}), QString());
        ASSERT_TRUE(pairing(QStringLiteral("paired")));
        EXPECT_TRUE(waitFor([this] { return server.closed == QList<uint>{1u}; }));
    }

    TEST_F(OnABus, SaysWhyAPairingEnded) {
        start();
        ASSERT_TRUE(waitFor([this] { return !shown().isEmpty(); }));
        EXPECT_EQ(call(QStringLiteral("RequestPairing"), {kPhone}), QString());
        ASSERT_TRUE(pairing(QStringLiteral("asked")));
        engine->move(kPhone, 0);
        ASSERT_TRUE(pairing(QStringLiteral("none")));
        EXPECT_EQ(shown().value(QLatin1String("failure")).toString(), QStringLiteral("refused"));

        // Cancelled here is not a failure.
        EXPECT_EQ(call(QStringLiteral("RequestPairing"), {kPhone}), QString());
        ASSERT_TRUE(pairing(QStringLiteral("asked")));
        EXPECT_EQ(call(QStringLiteral("AnswerPairing"), {kPhone, false}), QString());
        ASSERT_TRUE(pairing(QStringLiteral("none")));
        EXPECT_EQ(shown().value(QLatin1String("failure")).toString(), QString());
    }

    TEST_F(OnABus, ADevicePairedElsewhereIsClosedAtOnce) {
        start();
        ASSERT_TRUE(waitFor([this] { return !shown().isEmpty(); }));
        engine->move(kPhone, 3);
        ASSERT_TRUE(waitFor([this] { return engine->states.value(kPhone).size() == 31; }));
        EXPECT_FALSE(engine->states.value(kPhone).value(QStringLiteral("kdeconnect_mousepad"), true));
    }

    TEST_F(OnABus, ChangesAPermissionAndRefusesTheRest) {
        engine->peers[kPhone].state = 3;
        start();
        ASSERT_TRUE(waitFor([this] { return engine->states.value(kPhone).size() == 31; }));
        EXPECT_EQ(call(QStringLiteral("SetPermission"), {kPhone, QStringLiteral("media"), false}), QString());
        EXPECT_FALSE(engine->states.value(kPhone).value(QStringLiteral("kdeconnect_mpriscontrol"), true));
        EXPECT_FALSE(engine->states.value(kPhone).value(QStringLiteral("kdeconnect_mprisremote"), true));
        EXPECT_FALSE(shown().value(QLatin1String("allowed")).toObject().value(QLatin1String("media")).toBool(true));

        EXPECT_EQ(call(QStringLiteral("SetPermission"), {kPhone, QStringLiteral("mousepad"), true}), QStringLiteral("Unknown"));
        EXPECT_EQ(call(QStringLiteral("SetPermission"), {kLaptop, QStringLiteral("media"), true}), QStringLiteral("Unknown"));
        EXPECT_EQ(call(QStringLiteral("RequestPairing"), {kPhone}), QStringLiteral("Unknown"));
        EXPECT_EQ(call(QStringLiteral("AnswerPairing"), {kPhone, true}), QStringLiteral("Unknown"));
        EXPECT_EQ(call(QStringLiteral("Ring"), {kPhone}), QString());
        EXPECT_TRUE(engine->acts().last().endsWith(QStringLiteral("/findmyphone ring")));
        engine->refuse.insert(QStringLiteral("unpair"));
        EXPECT_EQ(call(QStringLiteral("Unpair"), {kPhone}), QStringLiteral("Failed"));
        engine->refuse.clear();
        EXPECT_EQ(call(QStringLiteral("Unpair"), {kPhone}), QString());
        ASSERT_TRUE(pairing(QStringLiteral("none")));
        EXPECT_EQ(call(QStringLiteral("Ring"), {kPhone}), QStringLiteral("Unknown"));
    }

    TEST_F(OnABus, KeepsThePairedDevicesWhenTheEngineGoes) {
        engine->peers[kPhone].state = 3;
        engine->peers.insert(kLaptop, {QStringLiteral("Laptop"), QStringLiteral("laptop"), 0, true});
        start(false);
        EXPECT_FALSE(state().value(QLatin1String("engine")).toBool());
        engineArrives();
        ASSERT_TRUE(waitFor([this] { return state().value(QLatin1String("devices")).toArray().size() == 2; }));
        m_engineBus->unregisterService(QStringLiteral("org.kde.kdeconnect"));
        ASSERT_TRUE(waitFor([this] { return !state().value(QLatin1String("engine")).toBool(); }));
        EXPECT_EQ(state().value(QLatin1String("devices")).toArray().size(), 1);
        EXPECT_FALSE(shown().value(QLatin1String("reachable")).toBool(true));
        EXPECT_GT(shown().value(QLatin1String("lastSeen")).toInteger(), 0);
        EXPECT_EQ(call(QStringLiteral("Ring"), {kPhone}), QStringLiteral("Unknown"));
    }

    TEST_F(OnABus, ADeviceListedButNotServedIsReported) {
        engine->hidden.insert(kPhone);
        start(false);
        int confused = 0;
        QObject::connect(client.get(), &Engine::confused, client.get(), [&confused] { ++confused; });
        engineArrives();
        EXPECT_TRUE(waitFor([&confused] { return confused > 0; }));
        EXPECT_TRUE(shown().isEmpty());
    }

    TEST_F(OnABus, ADeviceThatJustLeftIsNoReasonToRestart) {
        engine->leaves.insert(kPhone);
        start(false);
        int confused = 0, changed = 0;
        QObject::connect(client.get(), &Engine::confused, client.get(), [&confused] { ++confused; });
        QObject::connect(client.get(), &Engine::changed, client.get(), [&changed] { ++changed; });
        engineArrives();
        EXPECT_TRUE(waitFor([this] { return !engine->peers.contains(kPhone); }));
        EXPECT_FALSE(waitFor([&confused] { return confused > 0; }, 300));
        EXPECT_TRUE(shown().isEmpty());
        EXPECT_GT(changed, 0);
    }

    TEST_F(OnABus, FilesThatArriveTogetherAreOneNotice) {
        engine->peers[kPhone].state = 3;
        start();
        ASSERT_TRUE(waitFor([this] { return !shown().isEmpty(); }));
        const QString     share = QStringLiteral("org.kde.kdeconnect.device.share"), received = QStringLiteral("shareReceived"), plugin = QStringLiteral("/share");
        const QStringList files{m_dir.path() + QStringLiteral("/a <1>.txt"), m_dir.path() + QStringLiteral("/b.txt")};
        for (const QString& file : files) {
            writeFile(file, "hello");
            engine->say(kPhone, share, received, {QUrl::fromLocalFile(file).toString()}, plugin);
        }
        engine->say(kPhone, share, received, {QStringLiteral("https://example.org/")}, plugin);
        ASSERT_TRUE(waitFor([this] { return !server.shown.isEmpty(); }));
        EXPECT_EQ(server.shown.first().value(3).toString(), QStringLiteral("Received from “Ama's phone”"));
        EXPECT_EQ(server.shown.first().value(4).toString(), QStringLiteral("2 files in Downloads"));
        EXPECT_EQ(server.shown.first().value(5).toStringList(), (QStringList{QStringLiteral("show"), QStringLiteral("Show in Folder")}));

        engine->say(kPhone, share, received, {QUrl::fromLocalFile(files.first()).toString()}, plugin);
        ASSERT_TRUE(waitFor([this] { return server.shown.size() == 2; }));
        EXPECT_EQ(server.shown.at(1).value(4).toString(), QStringLiteral("a &lt;1&gt;.txt"));
        EXPECT_EQ(server.shown.at(1).value(5).toStringList().first(), QStringLiteral("open"));
        QDBusMessage click = QDBusMessage::createSignal(QStringLiteral("/org/freedesktop/Notifications"), QStringLiteral("org.freedesktop.Notifications"), QStringLiteral("ActionInvoked"));
        click.setArguments({2u, QStringLiteral("open")});
        m_engineBus->send(click);
        ASSERT_TRUE(waitFor([this] { return !launched.isEmpty(); }));
        EXPECT_EQ(launched.first(), (QStringList{QStringLiteral("xdg-open"), files.first()}));
    }

    TEST_F(OnABus, KeepsTheAddressesThePersonTyped) {
        start();
        ASSERT_TRUE(waitFor([this] { return !shown().isEmpty(); }));
        EXPECT_EQ(call(QStringLiteral("AddAddress"), {QStringLiteral("192.168.1.20")}), QString());
        EXPECT_EQ(engine->addresses, QStringList{QStringLiteral("192.168.1.20")});
        EXPECT_EQ(call(QStringLiteral("AddAddress"), {QStringLiteral("192.168.1.20")}), QString());
        EXPECT_EQ(engine->addresses.size(), 1);
        EXPECT_EQ(call(QStringLiteral("AddAddress"), {QStringLiteral("http://x")}), QStringLiteral("Invalid"));
        EXPECT_EQ(call(QStringLiteral("RemoveAddress"), {QStringLiteral("192.168.1.20")}), QString());
        EXPECT_TRUE(engine->addresses.isEmpty());
    }

    TEST_F(OnABus, AStrangersCrowdDoesNotHideWhoAsks) {
        for (int i = 0; i < 60; ++i)
            engine->peers.insert(QStringLiteral("%1").arg(i, 32, 10, QLatin1Char('0')), {QStringLiteral("AAA %1").arg(i), QStringLiteral("phone"), 0, true});
        engine->peers[kPhone].name  = QStringLiteral("zzz");
        engine->peers[kPhone].state = 2;
        start();
        ASSERT_TRUE(waitFor([this] { return state().value(QLatin1String("devices")).toArray().size() == Engine::kMaxShown; }));
        EXPECT_EQ(shown().value(QLatin1String("pairing")).toString(), QStringLiteral("asking"));
    }

} // namespace

int main(int argc, char** argv) {
    QCoreApplication app(argc, argv);
    ::testing::InitGoogleTest(&argc, argv);
    return RUN_ALL_TESTS();
}
