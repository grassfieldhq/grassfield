// Grassfield Messages' backend against a stand-in grassfield-connect on a private bus (skipped without a dbus-daemon): what each
// state of the phone becomes, a thread, an answer until the phone sends it back, a new message, a picture (docs/specs/messages.md).
#include "messagesapp.h"

#include <QDBusContext>
#include <QElapsedTimer>
#include <QGuiApplication>
#include <QJsonDocument>
#include <QProcess>
#include <QStandardPaths>
#include <QTemporaryDir>

#include <gtest/gtest.h>
#include <memory>

using namespace messages;

namespace {
QString text(const QJsonObject &o)
{
    return QString::fromUtf8(QJsonDocument(o).toJson(QJsonDocument::Compact));
}
QJsonObject textMessage(int number, qint64 date, const char *words, const char *state)
{
    return {{QStringLiteral("number"), number}, {QStringLiteral("date"), date}, {QStringLiteral("text"), QLatin1String(words)}, {QStringLiteral("state"), QLatin1String(state)}, {QStringLiteral("parts"), QJsonArray()}};
}
} // namespace

class FakeConnect : public QObject, protected QDBusContext
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.grassfield.Connect1")
public:
    bool reachable = true, usable = true, allowed = true, ready = true, more = false;
    // It is an iPhone, reached over Bluetooth.
    bool near = false, refused = false, answers = true;
    QString error, errorName;
    // The one conversation, and who it is with.
    QList<QJsonObject> texts{textMessage(1, 1000, "hello", "received")};
    QString number = QStringLiteral("+33612345678");
    bool known = true;
    QStringList asked;

    void refuse()
    {
        if (!error.isEmpty())
            sendErrorReply(errorName.isEmpty() ? QStringLiteral("org.grassfield.Connect1.Error.") + error : errorName, QStringLiteral("no"));
    }

public slots:
    QString State()
    {
        const QJsonObject phone{{QStringLiteral("id"), QStringLiteral("p1")}, {QStringLiteral("name"), QStringLiteral("Pixel 9")}, {QStringLiteral("kind"), QStringLiteral("phone")},
                                {QStringLiteral("pairing"), QStringLiteral("paired")}, {QStringLiteral("reachable"), reachable},
                                {QStringLiteral("usable"), usable ? QJsonArray{QStringLiteral("messages")} : QJsonArray()},
                                {QStringLiteral("allowed"), QJsonObject{{QStringLiteral("messages"), allowed}}}};
        const QJsonObject iphone{{QStringLiteral("address"), QStringLiteral("AA:BB:CC:DD:EE:0F")}, {QStringLiteral("name"), QStringLiteral("Ewa")}, {QStringLiteral("connected"), reachable},
                                 {QStringLiteral("messages"), allowed}};
        return text({{QStringLiteral("version"), 1}, {QStringLiteral("devices"), near ? QJsonArray() : QJsonArray{phone}},
                     {QStringLiteral("alerts"), QJsonObject{{QStringLiteral("phones"), near ? QJsonArray{iphone} : QJsonArray()}}}});
    }
    QString Conversations(const QString &)
    {
        if (refused)
            return text({{QStringLiteral("state"), QStringLiteral("refused")}, {QStringLiteral("threads"), QJsonArray()}});
        if (!ready)
            return text({{QStringLiteral("state"), QStringLiteral("waiting")}, {QStringLiteral("threads"), QJsonArray()}});
        QJsonArray threads;
        if (known) {
            QJsonObject last = texts.last();
            last.insert(QStringLiteral("thread"), 5);
            last.insert(QStringLiteral("read"), false);
            last.insert(QStringLiteral("people"), QJsonArray{QJsonObject{{QStringLiteral("name"), QStringLiteral("Ana")}, {QStringLiteral("number"), number}}});
            threads.append(last);
        }
        return text({{QStringLiteral("state"), QStringLiteral("ready")}, {QStringLiteral("threads"), threads}});
    }
    QString Conversation(const QString &, qlonglong thread, int count)
    {
        asked.append(QStringLiteral("thread %1 %2").arg(thread).arg(count));
        QJsonArray list;
        for (const QJsonObject &one : std::as_const(texts))
            list.append(one);
        return text({{QStringLiteral("thread"), thread}, {QStringLiteral("messages"), list}, {QStringLiteral("answers"), answers}, {QStringLiteral("more"), more}});
    }
    QString People(const QString &) { return QStringLiteral(R"([{"name": "Bo", "number": "3631"}])"); }
    void Answer(const QString &, qlonglong thread, const QString &words)
    {
        asked.append(QStringLiteral("answer %1 %2").arg(thread).arg(words));
        refuse();
    }
    void WriteTo(const QString &, const QStringList &numbers, const QString &words)
    {
        asked.append(QStringLiteral("write %1 %2").arg(numbers.join(QLatin1Char(',')), words));
        refuse();
    }
    QString MessageFile(const QString &, qlonglong part, const QString &file)
    {
        asked.append(QStringLiteral("file %1 %2").arg(part).arg(file));
        refuse();
        return QStringLiteral("/run/x/picture.jpg");
    }
    void SetPermission(const QString &, const QString &permission, bool on)
    {
        asked.append(QStringLiteral("allow %1 %2").arg(permission).arg(on));
        allowed = on;
        emit Changed();
    }
    void SetTexts(const QString &address, bool on)
    {
        asked.append(QStringLiteral("texts %1 %2").arg(address).arg(on));
        allowed = on;
        emit Changed();
    }

