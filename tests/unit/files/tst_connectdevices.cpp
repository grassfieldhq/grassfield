// Files' Share menu: the devices Grassfield Connect says files can be sent to (apps/files/src/connectdevices.h; ADR-0093,
// docs/specs/files.md FP-20): what of the service's answer counts, and the client against a stand-in service on a private bus
// (skipped without a dbus-daemon).
#include "connectdevices.h"

#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusContext>
#include <QDBusMessage>
#include <QElapsedTimer>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QStandardPaths>

#include <functional>
#include <gtest/gtest.h>
#include <memory>

namespace
{
const QString kPhone = QString(32, QLatin1Char('a')), kTablet = QString(32, QLatin1Char('b'));

QJsonObject device(const QString &id, const QString &name, const QJsonObject &other = {})
{
    QJsonObject d{{QStringLiteral("id"), id},
                  {QStringLiteral("name"), name},
                  {QStringLiteral("pairing"), QStringLiteral("paired")},
                  {QStringLiteral("reachable"), true},
                  {QStringLiteral("usable"), QJsonArray{QStringLiteral("notifications"), QStringLiteral("files")}},
                  {QStringLiteral("allowed"), QJsonObject{{QStringLiteral("files"), true}}}};
    for (auto it = other.begin(); it != other.end(); ++it)
        d.insert(it.key(), it.value());
    return d;
}

QByteArray state(const QJsonArray &devices, int version = 1)
{
    return QJsonDocument(QJsonObject{{QStringLiteral("version"), version}, {QStringLiteral("devices"), devices}}).toJson(QJsonDocument::Compact);
}

QStringList names(const QVariantList &devices)
{
    QStringList out;
    for (const QVariant &d : devices)
        out.append(d.toMap().value(QStringLiteral("name")).toString());
    return out;
}

// grassfield-connect's own answers, given by the test.
class FakeConnect : public QObject, protected QDBusContext
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.grassfield.Connect1")
public:
    QByteArray answer;
    QString error;
    QList<QPair<QString, QStringList>> sent;
    QStringList asked;

public slots:
    QString OpenFiles(const QString &id)
    {
        asked.append(QStringLiteral("open ") + id);
        if (!error.isEmpty())
            sendErrorReply(QStringLiteral("org.grassfield.Connect1.Error.") + error, QStringLiteral("no"));
        return QStringLiteral("/run/user/1000/") + id;
    }
    void CloseFiles(const QString &id) { asked.append(QStringLiteral("close ") + id); }

    QString State() { return QString::fromUtf8(answer); }
    void SendFiles(const QString &to, const QStringList &paths)
    {
        sent.append({to, paths});
        if (!error.isEmpty())
            sendErrorReply(QStringLiteral("org.grassfield.Connect1.Error.") + error, QStringLiteral("no"));
    }

signals:
    void Changed();
};

class ConnectDevicesTest : public testing::Test
{
protected:
    void SetUp() override
    {
        const QString program = QStandardPaths::findExecutable(QStringLiteral("dbus-daemon"));
        if (program.isEmpty())
            GTEST_SKIP() << "no dbus-daemon here";
        if (!QCoreApplication::instance())
            app = std::make_unique<QCoreApplication>(argc, argv);
        daemon.start(program, {QStringLiteral("--session"), QStringLiteral("--nofork"), QStringLiteral("--print-address=1")});
        ASSERT_TRUE(daemon.waitForReadyRead(10000));
        const QString address = QString::fromUtf8(daemon.readLine()).trimmed();
        files = std::make_unique<QDBusConnection>(QDBusConnection::connectToBus(address, QStringLiteral("files")));
        service = std::make_unique<QDBusConnection>(QDBusConnection::connectToBus(address, QStringLiteral("service")));
        ASSERT_TRUE(files->isConnected() && service->isConnected());
    }

    void TearDown() override
    {
        devices.reset();
        files.reset();
        service.reset();
        QDBusConnection::disconnectFromBus(QStringLiteral("files"));
        QDBusConnection::disconnectFromBus(QStringLiteral("service"));
        daemon.kill();
        daemon.waitForFinished();
    }

    static bool until(const std::function<bool()> &done)
    {
        QElapsedTimer clock;
        clock.start();
        while (!done() && clock.elapsed() < 5000)
            QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
        return done();
    }

    void turnOn()
    {
        service->registerObject(QStringLiteral("/org/grassfield/Connect1"), &connect, QDBusConnection::ExportAllSlots | QDBusConnection::ExportAllSignals);
        ASSERT_TRUE(service->registerService(QStringLiteral("org.grassfield.Connect1")));
    }

    int argc = 1;
    char name[8] = "test";
    char *argv[2] = {name, nullptr};
    std::unique_ptr<QCoreApplication> app;
    QProcess daemon;
    std::unique_ptr<QDBusConnection> files, service;
    FakeConnect connect;
    std::unique_ptr<ConnectDevices> devices;
};
} // namespace

