// The window's side of the synchronisation (docs/specs/passwords.md, "Between devices"): each step asks the person, what it does to the units of the session,
// what is shown and for how long, and the short run that has no window.
#include "devices.h"
#include "fakevault.h"
#include "passwordsapp.h"
#include "synconce.h"

#include <QClipboard>
#include <QDateTime>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QGuiApplication>
#include <QMetaEnum>
#include <QMimeData>
#include <QTemporaryDir>

using namespace passwords;
using What = Confirmation::What;
using Answer = Confirmation::Answer;

namespace {

bool until(const std::function<bool()> &done, int ms = 20000)
{
    QElapsedTimer clock;
    clock.start();
    while (!done() && clock.elapsed() < ms)
        QCoreApplication::processEvents(QEventLoop::AllEvents, 5);
    return done();
}

class Person : public Confirmation
{
public:
    QList<What> asked;
    Answer next = Answer::Granted;

    void ask(What what, std::function<void(Answer)> done) override
    {
        asked.append(what);
        m_desk.later([done, answer = next] { done(answer); });
    }

private:
    Desk m_desk;
};

} // namespace

TEST(FakeVaultTest, AnswersNobodyOnceItIsGone)
{
    bool answered = false;
    {
        FakeVault vault;
        vault.list({}, [&](Vault::Result, const Vault::Contents &) { answered = true; });
    }
    QCoreApplication::processEvents();
    EXPECT_FALSE(answered);
    FakeVault vault;
    vault.list({}, [&](Vault::Result, const Vault::Contents &) { answered = true; });
    vault = FakeVault(); // made new, it is still there
    EXPECT_TRUE(until([&] { return answered; }));
}

class DevicesTest : public testing::Test
{
protected:
    void SetUp() override
    {
        // A systemctl that writes what it is told.
        QFile script(dir.filePath(s("systemctl")));
        ASSERT_TRUE(script.open(QIODevice::WriteOnly));
        script.write("#!/usr/bin/bash\necho \"$*\" >>'" + dir.filePath(s("units")).toUtf8() + "'\n");
        ASSERT_TRUE(script.setPermissions(QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner));
        vault.keep(loginAttributes(s("https://a.example"), s("ana")), "a1");
        open();
        file = QUrl::fromLocalFile(dir.filePath(s("Shared.kdbx")));
    }
    void open()
    {
        app = std::make_unique<PasswordsApp>(&vault, &person, PasswordsApp::Places{{}, dir.filePath(s("state")), dir.filePath(s("systemctl"))});
        devices = app->devices();
        devices->sync()->kdf.memory = 16 * 1024, devices->sync()->kdf.passes = 1, devices->sync()->kdf.lanes = 1;
        devices->soonMs = 10;
        QObject::connect(devices, &Devices::refused, [this](const QString &message) { said.append(message); });
        QObject::connect(app.get(), &PasswordsApp::failed, [this](const QString &message) { said.append(message); });
        app->setFront(true);
        ASSERT_TRUE(until([&] { return app->state() == s("ready"); }));
    }
    QStringList units() const
    {
        QFile log(dir.filePath(s("units")));
        return log.open(QIODevice::ReadOnly) ? QString::fromUtf8(log.readAll()).split(QLatin1Char('\n'), Qt::SkipEmptyParts) : QStringList();
    }
    bool idle() { return until([&] { return !devices->busy() && !devices->running(); }); }

    QTemporaryDir dir;
    FakeVault vault;
    Person person;
    std::unique_ptr<PasswordsApp> app;
    Devices *devices = nullptr;
    QUrl file;
    QStringList said;
    const QString phrase = s("hazy-otter-92-lantern");
};

TEST_F(DevicesTest, OnAndOff)
{
    EXPECT_FALSE(devices->on());
    devices->create(file, phrase);
    ASSERT_TRUE(until([&] { return devices->on(); }));
    ASSERT_TRUE(idle());
    EXPECT_EQ(person.asked, QList<What>{What::Devices});
    EXPECT_EQ(devices->file(), s("Shared.kdbx"));
    EXPECT_EQ(devices->trouble(), QString());
    EXPECT_FALSE(devices->last().isEmpty());
    ASSERT_TRUE(until([&] { return units().size() == 1; }));
    EXPECT_EQ(units().at(0), s("--user enable --now --quiet grassfield-passwords-sync.timer grassfield-passwords-sync.path"));
    // The window opened again knows it.
    app.reset();
    open();
    EXPECT_TRUE(devices->on());
    ASSERT_TRUE(idle());
    person.asked.clear();
    devices->leave();
    ASSERT_TRUE(until([&] { return !devices->on(); }));
    EXPECT_EQ(person.asked, QList<What>{What::Devices});
    ASSERT_TRUE(until([&] { return units().size() == 2; }));
    EXPECT_EQ(units().at(1), s("--user disable --now --quiet grassfield-passwords-sync.timer grassfield-passwords-sync.path"));
    EXPECT_TRUE(QFileInfo::exists(file.toLocalFile()));
    // Said with a word of its own by the list of the app: nothing of it is there.
    EXPECT_EQ(app->total(), 1);
}

