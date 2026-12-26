// Unit tests of apps/settings/src/accounts.h (Settings > Users, owner decision Q-59, ADR-0077): the logic over a FAKE
// AccountsService and a fake logind (a canned bus, no bus at all: nothing here can reach the machine's accounts), the guards
// (the last administrator, the account in use, a signed-in account, invalid names), the polkit refusal paths (a change refused
// or cancelled leaves nothing half made), and the picture's private copy on real files in a scratch folder. What is asserted
// is the state the page shows and exactly which calls each action makes, with which arguments, and which it must never make.
#include <gtest/gtest.h>

#include <QDBusObjectPath>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QImage>
#include <QImageReader>
#include <QJsonArray>
#include <QJsonDocument>
#include <QMap>
#include <QTemporaryDir>

#include <crypt.h>
#include <sys/stat.h>
#include <unistd.h>

#include "accounts.h"

using namespace grassfield::settings;

namespace
{
struct Call {
    QString service, path, iface, member;
    QVariantList args;
};

struct User {
    quint64 uid = 0;
    QString name;
    QString fullName;
    int type = 0;
    bool system = false;
    QString icon;
    QString hash;
};

const QString kDenied = QStringLiteral("org.freedesktop.Accounts.Error.PermissionDenied: Not authorized");

// AccountsService and logind as a table: the users, who is signed in, and the members polkit refuses (the dialog cancelled or
// the password refused: AccountsService answers PermissionDenied and changes nothing).
class FakeAccounts : public BusCaller
{
public:
    QMap<QString, User> users; // object path -> user
    QList<quint64> signedIn;
    bool logind = true;
    bool running = true;
    QStringList refused;
    QList<Call> calls;
    quint64 nextUid = 1003;

    FakeAccounts()
    {
        add({1000, QStringLiteral("ada"), QStringLiteral("Ada Moss"), 1, false, QStringLiteral("/var/lib/AccountsService/icons/ada"), {}});
        add({1001, QStringLiteral("ben"), QStringLiteral("Ben Heath"), 0, false, QStringLiteral("/home/ben/.face"), {}});
        add({1002, QStringLiteral("cal"), QString(), 0, false, {}, {}});
        add({0, QStringLiteral("root"), QStringLiteral("root"), 1, true, {}, {}});
        add({977, QStringLiteral("gdm"), QString(), 0, true, {}, {}});
        signedIn = {1000};
    }

    void add(const User &u) { users.insert(QStringLiteral("/org/freedesktop/Accounts/User%1").arg(u.uid), u); }

    QStringList members() const
    {
        QStringList out;
        for (const Call &c : calls)
            out << c.member;
        return out;
    }
    bool called(const QString &member) const { return members().contains(member); }
    Call last(const QString &member) const
    {
        for (int i = calls.size() - 1; i >= 0; --i)
            if (calls.at(i).member == member)
                return calls.at(i);
        return {};
    }
    QString pathOf(const QString &name) const
    {
        for (auto it = users.cbegin(); it != users.cend(); ++it)
            if (it->name == name)
                return it.key();
        return {};
    }

    BusReply call(const QString &service, const QString &path, const QString &iface, const QString &member, const QVariantList &args, int) override
    {
        calls.append({service, path, iface, member, args});
        if (service == QLatin1String("org.freedesktop.login1")) {
            if (!logind)
                return {false, {}, QStringLiteral("org.freedesktop.DBus.Error.ServiceUnknown: no logind")};
            QVariantList rows;
            for (quint64 uid : signedIn)
                rows.append(QVariant(QVariantList{uid, QStringLiteral("x"), QVariant::fromValue(QDBusObjectPath(QStringLiteral("/org/freedesktop/login1/user/_1")))}));
            return {true, {QVariant(rows)}, {}};
        }
        if (!running)
            return {false, {}, QStringLiteral("org.freedesktop.DBus.Error.ServiceUnknown: The name is not activatable")};
        if (refused.contains(member))
            return {false, {}, kDenied};
        if (member == QLatin1String("ListCachedUsers")) {
            QList<QDBusObjectPath> out;
            for (auto it = users.cbegin(); it != users.cend(); ++it)
                out.append(QDBusObjectPath(it.key()));
            return {true, {QVariant::fromValue(out)}, {}};
        }
        if (member == QLatin1String("GetAll") || member == QLatin1String("Get")) {
            if (!users.contains(path))
                return {false, {}, QStringLiteral("org.freedesktop.DBus.Error.UnknownObject: gone")};
            const User u = users.value(path);
            const QVariantMap m{{QStringLiteral("Uid"), u.uid},
                                {QStringLiteral("UserName"), u.name},
                                {QStringLiteral("RealName"), u.fullName},
                                {QStringLiteral("AccountType"), u.type},
                                {QStringLiteral("IconFile"), u.icon},
                                {QStringLiteral("SystemAccount"), u.system},
                                {QStringLiteral("Locked"), u.hash.isEmpty() && u.uid >= 1003},
                                {QStringLiteral("UsesHomed"), false},
                                {QStringLiteral("HomeDirectory"), QStringLiteral("/home/") + u.name}};
            if (member == QLatin1String("Get"))
                return {true, {m.value(args.value(1).toString())}, {}};
            return {true, {m}, {}};
        }
        if (member == QLatin1String("FindUserByName")) {
            const QString p = pathOf(args.value(0).toString());
            if (p.isEmpty())
                return {false, {}, QStringLiteral("org.freedesktop.Accounts.Error.Failed: Failed to look up user with name %1.").arg(args.value(0).toString())};
            return {true, {QVariant::fromValue(QDBusObjectPath(p))}, {}};
        }
        if (member == QLatin1String("CreateUser")) {
            const User u{nextUid++, args.value(0).toString(), args.value(1).toString(), args.value(2).toInt(), false, {}, {}};
            add(u);
            return {true, {QVariant::fromValue(QDBusObjectPath(pathOf(u.name)))}, {}};
        }
        if (member == QLatin1String("DeleteUser")) {
            for (auto it = users.begin(); it != users.end(); ++it)
                if (it->uid == args.value(0).toULongLong()) {
                    users.erase(it);
                    return {true, {}, {}};
                }
            return {false, {}, QStringLiteral("org.freedesktop.Accounts.Error.UserDoesNotExist: no such user")};
        }
        if (!users.contains(path))
            return {false, {}, QStringLiteral("org.freedesktop.DBus.Error.UnknownObject: gone")};
        User &u = users[path];
        if (member == QLatin1String("SetPassword"))
            u.hash = args.value(0).toString();
        else if (member == QLatin1String("SetAccountType"))
            u.type = args.value(0).toInt();
        else if (member == QLatin1String("SetRealName"))
            u.fullName = args.value(0).toString();
        else if (member == QLatin1String("SetIconFile"))
            u.icon = QStringLiteral("/var/lib/AccountsService/icons/") + u.name;
        else
            return {false, {}, QStringLiteral("org.freedesktop.DBus.Error.UnknownMethod: ") + member};
        return {true, {}, {}};
    }
};

// The machine's side, canned: Ada (1000) runs Settings; "root" and "wheel" exist; the hash is visible as such.
struct Host {
    QStringList taken{QStringLiteral("root"), QStringLiteral("wheel"), QStringLiteral("ada"), QStringLiteral("ben"), QStringLiteral("cal")};
    QStringList prepared;
    QString pictureProblem;
    QStringList existing; // paths that exist before (a home folder kept from an earlier removal)
    QString copy = QStringLiteral("/run/user/1000/gf-account-picture-test.png");
    AccountsHost make()
    {
        AccountsHost h;
        h.selfUid = 1000;
        h.nameTaken = [this](const QString &n) { return taken.contains(n); };
        h.passwordProblem = [](const QString &pw, const QString &, QString *detail) {
            if (pw.size() >= 8)
                return QString();
            *detail = QStringLiteral("The password is shorter than 8 characters");
            return QStringLiteral("the password is too easy to guess");
        };
        h.hash = [](const QString &pw) { return QStringLiteral("$y$hash-of-") + QString::number(pw.size()); };
        h.preparePicture = [this](const QString &source, QString *out) {
            prepared << source;
            if (!pictureProblem.isEmpty())
                return pictureProblem;
            *out = copy;
            return QString();
        };
        h.pictureOk = [](const QString &p) { return p == QLatin1String("/var/lib/AccountsService/icons/ada"); };
        h.pathExists = [this](const QString &p) { return existing.contains(p); };
        return h;
    }
};

QJsonObject state(FakeAccounts &bus)
{
    const StateResult r = accountsState(bus, 1000, [](const QString &p) { return p == QLatin1String("/var/lib/AccountsService/icons/ada"); });
    EXPECT_TRUE(r.ok) << r.error.toStdString();
    return r.json;
}

QJsonObject account(const QJsonObject &s, const QString &name)
{
    for (const QJsonValue &v : s.value(QStringLiteral("accounts")).toArray())
        if (v.toObject().value(QStringLiteral("name")).toString() == name)
            return v.toObject();
    return {};
}

QVariantMap op(std::initializer_list<std::pair<const QString, QVariant>> fields)
{
    return QVariantMap(fields);
}

bool anyArgContains(const FakeAccounts &bus, const QString &needle)
{
    for (const Call &c : bus.calls)
        for (const QVariant &a : c.args)
            if (a.toString().contains(needle))
                return true;
    return false;
}

const QString kMutating[] = {QStringLiteral("CreateUser"), QStringLiteral("DeleteUser"), QStringLiteral("SetPassword"), QStringLiteral("SetAccountType"),
                             QStringLiteral("SetRealName"), QStringLiteral("SetIconFile")};
} // namespace

