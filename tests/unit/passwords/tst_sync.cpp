// A synchronisation from one end to the other (docs/specs/passwords.md, "Between devices"): pretend Vaults, a real file on a real disk, several devices, the copies
// that the programs which carry the file make, and what goes wrong with a file that is not ours alone.
#include "fakevault.h"
#include "kdbxentries.h"
#include "kdbxforge.h"
#include "sync.h"

#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRandomGenerator>
#include <QTemporaryDir>

#include <atomic>
#include <optional>
#include <sys/stat.h>
#include <unistd.h>
#include <utility>

using namespace passwords;
using Problem = Sync::Problem;
using L = QLatin1StringView;

namespace {

bool until(const std::function<bool()> &done, int ms = 20000)
{
    QElapsedTimer clock;
    clock.start();
    while (!done() && clock.elapsed() < ms)
        QCoreApplication::processEvents(QEventLoop::AllEvents, 5);
    return done();
}

// One clock for the pretend Vaults and what the synchronisation reads.
constexpr qint64 kStart = 1767090000;
qint64 g_clock = kStart;

struct Device
{
    explicit Device(const QString &folder)
        : sync(&vault, folder)
    {
        sync.now = [] { return g_clock; };
        sync.kdf.memory = 16 * 1024, sync.kdf.passes = 1, sync.kdf.lanes = 1;
    }
    void tick()
    {
        g_clock = std::max<qint64>(g_clock, vault.last) + 1;
        vault.last = int(g_clock);
    }
    QString login(const char *site, const char *user, const char *secret)
    {
        tick();
        return vault.keep(loginAttributes(s(site), s(user)), secret);
    }
    // As the app does: another item with the password that the Vault gives by then, or a new one, and the synchronisation hears of it. `listed`: what the app knows of
    // the first one, when that is of before its last change.
    QString rename(const QString &id, const char *user, const char *password = nullptr, const Entry *listed = nullptr)
    {
        Entry before, made;
        const FakeVault::Kept old = vault.kept.value(id);
        entryOf(old.item, &before);
        tick();
        const QString now = vault.keep(loginAttributes(before.site, s(user)), password ? QByteArray(password) : old.secret);
        vault.kept.remove(id);
        entryOf(vault.kept.value(now).item, &made);
        sync.moved(listed ? *listed : before, made, password != nullptr);
        return now;
    }
    Problem create(const QString &path)
    {
        std::optional<Problem> out;
        sync.create(path, "a phrase", [&](Problem problem) { out = problem; });
        until([&] { return out.has_value() && !sync.running(); });
        return *out;
    }
    Problem join(const QString &path, const char *password = "a phrase")
    {
        std::optional<Problem> out;
        sync.join(path, password, [&](Problem problem) { out = problem; });
        until([&] { return out.has_value() && !sync.running(); });
        return *out;
    }
    Sync::Report go(SyncPlan::Gone gone = SyncPlan::Gone::Ask)
    {
        tick();
        std::optional<Sync::Report> out;
        const auto connection = QObject::connect(&sync, &Sync::finished, [&](const Sync::Report &report) { out = report; });
        sync.run(gone);
        EXPECT_TRUE(until([&] { return out.has_value(); }));
        QObject::disconnect(connection);
        return out.value_or(Sync::Report());
    }
    // "site user" -> password, the logins alone.
    QMap<QString, QString> logins() const
    {
        QMap<QString, QString> out;
        for (const FakeVault::Kept &one : vault.kept) {
            Entry entry;
            if (entryOf(one.item, &entry) && entry.kind == s("login"))
                out.insert(entry.site + QLatin1Char(' ') + entry.user, QString::fromUtf8(one.secret));
        }
        return out;
    }

    FakeVault vault;
    Sync sync;
};

// In a file: as a password, or in a history.
bool isAnywhere(const kdbx::File &in, const char *password)
{
    const QList<kdbx::Place> all = kdbx::places(in);
    return std::any_of(all.cbegin(), all.cend(), [&](const kdbx::Place &place) { return kdbx::holds(*place.entry, password); });
}

} // namespace

class SyncTest : public testing::Test
{
protected:
    void SetUp() override
    {
        QDir(dir.path()).mkdir(s("cloud"));
        file = dir.filePath(s("cloud/Passwords.kdbx"));
    }
    std::unique_ptr<Device> device(const char *name) { return std::make_unique<Device>(dir.filePath(s("state-") + s(name))); }
    QByteArray bytes(const QString &path) const
    {
        QFile in(path);
        return in.open(QIODevice::ReadOnly) ? in.readAll() : QByteArray();
    }
    // Another program of the person: the file opened, changed and written.
    void elsewhere(const QString &path, const std::function<void(kdbx::File &)> &what)
    {
        kdbx::Error error = kdbx::Error::None;
        const auto in = kdbx::File::read(bytes(path), "a phrase", &error);
        ASSERT_NE(in, nullptr);
        what(*in);
        QFile out(path);
        ASSERT_TRUE(out.open(QIODevice::WriteOnly));
        out.write(in->write());
    }

    void write(const QString &path, const QByteArray &bytes)
    {
        QFile out(path);
        ASSERT_TRUE(out.open(QIODevice::WriteOnly));
        out.write(bytes);
    }
    // One more login in a file, as an app of the phone puts it there.
    static void add(kdbx::File &in, const char *site, const char *password)
    {
        kdbx::Node *entry = kdbx::addEntry(in, g_clock);
        kdbx::setField(*entry, kdbx::kUrl, site);
        kdbx::setField(*entry, kdbx::kUser, "ana");
        kdbx::setField(*entry, kdbx::kPassword, password);
    }
    static QMap<QByteArray, QByteArray> passwordsOf(const kdbx::File &in)
    {
        QMap<QByteArray, QByteArray> out;
        for (const kdbx::Place &place : kdbx::places(in)) {
            if (!place.binned)
                out.insert(kdbx::field(*place.entry, kdbx::kUrl), kdbx::field(*place.entry, kdbx::kPassword));
        }
        return out;
    }

    QTemporaryDir dir;
    QString file;
};

TEST_F(SyncTest, TwoDevices)
{
    const auto one = device("one"), two = device("two");
    EXPECT_FALSE(one->sync.on());
    one->login("https://a.example", "ana", "a1");
    one->vault.keep({{s("application"), s("sanaga")}, {s("profile"), {}}, {s("site"), s("https://api.anthropic.com")}, {s("user"), {}}}, "a key of the browser's");
    one->vault.keep({{s("xdg:schema"), s("org.grassfield.NetworkPassword")}, {s("protocol"), s("smb")}, {s("server"), s("nas")}, {s("user"), s("ana")}}, "nas");
    ASSERT_EQ(one->create(file), Problem::None);
    EXPECT_TRUE(one->sync.on());
    struct stat info;
    ASSERT_EQ(::stat(qPrintable(file), &info), 0);
    EXPECT_EQ(info.st_mode & 0777, 0600u) << "for its owner alone";

    two->login("https://b.example", "bob", "b1");
    EXPECT_EQ(two->join(file, "another phrase"), Problem::Password);
    EXPECT_FALSE(two->sync.on());
    ASSERT_EQ(two->join(file), Problem::None);
    EXPECT_EQ(two->logins(), (QMap<QString, QString>{{s("https://a.example ana"), s("a1")}, {s("https://b.example bob"), s("b1")}}));
    Sync::Report report = one->go();
    EXPECT_EQ(report.received, 1);
    EXPECT_EQ(report.sent, 0);
    EXPECT_EQ(one->logins(), two->logins());
    // Only the logins went: not the network's, not the browser's own.
    elsewhere(file, [](kdbx::File &in) { EXPECT_EQ(kdbx::places(in).size(), 2); });

    // Added, changed and deleted, on either side.
    one->login("https://a.example", "ana", "a2");
    one->login("https://c.example", "ana", "c1");
    report = one->go();
    EXPECT_EQ(report.sent, 2);
    report = two->go();
    EXPECT_EQ(report.received, 2);
    EXPECT_EQ(two->logins(), one->logins());
    two->vault.kept.remove(two->vault.kept.firstKey());
    ASSERT_NE(two->logins(), one->logins());
    EXPECT_EQ(two->go().removed, 1);
    EXPECT_EQ(one->go().removed, 1);
    EXPECT_EQ(two->logins(), one->logins());
}

// Nothing changed: the file is neither opened nor written, and no password is read.
TEST_F(SyncTest, NothingToDoCostsNothing)
{
    const auto one = device("one");
    one->login("https://a.example", "ana", "a1");
    ASSERT_EQ(one->create(file), Problem::None);
    one->go();
    const QByteArray before = bytes(file);
    one->vault.log.clear();
    for (int i = 0; i < 3; ++i)
        EXPECT_EQ(one->go().problem, Problem::None);
    EXPECT_EQ(bytes(file), before);
    EXPECT_TRUE(one->vault.log.isEmpty()) << qPrintable(one->vault.log.join(QLatin1Char(' ')));
    // Written again by another program with nothing new in it: read, and not written.
    elsewhere(file, [](kdbx::File &) {});
    const QByteArray theirs = bytes(file);
    EXPECT_EQ(one->go().sent, 0);
    EXPECT_EQ(bytes(file), theirs);
}

// A Vault without a password changes a "\" and a space at the start from one session to the next, and a "\n" ends in a file that is refused whole: such a
// password stays in the file, right for the other devices, and what this Vault has instead goes nowhere.
TEST_F(SyncTest, AVaultWithoutAPasswordGetsNoneThatItWouldChange)
{
    const auto one = device("one"), two = device("two");
    two->vault.text = true;
    one->login("https://a.example", "ana", "a1");
    one->login("https://b.example", "ana", R"(C:\new)");
    one->login("https://c.example", "ana", "  two spaces");
    one->login("https://d.example", "ana", R"(d\\d)");
    ASSERT_EQ(one->create(file), Problem::None);
    const QMap<QString, QString> all = one->logins();
    ASSERT_EQ(two->join(file), Problem::None);
    for (int i = 0; i < 3; ++i) {
        ASSERT_TRUE(two->vault.nextSession()) << "session " << i << ": every password of this Vault is gone";
        EXPECT_EQ(two->logins(), (QMap<QString, QString>{{s("https://a.example ana"), s("a1")}}));
        const QString other = two->login("https://e.example", "ana", qPrintable(s("e%1").arg(i)));
        EXPECT_EQ(two->go().problem, Problem::None);
        two->vault.kept.remove(other);
        EXPECT_EQ(two->go().problem, Problem::None);
        EXPECT_EQ(one->go().problem, Problem::None);
        EXPECT_EQ(one->logins(), all);
    }

    // One that both have gets such a password: the old one stays here, is not sent as a change, and is right again with the next one.
    one->login("https://a.example", "ana", R"(a\new)");
    one->go();
    for (int i = 0; i < 2; ++i) {
        EXPECT_EQ(two->go().problem, Problem::None);
        ASSERT_TRUE(two->vault.nextSession());
        EXPECT_EQ(two->logins(), (QMap<QString, QString>{{s("https://a.example ana"), s("a1")}}));
        EXPECT_EQ(one->go().received, 0);
        EXPECT_EQ(one->logins().value(s("https://a.example ana")), s(R"(a\new)"));
    }
    two->vault.log.clear();
    EXPECT_EQ(two->go().problem, Problem::None);
    EXPECT_TRUE(two->vault.log.isEmpty()) << "nothing changed: nothing is read";
    one->login("https://a.example", "ana", "a3");
    one->go();
    EXPECT_EQ(two->go().received, 1);
    EXPECT_EQ(two->logins(), (QMap<QString, QString>{{s("https://a.example ana"), s("a3")}}));

    // And they come once it has a password.
    two->vault.text = false;
    EXPECT_EQ(two->go().received, 3);
    EXPECT_EQ(two->logins(), one->logins());
}

// A browser writes there itself, and an earlier version of Grassfield wrote there too: what became of it is no change of the person's.
TEST_F(SyncTest, WhatSuchAVaultMadeOfAPasswordIsNoChange)
{
    const auto one = device("one"), two = device("two");
    two->vault.text = true;
    ASSERT_EQ(one->create(file), Problem::None);
    ASSERT_EQ(two->join(file), Problem::None);
    const QString id = two->login("https://a.example", "ana", R"(a\\\\s1)");
    two->login("https://b.example", "ana", " b1");
    two->login("https://c.example", "ana", R"(c\q)");
    EXPECT_EQ(two->go().sent, 3);
    one->go();
    const QMap<QString, QString> all = one->logins();
    ASSERT_EQ(all.value(s("https://a.example ana")), s(R"(a\\\\s1)"));
    for (const char *now : {R"(a\\s1)", R"(a\s1)", "a 1"}) {
        ASSERT_TRUE(two->vault.nextSession());
        ASSERT_EQ(two->logins().value(s("https://a.example ana")), s(now));
        // (written by another program with nothing new in it: everything is compared)
        elsewhere(file, [](kdbx::File &) {});
        EXPECT_EQ(two->go().sent, 0);
        one->go();
        EXPECT_EQ(one->logins(), all);
    }
    // Off and on again, with dates that say that this Vault was written last.
    two->sync.turnOff([](Problem) {});
    ASSERT_TRUE(until([&] { return !two->sync.on() && !two->sync.running(); }));
    for (FakeVault::Kept &kept : two->vault.kept)
        kept.item.changed += 5;
    two->tick();
    ASSERT_EQ(two->join(file), Problem::None);
    one->go();
    // (nothing tells a space that the Vault took away from one that a person left out: the later one is the password, and the other one is in the history)
    QMap<QString, QString> then = all;
    then.insert(s("https://b.example ana"), s("b1"));
    EXPECT_EQ(one->logins(), then);
    elsewhere(file, [](kdbx::File &in) { EXPECT_TRUE(isAnywhere(in, " b1")); });

    // The Vault gets a password: what it had changed is right again.
    two->vault.text = false;
    EXPECT_EQ(two->go().received, 2);
    EXPECT_EQ(two->logins(), one->logins());
    EXPECT_EQ(two->vault.kept.value(id).secret, R"(a\\\\s1)");
    EXPECT_EQ(one->go().received, 0);
}

// Saved in such a Vault before it met the login, which has a later password that is not for it: they are one login all the same.
TEST_F(SyncTest, OneThatAVaultWithoutAPasswordHadAlready)
{
    const auto one = device("one"), two = device("two");
    two->vault.text = true;
    for (const char *site : {"https://a.example", "https://b.example", "https://c.example"})
        two->login(site, "ana", "older");
    const QString b = two->vault.kept.keys().at(1);
    const QString a1 = one->login("https://a.example", "ana", R"(a\s1)");
    one->login("https://b.example", "ana", R"(b\s1)");
    ASSERT_EQ(one->create(file), Problem::None);
    ASSERT_EQ(two->join(file), Problem::None);
    const QMap<QString, QString> older{{s("https://a.example ana"), s("older")}, {s("https://b.example ana"), s("older")}, {s("https://c.example ana"), s("older")}};
    EXPECT_EQ(two->logins(), older);
    two->vault.log.clear();
    EXPECT_EQ(two->go().problem, Problem::None);
    EXPECT_TRUE(two->vault.log.isEmpty());
    // Deleted there: here too, and it does not come back.
    one->go();
    one->vault.kept.remove(a1);
    EXPECT_EQ(one->go().problem, Problem::None);
    EXPECT_EQ(two->go().problem, Problem::None);
    EXPECT_FALSE(two->logins().contains(s("https://a.example ana")));
    // Deleted here: the later one, which was never here, stays there.
    two->vault.kept.remove(b);
    EXPECT_EQ(two->go().problem, Problem::None);
    one->go();
    EXPECT_EQ(one->logins(), (QMap<QString, QString>{{s("https://b.example ana"), s(R"(b\s1)")}, {s("https://c.example ana"), s("older")}}));
}

// A new user name there: the app makes another item, with the password that the Vault gives by then.
TEST_F(SyncTest, ANewNameInAVaultWithoutAPassword)
{
    const auto one = device("one"), two = device("two");
    two->vault.text = true;
    ASSERT_EQ(one->create(file), Problem::None);
    ASSERT_EQ(two->join(file), Problem::None);
    const QString a = two->login("https://a.example", "ana", R"(a\sb)"), b = two->login("https://b.example", "ana", R"(b\sb)"), c = two->login("https://c.example", "ana", " c1"), d = two->login("https://d.example", "ana", " d1");
    two->go();
    ASSERT_TRUE(two->vault.nextSession());
    two->rename(two->rename(a, "a.b"), "ana.b"); // twice before the next run
    two->login("https://b.example", "ana", "b2"); // saved, then renamed
    two->rename(b, "ana.b");
    two->rename(c, "ana.b", "c1"); // both at once, and it looks like what the Vault made of it
    two->rename(d, "ana.b");
    two->go();
    one->go();
    EXPECT_EQ(one->logins(), (QMap<QString, QString>{{s("https://a.example ana.b"), s(R"(a\sb)")}, {s("https://b.example ana.b"), s("b2")}, {s("https://c.example ana.b"), s("c1")}, {s("https://d.example ana.b"), s(" d1")}}));
}

// Whichever Vault it is, a new name alone does not bring an older password back.
TEST_F(SyncTest, ANewNameBringsNoOlderPasswordBack)
{
    for (const bool plain : {false, true}) {
        const QString path = dir.filePath(s("cloud/")) + QString::number(plain) + s(".kdbx");
        const auto one = device(plain ? "one-p" : "one"), two = device(plain ? "two-p" : "two");
        two->vault.text = plain;
        const QString a = two->login("https://a.example", "ana", "older"), b = two->login("https://b.example", "ana", "older");
        ASSERT_EQ(two->create(path), Problem::None);
        ASSERT_EQ(one->join(path), Problem::None);
        one->login("https://a.example", "ana", R"(later\1)");
        one->login("https://b.example", "ana", "later");
        one->go();
        if (plain) { // it stays in the file
            two->go();
            EXPECT_EQ(two->logins().value(s("https://a.example ana")), s("older"));
        }
        two->rename(a, "ana.b");
        if (!plain)
            two->rename(b, "ana.b");
        two->go();
        one->go();
        EXPECT_EQ(one->logins(), (QMap<QString, QString>{{s("https://a.example ana.b"), s(R"(later\1)")}, {plain ? s("https://b.example ana") : s("https://b.example ana.b"), s("later")}}));
        EXPECT_EQ(two->logins().value(s("https://a.example ana.b")), plain ? s("older") : s(R"(later\1)"));
        two->vault.text = false;
        two->go();
        EXPECT_EQ(two->logins(), one->logins());
    }
}