TEST_F(DevicesTest, WithoutAYesNothingHappens)
{
    for (const Answer answer : {Answer::Refused, Answer::Closed, Answer::NoSheet, Answer::Unavailable}) {
        person.next = answer;
        said.clear();
        devices->create(file, phrase);
        ASSERT_TRUE(until([&] { return !said.isEmpty(); }));
        EXPECT_TRUE(said.at(0).contains(s("nothing was changed"))) << qPrintable(said.at(0));
        EXPECT_FALSE(devices->on());
        EXPECT_FALSE(devices->busy());
        EXPECT_FALSE(QFileInfo::exists(file.toLocalFile()));
    }
    // A yes to "read a password" is not one to this: each has its question, and an easy password has none.
    person.next = Answer::Granted;
    app->setCurrent(vault.kept.firstKey());
    app->reveal();
    ASSERT_TRUE(until([&] { return !app->shown().isEmpty(); }));
    person.asked.clear();
    said.clear();
    devices->create(file, s("password1"));
    EXPECT_EQ(said.size(), 1);
    EXPECT_TRUE(person.asked.isEmpty());
    devices->create(file, phrase);
    ASSERT_TRUE(until([&] { return devices->on(); }));
    EXPECT_EQ(person.asked, QList<What>{What::Devices});
    ASSERT_TRUE(idle());
    EXPECT_EQ(devices->strength(s("password1")), s("easy"));
    EXPECT_EQ(devices->strength(phrase), s("strong"));
    EXPECT_EQ(devices->strength(QString()), QString());
}

TEST_F(DevicesTest, WhatIsWrongIsSaid)
{
    devices->join(file, phrase);
    ASSERT_TRUE(until([&] { return !said.isEmpty(); }));
    EXPECT_TRUE(said.at(0).contains(s("not where it was")));
    said.clear();
    {
        QFile other(file.toLocalFile());
        ASSERT_TRUE(other.open(QIODevice::WriteOnly));
        other.write("something else, of the person");
    }
    devices->create(file, phrase);
    ASSERT_TRUE(until([&] { return !said.isEmpty(); }));
    EXPECT_TRUE(said.at(0).contains(s("already a file")));
    EXPECT_FALSE(devices->on());
    // An address that is no file of this computer is refused before any question.
    person.asked.clear();
    devices->join(QUrl(s("https://example.com/x.kdbx")), phrase);
    until([] { return false; }, 30);
    EXPECT_TRUE(person.asked.isEmpty());
    // Each trouble has its sentence.
    const QMetaEnum all = QMetaEnum::fromType<Sync::Problem>();
    for (int i = 0; i < all.keyCount(); ++i) {
        const Sync::Problem one = Sync::Problem(all.value(i));
        const bool silent = one == Sync::Problem::None || one == Sync::Problem::GoneFromFile || one == Sync::Problem::GoneFromVault;
        EXPECT_EQ(Devices::said(one).isEmpty(), silent) << all.key(i);
    }
}

// The file of another device has the password it has: one that is easy to guess is used, and said.
TEST_F(DevicesTest, AFileWithAnEasyPassword)
{
    FakeVault theirs;
    Sync other(&theirs, dir.filePath(s("other")));
    other.kdf = devices->sync()->kdf;
    std::optional<Sync::Problem> made;
    other.create(file.toLocalFile(), "password1", [&](Sync::Problem problem) { made = problem; });
    ASSERT_TRUE(until([&] { return made.has_value() && !other.running(); }));
    ASSERT_EQ(*made, Sync::Problem::None);
    EXPECT_FALSE(devices->easy());
    devices->join(file, s("password1"));
    ASSERT_TRUE(until([&] { return devices->on(); }));
    ASSERT_TRUE(idle());
    EXPECT_TRUE(devices->easy());
    EXPECT_TRUE(said.isEmpty());
    EXPECT_EQ(devices->trouble(), QString());
    // It has a better one since, typed here.
    QFile::remove(file.toLocalFile());
    made.reset();
    other.create(file.toLocalFile(), phrase.toUtf8(), [&](Sync::Problem problem) { made = problem; });
    ASSERT_TRUE(until([&] { return made.has_value() && !other.running(); }));
    devices->join(file, phrase);
    ASSERT_TRUE(until([&] { return !devices->easy(); }));
    ASSERT_TRUE(idle());
    EXPECT_EQ(devices->trouble(), QString());
}