signals:
    void Changed();
    void MessagesChanged(const QString &device, qlonglong thread);
};

class MessagesAppTest : public testing::Test
{
protected:
    void SetUp() override
    {
        const QString program = QStandardPaths::findExecutable(QStringLiteral("dbus-daemon"));
        if (program.isEmpty())
            GTEST_SKIP() << "no dbus-daemon here";
        daemon.start(program, {QStringLiteral("--session"), QStringLiteral("--nofork"), QStringLiteral("--print-address=1")});
        ASSERT_TRUE(daemon.waitForReadyRead(10000));
        const QString address = QString::fromUtf8(daemon.readLine()).trimmed();
        mine = std::make_unique<QDBusConnection>(QDBusConnection::connectToBus(address, QStringLiteral("messages")));
        service = std::make_unique<QDBusConnection>(QDBusConnection::connectToBus(address, QStringLiteral("service")));
        ASSERT_TRUE(mine->isConnected() && service->isConnected());
    }

    void TearDown() override
    {
        app.reset();
        mine.reset();
        service.reset();
        QDBusConnection::disconnectFromBus(QStringLiteral("messages"));
        QDBusConnection::disconnectFromBus(QStringLiteral("service"));
        daemon.kill();
        daemon.waitForFinished();
    }

    static bool until(const std::function<bool()> &done, int ms = 5000)
    {
        QElapsedTimer clock;
        clock.start();
        while (!done() && clock.elapsed() < ms)
            QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
        return done();
    }

    void turnOn()
    {
        service->registerObject(QStringLiteral("/org/grassfield/Connect1"), &connect, QDBusConnection::ExportAllSlots | QDBusConnection::ExportAllSignals);
        ASSERT_TRUE(service->registerService(QStringLiteral("org.grassfield.Connect1")));
    }

    void open()
    {
        turnOn();
        app = std::make_unique<MessagesApp>(*mine);
        ASSERT_TRUE(until([&] { return app->state() == QLatin1String("ready"); }));
    }

    QVariant shown(int row, const char *key) { return qobject_cast<RowModel *>(app->messages())->at(row).value(QLatin1String(key)); }
    int count() { return qobject_cast<RowModel *>(app->messages())->count(); }

    QProcess daemon;
    std::unique_ptr<QDBusConnection> mine, service;
    FakeConnect connect;
    std::unique_ptr<MessagesApp> app;
};