// A new name, then a password that a browser saves under it, before the run that would have told either: it is a password that was typed, in any Vault, and the later
// one of the two devices.
TEST_F(SyncTest, SavedAfterANewName)
{
    for (const bool plain : {false, true}) {
        const QString path = dir.filePath(s("cloud/")) + QString::number(plain) + s(".kdbx");
        const auto one = device(plain ? "one-p" : "one"), two = device(plain ? "two-p" : "two");
        two->vault.text = plain;
        const QString a = two->login("https://a.example", "ana", "first"), b = two->login("https://b.example", "ana", R"(b\sb)"), c = two->login("https://c.example", "ana", "  c1");
        ASSERT_EQ(two->create(path), Problem::None);
        ASSERT_EQ(one->join(path), Problem::None);
        ASSERT_TRUE(two->vault.nextSession());
        for (const QString &id : {a, b, c})
            two->rename(id, "bob");
        one->login("https://a.example", "ana", "second");
        one->go();
        two->login("https://a.example", "bob", "third");
        two->login("https://b.example", "bob", "typed later");
        two->login("https://c.example", "bob", "c1"); // (somebody leaves out the spaces)
        two->go();
        one->go();
        const QMap<QString, QString> all{{s("https://a.example bob"), s("third")}, {s("https://b.example bob"), s("typed later")}, {s("https://c.example bob"), s("c1")}};
        EXPECT_EQ(one->logins(), all);
        EXPECT_EQ(two->logins(), all);
        elsewhere(path, [](kdbx::File &in) { EXPECT_TRUE(isAnywhere(in, "second")); });
    }
}

// A login gets another name here, and another one is saved under the name of before, or takes it, before a run tells of that: these are two logins everywhere.
TEST_F(SyncTest, AnotherLoginUnderTheNameOfBefore)
{
    for (const bool plain : {false, true}) {
        const QString path = dir.filePath(s("cloud/")) + QString::number(plain) + s(".kdbx");
        const auto one = device(plain ? "one-p" : "one"), two = device(plain ? "two-p" : "two");
        two->vault.text = plain;
        // (the two orders in which they may be looked at)
        const QString a = two->login("https://a.example", "ana", "first"), z = two->login("https://z.example", "zed", "last"), c = two->login("https://c.example", "ana", "c1"),
                      d = two->login("https://c.example", "bob", "d1");
        ASSERT_EQ(two->create(path), Problem::None);
        ASSERT_EQ(one->join(path), Problem::None);
        two->rename(a, "zed");
        two->rename(z, "ana");
        two->rename(c, "mia");
        two->rename(d, "ana");
        two->login("https://a.example", "ana", "another");
        two->login("https://z.example", "zed", "another");
        const QMap<QString, QString> all{{s("https://a.example zed"), s("first")}, {s("https://a.example ana"), s("another")}, {s("https://z.example ana"), s("last")},
                                         {s("https://z.example zed"), s("another")}, {s("https://c.example mia"), s("c1")}, {s("https://c.example ana"), s("d1")}};
        for (int i = 0; i < 2; ++i) {
            two->go();
            one->go();
            EXPECT_EQ(one->logins(), all);
            EXPECT_EQ(two->logins(), all);
        }
        EXPECT_EQ(two->go().sent, 0);
    }
}

// The same, and another program had changed the first one since, then put it in the recycle bin: it comes back for the name that was given here, says what it said last,
// and becomes one with the other. What is here under the new name is not left behind, on this device alone.
TEST_F(SyncTest, AnotherLoginUnderTheNameOfBeforeAndTheFirstInTheBin)
{
    const auto one = device("one"), two = device("two");
    const QString a = one->login("https://a.example", "ana", "first");
    one->login("https://b.example", "ana", "b1");
    ASSERT_EQ(one->create(file), Problem::None);
    ASSERT_EQ(two->join(file), Problem::None);
    one->rename(a, "bob");
    elsewhere(file, [&](kdbx::File &in) {
        const QList<kdbx::Place> places = kdbx::places(in);
        const kdbx::Place place = *std::find_if(places.cbegin(), places.cend(), [](const kdbx::Place &one) { return kdbx::field(*one.entry, kdbx::kPassword) == "first"; });
        kdbx::remember(in, *place.entry, kdbx::version(*place.entry));
        kdbx::setField(*place.entry, kdbx::kPassword, "changed there", true);
        kdbx::setField(*place.entry, kdbx::kNotes, "a note");
        kdbx::setEdited(*place.entry, g_clock += 10);
        kdbx::removeEntry(in, place, g_clock += 10);
    });
    one->login("https://a.example", "ana", "another");
    for (int i = 0; i < 3; ++i) {
        one->go();
        two->go();
        EXPECT_EQ(one->logins(), (QMap<QString, QString>{{s("https://a.example ana"), s("another")}, {s("https://b.example ana"), s("b1")}}));
        EXPECT_EQ(two->logins(), one->logins());
    }
    elsewhere(file, [](kdbx::File &in) { EXPECT_TRUE(isAnywhere(in, "changed there")); });
}

// The same, and somebody had changed the password elsewhere after the new name was given: the entry keeps its name, and the login that is saved under it here is that
// one. No entry is made to be taken away at once, which another device would take for a deletion.
TEST_F(SyncTest, AnotherLoginUnderTheNameOfBeforeWhichStays)
{
    const auto one = device("one"), two = device("two");
    const QString a = two->login("https://a.example", "ana", "first");
    ASSERT_EQ(two->create(file), Problem::None);
    ASSERT_EQ(one->join(file), Problem::None);
    QString uuid;
    elsewhere(file, [&](kdbx::File &in) { uuid = kdbx::places(in).constFirst().uuid; });
    two->rename(a, "bob");
    one->login("https://a.example", "ana", "elsewhere");
    one->go();
    two->login("https://a.example", "ana", "the last");
    for (int i = 0; i < 2; ++i) {
        two->go();
        one->go();
        EXPECT_EQ(two->logins(), (QMap<QString, QString>{{s("https://a.example ana"), s("the last")}}));
        EXPECT_EQ(one->logins(), two->logins());
    }
    elsewhere(file, [&](kdbx::File &in) {
        ASSERT_EQ(kdbx::places(in).size(), 1);
        EXPECT_EQ(kdbx::places(in).constFirst().uuid, uuid);
        EXPECT_TRUE(kdbx::gone(in).isEmpty());
        EXPECT_TRUE(isAnywhere(in, "elsewhere"));
    });
}

// Two entries say the same login after two devices saved it apart; one of them gets another name here, and the login that is left is deleted: the one that has
// another name by now stays.
TEST_F(SyncTest, DeletedWhileAnotherEntryGetsAnotherName)
{
    const auto one = device("one"), two = device("two");
    const QString a = two->login("https://a.example", "ana", "first");
    two->login("https://b.example", "ana", "b1");
    ASSERT_EQ(two->create(file), Problem::None);
    ASSERT_EQ(one->join(file), Problem::None);
    const QByteArray first = bytes(file);
    const QString c = two->rename(a, "bob");
    one->login("https://a.example", "ana", "of one");
    const QString z = two->login("https://a.example", "ana", "of two");
    two->go();
    const QByteArray theirs = bytes(file);
    write(file, first);
    one->go();
    write(dir.filePath(s("cloud/Passwords.sync-conflict-20260103-030405-ABCDEFG.kdbx")), theirs);
    two->login("https://a.example", "bob", "typed");
    two->vault.kept.remove(z);
    for (int i = 0; i < 2; ++i) {
        two->go();
        one->go();
        EXPECT_EQ(two->logins().value(s("https://a.example bob")), s("typed")) << i;
        EXPECT_EQ(one->logins().value(s("https://a.example bob")), s("typed")) << i;
    }
    EXPECT_TRUE(two->vault.kept.contains(c));
}

// Another device saved later passwords, and the file keeps too few versions to say the one that is here: a new name given here does not bring that one back.
TEST_F(SyncTest, ANewNameWhereTheFileKeepsFewVersions)
{
    for (const bool plain : {false, true}) {
        for (const int most : {0, 1}) {
            const QString name = s("%1%2").arg(plain).arg(most), path = dir.filePath(s("cloud/")) + name + s(".kdbx");
            const auto one = device(qPrintable(s("one-") + name)), two = device(qPrintable(s("two-") + name));
            two->vault.text = plain;
            const QString a = two->login("https://a.example", "ana", "first");
            ASSERT_EQ(two->create(path), Problem::None);
            ASSERT_EQ(one->join(path), Problem::None);
            elsewhere(path, [&](kdbx::File &in) { in.root->child(QLatin1String("Meta"))->set(QLatin1String("HistoryMaxItems"), QString::number(most)); });
            for (const char *password : {"later", "the last"}) {
                one->login("https://a.example", "ana", password);
                one->go();
            }
            elsewhere(path, [](kdbx::File &in) { EXPECT_FALSE(isAnywhere(in, "first")); });
            two->rename(a, "bob");
            for (int i = 0; i < 2; ++i) {
                two->go();
                one->go();
                EXPECT_EQ(two->logins(), (QMap<QString, QString>{{s("https://a.example bob"), s("the last")}})) << qPrintable(name);
                EXPECT_EQ(one->logins(), two->logins()) << qPrintable(name);
            }
        }
    }
}

// A browser saves a password that the app has not seen when it gives the login another name, or in the very second in which it does. Another device had saved an
// earlier one, which does not take its place.
TEST_F(SyncTest, SavedWhenTheAppGivesANewName)
{
    for (const bool plain : {false, true}) {
        for (const bool same : {false, true}) {
            const QString name = s("%1%2").arg(plain).arg(same), path = dir.filePath(s("cloud/")) + name + s(".kdbx");
            const auto one = device(qPrintable(s("one-") + name)), two = device(qPrintable(s("two-") + name));
            two->vault.text = plain;
            const QString a = two->login("https://a.example", "ana", "first");
            ASSERT_EQ(two->create(path), Problem::None);
            ASSERT_EQ(one->join(path), Problem::None);
            one->login("https://a.example", "ana", "elsewhere");
            one->go();
            Entry listed;
            entryOf(two->vault.kept.value(a).item, &listed);
            if (!same)
                two->login("https://a.example", "ana", "typed");
            const QString b = two->rename(a, "bob", nullptr, &listed);
            if (same)
                two->vault.kept[b].secret = two->vault.kept[b].was = "typed";
            for (int i = 0; i < 2; ++i) {
                two->go();
                one->go();
                EXPECT_EQ(two->logins(), (QMap<QString, QString>{{s("https://a.example bob"), s("typed")}})) << qPrintable(name);
                EXPECT_EQ(one->logins(), two->logins()) << qPrintable(name);
            }
            elsewhere(path, [](kdbx::File &in) { EXPECT_TRUE(isAnywhere(in, "elsewhere")); });
        }
    }
}

// Another device gives a login a new name, with a password that this Vault would change: here it keeps the name and the password of before.
TEST_F(SyncTest, AnotherNameElsewhereForAVaultWithoutAPassword)
{
    // Then a new login takes the old name, there or here: two logins, and neither takes the place of the other.
    for (const bool here : {false, true}) {
        const QString path = dir.filePath(s("cloud/")) + QString::number(here) + s(".kdbx");
        const auto one = device(here ? "one-h" : "one"), two = device(here ? "two-h" : "two");
        two->vault.text = true;
        two->login("https://a.example", "zed", "older");
        ASSERT_EQ(two->create(path), Problem::None);
        ASSERT_EQ(one->join(path), Problem::None);
        const QString a = one->login("https://a.example", "zed", R"(right\one)");
        one->go();
        two->go();
        one->rename(a, "ana"); // (which comes before the old one, and has no item here)
        one->go();
        if (here) {
            two->go();
            EXPECT_EQ(two->logins(), (QMap<QString, QString>{{s("https://a.example zed"), s("older")}}));
        }
        (here ? two : one)->login("https://a.example", "zed", "new");
        for (int i = 0; i < 3; ++i) {
            one->go();
            two->go();
        }
        EXPECT_EQ(one->logins(), (QMap<QString, QString>{{s("https://a.example ana"), s(R"(right\one)")}, {s("https://a.example zed"), s("new")}}));
        EXPECT_EQ(two->logins(), (QMap<QString, QString>{{s("https://a.example zed"), s("new")}}));

        // Its Vault has a password now: both are there.
        two->vault.text = false;
        two->go();
        EXPECT_EQ(two->logins(), one->logins());
    }

    // The new one has the very password that is here. Deleted there, it goes from here: it is that login, and not the one that has another name by now.
    {
        const QString path = dir.filePath(s("cloud/same.kdbx"));
        const auto one = device("one-s"), two = device("two-s");
        two->vault.text = true;
        two->login("https://a.example", "zed", "older");
        ASSERT_EQ(two->create(path), Problem::None);
        ASSERT_EQ(one->join(path), Problem::None);
        const QString a = one->login("https://a.example", "zed", R"(right\one)");
        one->go();
        two->go();
        one->rename(a, "ana");
        one->go();
        const QString z = one->login("https://a.example", "zed", "older");
        one->go();
        two->go();
        one->vault.kept.remove(z);
        one->tick();
        one->go();
        two->go();
        EXPECT_EQ(one->logins(), (QMap<QString, QString>{{s("https://a.example ana"), s(R"(right\one)")}}));
        EXPECT_EQ(two->logins(), (QMap<QString, QString>()));
    }

    // One that is saved again under the old name and gets another one in the app before a run is such a new login too.
    const auto one = device("one-m"), two = device("two-m");
    two->vault.text = true;
    two->login("https://a.example", "ana", "older");
    ASSERT_EQ(two->create(file), Problem::None);
    ASSERT_EQ(one->join(file), Problem::None);
    const QString a = one->login("https://a.example", "ana", R"(right\one)");
    one->go();
    two->go();
    one->rename(a, "bob");
    one->go();
    two->go();
    two->rename(two->login("https://a.example", "ana", "new"), "carl");
    two->go();
    one->go();
    EXPECT_EQ(one->logins(), (QMap<QString, QString>{{s("https://a.example bob"), s(R"(right\one)")}, {s("https://a.example carl"), s("new")}}));
}

// The state of rc22 says "another name" of one that a browser saved while a run wrote it, too. The other device saved a later one: what is here is in the history.
TEST_F(SyncTest, WhatTheStateOfBeforeCallsANewName)
{
    const auto one = device("one"), two = device("two");
    const QString a = two->login("https://a.example", "ana", "a1");
    ASSERT_EQ(two->create(file), Problem::None);
    ASSERT_EQ(one->join(file), Problem::None);
    two->login("https://a.example", "ana", "mine");
    const QString path = dir.filePath(s("state-two/sync.json"));
    QJsonObject state = QJsonDocument::fromJson(bytes(path)).object();
    QJsonArray pairs = state.value(s("pairs")).toArray(), pair = pairs.at(0).toArray();
    ASSERT_EQ(pair.at(1).toString(), a);
    pair.replace(2, 0);
    pairs.replace(0, pair);
    state.insert(s("pairs"), pairs);
    state.remove(s("altered"));
    state.remove(s("unfit"));
    write(path, QJsonDocument(state).toJson());
    const auto again = device("two");
    again->vault.kept = two->vault.kept;
    one->tick();
    one->login("https://a.example", "ana", "theirs");
    one->go();
    again->go();
    elsewhere(file, [](kdbx::File &in) { EXPECT_TRUE(isAnywhere(in, "mine") && isAnywhere(in, "theirs")); });
    one->go();
    EXPECT_EQ(one->logins(), (QMap<QString, QString>{{s("https://a.example ana"), s("theirs")}}));
    EXPECT_EQ(again->logins(), one->logins());
}

// What the Vault made of one is in the history (an earlier version of Grassfield put it there), and is still not the password.
TEST_F(SyncTest, WhatSuchAVaultMadeIsInTheHistory)
{
    const auto one = device("one"), two = device("two");
    two->vault.text = true;
    const QString a = two->login("https://a.example", "ana", R"(a\sb)"), b = two->login("https://b.example", "ana", R"(\tb)");
    two->login("https://c.example", "ana", R"(c\sb)");
    ASSERT_EQ(two->create(file), Problem::None);
    ASSERT_EQ(one->join(file), Problem::None);
    const auto leave = [](kdbx::File &in) {
        for (const kdbx::Place &place : kdbx::places(in)) {
            auto older = kdbx::version(*place.entry);
            const QByteArray password = kdbx::field(*place.entry, kdbx::kPassword);
            kdbx::setField(*older, kdbx::kPassword, password == R"(a\sb)" ? "a b" : password == R"(c\sb)" ? "c b" : "b", true);
            ASSERT_TRUE(kdbx::remember(in, *place.entry, std::move(older)));
        }
    };
    elsewhere(file, leave);
    ASSERT_TRUE(two->vault.nextSession());
    ASSERT_TRUE(two->vault.nextSession());
    ASSERT_EQ(two->logins().value(s("https://b.example ana")), s("b"));
    two->go();
    two->rename(a, "ana.b");
    two->rename(b, "ana.b");
    two->go();
    // and off, then on again
    two->sync.turnOff([](Problem) {});
    ASSERT_TRUE(until([&] { return !two->sync.on() && !two->sync.running(); }));
    two->tick();
    for (FakeVault::Kept &kept : two->vault.kept)
        kept.item.changed = g_clock;
    ASSERT_EQ(two->join(file), Problem::None);
    one->go();
    EXPECT_EQ(one->logins(), (QMap<QString, QString>{{s("https://a.example ana.b"), s(R"(a\sb)")}, {s("https://b.example ana.b"), s(R"(\tb)")}, {s("https://c.example ana"), s(R"(c\sb)")}}));
}

// The file has a password with a space at its start, which such a Vault never got. The person types the right one here: it is the later one, and nothing takes its
// place later without a trace.
TEST_F(SyncTest, WhatAPersonSavesInSuchAVaultIsTheirs)
{
    const auto one = device("one"), two = device("two");
    two->vault.text = true;
    for (const char *site : {"https://a.example", "https://b.example", "https://c.example"})
        one->login(site, "ana", site == s("https://c.example") ? R"(a\\b)" : " hunter2");
    ASSERT_EQ(one->create(file), Problem::None);
    one->login("https://b.example", "ana", "second");
    one->login("https://c.example", "ana", "second");
    one->go();
    ASSERT_EQ(two->join(file), Problem::None);
    EXPECT_EQ(two->logins(), (QMap<QString, QString>{{s("https://b.example ana"), s("second")}, {s("https://c.example ana"), s("second")}}));
    two->login("https://a.example", "ana", "hunter2");
    two->login("https://b.example", "ana", "hunter2");
    two->login("https://c.example", "ana", R"(a\b)");
    two->go();
    one->go();
    const QMap<QString, QString> all{{s("https://a.example ana"), s("hunter2")}, {s("https://b.example ana"), s("hunter2")}, {s("https://c.example ana"), s(R"(a\b)")}};
    EXPECT_EQ(one->logins(), all);
    two->vault.text = false;
    two->go();
    EXPECT_EQ(two->logins(), all);
}