TEST_F(DevicesTest, TheFilesPasswordIsAShortVisit)
{
    devices->create(file, phrase);
    ASSERT_TRUE(until([&] { return devices->on(); }));
    ASSERT_TRUE(idle());
    person.asked.clear();
    devices->shownMs = 100;
    devices->reveal();
    ASSERT_TRUE(until([&] { return devices->shown() == phrase; }));
    // It opens all of them wherever the file is: a yes that polkit kept for one password does not serve.
    EXPECT_EQ(person.asked, QList<What>{What::Devices});
    ASSERT_TRUE(until([&] { return devices->shown().isEmpty(); }, 3000));
    devices->shownMs = 60000;
    devices->reveal();
    ASSERT_TRUE(until([&] { return devices->shown() == phrase; }));
    app->setFront(false);
    EXPECT_TRUE(devices->shown().isEmpty());
    app->setFront(true);
    devices->copy();
    ASSERT_TRUE(until([&] { return QGuiApplication::clipboard()->text() == phrase; }));
    EXPECT_EQ(QGuiApplication::clipboard()->mimeData()->data(s("x-kde-passwordManagerHint")), "secret");
    EXPECT_EQ(person.asked, (QList<What>{What::Devices, What::Devices, What::Devices})) << "each time";
    said.clear();
    person.next = Answer::Closed;
    devices->conceal();
    devices->reveal();
    ASSERT_TRUE(until([&] { return !said.isEmpty(); }));
    EXPECT_TRUE(said.at(0).contains(s("Nothing was shown"))) << qPrintable(said.at(0));
    EXPECT_TRUE(devices->shown().isEmpty());
    person.next = Answer::Granted;
    // Asked, then hidden before the Vault answers: it does not come up.
    vault.slow = true;
    vault.held = nullptr;
    devices->reveal();
    ASSERT_TRUE(until([&] { return bool(vault.held); }));
    devices->conceal();
    vault.held();
    vault.slow = false;
    until([] { return false; }, 30);
    EXPECT_TRUE(devices->shown().isEmpty());
}

TEST_F(DevicesTest, AChangeInTheAppGoesByItself)
{
    devices->create(file, phrase);
    ASSERT_TRUE(until([&] { return devices->on(); }));
    ASSERT_TRUE(idle());
    int runs = 0, brought = 0;
    QObject::connect(devices->sync(), &Sync::finished, [&](const Sync::Report &report) { runs += report.sent; });
    QObject::connect(devices, &Devices::brought, [&] { ++brought; });
    app->add(s("b.example"), s("bob"), s("a new one, from here"));
    ASSERT_TRUE(until([&] { return runs == 1; }));
    // Another device adds one: the list has it after the next run.
    FakeVault theirs;
    Sync other(&theirs, dir.filePath(s("other")));
    std::optional<Sync::Problem> joined;
    theirs.keep(loginAttributes(s("https://c.example"), s("cid")), "c1");
    other.join(file.toLocalFile(), phrase.toUtf8(), [&](Sync::Problem problem) { joined = problem; });
    ASSERT_TRUE(until([&] { return joined.has_value() && !other.running(); }));
    ASSERT_EQ(*joined, Sync::Problem::None);
    devices->now();
    ASSERT_TRUE(until([&] { return app->total() == 3; }));
    EXPECT_EQ(brought, 1);
    ASSERT_TRUE(idle());
    // Another user name is another item here and the same entry there.
    for (int i = 0; i < app->entries()->count(); ++i) {
        const QVariantMap row = app->entries()->at(i);
        if (row.value(s("title")) == s("c.example"))
            app->setCurrent(row.value(s("key")).toString());
    }
    bool editable = false;
    QObject::connect(app.get(), &PasswordsApp::editable, [&] { editable = true; });
    app->edit();
    ASSERT_TRUE(until([&] { return editable; }));
    app->save(s("cid.new"), QString());
    ASSERT_TRUE(until([&] { return runs == 2; }));
    ASSERT_TRUE(idle());
    std::optional<Sync::Report> report;
    QObject::connect(&other, &Sync::finished, [&](const Sync::Report &r) { report = r; });
    other.run();
    ASSERT_TRUE(until([&] { return report.has_value(); }));
    EXPECT_EQ(report->removed, 0) << "a name that changes deletes nothing";
    int names = 0;
    for (const FakeVault::Kept &one : std::as_const(theirs.kept))
        names += one.item.attributes.value(s("user")) == s("cid.new") && one.secret == "c1";
    EXPECT_EQ(names, 1);
}