TEST_F(MessagesAppTest, SaysWhyThereIsNothing)
{
    app = std::make_unique<MessagesApp>(*mine);
    EXPECT_EQ(app->state(), QStringLiteral("off"));
    connect.reachable = connect.usable = connect.allowed = connect.ready = false;
    turnOn();
    ASSERT_TRUE(until([&] { return app->state() == QLatin1String("away"); }));
    EXPECT_EQ(app->phoneName(), QStringLiteral("Pixel 9"));
    connect.reachable = true;
    emit connect.Changed();
    ASSERT_TRUE(until([&] { return app->state() == QLatin1String("cannot"); }));
    connect.usable = true;
    emit connect.Changed();
    ASSERT_TRUE(until([&] { return app->state() == QLatin1String("closed"); }));
    app->allow();
    ASSERT_TRUE(until([&] { return app->state() == QLatin1String("waiting"); }));
    EXPECT_EQ(connect.asked, QStringList{QStringLiteral("allow messages 1")});
    connect.ready = true;
    emit connect.MessagesChanged(QStringLiteral("p1"), -1);
    ASSERT_TRUE(until([&] { return app->state() == QLatin1String("ready"); }));
    EXPECT_EQ(qobject_cast<RowModel *>(app->threads())->count(), 1);
    // The phone goes: nothing of its messages stays in the window.
    app->openThread(QStringLiteral("5"));
    ASSERT_TRUE(until([&] { return count() == 1; }));
    connect.reachable = false;
    emit connect.Changed();
    ASSERT_TRUE(until([&] { return app->state() == QLatin1String("away"); }));
    EXPECT_EQ(count(), 0);
    EXPECT_EQ(qobject_cast<RowModel *>(app->threads())->count(), 0);
    // It comes back: the same conversation.
    connect.reachable = true;
    emit connect.Changed();
    ASSERT_TRUE(until([&] { return count() == 1; }));
    EXPECT_EQ(app->thread(), QStringLiteral("5"));
}

// An iPhone (lot C7): allowed by its address, and its owner's refusal on it is said until it is taken back.
TEST_F(MessagesAppTest, AnIPhoneMayRefuseOnIt)
{
    const QString address = QStringLiteral("AA:BB:CC:DD:EE:0F");
    connect.near = true;
    connect.allowed = false;
    turnOn();
    app = std::make_unique<MessagesApp>(*mine);
    ASSERT_TRUE(until([&] { return app->state() == QLatin1String("closed"); }));
    EXPECT_TRUE(app->bluetooth());
    connect.refused = true;
    app->allow();
    ASSERT_TRUE(until([&] { return app->state() == QLatin1String("refused"); }));
    EXPECT_EQ(connect.asked, QStringList{QStringLiteral("texts AA:BB:CC:DD:EE:0F 1")});
    connect.refused = false;
    emit connect.MessagesChanged(address, -1);
    ASSERT_TRUE(until([&] { return app->state() == QLatin1String("ready"); }));
    app->openThread(QStringLiteral("5"));
    ASSERT_TRUE(until([&] { return count() == 1; }));
    EXPECT_TRUE(app->answers());
    // A group: it is read, and cannot be answered from here.
    connect.answers = false;
    emit connect.MessagesChanged(address, 5);
    ASSERT_TRUE(until([&] { return !app->answers(); }));
    app->compose();
    EXPECT_TRUE(app->answers());
    EXPECT_EQ(app->numberOf(QStringLiteral("ama@example.org")), QStringLiteral("ama@example.org"));
    // Taken back on the phone: nothing of it stays.
    connect.refused = true;
    emit connect.MessagesChanged(address, -1);
    ASSERT_TRUE(until([&] { return app->state() == QLatin1String("refused"); }));
    EXPECT_EQ(qobject_cast<RowModel *>(app->threads())->count(), 0);
}

TEST_F(MessagesAppTest, AThreadIsReadAndGrows)
{
    connect.more = true;
    open();
    RowModel *threads = qobject_cast<RowModel *>(app->threads());
    EXPECT_FALSE(threads->at(0).value(QStringLiteral("read")).toBool());
    app->openThread(QStringLiteral("5"));
    ASSERT_TRUE(until([&] { return count() == 1; }));
    EXPECT_EQ(app->title(), QStringLiteral("Ana"));
    EXPECT_TRUE(app->more());
    EXPECT_TRUE(threads->at(0).value(QStringLiteral("read")).toBool()) << "opened here";
    app->older();
    EXPECT_EQ(connect.asked, QStringList{QStringLiteral("thread 5 40")}) << "the phone has not given the first forty yet";
    for (int i = 2; i <= MessagesApp::kPage; ++i)
        connect.texts.append(textMessage(i, 1000 + i, "x", "received"));
    emit connect.MessagesChanged(QStringLiteral("p1"), 5);
    ASSERT_TRUE(until([&] { return count() == MessagesApp::kPage; }));
    connect.asked.clear();
    app->older();
    ASSERT_TRUE(until([&] { return !connect.asked.isEmpty(); }));
    EXPECT_EQ(connect.asked, QStringList{QStringLiteral("thread 5 80")});
    // Another phone's messages are not this one's.
    connect.asked.clear();
    emit connect.MessagesChanged(QStringLiteral("p2"), 5);
    until([] { return false; }, 200);
    EXPECT_TRUE(connect.asked.isEmpty());
}