// ---- The state the page shows.

TEST(Accounts, StateListsPersonAccountsOnly)
{
    FakeAccounts bus;
    const QJsonObject s = state(bus);
    const QJsonArray list = s.value(QStringLiteral("accounts")).toArray();
    ASSERT_EQ(list.size(), 3) << "root (uid 0) and the system account gdm are left out";
    EXPECT_EQ(s.value(QStringLiteral("self")).toInt(), 1000);
    EXPECT_EQ(s.value(QStringLiteral("admins")).toInt(), 1);
    EXPECT_TRUE(s.value(QStringLiteral("signedInKnown")).toBool());
    const QJsonObject ada = account(s, QStringLiteral("ada"));
    EXPECT_EQ(ada.value(QStringLiteral("uid")).toInt(), 1000);
    EXPECT_EQ(ada.value(QStringLiteral("fullName")).toString(), QStringLiteral("Ada Moss"));
    EXPECT_TRUE(ada.value(QStringLiteral("admin")).toBool());
    EXPECT_TRUE(ada.value(QStringLiteral("self")).toBool());
    EXPECT_TRUE(ada.value(QStringLiteral("signedIn")).toBool());
    EXPECT_EQ(ada.value(QStringLiteral("picture")).toString(), QStringLiteral("/var/lib/AccountsService/icons/ada"));
    const QJsonObject ben = account(s, QStringLiteral("ben"));
    EXPECT_FALSE(ben.value(QStringLiteral("admin")).toBool());
    EXPECT_FALSE(ben.value(QStringLiteral("self")).toBool());
    EXPECT_EQ(ben.value(QStringLiteral("picture")).toString(), QString()) << "a picture in the account's own files is never shown";
    EXPECT_EQ(account(s, QStringLiteral("cal")).value(QStringLiteral("fullName")).toString(), QString());
}

TEST(Accounts, StateWithoutLogindOrService)
{
    FakeAccounts bus;
    bus.logind = false;
    const QJsonObject s = state(bus);
    EXPECT_FALSE(s.value(QStringLiteral("signedInKnown")).toBool());
    EXPECT_EQ(removalProblem(s, 1001), QStringLiteral("whether that person is logged in cannot be read"));

    FakeAccounts none;
    none.running = false;
    const StateResult r = accountsState(none, 1000, {});
    EXPECT_FALSE(r.ok);
    EXPECT_EQ(r.error, QStringLiteral("the service is not running"));
}

TEST(Accounts, StatePictureOnlyFromAccountsService)
{
    FakeAccounts bus;
    bus.users[bus.pathOf(QStringLiteral("ben"))].icon = QStringLiteral("/var/lib/AccountsService/icons/ada"); // someone else's
    const StateResult r = accountsState(bus, 1000, [](const QString &) { return true; });
    EXPECT_EQ(account(r.json, QStringLiteral("ben")).value(QStringLiteral("picture")).toString(), QString());
    const StateResult refused = accountsState(bus, 1000, [](const QString &) { return false; });
    EXPECT_EQ(account(refused.json, QStringLiteral("ada")).value(QStringLiteral("picture")).toString(), QString()) << "not a regular file: initials";
}