// A browser saves a password while the window is in front, which is told nothing, and the window gives the login another name then. Another device had saved an
// earlier one: it does not take the place of the last that was typed.
TEST_F(DevicesTest, SavedByABrowserJustBeforeANewName)
{
    for (const bool plain : {false, true}) {
        const QString site = s("https://a.example"), name = QString::number(plain);
        vault = FakeVault();
        vault.text = plain;
        const auto now = int(QDateTime::currentSecsSinceEpoch());
        vault.last = now - 1000;
        const QString login = vault.keep(loginAttributes(site, s("ana")), plain ? R"(first\one)" : "first"); // (which a Vault without a password would change)
        dir.remove();
        ASSERT_TRUE(QDir().mkpath(dir.path()));
        open();
        devices->create(file, phrase);
        ASSERT_TRUE(until([&] { return devices->on(); }));
        ASSERT_TRUE(idle());
        FakeVault theirs;
        theirs.last = now - 900;
        Sync other(&theirs, dir.filePath(s("other-") + name));
        const auto run = [&](Sync &sync) {
            ASSERT_TRUE(until([&] { return !sync.running(); }));
            bool done = false;
            const auto connection = QObject::connect(&sync, &Sync::finished, [&](const Sync::Report &report) { done = report.problem == Sync::Problem::None; });
            sync.run();
            EXPECT_TRUE(until([&] { return done && !sync.running(); }));
            QObject::disconnect(connection);
        };
        std::optional<Sync::Problem> joined;
        other.join(file.toLocalFile(), phrase.toUtf8(), [&](Sync::Problem problem) { joined = problem; });
        ASSERT_TRUE(until([&] { return joined.has_value() && !other.running(); }));
        run(other);
        theirs.last = now - 600;
        theirs.keep(loginAttributes(site, s("ana")), "elsewhere");
        run(other);
        devices->soonMs = 600000; // (from here on this device runs when it is told to)
        app->refresh();
        until([] { return false; }, 50);
        app->setCurrent(login);
        vault.last = now - 300;
        ASSERT_EQ(vault.keep(loginAttributes(site, s("ana")), "typed"), login);
        bool editable = false, kept = false;
        const auto one = QObject::connect(app.get(), &PasswordsApp::editable, [&] { editable = true; }), two = QObject::connect(app.get(), &PasswordsApp::kept, [&] { kept = true; });
        app->edit();
        ASSERT_TRUE(until([&] { return editable; }));
        vault.last = now - 200;
        app->save(s("bob"), QString());
        ASSERT_TRUE(until([&] { return kept; }));
        until([] { return false; }, 50);
        run(*devices->sync());
        run(other);
        for (const FakeVault *there : {&vault, &theirs}) {
            QStringList has;
            for (const FakeVault::Kept &item : std::as_const(there->kept)) {
                if (item.item.attributes.value(s("site")) == site)
                    has.append(item.item.attributes.value(s("user")) + QLatin1Char('=') + QString::fromUtf8(item.secret));
            }
            EXPECT_EQ(has, QStringList{s("bob=typed")}) << plain << (there == &vault ? " here" : " there");
        }
        QObject::disconnect(one);
        QObject::disconnect(two);
        app.reset();
    }
}

// `--sync`: off, it ends before anything is asked of anybody; without an answer of logind it reads nothing.
TEST_F(DevicesTest, TheShortRun)
{
    FakeVault untouched;
    EXPECT_EQ(syncOnce(&untouched, dir.filePath(s("nowhere")), QDBusConnection(s("no bus")), 0), 0);
    devices->create(file, phrase);
    ASSERT_TRUE(until([&] { return devices->on(); }));
    ASSERT_TRUE(idle());
    app.reset();
    vault.keep(loginAttributes(s("https://b.example"), s("bob")), "b1");
    vault.log.clear();
    QFile before(file.toLocalFile());
    ASSERT_TRUE(before.open(QIODevice::ReadOnly));
    const QByteArray bytes = before.readAll();
    EXPECT_EQ(syncOnce(&vault, dir.filePath(s("state")), QDBusConnection(s("no bus")), 0), 0);
    EXPECT_TRUE(vault.log.isEmpty()) << "a session that cannot be read counts as locked";
    QFile after(file.toLocalFile());
    ASSERT_TRUE(after.open(QIODevice::ReadOnly));
    EXPECT_EQ(after.readAll(), bytes);
}
