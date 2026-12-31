// The Vault through libsecret, against the gnome-keyring of tests/integration/passwords_vault.sh: a throwaway one on a private bus, in which that script put,
// with secret-tool as Sanaga does, two logins and secrets that are not to be listed. Skipped anywhere else: never a person's own Vault.
#include "fakevault.h"
#include "secretvault.h"
#include "sync.h"
#include "vaulttext.h"

#include <QCoreApplication>
#include <QDateTime>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QHash>
#include <QTemporaryDir>

#include <functional>
#include <gtest/gtest.h>
#include <optional>

using namespace passwords;
using Result = Vault::Result;

namespace {
void waitFor(const std::function<bool()> &done)
{
    QElapsedTimer clock;
    clock.start();
    while (!done() && clock.elapsed() < 10000)
        QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
    ASSERT_TRUE(done());
}
void wait(const bool &done)
{
    waitFor([&done] { return done; });
}
} // namespace

class RealVault : public testing::Test
{
protected:
    void SetUp() override
    {
        if (qgetenv("GF_TEST_KEYRING") != "1")
            GTEST_SKIP() << "run by tests/integration/passwords_vault.sh";
    }
    QList<Entry> list(bool *locked = nullptr, const QList<Attributes> &what = searches())
    {
        QList<Entry> out;
        bool done = false;
        vault.list(what, [&](Result result, const Vault::Contents &contents) {
            EXPECT_EQ(result, Result::Ok);
            for (const Item &item : contents.items) {
                Entry entry;
                if (entryOf(item, &entry))
                    out.append(entry);
            }
            if (locked)
                *locked = contents.locked;
            done = true;
        });
        wait(done);
        return out;
    }
    // The four that Sanaga writes: gnome-keyring adds the name of its own kind (xdg:schema) to an item it writes again.
    static Attributes four(Attributes attributes)
    {
        attributes.remove(s("xdg:schema"));
        return attributes;
    }
    Entry find(const char *site, const char *user)
    {
        for (const Entry &entry : list()) {
            if (entry.site == s(site) && entry.user == s(user))
                return entry;
        }
        return {};
    }
    template <typename Call>
    Result run(Call call)
    {
        bool done = false;
        Result out = Result::Failed;
        call([&](Result result) {
            out = result;
            done = true;
        });
        wait(done);
        return out;
    }
    QByteArray secret(const QString &id, Result expected = Result::Ok)
    {
        bool done = false;
        QByteArray out;
        vault.secret(id, [&](Result result, const QByteArray &secret) {
            EXPECT_EQ(result, expected);
            out = secret;
            done = true;
        });
        wait(done);
        return out;
    }

    SecretVault vault;
};