// ---- The guards.

TEST(Accounts, Guards)
{
    FakeAccounts bus;
    QJsonObject s = state(bus);
    EXPECT_EQ(removalProblem(s, 1000), QStringLiteral("it is the account you are using"));
    EXPECT_EQ(removalProblem(s, 1001), QString());
    EXPECT_EQ(removalProblem(s, 4242), QStringLiteral("that account is not on this computer"));
    EXPECT_EQ(removalProblem(s, 977), QStringLiteral("that account is not on this computer")) << "a system account is never listed";
    EXPECT_EQ(demotionProblem(s, 1000), QStringLiteral("it is the only administrator account"));
    EXPECT_EQ(demotionProblem(s, 1001), QString());
    bus.signedIn = {1000, 1001};
    s = state(bus);
    EXPECT_EQ(removalProblem(s, 1001), QStringLiteral("that person is logged in"));
    // Ben is the only administrator and Ada (in use) is not: Ben still cannot be removed or demoted.
    bus.signedIn = {1000};
    bus.users[bus.pathOf(QStringLiteral("ada"))].type = 0;
    bus.users[bus.pathOf(QStringLiteral("ben"))].type = 1;
    s = state(bus);
    EXPECT_EQ(removalProblem(s, 1001), QStringLiteral("it is the only administrator account"));
    EXPECT_EQ(demotionProblem(s, 1001), QStringLiteral("it is the only administrator account"));
    // Two administrators: either may lose the right.
    bus.users[bus.pathOf(QStringLiteral("ada"))].type = 1;
    s = state(bus);
    EXPECT_EQ(demotionProblem(s, 1000), QString());
    EXPECT_EQ(demotionProblem(s, 1001), QString());
}

// ---- What a well-formed action is.

TEST(Accounts, LoginNames)
{
    for (const char *good : {"ada", "_svc", "a", "a-b_c9", "abcdefghijklmnopqrstuvwxyz012345"})
        EXPECT_TRUE(isLoginName(QString::fromUtf8(good))) << good;
    for (const char *bad : {"", "Ada", "1ada", "-ada", "a b", "a.b", "ada$", "élise", "abcdefghijklmnopqrstuvwxyz0123456", "../x", "a\n"})
        EXPECT_FALSE(isLoginName(QString::fromUtf8(bad))) << bad;
}

TEST(Accounts, ValidActions)
{
    const QVariantMap create = op({{QStringLiteral("op"), QStringLiteral("account.create")}, {QStringLiteral("name"), QStringLiteral("dana")},
                                   {QStringLiteral("fullName"), QStringLiteral("Dana Glen")}, {QStringLiteral("password"), QStringLiteral("long enough")},
                                   {QStringLiteral("admin"), false}});
    EXPECT_TRUE(validAccountAction(create));
    QVariantMap extra = create;
    extra.insert(QStringLiteral("home"), QStringLiteral("/etc"));
    EXPECT_FALSE(validAccountAction(extra)) << "nothing else may ride along";
    for (const QString &bad : {QStringLiteral("Dana"), QStringLiteral("root dir"), QStringLiteral("9lives"), QString()}) {
        QVariantMap m = create;
        m[QStringLiteral("name")] = bad;
        EXPECT_FALSE(validAccountAction(m)) << bad.toStdString();
    }
    for (const QString &bad : {QStringLiteral("Glen, Dana"), QStringLiteral("a:b"), QStringLiteral("tab\there"), QStringLiteral("  "), QString(129, QLatin1Char('x'))}) {
        QVariantMap m = create;
        m[QStringLiteral("fullName")] = bad;
        EXPECT_FALSE(validAccountAction(m)) << bad.toStdString();
    }
    QVariantMap noPassword = create;
    noPassword[QStringLiteral("password")] = QString();
    EXPECT_FALSE(validAccountAction(noPassword));
    QVariantMap newline = create;
    newline[QStringLiteral("password")] = QStringLiteral("two\nlines");
    EXPECT_FALSE(validAccountAction(newline));
    QVariantMap notBool = create;
    notBool[QStringLiteral("admin")] = 1;
    EXPECT_FALSE(validAccountAction(notBool));

    const auto del = [](const QVariant &uid) {
        return op({{QStringLiteral("op"), QStringLiteral("account.delete")}, {QStringLiteral("uid"), uid}, {QStringLiteral("keepHome"), true}});
    };
    EXPECT_TRUE(validAccountAction(del(1001)));
    EXPECT_TRUE(validAccountAction(del(1001.0))) << "QML numbers come as doubles";
    EXPECT_FALSE(validAccountAction(del(0))) << "never root";
    EXPECT_FALSE(validAccountAction(del(1001.5)));
    EXPECT_FALSE(validAccountAction(del(QStringLiteral("1001"))));
    EXPECT_FALSE(validAccountAction(del(-3)));
    EXPECT_FALSE(validAccountAction(op({{QStringLiteral("op"), QStringLiteral("account.setPicture")}, {QStringLiteral("uid"), 1001},
                                        {QStringLiteral("file"), QStringLiteral("relative.png")}})));
    EXPECT_TRUE(validAccountAction(op({{QStringLiteral("op"), QStringLiteral("account.setPicture")}, {QStringLiteral("uid"), 1001},
                                       {QStringLiteral("file"), QStringLiteral("/home/ada/me.png")}})));
    EXPECT_FALSE(validAccountAction(op({{QStringLiteral("op"), QStringLiteral("account.setShell")}, {QStringLiteral("uid"), 1001}})));
    // systembus.h's door knows them, and asks for the latch of a privileged action.
    EXPECT_TRUE(validAction(create));
    EXPECT_TRUE(privilegedAction(create));
    EXPECT_FALSE(sessionAction(create));
}