// What looks like what such a Vault makes is nothing of the kind where every Vault has a password: an older file, or a clock that is put right, changes nothing in that.
TEST_F(SyncTest, AVaultWithAPasswordMadeNothingOfAPassword)
{
    const auto one = device("one"), two = device("two");
    one->login("https://a.example", "ana", " hunter2");
    one->login("https://b.example", "ana", R"(a\\b)");
    ASSERT_EQ(one->create(file), Problem::None);
    ASSERT_EQ(two->join(file), Problem::None);
    const QByteArray before = bytes(file);
    one->login("https://a.example", "ana", "hunter2");
    one->login("https://b.example", "ana", R"(a\b)");
    EXPECT_EQ(one->go().sent, 2);
    EXPECT_EQ(two->go().received, 2);
    write(file, before);
    one->go();
    two->go();
    const QMap<QString, QString> all{{s("https://a.example ana"), s("hunter2")}, {s("https://b.example ana"), s(R"(a\b)")}};
    EXPECT_EQ(one->logins(), all);
    EXPECT_EQ(two->logins(), all);

    // Saved by a clock that was two hours ahead, then put right.
    const QString id = one->login("https://c.example", "ana", R"(with\one)");
    one->vault.kept[id].item.changed += 7200;
    one->go();
    one->tick();
    one->vault.kept[id].secret = "brand-new";
    one->vault.kept[id].item.changed = g_clock;
    one->go();
    EXPECT_EQ(one->logins().value(s("https://c.example ana")), s("brand-new"));
    two->go();
    EXPECT_EQ(two->logins().value(s("https://c.example ana")), s("brand-new"));
}

// Two people have an account of one site, and the Vault made nothing at all of both passwords: neither gets the other's.
TEST_F(SyncTest, NobodyGetsThePasswordOfAnotherAccount)
{
    const auto one = device("one"), two = device("two");
    two->vault.text = true;
    two->login("https://a.example", "ana", "first");
    two->login("https://a.example", "bob", R"(bob\pass)");
    ASSERT_EQ(two->create(file), Problem::None);
    ASSERT_EQ(one->join(file), Problem::None);
    const QByteArray before = bytes(file);
    two->login("https://a.example", "ana", R"(ana\pass)");
    two->go();
    const QByteArray after = bytes(file);
    ASSERT_TRUE(two->vault.nextSession());
    ASSERT_EQ(two->logins().value(s("https://a.example ana")), QString());
    // The file of then: nothing tells what the password was, and the one that is there is as good as anything.
    write(file, before);
    two->go();
    one->go();
    EXPECT_EQ(one->logins(), (QMap<QString, QString>{{s("https://a.example ana"), s("first")}, {s("https://a.example bob"), s(R"(bob\pass)")}}));
    // and when the later one is there again
    write(file, after);
    two->go();
    one->go();
    EXPECT_EQ(one->logins(), (QMap<QString, QString>{{s("https://a.example ana"), s(R"(ana\pass)")}, {s("https://a.example bob"), s(R"(bob\pass)")}}));
}

// Deleted on another device with many others, and the person wants them back: so is the one of which only what the Vault made is left.
TEST_F(SyncTest, BroughtBackFromAVaultWithoutAPassword)
{
    const auto one = device("one"), two = device("two");
    two->vault.text = true;
    ASSERT_EQ(two->create(file), Problem::None);
    for (int i = 0; i < 8; ++i)
        two->login(qPrintable(s("https://s%1.example").arg(i)), "ana", i == 0 ? " spaced" : "p");
    two->go();
    ASSERT_EQ(one->join(file), Problem::None);
    ASSERT_EQ(one->logins().size(), 8);
    ASSERT_TRUE(two->vault.nextSession());
    one->vault.kept.removeIf([](const auto &one) { return one->item.attributes.value(s("site")).startsWith(s("https://s")); });
    one->login("https://z.example", "ana", "z");
    EXPECT_EQ(one->go().problem, Problem::GoneFromVault);
    one->go(SyncPlan::Gone::Delete);
    EXPECT_EQ(two->go().problem, Problem::GoneFromFile);
    EXPECT_EQ(two->sync.gone(), 8);
    two->go(SyncPlan::Gone::Restore);
    one->go();
    two->login("https://y.example", "ana", "y");
    two->go();
    one->go();
    EXPECT_EQ(one->logins().size(), 10);
    EXPECT_EQ(two->logins(), one->logins());
    EXPECT_EQ(one->logins().value(s("https://s0.example ana")), s("spaced"));
}

// Typed again after the Vault had changed it, and the session ends before a run; or the Vault gets a password first.
TEST_F(SyncTest, SavedAgainInAVaultWithoutAPassword)
{
    const auto one = device("one"), two = device("two");
    two->vault.text = true;
    two->login("https://a.example", "ana", R"(a\sb)");
    const QString b = two->login("https://b.example", "ana", R"(b\sb)");
    ASSERT_EQ(two->create(file), Problem::None);
    ASSERT_EQ(one->join(file), Problem::None);
    ASSERT_TRUE(two->vault.nextSession());
    two->go();
    two->login("https://a.example", "ana", R"(a\sb)");
    ASSERT_TRUE(two->vault.nextSession());
    two->go();
    one->go();
    EXPECT_EQ(one->logins(), (QMap<QString, QString>{{s("https://a.example ana"), s(R"(a\sb)")}, {s("https://b.example ana"), s(R"(b\sb)")}}));
    two->rename(b, "ana.b");
    two->vault.text = false;
    two->go();
    one->go();
    EXPECT_EQ(one->logins(), (QMap<QString, QString>{{s("https://a.example ana"), s(R"(a\sb)")}, {s("https://b.example ana.b"), s(R"(b\sb)")}}));
    EXPECT_EQ(two->logins(), one->logins());
}

// It settles: nothing is read or written when nothing changed, one session after the other; and an earlier version of Grassfield can read what is kept of it.
TEST_F(SyncTest, AVaultWithoutAPasswordIsQuiet)
{
    const auto one = device("one"), two = device("two");
    two->vault.text = true;
    two->login("https://a.example", "ana", "older");
    two->login("https://b.example", "ana", R"(b\sb)");
    two->login("https://c.example", "ana", R"(c\qc)");
    one->login("https://a.example", "ana", R"(a\sa)");
    one->login("https://d.example", "ana", " d");
    ASSERT_EQ(one->create(file), Problem::None);
    ASSERT_EQ(two->join(file), Problem::None);
    one->go();
    for (int session = 0; session < 3; ++session) {
        ASSERT_TRUE(two->vault.nextSession());
        const QByteArray before = bytes(file);
        two->vault.log.clear();
        two->go();
        EXPECT_TRUE(two->vault.log.isEmpty()) << qPrintable(two->vault.log.join(QLatin1Char(' ')));
        EXPECT_EQ(bytes(file), before);
        elsewhere(file, [](kdbx::File &) {});
        const QByteArray theirs = bytes(file);
        const auto report = two->go();
        EXPECT_EQ(report.sent + report.received + report.removed, 0);
        EXPECT_EQ(bytes(file), theirs);
        two->vault.log.clear();
        two->go();
        EXPECT_TRUE(two->vault.log.isEmpty());
    }
    const QJsonObject state = QJsonDocument::fromJson(bytes(dir.filePath(s("state-two/sync.json")))).object();
    const QJsonArray pairs = state.value(s("pairs")).toArray();
    EXPECT_EQ(pairs.size(), 3);
    EXPECT_TRUE(std::all_of(pairs.cbegin(), pairs.cend(), [](const QJsonValue &pair) { return pair.toArray().size() == 8; }));
    EXPECT_EQ(state.value(s("altered")).toArray().size(), 2);
    EXPECT_EQ(state.value(s("unfit")).toInt(), 4);
    two->vault.text = false;
    one->go();
    two->go();
    EXPECT_EQ(two->logins(), one->logins());
    EXPECT_EQ(one->logins().value(s("https://c.example ana")), s(R"(c\qc)"));
    two->vault.log.clear();
    two->go();
    EXPECT_TRUE(two->vault.log.isEmpty());
    EXPECT_EQ(QJsonDocument::fromJson(bytes(dir.filePath(s("state-two/sync.json")))).object().value(s("altered")).toArray().size(), 0);
}

// The Vault made another password of one, and then a file from before that one comes back: what the Vault has is nobody's password. It is only kept.
TEST_F(SyncTest, WhatSuchAVaultMadeOfOneThatTheFileLost)
{
    const auto one = device("one"), two = device("two");
    two->vault.text = true;
    one->login("https://a.example", "ana", "a1");
    ASSERT_EQ(one->create(file), Problem::None);
    ASSERT_EQ(two->join(file), Problem::None);
    const QByteArray before = bytes(file);
    two->login("https://a.example", "ana", R"(a\s2)");
    const QString only = two->login("https://b.example", "ana", R"(b\s2)");
    two->go();
    const QByteArray after = bytes(file);
    ASSERT_TRUE(two->vault.nextSession());
    write(file, before);
    EXPECT_EQ(two->go().sent, 0);
    EXPECT_EQ(two->logins(), (QMap<QString, QString>{{s("https://a.example ana"), s("a1")}, {s("https://b.example ana"), s("b 2")}}));
    elsewhere(file, [](kdbx::File &in) {
        EXPECT_EQ(passwordsOf(in), (QMap<QByteArray, QByteArray>{{"https://a.example", "a1"}}));
        EXPECT_TRUE(kdbx::holds(*kdbx::places(in).constFirst().entry, "a 2"));
    });
    // The later one again: what it says is right, for the other devices too.
    write(file, after);
    two->go();
    one->go();
    EXPECT_EQ(one->logins(), (QMap<QString, QString>{{s("https://a.example ana"), s(R"(a\s2)")}, {s("https://b.example ana"), s(R"(b\s2)")}}));
    EXPECT_TRUE(two->vault.kept.contains(only));
    // And one that fits is written over what the Vault had made.
    one->login("https://b.example", "ana", "b3");
    one->go();
    two->go();
    EXPECT_EQ(two->logins().value(s("https://b.example ana")), s("b3"));
}

// The keyring of an earlier day, where the login was another item, with what that Vault made of its password since; and one of which it left nothing at all.
TEST_F(SyncTest, AnEarlierVaultWithoutAPassword)
{
    const auto one = device("one"), two = device("two");
    two->vault.text = true;
    const QString a = two->login("https://a.example", "ana", R"(a\q1)"), b = two->login("https://b.example", "ana", R"(b\s1)");
    two->login("https://c.example", "ana", "c1");
    ASSERT_EQ(two->create(file), Problem::None);
    ASSERT_EQ(one->join(file), Problem::None);
    const auto earlier = two->vault.kept;
    two->vault.kept.remove(a);
    two->vault.kept.remove(b);
    two->login("https://a.example", "ana", "a2");
    two->login("https://b.example", "ana", "b2");
    two->go();
    one->go();
    two->vault.kept = earlier;
    ASSERT_TRUE(two->vault.nextSession());
    ASSERT_EQ(two->logins(), (QMap<QString, QString>{{s("https://a.example ana"), QString()}, {s("https://b.example ana"), s("b 1")}, {s("https://c.example ana"), s("c1")}}));
    two->go();
    one->go();
    const QMap<QString, QString> all{{s("https://a.example ana"), s("a2")}, {s("https://b.example ana"), s("b2")}, {s("https://c.example ana"), s("c1")}};
    EXPECT_EQ(one->logins(), all);
    EXPECT_EQ(two->logins(), all);

    // A browser saves it, and the session ends before a run: nobody can tell what it was, and the one that the file has is better than none.
    two->login("https://c.example", "ana", R"(c\q2)");
    ASSERT_TRUE(two->vault.nextSession());
    ASSERT_EQ(two->logins().value(s("https://c.example ana")), QString());
    EXPECT_EQ(two->go().sent, 0);
    one->go();
    EXPECT_EQ(one->logins(), all);
    EXPECT_EQ(two->logins(), all);
}

// Another program put it in the recycle bin, and it got another name here meanwhile, after the Vault had made nothing of its password: the bin still says what it was.
TEST_F(SyncTest, WhatTheBinSaysToAVaultWithoutAPassword)
{
    const auto one = device("one"), two = device("two");
    two->vault.text = true;
    const QString a = two->login("https://a.example", "ana", R"(a\q1)");
    ASSERT_EQ(two->create(file), Problem::None);
    ASSERT_EQ(one->join(file), Problem::None);
    elsewhere(file, [](kdbx::File &in) {
        const kdbx::Place place = kdbx::places(in).constFirst();
        kdbx::setField(*place.entry, kdbx::kNotes, "a note");
        kdbx::removeEntry(in, place, g_clock + 1);
        EXPECT_TRUE(kdbx::places(in).constFirst().binned);
    });
    ASSERT_TRUE(two->vault.nextSession());
    two->tick();
    two->rename(a, "ana.b");
    two->go();
    one->go();
    EXPECT_EQ(one->logins(), (QMap<QString, QString>{{s("https://a.example ana.b"), s(R"(a\q1)")}}));
}

// It changes one with several "\" more than once. Renamed here, and the file is the one from before that: the entry still has the password that it was made from.
TEST_F(SyncTest, OnTheWayInAVaultWithoutAPassword)
{
    const auto one = device("one"), two = device("two");
    two->vault.text = true;
    const QString a = two->login("https://a.example", "ana", R"(a\\\\s1)");
    ASSERT_EQ(two->create(file), Problem::None);
    ASSERT_EQ(one->join(file), Problem::None);
    const QByteArray before = bytes(file);
    const QString b = two->rename(a, "ana.b");
    two->go();
    write(file, before);
    two->rename(b, "ana.c");
    ASSERT_TRUE(two->vault.nextSession());
    ASSERT_EQ(two->logins().value(s("https://a.example ana.c")), s(R"(a\\s1)"));
    two->go();
    one->go();
    EXPECT_EQ(one->logins(), (QMap<QString, QString>{{s("https://a.example ana.c"), s(R"(a\\\\s1)")}}));
}

// Deleted here where this Vault had only the password from before: the later one stays in the file, and the login does not count as one that is missing.
TEST_F(SyncTest, OneThatIsDeletedInAVaultWithoutAPassword)
{
    const auto one = device("one"), two = device("two");
    two->vault.text = true;
    const QString kept = two->login("https://c.example", "ana", "c1"), b = two->login("https://b.example", "ana", "b1"), a = two->login("https://a.example", "ana", "a1");
    ASSERT_EQ(two->create(file), Problem::None);
    ASSERT_EQ(one->join(file), Problem::None);
    one->login("https://a.example", "ana", R"(a\new)");
    one->go();
    two->go();
    two->vault.kept.remove(a);
    EXPECT_EQ(two->go().problem, Problem::None);
    two->vault.kept.remove(b);
    EXPECT_EQ(two->go().problem, Problem::None) << "one was deleted, and nothing is to be asked";
    EXPECT_TRUE(two->vault.kept.contains(kept));
    one->go();
    EXPECT_EQ(one->logins(), (QMap<QString, QString>{{s("https://a.example ana"), s(R"(a\new)")}, {s("https://c.example ana"), s("c1")}}));

    // Deleted on another device: here too.
    one->login("https://d.example", "ana", "d1");
    const QString c = one->login("https://c.example", "ana", R"(c\new)");
    one->go();
    two->go();
    EXPECT_EQ(two->logins(), (QMap<QString, QString>{{s("https://c.example ana"), s("c1")}, {s("https://d.example ana"), s("d1")}}));
    one->vault.kept.remove(c);
    EXPECT_EQ(one->go().problem, Problem::None);
    EXPECT_EQ(two->go().problem, Problem::None);
    EXPECT_EQ(two->logins(), (QMap<QString, QString>{{s("https://d.example ana"), s("d1")}}));
}

// The same acts in two worlds: in one of them some Vaults have no password, and their sessions end. No login may lack in its file that the other one has, nor have
// an earlier password, and once every Vault has a password each has what its file says. (There may be more, or a later one: what this Vault never had is a new login
// when a browser saves it, and not another password of the one that has a new name by then.) GF_SYNC_SEED and GF_SYNC_ROUNDS, as for the simulation; GF_SYNC_TOLD tells the acts.
TEST_F(SyncTest, WithAndWithoutAPassword)
{
    const int first = qEnvironmentVariableIsSet("GF_SYNC_SEED") ? qEnvironmentVariableIntValue("GF_SYNC_SEED") : 20261231, asked = qEnvironmentVariableIntValue("GF_SYNC_ROUNDS");
    const bool tells = qEnvironmentVariableIsSet("GF_SYNC_TOLD");
    const QString site = s("https://s%1.example ");
    // (first those where a login was gone, or another one, before this was looked at)
    QList<int> seeds = qEnvironmentVariableIsSet("GF_SYNC_SEED") ? QList<int>() : QList<int>{3385, 3445, 3550, 3564, 3611};
    for (int i = 0; i < (asked > 0 ? asked : 60); ++i)
        seeds.append(first + i);
    QStringList bad;
    for (const int seed : std::as_const(seeds)) {
        QRandomGenerator random{quint32(seed)};
        const int devices = 2 + random.bounded(2), without = devices == 3 ? 1 + random.bounded(2) : 1;
        qint64 now = kStart;
        QHash<QString, qint64> savedAt;
        QTemporaryDir at(s("/dev/shm/gf-sync-XXXXXX"));
        const QDir folder(at.isValid() ? at.path() : dir.filePath(QString::number(seed)));
        std::vector<std::unique_ptr<Device>> worlds[2];
        QString files[2];
        // Each act at the same second in both.
        const auto act = [&](int device, const QString &what, const std::function<void(int, Device &)> &how) {
            now += 100;
            for (int world : {0, 1}) {
                g_clock = now;
                worlds[world][size_t(device)]->vault.last = int(now);
                how(world, *worlds[world][size_t(device)]);
            }
            if (tells)
                std::fprintf(stderr, "  %lld %d %s\n", static_cast<long long>(now - kStart), device, qPrintable(what));
        };
        const auto saysOf = [&](int world) {
            QMap<QString, QString> out;
            elsewhere(files[world], [&](kdbx::File &in) {
                for (const kdbx::Place &place : kdbx::places(in)) {
                    if (!place.binned)
                        out.insert(s(kdbx::field(*place.entry, kdbx::kUrl).constData()) + QLatin1Char(' ') + s(kdbx::field(*place.entry, kdbx::kUser).constData()), s(kdbx::field(*place.entry, kdbx::kPassword).constData()));
                }
            });
            return out;
        };
        const auto run = [&](int device) {
            act(device, s("runs"), [](int, Device &one) {
                if (const Problem problem = one.go().problem; problem == Problem::GoneFromFile || problem == Problem::GoneFromVault)
                    one.go(SyncPlan::Gone::Delete);
            });
        };
        const auto itemOf = [](const Device &one, const QString &name) {
            return std::find_if(one.vault.kept.cbegin(), one.vault.kept.cend(), [&](const FakeVault::Kept &kept) { return kept.item.attributes.value(s("site")) + QLatin1Char(' ') + kept.item.attributes.value(s("user")) == name; }).key();
        };
        for (int world : {0, 1}) {
            folder.mkpath(QString::number(world));
            files[world] = folder.filePath(s("%1/Passwords.kdbx").arg(world));
            for (int i = 0; i < devices; ++i) {
                worlds[world].push_back(std::make_unique<Device>(folder.filePath(s("%1/state%2").arg(world).arg(i))));
                worlds[world].back()->vault.text = world == 0 && i >= devices - without;
            }
        }
        for (int i = 0; i < devices; ++i)
            act(i, s("joins"), [&](int world, Device &one) { ASSERT_EQ(i == 0 ? one.create(files[world]) : one.join(files[world]), Problem::None); });
        for (int step = 5 + random.bounded(25); step > 0; --step) {
            const int i = random.bounded(devices), what = random.bounded(100);
            Device &one = *worlds[0][size_t(i)], &other = *worlds[1][size_t(i)];
            const QByteArray password = "p" + QByteArray::number(step), odd = QList<QByteArray>{"  " + password, password + "\\s1", password + "\\\\\\\\s1", password + "\\q1"}.at(random.bounded(4));
            if (what < 45) {
                run(i);
            } else if (what < 75) {
                const QString name = site.arg(random.bounded(2)) + s("mia");
                const QByteArray saved = what < 60 ? password : odd;
                savedAt.insert(s(saved.constData()), now);
                act(i, s("saves ") + name + QLatin1Char(' ') + s(saved.constData()), [&](int, Device &there) { there.vault.keep(loginAttributes(name.section(QLatin1Char(' '), 0, 0), s("mia")), saved); });
            } else if (what < 82) {
                run(i); // (nobody knows what a password was that no run has read)
                ASSERT_TRUE(one.vault.nextSession());
            } else {
                QStringList names = one.logins().keys();
                names.removeIf([&](const QString &name) { return !other.logins().contains(name); });
                const QString name = names.isEmpty() ? QString() : names.at(random.bounded(int(names.size()))), user = QList<QString>{s("mia"), s("ana"), s("zed")}.at(random.bounded(3));
                const QString then = name.section(QLatin1Char(' '), 0, 0) + QLatin1Char(' ') + user;
                if (name.isEmpty() || one.logins().contains(then) || other.logins().contains(then))
                    continue;
                if (what < 88) {
                    // (who deletes one knows the password that it has, in both)
                    if (one.vault.kept.value(itemOf(one, name)).was == other.vault.kept.value(itemOf(other, name)).was)
                        act(i, s("deletes ") + name, [&](int, Device &there) { there.vault.kept.remove(itemOf(there, name)); });
                    continue;
                }
                if (what < 92)
                    savedAt.insert(s(password.constData()), now);
                act(i, s("renames ") + name + QLatin1Char(' ') + user + (what < 92 ? s(" and saves ") + s(password.constData()) : QString()), [&](int, Device &there) {
                    const QByteArray was = there.vault.kept.value(itemOf(there, name)).was;
                    const QString item = there.rename(itemOf(there, name), qPrintable(user), what < 92 ? password.constData() : nullptr);
                    if (what >= 92)
                        there.vault.kept[item].was = was;
                });
                run(i);
            }
        }
        QString wrong;
        for (const bool later : {false, true}) {
            for (int turn = 0; turn < 3 * devices; ++turn)
                run(turn % devices);
            const QMap<QString, QString> has = saysOf(0), wants = saysOf(1);
            for (auto it = wants.cbegin(); it != wants.cend(); ++it) {
                if (!has.contains(it.key()) || savedAt.value(has.value(it.key())) < savedAt.value(*it))
                    wrong += s(" %1 is %2, not %3;").arg(it.key(), has.value(it.key(), s("nothing")), *it);
            }
            for (const auto &one : worlds[0]) {
                if (later && one->logins() != has)
                    wrong += s(" a Vault is not as the file;");
                one->vault.text = false; // from now on
            }
        }
        if (!wrong.isEmpty())
            bad.append(s("seed %1:%2").arg(seed).arg(wrong));
    }
    EXPECT_TRUE(bad.isEmpty()) << bad.size() << " rounds\n" << qPrintable(bad.mid(0, 12).join(QLatin1Char('\n')));
}