TEST_F(RealVault, ListsReadsChangesAddsAndRemoves)
{
    bool locked = true;
    QStringList sites;
    for (const Entry &entry : list(&locked)) {
        sites.append(entry.kind + QLatin1Char(' ') + entry.site + QLatin1Char(' ') + entry.user + QLatin1Char(' ') + entry.profile);
        EXPECT_GT(entry.changed, 1700000000);
        EXPECT_GT(entry.made, 1700000000);
    }
    sites.sort();
    EXPECT_FALSE(locked);
    EXPECT_EQ(sites, (QStringList{s("login https://example.com ana "), s("login https://example.com ana work"), s("network smb://nas.local ana ")}));

    const Entry before = find("https://example.com", "ana");
    EXPECT_TRUE((QList<QByteArray>{"main-secret ☀", "work-secret"}).contains(secret(before.id)));

    // The password alone: the same item, the same attributes.
    EXPECT_EQ(run([&](auto done) { vault.setSecret(before.id, "changed ☀", done); }), Result::Ok);
    const Entry after = find("https://example.com", "ana");
    EXPECT_EQ(after.id, before.id);
    EXPECT_EQ(four(after.attributes), four(before.attributes));
    EXPECT_EQ(four(after.attributes).size(), 4);
    EXPECT_EQ(secret(before.id), QByteArray("changed ☀"));
    EXPECT_EQ(after.made, before.made);
    // As a browser saves it, by its attributes: still the item that was made then.
    EXPECT_EQ(run([&](auto done) { vault.add(loginLabel(before.attributes), before.attributes, "changed ☀", done); }), Result::Ok);
    bool looked = false;
    loginsNow(&vault, before.profile, before.site, before.user, [&](Result result, const QList<Entry> &found) {
        EXPECT_EQ(result, Result::Ok);
        ASSERT_EQ(found.size(), 1);
        EXPECT_EQ(found.at(0).id, before.id);
        EXPECT_EQ(found.at(0).made, before.made);
        EXPECT_GE(found.at(0).changed, after.changed);
        looked = true;
    });
    wait(looked);

    // One that is added is found by the script as Sanaga looks for it.
    const Attributes added = loginAttributes(s("https://added.example"), s("-bob"));
    EXPECT_EQ(run([&](auto done) { vault.add(loginLabel(added), added, "added secret", done); }), Result::Ok);
    const Entry made = find("https://added.example", "-bob");
    EXPECT_EQ(secret(made.id), QByteArray("added secret"));
    // Renamed as the app does it: every attribute there is, the user apart.
    Attributes renamed = made.attributes;
    renamed.insert(s("user"), s("bob"));
    EXPECT_EQ(run([&](auto done) { vault.add(loginLabel(renamed), renamed, "added secret", done); }), Result::Ok);
    EXPECT_EQ(run([&](auto done) { vault.remove(made.id, done); }), Result::Ok);
    EXPECT_TRUE(find("https://added.example", "-bob").id.isEmpty());
    EXPECT_EQ(four(find("https://added.example", "bob").attributes), four(renamed));
}

// The key of a one-time code, beside the login that it is of (ADR-0125): neither is found, read or written over with the other's names.
TEST_F(RealVault, ACodeIsAnItemOfItsOwn)
{
    const auto logins = [this] {
        QStringList out;
        for (const Entry &entry : list())
            out.append(entry.id + QLatin1Char(' ') + entry.kind);
        out.sort();
        return out;
    };
    const QStringList before = logins();
    const QByteArray password = secret(find("https://example.com", "ana").id);
    const Attributes of = codeAttributes(QString(), s("https://example.com"), s("ana")), alone = codeAttributes(s("Forge"), s("ana@example.org"));
    const QByteArray key = "otpauth://totp/?secret=GEZDGNBVGY3TQOJQ", other = "otpauth://totp/Forge:ana?secret=JBSWY3DPEHPK3PXP&issuer=Forge";
    EXPECT_EQ(run([&](auto done) { vault.add(codeLabel(of), of, key, done); }), Result::Ok);
    EXPECT_EQ(run([&](auto done) { vault.add(codeLabel(alone), alone, other, done); }), Result::Ok);
    EXPECT_EQ(logins(), before);
    EXPECT_EQ(secret(find("https://example.com", "ana").id), password);
    // (what the window looks for before it adds one)
    EXPECT_EQ(list(nullptr, {of}).size(), 1);
    EXPECT_EQ(list(nullptr, {codeAttributes(s("work"), s("https://example.com"), s("ana"))}).size(), 0);
    QHash<QString, Entry> codes;
    for (const Entry &entry : list(nullptr, {codeSearch()})) {
        EXPECT_EQ(entry.kind, s("code"));
        codes.insert(entry.issuer, entry);
    }
    ASSERT_EQ(codes.size(), 2);
    EXPECT_EQ(codes.value(QString()).site, s("https://example.com"));
    EXPECT_EQ(codes.value(QString()).attributes, of);
    EXPECT_EQ(secret(codes.value(QString()).id), key);
    EXPECT_EQ(codes.value(s("Forge")).user, s("ana@example.org"));
    EXPECT_EQ(secret(codes.value(s("Forge")).id), other);
    EXPECT_EQ(run([&](auto done) { vault.remove(codes.value(s("Forge")).id, done); }), Result::Ok);
    EXPECT_EQ(list(nullptr, {codeSearch()}).size(), 1);
    EXPECT_EQ(logins(), before);
}