// A1-07: the new account starts in the language of whoever makes it, kept by AccountsService; without it the account is made all the
// same, and nothing but a locale's name goes there.
TEST(Accounts, CreateKeepsTheNewAccountsLanguage)
{
    const auto create = [](const QVariant &language) {
        return op({{QStringLiteral("op"), QStringLiteral("account.create")}, {QStringLiteral("name"), QStringLiteral("dana")}, {QStringLiteral("fullName"), QStringLiteral("Dana Glen")},
                   {QStringLiteral("password"), QStringLiteral("correct horse")}, {QStringLiteral("admin"), false}, {QStringLiteral("language"), language}});
    };
    FakeAccounts bus;
    Host host;
    EXPECT_EQ(runAccountAction(bus, create(QStringLiteral("fr_FR.UTF-8")), host.make()), QString());
    const Call set = bus.last(QStringLiteral("SetLanguage"));
    EXPECT_EQ(set.path, bus.pathOf(QStringLiteral("dana")));
    EXPECT_EQ(set.args, QVariantList{QStringLiteral("fr_FR.UTF-8")});
    FakeAccounts plain;
    EXPECT_EQ(runAccountAction(plain, create(QString()), host.make()), QString());
    EXPECT_FALSE(plain.called(QStringLiteral("SetLanguage")));
    for (const QVariant &bad : {QVariant(QStringLiteral("fr")), QVariant(QStringLiteral("fr_FR.UTF-8; id")), QVariant(QStringLiteral("../../etc")), QVariant(3)})
        EXPECT_FALSE(validAccountAction(create(bad)));
}

TEST(Accounts, InvalidActionSendsNothing)
{
    FakeAccounts bus;
    Host host;
    EXPECT_EQ(runAccountAction(bus, op({{QStringLiteral("op"), QStringLiteral("account.delete")}, {QStringLiteral("uid"), 0}, {QStringLiteral("keepHome"), true}}),
                               host.make()),
              QStringLiteral("invalid request"));
    EXPECT_TRUE(bus.calls.isEmpty());
}

// ---- Creating an account.

TEST(Accounts, CreateMakesTheAccountThenItsPassword)
{
    FakeAccounts bus;
    Host host;
    const QString r = runAccountAction(bus, op({{QStringLiteral("op"), QStringLiteral("account.create")}, {QStringLiteral("name"), QStringLiteral("dana")},
                                                {QStringLiteral("fullName"), QStringLiteral(" Dana Glen ")}, {QStringLiteral("password"), QStringLiteral("correct horse")},
                                                {QStringLiteral("admin"), true}}),
                                       host.make());
    EXPECT_EQ(r, QString());
    const Call create = bus.last(QStringLiteral("CreateUser"));
    EXPECT_EQ(create.args, (QVariantList{QStringLiteral("dana"), QStringLiteral("Dana Glen"), 1}));
    const Call set = bus.last(QStringLiteral("SetPassword"));
    EXPECT_EQ(set.path, bus.pathOf(QStringLiteral("dana")));
    EXPECT_EQ(set.args, (QVariantList{QStringLiteral("$y$hash-of-13"), QString()})) << "the hash only, no hint";
    EXPECT_FALSE(anyArgContains(bus, QStringLiteral("correct horse"))) << "the password itself never goes on the bus";
    EXPECT_FALSE(bus.called(QStringLiteral("DeleteUser")));
    EXPECT_TRUE(account(state(bus), QStringLiteral("dana")).value(QStringLiteral("admin")).toBool());
}

TEST(Accounts, CreateRefusesATakenOrWeakName)
{
    Host host;
    for (const QString &name : {QStringLiteral("root"), QStringLiteral("wheel"), QStringLiteral("ben")}) {
        FakeAccounts bus;
        const QString r = runAccountAction(bus, op({{QStringLiteral("op"), QStringLiteral("account.create")}, {QStringLiteral("name"), name},
                                                    {QStringLiteral("fullName"), QStringLiteral("X")}, {QStringLiteral("password"), QStringLiteral("long enough")},
                                                    {QStringLiteral("admin"), false}}),
                                           host.make());
        EXPECT_EQ(r, QStringLiteral("that name is already used on this computer")) << name.toStdString();
        EXPECT_FALSE(bus.called(QStringLiteral("CreateUser")));
    }
    // Known to AccountsService only (a directory account): refused too.
    FakeAccounts bus;
    bus.add({1500, QStringLiteral("eve"), QStringLiteral("Eve"), 0, false, {}, {}});
    const QString r = runAccountAction(bus, op({{QStringLiteral("op"), QStringLiteral("account.create")}, {QStringLiteral("name"), QStringLiteral("eve")},
                                                {QStringLiteral("fullName"), QStringLiteral("Eve")}, {QStringLiteral("password"), QStringLiteral("long enough")},
                                                {QStringLiteral("admin"), false}}),
                                       host.make());
    EXPECT_EQ(r, QStringLiteral("that name is already used on this computer"));
    EXPECT_FALSE(bus.called(QStringLiteral("CreateUser")));
    // A weak password: the written reason, pwquality's own words behind it (raw), and nothing made.
    FakeAccounts weak;
    const QString w = runAccountAction(weak, op({{QStringLiteral("op"), QStringLiteral("account.create")}, {QStringLiteral("name"), QStringLiteral("dana")},
                                                 {QStringLiteral("fullName"), QStringLiteral("Dana")}, {QStringLiteral("password"), QStringLiteral("short")},
                                                 {QStringLiteral("admin"), false}}),
                                       host.make());
    QString detail;
    EXPECT_EQ(writtenReason(w, &detail), QStringLiteral("the password is too easy to guess"));
    EXPECT_EQ(detail, QStringLiteral("The password is shorter than 8 characters"));
    EXPECT_FALSE(weak.called(QStringLiteral("CreateUser")));
}

TEST(Accounts, CreateRefusedByPolkitMakesNothing)
{
    FakeAccounts bus;
    bus.refused = {QStringLiteral("CreateUser")};
    Host host;
    const QString r = runAccountAction(bus, op({{QStringLiteral("op"), QStringLiteral("account.create")}, {QStringLiteral("name"), QStringLiteral("dana")},
                                                {QStringLiteral("fullName"), QStringLiteral("Dana")}, {QStringLiteral("password"), QStringLiteral("long enough")},
                                                {QStringLiteral("admin"), false}}),
                                       host.make());
    EXPECT_EQ(r, QStringLiteral("not allowed: the system refused the request"));
    EXPECT_FALSE(bus.called(QStringLiteral("SetPassword")));
    EXPECT_FALSE(bus.called(QStringLiteral("DeleteUser")));
    EXPECT_EQ(state(bus).value(QStringLiteral("accounts")).toArray().size(), 3);
}