TEST_F(SyncTest, WhatItKeepsHasNoNameAndNoPassword)
{
    const auto one = device("one");
    one->login("https://very-private.example", "ana-the-user", "the-password");
    ASSERT_EQ(one->create(file), Problem::None);
    one->login("https://very-private.example", "ana-the-user", "another-password");
    one->go();
    const QString folder = dir.filePath(s("state-one"));
    struct stat info;
    ASSERT_EQ(::stat(qPrintable(folder), &info), 0);
    EXPECT_EQ(info.st_mode & 0777, 0700u);
    int files = 0;
    for (const QFileInfo &one : QDir(folder).entryInfoList(QDir::Files | QDir::Hidden)) {
        ++files;
        const QByteArray text = bytes(one.absoluteFilePath());
        for (const char *word : {"very-private", "ana-the-user", "the-password", "another-password", "a phrase"})
            EXPECT_FALSE(text.contains(word)) << qPrintable(one.fileName()) << word;
        ASSERT_EQ(::stat(qPrintable(one.absoluteFilePath()), &info), 0);
        EXPECT_EQ(info.st_mode & 0077, 0u) << qPrintable(one.fileName());
    }
    EXPECT_GE(files, 2);
    // The file's password is in the Vault, in an item that no list of the app has.
    int found = 0;
    for (const FakeVault::Kept &kept : std::as_const(one->vault.kept)) {
        Entry entry;
        found += kept.secret == "a phrase" ? 1 : 0;
        EXPECT_FALSE(kept.secret == "a phrase" && entryOf(kept.item, &entry));
    }
    EXPECT_EQ(found, 1);
    // Off: all of it goes, and the file stays.
    std::optional<Problem> off;
    one->sync.turnOff([&](Problem problem) { off = problem; });
    until([&] { return off.has_value(); });
    EXPECT_EQ(*off, Problem::None);
    EXPECT_FALSE(one->sync.on());
    EXPECT_FALSE(QFileInfo::exists(folder));
    EXPECT_TRUE(QFileInfo::exists(file));
    for (const FakeVault::Kept &kept : std::as_const(one->vault.kept))
        EXPECT_NE(kept.secret, QByteArray("a phrase"));
}

// Both changed the same login since the last time, each in a folder that had not travelled yet: Syncthing and Nextcloud keep the other file beside.
TEST_F(SyncTest, TheCopiesOfTheProgramsThatCarryIt)
{
    for (const char *name : {"Passwords.sync-conflict-20260102-030405-ABCDEFG.kdbx", "Passwords (conflicted copy 2026-01-02 030405).kdbx", "Passwords (ana's conflicted copy 2026-01-02).kdbx",
                             "Passwords_conflict-20260102-030405.kdbx"}) {
        QFile::remove(file);
        QDir(dir.filePath(s("state-one"))).removeRecursively();
        QDir(dir.filePath(s("state-two"))).removeRecursively();
        const QString copy = dir.filePath(s("cloud/") + s(name));
        const auto one = device("one"), two = device("two");
        one->login("https://a.example", "ana", "a1");
        ASSERT_EQ(one->create(file), Problem::None);
        ASSERT_EQ(two->join(file), Problem::None);
        const QByteArray before = bytes(file);
        one->login("https://a.example", "ana", "from one");
        one->login("https://only-one.example", "ana", "1");
        one->go();
        QFile::rename(file, copy);
        {
            QFile back(file);
            ASSERT_TRUE(back.open(QIODevice::WriteOnly));
            back.write(before);
        }
        two->login("https://a.example", "ana", "from two");
        two->login("https://only-two.example", "ana", "2");
        two->sync.moveToTrashFails = 1; // (the Trash of whoever runs the test is not for this)
        EXPECT_EQ(two->go().problem, Problem::None);
        const QMap<QString, QString> all{{s("https://a.example ana"), s("from two")}, {s("https://only-one.example ana"), s("1")}, {s("https://only-two.example ana"), s("2")}};
        EXPECT_EQ(two->logins(), all) << name;
        // The one that lost is in the history.
        elsewhere(file, [&](kdbx::File &in) {
            for (const kdbx::Place &place : kdbx::places(in)) {
                if (kdbx::field(*place.entry, kdbx::kUrl) != "https://a.example")
                    continue;
                QByteArrayList history;
                for (const auto &version : place.entry->child(L("History"))->children)
                    history.append(kdbx::field(*version, kdbx::kPassword));
                EXPECT_TRUE(history.contains("from one") && history.contains("a1")) << history.join(' ').constData();
            }
        });
        // A copy that could not go to the Trash is brought in once.
        EXPECT_TRUE(QFileInfo::exists(copy));
        two->go();
        const QByteArray now = bytes(file);
        two->vault.log.clear();
        two->go();
        EXPECT_EQ(bytes(file), now);
        EXPECT_TRUE(two->vault.log.isEmpty());
        one->sync.moveToTrashFails = 1;
        one->go();
        EXPECT_EQ(one->logins(), all);
        QFile::remove(copy);
    }
    // Another file of the folder is nobody's copy, and one with another password is said.
    for (const char *name : {"Passwords (old).kdbx", "Passwords2.kdbx", "conflicted copy.kdbx"})
        QFile::copy(file, dir.filePath(s("cloud/") + s(name)));
    const auto one = device("three");
    one->sync.moveToTrashFails = 1;
    ASSERT_EQ(one->join(file), Problem::None);
    EXPECT_EQ(one->logins().size(), 3);
    const auto other = device("other");
    ASSERT_EQ(other->create(dir.filePath(s("other.kdbx"))), Problem::None);
    std::optional<Problem> again;
    QFile::remove(dir.filePath(s("other.kdbx")));
    other->sync.create(dir.filePath(s("other.kdbx")), "another phrase", [&](Problem problem) { again = problem; });
    until([&] { return again.has_value() && !other->sync.running(); });
    QFile::rename(dir.filePath(s("other.kdbx")), dir.filePath(s("cloud/Passwords.sync-conflict-20260103-030405-ABCDEFG.kdbx")));
    EXPECT_EQ(one->go().problem, Problem::Copy);
    EXPECT_TRUE(QFileInfo::exists(dir.filePath(s("cloud/Passwords.sync-conflict-20260103-030405-ABCDEFG.kdbx"))));
}

// Whoever carries the file has the ones of before too, each whole and with the right code.
TEST_F(SyncTest, AnOldFilePutBack)
{
    const auto one = device("one"), two = device("two");
    one->login("https://a.example", "ana", "last week's");
    ASSERT_EQ(one->create(file), Problem::None);
    ASSERT_EQ(two->join(file), Problem::None);
    const QByteArray old = bytes(file);
    one->login("https://a.example", "ana", "today's");
    one->login("https://b.example", "ana", "new");
    EXPECT_EQ(one->go().sent, 2);
    EXPECT_EQ(two->go().received, 2);
    {
        QFile out(file);
        ASSERT_TRUE(out.open(QIODevice::WriteOnly));
        out.write(old);
    }
    const QMap<QString, QString> all{{s("https://a.example ana"), s("today's")}, {s("https://b.example ana"), s("new")}};
    EXPECT_EQ(two->go().received, 0);
    EXPECT_EQ(one->go().received, 0);
    EXPECT_EQ(two->go().sent, 0);
    EXPECT_EQ(one->logins(), all);
    EXPECT_EQ(two->logins(), all);
    elsewhere(file, [](kdbx::File &in) {
        for (const kdbx::Place &place : kdbx::places(in))
            EXPECT_NE(kdbx::field(*place.entry, kdbx::kPassword), "last week's");
    });
}

TEST_F(SyncTest, WhatAnotherAppPutThereStays)
{
    const auto one = device("one");
    one->login("https://a.example", "ana", "a1");
    ASSERT_EQ(one->create(file), Problem::None);
    elsewhere(file, [](kdbx::File &in) {
        kdbx::Node *top = in.root->child(L("Root"))->child(L("Group"));
        kdbx::Node *group = top->add(s("Group"));
        group->add(s("UUID"), s("AAAAAAAAAAAAAAAAAAAACQ=="));
        group->add(s("Name"), s("Bank"));
        in.binaries.push_back({1, "a scan"});
        kdbx::Node *entry = kdbx::places(in).at(0).entry;
        kdbx::setField(*entry, kdbx::kNotes, "a note of mine");
        kdbx::setField(*entry, L("TimeOtp-Secret-Base32"), "ABC", true);
        kdbx::setField(*entry, L("otp"), "otpauth://totp/a:ana?secret=JBSWY3DPEHPK3PXP", true);
        kdbx::Node *binary = entry->add(s("Binary"));
        binary->add(s("Key"), s("scan.pdf"));
        binary->add(s("Value"))->attributes.append({s("Ref"), s("0")});
        entry->add(s("CustomData"))->add(s("Item"))->add(s("Key"), s("their own"));
        kdbx::Node *card = group->add(kdbx::places(in).at(0).entry->clone());
        card->set(L("UUID"), s("AAAAAAAAAAAAAAAAAAAACg=="));
        kdbx::setField(*card, kdbx::kUrl, "");
        in.root->child(L("Meta"))->add(s("CustomData"))->add(s("Item"))->add(s("Key"), s("a plugin's"));
    });
    one->login("https://a.example", "ana", "a2");
    one->login("https://b.example", "ana", "b1");
    EXPECT_EQ(one->go().sent, 2);
    elsewhere(file, [](kdbx::File &in) {
        const QList<kdbx::Place> all = kdbx::places(in);
        ASSERT_EQ(all.size(), 3);
        int seen = 0;
        for (const kdbx::Place &place : all) {
            if (kdbx::field(*place.entry, kdbx::kPassword) != "a2")
                continue;
            ++seen;
            EXPECT_EQ(kdbx::field(*place.entry, kdbx::kNotes), "a note of mine");
            EXPECT_EQ(kdbx::field(*place.entry, L("TimeOtp-Secret-Base32")), "ABC");
            EXPECT_EQ(kdbx::field(*place.entry, L("otp")), "otpauth://totp/a:ana?secret=JBSWY3DPEHPK3PXP");
            EXPECT_NE(place.entry->child(L("CustomData")), nullptr);
            EXPECT_NE(place.entry->child(L("Binary")), nullptr);
        }
        EXPECT_EQ(seen, 1);
        ASSERT_EQ(in.binaries.size(), 1u);
        EXPECT_EQ(in.binaries[0].data, "a scan");
        EXPECT_EQ(all.last().group->value(L("Name")), s("Bank"));
        EXPECT_NE(in.root->child(L("Meta"))->child(L("CustomData")), nullptr);
    });
    // Deleted here: it has a note and an attachment, so it goes to the file's bin and not away.
    one->vault.kept.remove(one->vault.kept.firstKey());
    one->go();
    elsewhere(file, [](kdbx::File &in) {
        int binned = 0;
        for (const kdbx::Place &place : kdbx::places(in))
            binned += place.binned && kdbx::field(*place.entry, kdbx::kNotes) == "a note of mine";
        EXPECT_EQ(binned, 1);
    });
}

TEST_F(SyncTest, AFileThatIsNotUnderstoodIsOnlyRead)
{
    const QByteArray bytesThere = kdbx::Forge().seal(kdbx::document("<!-- what this means, only its own app knows -->",
                                                                    "<Entry><UUID>AAAAAAAAAAAAAAAAAAAAAg==</UUID><String><Key>URL</Key><Value>https://phone.example</Value></String>"
                                                                    "<String><Key>Password</Key><Value>p</Value></String></Entry>"),
                                                     "a phrase");
    {
        QFile out(file);
        ASSERT_TRUE(out.open(QIODevice::WriteOnly));
        out.write(bytesThere);
    }
    const auto one = device("one");
    one->login("https://a.example", "ana", "a1");
    ASSERT_EQ(one->join(file), Problem::None);
    EXPECT_EQ(one->sync.problem(), Problem::ReadOnly);
    // What is in it comes, and nothing goes.
    EXPECT_EQ(one->logins().value(s("https://phone.example ")), s("p"));
    EXPECT_EQ(one->logins().size(), 2);
    // The runs after that find nothing new, read no password, and say the same.
    one->vault.log.clear();
    const Sync::Report again = one->go();
    EXPECT_EQ(again.sent, 0);
    EXPECT_EQ(again.problem, Problem::ReadOnly);
    EXPECT_TRUE(one->vault.log.isEmpty());
    EXPECT_EQ(bytes(file), bytesThere);
}