TEST_F(MessagesAppTest, AnAnswerStaysOnItsWayUntilThePhoneGivesItBack)
{
    open();
    app->openThread(QStringLiteral("5"));
    ASSERT_TRUE(until([&] { return count() == 1; }));
    app->answer(QStringLiteral("  "));
    EXPECT_EQ(count(), 1);
    app->answer(QStringLiteral("on my way"));
    ASSERT_EQ(count(), 2);
    EXPECT_EQ(shown(0, "state").toString(), QStringLiteral("sending"));
    ASSERT_TRUE(until([&] { return connect.asked.contains(QStringLiteral("answer 5 on my way")); }));
    connect.texts.append(textMessage(2, 2000, "on my way", "sent"));
    emit connect.MessagesChanged(QStringLiteral("p1"), 5);
    ASSERT_TRUE(until([&] { return shown(0, "state").toString() == QLatin1String("sent"); }));
    EXPECT_EQ(count(), 2) << "once, not twice";

    // Refused: it stays, and can be sent again or taken away.
    connect.error = QStringLiteral("Failed");
    app->answer(QStringLiteral("no"));
    ASSERT_TRUE(until([&] { return shown(0, "state").toString() == QLatin1String("failed"); }));
    connect.error.clear();
    app->setConfirmMs(50);
    app->again(shown(0, "pending").toInt());
    EXPECT_EQ(shown(0, "state").toString(), QStringLiteral("sending"));
    ASSERT_TRUE(until([&] { return shown(0, "state").toString() == QLatin1String("unconfirmed"); }));
    EXPECT_EQ(connect.asked.count(QStringLiteral("answer 5 no")), 2);
    app->discard(shown(0, "pending").toInt());
    EXPECT_EQ(count(), 2);
}

TEST_F(MessagesAppTest, ANewMessageOpensItsConversation)
{
    connect.known = false;
    open();
    app->compose();
    EXPECT_TRUE(app->composing());
    ASSERT_TRUE(until([&] { return !app->suggestions(QStringLiteral("bo")).isEmpty(); }));
    EXPECT_FALSE(app->writeTo(QStringLiteral("nobody"), QStringLiteral("hi")));
    EXPECT_EQ(app->threadWith(QStringLiteral("06 12 34 56 78")), QString());
    ASSERT_TRUE(app->writeTo(QStringLiteral("06 12 34 56 78"), QStringLiteral("hi")));
    EXPECT_EQ(shown(0, "state").toString(), QStringLiteral("sending"));
    ASSERT_TRUE(until([&] { return connect.asked.contains(QStringLiteral("write 06 12 34 56 78 hi")); }));
    connect.known = true;
    connect.texts = {textMessage(9, 3000, "hi", "sent")};
    emit connect.MessagesChanged(QStringLiteral("p1"), 5);
    ASSERT_TRUE(until([&] { return app->thread() == QLatin1String("5") && count() == 1; }));
    EXPECT_FALSE(app->composing());
    EXPECT_EQ(shown(0, "state").toString(), QStringLiteral("sent"));
    EXPECT_EQ(app->threadWith(QStringLiteral("06 12 34 56 78")), QStringLiteral("5")) << "+33 6 12… is the same person";
}