TEST(Accounts, CreateWhosePasswordIsRefusedIsUndone)
{
    FakeAccounts bus;
    bus.refused = {QStringLiteral("SetPassword")};
    Host host;
    const QString r = runAccountAction(bus, op({{QStringLiteral("op"), QStringLiteral("account.create")}, {QStringLiteral("name"), QStringLiteral("dana")},
                                                {QStringLiteral("fullName"), QStringLiteral("Dana")}, {QStringLiteral("password"), QStringLiteral("long enough")},
                                                {QStringLiteral("admin"), false}}),
                                       host.make());
    EXPECT_EQ(r, QStringLiteral("its password could not be set, so the new account was removed again: not allowed: the system refused the request"));
    const Call del = bus.last(QStringLiteral("DeleteUser"));
    EXPECT_EQ(del.args, (QVariantList{qint64(1003), true})) << "the new account and its new home folder";
    EXPECT_TRUE(account(state(bus), QStringLiteral("dana")).isEmpty()) << "nothing half made";

    // The removal refused as well: said plainly, with the account's name.
    FakeAccounts stuck;
    stuck.refused = {QStringLiteral("SetPassword"), QStringLiteral("DeleteUser")};
    const QString s = runAccountAction(stuck, op({{QStringLiteral("op"), QStringLiteral("account.create")}, {QStringLiteral("name"), QStringLiteral("dana")},
                                                  {QStringLiteral("fullName"), QStringLiteral("Dana")}, {QStringLiteral("password"), QStringLiteral("long enough")},
                                                  {QStringLiteral("admin"), false}}),
                                         host.make());
    EXPECT_TRUE(s.contains(QStringLiteral("“dana”"))) << s.toStdString();
    EXPECT_TRUE(s.contains(QStringLiteral("could not be removed again"))) << s.toStdString();
}

TEST(Accounts, RollbackKeepsAHomeFolderThatWasThere)
{
    // A home folder kept from an earlier removal: useradd reuses it, and the rollback must not erase it (review, LOW-5).
    FakeAccounts bus;
    bus.refused = {QStringLiteral("SetPassword")};
    Host host;
    host.existing = {QStringLiteral("/home/dana")};
    const QString r = runAccountAction(bus, op({{QStringLiteral("op"), QStringLiteral("account.create")}, {QStringLiteral("name"), QStringLiteral("dana")},
                                                {QStringLiteral("fullName"), QStringLiteral("Dana")}, {QStringLiteral("password"), QStringLiteral("long enough")},
                                                {QStringLiteral("admin"), false}}),
                                       host.make());
    EXPECT_TRUE(r.startsWith(QStringLiteral("its password could not be set, so the new account was removed again"))) << r.toStdString();
    EXPECT_EQ(bus.last(QStringLiteral("DeleteUser")).args, (QVariantList{qint64(1003), false})) << "the account goes, the folder that was there stays";
    // A new folder (none there before) goes with the account.
    FakeAccounts fresh;
    fresh.refused = {QStringLiteral("SetPassword")};
    Host clean;
    runAccountAction(fresh, op({{QStringLiteral("op"), QStringLiteral("account.create")}, {QStringLiteral("name"), QStringLiteral("dana")},
                                {QStringLiteral("fullName"), QStringLiteral("Dana")}, {QStringLiteral("password"), QStringLiteral("long enough")},
                                {QStringLiteral("admin"), false}}),
                     clean.make());
    EXPECT_EQ(fresh.last(QStringLiteral("DeleteUser")).args, (QVariantList{qint64(1003), true}));
}

TEST(Accounts, BidiControlsNeverInAName)
{
    // A name never reorders the list around it (review, INFO-6): refused when typed, removed when read.
    const ushort controls[] = {0x061C, 0x200E, 0x200F, 0x202A, 0x202B, 0x202C, 0x202D, 0x202E, 0x2066, 0x2067, 0x2068, 0x2069};
    for (const ushort c : controls) {
        const QString name = QStringLiteral("Ada") + QChar(c) + QStringLiteral(" Moss");
        EXPECT_FALSE(isFullName(name)) << std::hex << c;
    }
    EXPECT_TRUE(isFullName(QStringLiteral("Mohammad\u200cReza"))) << "a joiner stays: Persian names need it";
    // Nor does it break the row it is shown in (counter-review, INFO-5): LF, CR, NEL, LS, PS.
    const ushort breaks[] = {0x000A, 0x000D, 0x0085, 0x2028, 0x2029};
    for (const ushort c : breaks)
        EXPECT_FALSE(isFullName(QStringLiteral("Ada") + QChar(c) + QStringLiteral("Moss"))) << std::hex << c;
    FakeAccounts lines;
    lines.users[lines.pathOf(QStringLiteral("cal"))].fullName = QStringLiteral("Cal\u2028Row\u0085an\u2029");
    EXPECT_EQ(account(state(lines), QStringLiteral("cal")).value(QStringLiteral("fullName")).toString(), QStringLiteral("CalRowan"));
    FakeAccounts bus;
    bus.users[bus.pathOf(QStringLiteral("ben"))].fullName = QStringLiteral("Ben \u202etxet\u202c Heath");
    EXPECT_EQ(account(state(bus), QStringLiteral("ben")).value(QStringLiteral("fullName")).toString(), QStringLiteral("Ben txet Heath"));
}

// ---- Removing an account.

TEST(Accounts, DeleteKeepsOrErasesTheHome)
{
    for (const bool keep : {true, false}) {
        FakeAccounts bus;
        Host host;
        const QString r = runAccountAction(bus, op({{QStringLiteral("op"), QStringLiteral("account.delete")}, {QStringLiteral("uid"), 1001.0}, {QStringLiteral("keepHome"), keep}}),
                                           host.make());
        EXPECT_EQ(r, QString());
        EXPECT_EQ(bus.last(QStringLiteral("DeleteUser")).args, (QVariantList{qint64(1001), !keep})) << "removeFiles is the opposite of keepHome";
        EXPECT_TRUE(account(state(bus), QStringLiteral("ben")).isEmpty());
    }
}