TEST(ConnectDevices, OnlyAPairedDeviceInReachThatMayHaveFiles)
{
    const QJsonArray all{device(kTablet, QStringLiteral("Tablet")),
                         device(kPhone, QStringLiteral("Pixel\n9\u202e")),
                         device(QString(32, QLatin1Char('c')), QStringLiteral("Away"), {{QStringLiteral("reachable"), false}}),
                         device(QString(32, QLatin1Char('d')), QStringLiteral("Asking"), {{QStringLiteral("pairing"), QStringLiteral("asking")}}),
                         device(QString(32, QLatin1Char('e')), QStringLiteral("Refused"), {{QStringLiteral("allowed"), QJsonObject{{QStringLiteral("files"), false}}}}),
                         device(QString(32, QLatin1Char('f')), QStringLiteral("Cannot"), {{QStringLiteral("usable"), QJsonArray{}}}),
                         device(QStringLiteral("../../x"), QStringLiteral("Not an id")),
                         device(QString(32, QLatin1Char('0')), QString())};
    const QVariantList got = ConnectDevices::parse(state(all));
    EXPECT_EQ(names(got), (QStringList{QStringLiteral("Pixel9"), QStringLiteral("Tablet")})) << "by name, on one plain line";
    EXPECT_EQ(got.first().toMap().value(QStringLiteral("id")).toString(), kPhone);
}

TEST(ConnectDevices, WhatIsNotTheServicesAnswerIsNoDevice)
{
    EXPECT_TRUE(ConnectDevices::parse({}).isEmpty());
    EXPECT_TRUE(ConnectDevices::parse("[1]").isEmpty());
    EXPECT_TRUE(ConnectDevices::parse(state({device(kPhone, QStringLiteral("Pixel 9"))}, 2)).isEmpty()) << "another version";
    QByteArray huge = state({device(kPhone, QStringLiteral("Pixel 9"))});
    huge.append(QByteArray(300 * 1024, ' '));
    EXPECT_TRUE(ConnectDevices::parse(huge).isEmpty());
    QJsonArray many;
    for (int i = 0; i < 40; ++i)
        many.append(device(QStringLiteral("%1").arg(i, 32, 10, QLatin1Char('0')), QStringLiteral("Phone %1").arg(i)));
    EXPECT_EQ(ConnectDevices::parse(state(many)).size(), 16);
}

TEST_F(ConnectDevicesTest, FollowsTheServiceAndSends)
{
    devices = std::make_unique<ConnectDevices>(*files);
    QStringList told;
    QObject::connect(devices.get(), &ConnectDevices::failed, devices.get(), [&](const QString &message) { told.append(message); });
    EXPECT_TRUE(devices->devices().isEmpty()) << "Connect is off";

    connect.answer = state({device(kPhone, QStringLiteral("Pixel 9"))});
    turnOn();
    ASSERT_TRUE(until([&] { return devices->devices().size() == 1; })) << "Connect was turned on";
    connect.answer = state({device(kPhone, QStringLiteral("Pixel 9")), device(kTablet, QStringLiteral("Tablet"))});
    emit connect.Changed();
    ASSERT_TRUE(until([&] { return devices->devices().size() == 2; })) << "a device came in reach";

    const QStringList paths{QStringLiteral("/home/u/a b.txt"), QStringLiteral("/home/u/Folder")};
    devices->send(kPhone, paths);
    ASSERT_TRUE(until([&] { return connect.sent.size() == 1; }));
    EXPECT_EQ(connect.sent.first(), qMakePair(kPhone, paths));
    devices->send(QString(32, QLatin1Char('9')), paths);
    ASSERT_EQ(told.size(), 1) << "not one of them: nothing is asked";
    EXPECT_EQ(connect.sent.size(), 1);
    for (const QString &error : {QStringLiteral("Unknown"), QStringLiteral("Invalid"), QStringLiteral("Failed")}) {
        connect.error = error;
        const qsizetype before = told.size();
        devices->send(kTablet, paths);
        ASSERT_TRUE(until([&] { return told.size() > before; })) << error.toStdString();
        EXPECT_TRUE(told.last().contains(QStringLiteral("Tablet"))) << told.last().toStdString();
        EXPECT_EQ(told.count(told.last()), 1) << "each says what happened: " << told.last().toStdString();
    }

    ASSERT_TRUE(service->unregisterService(QStringLiteral("org.grassfield.Connect1")));
    EXPECT_TRUE(until([&] { return devices->devices().isEmpty(); })) << "Connect was turned off";
}