TEST_F(SyncTest, WhatGoesWrong)
{
    const auto one = device("one");
    one->login("https://a.example", "ana", "a1");
    // Nothing is written over.
    {
        QFile there(file);
        ASSERT_TRUE(there.open(QIODevice::WriteOnly));
        there.write("a file of the person");
    }
    EXPECT_EQ(one->create(file), Problem::Exists);
    EXPECT_EQ(bytes(file), "a file of the person");
    EXPECT_EQ(one->join(file), Problem::NotKdbx);
    QFile::remove(file);
    EXPECT_EQ(one->join(file), Problem::NoFile);
    EXPECT_EQ(one->join(dir.path()), Problem::NoFile) << "a folder is no file";
    EXPECT_EQ(one->create(dir.filePath(s("nowhere/x.kdbx"))), Problem::CannotWrite);
    one->vault.next = Vault::Result::Failed;
    EXPECT_EQ(one->create(file), Problem::Vault);
    EXPECT_FALSE(one->sync.on());
    one->vault.next = Vault::Result::Ok;
    QFile::remove(file);
    ASSERT_EQ(one->create(file), Problem::None);

    // It is gone: said, and not made again; the folder may only be away. Then it comes back.
    QFile::rename(file, file + s(".away"));
    one->login("https://a.example", "ana", "a2");
    EXPECT_EQ(one->go().problem, Problem::NoFile);
    EXPECT_EQ(one->sync.problem(), Problem::NoFile);
    EXPECT_FALSE(QFileInfo::exists(file));
    QFile::rename(file + s(".away"), file);
    EXPECT_EQ(one->go().sent, 1);
    EXPECT_EQ(one->sync.problem(), Problem::None);

    // A folder where nothing can be written.
    if (::geteuid() != 0) {
        const QByteArray before = bytes(file);
        QFile::setPermissions(dir.filePath(s("cloud")), QFile::ReadOwner | QFile::ExeOwner);
        one->login("https://a.example", "ana", "a3");
        EXPECT_EQ(one->go().problem, Problem::CannotWrite);
        QFile::setPermissions(dir.filePath(s("cloud")), QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
        EXPECT_EQ(bytes(file), before);
        EXPECT_EQ(one->go().sent, 1) << "it goes the next time";
        QFile::setPermissions(file, {});
        one->login("https://a.example", "ana", "a4");
        EXPECT_EQ(one->go().problem, Problem::Unreadable);
        QFile::setPermissions(file, QFile::ReadOwner | QFile::WriteOwner);
    }
    // Half of it, as a program that carries it may leave it for a moment.
    const QByteArray whole = bytes(file);
    {
        QFile cut(file);
        ASSERT_TRUE(cut.open(QIODevice::WriteOnly));
        cut.write(whole.left(whole.size() / 2));
    }
    EXPECT_EQ(one->go().problem, Problem::Damaged);
    EXPECT_EQ(bytes(file).size(), whole.size() / 2);
    {
        QFile again(file);
        ASSERT_TRUE(again.open(QIODevice::WriteOnly));
        again.write(whole);
    }
    EXPECT_EQ(one->go().problem, Problem::None);

    // Its password was changed on another device: the same file, joined again.
    const auto other = device("other");
    QFile::remove(file);
    std::optional<Problem> made;
    other->login("https://new.example", "ana", "n");
    other->sync.create(file, "a new phrase", [&](Problem problem) { made = problem; });
    until([&] { return made.has_value() && !other->sync.running(); });
    EXPECT_EQ(one->go().problem, Problem::Password);
    EXPECT_EQ(one->join(file, "a new phrase"), Problem::None);
    EXPECT_TRUE(one->logins().contains(s("https://new.example ana")));

    // The Vault locks: nothing is read and nothing is asked.
    one->vault.locked = true;
    one->vault.log.clear();
    EXPECT_EQ(one->go().problem, Problem::VaultLocked);
    EXPECT_TRUE(one->vault.log.isEmpty());
    EXPECT_EQ(one->sync.problem(), Problem::None) << "a locked Vault is no trouble of the file";
}

TEST_F(SyncTest, AnotherProgramWritesAtTheSameTime)
{
    const auto one = device("one");
    one->login("https://a.example", "ana", "a1");
    ASSERT_EQ(one->create(file), Problem::None);
    int times = 0;
    one->sync.beforeWriting = [&] {
        if (++times == 1) {
            elsewhere(file, [](kdbx::File &in) {
                kdbx::Node *entry = kdbx::addEntry(in, g_clock);
                kdbx::setField(*entry, kdbx::kUrl, "https://phone.example");
                kdbx::setField(*entry, kdbx::kPassword, "p");
            });
        }
    };
    one->login("https://b.example", "ana", "b1");
    EXPECT_EQ(one->go().problem, Problem::None);
    EXPECT_EQ(times, 2);
    EXPECT_EQ(one->logins().size(), 3);
    elsewhere(file, [](kdbx::File &in) { EXPECT_EQ(kdbx::places(in).size(), 3); });
    // Over and over: ours waits, and theirs is there.
    one->sync.beforeWriting = [&] { elsewhere(file, [](kdbx::File &) {}); };
    one->login("https://c.example", "ana", "c1");
    EXPECT_EQ(one->go().problem, Problem::Changing);
    one->sync.beforeWriting = nullptr;
    EXPECT_EQ(one->go().sent, 1);
}

// The browser saves while the file is being thought about: what it saved is not written over.
TEST_F(SyncTest, TheBrowserSavesDuringARun)
{
    const auto one = device("one");
    one->login("https://a.example", "ana", "a1");
    ASSERT_EQ(one->create(file), Problem::None);
    elsewhere(file, [](kdbx::File &in) {
        kdbx::Node *entry = kdbx::places(in).at(0).entry;
        kdbx::setField(*entry, kdbx::kPassword, "from the phone");
        kdbx::setChanged(*entry, g_clock + 50);
        kdbx::Node *added = kdbx::addEntry(in, g_clock);
        kdbx::setField(*added, kdbx::kUrl, "https://b.example");
        kdbx::setField(*added, kdbx::kUser, "ana");
        kdbx::setField(*added, kdbx::kPassword, "from the phone");
    });
    one->login("https://c.example", "ana", "makes the file be written");
    one->sync.beforeWriting = [&] {
        one->vault.last += 100;
        one->vault.keep(loginAttributes(s("https://a.example"), s("ana")), "just saved");
        one->vault.keep(loginAttributes(s("https://b.example"), s("ana")), "just saved");
    };
    one->go();
    one->sync.beforeWriting = nullptr;
    EXPECT_EQ(one->logins().value(s("https://a.example ana")), s("just saved"));
    EXPECT_EQ(one->logins().value(s("https://b.example ana")), s("just saved"));
    // The next run settles it: the browser's is the newer one.
    one->go();
    elsewhere(file, [](kdbx::File &in) {
        for (const kdbx::Place &place : kdbx::places(in)) {
            if (kdbx::field(*place.entry, kdbx::kUrl) != "https://c.example") {
                EXPECT_EQ(kdbx::field(*place.entry, kdbx::kPassword), "just saved");
            }
        }
    });
    // A login added, and one deleted, at the same moment: the next run has them too.
    one->login("https://d.example", "ana", "makes the file be written");
    one->sync.beforeWriting = [&] {
        one->vault.last += 100;
        one->vault.keep(loginAttributes(s("https://e.example"), s("ana")), "added meanwhile");
        for (auto it = one->vault.kept.begin(); it != one->vault.kept.end();)
            it = it->item.attributes.value(s("site")) == s("https://c.example") ? one->vault.kept.erase(it) : std::next(it);
    };
    one->go();
    one->sync.beforeWriting = nullptr;
    one->go();
    elsewhere(file, [](kdbx::File &in) {
        QSet<QByteArray> sites;
        for (const kdbx::Place &place : kdbx::places(in))
            sites.insert(kdbx::field(*place.entry, kdbx::kUrl));
        EXPECT_EQ(sites, (QSet<QByteArray>{"https://a.example", "https://b.example", "https://d.example", "https://e.example"}));
    });
    // Then, once what elsewhere() wrote was looked at, nothing is read any more.
    one->go();
    one->vault.log.clear();
    EXPECT_EQ(one->go().problem, Problem::None);
    EXPECT_TRUE(one->vault.log.isEmpty());
}

TEST_F(SyncTest, ALockEndsTheRun)
{
    const auto one = device("one");
    one->login("https://a.example", "ana", "a1");
    ASSERT_EQ(one->create(file), Problem::None);
    const QByteArray before = bytes(file);
    one->login("https://b.example", "ana", "b1");
    one->vault.slow = true;
    std::optional<Sync::Report> out;
    QObject::connect(&one->sync, &Sync::finished, [&](const Sync::Report &report) { out = report; });
    one->sync.run();
    ASSERT_TRUE(until([&] { return bool(one->vault.held); }));
    one->sync.stop();
    one->vault.slow = false;
    one->vault.held();
    ASSERT_TRUE(until([&] { return out.has_value(); }));
    EXPECT_EQ(out->problem, Problem::VaultLocked);
    EXPECT_EQ(bytes(file), before);
    EXPECT_FALSE(one->sync.running());
    EXPECT_EQ(one->go().sent, 1);
}

// A run that ends between two writes in the Vault, because the session locks or because its process ended: what it wrote there came from the file, and is not a
// change of the person's, which would go back to the file over what somebody saved meanwhile.
TEST_F(SyncTest, ARunThatEndsWhileItWritesTheVault)
{
    enum class How { Stopped, Ended, EndedAfterAll };
    for (const How how : {How::Stopped, How::Ended, How::EndedAfterAll}) {
        SCOPED_TRACE(int(how));
        file = dir.filePath(QStringLiteral("cloud/Passwords-%1.kdbx").arg(int(how)));
        const QByteArray number = QByteArray::number(int(how));
        const auto one = device(("one" + number).constData());
        auto two = device(("two" + number).constData());
        for (const char *site : {"https://gone.example", "https://back.example", "https://a.example", "https://b.example", "https://mine.example"})
            one->login(site, "ana", "first");
        ASSERT_EQ(one->create(file), Problem::None);
        ASSERT_EQ(two->join(file), Problem::None);
        ASSERT_EQ(two->logins().size(), 5);
        // Three that change, one that comes, two that go.
        for (const char *site : {"https://a.example", "https://b.example", "https://mine.example", "https://new.example"})
            one->login(site, "ana", "second");
        QString uuid;
        elsewhere(file, [&](kdbx::File &in) {
            for (const kdbx::Place &place : kdbx::places(in))
                uuid = kdbx::field(*place.entry, kdbx::kUrl) == "https://back.example" ? place.uuid : uuid;
        });
        const auto drop = [&](const char *site) {
            const QString id = one->login(site, "ana", "x");
            one->vault.kept.remove(id);
        };
        drop("https://gone.example");
        drop("https://back.example");
        ASSERT_EQ(one->go().problem, Problem::None);

        const QString state = dir.filePath(QStringLiteral("state-two%1/sync.json").arg(int(how)));
        const auto begun = [&] { return QJsonDocument::fromJson(bytes(state)).object().value(s("begun")).toArray(); };
        int writes = 0;
        QByteArray kept;
        QMap<QString, FakeVault::Kept> vault;
        two->vault.meanwhile = [&] {
            ++writes;
            EXPECT_EQ(begun().size(), 6) << "kept before the first of them";
            // (the name as a value of its own: the identifiers of the entries are drawn, and spell these three letters now and then)
            for (const char *text : {"example", "\"ana\"", "second"})
                EXPECT_FALSE(bytes(state).contains(text)) << "and it names nothing";
            if (how == How::Stopped && writes == 3)
                two->sync.stop();
            if (how == How::Ended ? writes == 3 : how == How::EndedAfterAll) {
                kept = bytes(state);
                vault = two->vault.kept;
            }
        };
        const Sync::Report report = two->go();
        two->vault.meanwhile = nullptr;
        EXPECT_EQ(writes, how == How::Stopped ? 3 : 6) << "a run that is stopped writes nothing more";
        EXPECT_EQ(report.problem, how == How::Stopped ? Problem::VaultLocked : Problem::None);
        EXPECT_EQ(begun().size(), how == How::Stopped ? 1 : 0) << "a run that is stopped says what it wrote, and of the four only one is left";
        if (how != How::Stopped) {
            write(state, kept);
            const int last = two->vault.last;
            two = device(("two" + number).constData());
            two->vault.kept = vault;
            two->vault.last = last;
        }

        // Meanwhile the others are saved once more elsewhere, after what the run took from the file and before it wrote that in the Vault, and one that was
        // deleted is taken back.
        elsewhere(file, [&](kdbx::File &in) {
            for (const kdbx::Place &place : kdbx::places(in)) {
                if (kdbx::field(*place.entry, kdbx::kUrl) == "https://mine.example")
                    continue;
                const qint64 when = kdbx::changedAt(*place.entry) + 1;
                kdbx::remember(in, *place.entry, kdbx::version(*place.entry));
                kdbx::setField(*place.entry, kdbx::kPassword, "third");
                kdbx::setEdited(*place.entry, when);
            }
            add(in, "https://back.example", "first");
            for (const kdbx::Place &place : kdbx::places(in)) {
                if (kdbx::field(*place.entry, kdbx::kUrl) == "https://back.example") {
                    place.entry->set(L("UUID"), uuid);
                    kdbx::setChanged(*place.entry, 1000);
                }
            }
        });
        // And the person puts an earlier password back here, one that its entry had.
        two->login("https://mine.example", "ana", "first");
        EXPECT_EQ(two->go().problem, Problem::None);
        const QMap<QString, QString> right{{s("https://a.example ana"), s("third")}, {s("https://b.example ana"), s("third")}, {s("https://new.example ana"), s("third")}, {s("https://mine.example ana"), s("first")}, {s("https://back.example ana"), s("first")}};
        EXPECT_EQ(two->logins(), right);
        EXPECT_EQ(one->go().problem, Problem::None);
        EXPECT_EQ(one->logins(), right);
        // What was begun is forgotten: a password that the person puts back is a change.
        EXPECT_TRUE(begun().isEmpty());
        two->login("https://a.example", "ana", "second");
        EXPECT_EQ(two->go().sent, 1);
    }
}

// The keyring and the file of an earlier day at once. The answer is for the login that the file does not have yet either: it comes back with the file, and nobody
// is asked a second time.
TEST_F(SyncTest, AnAnswerIsForWhatTheFileLacksToo)
{
    const auto one = device("one");
    one->login("https://a.example", "ana", "first");
    ASSERT_EQ(one->create(file), Problem::None);
    const QMap<QString, FakeVault::Kept> before = one->vault.kept;
    one->login("https://b.example", "ana", "saved since");
    ASSERT_EQ(one->go().sent, 1);
    const QByteArray older = bytes(file);
    one->login("https://c.example", "ana", "saved last");
    ASSERT_EQ(one->go().sent, 1);
    const QByteArray last = bytes(file);
    one->vault.kept = before;
    write(file, older);
    const Sync::Report report = one->go();
    EXPECT_EQ(report.problem, Problem::GoneFromVault);
    EXPECT_EQ(one->go(SyncPlan::Gone::Restore).received, 1);
    write(file, last);
    EXPECT_EQ(one->go().problem, Problem::None);
    EXPECT_EQ(one->logins().value(s("https://b.example ana")), s("saved since"));
    EXPECT_EQ(one->logins().value(s("https://c.example ana")), s("saved last"));
}

// "Delete" is for the logins that the question counted, and not for those that the older file did not have either: the other device keeps them, and they are asked
// about once the file has them again.
TEST_F(SyncTest, DeleteIsForWhatWasAskedAbout)
{
    const auto one = device("one"), two = device("two");
    const auto site = [](int i) { return QByteArray("https://s" + QByteArray::number(i) + ".example"); };
    const auto name = [&](int i) { return QString::fromLatin1(site(i) + " ana"); };
    const auto save = [&](int from, int to) {
        for (int i = from; i < to; ++i)
            one->login(site(i).constData(), "ana", "x");
    };
    save(0, 18);
    ASSERT_EQ(one->create(file), Problem::None);
    const QMap<QString, FakeVault::Kept> keyring = one->vault.kept;
    save(18, 20);
    ASSERT_EQ(one->go().sent, 2);
    const QByteArray older = bytes(file);
    save(20, 24);
    ASSERT_EQ(one->go().sent, 4);
    ASSERT_EQ(two->join(file), Problem::None);
    ASSERT_EQ(two->logins().size(), 24);
    one->vault.kept = keyring;
    write(file, older);
    const Sync::Report asked = one->go();
    EXPECT_EQ(asked.problem, Problem::GoneFromVault);
    EXPECT_EQ(asked.gone, 2);
    EXPECT_EQ(one->go(SyncPlan::Gone::Delete).removed, 2);
    // The other device drops those two, and gives the file the four that it lacks.
    const Sync::Report there = two->go();
    EXPECT_EQ(there.problem, Problem::None);
    EXPECT_EQ(there.removed, 2);
    EXPECT_EQ(two->logins().size(), 22);
    for (int i = 18; i < 24; ++i)
        EXPECT_EQ(two->logins().contains(name(i)), i >= 20) << i;
    // Now the person is asked about them.
    const Sync::Report again = one->go();
    EXPECT_EQ(again.problem, Problem::GoneFromVault);
    EXPECT_EQ(again.gone, 4);
    EXPECT_EQ(two->go().removed, 0);
    EXPECT_EQ(one->go(SyncPlan::Gone::Restore).received, 4);
    EXPECT_EQ(one->logins(), two->logins());
}

// The file cannot be written: what was deleted here does not come back, and goes there, after its question if it had one, once the file can be written.
TEST_F(SyncTest, ADeletionWaitsForAFileThatCanBeWritten)
{
    for (const int gone : {1, 6}) {
        SCOPED_TRACE(gone);
        const bool asked = gone > 1;
        const QByteArray name = "w" + QByteArray::number(gone);
        file = dir.filePath(s("cloud/") + QString::fromLatin1(name));
        const auto one = device(name.constData());
        QStringList items;
        for (int i = 0; i < 7; ++i)
            items.append(one->login(("https://s" + QByteArray::number(i) + ".example").constData(), "ana", "x"));
        ASSERT_EQ(one->create(file), Problem::None);
        for (const QString &item : std::as_const(items).first(gone))
            one->vault.kept.remove(item);
        // (nothing is written there without the version from before, whose place is taken)
        const QString before = dir.filePath(s("state-") + QString::fromLatin1(name) + s("/previous.kdbx"));
        QFile::remove(before);
        ASSERT_TRUE(QDir().mkpath(before + s("/taken")));
        if (asked) {
            EXPECT_EQ(one->go().problem, Problem::GoneFromVault);
            EXPECT_EQ(one->go(SyncPlan::Gone::Delete).problem, Problem::CannotWrite);
        } else {
            EXPECT_EQ(one->go().problem, Problem::CannotWrite);
        }
        const Sync::Report next = one->go();
        EXPECT_EQ(next.problem, asked ? Problem::GoneFromVault : Problem::CannotWrite);
        EXPECT_EQ(next.gone, asked ? gone : 0);
        EXPECT_EQ(next.received, 0);
        EXPECT_EQ(one->logins().size(), 7 - gone);

        ASSERT_TRUE(QDir(before).removeRecursively());
        EXPECT_EQ(one->go(asked ? SyncPlan::Gone::Delete : SyncPlan::Gone::Ask).removed, gone);
        const Sync::Report last = one->go();
        EXPECT_EQ(last.problem, Problem::None);
        EXPECT_EQ(last.received, 0);
        EXPECT_EQ(one->logins().size(), 7 - gone);
        elsewhere(file, [&](kdbx::File &in) { EXPECT_EQ(passwordsOf(in).size(), 7 - gone); });
    }
}

// The Vault, or the file, is another one by the time that the person says "Delete": the logins that the question named go, those that are there again stay, and
// what else is missing by then is asked about.
TEST_F(SyncTest, TheAnswerIsForThoseThatTheQuestionNamed)
{
    const auto name = [](int i) { return QStringLiteral("https://s%1.example ana").arg(i); };
    const auto begun = [&](const char *called) {
        auto one = device(called);
        file = dir.filePath(s("cloud/") + s(called) + s(".kdbx"));
        for (int i = 0; i < 12; ++i)
            one->login(qPrintable(QStringLiteral("https://s%1.example").arg(i)), "ana", "x");
        EXPECT_EQ(one->create(file), Problem::None);
        return one;
    };
    const auto lacks = [](const QMap<QString, FakeVault::Kept> &all, const QSet<int> &gone) {
        QMap<QString, FakeVault::Kept> out = all;
        for (const int i : gone)
            out.removeIf([&](auto it) { return it.value().item.attributes.value(s("site")) == QStringLiteral("https://s%1.example").arg(i); });
        return out;
    };
    const auto inFile = [&] {
        QSet<int> out;
        elsewhere(file, [&](kdbx::File &in) {
            const QMap<QByteArray, QByteArray> all = passwordsOf(in);
            for (int i = 0; i < 12; ++i) {
                if (all.contains(QStringLiteral("https://s%1.example").arg(i).toUtf8()))
                    out.insert(i);
            }
        });
        return out;
    };
    const QSet<int> seven{0, 1, 2, 3, 4, 5, 6}, others{1, 2, 3, 4, 5, 6, 8, 9}, left{0, 7, 8, 9, 10, 11};

    // Another keyring.
    {
        const auto one = begun("vault");
        const auto keyring = one->vault.kept;
        one->vault.kept = lacks(keyring, seven);
        Sync::Report report = one->go();
        EXPECT_EQ(report.problem, Problem::GoneFromVault);
        EXPECT_EQ(report.gone, 7);
        one->vault.kept = lacks(keyring, others);
        report = one->go(SyncPlan::Gone::Delete);
        EXPECT_EQ(report.removed, 6);
        EXPECT_EQ(report.problem, Problem::GoneFromVault);
        EXPECT_EQ(report.gone, 2);
        EXPECT_EQ(inFile(), left);
        EXPECT_TRUE(one->logins().contains(name(0)));
        // The next question is about the two others, and has its own answer.
        EXPECT_EQ(one->go().gone, 2);
        report = one->go(SyncPlan::Gone::Delete);
        EXPECT_EQ(report.problem, Problem::None);
        EXPECT_EQ(report.removed, 2);
        EXPECT_EQ(inFile(), (QSet<int>{0, 7, 10, 11}));
    }

    // Another file: eight were deleted in the one that the question was about, and in this one the first is there and two others are deleted.
    {
        const auto one = begun("file");
        const QByteArray before = bytes(file);
        const auto deleted = [&](const QSet<int> &which) {
            write(file, before);
            elsewhere(file, [&](kdbx::File &in) {
                for (const kdbx::Place &place : kdbx::places(in)) {
                    const QByteArray site = kdbx::field(*place.entry, kdbx::kUrl);
                    if (std::any_of(which.cbegin(), which.cend(), [&](int i) { return site == QStringLiteral("https://s%1.example").arg(i).toUtf8(); }))
                        kdbx::removeEntry(in, place, g_clock + 1);
                }
            });
        };
        one->tick();
        deleted(seven + QSet<int>{7});
        one->tick();
        Sync::Report report = one->go();
        EXPECT_EQ(report.problem, Problem::GoneFromFile);
        EXPECT_EQ(report.gone, 8);
        deleted(others + QSet<int>{7});
        one->tick();
        report = one->go(SyncPlan::Gone::Delete);
        EXPECT_EQ(report.problem, Problem::GoneFromFile);
        EXPECT_EQ(report.gone, 2);
        EXPECT_EQ(report.removed, 7);
        for (int i = 0; i < 12; ++i)
            EXPECT_EQ(one->logins().contains(name(i)), i == 0 || i > 7) << i;
    }

    // Another program of ours asked about more since: the window that is answered still shows the first question.
    {
        const auto one = begun("both");
        const auto keyring = one->vault.kept;
        one->vault.kept = lacks(keyring, seven);
        EXPECT_EQ(one->go().gone, 7);
        const auto again = device("both");
        one->vault.kept = lacks(keyring, seven + others);
        again->vault.kept = one->vault.kept;
        EXPECT_EQ(again->go().gone, 9);
        const Sync::Report report = one->go(SyncPlan::Gone::Delete);
        EXPECT_EQ(report.removed, 7);
        EXPECT_EQ(report.problem, Problem::GoneFromVault);
        EXPECT_EQ(report.gone, 2);
        EXPECT_EQ(inFile(), (QSet<int>{7, 8, 9, 10, 11}));
    }

    // It is answered while a run is about to ask about more.
    {
        const auto one = begun("during");
        const auto keyring = one->vault.kept;
        one->vault.kept = lacks(keyring, seven);
        EXPECT_EQ(one->go().gone, 7);
        one->vault.kept = lacks(keyring, seven + others);
        one->tick();
        int ends = 0;
        QList<Sync::Report> reports;
        const auto connection = QObject::connect(&one->sync, &Sync::finished, [&](const Sync::Report &report) { reports.append(report), ++ends; });
        one->sync.run();
        ASSERT_TRUE(one->sync.running());
        one->sync.run(SyncPlan::Gone::Delete);
        ASSERT_TRUE(until([&] { return ends == 2; }));
        QObject::disconnect(connection);
        EXPECT_EQ(reports.at(0).gone, 9);
        EXPECT_EQ(reports.at(0).removed, 0);
        EXPECT_EQ(reports.at(1).removed, 7);
        EXPECT_EQ(reports.at(1).gone, 2);
        EXPECT_EQ(inFile(), (QSet<int>{7, 8, 9, 10, 11}));
    }

    // A question from before the state said which logins it named: it is asked once more.
    {
        auto one = begun("before");
        const auto keyring = one->vault.kept;
        one->vault.kept = lacks(keyring, seven);
        EXPECT_EQ(one->go().gone, 7);
        const QString state = dir.filePath(s("state-before/sync.json"));
        QJsonObject kept = QJsonDocument::fromJson(bytes(state)).object();
        QJsonArray pairs;
        for (const QJsonValue &pair : kept.value(s("pairs")).toArray()) {
            QJsonArray seven = pair.toArray();
            EXPECT_EQ(seven.size(), 8);
            seven.removeLast();
            pairs.append(seven);
        }
        EXPECT_EQ(pairs.size(), 12);
        kept.insert(s("pairs"), pairs);
        write(state, QJsonDocument(kept).toJson());
        const auto vault = one->vault.kept;
        const int last = one->vault.last;
        one = device("before");
        one->vault.kept = vault;
        one->vault.last = last;
        EXPECT_EQ(one->sync.problem(), Problem::GoneFromVault);
        Sync::Report report = one->go(SyncPlan::Gone::Delete);
        EXPECT_EQ(report.removed, 0);
        EXPECT_EQ(report.problem, Problem::GoneFromVault);
        EXPECT_EQ(report.gone, 7);
        report = one->go(SyncPlan::Gone::Delete);
        EXPECT_EQ(report.removed, 7);
        EXPECT_EQ(report.problem, Problem::None);
    }
}

// A run whose process ended had deleted a login here because it was deleted elsewhere. It is taken back there, and the next run is stopped before it comes: it
// was not deleted by the person here, and the one after that brings it.
TEST_F(SyncTest, ADeletionOfARunThatEndedThatIsTakenBack)
{
    const auto one = device("one");
    auto two = device("two");
    for (const char *site : {"https://a.example", "https://z.example", "https://b.example"})
        one->login(site, "ana", "first");
    ASSERT_EQ(one->create(file), Problem::None);
    ASSERT_EQ(two->join(file), Problem::None);
    const QByteArray before = bytes(file);
    one->vault.kept.remove(one->login("https://z.example", "ana", "x"));
    ASSERT_EQ(one->go().problem, Problem::None);
    const QString state = dir.filePath(s("state-two/sync.json"));
    QByteArray kept;
    two->vault.meanwhile = [&] { kept = bytes(state); };
    EXPECT_EQ(two->go().removed, 1);
    const QMap<QString, FakeVault::Kept> vault = two->vault.kept;
    const int last = two->vault.last;
    write(state, kept);
    two = device("two");
    two->vault.kept = vault;
    two->vault.last = last;
    // The entry of before, with its number, and another login that comes first.
    kdbx::Error error = kdbx::Error::None;
    const auto was = kdbx::File::read(before, "a phrase", &error);
    elsewhere(file, [&](kdbx::File &in) {
        for (const kdbx::Place &place : kdbx::places(*was)) {
            if (kdbx::field(*place.entry, kdbx::kUrl) == "https://z.example")
                kdbx::places(in).at(0).group->add(place.entry->clone(), 0);
        }
        for (const kdbx::Place &place : kdbx::places(in)) {
            if (kdbx::field(*place.entry, kdbx::kUrl) == "https://a.example") {
                kdbx::remember(in, *place.entry, kdbx::version(*place.entry));
                kdbx::setField(*place.entry, kdbx::kPassword, "second");
                kdbx::setEdited(*place.entry, g_clock + 1);
            }
        }
    });
    two->vault.meanwhile = [&] { two->sync.stop(); };
    const QByteArray taken = bytes(file);
    EXPECT_EQ(two->go().received, 1);
    EXPECT_EQ(bytes(file), taken) << "it had nothing to say to the file";
    two->vault.meanwhile = nullptr;
    EXPECT_FALSE(two->logins().contains(s("https://z.example ana")));
    EXPECT_EQ(two->go().problem, Problem::None);
    EXPECT_EQ(two->logins().value(s("https://z.example ana")), s("first"));
}

// The keyring of an earlier day, told by a login that is older than it was. The run puts that one right before it asks about the one that is missing: a process
// that ends in between has kept the question.
TEST_F(SyncTest, AQuestionOutlivesTheProcess)
{
    auto one = device("one");
    one->login("https://a.example", "ana", "first");
    const QMap<QString, FakeVault::Kept> before = one->vault.kept;
    ASSERT_EQ(one->create(file), Problem::None);
    one->login("https://a.example", "ana", "second");
    one->login("https://b.example", "ana", "saved since");
    ASSERT_EQ(one->go().sent, 2);
    // (the file's password was kept after that day, and is typed again: not here)
    QMap<QString, FakeVault::Kept> vault = one->vault.kept;
    vault.removeIf([&](auto it) { return it.value().item.attributes.value(s("site")).startsWith(s("https://")) && !before.contains(it.key()); });
    vault.insert(before.firstKey(), before.first());
    one->vault.kept = vault;
    const QString state = dir.filePath(s("state-one/sync.json"));
    QByteArray kept;
    one->vault.meanwhile = [&] { kept = bytes(state), vault = one->vault.kept; };
    EXPECT_EQ(one->go().problem, Problem::GoneFromVault);
    write(state, kept);
    const int last = one->vault.last;
    one = device("one");
    one->vault.kept = vault;
    one->vault.last = last;
    EXPECT_EQ(one->logins(), (QMap<QString, QString>{{s("https://a.example ana"), s("second")}}));
    EXPECT_EQ(one->go().problem, Problem::GoneFromVault);
    EXPECT_EQ(one->go(SyncPlan::Gone::Restore).received, 1);
    EXPECT_EQ(one->logins().value(s("https://b.example ana")), s("saved since"));
}

// A run that is stopped after its last write had a question, which the next one asks though nothing moved meanwhile.
TEST_F(SyncTest, AStoppedRunThatHadAQuestion)
{
    const auto one = device("one"), two = device("two");
    for (int i = 0; i < 8; ++i)
        one->login(qPrintable(QStringLiteral("https://s%1.example").arg(i)), "ana", "first");
    ASSERT_EQ(one->create(file), Problem::None);
    ASSERT_EQ(two->join(file), Problem::None);
    one->login("https://s0.example", "ana", "second");
    one->go();
    for (int i = 2; i < 8; ++i)
        two->vault.kept.remove(two->login(qPrintable(QStringLiteral("https://s%1.example").arg(i)), "ana", "x"));
    int writes = 0;
    two->vault.meanwhile = [&] {
        ++writes;
        two->sync.stop();
    };
    EXPECT_EQ(two->go().problem, Problem::VaultLocked);
    EXPECT_EQ(writes, 1);
    two->vault.meanwhile = nullptr;
    EXPECT_EQ(two->go().problem, Problem::GoneFromVault);
    EXPECT_EQ(two->sync.gone(), 6);
    EXPECT_EQ(two->go(SyncPlan::Gone::Restore).received, 6);
    EXPECT_EQ(two->logins(), one->logins());
}

// What a stopped run did not do, the next one does, though nothing moved meanwhile. And a second run that ends as the first one did forgets nothing of it.
TEST_F(SyncTest, WhatARunThatEndedLeft)
{
    const auto one = device("one");
    auto two = device("two");
    const char *const sites[] = {"https://a.example", "https://b.example", "https://c.example"};
    for (const char *site : sites)
        one->login(site, "ana", "first");
    ASSERT_EQ(one->create(file), Problem::None);
    ASSERT_EQ(two->join(file), Problem::None);
    for (const char *site : sites)
        one->login(site, "ana", "second");
    one->go();
    two->vault.meanwhile = [&] { two->sync.stop(); };
    EXPECT_EQ(two->go().received, 1);
    two->vault.meanwhile = nullptr;
    EXPECT_NE(two->logins(), one->logins());
    EXPECT_EQ(two->go().received, 2);
    EXPECT_EQ(two->logins(), one->logins());

    const QString state = dir.filePath(s("state-two/sync.json"));
    const auto endsAfter = [&](const char *site, const char *password) {
        one->login(site, "ana", password);
        one->go();
        QByteArray kept;
        two->vault.meanwhile = [&] { kept = bytes(state); };
        two->go();
        const QMap<QString, FakeVault::Kept> vault = two->vault.kept;
        const int last = two->vault.last;
        write(state, kept);
        two = device("two");
        two->vault.kept = vault;
        two->vault.last = last;
    };
    endsAfter(sites[0], "third");
    endsAfter(sites[1], "third");
    // (the second of them after its first write: one that was written by the run before it, and has another version since, is not written a second time)
    const auto elsewhereAll = [&](const QByteArray &password) {
        elsewhere(file, [&](kdbx::File &in) {
            for (const kdbx::Place &place : kdbx::places(in)) {
                kdbx::remember(in, *place.entry, kdbx::version(*place.entry));
                kdbx::setField(*place.entry, kdbx::kPassword, password);
                kdbx::setEdited(*place.entry, kdbx::changedAt(*place.entry) + 1);
            }
        });
    };
    for (const bool ended : {false, true}) {
        elsewhereAll("fourth");
        two->vault.last += 1000;
        g_clock += 1000;
        QByteArray kept;
        QMap<QString, FakeVault::Kept> vault;
        const auto end = [&] {
            const int last = two->vault.last;
            write(state, kept);
            two = device("two");
            two->vault.kept = vault;
            two->vault.last = last;
        };
        two->vault.meanwhile = [&] { kept = bytes(state), vault = two->vault.kept; };
        two->go();
        end();
        elsewhereAll("fifth");
        int writes = 0;
        two->vault.meanwhile = [&] {
            if (++writes > 1)
                return;
            kept = bytes(state), vault = two->vault.kept;
            if (!ended)
                two->sync.stop();
        };
        two->go();
        two->vault.meanwhile = nullptr;
        EXPECT_EQ(writes, ended ? 3 : 1);
        if (ended)
            end();
        elsewhereAll("sixth");
        two->go();
        EXPECT_EQ(two->logins().values(), QStringList(3, s("sixth"))) << ended;
        EXPECT_TRUE(QJsonDocument::fromJson(bytes(state)).object().value(s("begun")).toArray().isEmpty());
    }
}

// Two devices had each saved a login before they met, which made two entries of it, and a third one was adding the first of them to its Vault when its run
// ended. By its next run the two are one entry, with the later password: what that device has came from the file, and is no later than what the file says.
TEST_F(SyncTest, WhatARunThatEndedAddedIsInAnotherEntryNow)
{
    const auto one = device("one"), other = device("other");
    auto two = device("two");
    ASSERT_EQ(one->create(file), Problem::None);
    ASSERT_EQ(other->join(file), Problem::None);
    ASSERT_EQ(two->join(file), Problem::None);
    const QByteArray empty = bytes(file);
    one->login("https://a.example", "ana", "first");
    one->go();
    const QByteArray first = bytes(file);
    write(file, empty);
    other->login("https://a.example", "ana", "second");
    other->go();
    const QByteArray second = bytes(file);

    write(file, first);
    const QString state = dir.filePath(s("state-two/sync.json"));
    QByteArray kept;
    two->vault.meanwhile = [&] { kept = bytes(state); };
    EXPECT_EQ(two->go().received, 1);
    const QMap<QString, FakeVault::Kept> vault = two->vault.kept;
    two = device("two");
    write(state, kept);
    two->vault.kept = vault;

    write(file, second);
    write(dir.filePath(s("cloud/Passwords.sync-conflict-20260103-030405-ABCDEFG.kdbx")), first);
    other->go();
    elsewhere(file, [](kdbx::File &in) { EXPECT_EQ(kdbx::places(in).size(), 1) << "the two are one"; });
    const QMap<QString, QString> all{{s("https://a.example ana"), s("second")}};
    const Sync::Report report = two->go();
    EXPECT_EQ(report.sent, 0);
    EXPECT_EQ(report.received, 1);
    for (const auto &each : {&one, &other, &std::as_const(two)}) {
        (*each)->go();
        EXPECT_EQ((*each)->logins(), all);
    }
}

// A run had met a login in the file, and ended while it was writing another one in the Vault. The first is deleted before the next run: it was here.
TEST_F(SyncTest, WhatARunThatEndedHadMetIsDeleted)
{
    auto one = device("one");
    const auto two = device("two");
    two->login("https://c.example", "ana", "c1");
    ASSERT_EQ(two->create(file), Problem::None);
    ASSERT_EQ(one->join(file), Problem::None);
    two->login("https://a.example", "ana", "first");
    two->login("https://b.example", "ana", "b1");
    two->go();
    const QString mine = one->login("https://a.example", "ana", "second");
    const QString state = dir.filePath(s("state-one/sync.json"));
    QByteArray kept;
    one->vault.meanwhile = [&] { kept = bytes(state); };
    EXPECT_EQ(one->go().received, 1);
    QMap<QString, FakeVault::Kept> vault = one->vault.kept;
    ASSERT_EQ(vault.remove(mine), 1);
    one = device("one");
    write(state, kept);
    one->vault.kept = vault;

    EXPECT_EQ(one->go().removed, 1);
    EXPECT_EQ(two->go().removed, 1);
    const QMap<QString, QString> all{{s("https://b.example ana"), s("b1")}, {s("https://c.example ana"), s("c1")}};
    EXPECT_EQ(one->logins(), all);
    EXPECT_EQ(two->logins(), all);
}

// One login changed on two devices in the same second, and an older file took the place of the one that had the first of them before the other device saw it.
// Nothing but the passwords themselves tells the two versions apart, and those are not all read at each run: each device has its own until the next change.
TEST_F(SyncTest, TwoOfOneSecondAndAnOlderFile)
{
    const auto one = device("one"), two = device("two");
    one->login("https://a.example", "ana", "before");
    ASSERT_EQ(one->create(file), Problem::None);
    ASSERT_EQ(two->join(file), Problem::None);
    const QByteArray earlier = bytes(file);
    g_clock += 10;
    one->login("https://a.example", "ana", "of one");
    --g_clock;
    two->login("https://a.example", "ana", "of two");
    two->go();
    write(file, earlier);
    one->go();
    EXPECT_EQ(two->go().problem, Problem::None);
    const QString login = s("https://a.example ana");
    EXPECT_EQ(one->logins().value(login), s("of one"));
    EXPECT_EQ(two->logins().value(login), s("of two"));

    one->login("https://a.example", "ana", "after");
    one->go();
    two->go();
    EXPECT_EQ(one->logins().value(login), s("after"));
    EXPECT_EQ(two->logins().value(login), s("after"));
}

// What such a run wrote is in no entry any more: its entry was deleted before the next one, and another one has a later password under that name. Nothing on this
// device tells it from a password that was saved here at that time, so it counts as one: it stays, everywhere, and the other is in the history.
TEST_F(SyncTest, WhatARunThatEndedWroteIsInNoEntry)
{
    const auto one = device("one");
    auto two = device("two");
    one->login("https://c.example", "ana", "always there");
    ASSERT_EQ(one->create(file), Problem::None);
    ASSERT_EQ(two->join(file), Problem::None);
    const QString first = one->login("https://a.example", "ana", "first");
    one->go();
    const QByteArray earlier = bytes(file);
    one->vault.kept.remove(first);
    EXPECT_EQ(one->go().removed, 1);
    one->login("https://a.example", "ana", "second");
    one->go();
    const QByteArray later = bytes(file);

    write(file, earlier);
    const QString state = dir.filePath(s("state-two/sync.json"));
    QByteArray kept;
    two->vault.meanwhile = [&] { kept = bytes(state); };
    EXPECT_EQ(two->go().received, 1);
    const QMap<QString, FakeVault::Kept> vault = two->vault.kept;
    two = device("two");
    write(state, kept);
    two->vault.kept = vault;

    write(file, later);
    two->go();
    one->go();
    const QMap<QString, QString> all{{s("https://a.example ana"), s("first")}, {s("https://c.example ana"), s("always there")}};
    EXPECT_EQ(one->logins(), all);
    EXPECT_EQ(two->logins(), all);
    elsewhere(file, [](kdbx::File &in) {
        const QList<kdbx::Place> there = kdbx::places(in);
        EXPECT_EQ(there.size(), 2);
        EXPECT_TRUE(std::any_of(there.cbegin(), there.cend(), [](const kdbx::Place &place) { return kdbx::holds(*place.entry, "second"); })) << "the other is in the history";
    });
}

// The keyring and the file of an earlier day are both back, from before two entries of a login became one, and the one that stayed is not in them. It was not
// deleted, so what it said since is the later password, whichever of the two entries stays now.
TEST_F(SyncTest, AnOldFileFromBeforeItsEntry)
{
    for (const char *name : {"first", "second", "third", "fourth"}) { // (nothing but the numbers of the entries tells them apart, and those are drawn)
        const QString path = dir.filePath(s("cloud/%1.kdbx").arg(s(name)));
        const auto one = device(qPrintable(s("one-") + s(name))), two = device(qPrintable(s("two-") + s(name)));
        ASSERT_EQ(one->create(path), Problem::None);
        ASSERT_EQ(two->join(path), Problem::None);
        const QByteArray before = bytes(path);
        one->login("https://a.example", "ana", "last week's");
        one->go();
        const QByteArray old = bytes(path);
        const QMap<QString, FakeVault::Kept> vault = one->vault.kept;
        write(path, before);
        two->login("https://a.example", "ana", "today's");
        two->go();
        write(dir.filePath(s("cloud/%1.sync-conflict-20260103-030405-ABCDEFG.kdbx").arg(s(name))), old);
        two->go();
        EXPECT_EQ(one->go().received, 1);
        one->vault.kept = vault;
        write(path, old);

        one->go();
        two->go();
        const QMap<QString, QString> all{{s("https://a.example ana"), s("today's")}};
        EXPECT_EQ(two->logins(), all);
        one->go();
        EXPECT_EQ(one->logins(), all);
    }
}

// The keyring of the first day was back, and a run brought it up to date; now that of the second day is, whose item of a login was made after the one of the
// first day, and changed before it was. It is a keyring from before all the same: what it lacks is asked about.
TEST_F(SyncTest, TheKeyringOfTheSecondDayAfterThatOfTheFirst)
{
    const auto one = device("one"), two = device("two");
    const QString first = one->login("https://a.example", "ana", "first");
    one->login("https://c.example", "ana", "always there");
    ASSERT_EQ(one->create(file), Problem::None);
    ASSERT_EQ(two->join(file), Problem::None);
    const QMap<QString, FakeVault::Kept> firstDay = one->vault.kept;
    one->vault.kept.remove(first);
    one->login("https://a.example", "ana", "second");
    one->go();
    const QMap<QString, FakeVault::Kept> secondDay = one->vault.kept;
    one->vault.kept = firstDay;
    EXPECT_EQ(one->go().received, 1);
    one->login("https://b.example", "ana", "the third day");
    one->go();
    EXPECT_EQ(two->go().received, 2);
    one->vault.kept = secondDay;

    EXPECT_EQ(one->go().problem, Problem::GoneFromVault);
    const QMap<QString, QString> all{{s("https://a.example ana"), s("second")}, {s("https://b.example ana"), s("the third day")}, {s("https://c.example ana"), s("always there")}};
    two->go();
    EXPECT_EQ(two->logins(), all);
    one->go(SyncPlan::Gone::Restore);
    EXPECT_EQ(one->logins(), all);
}

// The keyring of the first day was back twice. Between the two a run had brought it up to date, and the keyring of that moment is back now: its item has the date at
// which that run wrote it, and not the one of the password, which the entry had before the one of today. When the person saves that password again in it, it is the
// newest one.
TEST_F(SyncTest, AnOldVaultThatARunHadWritten)
{
    for (const bool again : {false, true}) {
        const QString path = dir.filePath(again ? s("cloud/again.kdbx") : s("cloud/not.kdbx"));
        const auto one = device(again ? "one-again" : "one"), two = device(again ? "two-again" : "two");
        one->login("https://c.example", "ana", "always there");
        ASSERT_EQ(one->create(path), Problem::None);
        const QMap<QString, FakeVault::Kept> firstDay = one->vault.kept;
        one->login("https://a.example", "ana", "last week's");
        one->login("https://b.example", "ana", "b1");
        one->go();
        ASSERT_EQ(two->join(path), Problem::None);
        two->login("https://a.example", "ana", "today's");
        one->vault.kept = firstDay;
        EXPECT_EQ(one->go().problem, Problem::GoneFromVault);
        EXPECT_EQ(one->go(SyncPlan::Gone::Restore).received, 2);
        const QMap<QString, FakeVault::Kept> between = one->vault.kept;
        two->go();
        one->vault.kept = firstDay;
        EXPECT_EQ(one->go().problem, Problem::GoneFromVault);
        one->go(SyncPlan::Gone::Restore);
        const auto all = [](const char *password) {
            return QMap<QString, QString>{{s("https://a.example ana"), s(password)}, {s("https://b.example ana"), s("b1")}, {s("https://c.example ana"), s("always there")}};
        };
        ASSERT_EQ(one->logins(), all("today's"));
        one->vault.kept = between;
        if (again)
            one->login("https://a.example", "ana", "last week's");

        one->go();
        two->go();
        EXPECT_EQ(one->logins(), all(again ? "last week's" : "today's"));
        EXPECT_EQ(two->logins(), all(again ? "last week's" : "today's"));
    }
}

// Deleted on two devices, and one of them had a later password of it from a phone: that one is deleted too, for the copy that brings it again as well.
TEST_F(SyncTest, WhatWasDeletedHereIsDeletedUpToItsLastVersion)
{
    const auto one = device("one"), two = device("two");
    const QString mine = one->login("https://a.example", "ana", "first");
    one->login("https://b.example", "ana", "b1");
    ASSERT_EQ(one->create(file), Problem::None);
    ASSERT_EQ(two->join(file), Problem::None);
    const QByteArray before = bytes(file);
    elsewhere(file, [](kdbx::File &in) {
        for (const kdbx::Place &place : kdbx::places(in)) {
            if (kdbx::field(*place.entry, kdbx::kPassword) == "first") {
                kdbx::remember(in, *place.entry, kdbx::version(*place.entry));
                kdbx::setField(*place.entry, kdbx::kPassword, "the phone's", true);
                kdbx::setEdited(*place.entry, kdbx::changedAt(*place.entry) + 30);
            }
        }
    });
    const QByteArray phone = bytes(file);
    EXPECT_EQ(one->go().received, 1);
    write(file, before);
    for (const QString &id : two->vault.kept.keys()) {
        if (two->vault.kept.value(id).secret == "first")
            two->vault.kept.remove(id);
    }
    EXPECT_EQ(two->go().removed, 1);
    ASSERT_EQ(one->vault.kept.remove(mine), 1);
    one->go();
    write(dir.filePath(s("cloud/Passwords.sync-conflict-20260103-030405-ABCDEFG.kdbx")), phone);
    const QMap<QString, QString> all{{s("https://b.example ana"), s("b1")}};
    one->go();
    EXPECT_EQ(one->logins(), all);
    two->go();
    EXPECT_EQ(two->logins(), all);
}

// The file and the keyring of an earlier day are both back on one device, of one day or of two: what they say is of that day. Another device has the later password.
TEST_F(SyncTest, AnOldFileWithAnOldVault)
{
    for (const bool same : {true, false}) {
        const QString path = dir.filePath(same ? s("cloud/same.kdbx") : s("cloud/earlier.kdbx"));
        const auto one = device(same ? "one" : "three"), two = device(same ? "two" : "four");
        one->login("https://a.example", "ana", "last month's");
        ASSERT_EQ(one->create(path), Problem::None);
        ASSERT_EQ(two->join(path), Problem::None);
        QByteArray old = bytes(path);
        one->login("https://a.example", "ana", "last week's");
        one->go();
        EXPECT_EQ(two->go().received, 1);
        if (same)
            old = bytes(path);
        const QMap<QString, FakeVault::Kept> vault = one->vault.kept;
        two->login("https://a.example", "ana", "today's");
        two->go();
        EXPECT_EQ(one->go().received, 1);
        write(path, old);
        one->vault.kept = vault;
        one->go();
        const QMap<QString, QString> all{{s("https://a.example ana"), s("today's")}};
        two->go();
        EXPECT_EQ(two->logins(), all) << same;
        one->go();
        EXPECT_EQ(one->logins(), all) << same;
        elsewhere(path, [](kdbx::File &in) { EXPECT_TRUE(kdbx::holds(*kdbx::places(in).at(0).entry, "last week's")) << "and that one is in the history"; });
    }
}

// The person takes the password of last week again, and the file of last week comes back before the next run: that password is the newest one, of this day.
TEST_F(SyncTest, AnOldFileThatSaysThePasswordOfToday)
{
    const auto one = device("one"), two = device("two");
    one->login("https://a.example", "ana", "last week's");
    ASSERT_EQ(one->create(file), Problem::None);
    ASSERT_EQ(two->join(file), Problem::None);
    const QByteArray old = bytes(file);
    one->login("https://a.example", "ana", "yesterday's");
    one->go();
    EXPECT_EQ(two->go().received, 1);
    one->login("https://a.example", "ana", "last week's");
    write(file, old);
    one->go();
    const QMap<QString, QString> all{{s("https://a.example ana"), s("last week's")}};
    EXPECT_EQ(two->go().received, 1);
    EXPECT_EQ(two->logins(), all);
    one->go();
    EXPECT_EQ(one->logins(), all);
}

// What is about to be written in the Vault is kept first; where that cannot be, nothing is written there.
TEST_F(SyncTest, NothingIsWrittenThatCannotBeNoted)
{
    const auto one = device("one");
    one->login("https://a.example", "ana", "first");
    ASSERT_EQ(one->create(file), Problem::None);
    elsewhere(file, [](kdbx::File &in) {
        kdbx::Node *entry = kdbx::places(in).at(0).entry;
        kdbx::remember(in, *entry, kdbx::version(*entry));
        kdbx::setField(*entry, kdbx::kPassword, "second");
        kdbx::setEdited(*entry, g_clock + 5);
    });
    one->tick();
    one->vault.slow = true;
    int ends = 0;
    std::optional<Sync::Report> out;
    QObject::connect(&one->sync, &Sync::finished, [&](const Sync::Report &report) { out = report, ++ends; });
    one->sync.run();
    ASSERT_TRUE(until([&] { return bool(one->vault.held); }));
    std::exchange(one->vault.held, nullptr)(); // (the file's password; the login's is asked for next)
    ASSERT_TRUE(until([&] { return bool(one->vault.held); }));
    one->vault.slow = false;
    const QString state = dir.filePath(s("state-one/sync.json"));
    const QByteArray kept = bytes(state);
    ASSERT_TRUE(QFile::remove(state) && QDir().mkdir(state)); // (no file takes the place of a folder)
    one->vault.held();
    EXPECT_TRUE(until([&] { return ends == 1; }));
    ASSERT_TRUE(QDir().rmdir(state));
    write(state, kept);
    EXPECT_EQ(out->problem, Problem::CannotWrite);
    EXPECT_EQ(one->logins().value(s("https://a.example ana")), s("first"));
    EXPECT_EQ(one->go().received, 1);
    EXPECT_EQ(one->logins().value(s("https://a.example ana")), s("second"));
}

TEST_F(SyncTest, TwoProcessesDoNotRunAtOnce)
{
    const auto one = device("one");
    one->login("https://a.example", "ana", "a1");
    ASSERT_EQ(one->create(file), Problem::None);
    // The window and the short one that systemd starts have the same state.
    Device same(dir.filePath(s("state-one")));
    ASSERT_TRUE(same.sync.on());
    one->vault.slow = true;
    one->login("https://b.example", "ana", "b1");
    one->sync.run();
    ASSERT_TRUE(until([&] { return bool(one->vault.held); }));
    EXPECT_TRUE(same.go().busy);
    one->vault.slow = false;
    one->vault.held();
    ASSERT_TRUE(until([&] { return !one->sync.running(); }));
    EXPECT_FALSE(same.go().busy);
}

TEST_F(SyncTest, MostAreGone)
{
    const auto one = device("one"), two = device("two");
    for (int i = 0; i < 12; ++i)
        one->login(qPrintable(QStringLiteral("https://s%1.example").arg(i)), "ana", "x");
    ASSERT_EQ(one->create(file), Problem::None);
    ASSERT_EQ(two->join(file), Problem::None);
    EXPECT_EQ(two->logins().size(), 12);
    const FakeVault::Kept phrase = [&] {
        for (const FakeVault::Kept &kept : std::as_const(one->vault.kept)) {
            if (kept.secret == "a phrase")
                return kept;
        }
        return FakeVault::Kept();
    }();
    // The keyring was made again: the logins are not there.
    one->vault.kept = {{phrase.item.id, phrase}};
    const Sync::Report report = one->go();
    EXPECT_EQ(report.problem, Problem::GoneFromVault);
    EXPECT_EQ(report.gone, 12);
    EXPECT_EQ(one->sync.gone(), 12);
    two->go();
    EXPECT_EQ(two->logins().size(), 12) << "nothing was deleted elsewhere";
    EXPECT_EQ(one->go().problem, Problem::GoneFromVault) << "asked until it is answered";
    EXPECT_EQ(one->go(SyncPlan::Gone::Restore).received, 12);
    EXPECT_EQ(one->logins(), two->logins());
    EXPECT_EQ(one->go().problem, Problem::None);
}

// The keyring was reset: the file's password is not in the new one, whose items have the numbers of the old ones. The same file, joined again, gives back what
// it holds, and nothing that is in it goes.
TEST_F(SyncTest, AVaultThatWasMadeAgain)
{
    for (const int saved : {0, 8}) {
        const int before = saved == 0 ? 5 : 12;
        const QString path = dir.filePath(QStringLiteral("cloud/%1.kdbx").arg(saved));
        const auto one = device(qPrintable(QStringLiteral("again-%1").arg(saved)));
        for (int i = 0; i < before; ++i)
            one->login(qPrintable(QStringLiteral("https://s%1.example").arg(i)), "ana", "from before");
        ASSERT_EQ(one->create(path), Problem::None);
        const QStringList numbers = one->vault.kept.keys();
        one->vault.kept.clear();
        for (int i = 0; i < saved; ++i)
            one->login(qPrintable(QStringLiteral("https://new%1.example").arg(i)), "ana", "new");
        one->vault.renumber(numbers);
        EXPECT_EQ(one->go().problem, Problem::Password);
        ASSERT_EQ(one->join(path), Problem::None);
        ASSERT_EQ(one->sync.problem(), Problem::None) << "there is nothing to ask";
        const QMap<QString, QString> logins = one->logins();
        EXPECT_EQ(logins.size(), before + saved);
        EXPECT_EQ(std::count(logins.cbegin(), logins.cend(), s("from before")), before);
        elsewhere(path, [&](kdbx::File &in) {
            const QList<QByteArray> all = passwordsOf(in).values();
            EXPECT_EQ(all.size(), before + saved);
            EXPECT_EQ(all.count("from before"), before);
            EXPECT_TRUE(kdbx::gone(in).isEmpty());
        });
        // Its password changed elsewhere and typed again is no new Vault: a login deleted meanwhile is deleted there.
        one->vault.kept.remove(std::find_if(one->vault.kept.cbegin(), one->vault.kept.cend(), [](const FakeVault::Kept &kept) { return kept.item.attributes.contains(s("site")); }).key());
        ASSERT_EQ(one->join(path), Problem::None);
        elsewhere(path, [&](kdbx::File &in) { EXPECT_EQ(passwordsOf(in).size(), before + saved - 1); });
    }
}

// To the recycle bin on the phone, and out of it again; then whoever carries the file puts back the one from between the two.
TEST_F(SyncTest, AFileFromBeforeDeletesNothing)
{
    for (const bool dated : {true, false}) {
        const QString path = dir.filePath(dated ? s("cloud/dated.kdbx") : s("cloud/undated.kdbx"));
        const auto one = device(dated ? "dated" : "undated");
        one->login("https://a.example", "ana", "a1");
        one->login("https://b.example", "ana", "b1");
        ASSERT_EQ(one->create(path), Problem::None);
        one->tick();
        elsewhere(path, [](kdbx::File &in) {
            const kdbx::Place a = [&] {
                for (const kdbx::Place &place : kdbx::places(in)) {
                    if (kdbx::field(*place.entry, kdbx::kUrl) == "https://a.example")
                        return place;
                }
                return kdbx::Place();
            }();
            kdbx::setField(*a.entry, kdbx::kNotes, "a note");
            kdbx::removeEntry(in, a, g_clock);
            EXPECT_EQ(kdbx::gone(in).size(), 1);
        });
        const QByteArray old = bytes(path);
        one->tick();
        elsewhere(path, [&](kdbx::File &in) {
            for (const kdbx::Place &place : kdbx::places(in)) {
                if (!place.binned)
                    continue;
                kdbx::Node *back = in.root->child(L("Root"))->child(L("Group"))->add(place.entry->clone());
                if (dated)
                    back->child(L("Times"))->set(L("LocationChanged"), kdbx::writeDate(g_clock));
                auto &inside = place.group->children;
                inside.erase(std::find_if(inside.begin(), inside.end(), [&](const auto &child) { return child.get() == place.entry; }));
            }
            // (one that does not say when it was put back: something else in the file is of that time)
            if (!dated)
                add(in, "https://c.example", "c1");
        });
        EXPECT_EQ(one->go().removed, 0);
        const QMap<QString, QString> all = one->logins();
        ASSERT_EQ(all.size(), dated ? 2 : 3);
        for (int i = 1; i <= 3; ++i) {
            write(path, old);
            EXPECT_EQ(one->go().removed, 0);
            EXPECT_EQ(one->logins(), all) << i;
            kdbx::Error error = kdbx::Error::None;
            EXPECT_EQ(passwordsOf(*kdbx::File::read(bytes(path), "a phrase", &error)).size(), all.size()) << "and the file has them again";
            EXPECT_EQ(one->sync.problem(), i < 3 ? Problem::None : Problem::Behind) << "said when it lasts";
            const QByteArray healed = bytes(path);
            one->go();
            EXPECT_EQ(bytes(path), healed);
        }
        // What is deleted there from now on goes here too, and there is nothing more to say.
        one->tick();
        elsewhere(path, [](kdbx::File &in) {
            for (const kdbx::Place &place : kdbx::places(in)) {
                if (!place.binned && kdbx::field(*place.entry, kdbx::kUrl) == "https://a.example")
                    kdbx::removeEntry(in, place, g_clock);
            }
        });
        EXPECT_EQ(one->go().removed, 1);
        EXPECT_EQ(one->logins().size(), all.size() - 1);
        EXPECT_EQ(one->sync.problem(), Problem::None);
    }
}

// The clock of the other device is far ahead of this one: what it dates is still to come here, and does not make the file one from before. What it deletes
// goes here too, and the program that carries the file is not said to be at fault.
TEST_F(SyncTest, ADeviceWhoseClockIsAhead)
{
    const auto one = device("one");
    for (int i = 0; i < 6; ++i)
        one->login(qPrintable(QStringLiteral("https://s%1.example").arg(i)), "ana", "x");
    ASSERT_EQ(one->create(file), Problem::None);
    one->tick();
    elsewhere(file, [](kdbx::File &in) { kdbx::touch(in, g_clock); });
    EXPECT_EQ(one->go().problem, Problem::None);
    for (int i = 0; i < 4; ++i) {
        one->tick();
        elsewhere(file, [&](kdbx::File &in) {
            const kdbx::Place place = kdbx::places(in).at(0);
            kdbx::removeEntry(in, place, std::max(kdbx::changedAt(*place.entry), kdbx::placedAt(*place.entry)) + 1);
            kdbx::touch(in, g_clock + 3600 + i);
        });
        const Sync::Report report = one->go();
        EXPECT_EQ(report.problem, Problem::None) << i;
        EXPECT_EQ(report.removed, 1) << i;
        EXPECT_EQ(one->logins().size(), 5 - i);
    }
}

// Anybody who writes in the folder can leave files there that have the name of a copy.
TEST_F(SyncTest, ACopyThatDoesNotOpenIsLookedAtOnce)
{
    const auto one = device("one");
    one->login("https://a.example", "ana", "a1");
    ASSERT_EQ(one->create(file), Problem::None);
    std::atomic_int looks = 0;
    one->sync.beforeCopy = [&] { ++looks; };
    one->sync.moveToTrashFails = 1;
    kdbx::Kdf heavier;
    heavier.memory = 1024 * 1024, heavier.passes = 1, heavier.lanes = 1;
    const QString copy = dir.filePath(s("cloud/Passwords.sync-conflict-20260103-030405-ABCDEFG.kdbx"));
    write(copy, kdbx::File::make("a phrase", s("x"), heavier)->write());
    one->login("https://b.example", "ana", "b1");
    const Sync::Report report = one->go();
    EXPECT_EQ(report.problem, Problem::Copy);
    EXPECT_EQ(report.sent, 1) << "the file and the Vault are in step all the same";
    EXPECT_EQ(looks, 1);
    // It is not looked at again, by this process or by another one, and it is still said.
    one->vault.log.clear();
    EXPECT_EQ(one->go().problem, Problem::Copy);
    EXPECT_TRUE(one->vault.log.isEmpty());
    one->login("https://c.example", "ana", "c1");
    EXPECT_EQ(one->go().sent, 1);
    EXPECT_EQ(looks, 1);
    {
        Device same(dir.filePath(s("state-one")));
        same.vault.kept = one->vault.kept;
        same.sync.beforeCopy = [&] { ++looks; };
        EXPECT_EQ(same.go().problem, Problem::Copy);
        EXPECT_EQ(looks, 1);
    }
    // Another content under the same name is another copy.
    QFile::remove(copy);
    QFile::copy(file, copy);
    elsewhere(copy, [](kdbx::File &in) { add(in, "https://d.example", "d1"); });
    EXPECT_EQ(one->go().problem, Problem::None);
    EXPECT_EQ(looks, 2);
    EXPECT_EQ(one->logins().size(), 4);
    // And one that the person deleted is said no more.
    write(copy, "nothing of that kind");
    EXPECT_EQ(one->go().problem, Problem::Copy);
    QFile::remove(copy);
    EXPECT_EQ(one->go().problem, Problem::None);
}

// A copy is counted, and that is kept, before it is looked at: one that ends the process does so three times, then the rest goes on without it.
TEST_F(SyncTest, ACopyThatEndsTheProcess)
{
    const QString copy = dir.filePath(s("cloud/Passwords_conflict-20260103-030405.kdbx")), state = dir.filePath(s("state-one/sync.json"));
    auto one = device("one");
    one->login("https://a.example", "ana", "a1");
    ASSERT_EQ(one->create(file), Problem::None);
    QFile::copy(file, copy);
    elsewhere(copy, [](kdbx::File &in) { add(in, "https://copy.example", "c1"); });
    one->login("https://b.example", "ana", "b1");
    int looks = 0;
    const QByteArray sent = bytes(file);
    const QMap<QString, FakeVault::Kept> kept = one->vault.kept;
    QByteArray then;
    const auto look = [&] {
        ++looks;
        then = bytes(state);
        EXPECT_EQ(bytes(file), sent) << "nothing is written that does not know what the copies say";
    };
    // The process ends while it looks at the copy: what is left is the state of that moment. A third time is the last one.
    for (int i = 1; i <= 4; ++i) {
        one->sync.beforeCopy = look;
        one->sync.moveToTrashFails = 1;
        const Sync::Report report = one->go();
        EXPECT_EQ(report.problem, i < 4 ? Problem::None : Problem::Copy) << i;
        EXPECT_EQ(report.sent, 1);
        EXPECT_EQ(one->logins().size(), i < 4 ? 3 : 2);
        EXPECT_EQ(looks, std::min(i, 3));
        const QJsonObject tried = QJsonDocument::fromJson(then).object().value(s("tried")).toObject();
        ASSERT_EQ(tried.size(), 1);
        EXPECT_EQ(tried.begin().value().toInt(), std::min(i, 3));
        one.reset();
        write(state, then);
        write(file, sent);
        one = device("one");
        one->vault.kept = kept;
        one->vault.last = int(g_clock);
        EXPECT_TRUE(one->sync.on());
    }
}

TEST_F(SyncTest, TheCopiesHaveATimeOfTheirOwn)
{
    const auto one = device("one");
    one->login("https://a.example", "ana", "a1");
    ASSERT_EQ(one->create(file), Problem::None);
    for (int i = 0; i < 3; ++i) {
        const QString copy = dir.filePath(QStringLiteral("cloud/Passwords_conflict-20260103-03040%1.kdbx").arg(i));
        QFile::copy(file, copy);
        elsewhere(copy, [&](kdbx::File &in) { add(in, qPrintable(QStringLiteral("https://copy%1.example").arg(i)), "c"); });
    }
    std::atomic_int looks = 0;
    one->sync.beforeCopy = [&] { ++looks; };
    one->sync.moveToTrashFails = 1;
    one->sync.copiesMs = 0;
    // One at least each time, and the others with the next runs: none is forgotten, and none is taken for one that does not open.
    for (int i = 1; i <= 3; ++i) {
        EXPECT_EQ(one->go().problem, Problem::None);
        EXPECT_EQ(looks, i);
        EXPECT_EQ(one->logins().size(), 1 + i);
    }
    one->go();
    EXPECT_EQ(looks, 3);
}

// Between the last look at the file and the moment when ours takes its place, another program puts its own there: both are brought together.
TEST_F(SyncTest, AnotherProgramWritesAtTheLastMoment)
{
    const auto one = device("one");
    one->login("https://a.example", "ana", "a1");
    ASSERT_EQ(one->create(file), Problem::None);
    ASSERT_TRUE(QFile::setPermissions(file, QFile::ReadOwner | QFile::WriteOwner | QFile::ReadGroup));
    one->sync.moveToTrashFails = 1;
    for (const bool renamed : {false, true}) {
        const char *theirs = renamed ? "https://second.example" : "https://first.example";
        one->sync.beforeReplacing = [&, theirs, renamed] {
            one->sync.beforeReplacing = nullptr;
            const QString other = dir.filePath(s("other.kdbx"));
            if (!renamed) {
                elsewhere(file, [&](kdbx::File &in) { add(in, theirs, "p"); });
                return;
            }
            QFile::copy(file, other);
            elsewhere(other, [&](kdbx::File &in) { add(in, theirs, "p"); });
            EXPECT_EQ(::rename(qPrintable(other), qPrintable(file)), 0);
        };
        one->login(renamed ? "https://c.example" : "https://b.example", "ana", "x");
        const Sync::Report report = one->go();
        EXPECT_EQ(report.problem, Problem::None);
        EXPECT_EQ(report.sent, 1);
        EXPECT_TRUE(one->logins().contains(s(theirs) + s(" ana")));
        elsewhere(file, [&](kdbx::File &in) { EXPECT_TRUE(passwordsOf(in).contains(theirs)); });
    }
    EXPECT_EQ(one->logins().size(), 5);
    struct stat info;
    ASSERT_EQ(::stat(qPrintable(file), &info), 0);
    EXPECT_EQ(info.st_mode & 0077, info.st_mode & 0040) << "for whom it was";
    // Nothing else is left in the folder than the file and what was kept of the others.
    for (const QString &name : QDir(dir.filePath(s("cloud"))).entryList(QDir::Files | QDir::Hidden))
        EXPECT_TRUE(name == s("Passwords.kdbx") || name.startsWith(s("Passwords_conflict-"))) << qPrintable(name);
}

// A first time takes long when there are many: what the browser saves meanwhile is not written over, whatever is to be done with that login.
TEST_F(SyncTest, TheBrowserSavesWhileTheVaultIsWritten)
{
    const auto one = device("one"), two = device("two");
    for (const char *site : {"https://a.example", "https://b.example", "https://c.example", "https://d.example"})
        two->login(site, "ana", "of the second");
    for (const char *site : {"https://a.example", "https://b.example", "https://c.example", "https://d.example"})
        one->login(site, "ana", "of the first");
    ASSERT_EQ(one->create(file), Problem::None);
    two->vault.kept.remove(two->vault.kept.lastKey()); // (one that comes, and three that change)
    const auto browser = [&] {
        two->vault.meanwhile = nullptr;
        two->vault.last += 100;
        for (const char *site : {"https://a.example", "https://b.example", "https://c.example", "https://d.example"})
            two->vault.keep(loginAttributes(s(site), s("ana")), "just saved");
    };
    two->vault.meanwhile = [&] {
        // (the first write is the file's password)
        two->vault.meanwhile = browser;
    };
    ASSERT_EQ(two->join(file), Problem::None);
    EXPECT_EQ(two->logins().values(), QStringList(4, s("just saved")));
    two->go();
    EXPECT_EQ(two->logins().values(), QStringList(4, s("just saved")));
    elsewhere(file, [](kdbx::File &in) {
        for (const kdbx::Place &place : kdbx::places(in)) {
            EXPECT_EQ(kdbx::field(*place.entry, kdbx::kPassword), "just saved");
            QByteArrayList history;
            for (const auto &version : place.entry->child(L("History"))->children)
                history.append(kdbx::field(*version, kdbx::kPassword));
            EXPECT_TRUE(history.contains("of the first")) << "the one that lost is kept";
        }
    });
    // One that was deleted elsewhere and saved here at that moment stays.
    one->go();
    one->login("https://a.example", "ana", "changed");
    for (auto it = one->vault.kept.begin(); it != one->vault.kept.end(); ++it) {
        if (it->item.attributes.value(s("site")) == s("https://d.example")) {
            one->vault.kept.erase(it);
            break;
        }
    }
    EXPECT_EQ(one->go().removed, 1);
    two->vault.meanwhile = [&] {
        two->vault.meanwhile = nullptr;
        two->vault.last += 100;
        two->vault.keep(loginAttributes(s("https://d.example"), s("ana")), "saved at last");
    };
    EXPECT_EQ(two->go().removed, 0);
    EXPECT_EQ(two->logins().value(s("https://d.example ana")), s("saved at last"));
    two->go();
    one->go();
    EXPECT_EQ(one->logins(), two->logins());
    EXPECT_EQ(one->logins().value(s("https://d.example ana")), s("saved at last"));
}

// What is asked for during a run is for that time alone: the answer that a run was given is not the answer to the next question.
TEST_F(SyncTest, AnAnswerIsForOneRun)
{
    const auto one = device("one");
    for (int i = 0; i < 8; ++i)
        one->login(qPrintable(QStringLiteral("https://s%1.example").arg(i)), "ana", "x");
    ASSERT_EQ(one->create(file), Problem::None);
    for (const bool stopped : {false, true}) {
        one->tick();
        elsewhere(file, [&](kdbx::File &in) { add(in, stopped ? "https://b.example" : "https://a.example", "p"); });
        int ends = 0;
        const auto connection = QObject::connect(&one->sync, &Sync::finished, [&](const Sync::Report &) { ++ends; });
        one->sync.beforeWriting = nullptr;
        // The keyring is made again during the run, and somebody saves a login: one more run is asked for.
        bool during = false;
        const auto again = [&] {
            for (auto it = one->vault.kept.begin(); it != one->vault.kept.end();)
                it = it->item.attributes.value(s("site")).startsWith(s("https://s")) ? one->vault.kept.erase(it) : std::next(it);
            during = one->sync.running() && ends == 0;
            one->sync.run();
        };
        one->vault.meanwhile = [&] {
            if (!stopped && !during)
                again();
        };
        one->sync.run(SyncPlan::Gone::Delete);
        if (stopped) {
            // (answered once more, then the session locks, and it is open again before the run has ended)
            one->sync.run(SyncPlan::Gone::Delete);
            one->sync.stop();
            again();
        }
        ASSERT_TRUE(until([&] { return ends == 2; }));
        one->vault.meanwhile = nullptr;
        QObject::disconnect(connection);
        EXPECT_TRUE(during) << stopped;
        EXPECT_EQ(one->sync.problem(), Problem::GoneFromVault) << stopped;
        elsewhere(file, [&](kdbx::File &in) { EXPECT_GE(passwordsOf(in).size(), 9); });
        EXPECT_EQ(one->go(SyncPlan::Gone::Restore).problem, Problem::None);
        EXPECT_GE(one->logins().size(), 9);
    }
}

// Whatever the session gives to the files it makes, the folder and what is in it are the person's alone.
TEST_F(SyncTest, WhatItKeepsIsNobodyElses)
{
    const mode_t before = ::umask(0);
    const auto one = device("one");
    one->login("https://a.example", "ana", "a1");
    QStringList open;
    one->sync.beforeWriting = [&] {
        const QString folder = dir.filePath(s("state-one"));
        struct stat info;
        if (::stat(qPrintable(folder), &info) != 0 || (info.st_mode & 0777) != 0700)
            open.append(folder);
        for (const QString &name : QDir(folder).entryList(QDir::Files | QDir::Hidden)) {
            if (::stat(qPrintable(folder + QLatin1Char('/') + name), &info) != 0 || (info.st_mode & 0777) != 0600)
                open.append(name);
        }
        EXPECT_TRUE(QFile::exists(folder + s("/lock")));
    };
    EXPECT_EQ(one->create(file), Problem::None);
    one->login("https://b.example", "ana", "b1");
    EXPECT_EQ(one->go().sent, 1);
    ::umask(before);
    EXPECT_TRUE(open.isEmpty()) << qPrintable(open.join(QLatin1Char(' ')));
    struct stat info;
    ASSERT_EQ(::stat(qPrintable(file), &info), 0);
    EXPECT_EQ(info.st_mode & 0777, 0600u);
}

// The short run has no more time: it says so to the next one, and to the window.
TEST_F(SyncTest, ARunThatTakesTooLongIsSaid)
{
    auto one = device("one");
    one->login("https://a.example", "ana", "a1");
    ASSERT_EQ(one->create(file), Problem::None);
    one->login("https://b.example", "ana", "b1");
    one->vault.slow = true;
    one->sync.run();
    ASSERT_TRUE(until([&] { return bool(one->vault.held); }));
    one->sync.giveUp();
    const QMap<QString, FakeVault::Kept> kept = one->vault.kept;
    one.reset();
    one = device("one");
    one->vault.kept = kept;
    EXPECT_EQ(one->sync.problem(), Problem::Slow);
    EXPECT_EQ(one->go().sent, 1);
    EXPECT_EQ(one->sync.problem(), Problem::None);

    // The Vault was slow, not the copies: none of them is counted as one that took the time.
    const QString copy = dir.filePath(s("cloud/Passwords_conflict-20260103-030405.kdbx"));
    QFile::copy(file, copy);
    elsewhere(copy, [](kdbx::File &in) { add(in, "https://c.example", "c1"); });
    one->login("https://b.example", "ana", "b2");
    one->vault.slow = true;
    one->vault.held = nullptr;
    int looks = 0;
    one->sync.beforeCopy = [&] { ++looks; };
    one->sync.moveToTrashFails = 1;
    one->sync.run();
    ASSERT_TRUE(until([&] { return bool(one->vault.held); }));
    // (the first one is the file's password)
    one->vault.slow = false;
    std::exchange(one->vault.held, nullptr)();
    one->vault.slow = true;
    ASSERT_TRUE(until([&] { return bool(one->vault.held); }));
    EXPECT_EQ(looks, 1);
    one->sync.giveUp();
    const QJsonObject left = QJsonDocument::fromJson(bytes(dir.filePath(s("state-one/sync.json")))).object();
    EXPECT_EQ(left.value(s("problem")).toString(), s("Slow"));
    EXPECT_TRUE(left.value(s("tried")).toObject().isEmpty());
}

// Three devices, each doing anything at any time, on one folder: they end with the same logins, and what was written last anywhere is what they have.
TEST_F(SyncTest, ManyChangesOnThreeDevices)
{
    QRandomGenerator random(20261230);
    for (int round = 0; round < 4; ++round) {
        const QString path = dir.filePath(QStringLiteral("cloud/%1.kdbx").arg(round));
        std::vector<std::unique_ptr<Device>> all;
        for (int i = 0; i < 3; ++i)
            all.push_back(std::make_unique<Device>(dir.filePath(QStringLiteral("round-%1-%2").arg(round).arg(i))));
        ASSERT_EQ(all[0]->create(path), Problem::None);
        ASSERT_EQ(all[1]->join(path), Problem::None);
        ASSERT_EQ(all[2]->join(path), Problem::None);
        QMap<QString, QString> last; // what was written last of each, by hand
        for (int turn = 0; turn < 60; ++turn) {
            Device &one = *all[size_t(random.bounded(3))];
            const QByteArray site = "https://s" + QByteArray::number(random.bounded(6)) + ".example";
            const QString key = QString::fromLatin1(site) + s(" ana");
            switch (random.bounded(5)) {
            case 0:
            case 1: {
                const QByteArray secret = "v" + QByteArray::number(turn);
                one.login(site.constData(), "ana", secret.constData());
                last.insert(key, QString::fromLatin1(secret));
                break;
            }
            case 2: {
                one.tick();
                for (auto it = one.vault.kept.begin(); it != one.vault.kept.end(); ++it) {
                    if (it->item.attributes.value(s("site")) == QString::fromLatin1(site)) {
                        one.vault.kept.erase(it);
                        break;
                    }
                }
                break;
            }
            default:
                EXPECT_EQ(one.go().problem, Problem::None);
            }
        }
        for (int i = 0; i < 6; ++i)
            EXPECT_EQ(all[size_t(i % 3)]->go().problem, Problem::None);
        EXPECT_EQ(all[0]->logins(), all[1]->logins());
        EXPECT_EQ(all[1]->logins(), all[2]->logins());
        const QMap<QString, QString> end = all[0]->logins();
        for (auto it = end.cbegin(); it != end.cend(); ++it)
            EXPECT_EQ(it.value(), last.value(it.key())) << qPrintable(it.key());
        // Quiet now: nobody writes for nothing.
        const QByteArray quiet = bytes(path);
        for (const auto &one : all)
            one->go();
        EXPECT_EQ(bytes(path), quiet);
    }
}