TEST(Accounts, DeleteGuards)
{
    Host host;
    const auto del = [&](FakeAccounts &bus, quint64 uid) {
        return runAccountAction(bus, op({{QStringLiteral("op"), QStringLiteral("account.delete")}, {QStringLiteral("uid"), uid}, {QStringLiteral("keepHome"), false}}),
                                host.make());
    };
    FakeAccounts self;
    EXPECT_EQ(del(self, 1000), QStringLiteral("it is the account you are using"));
    FakeAccounts signedIn;
    signedIn.signedIn = {1000, 1002};
    EXPECT_EQ(del(signedIn, 1002), QStringLiteral("that person is logged in"));
    FakeAccounts lastAdmin;
    lastAdmin.users[lastAdmin.pathOf(QStringLiteral("ada"))].type = 0;
    lastAdmin.users[lastAdmin.pathOf(QStringLiteral("ben"))].type = 1;
    EXPECT_EQ(del(lastAdmin, 1001), QStringLiteral("it is the only administrator account"));
    FakeAccounts system;
    EXPECT_EQ(del(system, 977), QStringLiteral("that account is not on this computer"));
    for (FakeAccounts *b : {&self, &signedIn, &lastAdmin, &system})
        EXPECT_FALSE(b->called(QStringLiteral("DeleteUser")));
    // Refused by polkit: the account stays.
    FakeAccounts refused;
    refused.refused = {QStringLiteral("DeleteUser")};
    EXPECT_EQ(del(refused, 1001), QStringLiteral("not allowed: the system refused the request"));
    EXPECT_FALSE(account(state(refused), QStringLiteral("ben")).isEmpty());
}

// ---- The administrator right, the name, the password, the picture.

TEST(Accounts, AdministratorRight)
{
    Host host;
    const auto setAdmin = [&](FakeAccounts &bus, quint64 uid, bool admin) {
        return runAccountAction(bus, op({{QStringLiteral("op"), QStringLiteral("account.setAdmin")}, {QStringLiteral("uid"), uid}, {QStringLiteral("admin"), admin}}),
                                host.make());
    };
    FakeAccounts bus;
    EXPECT_EQ(setAdmin(bus, 1000, false), QStringLiteral("it is the only administrator account"));
    EXPECT_FALSE(bus.called(QStringLiteral("SetAccountType")));
    EXPECT_EQ(setAdmin(bus, 1001, true), QString());
    EXPECT_EQ(bus.last(QStringLiteral("SetAccountType")).args, QVariantList{1});
    EXPECT_EQ(bus.last(QStringLiteral("SetAccountType")).path, bus.pathOf(QStringLiteral("ben")));
    EXPECT_EQ(setAdmin(bus, 1000, false), QString()) << "two administrators now: the one in use may give it up";
    EXPECT_EQ(bus.last(QStringLiteral("SetAccountType")).args, QVariantList{0});
    EXPECT_EQ(state(bus).value(QStringLiteral("admins")).toInt(), 1);
    FakeAccounts refused;
    refused.refused = {QStringLiteral("SetAccountType")};
    EXPECT_EQ(setAdmin(refused, 1001, true), QStringLiteral("not allowed: the system refused the request"));
    EXPECT_EQ(state(refused).value(QStringLiteral("admins")).toInt(), 1);
}

TEST(Accounts, NameAndPassword)
{
    FakeAccounts bus;
    Host host;
    EXPECT_EQ(runAccountAction(bus, op({{QStringLiteral("op"), QStringLiteral("account.setName")}, {QStringLiteral("uid"), 1002}, {QStringLiteral("fullName"), QStringLiteral("Cal Rowan")}}),
                               host.make()),
              QString());
    EXPECT_EQ(bus.last(QStringLiteral("SetRealName")).args, QVariantList{QStringLiteral("Cal Rowan")});
    EXPECT_EQ(account(state(bus), QStringLiteral("cal")).value(QStringLiteral("fullName")).toString(), QStringLiteral("Cal Rowan"));

    EXPECT_EQ(runAccountAction(bus, op({{QStringLiteral("op"), QStringLiteral("account.setPassword")}, {QStringLiteral("uid"), 1002}, {QStringLiteral("password"), QStringLiteral("new secret pass")}}),
                               host.make()),
              QString());
    EXPECT_EQ(bus.last(QStringLiteral("SetPassword")).args, (QVariantList{QStringLiteral("$y$hash-of-15"), QString()}));
    EXPECT_EQ(bus.last(QStringLiteral("SetPassword")).path, bus.pathOf(QStringLiteral("cal")));
    EXPECT_FALSE(anyArgContains(bus, QStringLiteral("new secret pass")));
    const QString weak = runAccountAction(bus, op({{QStringLiteral("op"), QStringLiteral("account.setPassword")}, {QStringLiteral("uid"), 1001}, {QStringLiteral("password"), QStringLiteral("abc")}}),
                                          host.make());
    EXPECT_EQ(writtenReason(weak, nullptr), QStringLiteral("the password is too easy to guess"));
    EXPECT_NE(bus.last(QStringLiteral("SetPassword")).path, bus.pathOf(QStringLiteral("ben")));
    // One's own password goes through PAM with the current password (owner decision of 2026-12-13), never an administrator.
    const qsizetype before = bus.calls.size();
    EXPECT_EQ(runAccountAction(bus, op({{QStringLiteral("op"), QStringLiteral("account.setPassword")}, {QStringLiteral("uid"), 1000}, {QStringLiteral("password"), QStringLiteral("new secret pass")}}),
                               host.make()),
              QStringLiteral("your own password is changed with your current password"));
    for (qsizetype i = before; i < bus.calls.size(); ++i)
        EXPECT_NE(bus.calls.at(i).member, QStringLiteral("SetPassword"));
}

TEST(Accounts, PictureGoesThroughAPrivateCopy)
{
    QTemporaryDir dir;
    FakeAccounts bus;
    Host host;
    host.copy = dir.filePath(QStringLiteral("copy.png"));
    ASSERT_TRUE(QFile(host.copy).open(QIODevice::WriteOnly));
    EXPECT_EQ(runAccountAction(bus, op({{QStringLiteral("op"), QStringLiteral("account.setPicture")}, {QStringLiteral("uid"), 1001}, {QStringLiteral("file"), QStringLiteral("/home/ada/me.jpg")}}),
                               host.make()),
              QString());
    EXPECT_EQ(host.prepared, QStringList{QStringLiteral("/home/ada/me.jpg")});
    EXPECT_EQ(bus.last(QStringLiteral("SetIconFile")).args, QVariantList{host.copy}) << "AccountsService reads the copy, never the chosen file";
    EXPECT_FALSE(QFileInfo::exists(host.copy)) << "the copy is removed once AccountsService answered";
    // Refused by polkit: the copy is removed too.
    FakeAccounts refused;
    refused.refused = {QStringLiteral("SetIconFile")};
    ASSERT_TRUE(QFile(host.copy).open(QIODevice::WriteOnly));
    EXPECT_EQ(runAccountAction(refused, op({{QStringLiteral("op"), QStringLiteral("account.setPicture")}, {QStringLiteral("uid"), 1001}, {QStringLiteral("file"), QStringLiteral("/home/ada/me.jpg")}}),
                               host.make()),
              QStringLiteral("not allowed: the system refused the request"));
    EXPECT_FALSE(QFileInfo::exists(host.copy));
    // A picture that cannot be prepared: nothing reaches AccountsService.
    FakeAccounts bad;
    host.pictureProblem = QStringLiteral("the picture is not a PNG or JPEG image");
    EXPECT_EQ(runAccountAction(bad, op({{QStringLiteral("op"), QStringLiteral("account.setPicture")}, {QStringLiteral("uid"), 1001}, {QStringLiteral("file"), QStringLiteral("/home/ada/me.txt")}}),
                               host.make()),
              host.pictureProblem);
    EXPECT_FALSE(bad.called(QStringLiteral("SetIconFile")));
}