// After several sessions too, and never of one that it keeps.
TEST(VaultText, WhatItMakesOfASecret)
{
    using namespace grassfield::apps;
    const auto makes = [](const char *secret, const char *now) { return madeByText(QByteArray(secret), QByteArray(now)); };
    EXPECT_TRUE(makes(R"(a\\sb)", R"(a\sb)") && makes(R"(a\\sb)", R"(a\sb)") && makes(R"(a\\sb)", "a b"));
    EXPECT_TRUE(makes("  two", "two") && makes(R"(a\nb)", "a\nb") && makes(R"(a\qb)", "") && makes(R"(a\)", "") && makes("  ", ""));
    EXPECT_FALSE(makes("same", "same") || makes("same", "") || makes(" a", " a") || makes(R"(a\sb)", "ab") || makes("", ""));
}

// What the other apps write there (apps/vaulttext.h): the signs that a Vault without a password would read as something else are not in it.
TEST(VaultText, NothingInItIsReadAsAnythingElse)
{
    using namespace grassfield::apps;
    for (const QByteArray &secret : {QByteArray("two\nlines"), QByteArray("{\"password\":\"a\\\"b\"}"), QByteArray(" before"), QByteArray("tab\t"), QByteArray("line\r"), QByteArray("base64url:YQ"), QByteArray("\\")}) {
        const QByteArray text = toVault(secret);
        EXPECT_TRUE(text.startsWith("base64url:")) << secret.constData();
        EXPECT_FALSE(text.contains('\n') || text.contains('\\') || text.contains('\r'));
        EXPECT_EQ(fromVault(text), secret);
    }
    for (const QByteArray &secret : {QByteArray(), QByteArray("{\"key\":\"0f\"}"), QByteArray("abcd efgh"), QByteArray("after "), QByteArray("été ☀")}) {
        EXPECT_EQ(toVault(secret), secret);
        EXPECT_EQ(fromVault(secret), secret);
    }
}

TEST(VaultText, ItsFilesSayWhetherTheVaultHasAPassword)
{
    using namespace grassfield::apps;
    QTemporaryDir folder;
    const QByteArray before = qgetenv("XDG_DATA_HOME");
    qputenv("XDG_DATA_HOME", QFile::encodeName(folder.path()));
    ASSERT_TRUE(QDir(folder.path()).mkdir(s("keyrings")));
    const auto write = [&](const char *name, const QByteArray &text) {
        QFile file(folder.filePath(s("keyrings/") + QLatin1String(name)));
        ASSERT_TRUE(file.open(QIODevice::WriteOnly));
        file.write(text);
    };
    EXPECT_FALSE(vaultIsText()) << "none yet";
    write("login.keyring", "# a word\n\n[keyring]\n");
    EXPECT_TRUE(vaultIsText());
    write("default", "\n");
    EXPECT_TRUE(vaultIsText());
    write("default", "Default_keyring\n");
    EXPECT_FALSE(vaultIsText()) << "its file is not there";
    write("Default_keyring.keyring", QByteArray("GnomeKeyring\n\r\0\n", 16));
    EXPECT_FALSE(vaultIsText());
    write("Default_keyring.keyring", "[keyring]\ndisplay-name=a\n");
    EXPECT_TRUE(vaultIsText());
    write("default", "../keyrings/login");
    EXPECT_FALSE(vaultIsText());
    // An item says which one it is in.
    EXPECT_EQ(keyringOf(s("/org/freedesktop/secrets/collection/Default_5fkeyring/12")), s("Default_keyring"));
    EXPECT_EQ(keyringOf(s("/org/freedesktop/secrets/collection/_c3_a9t_c3_a9/1")), s("été"));
    EXPECT_EQ(keyringOf(s("/org/kde/wallet/1")), QString());
    EXPECT_TRUE(keyringIsText(s("Default_keyring")) && keyringIsText(s("login")));
    EXPECT_FALSE(keyringIsText(s("other")) || keyringIsText(s("../keyrings/login")) || keyringIsText(QString()));
    before.isNull() ? qunsetenv("XDG_DATA_HOME") : qputenv("XDG_DATA_HOME", before);
}

