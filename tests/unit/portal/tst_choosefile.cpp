// The file the person gives to José (choosefile.h; ADR-0127 D-9, docs/specs/jose.md section 4): what it asks of the portal's frontend, and what it makes of each answer, against a frontend of the
// test's own on the private bus of tst_filechooser.cpp.
#include "choosefile.h"

#include <QCoreApplication>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QTimer>

#include <gtest/gtest.h>

using grassfield::portal::ChooseExit;
using grassfield::portal::ChooseFile;

extern QString g_address;

namespace {

QDBusConnection connection(const QString &name)
{
    return QDBusConnection::connectToBus(g_address, name);
}

// The portal's frontend, as far as a choice of one file goes.
class Frontend : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.portal.FileChooser")

public:
    explicit Frontend(const QDBusConnection &bus)
        : m_bus(bus)
    {
    }

    QString title;
    QVariantMap options;
    uint code = 0;
    QStringList uris;
    // It names the request itself, as one older than handle_token; or it goes before the person has chosen.
    bool old = false;
    bool goes = false;

public Q_SLOTS:
    QDBusObjectPath OpenFile(const QString &, const QString &asked, const QVariantMap &with, const QDBusMessage &message)
    {
        title = asked;
        options = with;
        const QString path = old ? QStringLiteral("/org/freedesktop/portal/desktop/request/other")
                                 : ChooseFile::requestPath(message.service(), with.value(QStringLiteral("handle_token")).toString());
        QTimer::singleShot(50, this, [this, path] {
            if (goes) {
                m_bus.unregisterService(QStringLiteral("org.freedesktop.portal.Desktop"));
                return;
            }
            QDBusMessage response = QDBusMessage::createSignal(path, QStringLiteral("org.freedesktop.portal.Request"), QStringLiteral("Response"));
            response << code << QVariantMap{{QStringLiteral("uris"), uris}};
            m_bus.send(response);
        });
        return QDBusObjectPath(path);
    }

private:
    QDBusConnection m_bus;
};

class ChooseFileTest : public ::testing::Test
{
protected:
    void SetUp() override
    {
        ASSERT_TRUE(bus.registerObject(QStringLiteral("/org/freedesktop/portal/desktop"), &frontend, QDBusConnection::ExportAllSlots));
        ASSERT_TRUE(bus.registerService(QStringLiteral("org.freedesktop.portal.Desktop")));
    }
    void TearDown() override
    {
        bus.unregisterService(QStringLiteral("org.freedesktop.portal.Desktop"));
        bus.unregisterObject(QStringLiteral("/org/freedesktop/portal/desktop"));
        QDBusConnection::disconnectFromBus(QStringLiteral("choose-frontend"));
        QDBusConnection::disconnectFromBus(QStringLiteral("choose-client"));
    }

    ChooseExit choose(QString &path)
    {
        ChooseFile chooser(connection(QStringLiteral("choose-client")), QStringLiteral("Choose a file for José"));
        return chooser.run(path);
    }

    QDBusConnection bus = connection(QStringLiteral("choose-frontend"));
    Frontend frontend{bus};
};

} // namespace

TEST_F(ChooseFileTest, TheFileThePersonChose)
{
    frontend.uris = {QStringLiteral("file:///home/ana/Mes%20notes/%C3%A9t%C3%A9.txt")};
    QString path;
    EXPECT_EQ(choose(path), ChooseExit::Chosen);
    EXPECT_EQ(path, QStringLiteral("/home/ana/Mes notes/été.txt"));
    EXPECT_EQ(frontend.title, QStringLiteral("Choose a file for José"));
    EXPECT_FALSE(frontend.options.value(QStringLiteral("multiple")).toBool());
}

TEST_F(ChooseFileTest, AnOlderFrontendNamesTheRequest)
{
    frontend.old = true;
    frontend.uris = {QStringLiteral("file:///tmp/a.txt")};
    QString path;
    EXPECT_EQ(choose(path), ChooseExit::Chosen);
    EXPECT_EQ(path, QStringLiteral("/tmp/a.txt"));
}

TEST_F(ChooseFileTest, GivenUpOrFailed)
{
    QString path;
    frontend.code = 1;
    EXPECT_EQ(choose(path), ChooseExit::GivenUp);
    frontend.code = 2;
    EXPECT_EQ(choose(path), ChooseExit::Failed);
    frontend.goes = true;
    EXPECT_EQ(choose(path), ChooseExit::Failed);
    // And with nobody there to ask.
    EXPECT_EQ(choose(path), ChooseExit::Failed);
    EXPECT_TRUE(path.isEmpty());
}

TEST(ChooseFile, WhatAnAnswerSays)
{
    const auto read = [](const QStringList &uris) {
        QString path;
        const ChooseExit exit = ChooseFile::read(0, {{QStringLiteral("uris"), uris}}, path);
        return exit == ChooseExit::Chosen ? path : QStringLiteral("-");
    };
    EXPECT_EQ(read({QStringLiteral("file:///a%20b")}), QStringLiteral("/a b"));
    EXPECT_EQ(read({}), QStringLiteral("-"));
    EXPECT_EQ(read({QStringLiteral("file:///a"), QStringLiteral("file:///b")}), QStringLiteral("-"));
    EXPECT_EQ(read({QStringLiteral("https://example.org/a")}), QStringLiteral("-"));
    EXPECT_EQ(read({QStringLiteral("file:///a%0Ab")}), QStringLiteral("-"));
}

#include "tst_choosefile.moc"