namespace
{
QJsonObject phone(const QString &id, const QString &name, const QString &how, const QJsonArray &folders = {})
{
    return device(id, name, {{QStringLiteral("usable"), QJsonArray{QStringLiteral("browse")}}, {QStringLiteral("allowed"), QJsonObject{{QStringLiteral("browse"), true}}},
                             {QStringLiteral("files"), QJsonObject{{QStringLiteral("state"), how}, {QStringLiteral("folders"), folders}}}});
}
QJsonObject folder(const QString &name, const QString &path) { return {{QStringLiteral("name"), name}, {QStringLiteral("path"), path}}; }
const QString kMount = QStringLiteral("/run/user/1000/") + kPhone;
const QJsonArray kFolders{folder(QStringLiteral("Internal storage"), kMount + QStringLiteral("/storage/emulated/0")), folder(QStringLiteral("SD\ncard"), kMount + QStringLiteral("/storage/AB-12"))};
}

// CN-18: a phone's own files.
TEST(ConnectDevices, ThePhonesWhoseFilesCanBeOpened)
{
    const QJsonArray folders{kFolders.at(0), folder(QStringLiteral("Out"), kMount + QStringLiteral("/../../etc")), folder(QStringLiteral("Out"), QStringLiteral("/etc")), kFolders.at(1)};
    const QList<ConnectDevices::Phone> got = ConnectDevices::parsePhones(state({phone(kPhone, QStringLiteral("Pixel 9"), QStringLiteral("open"), folders),
                                                                                phone(kTablet, QStringLiteral("Tablet"), QStringLiteral("opening"), folders),
                                                                                device(QString(32, QLatin1Char('c')), QStringLiteral("Not allowed"))}));
    ASSERT_EQ(got.size(), 2);
    ASSERT_EQ(got.first().folders.size(), 2) << "only what is in the phone's folder of the session";
    EXPECT_EQ(got.first().folders.last(), (FileLogic::Segment{QStringLiteral("SDcard"), QUrl::fromLocalFile(kMount + QStringLiteral("/storage/AB-12"))}));
    EXPECT_FALSE(got.first().opening);
    EXPECT_TRUE(got.last().opening);
    EXPECT_TRUE(got.last().folders.isEmpty());
}

TEST_F(ConnectDevicesTest, OpensAndClosesAPhone)
{
    connect.answer = state({phone(kPhone, QStringLiteral("Pixel 9"), QStringLiteral("closed"))});
    turnOn();
    devices = std::make_unique<ConnectDevices>(*files);
    QStringList told;
    QList<QUrl> opened;
    QObject::connect(devices.get(), &ConnectDevices::failed, devices.get(), [&](const QString &message) { told.append(message); });
    QObject::connect(devices.get(), &ConnectDevices::opened, devices.get(), [&](const QString &, const QUrl &url) { opened.append(url); });
    ASSERT_TRUE(until([&] { return devices->phones().size() == 1; }));
    EXPECT_TRUE(ConnectDevices::namedFolders().isEmpty());

    connect.answer = state({phone(kPhone, QStringLiteral("Pixel 9"), QStringLiteral("open"), kFolders)});
    devices->openPhone(kPhone);
    ASSERT_TRUE(until([&] { return opened.size() == 1; }));
    EXPECT_EQ(opened.first(), QUrl::fromLocalFile(kMount + QStringLiteral("/storage/emulated/0")));
    const QList<FileLogic::Segment> named = ConnectDevices::namedFolders();
    ASSERT_EQ(named.size(), 3) << "known by the time it is shown: its title is the phone's name";
    EXPECT_EQ(named.first(), (FileLogic::Segment{QStringLiteral("Pixel 9"), QUrl::fromLocalFile(kMount + QStringLiteral("/storage/emulated/0"))}));
    EXPECT_EQ(named.last(), (FileLogic::Segment{QStringLiteral("Pixel 9"), QUrl::fromLocalFile(kMount)}));
    devices->openPhone(kPhone);
    EXPECT_EQ(opened.size(), 2) << "open already: at once";
    EXPECT_EQ(connect.asked, QStringList{QStringLiteral("open ") + kPhone});

    connect.answer = state({phone(kPhone, QStringLiteral("Pixel 9"), QStringLiteral("closed"))});
    devices->closePhone(kPhone);
    ASSERT_TRUE(until([&] { return connect.asked.size() == 2; }));
    emit connect.Changed();
    ASSERT_TRUE(until([&] { return devices->phones().first().folders.isEmpty(); }));
    EXPECT_TRUE(ConnectDevices::namedFolders().isEmpty());

    connect.error = QStringLiteral("Failed");
    devices->openPhone(kPhone);
    ASSERT_TRUE(until([&] { return told.size() == 1; }));
    EXPECT_TRUE(told.first().contains(QStringLiteral("Pixel 9")) && told.first().contains(QStringLiteral("KDE Connect"))) << "what to do, on the phone";
    connect.error = QStringLiteral("Unknown");
    devices->openPhone(kPhone);
    ASSERT_TRUE(until([&] { return told.size() == 2; }));
    EXPECT_NE(told.first(), told.last());
}

#include "tst_connectdevices.moc"