// ---- The dev guard: nothing that changes an account leaves a dev session.

TEST(Accounts, DevGuardSendsNoChange)
{
    EXPECT_TRUE(isReadOnlyCall(QStringLiteral("org.freedesktop.Accounts"), QStringLiteral("org.freedesktop.Accounts"), QStringLiteral("ListCachedUsers"), {}));
    EXPECT_TRUE(isReadOnlyCall(QStringLiteral("org.freedesktop.Accounts"), QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("GetAll"), {}));
    EXPECT_TRUE(isReadOnlyCall(QStringLiteral("org.freedesktop.login1"), QStringLiteral("org.freedesktop.login1.Manager"), QStringLiteral("ListUsers"), {}));
    EXPECT_FALSE(isReadOnlyCall(QStringLiteral("org.freedesktop.login1"), QStringLiteral("org.freedesktop.login1.Manager"), QStringLiteral("TerminateUser"), {}));
    EXPECT_FALSE(isReadOnlyCall(QStringLiteral("org.freedesktop.Accounts"), QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("Set"), {}));
    for (const QString &m : kMutating)
        EXPECT_FALSE(isReadOnlyCall(QStringLiteral("org.freedesktop.Accounts"), QStringLiteral("org.freedesktop.Accounts"), m, {})) << m.toStdString();
    FakeAccounts inner;
    GuardedCaller guarded(inner, true);
    Host host;
    const QList<QVariantMap> ops{
        op({{QStringLiteral("op"), QStringLiteral("account.create")}, {QStringLiteral("name"), QStringLiteral("dana")}, {QStringLiteral("fullName"), QStringLiteral("Dana")},
            {QStringLiteral("password"), QStringLiteral("long enough")}, {QStringLiteral("admin"), true}}),
        op({{QStringLiteral("op"), QStringLiteral("account.delete")}, {QStringLiteral("uid"), 1001}, {QStringLiteral("keepHome"), false}}),
        op({{QStringLiteral("op"), QStringLiteral("account.setAdmin")}, {QStringLiteral("uid"), 1001}, {QStringLiteral("admin"), true}}),
        op({{QStringLiteral("op"), QStringLiteral("account.setName")}, {QStringLiteral("uid"), 1001}, {QStringLiteral("fullName"), QStringLiteral("B")}}),
        op({{QStringLiteral("op"), QStringLiteral("account.setPassword")}, {QStringLiteral("uid"), 1001}, {QStringLiteral("password"), QStringLiteral("long enough")}}),
    };
    for (const QVariantMap &o : ops)
        EXPECT_FALSE(runAccountAction(guarded, o, host.make()).isEmpty());
    for (const QString &m : kMutating)
        EXPECT_FALSE(inner.called(m)) << m.toStdString();
}

// ---- The machine's side: the picture's copy on real files, the hash, the password's quality.

namespace
{
QString writeImage(const QString &path, int w, int h, const char *format)
{
    QImage img(w, h, QImage::Format_RGB32);
    img.fill(Qt::darkGreen);
    EXPECT_TRUE(img.save(path, format));
    return path;
}
} // namespace

TEST(AccountsPicture, CopiesASquarePng)
{
    QTemporaryDir src;
    QTemporaryDir out;
    QString copy;
    const QString wide = writeImage(src.filePath(QStringLiteral("wide.jpg")), 900, 300, "JPEG");
    EXPECT_EQ(preparePicture(wide, out.path(), &copy), QString());
    ASSERT_TRUE(copy.startsWith(out.path() + QLatin1Char('/')));
    QImage made(copy, "PNG");
    EXPECT_EQ(made.size(), QSize(kPictureSide, kPictureSide)) << "the centre square, at most 256 a side";
    struct stat st {};
    ASSERT_EQ(::stat(QFile::encodeName(copy).constData(), &st), 0);
    EXPECT_EQ(st.st_mode & 0777, 0600u);
    QFile f(copy);
    ASSERT_TRUE(f.open(QIODevice::ReadOnly));
    EXPECT_TRUE(f.read(8).startsWith("\x89PNG")) << "a new PNG whatever came in";
    QString small;
    EXPECT_EQ(preparePicture(writeImage(src.filePath(QStringLiteral("small.png")), 40, 60, "PNG"), out.path(), &small), QString());
    EXPECT_EQ(QImage(small).size(), QSize(40, 40)) << "never scaled up";
}

TEST(AccountsPicture, RefusesWhatIsNotAPlainPicture)
{
    QTemporaryDir src;
    QTemporaryDir out;
    QString copy;
    const QString real = writeImage(src.filePath(QStringLiteral("real.png")), 64, 64, "PNG");
    const QString link = src.filePath(QStringLiteral("link.png"));
    ASSERT_EQ(::symlink(QFile::encodeName(real).constData(), QFile::encodeName(link).constData()), 0);
    EXPECT_EQ(preparePicture(link, out.path(), &copy), QStringLiteral("the picture is a link: choose the picture itself"));
    const QString fifo = src.filePath(QStringLiteral("fifo.png"));
    ASSERT_EQ(::mkfifo(QFile::encodeName(fifo).constData(), 0600), 0);
    EXPECT_EQ(preparePicture(fifo, out.path(), &copy), QStringLiteral("the picture cannot be read")) << "never waits on a FIFO";
    EXPECT_EQ(preparePicture(src.path(), out.path(), &copy), QStringLiteral("the picture cannot be read")) << "a folder";
    QFile text(src.filePath(QStringLiteral("text.png")));
    ASSERT_TRUE(text.open(QIODevice::WriteOnly));
    text.write("not a picture at all");
    text.close();
    EXPECT_EQ(preparePicture(text.fileName(), out.path(), &copy), QStringLiteral("the picture is not a PNG or JPEG image"));
    const QString gif = writeImage(src.filePath(QStringLiteral("p.bmp")), 8, 8, "BMP");
    EXPECT_EQ(preparePicture(gif, out.path(), &copy), QStringLiteral("the picture is not a PNG or JPEG image"));
    // A picture of more than kMaxSourceSide pixels a side (a thin one: little memory, the rule all the same).
    const QString wide = writeImage(src.filePath(QStringLiteral("wide.png")), kMaxSourceSide + 1, 2, "PNG");
    EXPECT_EQ(preparePicture(wide, out.path(), &copy), QStringLiteral("the picture is too large"));
    EXPECT_EQ(preparePicture(QStringLiteral("relative.png"), out.path(), &copy), QStringLiteral("the picture cannot be read"));
    EXPECT_EQ(QDir(out.path()).entryList(QDir::Files), QStringList()) << "nothing is left behind by a refusal";
}