// "ok", then "ok" again: the phone gives one back, and the other is still on its way.
TEST_F(MessagesAppTest, TwoOfTheSameWordsAreTwoMessages)
{
    open();
    app->openThread(QStringLiteral("5"));
    ASSERT_TRUE(until([&] { return count() == 1; }));
    app->answer(QStringLiteral("ok"));
    app->answer(QStringLiteral("ok"));
    ASSERT_TRUE(until([&] { return connect.asked.count(QStringLiteral("answer 5 ok")) == 2; }));
    connect.texts.append(textMessage(2, 2000, "ok", "sent"));
    emit connect.MessagesChanged(QStringLiteral("p1"), 5);
    ASSERT_TRUE(until([&] { return shown(1, "state").toString() == QLatin1String("sent") || shown(0, "state").toString() == QLatin1String("sent"); }));
    EXPECT_EQ(count(), 3);
    // Told again of the same one: nothing more came.
    emit connect.MessagesChanged(QStringLiteral("p1"), 5);
    until([] { return false; }, 200);
    EXPECT_EQ(count(), 3);
    EXPECT_EQ(shown(0, "state").toString(), QStringLiteral("sending"));
    connect.texts.append(textMessage(3, 2000, "ok", "sent")); // in the same second
    emit connect.MessagesChanged(QStringLiteral("p1"), 5);
    ASSERT_TRUE(until([&] { return shown(0, "state").toString() == QLatin1String("sent"); }));
    EXPECT_EQ(count(), 3);
}

// Written to somebody new, refused once another conversation is open: it is said there, and kept in New Message.
TEST_F(MessagesAppTest, ANewMessageThatFailsLaterIsNotLost)
{
    open();
    QStringList told;
    QObject::connect(app.get(), &MessagesApp::failed, app.get(), [&](const QString &m) { told.append(m); });
    app->compose();
    ASSERT_TRUE(until([&] { return !app->suggestions(QStringLiteral("bo")).isEmpty(); }));
    connect.error = QStringLiteral("Failed");
    ASSERT_TRUE(app->writeTo(QStringLiteral("Bo"), QStringLiteral("come at eight")));
    app->openThread(QStringLiteral("5"));
    ASSERT_TRUE(until([&] { return !told.isEmpty(); }));
    EXPECT_TRUE(told.first().contains(QLatin1String("Bo"))) << qPrintable(told.first());
    ASSERT_TRUE(until([&] { return count() == 1; }));
    app->compose();
    ASSERT_EQ(count(), 1);
    EXPECT_EQ(shown(0, "text").toString(), QStringLiteral("come at eight"));
    EXPECT_EQ(shown(0, "state").toString(), QStringLiteral("failed"));
    EXPECT_EQ(shown(0, "to").toString(), QStringLiteral("Bo"));
    // Left once more and come back to, it is still there; then it goes, in its conversation, and not in place of the one being written.
    app->openThread(QStringLiteral("5"));
    app->compose();
    connect.error.clear();
    app->again(shown(0, "pending").toInt());
    ASSERT_TRUE(until([&] { return connect.asked.count(QStringLiteral("write 3631 come at eight")) == 2; }));
    connect.number = QStringLiteral("3631");
    connect.texts = {textMessage(9, 3000, "come at eight", "sent")};
    emit connect.MessagesChanged(QStringLiteral("p1"), 5);
    ASSERT_TRUE(until([&] { return count() == 0; }));
    EXPECT_TRUE(app->composing());
    EXPECT_EQ(told.size(), 1);
}

// The person answers before the phone gives the message back: its conversation is there all the same.
TEST_F(MessagesAppTest, AnAnswerCanComeBeforeTheMessageIsGivenBack)
{
    connect.known = false;
    open();
    app->compose();
    ASSERT_TRUE(app->writeTo(QStringLiteral("06 12 34 56 78"), QStringLiteral("hi")));
    ASSERT_TRUE(until([&] { return connect.asked.contains(QStringLiteral("write 06 12 34 56 78 hi")); }));
    connect.known = true;
    connect.texts = {textMessage(9, 3000, "hi", "sent"), textMessage(10, 3001, "who is it?", "received")};
    emit connect.MessagesChanged(QStringLiteral("p1"), 5);
    ASSERT_TRUE(until([&] { return app->thread() == QLatin1String("5") && count() == 2; }));
    EXPECT_EQ(shown(1, "state").toString(), QStringLiteral("sent"));
}

