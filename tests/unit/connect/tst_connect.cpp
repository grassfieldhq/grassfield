// Unit tests of grassfield-connect (bridges/connect/src): the permission policy, the engine's files, another machine's text, the
// addresses, what a click may open, the socket to the shell, and the service against a fake engine on a private bus (skipped without a dbus-daemon).
// The real engine with a pretend phone is tests/integration/connect_engine.sh.

#include "DBusCast.h"
#include "PhoneNotes.h"
#include "Service.h"
#include "Shell.h"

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
#include <QEventLoop>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocalSocket>
#include <QMetaMethod>
#include <QPointF>
#include <QProcess>
#include <QSettings>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QThread>
#include <QXmlStreamReader>

#include <csignal>
#include <functional>
#include <limits>
#include <gtest/gtest.h>
#include <sys/resource.h>
#include <utility>

using namespace gf::connect;

namespace gf::connect {
    QDBusArgument& operator<<(QDBusArgument& out, const TextPart& part) {
        out.beginStructure();
        out << part.part << part.mime << part.thumbnail << part.file;
        out.endStructure();
        return out;
    }
    const QDBusArgument& operator>>(const QDBusArgument& in, TextPart&) { return in; }
}

namespace {

    const QString kPhone  = QStringLiteral("0123456789abcdef0123456789abcdef");
    const QString kCode   = QStringLiteral("D8A69204"); // what the engine shows for each device here
    const QString kLaptop = QStringLiteral("fedcba9876543210fedcba9876543210");