TEST_F(RealVault, OneWithAPasswordIsNoTextFile)
{
    EXPECT_FALSE(vault.plain());
}

TEST_F(RealVault, OneWithoutAPasswordIsATextFile)
{
    EXPECT_TRUE(vault.plain());
}

// What the tests of the synchronisation take for the next session (fakevault.h) is what gnome-keyring does. Each item says in an attribute what it was.
TEST_F(RealVault, WhatATextFileMakesOfASecret)
{
    int changed = 0, seen = 0;
    bool done = false;
    QList<Item> items;
    vault.list({{{s("kind"), s("after")}}}, [&](Result result, const Vault::Contents &contents) {
        EXPECT_EQ(result, Result::Ok);
        items = contents.items;
        done = true;
    });
    wait(done);
    for (const Item &item : std::as_const(items)) {
        const QByteArray before = QByteArray::fromHex(item.attributes.value(s("was")).toLatin1()), now = secret(item.id);
        EXPECT_EQ(now, grassfield::apps::readByText(before)) << before.constData();
        EXPECT_EQ(now == before, grassfield::apps::keptByText(before)) << before.constData();
        EXPECT_TRUE(now == before || grassfield::apps::madeByText(before, now)) << before.constData();
        changed += now != before, ++seen;
    }
    EXPECT_EQ(seen, 16);
    EXPECT_EQ(changed, 14);
}

TEST_F(RealVault, OneOfItsKeyringsHasNoPassword)
{
    EXPECT_FALSE(grassfield::apps::vaultIsText());
    bool done = false;
    qsizetype items = 0;
    vault.list(searches(), [&](Result, const Vault::Contents &contents) {
        items = contents.items.size();
        done = true;
    });
    wait(done);
    EXPECT_EQ(items, 1);
    EXPECT_TRUE(vault.plain());

    // A synchronisation, which asks for the password of its file, in the other keyring, before it looks at the logins: what that file would change stays out of it.
    QTemporaryDir folder;
    FakeVault other;
    other.last = int(QDateTime::currentSecsSinceEpoch()) - 1;
    other.keep(loginAttributes(s("https://example.com"), s("ana")), R"(C:\new)");
    Sync there(&other, folder.filePath(s("there"))), here(&vault, folder.filePath(s("here")));
    there.kdf.memory = 16 * 1024, there.kdf.passes = 1, there.kdf.lanes = 1;
    std::optional<Sync::Problem> made, joined;
    done = false;
    vault.unlock([&](Result) { done = true; }); // (it has no password: nothing is asked)
    wait(done);
    there.create(folder.filePath(s("Passwords.kdbx")), "a phrase", [&](Sync::Problem problem) { made = problem; });
    waitFor([&] { return made.has_value() && !there.running(); });
    here.join(folder.filePath(s("Passwords.kdbx")), "a phrase", [&](Sync::Problem problem) { joined = problem; });
    waitFor([&] { return joined.has_value() && !here.running(); });
    ASSERT_EQ(joined, Sync::Problem::None);
    EXPECT_EQ(here.unfit(), 1);
    EXPECT_EQ(secret(find("https://example.com", "ana").id), "older");
}

TEST_F(RealVault, ALockedVaultGivesNothing)
{
    bool locked = false;
    list(&locked);
    EXPECT_TRUE(locked);
}

TEST_F(RealVault, NoServiceIsAnAnswer)
{
    EXPECT_EQ(run([&](auto done) { vault.list(searches(), [done](Result result, const Vault::Contents &) { done(result); }); }), Result::Absent);
    EXPECT_EQ(run([&](auto done) { vault.unlock(done); }), Result::Absent);
}