// An answer refused while another conversation is open; and a phone that says nothing in time did not refuse.
TEST_F(MessagesAppTest, AnAnswerThatFailsElsewhereIsSaid)
{
    open();
    QStringList told;
    QObject::connect(app.get(), &MessagesApp::failed, app.get(), [&](const QString &m) { told.append(m); });
    app->openThread(QStringLiteral("5"));
    ASSERT_TRUE(until([&] { return app->title() == QLatin1String("Ana"); }));
    connect.error = QStringLiteral("Failed");
    app->answer(QStringLiteral("no"));
    ASSERT_TRUE(until([&] { return shown(0, "state").toString() == QLatin1String("failed"); }));
    EXPECT_TRUE(told.isEmpty()) << "it is there to see";
    app->discard(shown(0, "pending").toInt());
    app->answer(QStringLiteral("no"));
    app->compose();
    ASSERT_TRUE(until([&] { return told.size() == 1; }));
    EXPECT_TRUE(told.first().contains(QLatin1String("Ana"))) << qPrintable(told.first());
    app->openThread(QStringLiteral("5"));
    EXPECT_EQ(shown(0, "state").toString(), QStringLiteral("failed"));
    app->discard(shown(0, "pending").toInt());
    connect.errorName = QStringLiteral("org.freedesktop.DBus.Error.NoReply");
    app->answer(QStringLiteral("maybe"));
    ASSERT_TRUE(until([&] { return shown(0, "state").toString() == QLatin1String("unconfirmed"); }));
}

// A conversation written in before it was read: an old message with the same words is not this one.
TEST_F(MessagesAppTest, AnOldMessageIsNotTheOneJustSent)
{
    connect.texts = {textMessage(1, 1000, "ok", "sent")};
    open();
    app->openThread(QStringLiteral("5"));
    app->answer(QStringLiteral("ok"));
    ASSERT_TRUE(until([&] { return count() == 2; }));
    until([] { return false; }, 200);
    EXPECT_EQ(count(), 2);
    EXPECT_EQ(shown(0, "state").toString(), QStringLiteral("sending"));
}

TEST_F(MessagesAppTest, APictureOpensInTheViewer)
{
    open();
    QStringList started, told;
    app->start = [&](const QString &program, const QStringList &args) {
        started = QStringList{program.section(QLatin1Char('/'), -1)} + args;
        return true;
    };
    QObject::connect(app.get(), &MessagesApp::failed, app.get(), [&](const QString &m) { told.append(m); });
    app->openPart(QStringLiteral("9007199254740993"), QStringLiteral("PART_1"));
    EXPECT_EQ(app->fetching(), QStringLiteral("9007199254740993"));
    ASSERT_TRUE(until([&] { return app->fetching().isEmpty(); }));
    EXPECT_EQ(connect.asked.last(), QStringLiteral("file 9007199254740993 PART_1"));
    EXPECT_EQ(started, (QStringList{QStringLiteral("grassfield-preview"), QStringLiteral("--"), QStringLiteral("/run/x/picture.jpg")}));
    connect.error = QStringLiteral("Failed");
    started.clear();
    app->openPart(QStringLiteral("1"), QStringLiteral("PART_1"));
    ASSERT_TRUE(until([&] { return !told.isEmpty(); }));
    EXPECT_TRUE(started.isEmpty());
    app->openConnectSettings();
    EXPECT_EQ(started, (QStringList{QStringLiteral("grassfield-settings"), QStringLiteral("--section=connect")}));
}

TEST_F(MessagesAppTest, ThePhoneAskedForMayComeLater)
{
    app = std::make_unique<MessagesApp>(*mine);
    app->setPhone(QStringLiteral("p1"));
    turnOn();
    ASSERT_TRUE(until([&] { return app->state() == QLatin1String("ready"); }));
    EXPECT_EQ(app->phone(), QStringLiteral("p1"));
}

int main(int argc, char **argv)
{
    qputenv("QT_QPA_PLATFORM", "offscreen");
    // The settings of the test, not of whoever runs it.
    const QTemporaryDir home;
    qputenv("XDG_CONFIG_HOME", home.path().toUtf8());
    QGuiApplication app(argc, argv);
    ::testing::InitGoogleTest(&argc, argv);
    return RUN_ALL_TESTS();
}

#include "tst_messagesapp.moc"