    // The 31 plugins of KDE Connect 26.12.0 and our two (bridges/connect/marker), each with a decision here. A new one in the package is closed until it is added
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
        EXPECT_EQ(kKnownPlugins.size(), 33);
        EXPECT_EQ(QSet<QString>(kKnownPlugins.cbegin(), kKnownPlugins.cend()).size(), 33);
    }

    TEST(Policy, ANewDeviceStartsFromTheDefaults) {
        const PluginStates states = policyFor({}, kKnownPlugins);
        QStringList        open;
        for (auto it = states.cbegin(); it != states.cend(); ++it) {
            if (it.value())
                open.append(it.key());
        }
        EXPECT_EQ(open, (QStringList{QStringLiteral("kdeconnect_battery"), QStringLiteral("kdeconnect_findmyphone"), QStringLiteral("kdeconnect_mpriscontrol"),
                                     QStringLiteral("kdeconnect_mprisremote"), QStringLiteral("kdeconnect_notifications"), QStringLiteral("kdeconnect_sftp"),
                                     QStringLiteral("kdeconnect_telephony")}));
        EXPECT_EQ(states.size(), 33);
        // On at pairing, and open only while the session is unlocked: written closed like the others of its kind (Grants).
        EXPECT_TRUE(permission(QStringLiteral("files"))->atPairing && permission(QStringLiteral("files"))->kept);
        const PluginStates closed = closedPolicy(kKnownPlugins);
        EXPECT_EQ(closed.keys(), states.keys());
        EXPECT_FALSE(closed.values().contains(true));
    }

    TEST(Policy, KeepsAChoiceAndClosesTheRest) {
        const PluginStates states = policyFor({{QStringLiteral("kdeconnect_share"), true},
                                               {QStringLiteral("kdeconnect_sftp"), false},
                                               {QStringLiteral("kdeconnect_systemvolume"), true},
                                               {QStringLiteral("kdeconnect_mousepad"), true},
                                               {QStringLiteral("kdeconnect_runcommand"), true},
                                               {QStringLiteral("kdeconnect_battery"), false}},
                                              kKnownPlugins);
        EXPECT_FALSE(states.value(QStringLiteral("kdeconnect_share"))); // opened again once the session is unlocked
        EXPECT_FALSE(states.value(QStringLiteral("kdeconnect_sftp")));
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
                  (QStringList{QStringLiteral("files"), QStringLiteral("media"), QStringLiteral("control")}));
        // A phone takes a pointer and never gives it back: only a device that says when it does is offered ours.
        EXPECT_FALSE(usable({QStringLiteral("kdeconnect_shareinputdevices")}).contains(QStringLiteral("input")));
        EXPECT_TRUE(usable({QStringLiteral("kdeconnect_shareinputdevices"), kPointerPlugin}).contains(QStringLiteral("input")));
        // Nothing moves the pointer when the engine starts, whatever its file says.
        for (const char* plugin : {"kdeconnect_mousepad", "kdeconnect_shareinputdevicesremote", "kdeconnect_shareinputdevices"})
            EXPECT_FALSE(policyFor({{QLatin1String(plugin), true}}, kKnownPlugins).value(QLatin1String(plugin), true));
        // The clipboard is never open when the engine starts, whatever the engine's file says.
        EXPECT_FALSE(policyFor({{QStringLiteral("kdeconnect_clipboard"), true}}, kKnownPlugins).value(QStringLiteral("kdeconnect_clipboard"), true));
        EXPECT_EQ(permission(QStringLiteral("mousepad")), nullptr);
    }

    // ---- the engine's files ---------------------------------------------------------------------------------------------------

    TEST(EngineConfig, WritesThePolicyOfThePairedDevices) {
        const QTemporaryDir dir;
        const QString       base = dir.path() + QStringLiteral("/kdeconnect");
        writeFile(base + QStringLiteral("/trusted_devices"), ("[" + kPhone + "]\ncertificate=x\nname=Phone\n\n[../../etc]\nname=evil\n").toUtf8());
        writeFile(base + QLatin1Char('/') + kPhone + QStringLiteral("/config"),
                  "[Plugins]\nkdeconnect_mousepadEnabled=true\nkdeconnect_systemvolumeEnabled=true\n\n[Other]\nkdeconnect_mpriscontrolEnabled=false\n");
        writeFile(dir.path() + QStringLiteral("/plugins/kdeconnect_somethingnew.so"), "");
        writeFile(dir.path() + QStringLiteral("/plugins/kdeconnect_share.so"), "");

        const EngineConfig config(dir.path(), dir.path() + QStringLiteral("/plugins"), dir.path());
        EXPECT_EQ(config.pairedDevices(), QStringList{kPhone});
        EXPECT_EQ(config.installedPlugins(), (QStringList{QStringLiteral("kdeconnect_share"), QStringLiteral("kdeconnect_somethingnew")}));
        ASSERT_TRUE(config.applyPolicy(kPhone));
        const PluginStates now = config.recorded(kPhone);
        EXPECT_FALSE(now.value(QStringLiteral("kdeconnect_mousepad"), true));
        EXPECT_FALSE(now.value(QStringLiteral("kdeconnect_somethingnew"), true));
        EXPECT_TRUE(now.value(QStringLiteral("kdeconnect_systemvolume")));
        EXPECT_FALSE(now.value(QStringLiteral("kdeconnect_share"), true));
        EXPECT_TRUE(now.value(QStringLiteral("kdeconnect_mpriscontrol"))); // the other group's key is not a choice

        QFile file(base + QLatin1Char('/') + kPhone + QStringLiteral("/config"));
        ASSERT_TRUE(file.open(QIODevice::ReadOnly));
        const QByteArray text = file.readAll();
        EXPECT_TRUE(text.contains("[Other]\nkdeconnect_mpriscontrolEnabled=false")); // the rest of the file is kept

        ASSERT_TRUE(config.applyPolicy(kPhone, true));
        EXPECT_FALSE(config.recorded(kPhone).values().contains(true));
    }

    // Before the engine starts, and once more when this service stops.
    TEST(EngineConfig, SettlesThePairedDevices) {
        const QTemporaryDir dir;
        const QString       base = dir.path() + QStringLiteral("/kdeconnect/"), other = QStringLiteral("c1b2c3d4_e5f6_4789_8abc_def012345678");
        writeFile(base + QStringLiteral("trusted_devices"), ("[" + kPhone + "]\nname=Phone\n\n[" + kLaptop + "]\nname=Laptop\n\n[" + other + "]\nname=Other\n").toUtf8());
        writeFile(base + kPhone + QStringLiteral("/config"), "[Plugins]\nkdeconnect_shareEnabled=true\nkdeconnect_clipboardEnabled=true\nkdeconnect_mousepadEnabled=true\n");
        writeFile(base + kLaptop + QStringLiteral("/config"), "[Plugins]\nkdeconnect_shareEnabled=false\n");
        const EngineConfig config(dir.path(), dir.path(), dir.path());
        Grants             grants(dir.path());
        ASSERT_TRUE(grants.expect(other));
        ASSERT_TRUE(grants.expect(QStringLiteral("d1b2c3d4_e5f6_4789_8abc_def012345678")));
        ASSERT_TRUE(Engine::settle(config, grants));
        // Paired with KDE Connect itself: its files hold, as at a pairing here; the rest is the person's to open.
        EXPECT_EQ(grants.of(kPhone), QStringList{QStringLiteral("files")});
        EXPECT_TRUE(grants.of(kLaptop).isEmpty());
        for (const char* plugin : {"kdeconnect_share", "kdeconnect_clipboard", "kdeconnect_mousepad", "kdeconnect_shareinputdevices"})
            EXPECT_FALSE(config.recorded(kPhone).value(QLatin1String(plugin), true)) << plugin;
        EXPECT_TRUE(config.recorded(kPhone).value(QStringLiteral("kdeconnect_battery")));
        // Nobody confirmed its code: nothing at all. The one that was never paired is not waited for.
        EXPECT_FALSE(config.recorded(other).values().contains(true));
        EXPECT_TRUE(grants.unconfirmed(other));
        EXPECT_FALSE(grants.unconfirmed(QStringLiteral("d1b2c3d4_e5f6_4789_8abc_def012345678")));
        // A choice made since holds.
        ASSERT_TRUE(grants.set(kPhone, QStringLiteral("files"), false));
        ASSERT_TRUE(Engine::settle(config, grants));
        EXPECT_TRUE(grants.of(kPhone).isEmpty());
    }

    TEST(EngineConfig, AReceivedFileIsOneThatHasJustCome) {
        const QTemporaryDir dir;
        const QString       downloads = dir.path() + QStringLiteral("/Downloads"), base = dir.path() + QStringLiteral("/kdeconnect/");
        const EngineConfig  config(dir.path(), dir.path(), downloads);
        for (const char* name : {"/Downloads/a.pdf", "/Downloads/sub/b.pdf", "/Documents/c.pdf", "/Downloads2/d.pdf"})
            writeFile(dir.path() + QLatin1String(name), "x");
        QFile::link(dir.path() + QStringLiteral("/Documents/c.pdf"), downloads + QStringLiteral("/link.pdf"));
        EXPECT_TRUE(config.received(kPhone, downloads + QStringLiteral("/a.pdf")));
        for (const char* no : {"/Downloads/sub/b.pdf", "/Documents/c.pdf", "/Downloads2/d.pdf", "/Downloads/link.pdf", "/Downloads/../Documents/c.pdf", "/Downloads/sub", "/Downloads/none.pdf"})
            EXPECT_FALSE(config.received(kPhone, dir.path() + QLatin1String(no))) << no;
        EXPECT_FALSE(config.received(QStringLiteral("../x"), downloads + QStringLiteral("/a.pdf")));
        // The folder chosen in KDE Connect's own settings, and one for each device by its name.
        const QString chosen = base + kPhone + QStringLiteral("/kdeconnect_share/config");
        writeFile(chosen, ("[General]\nincoming_path=" + dir.path() + "/Documents\n").toUtf8());
        EXPECT_TRUE(config.received(kPhone, dir.path() + QStringLiteral("/Documents/c.pdf")));
        EXPECT_FALSE(config.received(kPhone, downloads + QStringLiteral("/a.pdf")));
        writeFile(chosen, ("[General]\nincoming_path=" + downloads + "/%1\n").toUtf8());
        EXPECT_TRUE(config.received(kPhone, downloads + QStringLiteral("/sub/b.pdf")));
        EXPECT_FALSE(config.received(kPhone, dir.path() + QStringLiteral("/Documents/c.pdf")));
    }

    TEST(EngineConfig, RefusesAnIdThatIsNotOne) {
        const QTemporaryDir dir;
        const EngineConfig  config(dir.path(), dir.path(), dir.path());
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
        EXPECT_FALSE(EngineConfig(dir.path(), dir.path(), dir.path()).applyPolicy(kPhone));
    }

    TEST(EngineConfig, TurnsTheEnginesOwnClipboardSendingOff) {
        const QTemporaryDir dir;
        const EngineConfig  config(dir.path(), dir.path(), dir.path());
        const QString       path = dir.path() + QStringLiteral("/kdeconnect/") + kPhone + QStringLiteral("/kdeconnect_clipboard/config");
        writeFile(path, "[General]\nautoShare=true\nsendPassword=true\nother=1\n");
        ASSERT_TRUE(config.quietClipboard(kPhone));
        QFile file(path);
        ASSERT_TRUE(file.open(QIODevice::ReadOnly));
        const QByteArray text = file.readAll();
        EXPECT_TRUE(text.contains("autoShare=false") && text.contains("sendPassword=false") && text.contains("other=1")) << text.toStdString();
        EXPECT_FALSE(config.quietClipboard(QStringLiteral("../../x")));
    }

    // No file of this process grows past `bytes` while this lives: a write stops there, as on a disk that is full (the same means as
    // tests/unit/settings/tst_backend.cpp).
    struct SmallFiles {
        explicit SmallFiles(rlim_t bytes) {
            ::getrlimit(RLIMIT_FSIZE, &was);
            handler = ::signal(SIGXFSZ, SIG_IGN);
            const rlimit small{bytes, was.rlim_max};
            ::setrlimit(RLIMIT_FSIZE, &small);
        }
        ~SmallFiles() {
            ::setrlimit(RLIMIT_FSIZE, &was);
            ::signal(SIGXFSZ, handler);
        }
        rlimit was{};
        void (*handler)(int) = SIG_DFL;
    };

    // Stability audit 2026-12-30, ST-F10, in Connect: Qt reports no error for a part of a text larger than its buffer (16 KiB), and
    // QSaveFile::commit() then put the cut file in place of the whole one. Here that file is what every phone may do.
    TEST(Grants, AFileTheDiskTakesOnlyAPartOfLeavesThePermissionsAsTheyWere) {
        const QTemporaryDir dir;
        const QString       path      = dir.path() + QStringLiteral("/grassfield/connect.json");
        const QString       clipboard = QStringLiteral("clipboard");
        const auto          device    = [](int n) { return QStringLiteral("%1").arg(n, 32, 10, QLatin1Char('0')); };
        const auto          read      = [&path] {
            QFile file(path);
            return file.open(QIODevice::ReadOnly) ? file.readAll() : QByteArray("(missing)");
        };
        Grants grants(dir.path());
        int    devices = 0;
        while (QFileInfo(path).size() < 24 * 1024 && devices < 1000)
            ASSERT_TRUE(grants.begin(device(devices++)));
        ASSERT_GE(QFileInfo(path).size(), 24 * 1024);
        const QByteArray before = read();
        bool             saved  = true;
        {
            const SmallFiles limit(4096);
            saved = grants.set(device(0), clipboard, !grants.of(device(0)).contains(clipboard));
        }
        EXPECT_FALSE(saved) << "a file cut at 4096 bytes was reported as written";
        EXPECT_EQ(read(), before) << "the file was replaced by a part of the new one";
        // Nothing changed in memory either, and the next start reads every device.
        Grants again(dir.path());
        EXPECT_EQ(again.of(device(0)), grants.of(device(0)));
        EXPECT_EQ(again.of(device(devices - 1)), grants.of(device(devices - 1)));
        EXPECT_FALSE(again.of(device(devices - 1)).isEmpty());
        // With room again, it is written.
        EXPECT_TRUE(grants.set(device(0), clipboard, !grants.of(device(0)).contains(clipboard)));
        EXPECT_NE(read(), before);
    }

    TEST(Grants, KeepsWhatThePersonChose) {
        const QTemporaryDir dir;
        const QString       clipboard = QStringLiteral("clipboard");
        {
            Grants grants(dir.path());
            EXPECT_TRUE(grants.of(kPhone).isEmpty());
            EXPECT_TRUE(grants.set(kPhone, clipboard, true));
            EXPECT_TRUE(grants.set(kLaptop, clipboard, true));
            EXPECT_TRUE(grants.set(kLaptop, clipboard, false));
        }
        const QString path = dir.path() + QStringLiteral("/grassfield/connect.json");
        EXPECT_EQ(QFile::permissions(path) & (QFile::ReadGroup | QFile::ReadOther | QFile::WriteGroup | QFile::WriteOther), QFile::Permissions());
        Grants again(dir.path());
        EXPECT_EQ(again.of(kPhone), QStringList{clipboard});
        EXPECT_TRUE(again.of(kLaptop).isEmpty());
        EXPECT_TRUE(again.forget(kPhone));
        EXPECT_TRUE(Grants(dir.path()).of(kPhone).isEmpty());

        // Only what is a choice of ours, in a version we know.
        writeFile(path, ("{\"version\":1,\"granted\":{\"" + kPhone + "\":[\"files\",\"mousepad\",\"clipboard\"],\"../x\":[\"clipboard\"]}}").toUtf8());
        EXPECT_EQ(Grants(dir.path()).of(kPhone), (QStringList{QStringLiteral("files"), clipboard}));
        EXPECT_TRUE(Grants(dir.path()).of(QStringLiteral("../x")).isEmpty());
        EXPECT_TRUE(Grants(dir.path()).set(kPhone, QStringLiteral("files"), false));
        EXPECT_TRUE(Grants(dir.path()).calls(QStringLiteral("AA:BB:CC:DD:EE:0F")));
        {
            Grants grants(dir.path());
            EXPECT_TRUE(grants.setCalls(QStringLiteral("AA:BB:CC:DD:EE:0F"), false));
            EXPECT_TRUE(grants.setCalls(QStringLiteral("AA:BB:CC:DD:EE:01"), false));
            EXPECT_TRUE(grants.setCalls(QStringLiteral("AA:BB:CC:DD:EE:01"), true));
        }
        EXPECT_FALSE(Grants(dir.path()).calls(QStringLiteral("AA:BB:CC:DD:EE:0F")));
        EXPECT_TRUE(Grants(dir.path()).calls(QStringLiteral("AA:BB:CC:DD:EE:01")));
        EXPECT_EQ(Grants(dir.path()).of(kPhone), QStringList{clipboard});
        writeFile(path, ("{\"version\":2,\"granted\":{\"" + kPhone + "\":[\"clipboard\"]}}").toUtf8());
        EXPECT_TRUE(Grants(dir.path()).of(kPhone).isEmpty());

        // A pairing starts from its own values; one asked from here waits for an answer, across a restart too.
        QFile::remove(path);
        Grants fresh(dir.path());
        EXPECT_TRUE(fresh.set(kPhone, clipboard, true));
        EXPECT_TRUE(fresh.expect(kPhone));
        EXPECT_TRUE(Grants(dir.path()).unconfirmed(kPhone));
        EXPECT_TRUE(Grants(dir.path()).of(kPhone).isEmpty());
        EXPECT_TRUE(fresh.begin(kPhone));
        EXPECT_FALSE(Grants(dir.path()).unconfirmed(kPhone));
        EXPECT_EQ(Grants(dir.path()).of(kPhone), QStringList{QStringLiteral("files")});
        EXPECT_TRUE(fresh.expect(kPhone));
        EXPECT_TRUE(fresh.forget(kPhone));
        EXPECT_FALSE(Grants(dir.path()).unconfirmed(kPhone));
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

    TEST(Device, TwoOfTheSameNameAreToldApart) {
        const QString name = QStringLiteral("Pixel 9"), id = QStringLiteral("_a1b2_c3d4_e5f6_");
        EXPECT_EQ(nameAmong(name, id, {}), name);
        EXPECT_EQ(nameAmong(name, id, {QStringLiteral("0000111122223333")}), QStringLiteral("Pixel 9 (e5f6)"));
        EXPECT_EQ(nameAmong(name, id, {QStringLiteral("_9999_8888_E5F6_")}), QStringLiteral("Pixel 9 (c3d4e5f6)")) << "as much as tells them apart";
        EXPECT_EQ(nameAmong(QString(), id, {QStringLiteral("0000111122223333")}), QString());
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
        bool             signal = false; // its arguments have no direction
        while (!reader.atEnd()) {
            reader.readNext();
            const QString name = reader.attributes().value(QStringLiteral("name")).toString();
            const bool    member = reader.name() == QLatin1String("method") || reader.name() == QLatin1String("signal");
            if (reader.isStartElement() && member) {
                line   = name + QLatin1Char('(');
                signal = reader.name() == QLatin1String("signal");
            }
            else if (reader.isStartElement() && reader.name() == QLatin1String("arg") && (signal || reader.attributes().value(QStringLiteral("direction")) == QLatin1String("in")))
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

    // An SMS as the engine's D-Bus interface has it (kdeconnect 26.12.0, ConversationMessage).
    struct FakeText {
        QString         body;
        QStringList     addresses;
        qint64          date   = 0;
        int             type   = 1; // 1 received, 2 sent, 3 a draft
        int             read   = 1;
        qint64          thread = 0;
        int             number = 0;
        QList<TextPart> parts  = {};
    };
    QDBusArgument& operator<<(QDBusArgument& out, const FakeText& text) {
        out.beginStructure();
        out << 1 << text.body;
        out.beginArray(QMetaType::fromType<TextAddress>());
        for (const QString& address : text.addresses)
            out << TextAddress{address};
        out.endArray();
        out << text.date << text.type << text.read << text.thread << text.number << qint64(-1);
        out.beginArray(QMetaType::fromType<TextPart>());
        for (const TextPart& part : text.parts)
            out << part;
        out.endArray();
        out.endStructure();
        return out;
    }
    const QDBusArgument& operator>>(const QDBusArgument& in, FakeText&) { return in; }

    // What the engine does on the bus, for the calls Connect makes: one file per device, the states and the signals.
    class FakeEngine : public QDBusVirtualObject {
      public:
        struct Peer {
            QString name = QStringLiteral("Ama's phone"), type = QStringLiteral("phone");
            int     state     = 0;
            bool    reachable = true;
            // Another Grassfield computer: both engines have the plugin by which they know each other.
            bool    grassfield = false;
        };

        FakeEngine(const QDBusConnection& bus, const QString& folder) : m_bus(bus), m_folder(folder) {}

        QString introspect(const QString&) const override { return {}; }

        bool handleMessage(const QDBusMessage& call, const QDBusConnection& bus) override {
            if (call.path().startsWith(QLatin1String("/JobViewServer")))
                return false;
            const QVariantList args = call.arguments();
            const QString      path = call.path(), id = path.section(QLatin1Char('/'), 4, 4);
            calls.append(path.section(QLatin1Char('/'), 3) + QLatin1Char(' ') + call.member() + (args.isEmpty() ? QString() : QLatin1Char(' ') + args.value(0).toString()));
            if (call.member() == silent)
                return true;
            if (call.member() == refuseOnce) {
                refuseOnce.clear();
                return bus.send(call.createErrorReply(QDBusError::Failed, QStringLiteral("no")));
            }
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
            Peer&       peer      = peers[id];
            QStringList supported = kKnownPlugins;
            if (!peer.grassfield) {
                supported.removeAll(kPeerPlugin);
                supported.removeAll(kPointerPlugin);
            }
            if (call.member() == QLatin1String("activeConversations"))
                return bus.send(call.createReply(QVariant(texts)));
            if (call.member() == QLatin1String("getDirectories"))
                return bus.send(call.createReply(oddFolders.isValid() ? oddFolders : QVariant(folders)));
            if (call.member() == QLatin1String("replyToConversation"))
                written.append(QStringLiteral("%1 %2").arg(args.value(0).toLongLong()).arg(args.value(1).toString()));
            if (call.member() == QLatin1String("sendWithoutConversation")) {
                QStringList         to;
                const QDBusArgument list = args.value(0).value<QDBusArgument>();
                list.beginArray();
                while (!list.atEnd()) {
                    QDBusVariant one;
                    list >> one;
                    to.append(qdbus_cast<TextAddress>(one.variant()).address);
                }
                list.endArray();
                written.append(to.join(QLatin1Char(',')) + QLatin1Char(' ') + args.value(1).toString());
            }
            if (call.member() == QLatin1String("GetAll") && path.contains(QLatin1String("/notifications/")))
                return bus.send(call.createReply(notes.value(path.section(QLatin1Char('/'), -1))));
            if (call.member() == QLatin1String("sendReply"))
                replies.append(args.value(0).toString() + QLatin1Char(' ') + args.value(1).toString());
            if (call.member() == QLatin1String("shareUrls"))
                shared.append(args.value(0).toStringList());
            if (call.member() == QLatin1String("GetAll") && path.endsWith(QLatin1String("/battery")))
                return bus.send(call.createReply(QVariantMap{{QStringLiteral("charge"), 64}, {QStringLiteral("isCharging"), true}}));
            if (call.member() == QLatin1String("GetAll") && peer.state == 2 && onAsks)
                std::exchange(onAsks, {})();
            if (call.member() == QLatin1String("GetAll"))
                return bus.send(call.createReply(QVariantMap{{QStringLiteral("name"), peer.name},
                                                             {QStringLiteral("type"), peer.type},
                                                             {QStringLiteral("isReachable"), peer.reachable},
                                                             {QStringLiteral("pairState"), peer.state},
                                                             {QStringLiteral("verificationKey"), peer.state == 1 || peer.state == 2 ? code : QStringLiteral("no")},
                                                             {QStringLiteral("supportedPlugins"), supported}}));
            if (call.member() == QLatin1String("setPluginEnabled")) {
                states[id][args.value(0).toString()] = args.value(1).toBool();
                if (!forgets)
                    save(id);
                bus.send(call.createReply());
                if (onSet)
                    onSet(++sets);
                return true;
            }
            bus.send(call.createReply());
            if (call.member() == QLatin1String("cancelPairing") && beforeCancel)
                std::exchange(beforeCancel, {})();
            // KDE Connect takes our question for a yes when the device has asked already (Device::requestPairing, from memory: not installed here).
            if (call.member() == QLatin1String("requestPairing") && peers.value(id).state == 2)
                move(id, 3);
            else if (call.member() == QLatin1String("requestPairing") && late)
                peers[id].state = refusesAtOnce ? 0 : 1; // its signal is on its way
            else if (call.member() == QLatin1String("requestPairing"))
                move(id, 1);
            else if (call.member() == QLatin1String("acceptPairing"))
                move(id, 3);
            // A question can be called off, not a pairing (KDE Connect 26.12).
            else if ((call.member() == QLatin1String("cancelPairing") && peers.value(id).state != 3) || call.member() == QLatin1String("unpair"))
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

        // A notification appears on the phone, changes there, or leaves it.
        void post(const QString& number, const QVariantMap& properties, bool update = false) {
            notes.insert(number, properties);
            const QString plugin = QStringLiteral("/notifications");
            if (update)
                say(kPhone, QStringLiteral("org.kde.kdeconnect.device.notifications.notification"), QStringLiteral("ready"), {}, plugin + QLatin1Char('/') + number);
            else
                say(kPhone, QStringLiteral("org.kde.kdeconnect.device.notifications"), QStringLiteral("notificationPosted"), {number}, plugin);
        }
        void takeAway(const QString& number) {
            say(kPhone, QStringLiteral("org.kde.kdeconnect.device.notifications"), QStringLiteral("notificationRemoved"), {number}, QStringLiteral("/notifications"));
        }
        void reach(const QString& id, bool reachable) {
            peers[id].reachable = reachable;
            say(id, QStringLiteral("org.kde.kdeconnect.device"), QStringLiteral("reachableChanged"), {reachable});
        }
        bool open(const QString& plugin) const { return states.value(kPhone).value(plugin); }

        // The calls that reached a device's own object, in order, without the reads.
        QStringList acts() const {
            QStringList out = calls;
            out.removeIf([](const QString& c) { return !c.startsWith(QLatin1String("devices/")) || c.contains(QLatin1String(" GetAll")); });
            return out;
        }

        QMap<QString, Peer>         peers;
        QMap<QString, PluginStates> states;
        QSet<QString>               hidden, refuse, leaves; // leaves: gone when it is asked about
        QStringList                 calls, addresses, replies;
        QList<QStringList>          shared;
        QMap<QString, QVariantMap>  notes; // by number
        QVariantList                texts; // the last SMS of each conversation
        QVariantMap                 folders;
        QVariant                    oddFolders; // when set, the answer to getDirectories instead: of a type that is the engine's choice
        QStringList                 written; // SMS
        bool                        forgets = false; // answers, and writes nothing
        int                         sets = 0;
        std::function<void(int)>    onSet;                                     // what the device does when that many plugins were set
        std::function<void()>       beforeCancel;                              // what it does right before our next cancel is taken
        std::function<void()>       onAsks;                                    // the service reads that it asks
        QString                     code = QStringLiteral("D8A69204"), refuseOnce, silent; // a call that fails once; one that gets no answer
        bool                        late = false, refusesAtOnce = false; // a question to pair: its signal does not come; the device said no already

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
                const uint replaced = call.arguments().value(1).toUInt();
                return bus.send(call.createReply(replaced ? replaced : uint(shown.size())));
            }
            closed.append(call.arguments().value(0).toUInt());
            return bus.send(call.createReply());
        }
        QList<QVariantList> shown;
        QList<uint>         closed;
    };

    // PipeWire's Telephony service with one phone, "Pixel" for BlueZ, and a music player.
    class FakePhone : public QDBusVirtualObject {
      public:
        using Interfaces = QMap<QString, QVariantMap>;
        using Objects    = QMap<QDBusObjectPath, Interfaces>;

        explicit FakePhone(const QDBusConnection& bus) : m_bus(bus) {
            qDBusRegisterMetaType<Interfaces>();
            qDBusRegisterMetaType<Objects>();
            for (const QString& path : {kRoot, QStringLiteral("/"), QStringLiteral("/org/mpris/MediaPlayer2")})
                m_bus.registerVirtualObject(path, this, path == kRoot ? QDBusConnection::SubPath : QDBusConnection::SingleNode);
        }
        ~FakePhone() override {
            for (const QString& path : {kRoot, QStringLiteral("/"), QStringLiteral("/org/mpris/MediaPlayer2")})
                m_bus.unregisterObject(path, path == kRoot ? QDBusConnection::UnregisterTree : QDBusConnection::UnregisterNode);
        }

        void here() {
            for (const char* name : {"org.pipewire.Telephony", "org.bluez", "org.mpris.MediaPlayer2.music"})
                ASSERT_TRUE(m_bus.registerService(QLatin1String(name)));
        }
        void connects() {
            connected = true;
            added(kRoot, kGateway, gateway());
            if (two)
                added(kRoot, kSecond, gateway(QStringLiteral("AA:BB:CC:DD:EE:10")));
        }
        void secondLeaves() {
            QDBusMessage gone = QDBusMessage::createSignal(kRoot, QStringLiteral("org.freedesktop.DBus.ObjectManager"), QStringLiteral("InterfacesRemoved"));
            gone.setArguments({QVariant::fromValue(QDBusObjectPath(kSecond)), QStringList{QStringLiteral("org.pipewire.Telephony.AudioGateway1")}});
            m_bus.send(gone);
        }
        // It answers what it held (`holds`).
        void answers() {
            for (const QDBusMessage& asked : std::exchange(m_held, {}))
                m_bus.send(asked.createReply());
        }
        // A new call, or one that moves on.
        void call(const QString& number, const QString& state, const QString& name = QStringLiteral("call1")) {
            const bool known = calls.contains(name);
            calls[name]      = {{QStringLiteral("LineIdentification"), number}, {QStringLiteral("IncomingLine"), QString()}, {QStringLiteral("Name"), QString()},
                                {QStringLiteral("Multiparty"), false}, {QStringLiteral("State"), state}};
            if (known)
                changed(pathOf(name), kCall, calls.value(name));
            else
                added(kGateway, pathOf(name), {{kCall, calls.value(name)}});
        }
        void ends(const QString& name = QStringLiteral("call1")) {
            calls.remove(name);
            QDBusMessage gone = QDBusMessage::createSignal(kGateway, QStringLiteral("org.freedesktop.DBus.ObjectManager"), QStringLiteral("InterfacesRemoved"));
            gone.setArguments({QVariant::fromValue(QDBusObjectPath(pathOf(name))), QStringList{kCall}});
            m_bus.send(gone);
        }
        void soundIs(const QString& state) {
            sound = state;
            changed(kGateway, kTransport, {{QStringLiteral("State"), state}});
        }

        QString introspect(const QString&) const override { return {}; }
        bool    handleMessage(const QDBusMessage& asked, const QDBusConnection& bus) override {
            const QString what = asked.member();
            if (what == QLatin1String("GetManagedObjects")) {
                Objects objects;
                if (asked.path() == QLatin1String("/")) {
                    objects[QDBusObjectPath(QStringLiteral("/org/bluez/hci0/dev_AA_BB_CC_DD_EE_0F"))][QStringLiteral("org.bluez.Device1")] = {{QStringLiteral("Address"), QStringLiteral("AA:BB:CC:DD:EE:0F")},
                                                                                                                             {QStringLiteral("Alias"), QStringLiteral("Pi\u202Exel")}};
                    if (two)
                        objects[QDBusObjectPath(QStringLiteral("/org/bluez/hci0/dev_AA_BB_CC_DD_EE_10"))][QStringLiteral("org.bluez.Device1")] = {{QStringLiteral("Address"), QStringLiteral("AA:BB:CC:DD:EE:10")},
                                                                                                                                 {QStringLiteral("Alias"), QStringLiteral("iPhone")}};
                } else if (asked.path() == kRoot && connected)
                    objects[QDBusObjectPath(kGateway)] = gateway();
                else if (asked.path() == kGateway)
                    for (auto it = calls.cbegin(); it != calls.cend(); ++it)
                        objects[QDBusObjectPath(pathOf(it.key()))][kCall] = it.value();
                return bus.send(asked.createReply(QVariant::fromValue(objects)));
            }
            if (what == QLatin1String("Get"))
                return bus.send(asked.createReply(QVariant::fromValue(QDBusVariant(playing))));
            if (what == QLatin1String("Pause") || what == QLatin1String("Play")) {
                playing = what == QLatin1String("Pause") ? QStringLiteral("Paused") : QStringLiteral("Playing");
                return true;
            }
            if (what == QLatin1String("Set")) {
                refuses = asked.arguments().value(2).value<QDBusVariant>().variant().toBool();
                acts.append(refuses ? QStringLiteral("refuse") : QStringLiteral("allow"));
            } else {
                acts.append((asked.path().section(QLatin1Char('/'), -1) + QLatin1Char(' ') + what + QLatin1Char(' ') + asked.arguments().value(0).toString()).trimmed());
            }
            if (holds == what) {
                m_held.append(asked);
                return true;
            }
            if (fails.contains(what))
                return bus.send(asked.createErrorReply(QStringLiteral("org.pipewire.Telephony.Error.Failed"), QString()));
            return bus.send(asked.createReply());
        }

        QStringList                acts;
        QSet<QString>              fails;
        QMap<QString, QVariantMap> calls;
        QString                    sound = QStringLiteral("idle"), playing = QStringLiteral("Playing");
        QString                    holds; // the method that gets no answer until answers()
        bool                       connected = false, refuses = false, two = false; // `two`: an iPhone is there as well

      private:
        const QString kRoot = QStringLiteral("/org/pipewire/Telephony"), kGateway = kRoot + QStringLiteral("/ag0"), kSecond = kRoot + QStringLiteral("/ag1"), kCall = QStringLiteral("org.pipewire.Telephony.Call1"),
                      kTransport = QStringLiteral("org.pipewire.Telephony.AudioGatewayTransport1");

        QString    pathOf(const QString& name) const { return kGateway + QLatin1Char('/') + name; }
        Interfaces gateway(const QString& address = QStringLiteral("AA:BB:CC:DD:EE:0F")) const {
            return {{QStringLiteral("org.pipewire.Telephony.AudioGateway1"), {{QStringLiteral("Address"), address}}},
                    {kTransport, {{QStringLiteral("State"), sound}, {QStringLiteral("RejectSCO"), refuses}}}};
        }
        void added(const QString& from, const QString& path, const Interfaces& interfaces) {
            QDBusMessage signal = QDBusMessage::createSignal(from, QStringLiteral("org.freedesktop.DBus.ObjectManager"), QStringLiteral("InterfacesAdded"));
            signal.setArguments({QVariant::fromValue(QDBusObjectPath(path)), QVariant::fromValue(interfaces)});
            m_bus.send(signal);
        }
        void changed(const QString& path, const QString& interface, const QVariantMap& values) {
            QDBusMessage signal = QDBusMessage::createSignal(path, QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("PropertiesChanged"));
            signal.setArguments({interface, values, QStringList()});
            m_bus.send(signal);
        }

        QDBusConnection     m_bus;
        QList<QDBusMessage> m_held;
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
            qDBusRegisterMetaType<TextAddress>();
            qDBusRegisterMetaType<TextPart>();
            qDBusRegisterMetaType<FakeText>();
            ASSERT_TRUE(m_engineBus->registerVirtualObject(QStringLiteral("/modules/kdeconnect"), engine.get(), QDBusConnection::SubPath));
            ASSERT_TRUE(m_engineBus->registerVirtualObject(QStringLiteral("/org/freedesktop/Notifications"), &server));
            ASSERT_TRUE(m_engineBus->registerService(QStringLiteral("org.freedesktop.Notifications")));
        }

        void TearDown() override {
            shell.reset();
            link.reset();
            notes.reset();
            service.reset();
            input.reset();
            texts.reset();
            folders.reset();
            alerts.reset();
            iphones.reset();
            calls.reset();
            books.reset();
            carrier.reset();
            callLink.reset();
            names.reset();
            telephony.reset();
            phone.reset();
            sessions.reset();
            sender.reset();
            transfers.reset();
            activities.reset();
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
            grants     = std::make_unique<Grants>(m_dir.path());
            client     = std::make_unique<Engine>(*m_connectBus, EngineConfig(m_dir.path(), m_dir.path(), m_dir.path() + QStringLiteral("/Downloads")), *grants);
            activities = std::make_unique<Activities>();
            transfers  = std::make_unique<Transfers>(*m_connectBus, *client, *activities);
            sender     = std::make_unique<Sender>(*client, *notices, *activities, *transfers, m_dir.path() + QStringLiteral("/cache"));
            phone      = std::make_unique<FakePhone>(*m_engineBus);
            telephony  = std::make_unique<Telephony>(*m_connectBus);
            names      = std::make_unique<Bluetooth>(*m_connectBus);
            media      = std::make_unique<MediaPause>(*m_connectBus);
            callLink   = std::make_unique<CallLink>(*names, *telephony, *grants);
            carrier    = std::make_unique<Obex>(*m_connectBus, [](const QString&, const QString&) {});
            books      = std::make_unique<PhoneBooks>(*m_connectBus, *carrier, m_dir.path() + QStringLiteral("/names"));
            calls      = std::make_unique<Calls>(*telephony, *activities, *notices, *grants, *names, *media, *callLink, *books);
            iphones    = std::make_unique<PhoneTexts>(*names, *grants, *carrier, *books, *m_connectBus, m_dir.path() + QStringLiteral("/letters"), [](const QString&, const QString&) {});
            alerts     = std::make_unique<PhoneAlerts>(*names, *calls, *notices, *grants, *iphones);
            apps       = std::make_unique<Shown>(*m_connectBus);
            sessions   = std::make_unique<Sessions>(*client, *notices, *apps, *transfers, m_dir.path() + QStringLiteral("/home"));
            folders    = std::make_unique<Folders>(*client, m_dir.path(), m_dir.path() + QStringLiteral("/mounts"));
            contacts   = std::make_unique<People>(m_dir.path());
            texts      = std::make_unique<Texts>(*client, *contacts, m_dir.path() + QStringLiteral("/messages"));
            writeFile(m_dir.path() + QStringLiteral("/input"),
                      "#!/bin/sh\nlog=${0%/*}/said\n[ -e \"${0%/*}/cannot\" ] && exit 2\necho \"$1\" >>\"$log\"\necho ready\nwhile read -r word; do\n  [ \"$word\" = fall ] && exit 1\n  echo \"$1 $word\" >>\"$log\"\ndone\necho \"$1 ended\" >>\"$log\"\n");
            QFile::setPermissions(m_dir.path() + QStringLiteral("/input"), QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
            input      = std::make_unique<SharedInput>(*client, m_dir.path() + QStringLiteral("/input"));
            service    = std::make_unique<Service>(*client, *notices, *sender, *calls, *alerts, *sessions, *folders, *texts, *iphones, *input);
            notes      = std::make_unique<PhoneNotes>(*client, *notices);
            ASSERT_TRUE(transfers->serve());
            ASSERT_TRUE(QDir(m_dir.path()).mkpath(QStringLiteral("run")));
            QFile::setPermissions(m_dir.path() + QStringLiteral("/run"), QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
            link  = std::make_unique<ShellLink>(m_dir.path() + QStringLiteral("/run/connect.sock"));
            shell = std::make_unique<Shell>(*m_connectBus, *client, *link, *activities, *transfers, *sender, *notices, *calls, *sessions, *texts, *iphones);
            ASSERT_EQ(link->listen(), QString());
            ASSERT_TRUE(m_connectBus->registerObject(QLatin1String(kConnectPath), service.get(), QDBusConnection::ExportScriptableSlots | QDBusConnection::ExportScriptableSignals));
            ASSERT_TRUE(m_connectBus->registerService(QLatin1String(kConnectService)));
            client->start();
            telephony->start();
            names->start();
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
        // The session is unlocked, and the engine has opened what waited for it.
        bool unlocked() {
            client->setUnlocked(true);
            return waitFor([this] { return client->open(kPhone, QStringLiteral("files")); });
        }

        // The notification server says that a notification was answered, or closed.
        void serverSays(const char* signal, const QVariantList& arguments) {
            QDBusMessage message = QDBusMessage::createSignal(QStringLiteral("/org/freedesktop/Notifications"), QStringLiteral("org.freedesktop.Notifications"), QLatin1String(signal));
            message.setArguments(arguments);
            m_engineBus->send(message);
        }
        void paired() {
            engine->peers[kPhone].state = 3;
            start();
            ASSERT_TRUE(waitFor([this] { return engine->states.value(kPhone).size() == 33 && client->device(kPhone) && client->device(kPhone)->battery == 64; }));
        }

        QTemporaryDir                  m_dir;
        QProcess                       m_daemon;
        QString                        m_address;
        std::optional<QDBusConnection> m_engineBus, m_connectBus, m_userBus;
        std::unique_ptr<FakeEngine>    engine;
        FakeNotices                    server;
        std::unique_ptr<Notices>       notices;
        std::unique_ptr<Grants>        grants;
        std::unique_ptr<Engine>        client;
        std::unique_ptr<Activities>    activities;
        std::unique_ptr<Transfers>     transfers;
        std::unique_ptr<Sender>        sender;
        std::unique_ptr<PhoneNotes>    notes;
        std::unique_ptr<FakePhone>     phone;
        std::unique_ptr<Telephony>     telephony;
        std::unique_ptr<Bluetooth>     names;
        std::unique_ptr<PhoneTexts>    iphones;
        std::unique_ptr<PhoneAlerts>   alerts;
        std::unique_ptr<MediaPause>    media;
        std::unique_ptr<CallLink>      callLink;
        std::unique_ptr<Obex>          carrier;
        std::unique_ptr<PhoneBooks>    books;
        std::unique_ptr<Calls>         calls;
        std::unique_ptr<Shown>         apps;
        std::unique_ptr<Sessions>      sessions;
        std::unique_ptr<ShellLink>     link;
        std::unique_ptr<Shell>         shell;
        std::unique_ptr<Folders>       folders;
        std::unique_ptr<People>        contacts;
        std::unique_ptr<Texts>         texts;
        std::unique_ptr<SharedInput>   input;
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
        EXPECT_EQ(acts.size(), 34);
        EXPECT_TRUE(acts.last().endsWith(QStringLiteral(" requestPairing")));
        EXPECT_EQ(engine->states.value(kPhone), closedPolicy({}));

        // Accepted there: it may do nothing until the person says here that the codes match.
        client->setUnlocked(true);
        engine->move(kPhone, 3);
        ASSERT_TRUE(pairing(QStringLiteral("confirming")));
        EXPECT_EQ(shown().value(QLatin1String("code")).toString(), QStringLiteral("D8A69204"));
        EXPECT_FALSE(waitFor([this] { return engine->states.value(kPhone).values().contains(true); }, 200));
        EXPECT_EQ(call(QStringLiteral("Ring"), {kPhone}), QStringLiteral("Unknown"));
        EXPECT_EQ(call(QStringLiteral("SetPermission"), {kPhone, QStringLiteral("clipboard"), true}), QStringLiteral("Unknown"));
        EXPECT_EQ(call(QStringLiteral("AnswerPairing"), {kPhone, true, kCode}), QString());
        ASSERT_TRUE(waitFor([this] { return shown().value(QLatin1String("battery")).toInt() == 64 && client->open(kPhone, QStringLiteral("files")); }));
        EXPECT_FALSE(Grants(m_dir.path()).unconfirmed(kPhone));
        const QJsonObject paired = shown();
        EXPECT_EQ(paired.value(QLatin1String("pairing")).toString(), QStringLiteral("paired"));
        EXPECT_EQ(paired.value(QLatin1String("code")).toString(), QString());
        EXPECT_TRUE(paired.value(QLatin1String("charging")).toBool());
        EXPECT_EQ(paired.value(QLatin1String("allowed")).toObject(),
                  (QJsonObject{{QStringLiteral("notifications"), true}, {QStringLiteral("calls"), true}, {QStringLiteral("messages"), false}, {QStringLiteral("files"), true}, {QStringLiteral("browse"), true}, {QStringLiteral("clipboard"), false}, {QStringLiteral("session"), false}, {QStringLiteral("media"), true}, {QStringLiteral("volume"), false}, {QStringLiteral("mirror"), false},
                                {QStringLiteral("control"), false}, {QStringLiteral("input"), false}}));
    }

    // The device asks while our own question is on its way, and the engine takes ours for a yes to its own: nobody has compared the codes yet.
    TEST_F(OnABus, ADeviceThatAsksAtTheSameTimeWaitsForTheCodes) {
        start();
        ASSERT_TRUE(waitFor([this] { return !shown().isEmpty(); }));
        client->setUnlocked(true);
        engine->onSet = [this](int n) { // at the fifth plugin that is closed
            if (n == 5)
                engine->move(kPhone, 2);
        };
        EXPECT_EQ(call(QStringLiteral("RequestPairing"), {kPhone}), QString());
        ASSERT_TRUE(pairing(QStringLiteral("confirming")));
        EXPECT_FALSE(waitFor([this] { return engine->states.value(kPhone).values().contains(true); }, 300));
        EXPECT_TRUE(Grants(m_dir.path()).unconfirmed(kPhone));
        EXPECT_EQ(call(QStringLiteral("AnswerPairing"), {kPhone, true, kCode}), QString());
        ASSERT_TRUE(pairing(QStringLiteral("paired")));
    }

    // Asked from here, it leaves before its answer, comes back and asks by itself: that is said, and one yes pairs it.
    TEST_F(OnABus, ADeviceThatCameBackAndAsksIsAnnounced) {
        start();
        ASSERT_TRUE(waitFor([this] { return !shown().isEmpty(); }));
        EXPECT_EQ(call(QStringLiteral("RequestPairing"), {kPhone}), QString());
        ASSERT_TRUE(pairing(QStringLiteral("asked")));
        auto away = engine->peers.take(kPhone);
        engine->say(kPhone, QStringLiteral("org.kde.kdeconnect.device"), QStringLiteral("reachableChanged"), {false});
        ASSERT_TRUE(waitFor([this] { return shown().isEmpty(); }));
        away.state = 0;
        engine->peers.insert(kPhone, away);
        engine->move(kPhone, 0);
        ASSERT_TRUE(pairing(QStringLiteral("none")));
        engine->move(kPhone, 2);
        ASSERT_TRUE(pairing(QStringLiteral("asking")));
        EXPECT_TRUE(waitFor([this] { return server.shown.size() == 1; }));
        EXPECT_FALSE(engine->states.value(kPhone).values().contains(true));
        EXPECT_EQ(call(QStringLiteral("SetPermission"), {kPhone, QStringLiteral("clipboard"), true}), QStringLiteral("Unknown"));
        client->setUnlocked(true);
        EXPECT_EQ(call(QStringLiteral("AnswerPairing"), {kPhone, true, kCode}), QString());
        ASSERT_TRUE(pairing(QStringLiteral("paired")));
        EXPECT_TRUE(waitFor([this] { return client->open(kPhone, QStringLiteral("files")); }));
    }

    // It asks while our own question fails: only its question is left, and it is said.
    TEST_F(OnABus, ADeviceThatAsksWhileOurQuestionFailsIsAnnounced) {
        start();
        ASSERT_TRUE(waitFor([this] { return !shown().isEmpty(); }));
        engine->onSet = [this](int n) {
            if (n == 5)
                engine->move(kPhone, 2);
        };
        engine->refuse.insert(QStringLiteral("requestPairing"));
        EXPECT_NE(call(QStringLiteral("RequestPairing"), {kPhone}), QString());
        ASSERT_TRUE(pairing(QStringLiteral("asking")));
        EXPECT_TRUE(waitFor([this] { return server.shown.size() == 1; }));
        EXPECT_FALSE(engine->states.value(kPhone).values().contains(true));
        EXPECT_EQ(call(QStringLiteral("AnswerPairing"), {kPhone, true, kCode}), QString());
        ASSERT_TRUE(pairing(QStringLiteral("paired")));
    }

    // It asks just before our own question, and takes that back while everything is being closed: its yes to ours still waits for the person here.
    TEST_F(OnABus, ADeviceThatTakesItsQuestionBackDuringOursWaitsForTheCodes) {
        start();
        ASSERT_TRUE(waitFor([this] { return !shown().isEmpty(); }));
        client->setUnlocked(true);
        QString answer = QStringLiteral("-");
        engine->onAsks = [this, &answer] {
            engine->sets  = 0;
            engine->onSet = [this](int n) {
                if (n == 5)
                    engine->move(kPhone, 0);
            };
            client->requestPairing(kPhone, [&answer](const QString& error) { answer = error; });
        };
        engine->move(kPhone, 2);
        ASSERT_TRUE(waitFor([&answer] { return answer != QStringLiteral("-"); }));
        EXPECT_EQ(answer, QString());
        ASSERT_TRUE(pairing(QStringLiteral("asked")));
        engine->move(kPhone, 3);
        ASSERT_TRUE(pairing(QStringLiteral("confirming")));
        EXPECT_FALSE(engine->states.value(kPhone).values().contains(true));
    }

    // The engine is slow to answer us, and asks the device all the same.
    TEST_F(OnABus, AQuestionWithoutAReplyStillWaitsForTheCodes) {
        start();
        ASSERT_TRUE(waitFor([this] { return !shown().isEmpty(); }));
        client->setUnlocked(true);
        engine->silent = QStringLiteral("requestPairing");
        QString answer = QStringLiteral("-");
        client->requestPairing(kPhone, [&answer](const QString& error) { answer = error; });
        ASSERT_TRUE(waitFor([&answer] { return answer != QStringLiteral("-"); }, 8000));
        EXPECT_NE(answer, QString());
        engine->move(kPhone, 1);
        ASSERT_TRUE(pairing(QStringLiteral("asked")));
        engine->move(kPhone, 3);
        ASSERT_TRUE(pairing(QStringLiteral("confirming")));
        EXPECT_FALSE(engine->states.value(kPhone).values().contains(true));
    }

    // Cancel while the question has not reached the engine, while the engine takes it, and while the engine does not answer.
    TEST_F(OnABus, ANoCallsOffTheQuestionThatIsOnItsWay) {
        start();
        ASSERT_TRUE(waitFor([this] { return !shown().isEmpty(); }));
        for (const QString& when : {QStringLiteral("closing"), QStringLiteral("taken"), QStringLiteral("silent")}) {
            engine->calls.clear();
            QString    answer = QStringLiteral("-"), no = QStringLiteral("-");
            const auto cancel = [this, &no] { client->answerPairing(kPhone, false, QString(), [&no](const QString& error) { no = error; }); };
            if (when == QLatin1String("closing"))
                engine->onSet = [&cancel](int n) {
                    if (n == 1)
                        cancel();
                };
            if (when == QLatin1String("silent")) {
                engine->silent       = QStringLiteral("requestPairing");
                engine->beforeCancel = [this] { engine->move(kPhone, 3); }; // it was taken all the same, and the device said yes
            }
            client->requestPairing(kPhone, [&answer](const QString& error) { answer = error; });
            if (when != QLatin1String("closing"))
                cancel();
            ASSERT_TRUE(waitFor([&answer, &no] { return answer != QStringLiteral("-") && no != QStringLiteral("-"); }, 8000)) << qPrintable(when);
            EXPECT_EQ(answer + no, QString()) << qPrintable(when);
            const auto called = [this](const char* method) { return engine->acts().join(QLatin1Char('\n')).contains(QLatin1String(method)); };
            EXPECT_EQ(waitFor([&called] { return called("cancelPairing"); }, 300), when != QLatin1String("closing")) << qPrintable(when);
            EXPECT_EQ(called("requestPairing"), when != QLatin1String("closing")) << qPrintable(when);
            EXPECT_EQ(waitFor([&called] { return called("unpair"); }, 300), when == QLatin1String("silent")) << qPrintable(when);
            EXPECT_TRUE(pairing(QStringLiteral("none"))) << qPrintable(when);
            engine->onSet = {};
        }
        // The next one goes.
        engine->silent.clear();
        EXPECT_EQ(call(QStringLiteral("RequestPairing"), {kPhone}), QString());
        EXPECT_TRUE(pairing(QStringLiteral("asked")));
    }

    // The device's yes and the no said here cross: it does not stay paired, whether the engine's word of that yes comes after the no or before it, not read yet.
    TEST_F(OnABus, ANoThatCrossesTheYesOfTheDeviceStands) {
        start();
        ASSERT_TRUE(waitFor([this] { return !shown().isEmpty(); }));
        client->setUnlocked(true);
        const auto called = [this](const char* what) { return engine->calls.join(QLatin1Char('\n')).contains(QLatin1String(what)); };
        QString    no;
        const auto refuse = [this, &no] {
            no = QStringLiteral("-");
            client->answerPairing(kPhone, false, QString(), [&no](const QString& error) { no = error; });
        };
        EXPECT_EQ(call(QStringLiteral("RequestPairing"), {kPhone}), QString());
        ASSERT_TRUE(pairing(QStringLiteral("asked")));
        engine->calls.clear();
        engine->move(kPhone, 3);
        refuse();
        EXPECT_TRUE(waitFor([&] { return called("unpair") && no.isEmpty(); }));
        EXPECT_TRUE(pairing(QStringLiteral("none")));

        // A no while the question was on its way, and a yes right before it is taken back.
        engine->calls.clear();
        QString answer = QStringLiteral("-");
        client->requestPairing(kPhone, [&answer](const QString& error) { answer = error; });
        refuse();
        engine->beforeCancel = [this] { engine->move(kPhone, 3); };
        ASSERT_TRUE(waitFor([&answer] { return answer != QStringLiteral("-"); }));
        EXPECT_TRUE(waitFor([&] { return called("cancelPairing") && called("unpair"); }));
        EXPECT_TRUE(pairing(QStringLiteral("none")));

        // One that asks right after, and is accepted here, stays.
        engine->move(kPhone, 2);
        ASSERT_TRUE(pairing(QStringLiteral("asking")));
        engine->calls.clear();
        EXPECT_EQ(call(QStringLiteral("AnswerPairing"), {kPhone, true, kCode}), QString());
        EXPECT_TRUE(pairing(QStringLiteral("paired")));
        EXPECT_FALSE(called("unpair"));

        engine->move(kPhone, 0);
        ASSERT_TRUE(pairing(QStringLiteral("none")));

        // After a no that crossed nothing, a device that asks and is accepted here stays.
        EXPECT_EQ(call(QStringLiteral("RequestPairing"), {kPhone}), QString());
        ASSERT_TRUE(pairing(QStringLiteral("asked")));
        refuse();
        ASSERT_TRUE(pairing(QStringLiteral("none")));
        engine->move(kPhone, 2);
        ASSERT_TRUE(pairing(QStringLiteral("asking")));
        engine->calls.clear();
        EXPECT_EQ(call(QStringLiteral("AnswerPairing"), {kPhone, true, kCode}), QString());
        EXPECT_TRUE(pairing(QStringLiteral("paired")));
        EXPECT_FALSE(called("unpair"));

        // The device's yes is here, not read yet.
        engine->move(kPhone, 0);
        ASSERT_TRUE(pairing(QStringLiteral("none")));
        EXPECT_EQ(call(QStringLiteral("RequestPairing"), {kPhone}), QString());
        ASSERT_TRUE(pairing(QStringLiteral("asked")));
        engine->calls.clear();
        engine->silent = QStringLiteral("GetAll"); // the state is asked for, and does not come
        engine->move(kPhone, 3);
        ASSERT_TRUE(waitFor([&called] { return called("GetAll"); }));
        refuse();
        EXPECT_TRUE(waitFor([&] { return called("unpair") && no.isEmpty(); }));
        EXPECT_FALSE(called("cancelPairing"));
    }

    TEST_F(OnABus, OneQuestionAtATimeToADevice) {
        start();
        ASSERT_TRUE(waitFor([this] { return !shown().isEmpty(); }));
        engine->refuseOnce = QStringLiteral("requestPairing");
        QStringList answers;
        client->requestPairing(kPhone, [&answers](const QString& error) { answers << error; });
        client->requestPairing(kPhone, [&answers](const QString& error) { answers << error; });
        ASSERT_TRUE(waitFor([&answers] { return answers.size() == 2; }));
        EXPECT_FALSE(answers.contains(QString()));
        engine->move(kPhone, 3);
        EXPECT_FALSE(waitFor([this] { return engine->states.value(kPhone).values().contains(true); }, 300));
    }

    // The device takes its question back, or asks another one, while our yes is being written.
    TEST_F(OnABus, AYesIsForTheQuestionThatWasRead) {
        start();
        ASSERT_TRUE(waitFor([this] { return !shown().isEmpty(); }));
        client->setUnlocked(true);
        for (const bool again : {false, true}) {
            // Asked from here, then gone before its answer: a yes has everything to write.
            EXPECT_EQ(call(QStringLiteral("RequestPairing"), {kPhone}), QString());
            ASSERT_TRUE(pairing(QStringLiteral("asked")));
            auto away = engine->peers.take(kPhone);
            engine->say(kPhone, QStringLiteral("org.kde.kdeconnect.device"), QStringLiteral("reachableChanged"), {false});
            ASSERT_TRUE(waitFor([this] { return shown().isEmpty(); }));
            away.state = 0;
            engine->peers.insert(kPhone, away);
            engine->move(kPhone, 0);
            ASSERT_TRUE(pairing(QStringLiteral("none")));
            engine->move(kPhone, 2);
            ASSERT_TRUE(pairing(QStringLiteral("asking")));
            engine->sets  = 0;
            engine->onSet = [this, again](int n) {
                if (n != 2)
                    return;
                engine->move(kPhone, 0);
                if (again) {
                    engine->code = QStringLiteral("11112222");
                    engine->move(kPhone, 2);
                }
            };
            EXPECT_EQ(call(QStringLiteral("AnswerPairing"), {kPhone, true, kCode}), QStringLiteral("Unknown"));
            EXPECT_GT(engine->sets, 2);
            EXPECT_FALSE(engine->acts().last().endsWith(QLatin1String(" acceptPairing")));
            ASSERT_TRUE(pairing(again ? QStringLiteral("asking") : QStringLiteral("none")));
            engine->onSet = {};
        }
        EXPECT_EQ(call(QStringLiteral("AnswerPairing"), {kPhone, true, QStringLiteral("11112222")}), QString());
        ASSERT_TRUE(pairing(QStringLiteral("paired")));
    }

    // Yes to one code is not yes to the one that took its place while the person was reading.
    TEST_F(OnABus, AnswersTheCodeThatWasCompared) {
        start();
        ASSERT_TRUE(waitFor([this] { return !shown().isEmpty(); }));
        engine->move(kPhone, 2);
        ASSERT_TRUE(pairing(QStringLiteral("asking")));
        for (const QString& other : {QStringLiteral("00000000"), QString()})
            EXPECT_EQ(call(QStringLiteral("AnswerPairing"), {kPhone, true, other}), QStringLiteral("Unknown"));
        EXPECT_EQ(engine->peers.value(kPhone).state, 2);
        EXPECT_EQ(call(QStringLiteral("AnswerPairing"), {kPhone, true, kCode}), QString());
        ASSERT_TRUE(pairing(QStringLiteral("paired")));
    }

    // The codes differ: the device that accepted is unpaired, and nothing of it is left.
    TEST_F(OnABus, ADeviceWithAnotherCodeIsUnpaired) {
        start();
        ASSERT_TRUE(waitFor([this] { return !shown().isEmpty(); }));
        EXPECT_EQ(call(QStringLiteral("RequestPairing"), {kPhone}), QString());
        ASSERT_TRUE(pairing(QStringLiteral("asked")));
        engine->move(kPhone, 3);
        ASSERT_TRUE(pairing(QStringLiteral("confirming")));
        EXPECT_EQ(call(QStringLiteral("AnswerPairing"), {kPhone, false, QString()}), QString());
        ASSERT_TRUE(pairing(QStringLiteral("none")));
        EXPECT_TRUE(engine->acts().last().endsWith(QStringLiteral(" unpair")));
        EXPECT_FALSE(engine->states.value(kPhone).values().contains(true));
        EXPECT_FALSE(Grants(m_dir.path()).unconfirmed(kPhone));
    }

    // The service started again before the answer: there is no code left to show, so the pairing does not stand.
    TEST_F(OnABus, APairingWithoutItsCodeDoesNotStand) {
        ASSERT_TRUE(Grants(m_dir.path()).expect(kPhone));
        engine->peers[kPhone].state = 3;
        start();
        ASSERT_TRUE(waitFor([this] { return engine->peers.value(kPhone).state == 0; }));
        ASSERT_TRUE(pairing(QStringLiteral("none")));
        EXPECT_FALSE(engine->states.value(kPhone).values().contains(true));
        EXPECT_FALSE(Grants(m_dir.path()).unconfirmed(kPhone));
    }

    TEST_F(OnABus, TwoPhonesOfTheSameNameAreToldApartEverywhere) {
        const QString second = QStringLiteral("1111222233334444aaaabbbbccccdddd"), stranger = QStringLiteral("9999888877776666555544443333abcd");
        engine->peers[kPhone] = {QStringLiteral("Pixel 9"), QStringLiteral("phone"), 3, true};
        start();
        const auto name = [this](const QString& id) { return shown(id).value(QLatin1String("name")).toString(); };
        ASSERT_TRUE(waitFor([&] { return name(kPhone) == QStringLiteral("Pixel 9"); }));
        // One that only announces itself changes nothing to the name of the person's own, and is the one that is marked.
        engine->peers.insert(stranger, {QStringLiteral("pixel 9"), QStringLiteral("phone"), 0, true});
        engine->move(stranger, 0);
        EXPECT_TRUE(waitFor([&] { return name(stranger) == QStringLiteral("pixel 9 (abcd)"); })) << name(stranger).toStdString();
        EXPECT_EQ(name(kPhone), QStringLiteral("Pixel 9"));
        // Two that are paired: both are, in Settings, in the shell and in what is said of them.
        engine->peers.insert(second, {QStringLiteral("Pixel 9"), QStringLiteral("phone"), 3, true});
        engine->move(second, 3);
        EXPECT_TRUE(waitFor([&] { return name(second) == QStringLiteral("Pixel 9 (dddd)") && name(kPhone) == QStringLiteral("Pixel 9 (cdef)"); })) << name(kPhone).toStdString() << ", " << name(second).toStdString();
        ASSERT_TRUE(client->device(second));
        EXPECT_EQ(client->device(second)->ownName, QStringLiteral("Pixel 9"));
        // Renamed on one of them, or unpaired: the other has its own name again.
        engine->peers[second].name = QStringLiteral("Ama's");
        engine->say(second, QStringLiteral("org.kde.kdeconnect.device"), QStringLiteral("nameChanged"), {QStringLiteral("Ama's")});
        EXPECT_TRUE(waitFor([&] { return name(second) == QStringLiteral("Ama's") && name(kPhone) == QStringLiteral("Pixel 9"); }));
        engine->peers[second].name = QStringLiteral("Pixel 9");
        engine->say(second, QStringLiteral("org.kde.kdeconnect.device"), QStringLiteral("nameChanged"), {QStringLiteral("Pixel 9")});
        EXPECT_TRUE(waitFor([&] { return name(kPhone) == QStringLiteral("Pixel 9 (cdef)"); }));
        engine->move(second, 0);
        EXPECT_TRUE(waitFor([&] { return name(kPhone) == QStringLiteral("Pixel 9") && name(second) == QStringLiteral("Pixel 9 (dddd)"); }));
    }

    // One notice at a time, and a few devices that wait.
    TEST_F(OnABus, ManyDevicesThatAskAreToldOneAtATime) {
        QStringList ids{kPhone};
        for (int i = 1; i < Engine::kMaxAsking + 2; ++i) {
            ids.append(QStringLiteral("%1").arg(i, 32, 10, QLatin1Char('0')));
            engine->peers.insert(ids.last(), {QStringLiteral("Device %1").arg(i), QStringLiteral("phone"), 0, true});
        }
        start();
        ASSERT_TRUE(waitFor([&] { return state().value(QLatin1String("devices")).toArray().size() == ids.size(); }));
        for (int i = 0; i < Engine::kMaxAsking; ++i) {
            engine->move(ids.at(i), 2);
            ASSERT_TRUE(waitFor([&] { return shown(ids.at(i)).value(QLatin1String("pairing")).toString() == QLatin1String("asking"); }));
        }
        ASSERT_TRUE(waitFor([this] { return server.shown.size() == 1; }));
        engine->move(ids.last(), 2);
        ASSERT_TRUE(waitFor([&] { return engine->peers.value(ids.last()).state == 0; }));
        EXPECT_TRUE(engine->states.value(ids.last()).isEmpty()); // refused before anything was written for it
        EXPECT_FALSE(waitFor([this] { return server.shown.size() > 1; }, 300));

        // The first has its answer: the next one is told.
        EXPECT_EQ(call(QStringLiteral("AnswerPairing"), {kPhone, false, QString()}), QString());
        ASSERT_TRUE(waitFor([this] { return server.shown.size() == 2; }));
        EXPECT_EQ(server.closed, QList<uint>{1u});
        EXPECT_EQ(server.shown.at(1).value(3).toString(), QStringLiteral("“Device 1” wants to pair"));
        // Closed by the person, it does not come back; the last one is told once this one ended.
        serverSays("NotificationClosed", {2u, 2u});
        EXPECT_FALSE(waitFor([this] { return server.shown.size() > 2; }, 200));
        engine->move(ids.at(1), 0);
        ASSERT_TRUE(waitFor([this] { return server.shown.size() == 3; }));
        EXPECT_EQ(server.closed, QList<uint>{1u});
        EXPECT_EQ(server.shown.at(2).value(3).toString(), QStringLiteral("“Device 2” wants to pair"));
    }

    TEST_F(OnABus, NothingIsAskedWhenThePolicyCannotBeWritten) {
        engine->forgets = true;
        start();
        ASSERT_TRUE(waitFor([this] { return !shown().isEmpty(); }));
        EXPECT_EQ(call(QStringLiteral("RequestPairing"), {kPhone}), QStringLiteral("Failed"));
        EXPECT_FALSE(engine->acts().last().endsWith(QStringLiteral(" requestPairing")));
        EXPECT_EQ(engine->peers.value(kPhone).state, 0);
        EXPECT_FALSE(Grants(m_dir.path()).unconfirmed(kPhone));
    }

    TEST_F(OnABus, ADeviceThatAsksIsAnsweredInThePaneOnly) {
        start();
        ASSERT_TRUE(waitFor([this] { return !shown().isEmpty(); }));
        engine->peers[kPhone].name = QStringLiteral("<b>Ama\u202E</b>");
        engine->move(kPhone, 2);
        ASSERT_TRUE(waitFor([this] { return !server.shown.isEmpty(); }));
        const QVariantList notice = server.shown.first();
        EXPECT_EQ(notice.value(3).toString(), QStringLiteral("“<b>Ama</b>” wants to pair"));
        EXPECT_EQ(notice.value(5).toStringList(), (QStringList{QStringLiteral("default"), QStringLiteral("Open Connect")}));
        EXPECT_EQ(engine->states.value(kPhone), policyFor({}, {})); // written before anyone answers

        QDBusMessage click = QDBusMessage::createSignal(QStringLiteral("/org/freedesktop/Notifications"), QStringLiteral("org.freedesktop.Notifications"), QStringLiteral("ActionInvoked"));
        click.setArguments({1u, QStringLiteral("default")});
        m_engineBus->send(click);
        ASSERT_TRUE(waitFor([this] { return !launched.isEmpty(); }));
        EXPECT_EQ(launched.first(), (QStringList{QStringLiteral("grassfield-settings"), QStringLiteral("--section=connect")}));
        EXPECT_EQ(engine->peers.value(kPhone).state, 2);

        EXPECT_EQ(call(QStringLiteral("AnswerPairing"), {kPhone, true, kCode}), QString());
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
        EXPECT_EQ(call(QStringLiteral("AnswerPairing"), {kPhone, false, QString()}), QString());
        ASSERT_TRUE(pairing(QStringLiteral("none")));
        EXPECT_EQ(shown().value(QLatin1String("failure")).toString(), QString());
    }

    // Settings reads the state as soon as its question was taken: it has to find it there, whenever the engine's own signal comes.
    TEST_F(OnABus, AQuestionThatWasTakenIsInTheVeryNextState) {
        engine->late = true;
        start();
        ASSERT_TRUE(waitFor([this] { return !shown().isEmpty(); }));
        EXPECT_EQ(call(QStringLiteral("RequestPairing"), {kPhone}), QString());
        const QJsonObject asked = shown();
        EXPECT_EQ(asked.value(QLatin1String("pairing")).toString(), QStringLiteral("asked"));
        EXPECT_EQ(asked.value(QLatin1String("code")).toString(), QStringLiteral("D8A69204"));
        EXPECT_EQ(engine->states.value(kPhone), closedPolicy({})); // and nothing is open for it

        // Refused before anyone could look: that is the answer, and nothing of the question is left.
        EXPECT_EQ(call(QStringLiteral("AnswerPairing"), {kPhone, false, QString()}), QString());
        ASSERT_TRUE(pairing(QStringLiteral("none")));
        engine->refusesAtOnce = true;
        EXPECT_EQ(call(QStringLiteral("RequestPairing"), {kPhone}), QString());
        const QJsonObject refused = shown();
        EXPECT_EQ(refused.value(QLatin1String("pairing")).toString(), QStringLiteral("none"));
        EXPECT_EQ(refused.value(QLatin1String("failure")).toString(), QStringLiteral("refused"));
        EXPECT_FALSE(Grants(m_dir.path()).unconfirmed(kPhone));
    }

    TEST_F(OnABus, ADevicePairedElsewhereIsClosedAtOnce) {
        start();
        ASSERT_TRUE(waitFor([this] { return !shown().isEmpty(); }));
        engine->move(kPhone, 3);
        ASSERT_TRUE(waitFor([this] { return engine->states.value(kPhone).size() == 33; }));
        EXPECT_FALSE(engine->states.value(kPhone).value(QStringLiteral("kdeconnect_mousepad"), true));
    }

    TEST_F(OnABus, ChangesAPermissionAndRefusesTheRest) {
        engine->peers[kPhone].state = 3;
        start();
        ASSERT_TRUE(waitFor([this] { return engine->states.value(kPhone).size() == 33; }));
        EXPECT_EQ(call(QStringLiteral("SetPermission"), {kPhone, QStringLiteral("media"), false}), QString());
        EXPECT_FALSE(engine->states.value(kPhone).value(QStringLiteral("kdeconnect_mpriscontrol"), true));
        EXPECT_FALSE(engine->states.value(kPhone).value(QStringLiteral("kdeconnect_mprisremote"), true));
        EXPECT_FALSE(shown().value(QLatin1String("allowed")).toObject().value(QLatin1String("media")).toBool(true));

        EXPECT_EQ(call(QStringLiteral("SetPermission"), {kPhone, QStringLiteral("mousepad"), true}), QStringLiteral("Unknown"));
        EXPECT_EQ(call(QStringLiteral("SetPermission"), {kLaptop, QStringLiteral("media"), true}), QStringLiteral("Unknown"));
        EXPECT_EQ(call(QStringLiteral("RequestPairing"), {kPhone}), QStringLiteral("Unknown"));
        EXPECT_EQ(call(QStringLiteral("AnswerPairing"), {kPhone, true, kCode}), QStringLiteral("Unknown"));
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
        const QStringList files{m_dir.path() + QStringLiteral("/Downloads/a <1>.txt"), m_dir.path() + QStringLiteral("/Downloads/b.txt")};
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

        // The address of a file that was here before is not a file that came.
        writeFile(m_dir.path() + QStringLiteral("/home/Documents/Report.pdf"), "%PDF-1.4");
        engine->say(kPhone, share, received, {QUrl::fromLocalFile(m_dir.path() + QStringLiteral("/home/Documents/Report.pdf")).toString()}, plugin);
        EXPECT_FALSE(waitFor([this] { return server.shown.size() > 2; }, Notices::kTogetherMs + 200));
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

    // Seen on a slow computer: the text of the failure was shown as the computer's name.
    TEST_F(OnABus, WhatTheEngineDidNotAnswerIsAskedAgain) {
        engine->addresses = {QStringLiteral("192.168.1.9")};
        engine->refuse    = {QStringLiteral("announcedName"), QStringLiteral("devices"), QStringLiteral("Get")};
        start();
        EXPECT_FALSE(waitFor([this] { return !state().value(QLatin1String("name")).toString().isEmpty(); }, 300));
        // The list that was not read is not written over.
        EXPECT_EQ(call(QStringLiteral("AddAddress"), {QStringLiteral("192.168.1.20")}), QStringLiteral("Failed"));
        EXPECT_EQ(engine->addresses, QStringList{QStringLiteral("192.168.1.9")});

        engine->refuse.clear();
        EXPECT_TRUE(waitFor([this] { return state().value(QLatin1String("name")).toString() == QLatin1String("ama-laptop") && !shown().isEmpty(); }, Engine::kAskAgainMs + 3000));
        ASSERT_TRUE(waitFor([this] { return !state().value(QLatin1String("addresses")).toArray().isEmpty(); }));
        EXPECT_EQ(call(QStringLiteral("AddAddress"), {QStringLiteral("192.168.1.20")}), QString());
        EXPECT_EQ(engine->addresses, (QStringList{QStringLiteral("192.168.1.9"), QStringLiteral("192.168.1.20")}));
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

    // ---- the phone's notifications --------------------------------------------------------------------------------------------------

    QVariantMap message(const QString& key, const QString& title, const QString& text, bool answered = true) {
        return {{QStringLiteral("internalId"), key},    {QStringLiteral("appName"), QStringLiteral("WhatsApp")}, {QStringLiteral("title"), title},
                {QStringLiteral("text"), text},         {QStringLiteral("dismissable"), true},                   {QStringLiteral("silent"), false},
                {QStringLiteral("hasIcon"), false},     {QStringLiteral("iconPath"), QString()},                 {QStringLiteral("isConversation"), false},
                {QStringLiteral("replyId"), answered ? QStringLiteral("r-") + key : QString()}};
    }

    TEST(PhoneNotes, ReadsWhatThePhoneSays) {
        QVariantMap said = message(QStringLiteral("k"), QStringLiteral(" Kofi\u202E "), QStringLiteral("Hello\n\n<b>you</b>"));
        const auto  note = noteText(said);
        ASSERT_TRUE(note);
        EXPECT_EQ(note->title, QStringLiteral("Kofi"));
        EXPECT_EQ(note->body, QStringLiteral("Hello\n<b>you</b>"));
        said[QStringLiteral("isConversation")] = true;
        said[QStringLiteral("text")]           = QStringLiteral("<b>Kofi</b>\nHello &amp; &lt;welcome&gt;<br/><b>Ada</b>\nThanks &amp;lt;<br/>");
        EXPECT_EQ(noteText(said)->body, QStringLiteral("Kofi: Hello & <welcome>\nAda: Thanks &lt;"));
        said[QStringLiteral("title")] = QString();
        EXPECT_EQ(noteText(said)->title, QStringLiteral("WhatsApp"));
        said[QStringLiteral("text")] = QString();
        EXPECT_FALSE(noteText(said));
        EXPECT_FALSE(noteText({}));
        EXPECT_LE(cleanLines(QString(9000, QLatin1Char('a')) + QStringLiteral("\nb"), 2000, 24).size(), 2000);
        EXPECT_EQ(cleanLines(QStringLiteral("a\nb\nc"), 100, 2), QStringLiteral("a\nb"));
    }

    TEST_F(OnABus, AMessageIsAnsweredFromItsNotification) {
        paired();
        engine->post(QStringLiteral("1"), message(QStringLiteral("a"), QStringLiteral("Kofi"), QStringLiteral("Are you <there>?")));
        ASSERT_TRUE(waitFor([this] { return server.shown.size() == 1; }));
        const QVariantList shown = server.shown.first();
        const QVariantMap  hints = qdbus_cast<QVariantMap>(shown.value(6));
        EXPECT_EQ(shown.value(0).toString(), QStringLiteral("WhatsApp"));
        EXPECT_EQ(shown.value(3).toString(), QStringLiteral("Kofi"));
        EXPECT_EQ(shown.value(4).toString(), QStringLiteral("Are you &lt;there&gt;?"));
        EXPECT_EQ(shown.value(5).toStringList(), (QStringList{QStringLiteral("inline-reply"), QStringLiteral("Reply")}));
        EXPECT_EQ(hints.value(QStringLiteral("x-kde-origin-name")).toString(), QStringLiteral("Ama's phone"));
        EXPECT_EQ(hints.value(QStringLiteral("x-kdeconnect-source-device")).toString(), QStringLiteral("Ama's phone"));
        EXPECT_EQ(hints.value(QStringLiteral("x-kde-reply-placeholder-text")).toString(), QStringLiteral("Reply to Kofi"));
        EXPECT_TRUE(hints.value(QStringLiteral("resident")).toBool());

        // A failure says so and leaves the message there.
        engine->refuse.insert(QStringLiteral("sendReply"));
        serverSays("NotificationReplied", {1u, QStringLiteral("On my way")});
        ASSERT_TRUE(waitFor([this] { return server.shown.size() == 2; }));
        EXPECT_EQ(server.shown.at(1).value(3).toString(), QStringLiteral("Your reply to Kofi was not sent"));
        EXPECT_EQ(qdbus_cast<QVariantMap>(server.shown.at(1).value(6)).value(QStringLiteral("x-kde-origin-name")).toString(), QStringLiteral("Ama's phone"));
        EXPECT_TRUE(server.closed.isEmpty());

        engine->refuse.clear();
        engine->replies.clear();
        serverSays("NotificationReplied", {1u, QStringLiteral("  ")});
        serverSays("NotificationReplied", {99u, QStringLiteral("nobody")});
        serverSays("NotificationReplied", {1u, QStringLiteral(" On my way\n")});
        ASSERT_TRUE(waitFor([this] { return server.closed == QList<uint>{1u}; }));
        EXPECT_EQ(engine->replies, QStringList{QStringLiteral("r-a On my way")});
        // The server says that it closed: not a reason to dismiss it on the phone.
        serverSays("NotificationClosed", {1u, 3u});
        // The phone's app posts the conversation again with the answer in it: nothing new.
        engine->post(QStringLiteral("1"), message(QStringLiteral("a"), QStringLiteral("Kofi"), QStringLiteral("Are you there?\nYou: On my way")), true);
        EXPECT_FALSE(waitFor([this] { return server.shown.size() > 2; }, 300));
        EXPECT_FALSE(engine->acts().join(QLatin1Char(' ')).contains(QStringLiteral(" dismiss")));
    }

    TEST_F(OnABus, ANotificationFollowsThePhone) {
        paired();
        QVariantMap old = message(QStringLiteral("old"), QStringLiteral("Seen"), QStringLiteral("already"));
        old[QStringLiteral("silent")] = true;
        engine->post(QStringLiteral("1"), old);
        engine->post(QStringLiteral("2"), message(QStringLiteral("b"), QStringLiteral("News"), QStringLiteral("one"), false));
        ASSERT_TRUE(waitFor([this] { return server.shown.size() == 1; }));
        EXPECT_TRUE(server.shown.first().value(5).toStringList().isEmpty());
        EXPECT_FALSE(qdbus_cast<QVariantMap>(server.shown.first().value(6)).contains(QStringLiteral("resident")));
        ASSERT_TRUE(waitFor([this] { return client->device(kPhone) != nullptr; }));

        engine->post(QStringLiteral("2"), message(QStringLiteral("b"), QStringLiteral("News"), QStringLiteral("two"), false), true);
        ASSERT_TRUE(waitFor([this] { return server.shown.size() == 2; }));
        EXPECT_EQ(server.shown.at(1).value(1).toUInt(), 1u); // the same one, changed
        engine->post(QStringLiteral("2"), message(QStringLiteral("b"), QStringLiteral("News"), QStringLiteral("two"), false), true);
        EXPECT_FALSE(waitFor([this] { return server.shown.size() > 2; }, 200));

        // The phone goes and comes back with a new number for the same one: dismissed here, it is dismissed there.
        engine->reach(kPhone, false);
        ASSERT_TRUE(waitFor([this] { return !client->device(kPhone)->reachable; }));
        engine->reach(kPhone, true);
        QVariantMap back = message(QStringLiteral("b"), QStringLiteral("News"), QStringLiteral("two"), false);
        back[QStringLiteral("silent")] = true;
        engine->post(QStringLiteral("7"), back);
        ASSERT_TRUE(waitFor([this] { return !engine->calls.filter(QStringLiteral("/notifications/7 GetAll")).isEmpty(); }));
        waitFor([] { return false; }, 50);
        serverSays("NotificationClosed", {1u, 2u});
        ASSERT_TRUE(waitFor([this] { return !engine->calls.filter(QStringLiteral("/notifications/7 dismiss")).isEmpty(); }));

        // Dismissed on the phone, it leaves here.
        engine->post(QStringLiteral("8"), message(QStringLiteral("c"), QStringLiteral("Bank"), QStringLiteral("x"), false));
        ASSERT_TRUE(waitFor([this] { return server.shown.size() == 3; }));
        waitFor([] { return false; }, 50);
        engine->takeAway(QStringLiteral("8"));
        ASSERT_TRUE(waitFor([this] { return server.closed == QList<uint>{3u}; }));

        // The permission taken away takes what it showed with it.
        engine->post(QStringLiteral("9"), message(QStringLiteral("d"), QStringLiteral("Chat"), QStringLiteral("y"), false));
        ASSERT_TRUE(waitFor([this] { return server.shown.size() == 4; }));
        waitFor([] { return false; }, 50);
        EXPECT_EQ(call(QStringLiteral("SetPermission"), {kPhone, QStringLiteral("notifications"), false}), QString());
        EXPECT_TRUE(waitFor([this] { return server.closed.contains(4u); }));
    }

    // ---- the shell --------------------------------------------------------------------------------------------------------------

    TEST(ShellRequest, OnlyWhatIsKnown) {
        const QByteArray id = kPhone.toLatin1();
        EXPECT_TRUE(shellRequest(R"({"type":"hello","v":"connect/1"})"));
        EXPECT_FALSE(shellRequest(R"({"type":"hello","v":"connect/2"})"));
        EXPECT_FALSE(shellRequest(R"({"type":"lock"})"));
        EXPECT_FALSE(shellRequest(R"({"type":"lock","locked":0})"));
        EXPECT_FALSE(shellRequest(R"({"type":"lock","locked":false})")->locked);
        EXPECT_FALSE(shellRequest(R"({"type":"lock","locked":false})")->authorizing);
        EXPECT_TRUE(shellRequest(R"({"type":"lock","locked":false,"authorizing":true})")->authorizing);
        EXPECT_EQ(shellRequest(R"({"type":"copied","pid":42})")->pid, 42);
        EXPECT_EQ(shellRequest("{\"type\":\"ring\",\"seq\":3,\"device\":\"" + id + "\"}")->seq, 3);
        EXPECT_FALSE(shellRequest("{\"type\":\"ring\",\"seq\":-3,\"device\":\"" + id + "\"}"));
        EXPECT_FALSE(shellRequest(R"({"type":"ring","device":"../../x"})"));
        EXPECT_EQ(shellRequest("{\"type\":\"write\",\"seq\":3,\"device\":\"" + id + R"(","number":"112","text":"Hi"})")->text, QStringLiteral("Hi"));
        EXPECT_TRUE(shellRequest(R"({"type":"write","seq":3,"device":"AA:BB:CC:DD:EE:0F","number":"112","text":"Hi"})"));
        EXPECT_FALSE(shellRequest(R"({"type":"write","seq":3,"device":"../x","number":"112","text":"Hi"})"));
        EXPECT_FALSE(shellRequest(R"({"type":"write","seq":3,"device":"AA:BB:CC:DD:EE:0F","number":")" + QByteArray("1").leftJustified(321, '1') + R"("})"));
        EXPECT_FALSE(shellRequest(R"({"type":"ongoing-action","id":"0123456789abcdef","action":"Stop it"})"));
        EXPECT_TRUE(shellRequest(R"({"type":"ongoing-action","id":"0123456789abcdef","action":"stop"})"));
        for (const char* bad : {"", "[]", "{", "\"hello\"", R"({"type":"unlock"})"})
            EXPECT_FALSE(shellRequest(bad)) << bad;
    }

    // The files held in the menu bar: whole or not at all.
    TEST(ShellRequest, FilesToSendAreRead) {
        const auto files = [](const QByteArray& paths) { return shellRequest("{\"type\":\"send-files\",\"seq\":4,\"device\":\"" + kPhone.toLatin1() + "\",\"paths\":" + paths + "}"); };
        ASSERT_TRUE(files(R"(["/home/me/a b.txt","/home/me/été"])"));
        EXPECT_EQ(files(R"(["/home/me/a b.txt","/home/me/été"])")->paths, (QStringList{QStringLiteral("/home/me/a b.txt"), QStringLiteral("/home/me/été")}));
        EXPECT_EQ(files(R"(["/a"])")->seq, 4);
        for (const char* bad : {"[]", "\"/a\"", R"(["a"])", R"(["/a",""])", R"(["/a","file:///b"])", R"(["/a",7])", "null"})
            EXPECT_FALSE(files(bad)) << bad;
        QByteArray many = "[\"/0\"";
        for (int i = 1; i < ShellLink::kMaxFiles; i++)
            many += ",\"/" + QByteArray::number(i) + '"';
        EXPECT_TRUE(files(many + "]"));
        EXPECT_FALSE(files(many + ",\"/more\"]"));
        EXPECT_FALSE(shellRequest(R"({"type":"send-files","seq":4,"device":"../x","paths":["/a"]})"));
    }

    // Between two Grassfield computers (lot C4).
    TEST(ShellRequest, WhatIsOpenIsRead) {
        const QByteArray id   = kPhone.toLatin1();
        const auto       take = shellRequest("{\"type\":\"take\",\"device\":\"" + id + R"(","id":"0123456789abcdef","items":[2,0,"x"]})");
        ASSERT_TRUE(take);
        EXPECT_EQ(take->items, (QList<int>{2, 0, -1})); // -1: nothing has that number
        EXPECT_FALSE(shellRequest("{\"type\":\"take\",\"device\":\"" + id + R"(","id":"../x","items":[0]})"));
        EXPECT_FALSE(shellRequest(R"({"type":"take","device":"x","id":"0123456789abcdef","items":[0]})"));
        const auto window = shellRequest("{\"type\":\"continue\",\"device\":\"" + id + R"(","window":{"app":"mpv","name":"mpv","title":"A film","pid":7,"url":"file:///a.mkv"}})");
        ASSERT_TRUE(window);
        EXPECT_EQ(window->window.pid, 7);
        EXPECT_EQ(window->window.url, QStringLiteral("file:///a.mkv"));
        // A page, as a browser's address bar gives it: "|" stays as it is there. Nothing but the web, and no password in it.
        const auto page = [&id](const QByteArray& url) { return shellRequest("{\"type\":\"page\",\"device\":\"" + id + "\",\"url\":\"" + url + "\"}"); };
        ASSERT_TRUE(page("https://example.org/a?f=A|B&c=caf%C3%A9#top"));
        EXPECT_EQ(page("https://example.org/a?f=A|B&c=caf%C3%A9#top")->url, QStringLiteral("https://example.org/a?f=A%7CB&c=caf%C3%A9#top"));
        EXPECT_EQ(page("http://caf\u00e9.example/")->url, QStringLiteral("http://xn--caf-dma.example/"));
        for (const QByteArray& bad : {QByteArray("file:///etc/hosts"), QByteArray("javascript:alert(1)"), QByteArray("tel:112"), QByteArray("intent://x#Intent;end"), QByteArray("https://"),
                                      QByteArray("https://me:secret@example.org/"), QByteArray("grassfield-connect:abc"), QByteArray(""), "https://example.org/" + QByteArray(4100, 'a')})
            EXPECT_EQ(page(bad)->url, QString()) << bad.left(40).toStdString();
        const auto open = shellRequest(R"({"type":"windows","id":"0123456789abcdef","desktops":[{"name":"Work","windows":[{"app":"a","title":"t","pid":1},{"app":"b"}]},{"name":""}]})");
        ASSERT_TRUE(open);
        ASSERT_EQ(open->desktops.size(), 2);
        EXPECT_EQ(open->desktops.first().windows.size(), 2);
        EXPECT_FALSE(shellRequest(R"({"type":"windows","id":"x","desktops":[]})"));
        const QByteArray desktop = R"({"name":"","windows":[]},)";
        EXPECT_EQ(shellRequest(R"({"type":"people","seq":4,"words":"ewa m"})")->words, QStringLiteral("ewa m"));
        const auto placed = shellRequest(R"({"type":"call","seq":5,"phone":"AA:BB:CC:DD:EE:0F","number":"699"})");
        ASSERT_TRUE(placed);
        EXPECT_EQ(placed->phone + placed->words, QStringLiteral("AA:BB:CC:DD:EE:0F699"));
        EXPECT_FALSE(shellRequest("{\"type\":\"call\",\"phone\":\"" + id + R"(","number":"699"})"));
        EXPECT_FALSE(shellRequest(R"({"type":"windows","id":"0123456789abcdef","desktops":[)" + desktop.repeated(kMaxPeerDesktops) + R"({"name":""}]})"));
    }

    // The shell's end of the socket.
    class FakeShell {
      public:
        explicit FakeShell(const QString& path) { m_socket.connectToServer(path); }
        void say(const QByteArray& line) { m_socket.write(line + '\n'); }
        bool hello() {
            say(R"({"type":"hello","v":"connect/1"})");
            return last(QStringLiteral("state"));
        }
        // The last line of a type once one has come and `matches` it.
        bool last(const QString& type, const std::function<bool(const QJsonObject&)>& matches = {}) {
            return waitFor([&] {
                read();
                return lines.contains(type) && (!matches || matches(lines.value(type)));
            });
        }
        // Whether a line of the type came in the next `ms`.
        bool hears(const QString& type, int ms) {
            const bool heard = waitFor([&] {
                read();
                return lines.contains(type);
            }, ms);
            return heard;
        }
        bool connected() const { return m_socket.state() == QLocalSocket::ConnectedState; }
        QHash<QString, QJsonObject> lines;

      private:
        void read() {
            m_buffer += m_socket.readAll();
            while (m_buffer.contains('\n')) {
                const QJsonObject line = QJsonDocument::fromJson(m_buffer.left(m_buffer.indexOf('\n'))).object();
                m_buffer.remove(0, m_buffer.indexOf('\n') + 1);
                lines[line.value(QLatin1String("type")).toString()] = line;
            }
        }
        QLocalSocket m_socket;
        QByteArray   m_buffer;
    };

    TEST_F(OnABus, TellsTheShellAboutThePairedDevicesOnly) {
        engine->peers.insert(kLaptop, {QStringLiteral("Stranger"), QStringLiteral("laptop"), 0, true});
        paired();
        const QString path = m_dir.path() + QStringLiteral("/run/connect.sock");
        EXPECT_TRUE(QFile::exists(m_dir.path() + QStringLiteral("/run/connect-ready")));
        EXPECT_EQ(QFile::permissions(path) & (QFile::ReadGroup | QFile::ReadOther | QFile::WriteGroup | QFile::WriteOther), QFile::Permissions());
        FakeShell first(path);
        ASSERT_TRUE(first.hello());
        const QJsonArray devices = first.lines.value(QStringLiteral("state")).value(QLatin1String("devices")).toArray();
        ASSERT_EQ(devices.size(), 1);
        EXPECT_EQ(devices.first().toObject().value(QLatin1String("name")).toString(), QStringLiteral("Ama's phone"));
        EXPECT_EQ(devices.first().toObject().value(QLatin1String("battery")).toInt(), 64);
        const auto can = [](const QJsonArray& list) {
            QStringList out;
            for (const QJsonValue& one : list.first().toObject().value(QLatin1String("can")).toArray())
                out.append(one.toString());
            return out;
        };
        EXPECT_EQ(can(devices), (QStringList{QStringLiteral("ring"), QStringLiteral("files"), QStringLiteral("browse")}));
        // Its messages and its files are offered while they are allowed, and no longer.
        EXPECT_EQ(call(QStringLiteral("SetPermission"), {kPhone, QStringLiteral("messages"), true}), QString());
        EXPECT_EQ(call(QStringLiteral("SetPermission"), {kPhone, QStringLiteral("browse"), false}), QString());
        EXPECT_TRUE(first.last(QStringLiteral("state"), [&can](const QJsonObject& state) {
            return can(state.value(QLatin1String("devices")).toArray()) == QStringList{QStringLiteral("ring"), QStringLiteral("files"), QStringLiteral("messages")};
        }));

        first.say("{\"type\":\"ring\",\"seq\":5,\"device\":\"" + kPhone.toLatin1() + "\"}");
        ASSERT_TRUE(first.last(QStringLiteral("answer"), [](const QJsonObject& a) { return a.value(QLatin1String("seq")).toInt() == 5; }));
        EXPECT_EQ(first.lines.value(QStringLiteral("answer")).value(QLatin1String("error")).toString(), QString());
        first.say("{\"type\":\"ring\",\"seq\":6,\"device\":\"" + kLaptop.toLatin1() + "\"}");
        ASSERT_TRUE(first.last(QStringLiteral("answer"), [](const QJsonObject& a) { return a.value(QLatin1String("error")).toString() == QLatin1String("unknown"); }));

        // One shell; and one that talks nonsense is sent away.
        FakeShell second(path);
        EXPECT_TRUE(waitFor([&second] { return !second.connected(); }));
        EXPECT_TRUE(first.connected());
        for (int i = 0; i <= ShellLink::kMaxBadLines; ++i)
            first.say("nonsense");
        EXPECT_TRUE(waitFor([&first] { return !first.connected(); }));
        link.reset();
        EXPECT_FALSE(QFile::exists(m_dir.path() + QStringLiteral("/run/connect-ready")));
    }

    TEST_F(OnABus, TheClipboardIsOpenOnlyWhileTheSessionIsUnlocked) {
        const QString plugin = QStringLiteral("kdeconnect_clipboard");
        paired();
        EXPECT_FALSE(engine->open(plugin));
        EXPECT_EQ(call(QStringLiteral("SetPermission"), {kPhone, QStringLiteral("clipboard"), true}), QString());
        EXPECT_TRUE(shown().value(QLatin1String("allowed")).toObject().value(QLatin1String("clipboard")).toBool());
        EXPECT_FALSE(engine->open(plugin)); // nobody has said that the session is unlocked

        const auto sent = [this] { return engine->calls.filter(QStringLiteral("/clipboard sendClipboard")).size(); };
        {
            FakeShell shell(m_dir.path() + QStringLiteral("/run/connect.sock"));
            ASSERT_TRUE(shell.hello());
            shell.say(R"({"type":"copied","pid":42})");
            shell.say(R"({"type":"lock","locked":false})");
            ASSERT_TRUE(waitFor([&] { return engine->open(plugin); }));
            QFile config(m_dir.path() + QStringLiteral("/kdeconnect/") + kPhone + QStringLiteral("/kdeconnect_clipboard/config"));
            ASSERT_TRUE(config.open(QIODevice::ReadOnly));
            EXPECT_TRUE(config.readAll().contains("autoShare=false"));

            shell.say(R"({"type":"copied","pid":42})");
            ASSERT_TRUE(waitFor([&] { return sent() == 1; })); // and the copy made while it was locked was not
            // A newer copy came before it left: neither goes (the new one is announced in its turn, if it may be).
            shell.say(R"({"type":"copied","pid":42})");
            shell.say(R"({"type":"changed"})");
            EXPECT_FALSE(waitFor([&] { return sent() > 1; }, 200));
            // What the engine itself put there is not sent back.
            ASSERT_EQ(client->pid(), QCoreApplication::applicationPid());
            shell.say("{\"type\":\"copied\",\"pid\":" + QByteArray::number(client->pid()) + "}");
            EXPECT_FALSE(waitFor([&] { return sent() > 1; }, 200));

            shell.say(R"({"type":"lock","locked":true})");
            ASSERT_TRUE(waitFor([&] { return !engine->open(plugin); }));
            shell.say(R"({"type":"lock","locked":false})");
            ASSERT_TRUE(waitFor([&] { return engine->open(plugin); }));
        }
        // A shell that went away is a locked one.
        ASSERT_TRUE(waitFor([&] { return !engine->open(plugin); }));

        // Unpaired, the choice goes with it.
        EXPECT_EQ(call(QStringLiteral("Unpair"), {kPhone}), QString());
        ASSERT_TRUE(pairing(QStringLiteral("none")));
        EXPECT_TRUE(Grants(m_dir.path()).of(kPhone).isEmpty());
        EXPECT_EQ(call(QStringLiteral("SetPermission"), {kPhone, QStringLiteral("clipboard"), true}), QStringLiteral("Unknown"));
    }

    // Files go and come only at an unlocked session, and the switch keeps what the person chose.
    TEST_F(OnABus, FilesPassOnlyWhileTheSessionIsUnlocked) {
        paired();
        const QString file = m_dir.path() + QStringLiteral("/a.txt"), plugin = QStringLiteral("kdeconnect_share");
        writeFile(file, "hello");
        EXPECT_TRUE(shown().value(QLatin1String("allowed")).toObject().value(QLatin1String("files")).toBool());
        EXPECT_FALSE(engine->open(plugin));
        EXPECT_EQ(call(QStringLiteral("SendFiles"), {kPhone, QStringList{file}}), QStringLiteral("Unknown"));
        ASSERT_TRUE(unlocked());
        EXPECT_TRUE(engine->open(plugin));
        EXPECT_EQ(call(QStringLiteral("SendFiles"), {kPhone, QStringList{file}}), QString());
        client->setUnlocked(false);
        ASSERT_TRUE(waitFor([&] { return !engine->open(plugin); }));
        EXPECT_TRUE(shown().value(QLatin1String("allowed")).toObject().value(QLatin1String("files")).toBool());
        EXPECT_EQ(call(QStringLiteral("SendFiles"), {kPhone, QStringList{file}}), QStringLiteral("Unknown"));
        EXPECT_EQ(engine->shared.size(), 1);
        EXPECT_EQ(call(QStringLiteral("SetPermission"), {kPhone, QStringLiteral("files"), false}), QString());
        client->setUnlocked(true);
        EXPECT_FALSE(waitFor([&] { return engine->open(plugin); }, 200));
    }

    // Neither pointer nor keyboard while a password is asked for: the shell says so beside the lock.
    TEST_F(OnABus, NobodyDrivesWhileAPasswordIsAskedFor) {
        const QString plugin = QStringLiteral("kdeconnect_mousepad"), clipboard = QStringLiteral("kdeconnect_clipboard");
        paired();
        EXPECT_EQ(call(QStringLiteral("SetPermission"), {kPhone, QStringLiteral("control"), true}), QString());
        EXPECT_EQ(call(QStringLiteral("SetPermission"), {kPhone, QStringLiteral("clipboard"), true}), QString());
        FakeShell shell(m_dir.path() + QStringLiteral("/run/connect.sock"));
        ASSERT_TRUE(shell.hello());
        shell.say(R"({"type":"lock","locked":false,"authorizing":true})");
        ASSERT_TRUE(waitFor([&] { return engine->open(clipboard); }));
        EXPECT_FALSE(engine->open(plugin));
        shell.say(R"({"type":"lock","locked":false,"authorizing":false})");
        ASSERT_TRUE(waitFor([&] { return engine->open(plugin); }));
        EXPECT_TRUE(client->may(kPhone, QStringLiteral("control")));
        shell.say(R"({"type":"lock","locked":false,"authorizing":true})");
        ASSERT_TRUE(waitFor([&] { return !engine->open(plugin); }));
        EXPECT_FALSE(client->may(kPhone, QStringLiteral("control")));
        EXPECT_TRUE(engine->open(clipboard));
    }

    // Chosen while a device waits for its answer, it holds once the device is paired.
    TEST_F(OnABus, TheClipboardCanBeChosenWhilePairing) {
        start();
        ASSERT_TRUE(waitFor([this] { return !shown().isEmpty(); }));
        engine->move(kPhone, 2);
        ASSERT_TRUE(waitFor([this] { return !server.shown.isEmpty(); })); // the values at pairing are written
        ASSERT_TRUE(pairing(QStringLiteral("asking")));
        EXPECT_EQ(call(QStringLiteral("SetPermission"), {kPhone, QStringLiteral("media"), false}), QStringLiteral("Unknown"));
        EXPECT_EQ(call(QStringLiteral("SetPermission"), {kPhone, QStringLiteral("clipboard"), true}), QString());
        client->setUnlocked(true);
        EXPECT_EQ(call(QStringLiteral("AnswerPairing"), {kPhone, true, kCode}), QString());
        EXPECT_TRUE(waitFor([this] { return engine->open(QStringLiteral("kdeconnect_clipboard")); }));
    }

    // ---- files -------------------------------------------------------------------------------------------------------------------

    TEST_F(OnABus, SendsFilesAndPacksFolders) {
        paired();
        const QString file = m_dir.path() + QStringLiteral("/out/a #1.txt"), folder = m_dir.path() + QStringLiteral("/out/@Photos");
        writeFile(file, "hello");
        writeFile(folder + QStringLiteral("/b.txt"), "b");
        const QString method = QStringLiteral("SendFiles");
        ASSERT_TRUE(unlocked());
        EXPECT_EQ(call(method, {kPhone, QStringList{file}}), QString());
        ASSERT_EQ(engine->shared.size(), 1);
        EXPECT_EQ(engine->shared.first(), QStringList{QString::fromLatin1(QUrl::fromLocalFile(file).toEncoded())});
        EXPECT_EQ(call(method, {kPhone, QStringList{}}), QStringLiteral("Invalid"));
        EXPECT_EQ(call(method, {kPhone, QStringList{QStringLiteral("a.txt")}}), QStringLiteral("Invalid"));
        EXPECT_EQ(call(method, {kPhone, QStringList{file, m_dir.path() + QStringLiteral("/none")}}), QStringLiteral("Invalid"));
        EXPECT_EQ(call(method, {kPhone, QStringList{QStringLiteral("/dev/null")}}), QStringLiteral("Invalid"));
        EXPECT_EQ(call(method, {kLaptop, QStringList{file}}), QStringLiteral("Unknown"));

        if (QStandardPaths::findExecutable(QStringLiteral("bsdtar")).isEmpty())
            GTEST_SKIP() << "no bsdtar here";
        FakeShell shell(m_dir.path() + QStringLiteral("/run/connect.sock"));
        ASSERT_TRUE(shell.hello());
        // Locked while it is packed, a folder leaves after the unlock, and nothing is said of it meanwhile.
        ASSERT_TRUE(unlocked());
        EXPECT_EQ(call(method, {kPhone, QStringList{folder, file}}), QString());
        client->setUnlocked(false);
        EXPECT_FALSE(waitFor([this] { return engine->shared.size() > 1 || !server.shown.isEmpty(); }, 600));
        ASSERT_TRUE(unlocked());
        ASSERT_TRUE(waitFor([this] { return engine->shared.size() == 2; }));
        ASSERT_EQ(engine->shared.at(1).size(), 2);
        const QString archive = QUrl(engine->shared.at(1).at(1)).toLocalFile();
        EXPECT_TRUE(archive.endsWith(QStringLiteral("/@Photos.zip"))) << archive.toStdString();
        ASSERT_TRUE(QFile::exists(archive));
        QProcess list;
        list.start(QStringLiteral("bsdtar"), {QStringLiteral("-tf"), archive});
        list.waitForFinished();
        EXPECT_EQ(list.readAll(), "@Photos/\n@Photos/b.txt\n");
        ASSERT_TRUE(shell.last(QStringLiteral("ongoing-end")));
        EXPECT_EQ(shell.lines.value(QStringLiteral("ongoing")).value(QLatin1String("title")).toString(), QStringLiteral("Packing “@Photos”"));
        // Something else was sent meanwhile: the engine may not have begun with this one.
        emit transfers->sent();
        EXPECT_TRUE(QFile::exists(archive));
        // It leaves the disk once nothing is being sent and it had the time to begin.
        sender->setLeftoversMs(300);
        EXPECT_EQ(call(method, {kPhone, QStringList{folder}}), QString());
        ASSERT_TRUE(waitFor([this] { return engine->shared.size() == 3; }));
        const QString second = QUrl(engine->shared.at(2).first()).toLocalFile();
        ASSERT_TRUE(QFile::exists(second));
        emit transfers->sent();
        EXPECT_TRUE(QFile::exists(second));
        EXPECT_TRUE(waitFor([&] { return !QFile::exists(second) && !QFile::exists(archive); }));
        // Refused by the engine, it goes at once.
        engine->refuse.insert(QStringLiteral("shareUrls"));
        EXPECT_EQ(call(method, {kPhone, QStringList{folder}}), QString());
        ASSERT_TRUE(waitFor([this] { return !server.shown.isEmpty(); }));
        EXPECT_TRUE(QDir(m_dir.path() + QStringLiteral("/cache/outgoing")).entryList(QDir::Dirs | QDir::NoDotAndDotDot).isEmpty());
    }

    TEST_F(OnABus, APageGoesToThePhone) {
        paired();
        FakeShell shell(m_dir.path() + QStringLiteral("/run/connect.sock"));
        ASSERT_TRUE(shell.hello());
        ASSERT_TRUE(unlocked());
        const auto say = [&shell](int seq) {
            shell.say("{\"type\":\"page\",\"seq\":" + QByteArray::number(seq) + ",\"device\":\"" + kPhone.toLatin1() + R"(","url":"https://example.org/recette?a=1#haut"})");
            return shell.last(QStringLiteral("answer"), [seq](const QJsonObject& a) { return a.value(QLatin1String("seq")).toInt() == seq; });
        };
        const auto error = [&shell] { return shell.lines.value(QStringLiteral("answer")).value(QLatin1String("error")).toString(); };
        ASSERT_TRUE(say(1));
        EXPECT_EQ(error(), QString());
        ASSERT_EQ(engine->shared.size(), 1);
        EXPECT_EQ(engine->shared.first(), QStringList{QStringLiteral("https://example.org/recette?a=1#haut")});
        EXPECT_TRUE(server.shown.isEmpty()); // the shell says that it left
        // What is no address of a page is answered too, and leaves nothing.
        shell.say("{\"type\":\"page\",\"seq\":7,\"device\":\"" + kPhone.toLatin1() + R"(","url":"https://me:secret@example.org/"})");
        ASSERT_TRUE(shell.last(QStringLiteral("answer"), [](const QJsonObject& a) { return a.value(QLatin1String("seq")).toInt() == 7; }));
        EXPECT_EQ(error(), QStringLiteral("address"));
        EXPECT_EQ(engine->shared.size(), 1);
        // The engine does not take it: said, with the phone's name and not the page's.
        engine->refuse.insert(QStringLiteral("shareUrls"));
        ASSERT_TRUE(say(2));
        EXPECT_NE(error(), QString());
        ASSERT_TRUE(waitFor([this] { return server.shown.size() == 1; }));
        EXPECT_FALSE(server.shown.first().value(3).toString().contains(QLatin1String("example.org")));
        EXPECT_FALSE(server.shown.first().value(4).toString().contains(QLatin1String("example.org")));
        // A phone that may not have files has no page either.
        engine->refuse.clear();
        const int before = int(engine->shared.size());
        EXPECT_EQ(call(QStringLiteral("SetPermission"), {kPhone, QStringLiteral("files"), false}), QString());
        ASSERT_TRUE(say(3));
        EXPECT_EQ(error(), QStringLiteral("unknown"));
        EXPECT_EQ(engine->shared.size(), before);
    }

    TEST_F(OnABus, ATransferIsShownAndCanBeStopped) {
        paired();
        FakeShell shell(m_dir.path() + QStringLiteral("/run/connect.sock"));
        ASSERT_TRUE(shell.hello());
        const auto ask = [this](QDBusConnection& bus, const QString& path, const QString& interface, const QString& member, const QVariantList& arguments) {
            QDBusMessage message = QDBusMessage::createMethodCall(QStringLiteral("org.kde.JobViewServer"), path, interface, member);
            message.setArguments(arguments);
            const QDBusPendingCall pending = bus.asyncCall(message);
            waitFor([&pending] { return pending.isFinished(); });
            return pending.reply();
        };
        const QString root = QStringLiteral("/JobViewServer"), ui = QStringLiteral("org.kde.kuiserver"), server = QStringLiteral("org.kde.JobViewServerV2"), view = QStringLiteral("org.kde.JobViewV3");
        // Any other program keeps its own progress window.
        EXPECT_TRUE(ask(*m_userBus, root, ui, QStringLiteral("requiresJobTracker"), {}).arguments().value(0).toBool());
        EXPECT_EQ(ask(*m_userBus, root, server, QStringLiteral("requestView"), {QStringLiteral("x"), 1, QVariantMap()}).type(), QDBusMessage::ErrorMessage);
        EXPECT_FALSE(ask(*m_engineBus, root, ui, QStringLiteral("requiresJobTracker"), {}).arguments().value(0).toBool());

        const QDBusMessage opened = ask(*m_engineBus, root, server, QStringLiteral("requestView"), {QStringLiteral("org.kde.kdeconnect"), 1, QVariantMap()});
        const QString      path   = opened.arguments().value(0).value<QDBusObjectPath>().path();
        ASSERT_EQ(path, root + QStringLiteral("/1"));
        QVariantMap state{{QStringLiteral("title"), QStringLiteral("Envoi vers Ama's phone")}, {QStringLiteral("totalFiles"), 3u}, {QStringLiteral("totalBytes"), quint64(300000000)},
                          {QStringLiteral("processedBytes"), quint64(75000000)}};
        ask(*m_engineBus, path, view, QStringLiteral("update"), {state});
        EXPECT_NE(ask(*m_userBus, path, view, QStringLiteral("terminate"), {0u, QString(), QVariantMap()}).type(), QDBusMessage::ReplyMessage);
        ASSERT_TRUE(shell.last(QStringLiteral("ongoing")));
        const QJsonObject shown = shell.lines.value(QStringLiteral("ongoing"));
        EXPECT_EQ(shown.value(QLatin1String("title")).toString(), QStringLiteral("Sending to “Ama's phone”"));
        EXPECT_EQ(shown.value(QLatin1String("subtitle")).toString(), QStringLiteral("3 files, 75.0 MB of 300.0 MB"));
        EXPECT_DOUBLE_EQ(shown.value(QLatin1String("progress")).toDouble(), 0.25);
        EXPECT_EQ(shown.value(QLatin1String("kind")).toString(), QStringLiteral("transfer"));

        QEventLoop stopped;
        ASSERT_TRUE(m_engineBus->connect(QString(), path, view, QStringLiteral("cancelRequested"), &stopped, SLOT(quit())));
        QTimer::singleShot(0, &stopped, [&] {
            shell.say("{\"type\":\"ongoing-action\",\"id\":\"" + shown.value(QLatin1String("id")).toString().toLatin1() + "\",\"action\":\"stop\"}");
        });
        QTimer::singleShot(3000, &stopped, [&stopped] { stopped.exit(1); });
        EXPECT_EQ(stopped.exec(), 0);
        ask(*m_engineBus, path, view, QStringLiteral("terminate"), {0u, QString(), QVariantMap()});
        EXPECT_TRUE(shell.last(QStringLiteral("ongoing-end")));
    }

    // The engine's side of a transfer.
    class EngineJob {
      public:
        EngineJob(QDBusConnection& bus, const QVariantMap& state = {}) : m_bus(bus) {
            const QDBusPendingCall opened = m_bus.asyncCall(message(QStringLiteral("/JobViewServer"), QStringLiteral("org.kde.JobViewServerV2"), QStringLiteral("requestView"), {QStringLiteral("org.kde.kdeconnect"), 1, state}));
            waitFor([&opened] { return opened.isFinished(); });
            m_path = opened.reply().arguments().value(0).value<QDBusObjectPath>().path();
        }
        void update(const QVariantMap& state) { m_bus.send(message(m_path, kJob, QStringLiteral("update"), {state})); }
        void ends(uint code) { m_bus.send(message(m_path, kJob, QStringLiteral("terminate"), {code, QString(), QVariantMap()})); }

        static QVariantMap sending(qint64 done, qint64 total = 1000) {
            return {{QStringLiteral("title"), QStringLiteral("Envoi vers Ama's phone")}, {QStringLiteral("totalBytes"), quint64(total)}, {QStringLiteral("processedBytes"), quint64(done)}};
        }
        static QVariantMap coming(qint64 done, qint64 total = 1000) {
            return {{QStringLiteral("destUrl"), QStringLiteral("file:///x")}, {QStringLiteral("descriptionValue1"), QStringLiteral("Ama's phone")}, {QStringLiteral("totalBytes"), quint64(total)},
                    {QStringLiteral("processedBytes"), quint64(done)}};
        }

      private:
        const QString kJob = QStringLiteral("org.kde.JobViewV3");
        static QDBusMessage message(const QString& path, const QString& interface, const QString& member, const QVariantList& arguments) {
            QDBusMessage out = QDBusMessage::createMethodCall(QStringLiteral("org.kde.JobViewServer"), path, interface, member);
            out.setArguments(arguments);
            return out;
        }
        QDBusConnection& m_bus;
        QString          m_path;
    };

    // Stopped at the very moment when it would show: its timer is due while its end waits to be read (seen once on a loaded machine).
    TEST_F(OnABus, ATransferThatEndsAsItWouldShowIsNotShown) {
        paired();
        FakeShell shell(m_dir.path() + QStringLiteral("/run/connect.sock"));
        ASSERT_TRUE(shell.hello());
        EngineJob job(*m_engineBus);
        job.ends(1u);
        QThread::msleep(Transfers::kShowAfterMs + 100);
        EXPECT_FALSE(shell.hears(QStringLiteral("ongoing"), 300));
        EXPECT_FALSE(transfers->sending());
    }

    // The capsule goes in a moment: a transfer that broke says so, once, with the device and the reason.
    TEST_F(OnABus, ATransferThatBreaksSaysSo) {
        paired();
        ASSERT_TRUE(unlocked());
        const auto told = [this](int count) { return waitFor([&] { return server.shown.size() == count; }); };
        const auto text = [this](int at, int field) { return server.shown.value(at).value(field).toString(); };
        {
            EngineJob job(*m_engineBus);
            job.update(EngineJob::sending(250));
            job.ends(103u);
        }
        ASSERT_TRUE(told(1));
        EXPECT_EQ(text(0, 3), QStringLiteral("The files were not sent to “Ama's phone”"));
        EXPECT_EQ(text(0, 4), QStringLiteral("The transfer stopped before the end. Try again."));
        {
            EngineJob job(*m_engineBus, EngineJob::coming(250));
            job.ends(3u);
        }
        ASSERT_TRUE(told(2));
        EXPECT_EQ(text(1, 3), QStringLiteral("Not everything arrived from “Ama's phone”"));

        // The phone leaves a moment after the transfer broke.
        {
            EngineJob job(*m_engineBus, EngineJob::sending(250));
            job.ends(103u);
        }
        engine->reach(kPhone, false);
        ASSERT_TRUE(told(3));
        EXPECT_EQ(text(2, 4), QStringLiteral("It is not connected any more."));
        engine->reach(kPhone, true);
        ASSERT_TRUE(unlocked());

        // The lock drops it: the engine gives no failure, only an end short of the whole.
        for (const QVariantMap& state : {EngineJob::sending(250), EngineJob::coming(250)}) {
            const int before = int(server.shown.size());
            ASSERT_TRUE(unlocked());
            EngineJob job(*m_engineBus, state);
            client->setUnlocked(false);
            job.ends(0u);
            ASSERT_TRUE(told(before + 1));
            EXPECT_EQ(text(before, 4), QStringLiteral("This computer was locked before the end."));
        }
    }

    // What the person ended themselves, and what went well, say nothing.
    TEST_F(OnABus, ATransferThatWasStoppedHereSaysNothing) {
        paired();
        ASSERT_TRUE(unlocked());
        FakeShell shell(m_dir.path() + QStringLiteral("/run/connect.sock"));
        ASSERT_TRUE(shell.hello());
        client->setUnlocked(true);
        {
            EngineJob job(*m_engineBus, EngineJob::sending(250));
            ASSERT_TRUE(shell.last(QStringLiteral("ongoing")));
            shell.say("{\"type\":\"ongoing-action\",\"id\":\"" + shell.lines.value(QStringLiteral("ongoing")).value(QLatin1String("id")).toString().toLatin1() + "\",\"action\":\"stop\"}");
            waitFor([] { return false; }, 200);
            job.ends(1u);
        }
        for (const QVariantMap& state : {EngineJob::sending(1000), EngineJob::coming(1000), EngineJob::coming(900)}) {
            EngineJob job(*m_engineBus, state);
            job.ends(0u);
        }
        // The permission was taken away while it ran.
        ASSERT_TRUE(waitFor([this] { return client->open(kPhone, QStringLiteral("files")); }));
        EngineJob job(*m_engineBus, EngineJob::sending(250));
        EXPECT_EQ(call(QStringLiteral("SetPermission"), {kPhone, QStringLiteral("files"), false}), QString());
        job.ends(0u);
        EXPECT_FALSE(waitFor([this] { return !server.shown.isEmpty(); }, Transfers::kBrokeMs + 500));
    }

    // Too short to be shown under way: it shows as finished, whether the engine reported it or not.
    // One that the engine reported whole is shown as finished; one that it never reported may have failed: shown, and never as finished.
    TEST_F(OnABus, AShortSendingIsShownForWhatIsKnownOfIt) {
        paired();
        ASSERT_TRUE(unlocked());
        FakeShell shell(m_dir.path() + QStringLiteral("/run/connect.sock"));
        ASSERT_TRUE(shell.hello());
        client->setUnlocked(true);
        ASSERT_TRUE(waitFor([this] { return client->open(kPhone, QStringLiteral("files")); }));
        const auto shown = [&shell] {
            const bool ended = shell.last(QStringLiteral("ongoing-end"));
            const QJsonObject line = shell.lines.value(QStringLiteral("ongoing"));
            EXPECT_TRUE(ended);
            EXPECT_EQ(line.value(QLatin1String("title")).toString(), QStringLiteral("Sending to “Ama's phone”"));
            shell.lines.clear();
            return line;
        };
        const QString file = m_dir.path() + QStringLiteral("/note.txt");
        writeFile(file, "x");
        // This engine never asked who shows progress: it would say nothing of a long one either.
        EXPECT_EQ(call(QStringLiteral("SendFiles"), {kPhone, QStringList{file}}), QString());
        EXPECT_FALSE(shell.hears(QStringLiteral("ongoing"), Transfers::kShowAfterMs + 300));
        {
            EngineJob job(*m_engineBus, EngineJob::sending(1000));
            job.ends(0u);
            EXPECT_DOUBLE_EQ(shown().value(QLatin1String("progress")).toDouble(), 1.0);
        }
        // Too short to be reported: it arrived, or the phone refused it at once, and the engine says neither.
        EXPECT_EQ(call(QStringLiteral("SendFiles"), {kPhone, QStringList{file}}), QString());
        ASSERT_TRUE(shell.hears(QStringLiteral("ongoing"), Transfers::kShowAfterMs + 1000));
        const QJsonObject unknown = shown();
        EXPECT_FALSE(unknown.contains(QLatin1String("progress"))) << "nobody knows that it finished";
        EXPECT_EQ(unknown.value(QLatin1String("subtitle")).toString(), QStringLiteral("Its arrival is not confirmed"));
        // One that comes is told by its own notification.
        {
            EngineJob job(*m_engineBus, EngineJob::coming(1000));
            job.ends(0u);
        }
        // Reported, and broken: not shown as finished.
        EXPECT_EQ(call(QStringLiteral("SendFiles"), {kPhone, QStringList{file}}), QString());
        {
            EngineJob job(*m_engineBus, EngineJob::sending(10));
            job.ends(103u);
        }
        EXPECT_FALSE(shell.hears(QStringLiteral("ongoing"), Transfers::kShowAfterMs + 300));
    }

    // ---- between two Grassfield computers ------------------------------------------------------------------------------------------

    PeerMessage offerOf(const Item& item) {
        PeerMessage message;
        message.kind     = PeerMessage::Kind::Offer;
        message.id       = QStringLiteral("0123456789abcdef");
        message.desktops = {{QString(), {item}}};
        return message;
    }
    Item document(const QString& home, const QString& file, qint64 size) {
        Item item;
        item.app      = QStringLiteral("org.grassfield.Preview");
        item.name     = QStringLiteral("Viewer");
        item.title    = file;
        item.kind     = Item::Kind::File;
        item.home     = home;
        item.file     = file;
        item.size     = size;
        item.modified = 1700000000000;
        return item;
    }
    QString saying(const QByteArray& json) { return QStringLiteral("grassfield-connect:") + QString::fromLatin1(json.toBase64(QByteArray::Base64UrlEncoding | QByteArray::OmitTrailingEquals)); }

    TEST(Peer, WhatIsSaidIsWhatIsRead) {
        PeerMessage session;
        session.kind = PeerMessage::Kind::Session;
        session.id   = QStringLiteral("0123456789abcdef");
        Item app;
        app.app = app.name = app.title = QStringLiteral("foot");
        Item page               = app;
        page.kind               = Item::Kind::Url;
        page.url                = QStringLiteral("https://example.org/a?b=1");
        Item pdf                = document(QStringLiteral("Documents/Été.pdf"), QStringLiteral("Été.pdf"), 5000000000);
        pdf.page                = 12;
        session.desktops        = {{QStringLiteral("Courrier"), {app, page}}, {QString(), {pdf}}};
        const auto same         = peerMessage(peerAddress(session));
        ASSERT_TRUE(same);
        EXPECT_EQ(same->desktops, session.desktops);
        EXPECT_EQ(flat(same->desktops).size(), 3);
        // As the engine hands it on: an address like any other.
        EXPECT_EQ(QUrl(peerAddress(session)).toString(), peerAddress(session));

        PeerMessage no;
        no.kind  = PeerMessage::Kind::No;
        no.id    = session.id;
        no.index = 2;
        no.why   = QStringLiteral("gone");
        EXPECT_EQ(peerMessage(peerAddress(no))->why, QStringLiteral("gone"));
        EXPECT_EQ(peerMessage(peerAddress(no))->index, 2);
    }

    TEST(Peer, WhatAnotherComputerSaysIsChecked) {
        const auto offer = [](const QByteArray& item) { return peerMessage(saying(R"({"type":"offer","id":"0123456789abcdef","desktops":[{"items":[)" + item + "]}]}")); };
        ASSERT_TRUE(offer(R"({"kind":"url","url":"https://example.org/","title":"A\u202Egpj\nb"})"));
        EXPECT_EQ(offer(R"({"kind":"url","url":"https://example.org/","title":"A\u202Egpj\nb"})")->desktops.first().items.first().title, QStringLiteral("Agpj b"));
        for (const char* bad : {R"({"kind":"url","url":"file:///etc/passwd"})", R"({"kind":"url","url":"javascript:x"})", R"({"kind":"url","url":"https://bank.example@evil.example/"})",
                                R"({"kind":"app","app":"../../x"})", R"({"kind":"app","app":""})", R"({"kind":"app","app":"--help"})", R"({"kind":"folder","home":"/etc"})", R"({"kind":"folder","home":"a/../../b"})",
                                R"({"kind":"folder"})", R"({"kind":"file","file":"../a.pdf","size":1})", R"({"kind":"file","file":"a.pdf"})", R"({"kind":"file","file":"a.pdf","size":1,"home":"../a.pdf"})",
                                R"({"kind":"command","app":"foot"})", R"({"kind":"app","app":"foot"},{"kind":"app","app":"foot"})", ""})
            EXPECT_FALSE(offer(bad)) << bad;
        EXPECT_FALSE(peerMessage(saying(R"({"type":"fetch","id":"0123456789abcdef"})")));
        EXPECT_FALSE(peerMessage(saying(R"({"type":"fetch","id":"0123456789abcdef","item":100000})")));
        EXPECT_FALSE(peerMessage(saying(R"({"type":"run","id":"0123456789abcdef"})")));
        EXPECT_FALSE(peerMessage(saying(R"({"type":"ask","id":"1"})")));
        EXPECT_FALSE(peerMessage(QStringLiteral("grassfield-connect:not base64!")));
        EXPECT_FALSE(peerMessage(QStringLiteral("grassfield-connect:")));
        EXPECT_FALSE(peerMessage(QStringLiteral("https://example.org/")));
        QByteArray many;
        for (int i = 0; i <= kMaxPeerItems; ++i)
            many += QByteArray(i ? "," : "") + R"({"kind":"app","app":"foot"})";
        EXPECT_FALSE(peerMessage(saying(R"({"type":"session","id":"0123456789abcdef","desktops":[{"items":[)" + many + "]}]}")));
    }

    // An app of ours that says what its windows show.
    class FakeApp : public QDBusVirtualObject {
      public:
        FakeApp(const QDBusConnection& bus, qint64 pid) : m_bus(bus) {
            m_bus.registerVirtualObject(QStringLiteral("/org/grassfield/Shown"), this);
            m_bus.registerService(QStringLiteral("org.grassfield.Shown.p%1").arg(pid));
        }
        ~FakeApp() override { m_bus.unregisterObject(QStringLiteral("/org/grassfield/Shown")); }
        QString introspect(const QString&) const override { return {}; }
        bool    handleMessage(const QDBusMessage& call, const QDBusConnection& bus) override { return bus.send(call.createReply(QString::fromUtf8(QJsonDocument(windows).toJson()))); }
        QJsonArray windows;

      private:
        QDBusConnection m_bus;
    };
    QJsonObject window(const QString& title, const QString& path, bool key = false, int page = 0) {
        return {{QStringLiteral("title"), title}, {QStringLiteral("url"), QUrl::fromLocalFile(path).toString()}, {QStringLiteral("key"), key}, {QStringLiteral("page"), page}};
    }

    // This computer and a Grassfield one, "Studio".
    class TwoComputers : public OnABus {
      protected:
        void SetUp() override {
            OnABus::SetUp();
            if (IsSkipped())
                return;
            engine->peers[kPhone] = {QStringLiteral("Studio"), QStringLiteral("desktop"), 3, true, true};
            paired();
            home = m_dir.path() + QStringLiteral("/home");
            writeFile(home + QStringLiteral("/Documents/Report.pdf"), "%PDF-1.4 here");
            shellSide = std::make_unique<FakeShell>(m_dir.path() + QStringLiteral("/run/connect.sock"));
            ASSERT_TRUE(shellSide->hello());
            shellSide->say(R"({"type":"lock","locked":false})");
            ASSERT_TRUE(waitFor([this] { return client->open(kPhone, QStringLiteral("files")); }));
        }
        void TearDown() override {
            shellSide.reset();
            OnABus::TearDown();
        }
        // Studio says something.
        void hears(const PeerMessage& message) {
            engine->say(kPhone, QStringLiteral("org.kde.kdeconnect.device.share"), QStringLiteral("shareReceived"), {peerAddress(message)}, QStringLiteral("/share"));
        }
        void receives(const QString& path) {
            engine->say(kPhone, QStringLiteral("org.kde.kdeconnect.device.share"), QStringLiteral("shareReceived"), {QUrl::fromLocalFile(path).toString()}, QStringLiteral("/share"));
        }
        // What was said to it, in order; files as "file:" addresses.
        PeerMessage said(int index) { return peerMessage(engine->shared.value(index).value(0)).value_or(PeerMessage()); }
        void clicks(uint number) {
            QDBusMessage click = QDBusMessage::createSignal(QStringLiteral("/org/freedesktop/Notifications"), QStringLiteral("org.freedesktop.Notifications"), QStringLiteral("ActionInvoked"));
            click.setArguments({number, QStringLiteral("default")});
            m_engineBus->send(click);
        }
        PeerMessage answerTo(const PeerMessage& message, PeerMessage::Kind kind, const QString& why = {}) {
            PeerMessage answer;
            answer.kind  = kind;
            answer.id    = message.id;
            answer.index = message.index;
            answer.why   = why;
            return answer;
        }

        QString                    home;
        std::unique_ptr<FakeShell> shellSide;
    };

    TEST_F(TwoComputers, ContinuesADocumentThere) {
        const QJsonArray can = shellSide->lines.value(QStringLiteral("state")).value(QLatin1String("devices")).toArray().first().toObject().value(QLatin1String("can")).toArray();
        EXPECT_TRUE(can.contains(QStringLiteral("session")));
        FakeApp app(*m_userBus, 4242);
        app.windows = {window(QStringLiteral("Other"), home + QStringLiteral("/Other.pdf")), window(QStringLiteral("Report.pdf"), home + QStringLiteral("/Documents/Report.pdf"), true, 7)};
        const QByteArray line = "{\"type\":\"continue\",\"seq\":1,\"device\":\"" + kPhone.toLatin1() + R"(","window":{"app":"org.grassfield.Preview","name":"Viewer","title":"Report.pdf","pid":4242}})";
        shellSide->say(line);
        ASSERT_TRUE(waitFor([this] { return engine->shared.size() == 1; }));
        const PeerMessage offer = said(0);
        ASSERT_EQ(offer.kind, PeerMessage::Kind::Offer);
        const Item item = offer.desktops.first().items.first();
        EXPECT_EQ(item.kind, Item::Kind::File);
        EXPECT_EQ(item.home, QStringLiteral("Documents/Report.pdf"));
        EXPECT_EQ(item.size, 13);
        EXPECT_EQ(item.page, 7);
        EXPECT_FALSE(shellSide->lines.contains(QStringLiteral("answer"))); // Studio has not shown it yet
        hears(answerTo(offer, PeerMessage::Kind::Got));
        ASSERT_TRUE(shellSide->last(QStringLiteral("answer")));
        EXPECT_EQ(shellSide->lines.value(QStringLiteral("answer")).value(QLatin1String("error")).toString(), QString());

        // Opened there: it asks for the document it was offered, and gets that one only.
        PeerMessage fetch = answerTo(offer, PeerMessage::Kind::Fetch);
        fetch.index       = 0;
        hears(fetch);
        ASSERT_TRUE(waitFor([this] { return engine->shared.size() == 2; }));
        EXPECT_EQ(engine->shared.at(1), QStringList{QString::fromLatin1(QUrl::fromLocalFile(home + QStringLiteral("/Documents/Report.pdf")).toEncoded())});
        fetch.index = 1;
        hears(fetch);
        ASSERT_TRUE(waitFor([this] { return engine->shared.size() == 3; }));
        EXPECT_EQ(said(2).why, QStringLiteral("gone"));

        // Nothing that another computer could open.
        app.windows = {};
        shellSide->say(QByteArray(line).replace("\"seq\":1", "\"seq\":2"));
        ASSERT_TRUE(shellSide->last(QStringLiteral("answer"), [](const QJsonObject& a) { return a.value(QLatin1String("seq")).toInt() == 2; }));
        EXPECT_EQ(shellSide->lines.value(QStringLiteral("answer")).value(QLatin1String("error")).toString(), QStringLiteral("nothing"));
        ASSERT_TRUE(waitFor([this] { return server.shown.size() == 1; }));
        EXPECT_EQ(server.shown.first().value(3).toString(), QStringLiteral("“Report.pdf” cannot be continued on “Studio”"));
    }

    TEST_F(TwoComputers, OpensWhatIsOfferedOnAClickOnly) {
        hears(offerOf(document(QString(), QStringLiteral("Plan.pdf"), 9)));
        ASSERT_TRUE(waitFor([this] { return engine->shared.size() == 1; }));
        EXPECT_EQ(said(0).kind, PeerMessage::Kind::Got);
        EXPECT_EQ(server.shown.first().value(3).toString(), QStringLiteral("Continue “Plan.pdf” from “Studio”"));
        EXPECT_FALSE(waitFor([this] { return engine->shared.size() > 1; }, 200)); // no document before the click
        clicks(1);
        ASSERT_TRUE(waitFor([this] { return engine->shared.size() == 2; }));
        EXPECT_EQ(said(1).kind, PeerMessage::Kind::Fetch);
        // One already had that name.
        const QString came = m_dir.path() + QStringLiteral("/Downloads/Plan (1).pdf");
        writeFile(came, "%PDF-1.4 a longer one");
        receives(came);
        ASSERT_TRUE(shellSide->last(QStringLiteral("open")));
        const QJsonObject open = shellSide->lines.value(QStringLiteral("open"));
        EXPECT_EQ(open.value(QLatin1String("path")).toString(), came);
        EXPECT_EQ(open.value(QLatin1String("app")).toString(), QStringLiteral("org.grassfield.Preview"));
        EXPECT_EQ(open.value(QLatin1String("item")).toInt(), -1);
        EXPECT_TRUE(open.value(QLatin1String("safe")).toBool());
        EXPECT_FALSE(waitFor([this] { return server.shown.size() > 1; }, Notices::kTogetherMs + 200)); // it says itself that it came
        // The next one is a file like any other.
        receives(came);
        ASSERT_TRUE(waitFor([this] { return server.shown.size() == 2; }));
        EXPECT_EQ(server.shown.at(1).value(3).toString(), QStringLiteral("Received from “Studio”"));
    }

    TEST_F(TwoComputers, WhatIsHereAlreadyIsNotCopied) {
        const QFileInfo here(home + QStringLiteral("/Documents/Report.pdf"));
        Item            item = document(QStringLiteral("Documents/Report.pdf"), QStringLiteral("Report.pdf"), here.size());
        item.modified        = here.lastModified().toMSecsSinceEpoch() + 900;
        EXPECT_EQ(sessions->standing(item), Standing::Here);
        item.size += 1;
        EXPECT_EQ(sessions->standing(item), Standing::Copy);
        item.size -= 1;
        hears(offerOf(item));
        ASSERT_TRUE(waitFor([this] { return !server.shown.isEmpty(); }));
        clicks(1);
        ASSERT_TRUE(shellSide->last(QStringLiteral("open")));
        EXPECT_EQ(shellSide->lines.value(QStringLiteral("open")).value(QLatin1String("path")).toString(), here.filePath());

        // A folder that this computer does not have is told, and has no button.
        Item folder;
        folder.app  = QStringLiteral("org.grassfield.Files");
        folder.kind = Item::Kind::Folder;
        folder.home = folder.title = QStringLiteral("Projects");
        EXPECT_EQ(sessions->standing(folder), Standing::Absent);
        hears(offerOf(folder));
        ASSERT_TRUE(waitFor([this] { return server.shown.size() == 2; }));
        EXPECT_TRUE(server.shown.at(1).value(5).toStringList().isEmpty());
        EXPECT_EQ(server.shown.at(1).value(1).toUInt(), 1u); // in the place of the last one
    }

    TEST_F(TwoComputers, TellsItsSessionToWhomItIsAllowed) {
        PeerMessage ask;
        ask.kind = PeerMessage::Kind::Ask;
        ask.id   = QStringLiteral("00000000000000aa");
        hears(ask);
        ASSERT_TRUE(waitFor([this] { return engine->shared.size() == 1; }));
        EXPECT_EQ(said(0).why, QStringLiteral("closed"));
        EXPECT_FALSE(shellSide->lines.contains(QStringLiteral("windows")));

        EXPECT_EQ(call(QStringLiteral("SetPermission"), {kPhone, QStringLiteral("session"), true}), QString());
        EXPECT_FALSE(engine->open(kPeerPlugin)); // allowed or not, the engine never loads it
        FakeApp app(*m_userBus, 4242);
        writeFile(home + QStringLiteral("/a.txt"), "a");
        app.windows = {window(QStringLiteral("a.txt"), home + QStringLiteral("/a.txt")), window(QStringLiteral("Home"), home)};
        ask.id      = QStringLiteral("00000000000000ab");
        hears(ask);
        ASSERT_TRUE(shellSide->last(QStringLiteral("windows")));
        EXPECT_EQ(shellSide->lines.value(QStringLiteral("windows")).value(QLatin1String("id")).toString(), ask.id);
        shellSide->say(R"({"type":"windows","id":"00000000000000ab","desktops":[{"name":"Work","windows":[)"
                       R"({"app":"org.grassfield.Files","name":"Files","title":"Home — Files","pid":4242},{"app":"foot","name":"Terminal","title":"~","pid":4300}]},{"name":"","windows":[)"
                       R"({"app":"org.grassfield.Preview","name":"Viewer","title":"a.txt","pid":4242},{"app":"chromium","name":"Chromium","title":"A page","pid":4301,"url":"https://example.org/a"}]}]})");
        ASSERT_TRUE(waitFor([this] { return engine->shared.size() == 2; }));
        const PeerMessage session = said(1);
        ASSERT_EQ(session.kind, PeerMessage::Kind::Session);
        ASSERT_EQ(session.desktops.size(), 2);
        EXPECT_EQ(session.desktops.first().name, QStringLiteral("Work"));
        QStringList kinds;
        for (const Item& item : flat(session.desktops))
            kinds.append(kindName(item.kind) + QLatin1Char(' ') + (item.home.isEmpty() ? item.url : item.home));
        EXPECT_EQ(kinds, (QStringList{QStringLiteral("folder ."), QStringLiteral("app "), QStringLiteral("file a.txt"), QStringLiteral("url https://example.org/a")}));
        EXPECT_EQ(session.desktops.first().items.at(1).title, QString()); // an app alone is its name
        EXPECT_EQ(session.desktops.at(1).items.first().title, QStringLiteral("a.txt"));

        // Its documents go as long as it is allowed.
        PeerMessage fetch;
        fetch.kind  = PeerMessage::Kind::Fetch;
        fetch.id    = ask.id;
        fetch.index = 2;
        hears(fetch);
        ASSERT_TRUE(waitFor([this] { return engine->shared.size() == 3; }));
        EXPECT_TRUE(engine->shared.at(2).first().endsWith(QStringLiteral("/a.txt")));
        EXPECT_EQ(call(QStringLiteral("SetPermission"), {kPhone, QStringLiteral("session"), false}), QString());
        hears(fetch);
        ASSERT_TRUE(waitFor([this] { return engine->shared.size() == 4; }));
        EXPECT_EQ(said(3).why, QStringLiteral("closed"));
    }

    // Locked, this computer says nothing of what is open here, even to one that may ask; and an answer that was on its way stays.
    TEST_F(TwoComputers, TellsNothingWhileLocked) {
        EXPECT_EQ(call(QStringLiteral("SetPermission"), {kPhone, QStringLiteral("session"), true}), QString());
        FakeApp app(*m_userBus, 4242);
        writeFile(home + QStringLiteral("/a.txt"), "a");
        app.windows = {window(QStringLiteral("a.txt"), home + QStringLiteral("/a.txt"))};
        const QByteArray open = R"({"type":"windows","id":"00000000000000ab","desktops":[{"name":"","windows":[{"app":"org.grassfield.Preview","name":"Viewer","title":"a.txt","pid":4242}]}]})";
        PeerMessage      ask, fetch;
        ask.kind   = PeerMessage::Kind::Ask;
        ask.id     = QStringLiteral("00000000000000ab");
        fetch      = answerTo(ask, PeerMessage::Kind::Fetch);
        fetch.index = 0;

        hears(ask);
        ASSERT_TRUE(shellSide->last(QStringLiteral("windows")));
        shellSide->lines.clear();
        shellSide->say(R"({"type":"lock","locked":true})");
        shellSide->say(open);
        ASSERT_TRUE(waitFor([this] { return !engine->open(QStringLiteral("kdeconnect_share")); }));
        hears(ask);
        hears(fetch);
        EXPECT_FALSE(waitFor([this] { return !engine->shared.isEmpty() || shellSide->last(QStringLiteral("windows")); }, 200));
        EXPECT_FALSE(client->may(kPhone, QStringLiteral("session")));

        shellSide->say(R"({"type":"lock","locked":false})");
        ASSERT_TRUE(waitFor([this] { return client->open(kPhone, QStringLiteral("files")); }));
        hears(ask);
        ASSERT_TRUE(shellSide->last(QStringLiteral("windows")));
        shellSide->say(open);
        ASSERT_TRUE(waitFor([this] { return !engine->shared.isEmpty(); }));
        EXPECT_EQ(said(int(engine->shared.size()) - 1).kind, PeerMessage::Kind::Session);
    }

    TEST_F(TwoComputers, ResumesWhatWasChosen) {
        const QByteArray line = "{\"type\":\"ask-session\",\"seq\":3,\"device\":\"" + kPhone.toLatin1() + "\"}";
        shellSide->say(line);
        ASSERT_TRUE(waitFor([this] { return engine->shared.size() == 1; }));
        ASSERT_EQ(said(0).kind, PeerMessage::Kind::Ask);
        PeerMessage session = answerTo(said(0), PeerMessage::Kind::Session);
        Item        app, folder, page;
        app.app = app.name = app.title = QStringLiteral("foot");
        folder.kind = Item::Kind::Folder;
        folder.home = folder.title = QStringLiteral("Projects");
        page.kind = Item::Kind::Url;
        page.url  = QStringLiteral("https://example.org/");
        session.desktops = {{QStringLiteral("Work"), {app, folder}}, {QString(), {document(QStringLiteral("Plan.pdf"), QStringLiteral("Plan.pdf"), 9), page}}};
        hears(session);
        ASSERT_TRUE(shellSide->last(QStringLiteral("session")));
        ASSERT_TRUE(shellSide->last(QStringLiteral("answer")));
        const QJsonObject told = shellSide->lines.value(QStringLiteral("session"));
        QStringList       standings;
        for (const QJsonValue& desktop : told.value(QLatin1String("desktops")).toArray()) {
            for (const QJsonValue& item : desktop.toObject().value(QLatin1String("items")).toArray())
                standings.append(item.toObject().value(QLatin1String("standing")).toString());
        }
        const QJsonObject second = told.value(QLatin1String("desktops")).toArray().at(1).toObject().value(QLatin1String("items")).toArray().at(1).toObject();
        EXPECT_EQ(second.value(QLatin1String("host")).toString(), QStringLiteral("example.org"));
        EXPECT_EQ(standings, (QStringList{QStringLiteral("here"), QStringLiteral("absent"), QStringLiteral("copy"), QStringLiteral("here")}));

        // One that nobody asked for changes nothing.
        PeerMessage forged = session;
        forged.id          = QStringLiteral("ffffffffffffffff");
        hears(forged);

        shellSide->say("{\"type\":\"take\",\"device\":\"" + kPhone.toLatin1() + "\",\"id\":\"" + session.id.toLatin1() + "\",\"items\":[0,1,2,99]}");
        ASSERT_TRUE(shellSide->last(QStringLiteral("open")));
        EXPECT_EQ(shellSide->lines.value(QStringLiteral("open")).value(QLatin1String("app")).toString(), QStringLiteral("foot"));
        ASSERT_TRUE(waitFor([this] { return engine->shared.size() == 2; }));
        EXPECT_EQ(said(1).kind, PeerMessage::Kind::Fetch);
        EXPECT_EQ(said(1).index, 2);
        hears(answerTo(said(1), PeerMessage::Kind::No, QStringLiteral("gone")));
        ASSERT_TRUE(waitFor([this] { return !server.shown.isEmpty(); }));
        EXPECT_EQ(server.shown.first().value(3).toString(), QStringLiteral("“Plan.pdf” did not come"));

        shellSide->say(QByteArray(line).replace("\"seq\":3", "\"seq\":4"));
        ASSERT_TRUE(waitFor([this] { return engine->shared.size() == 3; }));
        hears(answerTo(said(2), PeerMessage::Kind::No, QStringLiteral("closed")));
        ASSERT_TRUE(shellSide->last(QStringLiteral("answer"), [](const QJsonObject& a) { return a.value(QLatin1String("error")).toString() == QLatin1String("closed"); }));
    }

    TEST_F(OnABus, ALowBatteryIsSaidOnce) {
        paired();
        EXPECT_TRUE(server.shown.isEmpty());
        for (int i = 0; i < 3; ++i) {
            const_cast<Device*>(client->device(kPhone))->battery  = 12 - i;
            const_cast<Device*>(client->device(kPhone))->charging = false;
            emit client->changed();
        }
        ASSERT_TRUE(waitFor([this] { return !server.shown.isEmpty(); }));
        EXPECT_FALSE(waitFor([this] { return server.shown.size() > 1; }, 200));
        EXPECT_EQ(server.shown.first().value(3).toString(), QStringLiteral("“Ama's phone” is low on battery"));
    }

    // ---- calls ---------------------------------------------------------------------------------------------------------------------

    TEST(Calls, ANumberIsTheSameHoweverItIsWritten) {
        EXPECT_TRUE(sameNumber(QStringLiteral("+237 6 99 12 34 56"), QStringLiteral("699123456")));
        EXPECT_TRUE(sameNumber(QStringLiteral("0033612345678"), QStringLiteral("06 12 34 56 78")));
        EXPECT_TRUE(sameNumber(QStringLiteral("112"), QStringLiteral("112")));
        EXPECT_FALSE(sameNumber(QStringLiteral("112"), QStringLiteral("0112")));
        EXPECT_FALSE(sameNumber(QStringLiteral("699123456"), QStringLiteral("699123457")));
        EXPECT_FALSE(sameNumber(QString(), QString()));
        EXPECT_EQ(phaseOf(QStringLiteral("alerting")), Call::Phase::Dialing);
        EXPECT_FALSE(phaseOf(QStringLiteral("disconnected")));
    }

    // A call is all that is placed from here: a code that changes the line's settings is not a number.
    TEST(Calls, AWordOfANameIsNotItsBeginning) {
        EXPECT_TRUE(isNamed(QStringLiteral("ana"), QStringLiteral("Ana Ngo")));
        EXPECT_TRUE(isNamed(QStringLiteral("ngo ana"), QStringLiteral("Ana Ngo")));
        EXPECT_TRUE(isNamed(QStringLiteral("amélie"), QStringLiteral("Amelie")));
        EXPECT_FALSE(isNamed(QStringLiteral("ana"), QStringLiteral("Anabel Ngo")));
        EXPECT_FALSE(isNamed(QStringLiteral("ana b"), QStringLiteral("Ana Ngo")));
        EXPECT_FALSE(isNamed(QString(), QStringLiteral("Ana Ngo")));
    }

    TEST(Calls, OnlyANumberIsCalled) {
        EXPECT_EQ(dialable(QStringLiteral(" +237 (6) 99-12.34 56 ")), QStringLiteral("+237699123456"));
        EXPECT_EQ(dialable(QStringLiteral("+44 (0)20 7946 0958")), QStringLiteral("+442079460958"));
        EXPECT_EQ(dialable(QStringLiteral("030 / 901820")), QStringLiteral("030901820"));
        EXPECT_EQ(dialable(QStringLiteral("15")), QStringLiteral("15"));
        EXPECT_EQ(dialable(QStringLiteral("06\u00A012\u202F34\u201156 78")), QStringLiteral("0612345678"));
        EXPECT_EQ(dialable(QStringLiteral("112")), QStringLiteral("112"));
        for (const char16_t* bad : {u"", u"7", u"*21*699123456#", u"#31#699123456", u"699123456,1", u"699;ATD112", u"699\r\nATD112", u"Ewa", u"12+34", u"+", u"\u0661\u0662\u0663", u"123456789012345678", u"21", u"+15", u"699 123 456 / 677 000 111"})
            EXPECT_EQ(dialable(QString::fromUtf16(bad)), QString()) << QString::fromUtf16(bad).toStdString();
    }

    class OnThePhone : public OnABus {
      protected:
        void ready() {
            paired();
            phone->here();
            phone->connects();
            shell = std::make_unique<FakeShell>(m_dir.path() + QStringLiteral("/run/connect.sock"));
            ASSERT_TRUE(shell->hello());
            ASSERT_TRUE(waitFor([this] { return phone->refuses && !calls->phones().isEmpty() && calls->phones().first().name == QStringLiteral("Pixel"); }));
        }
        bool shows(const QString& phase, const QStringList& actions, bool here = false) {
            return shell->last(QStringLiteral("ongoing"), [&](const QJsonObject& line) {
                QStringList ids;
                for (const QJsonValue& action : line.value(QLatin1String("actions")).toArray())
                    ids.append(action.toObject().value(QLatin1String("id")).toString());
                return line.value(QLatin1String("phase")).toString() == phase && ids == actions && line.value(QLatin1String("here")).toBool() == here;
            });
        }
        QString says(const char* field) const { return shell->lines.value(QStringLiteral("ongoing")).value(QLatin1String(field)).toString(); }
        void    press(const QByteArray& action) { shell->say("{\"type\":\"ongoing-action\",\"id\":\"" + says("id").toLatin1() + "\",\"action\":\"" + action + "\"}"); }
        bool    did(const QStringList& acts) {
            const bool same = waitFor([&] { return phone->acts == acts; });
            if (!same)
                ADD_FAILURE() << phone->acts.join(QStringLiteral(", ")).toStdString();
            phone->acts.clear();
            return same;
        }

        const QStringList          kRings{QStringLiteral("decline"), QStringLiteral("answer")}, kThere{QStringLiteral("hang-up"), QStringLiteral("move-here")}, kHere{QStringLiteral("hang-up")};
        std::unique_ptr<FakeShell> shell;
    };

    TEST_F(OnThePhone, ACallIsAnsweredHereAndItsSoundComesWithIt) {
        ready();
        EXPECT_TRUE(did({QStringLiteral("refuse")}));
        phone->call(QString(), QStringLiteral("incoming"));
        ASSERT_TRUE(shows(QStringLiteral("ringing"), kRings));
        EXPECT_EQ(says("title"), QStringLiteral("Unknown Number"));
        // The number comes a moment later, and the name from the contacts of the same phone, over the network.
        phone->call(QStringLiteral("+237699123456"), QStringLiteral("incoming"));
        ASSERT_TRUE(shell->last(QStringLiteral("ongoing"), [](const QJsonObject& l) { return l.value(QLatin1String("title")).toString() == QLatin1String("+237699123456"); }));
        calls->announced(QStringLiteral("Ama's phone"), QStringLiteral("699 12 34 56"), QStringLiteral("Ewa\u202E"));
        ASSERT_TRUE(shell->last(QStringLiteral("ongoing"), [](const QJsonObject& l) { return l.value(QLatin1String("title")).toString() == QLatin1String("Ewa"); }));
        EXPECT_EQ(says("subtitle"), QStringLiteral("Incoming call on “Pixel”"));
        EXPECT_EQ(says("kind"), QStringLiteral("call"));
        EXPECT_EQ(says("phone"), QStringLiteral("AA:BB:CC:DD:EE:0F"));
        // What the same phone notifies of it over Bluetooth is not shown beside it (lot C5).
        EXPECT_TRUE(calls->showsFrom(QStringLiteral("AA:BB:CC:DD:EE:0F")));
        EXPECT_FALSE(calls->showsFrom(QStringLiteral("AA:BB:CC:DD:EE:10")));
        EXPECT_EQ(phone->playing, QStringLiteral("Playing"));
        // Names are kept a while only, a few at a time; a call keeps its own.
        for (int i = 0; i <= Calls::kMaxKnown; ++i)
            calls->announced(QStringLiteral("Ama's phone"), QStringLiteral("67700000%1").arg(i, 2, 10, QLatin1Char('0')), QStringLiteral("Somebody %1").arg(i));

        press("answer");
        EXPECT_TRUE(did({QStringLiteral("allow"), QStringLiteral("call1 Answer")}));
        phone->call(QStringLiteral("+237699123456"), QStringLiteral("active"));
        phone->soundIs(QStringLiteral("active"));
        ASSERT_TRUE(shows(QStringLiteral("active"), kHere, true));
        EXPECT_EQ(says("title"), QStringLiteral("Ewa"));
        EXPECT_GT(shell->lines.value(QStringLiteral("ongoing")).value(QLatin1String("started")).toDouble(), 1e12);
        EXPECT_TRUE(waitFor([this] { return phone->playing == QStringLiteral("Paused"); }));
        press("tone-7");
        press("tone-hash");
        press("tone-x");
        press("resume");
        EXPECT_TRUE(did({QStringLiteral("ag0 SendTones 7"), QStringLiteral("ag0 SendTones #")}));
        // The phone takes the sound back, and gives it again.
        phone->soundIs(QStringLiteral("idle"));
        EXPECT_TRUE(waitFor([&] { return shows(QStringLiteral("active"), kThere); }));
        EXPECT_EQ(says("subtitle"), QStringLiteral("The sound is on “Pixel”."));
        press("move-here");
        EXPECT_TRUE(did({QStringLiteral("ag0 Activate")}));
        phone->soundIs(QStringLiteral("active"));
        EXPECT_TRUE(waitFor([&] { return shows(QStringLiteral("active"), kHere, true); }));
        press("hang-up");
        EXPECT_TRUE(did({QStringLiteral("call1 Hangup")}));
        phone->ends();
        EXPECT_TRUE(shell->last(QStringLiteral("ongoing-end")));
        EXPECT_TRUE(did({QStringLiteral("refuse")}));
        EXPECT_TRUE(waitFor([this] { return phone->playing == QStringLiteral("Playing"); }));
        EXPECT_TRUE(server.shown.isEmpty());
    }

    // CN-13: what is not answered here stays on the phone, sound and microphone.
    TEST_F(OnThePhone, ACallTakenOnThePhoneStaysThere) {
        ready();
        phone->call(QStringLiteral("112"), QStringLiteral("incoming"));
        ASSERT_TRUE(shows(QStringLiteral("ringing"), kRings));
        phone->call(QStringLiteral("112"), QStringLiteral("active"));
        ASSERT_TRUE(shows(QStringLiteral("active"), kThere));
        EXPECT_FALSE(waitFor([this] { return !phone->refuses; }, 300));
        phone->ends();
        EXPECT_TRUE(did({QStringLiteral("refuse")}));
    }

    // Answered here, but the phone did not bring the sound: it is asked, and what it refuses is said.
    TEST_F(OnThePhone, AsksForTheSoundThatDoesNotCome) {
        ready();
        phone->fails.insert(QStringLiteral("Activate"));
        phone->call(QStringLiteral("112"), QStringLiteral("incoming"));
        ASSERT_TRUE(shows(QStringLiteral("ringing"), kRings));
        press("answer");
        ASSERT_TRUE(waitFor([this] { return phone->acts.contains(QStringLiteral("call1 Answer")); }));
        phone->call(QStringLiteral("112"), QStringLiteral("active"));
        ASSERT_TRUE(shows(QStringLiteral("active"), kHere, true)); // on its way
        ASSERT_TRUE(waitFor([this] { return !server.shown.isEmpty(); }));
        EXPECT_TRUE(did({QStringLiteral("refuse"), QStringLiteral("allow"), QStringLiteral("call1 Answer"), QStringLiteral("ag0 Activate")}));
        EXPECT_EQ(server.shown.first().value(3).toString(), QStringLiteral("The sound of the call stayed on the phone"));
        EXPECT_TRUE(waitFor([&] { return shows(QStringLiteral("active"), kThere); }));
    }

    // The phone, or PipeWire, says yes and nothing comes: that is said too.
    TEST_F(OnThePhone, SaysThatASoundDidNotCome) {
        ready();
        phone->call(QStringLiteral("112"), QStringLiteral("active"));
        ASSERT_TRUE(shows(QStringLiteral("active"), kThere));
        press("move-here");
        ASSERT_TRUE(waitFor([this] { return phone->acts.count(QStringLiteral("ag0 Activate")) == 2; }));
        EXPECT_TRUE(server.shown.isEmpty());
        ASSERT_TRUE(waitFor([this] { return !server.shown.isEmpty(); }));
        EXPECT_EQ(server.shown.first().value(3).toString(), QStringLiteral("The sound of the call stayed on the phone"));
        EXPECT_TRUE(waitFor([&] { return shows(QStringLiteral("active"), kThere); }));
        EXPECT_FALSE(waitFor([this] { return server.shown.size() > 1; }, 500));
    }

    // The sound comes at the moment when it would be asked for: it is not asked again.
    TEST_F(OnThePhone, TheSoundThatComesAsItWouldBeAskedForIsKept) {
        ready();
        phone->call(QStringLiteral("112"), QStringLiteral("incoming"));
        ASSERT_TRUE(shows(QStringLiteral("ringing"), kRings));
        press("answer");
        ASSERT_TRUE(waitFor([this] { return phone->acts.contains(QStringLiteral("call1 Answer")); }));
        phone->call(QStringLiteral("112"), QStringLiteral("active"));
        phone->soundIs(QStringLiteral("active"));
        QThread::msleep(Calls::kSoundMs + 100);
        EXPECT_FALSE(waitFor([this] { return phone->acts.contains(QStringLiteral("ag0 Activate")); }, 300));
        EXPECT_TRUE(shows(QStringLiteral("active"), kHere, true));
    }

    TEST_F(OnThePhone, ASecondCallWaitsAndTheFirstIsHeld) {
        ready();
        phone->call(QStringLiteral("111"), QStringLiteral("active"));
        ASSERT_TRUE(shows(QStringLiteral("active"), kThere));
        phone->acts.clear();
        phone->call(QStringLiteral("222"), QStringLiteral("waiting"), QStringLiteral("call2"));
        ASSERT_TRUE(shows(QStringLiteral("ringing"), kRings));
        EXPECT_EQ(says("title"), QStringLiteral("222"));
        press("answer");
        EXPECT_TRUE(did({QStringLiteral("allow"), QStringLiteral("ag0 HoldAndAnswer")}));
        phone->call(QStringLiteral("111"), QStringLiteral("held"));
        ASSERT_TRUE(shows(QStringLiteral("held"), {QStringLiteral("hang-up"), QStringLiteral("resume")}, true));
        press("resume");
        EXPECT_TRUE(did({QStringLiteral("ag0 SwapCalls")}));
    }

    TEST_F(OnThePhone, APhoneMayKeepItsCalls) {
        ready();
        const auto phones = [this] { return state().value(QLatin1String("phones")).toArray(); };
        EXPECT_EQ(phones(), (QJsonArray{QJsonObject{{QStringLiteral("address"), QStringLiteral("AA:BB:CC:DD:EE:0F")}, {QStringLiteral("name"), QStringLiteral("Pixel")}, {QStringLiteral("calls"), true}, {QStringLiteral("link"), QStringLiteral("open")}, {QStringLiteral("names"), true}}}));
        EXPECT_EQ(call(QStringLiteral("SetCalls"), {QStringLiteral("AA:BB:CC:DD:EE:01"), false}), QStringLiteral("Unknown"));
        phone->call(QStringLiteral("112"), QStringLiteral("incoming"));
        ASSERT_TRUE(shows(QStringLiteral("ringing"), kRings));
        EXPECT_EQ(call(QStringLiteral("SetCalls"), {QStringLiteral("AA:BB:CC:DD:EE:0F"), false}), QString());
        EXPECT_TRUE(shell->last(QStringLiteral("ongoing-end")));
        EXPECT_FALSE(phones().first().toObject().value(QLatin1String("calls")).toBool(true));
        phone->acts.clear();
        press("answer");
        phone->call(QStringLiteral("112"), QStringLiteral("active"));
        EXPECT_FALSE(waitFor([this] { return !phone->acts.isEmpty() || phone->playing != QStringLiteral("Playing"); }, 300));
    }

    TEST_F(OnThePhone, ACallIsPlacedFromHere) {
        ready();
        phone->acts.clear();
        EXPECT_TRUE(shell->last(QStringLiteral("state"), [](const QJsonObject& line) {
            return line.value(QLatin1String("callers")).toArray() == QJsonArray{QJsonObject{{QStringLiteral("phone"), QStringLiteral("AA:BB:CC:DD:EE:0F")}, {QStringLiteral("name"), QStringLiteral("Pixel")}, {QStringLiteral("contacts"), 0}}};
        }));
        const auto calls = [this](int seq, const QByteArray& number, const QString& error, const QByteArray& address = "AA:BB:CC:DD:EE:0F") {
            shell->say("{\"type\":\"call\",\"seq\":" + QByteArray::number(seq) + ",\"phone\":\"" + address + "\",\"number\":\"" + number + "\"}");
            return shell->last(QStringLiteral("answer"), [&](const QJsonObject& a) { return a.value(QLatin1String("seq")).toInt() == seq && a.value(QLatin1String("error")).toString() == error; });
        };
        // Never at a locked session, a code, or with a phone that is not one of these.
        EXPECT_TRUE(calls(1, "699123456", QStringLiteral("unknown")));
        shell->say(R"({"type":"lock","locked":false})");
        EXPECT_TRUE(calls(2, "*21*699123456#", QStringLiteral("unknown")));
        EXPECT_TRUE(calls(3, "699123456", QStringLiteral("unknown"), "AA:BB:CC:DD:EE:01"));
        EXPECT_TRUE(phone->acts.isEmpty());

        // The sound comes here with it.
        EXPECT_TRUE(calls(4, "+237 699 12 34 56", QString()));
        EXPECT_TRUE(did({QStringLiteral("allow"), QStringLiteral("ag0 Dial +237699123456")}));
        // A second click is no other call.
        EXPECT_TRUE(calls(5, "+237699123456", QString()));
        EXPECT_TRUE(calls(5, "112", QStringLiteral("busy")));
        phone->call(QStringLiteral("+237699123456"), QStringLiteral("dialing"));
        ASSERT_TRUE(shows(QStringLiteral("dialing"), kHere, true));
        EXPECT_EQ(says("title"), QStringLiteral("+237699123456"));
        phone->soundIs(QStringLiteral("active"));
        EXPECT_TRUE(calls(6, "112", QStringLiteral("busy")));
        phone->call(QStringLiteral("+237699123456"), QStringLiteral("active"));
        ASSERT_TRUE(shows(QStringLiteral("active"), kHere, true));
        EXPECT_TRUE(phone->acts.isEmpty());
        phone->soundIs(QStringLiteral("idle"));
        phone->ends();
        EXPECT_TRUE(did({QStringLiteral("refuse")}));

        const auto notices = [this] {
            QStringList out;
            for (const QVariantList& notice : std::as_const(server.shown))
                out.append(notice.value(3).toString() + QLatin1Char(' ') + notice.value(4).toString());
            return out;
        };
        const QString title = QStringLiteral("The call could not be placed "), another = title + QStringLiteral("“Pixel” is in another call.");
        ASSERT_TRUE(waitFor([this] { return server.shown.size() == 3; }));
        EXPECT_EQ(notices(), (QStringList{title + QStringLiteral("“Phone” is not connected."), another, another}));
        server.shown.clear();

        // One that does not take it is said, and its next sound is not for here.
        phone->fails.insert(QStringLiteral("Dial"));
        EXPECT_TRUE(calls(7, "112", QStringLiteral("failed")));
        EXPECT_TRUE(did({QStringLiteral("allow"), QStringLiteral("ag0 Dial 112"), QStringLiteral("refuse")}));
        ASSERT_TRUE(waitFor([this] { return server.shown.size() == 1; }));
        EXPECT_EQ(server.shown.first().value(3).toString(), QStringLiteral("The call could not be placed"));

        // Somebody calls first: it rings, and nothing of it comes unasked.
        phone->fails.clear();
        EXPECT_TRUE(calls(8, "112", QString()));
        phone->call(QStringLiteral("699000000"), QStringLiteral("incoming"));
        ASSERT_TRUE(shows(QStringLiteral("ringing"), kRings));
        EXPECT_TRUE(did({QStringLiteral("allow"), QStringLiteral("ag0 Dial 112"), QStringLiteral("refuse")}));
        phone->ends();

        // It said yes, and no call came. Asked by an app this time.
        this->calls->setTimes(100);
        EXPECT_EQ(call(QStringLiteral("Call"), {QStringLiteral("AA:BB:CC:DD:EE:0F"), QStringLiteral("112")}), QString());
        ASSERT_TRUE(waitFor([this] { return server.shown.size() == 2; }));
        EXPECT_TRUE(did({QStringLiteral("allow"), QStringLiteral("ag0 Dial 112"), QStringLiteral("refuse")}));
        EXPECT_EQ(call(QStringLiteral("Call"), {QStringLiteral("AA:BB:CC:DD:EE:0F"), QStringLiteral("*#06#")}), QStringLiteral("Unknown"));
        EXPECT_EQ(state().value(QLatin1String("devices")).toArray().first().toObject().value(QLatin1String("caller")).toString(), QStringLiteral("AA:BB:CC:DD:EE:0F"));
        // Whom to call, asked by an app: this phone gives no contact.
        QVariant people;
        EXPECT_EQ(call(QStringLiteral("Callees"), {QStringLiteral("ama")}, &people), QString());
        EXPECT_EQ(people.toString(), QStringLiteral("[]"));
        // Cut to what a line may hold, it would be another number.
        shell->say(R"({"type":"call","seq":10,"phone":"AA:BB:CC:DD:EE:0F","number":")" + QByteArray("112").leftJustified(70) + R"("})");
        EXPECT_FALSE(waitFor([this] { return !phone->acts.isEmpty(); }, 200));
        // Its calls stay on it: none is placed with it either.
        EXPECT_EQ(call(QStringLiteral("SetCalls"), {QStringLiteral("AA:BB:CC:DD:EE:0F"), false}), QString());
        EXPECT_TRUE(shell->last(QStringLiteral("state"), [](const QJsonObject& line) { return line.value(QLatin1String("callers")).toArray().isEmpty(); }));
        EXPECT_TRUE(calls(9, "112", QStringLiteral("unknown")));
    }

    // Two phones: each places its own calls, one conversation goes on at a time, and one that leaves before it called is said.
    TEST_F(OnThePhone, TwoPhonesCarryOneCall) {
        paired();
        phone->two = true;
        phone->here();
        phone->connects();
        const QString pixel = QStringLiteral("AA:BB:CC:DD:EE:0F"), iphone = QStringLiteral("AA:BB:CC:DD:EE:10"), title = QStringLiteral("The call could not be placed");
        ASSERT_TRUE(waitFor([this] { return phone->refuses && calls->callers().size() == 2 && calls->callers().first().name == QStringLiteral("Pixel"); }));
        // KDE Connect gives no address: this name is neither of theirs, and none is guessed.
        const auto caller = [this] { return state().value(QLatin1String("devices")).toArray().first().toObject().value(QLatin1String("caller")).toString(); };
        EXPECT_EQ(caller(), QString());
        EXPECT_EQ(call(QStringLiteral("SetCalls"), {iphone, false}), QString());
        EXPECT_EQ(caller(), QString()) << "the one whose calls stay on it is still a phone";
        EXPECT_EQ(call(QStringLiteral("SetCalls"), {iphone, true}), QString());
        shell = std::make_unique<FakeShell>(m_dir.path() + QStringLiteral("/run/connect.sock"));
        ASSERT_TRUE(shell->hello());
        shell->say(R"({"type":"lock","locked":false})");
        ASSERT_TRUE(waitFor([this] { return client->unlocked(); }));
        phone->acts.clear();

        EXPECT_EQ(call(QStringLiteral("Call"), {iphone, QStringLiteral("112")}), QString());
        EXPECT_TRUE(did({QStringLiteral("allow"), QStringLiteral("ag1 Dial 112")}));
        EXPECT_EQ(call(QStringLiteral("Call"), {pixel, QStringLiteral("113")}), QStringLiteral("Failed"));
        EXPECT_TRUE(phone->acts.isEmpty());
        ASSERT_TRUE(waitFor([this] { return server.shown.size() == 1; }));
        EXPECT_EQ(server.shown.first().value(4).toString(), QStringLiteral("“iPhone” is in another call."));
        phone->secondLeaves();
        ASSERT_TRUE(waitFor([this] { return server.shown.size() == 2; }));
        EXPECT_EQ(server.shown.last().value(3).toString() + server.shown.last().value(4).toString(), title + QStringLiteral("“iPhone” did not take it. Use the phone."));
        EXPECT_EQ(caller(), pixel) << "the only one there is";
    }

    // A phone that is slow to take a number: given up, it is not asked for another one before it has answered, and its late answer says nothing.
    TEST_F(OnThePhone, ASlowPhoneIsAskedOnce) {
        ready();
        shell->say(R"({"type":"lock","locked":false})");
        phone->acts.clear();
        phone->holds = QStringLiteral("Dial");
        calls->setTimes(100);
        const auto asks = [this](const QByteArray& number) { shell->say("{\"type\":\"call\",\"seq\":1,\"phone\":\"AA:BB:CC:DD:EE:0F\",\"number\":\"" + number + "\"}"); };
        asks("112");
        ASSERT_TRUE(waitFor([this] { return server.shown.size() == 1; }));
        EXPECT_TRUE(did({QStringLiteral("allow"), QStringLiteral("ag0 Dial 112"), QStringLiteral("refuse")}));
        asks("113");
        ASSERT_TRUE(waitFor([this] { return server.shown.size() == 2; }));
        EXPECT_EQ(server.shown.last().value(4).toString(), QStringLiteral("“Pixel” did not take it. Use the phone."));
        EXPECT_TRUE(phone->acts.isEmpty());
        phone->holds.clear();
        phone->answers();
        EXPECT_FALSE(waitFor([this] { return server.shown.size() > 2 || !phone->acts.isEmpty(); }, 200));
        calls->setTimes(Calls::kPlacedMs);
        asks("113");
        EXPECT_TRUE(did({QStringLiteral("allow"), QStringLiteral("ag0 Dial 113")}));
    }

    // Without Bluetooth, the phone's own word is a notification without buttons.
    TEST_F(OnThePhone, ACallOverTheNetworkOnlyIsAnnounced) {
        ready();
        QDBusMessage rings = QDBusMessage::createSignal(QStringLiteral("/modules/kdeconnect/devices/") + kPhone + QStringLiteral("/telephony"), QStringLiteral("org.kde.kdeconnect.device.telephony"),
                                                        QStringLiteral("callReceived"));
        rings.setArguments({QStringLiteral("missedCall"), QStringLiteral("112"), QStringLiteral("Ewa")});
        m_engineBus->send(rings);
        rings.setArguments({QStringLiteral("callReceived"), QStringLiteral("112"), QStringLiteral("Ewa")});
        m_engineBus->send(rings);
        ASSERT_TRUE(waitFor([this] { return !server.shown.isEmpty(); }));
        const QVariantList notice = server.shown.first();
        EXPECT_EQ(notice.value(3).toString(), QStringLiteral("Ewa"));
        EXPECT_EQ(notice.value(4).toString(), QStringLiteral("Incoming call"));
        EXPECT_TRUE(notice.value(5).toStringList().isEmpty());
        EXPECT_EQ(qdbus_cast<QVariantMap>(notice.value(6)).value(QStringLiteral("x-kde-origin-name")).toString(), QStringLiteral("Ama's phone"));

        // Over Bluetooth too: the menu bar says it, once.
        m_engineBus->send(rings);
        phone->call(QStringLiteral("112"), QStringLiteral("incoming"));
        ASSERT_TRUE(shows(QStringLiteral("ringing"), kRings));
        EXPECT_FALSE(waitFor([this] { return server.shown.size() > 1; }, Calls::kAloneMs + 300));
        EXPECT_EQ(says("title"), QStringLiteral("Ewa"));
    }

    // A call that goes on when Connect starts keeps its sound where it is; PipeWire going away takes the calls with it.
    TEST_F(OnThePhone, JoinsACallUnderWay) {
        paired();
        phone->sound     = QStringLiteral("active");
        phone->connected = true;
        phone->calls.insert(QStringLiteral("call1"), {{QStringLiteral("LineIdentification"), QStringLiteral("112")}, {QStringLiteral("State"), QStringLiteral("active")}});
        shell = std::make_unique<FakeShell>(m_dir.path() + QStringLiteral("/run/connect.sock"));
        ASSERT_TRUE(shell->hello());
        phone->here();
        ASSERT_TRUE(shows(QStringLiteral("active"), kHere, true));
        EXPECT_FALSE(phone->refuses);
        ASSERT_TRUE(m_engineBus->unregisterService(QStringLiteral("org.pipewire.Telephony")));
        EXPECT_TRUE(shell->last(QStringLiteral("ongoing-end")));
        EXPECT_TRUE(waitFor([this] { return calls->phones().isEmpty(); }));
    }

    // ---- one pointer and keyboard, a phone's files, its SMS (lot C6) ----------------------------------------------------------------

    TEST_F(OnABus, ThePointerOpensOnlyOnceItCanBeMoved) {
        const auto said = [this] {
            QFile file(m_dir.path() + QStringLiteral("/said"));
            return file.open(QIODevice::ReadOnly) ? QString::fromUtf8(file.readAll()).split(QLatin1Char('\n'), Qt::SkipEmptyParts) : QStringList();
        };
        const QString mouse = QStringLiteral("kdeconnect_mousepad");
        paired();
        client->setUnlocked(true);
        EXPECT_FALSE(waitFor([&] { return !said().isEmpty() || engine->open(mouse); }, 200)); // nothing runs until someone may
        EXPECT_EQ(call(QStringLiteral("SetPermission"), {kPhone, QStringLiteral("control"), true}), QString());
        ASSERT_TRUE(waitFor([&] { return engine->open(mouse) && engine->open(QStringLiteral("kdeconnect_shareinputdevicesremote")); }));
        ASSERT_TRUE(waitFor([&] { return said() == QStringList({QStringLiteral("receive"), QStringLiteral("receive open")}); }));
        EXPECT_FALSE(engine->open(QStringLiteral("kdeconnect_shareinputdevices")));

        // A device that leaves lets go of what it held; the lock closes, and the program stays for the engine's session with it.
        engine->reach(kPhone, false);
        ASSERT_TRUE(waitFor([&] { return said().last() == QLatin1String("receive close"); }));
        engine->reach(kPhone, true);
        ASSERT_TRUE(waitFor([&] { return said().last() == QLatin1String("receive open"); }));
        client->setUnlocked(false);
        ASSERT_TRUE(waitFor([&] { return said().last() == QLatin1String("receive close") && !engine->open(mouse); }));
        client->setUnlocked(true);
        ASSERT_TRUE(waitFor([&] { return said().last() == QLatin1String("receive open") && engine->open(mouse); }));
        EXPECT_EQ(call(QStringLiteral("SetPermission"), {kPhone, QStringLiteral("control"), false}), QString());
        ASSERT_TRUE(waitFor([&] { return said().last() == QLatin1String("receive close") && !engine->open(mouse); }));
        EXPECT_FALSE(waitFor([&] { return said().contains(QStringLiteral("receive ended")); }, 200));
        // The engine gone, there is nothing left to serve.
        m_engineBus->unregisterService(QStringLiteral("org.kde.kdeconnect"));
        ASSERT_TRUE(waitFor([&] { return said().last() == QLatin1String("receive ended"); }));
    }

    TEST_F(OnABus, OurPointerGoesByAnEdgeOfItsOwn) {
        engine->peers[kPhone] = {QStringLiteral("Laptop"), QStringLiteral("laptop"), 3, true, true};
        engine->peers.insert(kLaptop, {QStringLiteral("Desk"), QStringLiteral("desktop"), 3, true, true});
        start();
        client->setUnlocked(true);
        ASSERT_TRUE(waitFor([this] { return engine->states.value(kPhone).size() == 33 && engine->states.value(kLaptop).size() == 33; }));
        const auto edge = [this](const QString& id) { return QSettings(m_dir.path() + QStringLiteral("/kdeconnect/") + id + QStringLiteral("/kdeconnect_shareinputdevices/config"), QSettings::IniFormat).value(QStringLiteral("edge")).toInt(); };
        EXPECT_TRUE(shown().value(QLatin1String("usable")).toArray().contains(QStringLiteral("input")));
        for (const QString& id : {kPhone, kLaptop})
            EXPECT_EQ(call(QStringLiteral("SetPermission"), {id, QStringLiteral("input"), true}), QString());
        ASSERT_TRUE(waitFor([this] { return engine->open(QStringLiteral("kdeconnect_shareinputdevices")); }));
        EXPECT_EQ(shown().value(QLatin1String("edge")).toString(), QStringLiteral("right"));
        EXPECT_EQ(shown(kLaptop).value(QLatin1String("edge")).toString(), QStringLiteral("left"));
        EXPECT_EQ(edge(kPhone), 4); // Qt::RightEdge
        EXPECT_EQ(edge(kLaptop), 2);
        EXPECT_EQ(call(QStringLiteral("SetEdge"), {kPhone, QStringLiteral("above")}), QString());
        EXPECT_EQ(edge(kPhone), 1);
        EXPECT_EQ(shown().value(QLatin1String("edge")).toString(), QStringLiteral("above"));
        EXPECT_EQ(call(QStringLiteral("SetEdge"), {kPhone, QStringLiteral("north")}), QStringLiteral("Invalid"));

        // The program that brings the pointer back is gone: nothing sends it away meanwhile.
        client->setUnlocked(false);
        EXPECT_TRUE(waitFor([this] { return !engine->open(QStringLiteral("kdeconnect_shareinputdevices")); }));
    }

    TEST_F(OnABus, AComputerThatCannotMoveThePointerSaysSo) {
        paired();
        client->setUnlocked(true);
        writeFile(m_dir.path() + QStringLiteral("/cannot"), "");
        EXPECT_TRUE(shown().value(QLatin1String("usable")).toArray().contains(QStringLiteral("control")));
        EXPECT_EQ(call(QStringLiteral("SetPermission"), {kPhone, QStringLiteral("control"), true}), QString());
        EXPECT_TRUE(waitFor([this] { return !shown().value(QLatin1String("usable")).toArray().contains(QStringLiteral("control")); }));
        EXPECT_FALSE(engine->open(QStringLiteral("kdeconnect_mousepad")));
    }

    TEST_F(OnABus, APhonesFilesOpenOnceTheyAreMounted) {
        paired();
        const QString mount = m_dir.path() + QLatin1Char('/') + kPhone;
        engine->folders     = {{mount + QStringLiteral("/storage/emulated/0"), QStringLiteral("Inter\u202Enal")}, {mount + QStringLiteral("/../../etc"), QStringLiteral("no")}};
        const auto files    = [this] { return shown().value(QLatin1String("files")).toObject(); };
        EXPECT_EQ(files().value(QLatin1String("state")).toString(), QStringLiteral("closed"));

        QVariant                path;
        QDBusMessage            open = QDBusMessage::createMethodCall(QLatin1String(kConnectService), QLatin1String(kConnectPath), QLatin1String(kConnectService), QStringLiteral("OpenFiles"));
        open.setArguments({kPhone});
        const QDBusPendingCall pending = m_userBus->asyncCall(open);
        ASSERT_TRUE(waitFor([&] { return files().value(QLatin1String("state")).toString() == QLatin1String("opening"); }));
        EXPECT_FALSE(waitFor([&] { return pending.isFinished(); }, 300)); // started is not mounted
        writeFile(m_dir.path() + QStringLiteral("/mounts"), "36 35 0:50 / " + mount.toUtf8() + " rw,nosuid - fuse.sshfs phone:/ rw\n");
        ASSERT_TRUE(waitFor([&] { return pending.isFinished(); }));
        EXPECT_EQ(pending.reply().arguments().value(0).toString(), mount + QStringLiteral("/storage/emulated/0"));
        EXPECT_EQ(files().value(QLatin1String("folders")).toArray(), (QJsonArray{QJsonObject{{QStringLiteral("name"), QStringLiteral("Internal")}, {QStringLiteral("path"), mount + QStringLiteral("/storage/emulated/0")}}}));
        EXPECT_EQ(call(QStringLiteral("OpenFiles"), {kPhone}, &path), QString()); // open already
        EXPECT_EQ(path.toString(), mount + QStringLiteral("/storage/emulated/0"));

        EXPECT_EQ(call(QStringLiteral("CloseFiles"), {kPhone}), QString());
        EXPECT_FALSE(engine->calls.filter(QStringLiteral("/sftp unmount")).isEmpty());
        EXPECT_EQ(files().value(QLatin1String("state")).toString(), QStringLiteral("closed"));
        // The phone refuses: the engine says that it is unmounted.
        writeFile(m_dir.path() + QStringLiteral("/mounts"), "");
        const QDBusPendingCall again = m_userBus->asyncCall(open);
        ASSERT_TRUE(waitFor([&] { return files().value(QLatin1String("state")).toString() == QLatin1String("opening"); }));
        engine->say(kPhone, QStringLiteral("org.kde.kdeconnect.device.sftp"), QStringLiteral("unmounted"), {}, QStringLiteral("/sftp"));
        ASSERT_TRUE(waitFor([&] { return again.isFinished(); }));
        EXPECT_EQ(again.reply().errorName().section(QLatin1Char('.'), -1), QStringLiteral("Failed"));
        EXPECT_EQ(call(QStringLiteral("SetPermission"), {kPhone, QStringLiteral("browse"), false}), QString());
        EXPECT_EQ(call(QStringLiteral("OpenFiles"), {kPhone}), QStringLiteral("Unknown"));
    }

    // Stability audit ST-B02, as it was seen on the menu bridge: an answer is read as the type the reader names, and an a{ss} read as
    // a{sv} is a segmentation fault inside libdbus. What comes over the bus is read by its signature here (DBusCast.h): without that
    // this case dies.
    TEST_F(OnABus, AnAnswerOfAnotherTypeIsNotRead) {
        qDBusRegisterMetaType<QMap<QString, QString>>();
        paired();
        const QString mount = m_dir.path() + QLatin1Char('/') + kPhone;
        engine->oddFolders  = QVariant::fromValue(QMap<QString, QString>{{mount + QStringLiteral("/storage/emulated/0"), QStringLiteral("Internal")}});
        const auto files    = [this] { return shown().value(QLatin1String("files")).toObject(); };
        QDBusMessage open   = QDBusMessage::createMethodCall(QLatin1String(kConnectService), QLatin1String(kConnectPath), QLatin1String(kConnectService), QStringLiteral("OpenFiles"));
        open.setArguments({kPhone});
        const QDBusPendingCall pending = m_userBus->asyncCall(open);
        ASSERT_TRUE(waitFor([&] { return files().value(QLatin1String("state")).toString() == QLatin1String("opening"); }));
        writeFile(m_dir.path() + QStringLiteral("/mounts"), "36 35 0:50 / " + mount.toUtf8() + " rw,nosuid - fuse.sshfs phone:/ rw\n");
        ASSERT_TRUE(waitFor([&] { return pending.isFinished(); }));
        EXPECT_FALSE(engine->calls.filter(QStringLiteral("/sftp getDirectories")).isEmpty());
        // Nothing of that answer is taken: the phone opens at its mount, as when the engine lists no folder.
        EXPECT_EQ(pending.reply().arguments().value(0).toString(), mount);
        EXPECT_EQ(files().value(QLatin1String("folders")).toArray(), (QJsonArray{QJsonObject{{QStringLiteral("name"), QString()}, {QStringLiteral("path"), mount}}}));
        // The same value in each form, through the reader itself.
        EXPECT_TRUE(wire::mapOf(QStringLiteral("not a map")).isEmpty());
        EXPECT_EQ(wire::mapOf(QVariantMap{{QStringLiteral("a"), 1}}).value(QStringLiteral("a")).toInt(), 1);
        EXPECT_FALSE(wire::castOf<QPointF>(QVariantMap(), "(dd)").has_value());
        EXPECT_TRUE(wire::interfacesOf(7).isEmpty());
    }

    TEST_F(OnABus, APhonesMessagesAreReadAndAnswered) {
        const QString cards = m_dir.path() + QStringLiteral("/kpeoplevcard/kdeconnect-") + kPhone;
        writeFile(cards + QStringLiteral("/1.vcf"), "BEGIN:VCARD\nFN:Kofi Mensah\nTEL;CELL:+237 6 99 12 34 56\nEND:VCARD\n");
        // Six who begin like Ana, one of whom has her number too, and Ana, whom the phone names last.
        for (int i = 2; i < 8; ++i)
            writeFile(cards + QStringLiteral("/%1.vcf").arg(i), "BEGIN:VCARD\nFN:Anabel " + QByteArray(1, char('A' + i)) + "\nTEL;CELL:+237 6 55 00 00 0" + QByteArray::number(i) + "\nEND:VCARD\n");
        writeFile(cards + QStringLiteral("/8.vcf"), "BEGIN:VCARD\nFN:Zed Ana\nTEL;CELL:655000003\nEND:VCARD\n");
        const auto last = [](const FakeText& text) { return QVariant::fromValue(text); };
        const auto one  = [last](const FakeText& text) { return QVariant::fromValue(QDBusVariant(last(text))); };
        engine->texts   = {last({QStringLiteral("On my way"), {QStringLiteral("699123456")}, 2000, 2, 1, 7, 12}), last({QStringLiteral("Hello\u202E"), {QStringLiteral("Bank")}, 1000, 1, 0, 8, 3}),
                           last({QStringLiteral("not sent"), {QStringLiteral("1")}, 3000, 3, 1, 9, 4})};
        const auto read = [this](const QString& method, const QVariantList& arguments) {
            QVariant text;
            EXPECT_EQ(call(method, arguments, &text), QString());
            return QJsonDocument::fromJson(text.toString().toUtf8());
        };
        const QString conversations = QStringLiteral("Conversations"), conversation = QStringLiteral("Conversation");
        paired();
        EXPECT_EQ(read(conversations, {kPhone}).object().value(QLatin1String("state")).toString(), QStringLiteral("off"));
        EXPECT_EQ(call(QStringLiteral("SetPermission"), {kPhone, QStringLiteral("messages"), true}), QString());
        EXPECT_TRUE(engine->open(QStringLiteral("kdeconnect_contacts")));

        EXPECT_EQ(read(conversations, {kPhone}).object().value(QLatin1String("state")).toString(), QStringLiteral("waiting"));
        ASSERT_TRUE(waitFor([&] { return read(conversations, {kPhone}).object().value(QLatin1String("threads")).toArray().size() == 2; }));
        EXPECT_EQ(engine->calls.filter(QStringLiteral("requestAllConversationThreads")).size(), 1);
        const QJsonArray threads = read(conversations, {kPhone}).object().value(QLatin1String("threads")).toArray();
        const QJsonObject kofi = threads.at(0).toObject(), bank = threads.at(1).toObject();
        EXPECT_EQ(kofi.value(QLatin1String("people")).toArray().at(0).toObject().value(QLatin1String("name")).toString(), QStringLiteral("Kofi Mensah"));
        EXPECT_EQ(kofi.value(QLatin1String("state")).toString(), QStringLiteral("sent"));
        EXPECT_EQ(bank.value(QLatin1String("text")).toString(), QStringLiteral("Hello"));
        EXPECT_FALSE(bank.value(QLatin1String("read")).toBool(true));

        // Opened, a conversation is asked for once; what comes is kept in order.
        EXPECT_EQ(read(conversation, {kPhone, 7LL, 30}).object().value(QLatin1String("messages")).toArray().size(), 1);
        read(conversation, {kPhone, 7LL, 30});
        EXPECT_EQ(engine->calls.filter(QStringLiteral("requestConversation 7")).size(), 1);
        const QString talk = QStringLiteral("org.kde.kdeconnect.device.conversations"), updated = QStringLiteral("conversationUpdated");
        const TextPart picture{5, QStringLiteral("image/jpeg"), QStringLiteral("QUJD"), QStringLiteral("PART_5.jpg")};
        engine->say(kPhone, talk, updated, {one({QStringLiteral("Where are you?"), {QStringLiteral("699123456")}, 1500, 1, 1, 7, 11, {picture}})});
        engine->say(kPhone, talk, QStringLiteral("conversationLoaded"), {7LL, 2ULL});
        ASSERT_TRUE(waitFor([&] { return read(conversation, {kPhone, 7LL, 30}).object().value(QLatin1String("messages")).toArray().size() == 2; }));
        const QJsonObject first = read(conversation, {kPhone, 7LL, 30}).object().value(QLatin1String("messages")).toArray().at(0).toObject();
        EXPECT_EQ(first.value(QLatin1String("text")).toString(), QStringLiteral("Where are you?"));
        EXPECT_EQ(first.value(QLatin1String("parts")).toArray().at(0).toObject().value(QLatin1String("thumbnail")).toString(), QStringLiteral("QUJD"));
        // The phone has no older one: it says so once, and is left alone.
        ASSERT_TRUE(waitFor([&] { return engine->calls.filter(QStringLiteral("requestConversation 7")).size() == 2; }));
        engine->say(kPhone, talk, QStringLiteral("conversationLoaded"), {7LL, 2ULL});
        EXPECT_TRUE(waitFor([&] { return !read(conversation, {kPhone, 7LL, 30}).object().value(QLatin1String("more")).toBool(true); }));
        EXPECT_EQ(engine->calls.filter(QStringLiteral("requestConversation 7")).size(), 2);

        EXPECT_EQ(call(QStringLiteral("Answer"), {kPhone, 7LL, QStringLiteral("5 minutes")}), QString());
        EXPECT_EQ(call(QStringLiteral("Answer"), {kPhone, 7LL, QStringLiteral(" \n")}), QStringLiteral("Invalid"));
        EXPECT_EQ(call(QStringLiteral("Answer"), {kPhone, 77LL, QStringLiteral("x")}), QStringLiteral("Unknown"));
        EXPECT_EQ(call(QStringLiteral("WriteTo"), {kPhone, QStringList{QStringLiteral("+237 (6) 99-12"), QStringLiteral("112")}, QStringLiteral("Hi")}), QString());
        EXPECT_EQ(call(QStringLiteral("WriteTo"), {kPhone, QStringList{QStringLiteral("Bank")}, QStringLiteral("Hi")}), QStringLiteral("Invalid"));
        EXPECT_EQ(engine->written, (QStringList{QStringLiteral("7 5 minutes"), QStringLiteral("+23769912,112 Hi")}));

        // From the shell (José, ADR-0127 D-8): whom to write to, by a part of the name; then the message, answered under its number. Nothing while locked.
        {
            FakeShell shell(m_dir.path() + QStringLiteral("/run/connect.sock"));
            ASSERT_TRUE(shell.hello());
            const auto who = [&shell](const QByteArray& words) {
                shell.lines.remove(QStringLiteral("contacts"));
                shell.say("{\"type\":\"contacts\",\"seq\":4,\"words\":\"" + words + "\"}");
                EXPECT_TRUE(shell.hears(QStringLiteral("contacts"), 2000));
                return shell.lines.value(QStringLiteral("contacts"));
            };
            const auto wrote = [&shell](int seq, const QString& number, const QString& text, const QString& device = kPhone) {
                shell.say(QJsonDocument(QJsonObject{{QStringLiteral("type"), QStringLiteral("write")}, {QStringLiteral("seq"), seq}, {QStringLiteral("device"), device}, {QStringLiteral("number"), number}, {QStringLiteral("text"), text}})
                              .toJson(QJsonDocument::Compact));
                EXPECT_TRUE(shell.last(QStringLiteral("answer"), [seq](const QJsonObject& line) { return line.value(QLatin1String("seq")).toInt() == seq; }));
                return shell.lines.value(QStringLiteral("answer")).value(QLatin1String("error")).toString();
            };
            EXPECT_EQ(who("kofi").value(QLatin1String("phones")).toInt(-1), 0);
            EXPECT_EQ(wrote(5, QStringLiteral("699123456"), QStringLiteral("Locked")), QStringLiteral("unknown"));
            client->setUnlocked(true);
            const QJsonObject found = who("MENS kof");
            EXPECT_EQ(found.value(QLatin1String("phones")).toInt(), 1);
            ASSERT_EQ(found.value(QLatin1String("people")).toArray().size(), 1);
            const QJsonObject person = found.value(QLatin1String("people")).toArray().first().toObject();
            EXPECT_EQ(person.value(QLatin1String("name")).toString(), QStringLiteral("Kofi Mensah"));
            EXPECT_EQ(person.value(QLatin1String("device")).toString(), kPhone);
            EXPECT_EQ(person.value(QLatin1String("phone")).toString(), QStringLiteral("Ama's phone"));
            EXPECT_EQ(who("zoe").value(QLatin1String("people")).toArray().size(), 0);
            EXPECT_FALSE(found.value(QLatin1String("more")).toBool(true));
            // The one whose word it is, before those who begin like it, by that name; and that there are others is said.
            const QJsonObject ana = who("ana");
            EXPECT_EQ(ana.value(QLatin1String("people")).toArray().size(), 5);
            EXPECT_EQ(ana.value(QLatin1String("people")).toArray().first().toObject().value(QLatin1String("name")).toString(), QStringLiteral("Zed Ana"));
            EXPECT_EQ(ana.value(QLatin1String("people")).toArray().first().toObject().value(QLatin1String("number")).toString(), QStringLiteral("655000003"));
            EXPECT_TRUE(ana.value(QLatin1String("more")).toBool());
            // (the engine has it; the phone has said nothing)
            EXPECT_EQ(wrote(6, QStringLiteral("699 12 34 56"), QStringLiteral("On my way\nten minutes")), QStringLiteral("given"));
            EXPECT_EQ(wrote(7, QStringLiteral("Bank"), QStringLiteral("Hi")), QStringLiteral("invalid"));
            EXPECT_EQ(wrote(8, QStringLiteral("112"), QStringLiteral(" ")), QStringLiteral("invalid"));
            EXPECT_EQ(wrote(9, QStringLiteral("112"), QStringLiteral("Hi"), QStringLiteral("AA:BB:CC:DD:EE:0F")), QStringLiteral("unknown"));
            EXPECT_EQ(engine->written.value(2), QStringLiteral("699123456 On my way\nten minutes"));
            EXPECT_EQ(engine->written.size(), 3);
        }

        // In a group the phone names first the one who wrote; between two people nothing says it twice.
        engine->say(kPhone, talk, updated, {one({QStringLiteral("Who has the keys?"), {QStringLiteral("699123456"), QStringLiteral("112")}, 4000, 1, 1, 10, 13})});
        ASSERT_TRUE(waitFor([&] { return read(conversation, {kPhone, 10LL, 30}).object().value(QLatin1String("messages")).toArray().size() == 1; }));
        EXPECT_EQ(read(conversation, {kPhone, 10LL, 30}).object().value(QLatin1String("messages")).toArray().at(0).toObject().value(QLatin1String("from")).toString(), QStringLiteral("Kofi Mensah"));
        EXPECT_FALSE(first.contains(QLatin1String("from")));

        // A picture leaves the engine's cache for the session's own folder.
        EXPECT_EQ(call(QStringLiteral("MessageFile"), {kPhone, 6LL, QStringLiteral("PART_6.jpg")}), QStringLiteral("Unknown"));
        const QString cached = m_dir.path() + QStringLiteral("/PART_5.jpg");
        writeFile(cached, "picture");
        QDBusMessage ask = QDBusMessage::createMethodCall(QLatin1String(kConnectService), QLatin1String(kConnectPath), QLatin1String(kConnectService), QStringLiteral("MessageFile"));
        ask.setArguments({kPhone, 5LL, picture.file});
        const QDBusPendingCall pending = m_userBus->asyncCall(ask);
        ASSERT_TRUE(waitFor([&] { return !engine->calls.filter(QStringLiteral("requestAttachmentFile 5")).isEmpty(); }));
        engine->say(kPhone, talk, QStringLiteral("attachmentReceived"), {cached, picture.file});
        ASSERT_TRUE(waitFor([&] { return pending.isFinished(); }));
        const QString kept = pending.reply().arguments().value(0).toString();
        EXPECT_TRUE(kept.startsWith(m_dir.path() + QStringLiteral("/messages/")) && kept.endsWith(QStringLiteral("/PART_5.jpg")));
        EXPECT_TRUE(QFile::exists(kept));
        EXPECT_FALSE(QFile::exists(cached));

        EXPECT_EQ(read(QStringLiteral("People"), {kPhone}).array().size(), 8);
        EXPECT_EQ(call(QStringLiteral("SetPermission"), {kPhone, QStringLiteral("messages"), false}), QString());
        EXPECT_FALSE(QDir(cards).exists()); // the names go with the permission
        EXPECT_EQ(read(conversations, {kPhone}).object().value(QLatin1String("state")).toString(), QStringLiteral("off"));
        EXPECT_TRUE(read(conversation, {kPhone, 7LL, 30}).object().isEmpty());
    }

} // namespace

int main(int argc, char** argv) {
    QCoreApplication app(argc, argv);
    ::testing::InitGoogleTest(&argc, argv);
    return RUN_ALL_TESTS();
}

// Stability audit ST-B10: an engine that needs another start gets one for as long as the session lasts (it got three, then none):
// at once the first times, then later and later, never more than five minutes apart.
TEST(EngineRestarts, TheWaitGrowsAndNeverEnds) {
    EXPECT_EQ(Engine::restartDelayMs(0), 0);
    EXPECT_EQ(Engine::restartDelayMs(Engine::kRestartsAtOnce - 1), 0);
    EXPECT_EQ(Engine::restartDelayMs(Engine::kRestartsAtOnce), Engine::kRestartFirstMs);
    EXPECT_EQ(Engine::restartDelayMs(Engine::kRestartsAtOnce + 1), 2 * Engine::kRestartFirstMs);
    EXPECT_EQ(Engine::restartDelayMs(Engine::kRestartsAtOnce + 5), 32 * Engine::kRestartFirstMs);
    int before = 0;
    for (int earlier = 0; earlier < 64; ++earlier) {
        const int wait = Engine::restartDelayMs(earlier);
        EXPECT_GE(wait, before);
        EXPECT_LE(wait, Engine::kRestartMaxMs);
        before = wait;
    }
    EXPECT_EQ(Engine::restartDelayMs(64), Engine::kRestartMaxMs);
    EXPECT_EQ(Engine::restartDelayMs(std::numeric_limits<int>::max()), Engine::kRestartMaxMs);
    EXPECT_GT(Engine::kRestartQuietMs, Engine::kRestartMaxMs) << "a wait that is the longest is not taken for a quiet time";
}