TEST(AccountsPicture, ShownPicturesAreNeverSniffed)
{
    // Review of the Users pane, HIGH-1: an account sets its own picture without a password; for every other account it is
    // hostile data. Files without a suffix at an account's icon path, in formats Qt would hand to a sniffed decoder (EPS to
    // Ghostscript through kimageformats, PDF, XCF): the initials (a null image), and no decoder ran at all.
    QTemporaryDir dir;
    const QString icons = dir.path() + QLatin1Char('/');
    const auto write = [&](const QString &login, const QByteArray &bytes) {
        QFile f(icons + login);
        EXPECT_TRUE(f.open(QIODevice::WriteOnly));
        f.write(bytes);
        return f.fileName();
    };
    const QString eps = write(QStringLiteral("eve"), QByteArrayLiteral("%!PS-Adobe-3.0 EPSF-3.0\n%%BoundingBox: 0 0 10 10\nnewpath 0 0 moveto 10 10 lineto stroke\nshowpage\n"));
    const QString pdf = write(QStringLiteral("pat"), QByteArrayLiteral("%PDF-1.4\n1 0 obj << /Type /Catalog >> endobj\ntrailer << /Root 1 0 R >>\n%%EOF\n"));
    const QString xcf = write(QStringLiteral("xan"), QByteArray("gimp xcf v011\0\0\0\x0a\0\0\0\x0a\0\0\0\0", 26));
    for (const QString &hostile : {eps, pdf, xcf}) {
        QByteArray decoder = "unset";
        EXPECT_TRUE(accountPicture(hostile, QSize(56, 56), &decoder, icons).isNull()) << hostile.toStdString();
        EXPECT_EQ(decoder, QByteArray()) << "no decoder ran: " << hostile.toStdString();
    }
    // The control: the same EPS is what Qt would sniff as EPS where a plugin for it is installed (the threat is real).
    if (QImageReader::supportedImageFormats().contains("eps")) {
        EXPECT_EQ(QImageReader(eps).format(), QByteArray("eps"));
    }
    // A PNG header over anything else: the PNG decoder only, which refuses it.
    QByteArray decoder;
    const QString fake = write(QStringLiteral("fay"), QByteArrayLiteral("\x89PNG\r\n\x1a\n%!PS-Adobe-3.0 EPSF-3.0\n"));
    EXPECT_TRUE(accountPicture(fake, QSize(56, 56), &decoder, icons).isNull());
    EXPECT_EQ(decoder, QByteArray("png"));
    // Real PNG and JPEG pictures, suffix-less as AccountsService writes them: shown, cut square, at most the size asked.
    QImage img(300, 200, QImage::Format_RGB32);
    img.fill(Qt::darkGreen);
    ASSERT_TRUE(img.save(icons + QStringLiteral("ada"), "PNG"));
    ASSERT_TRUE(img.save(icons + QStringLiteral("ben"), "JPEG"));
    EXPECT_EQ(accountPicture(icons + QStringLiteral("ada"), QSize(56, 56), &decoder, icons).size(), QSize(56, 56));
    EXPECT_EQ(decoder, QByteArray("png"));
    EXPECT_EQ(accountPicture(icons + QStringLiteral("ben"), QSize(56, 56), &decoder, icons).size(), QSize(56, 56));
    EXPECT_EQ(decoder, QByteArray("jpeg"));
    // Only a plain login's file in that folder; never a link.
    EXPECT_TRUE(accountPicture(dir.path() + QStringLiteral("/../x"), QSize(56, 56), nullptr, icons).isNull());
    ASSERT_EQ(::symlink(QFile::encodeName(icons + QStringLiteral("ada")).constData(), QFile::encodeName(icons + QStringLiteral("lnk")).constData()), 0);
    EXPECT_TRUE(accountPicture(icons + QStringLiteral("lnk"), QSize(56, 56), nullptr, icons).isNull());
    EXPECT_TRUE(accountPicture(QStringLiteral("/etc/passwd"), QSize(56, 56)).isNull()) << "outside AccountsService's folder";
}

TEST(AccountsHostSystem, HashAndQuality)
{
    const AccountsHost h = systemAccountsHost();
    EXPECT_EQ(h.selfUid, static_cast<quint64>(::getuid()));
    const QString hash = h.hash(QStringLiteral("correct horse battery staple"));
    ASSERT_TRUE(hash.startsWith(QStringLiteral("$y$"))) << hash.toStdString();
    struct crypt_data data {};
    const QByteArray setting = hash.toLatin1();
    EXPECT_EQ(QString::fromLatin1(crypt_r("correct horse battery staple", setting.constData(), &data)), hash) << "crypt(3) verifies it";
    EXPECT_NE(QString::fromLatin1(crypt_r("wrong", setting.constData(), &data)), hash);
    EXPECT_NE(h.hash(QStringLiteral("x")), h.hash(QStringLiteral("x"))) << "a new salt each time";
    QString detail;
    EXPECT_FALSE(h.passwordProblem(QStringLiteral("abc"), QStringLiteral("dana"), &detail).isEmpty()) << "with libpwquality or without, 3 characters are refused";
    EXPECT_TRUE(h.nameTaken(QStringLiteral("root")));
    EXPECT_FALSE(h.nameTaken(QStringLiteral("gf-no-such-user-xyz")));
}
