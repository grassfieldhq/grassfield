// Several devices for a long time (docs/specs/passwords.md, "Between devices"; ADR-0120, "The same everywhere"): people save, change, rename and delete, a phone
// writes the file too, a program carries the files as Syncthing does (the later or the other one of two versions wins, the loser stays beside it as a
// copy, and what is carried arrives in any order), a device is away for long, a file or a keyring from before is put back, and a run ends between two of its writes. Once everything has been
// exchanged:
//  - every device has the same logins with the same passwords, and the file has each of them once (but for two of one second, one of which an older file took away
//    before another device saw it: the row "Both, another password");
//  - of each login the newest password is the one there is, unless whoever deleted it had seen it, or a run that ended had written an older one that no entry has
//    any more by the next run: nothing tells it from a password that was saved here then ("A run that ends too early");
//  - no run made a password vanish: it is in the Vault, in the file or in its history, or the login was deleted;
//  - a device whose Vault has no password lacks those that it would change, or has them as they were, and what it made of one is in no entry that had the right one;
//  - and it is quiet: a run changes nothing any more.
// The seeds are fixed, and what is said at the end names them. On a machine that is slow (or with ASan) it stops after half a minute, and says how many
// rounds were played. GF_SYNC_ROUNDS asks for a number of rounds, however long they take, and GF_SYNC_SEED for the first seed; one round alone tells what
// happens in it. GF_SYNC_FIND ends with the first round that goes wrong.
#include "fakevault.h"
#include "kdbxentries.h"
#include "sync.h"

#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRandomGenerator>
#include <QSet>
#include <QTemporaryDir>
#include <QTimer>
#include <QUrl>

#include <algorithm>
#include <cstdio>
#include <memory>
#include <optional>

using namespace passwords;
using L = QLatin1StringView;

namespace {

constexpr auto kWord = "a phrase";
const QString kMain = QStringLiteral("Passwords.kdbx");

bool until(const std::function<bool()> &done)
{
    bool late = false;
    QTimer timer;
    timer.setSingleShot(true);
    QObject::connect(&timer, &QTimer::timeout, [&late] { late = true; });
    timer.start(20000);
    while (!done() && !late)
        QCoreApplication::processEvents(QEventLoop::WaitForMoreEvents);
    return done();
}

QByteArray bytesOf(const QString &path)
{
    QFile in(path);
    return in.open(QIODevice::ReadOnly) ? in.readAll() : QByteArray();
}

std::unique_ptr<kdbx::File> opened(const QByteArray &bytes)
{
    kdbx::Error error = kdbx::Error::None;
    return kdbx::File::read(bytes, kWord, &error);
}

// What a round has in it.
struct Kind
{
    int devices = 2;
    int logins = 3;
    int steps = 30;
    bool phone = false; // another program writes the file too, and dates a deletion of the moment it is made
    bool older = false; // a file from before is put back now and then
    bool renames = false;
    bool clocks = false; // the clocks differ
    bool away = false; // the last device is seldom there
    bool ties = false; // two devices write in the same second
    bool restores = false; // the keyring of an earlier day is put back
    bool many = false; // tens of logins, which were made over some days: that keyring lacks some of them, and nothing else in it is old
    bool accounts = false; // the phone keeps several accounts of one site, which only their addresses tell apart
    bool ends = false; // a run is stopped, or its process ends, between two writes in the Vault
    bool brief = false; // the file keeps two versions of an entry
    bool late = false; // many logins are deleted at once, and the keyring or the file of an earlier day is put back between the question and its answer
    bool plain = false; // the last device's Vault has no password, some passwords are ones that it would change, and the sessions there end
    bool names = false; // logins get another name time and again, with another password or not, and a browser saves under those names too; more than one Vault may
                        // have no password, and one of them may get one
    bool trash = true; // a copy that was brought in goes to the Trash; else it stays where it is
};

// One round of it.
class World
{
public:
    World(quint32 seed, const QString &folder, bool told, bool restores, bool plain, bool names)
        : m_random(seed)
        , m_folder(folder)
        , m_told(told)
    {
        const auto often = [this](int percent) { return m_random.bounded(100) < percent; };
        kind.devices = often(50) ? 2 : 3;
        kind.logins = 1 + m_random.bounded(4);
        kind.steps = 15 + m_random.bounded(50);
        kind.phone = often(30);
        kind.older = often(25);
        kind.renames = often(15);
        kind.clocks = often(15);
        kind.away = often(30);
        kind.ties = often(35);
        kind.trash = often(80);
        kind.restores = often(10);
        kind.brief = often(10);
        kind.ends = often(25);
        kind.accounts = kind.phone && often(30);
        kind.many = kind.late = restores;
        kind.restores = kind.restores || restores;
        kind.logins = kind.many ? 10 + m_random.bounded(30) : kind.logins;
        kind.plain = plain;
        kind.names = names;
        kind.renames = kind.renames || names;
        for (int i = 0; i < kind.devices + kind.phone; ++i) {
            auto one = std::make_unique<Device>();
            one->folder = QStringLiteral("%1/%2").arg(folder).arg(i);
            one->late = kind.clocks ? m_random.bounded(-500, 500) : 0;
            QDir().mkpath(one->folder + QStringLiteral("/cloud"));
            one->phone = i == kind.devices;
            one->vault.text = one->plain = kind.plain && (i == kind.devices - 1 || (kind.names && i == 1 && often(50)));
            m_all.push_back(std::move(one));
            if (!m_all.back()->phone)
                start(*m_all.back());
        }
    }

    Kind kind;
    // What went wrong; empty when nothing did.
    QStringList wrong;
    int runs = 0, conflicts = 0, back = 0, turns = 0, ends = 0, questions = 0, late = 0, again = 0, untold = 0, twins = 0;
    QList<int> restored; // for each keyring of an earlier day, the part of the logins that it lacked, in percent

    void play()
    {
        for (const auto &one : m_all) {
            for (int i = m_random.bounded(3); i > 0 && !one->phone; --i)
                save(*one);
        }
        std::optional<Sync::Problem> made;
        m_all[0]->sync->kdf.memory = 16 * 1024, m_all[0]->sync->kdf.passes = 1, m_all[0]->sync->kdf.lanes = 1;
        m_all[0]->sync->create(main(*m_all[0]), kWord, [&](Sync::Problem problem) { made = problem; });
        until([&] { return made.has_value() && !m_all[0]->sync->running(); });
        {
            const auto file = opened(bytesOf(main(*m_all[0])));
            file->root->child(L("Meta"))->set(L("HistoryMaxItems"), kind.brief ? QStringLiteral("2") : QStringLiteral("-1"));
            put(main(*m_all[0]), file->write());
        }
        for (const auto &one : m_all)
            exchange(*m_all[0], *one, true);
        for (size_t i = 1; i < m_all.size(); ++i) {
            if (m_all[i]->phone)
                continue;
            std::optional<Sync::Problem> joined;
            tick(*m_all[i]);
            m_all[i]->sync->join(main(*m_all[i]), kWord, [&](Sync::Problem problem) { joined = problem; });
            until([&] { return joined.has_value() && !m_all[i]->sync->running(); });
            tell(QStringLiteral("%1 joins: %2, %3").arg(i).arg(int(joined.value_or(Sync::Problem::Vault))).arg(int(m_all[i]->sync->problem())));
            saw(*m_all[i]);
        }
        for (int i = 0; kind.many && i < kind.logins; ++i) {
            Device &one = *m_all[size_t(m_random.bounded(kind.devices))];
            tick(one);
            saveNow(one, QStringLiteral("https://s%1.example").arg(i));
            if (m_random.bounded(5) == 0)
                run(one);
            if (m_random.bounded(8) == 0)
                exchange(any(true), any(true), true);
        }
        for (int i = 0; i < kind.steps; ++i)
            step();
        settle();
        judge();
    }

private:
    // A file as the program that carries it knows it, on one device.
    struct Carried
    {
        QByteArray bytes; // none: it was deleted
        QMap<int, int> writes; // by device
        qint64 time = 0;
    };
    struct Device
    {
        QString folder;
        bool phone = false;
        bool plain = false; // its Vault had no password, and may have one since
        int late = 0;
        bool restored = false;
        FakeVault vault;
        std::unique_ptr<Sync> sync;
        QMap<QString, Carried> carried;
        QMap<QString, QSet<QByteArray>> seen; // login -> every password that was in this Vault
        QList<QByteArray> before; // the file, as it was
        QList<QMap<QString, FakeVault::Kept>> vaults; // the Vault, as it was
        QMap<QString, QByteArray> written; // login -> what a run wrote here that ended before it could say so
        QHash<QString, Entry> listed; // the items as the app saw them last (it looks just before it gives a new name, and a browser may still save in between)
        QSet<QString> left; // the names that logins had here before they got another one, until a run tells
    };
    struct Save
    {
        QByteArray password;
        qint64 time = 0;
        bool phone = false;
        bool renamed = false; // no new password, only a new name
    };
    struct Deletion
    {
        qint64 time = 0;
        QSet<QByteArray> seen;
        bool phone = false;
        bool renamed = false; // nobody deleted it: it has another name
    };

    static QString main(const Device &one) { return one.folder + QStringLiteral("/cloud/") + kMain; }
    int numberOf(const Device &one) const
    {
        for (size_t i = 0; i < m_all.size(); ++i) {
            if (m_all[i].get() == &one)
                return int(i);
        }
        return -1;
    }
    void tell(const QString &what)
    {
        if (m_told)
            std::fprintf(stderr, "  %lld %s\n", static_cast<long long>(m_time - kStart), qPrintable(what));
    }
    static void put(const QString &path, const QByteArray &bytes)
    {
        QFile out(path);
        if (out.open(QIODevice::WriteOnly))
            out.write(bytes);
    }
    void start(Device &one)
    {
        one.sync = std::make_unique<Sync>(&one.vault, one.folder + QStringLiteral("/state"));
        one.sync->now = [this, &one] { return m_time + one.late; };
        one.sync->moveToTrashFails = kind.trash ? 0 : 1;
        one.listed.clear();
    }
    void tick(Device &one)
    {
        m_time = std::max<qint64>(m_time, one.vault.last - one.late);
        if (!kind.ties || m_random.bounded(3) > 0)
            m_time += 1 + m_random.bounded(20);
        one.vault.last = std::max(one.vault.last, int(m_time + one.late));
    }
    QString login() { return QStringLiteral("https://s%1.example").arg(m_random.bounded(kind.logins)); }
    static QString nameOf(const Attributes &attributes) { return attributes.value(QStringLiteral("site")) + QLatin1Char(' ') + attributes.value(QStringLiteral("user")); }
    static QString nameOf(const kdbx::Node &entry) { return siteOf(QString::fromUtf8(kdbx::field(entry, kdbx::kUrl))) + QLatin1Char(' ') + QString::fromUtf8(kdbx::field(entry, kdbx::kUser)); }
    static bool isLogin(const FakeVault::Kept &one)
    {
        Entry entry;
        return entryOf(one.item, &entry) && entry.kind == QLatin1String("login");
    }
    // What a Vault without a password made of one is that one. `there`: only those that can be read there.
    static QMap<QString, QByteArray> logins(const Device &one, bool there = false)
    {
        QMap<QString, QByteArray> out;
        for (const FakeVault::Kept &kept : one.vault.kept) {
            if (isLogin(kept) && (!there || kept.secret == kept.was))
                out.insert(nameOf(kept.item.attributes), kept.was);
        }
        return out;
    }
    // Everything that such a Vault makes of one, from one session to the next.
    static QList<QByteArray> madeOf(QByteArray password)
    {
        QList<QByteArray> out;
        for (QByteArray then = grassfield::apps::readByText(password); then != password; password = then, then = grassfield::apps::readByText(password))
            out.append(then);
        return out;
    }
    void saw(Device &one)
    {
        const QMap<QString, QByteArray> all = logins(one);
        for (auto it = all.cbegin(); it != all.cend(); ++it)
            one.seen[it.key()].insert(it.value());
    }
    QByteArray next()
    {
        const QByteArray name = "p" + QByteArray::number(++m_passwords);
        if (!kind.plain || m_random.bounded(2) == 0)
            return name;
        // (each of them is another one after a session; the last one becomes "", as all of its kind do. A "\n" would end the Vault where a browser saved it.)
        return QList<QByteArray>{"  " + name, name + "\\s1", name + "\\\\\\\\s1", name + "\\q1"}.at(m_random.bounded(4));
    }
    // Somebody logs out and in again.
    void session(Device &one)
    {
        if (!readAgain(one))
            return;
        if (kind.names && m_random.bounded(12) == 0) {
            one.vault.text = false;
            tell(QStringLiteral("%1 gives its Vault a password").arg(numberOf(one)));
        }
        start(one);
        tell(QStringLiteral("%1 has another session").arg(numberOf(one)));
    }
    // A Vault without a password reads its file. What it changes before a run has read it nobody knows any more: what it made of it is the password then, or there is
    // none at all, and the runs come first.
    bool readAgain(Device &one)
    {
        const QDir cloud(one.folder + QStringLiteral("/cloud"));
        QSet<QByteArray> kept;
        for (const QString &name : cloud.entryList(QDir::Files))
            kept.unite(said(bytesOf(cloud.filePath(name))).kept);
        const auto isNews = [&](const FakeVault::Kept &login) { return !grassfield::apps::keptByText(login.secret) && login.secret == login.was && !kept.contains(login.was); };
        const bool all = m_random.bounded(2) == 0;
        for (const FakeVault::Kept &login : std::as_const(one.vault.kept)) {
            if (isNews(login) && (!all || grassfield::apps::readByText(login.secret).isEmpty()))
                return false;
        }
        for (FakeVault::Kept &login : one.vault.kept) {
            if (!isNews(login) || !isLogin(login))
                continue;
            const QString name = nameOf(login.item.attributes);
            const QByteArray now = grassfield::apps::readByText(login.secret);
            m_lost[name].insert(login.was);
            m_over[login.was].insert(now);
            m_saves[name].append({now, login.item.changed});
            login.was = now;
        }
        if (!one.vault.nextSession())
            wrong.append(QStringLiteral("the Vault is gone"));
        saw(one);
        return true;
    }

    // What people do -------------------------------------------------------------------------

    void save(Device &one)
    {
        tick(one);
        saveNow(one, login());
    }
    void saveNow(Device &one, const QString &site)
    {
        QString user = QStringLiteral("ana");
        for (const FakeVault::Kept &kept : std::as_const(one.vault.kept)) {
            if (kind.names && !m_settling && isLogin(kept) && kept.item.attributes.value(QStringLiteral("site")) == site && m_random.bounded(2) == 0)
                user = kept.item.attributes.value(QStringLiteral("user"));
        }
        const Attributes attributes = loginAttributes(site, user);
        // (another login under a name that one had a moment ago takes its place: known, and not looked at here yet; docs/release/1.0-plan.md, § 2)
        if (kind.names && one.left.contains(nameOf(attributes)))
            return;
        const QByteArray before = logins(one).value(nameOf(attributes));
        // (somebody may leave out what such a Vault would, on any device a space at the start)
        const QByteArray without = kind.plain && !grassfield::apps::keptByText(before) && (before.startsWith(' ') || !one.vault.text) ? grassfield::apps::readByText(before) : QByteArray();
        const QByteArray password = !without.isEmpty() && m_random.bounded(4) == 0 ? without : next();
        if (!before.isEmpty())
            m_over[before].insert(password);
        const QString id = one.vault.keep(attributes, password);
        m_saves[nameOf(attributes)].append({password, one.vault.kept.value(id).item.changed});
        saw(one);
        tell(QStringLiteral("%1 saves %2 %3").arg(numberOf(one)).arg(user == QLatin1String("ana") ? site : nameOf(attributes), QString::fromLatin1(password)));
    }
    QString pick(const Device &one)
    {
        QStringList ids;
        for (auto it = one.vault.kept.cbegin(); it != one.vault.kept.cend(); ++it) {
            if (isLogin(*it))
                ids.append(it.key());
        }
        return ids.isEmpty() ? QString() : ids.at(m_random.bounded(int(ids.size())));
    }
    void remove(Device &one)
    {
        tick(one);
        const QString id = pick(one);
        if (id.isEmpty())
            return;
        const QString name = nameOf(one.vault.kept.value(id).item.attributes);
        one.vault.kept.remove(id);
        m_deletions[name].append({m_time + one.late, one.seen.value(name)});
        tell(QStringLiteral("%1 deletes %2").arg(numberOf(one)).arg(name));
    }
    // More than anybody is taken at their word for.
    void removeMany(Device &one)
    {
        for (int i = 6 + m_random.bounded(5); i > 0; --i)
            remove(one);
    }
    void list(Device &one)
    {
        one.listed.clear();
        for (auto kept = one.vault.kept.cbegin(); kept != one.vault.kept.cend(); ++kept)
            entryOf(kept->item, &one.listed[kept.key()]);
    }
    // As the app does: another item, the old one goes, and the synchronisation hears of it.
    void rename(Device &one)
    {
        tick(one);
        const QString id = pick(one);
        if (id.isEmpty())
            return;
        // (a browser saves one just before, which the app has not seen)
        if (kind.names && m_random.bounded(3) == 0) {
            saveNow(one, one.vault.kept.value(id).item.attributes.value(QStringLiteral("site")));
            tick(one);
        }
        const FakeVault::Kept old = one.vault.kept.value(id);
        const QString user = QStringLiteral("bob%1").arg(m_random.bounded(2));
        const Attributes attributes = loginAttributes(old.item.attributes.value(QStringLiteral("site")), user);
        if (logins(one).contains(nameOf(attributes)))
            return;
        // (the app refuses one that such a Vault would change)
        QByteArray password = kind.names && m_random.bounded(3) == 0 ? next() : QByteArray();
        if (one.vault.text && !grassfield::apps::keptByText(password))
            password.clear();
        const QString now = one.vault.keep(attributes, password.isEmpty() ? old.secret : password);
        if (password.isEmpty())
            one.vault.kept[now].was = old.was;
        else
            m_over[old.was].insert(password);
        one.vault.kept.remove(id);
        Entry entry, before;
        entryOf(old.item, &before);
        if (kind.names && !kind.plain)
            before = one.listed.value(id, before);
        entryOf(one.vault.kept.value(now).item, &entry);
        list(one);
        one.sync->moved(before, entry, !password.isEmpty());
        // (for whoever has the old name, it is gone; the new one has its password)
        const QString was = nameOf(old.item.attributes);
        one.left.insert(was);
        m_deletions[was].append({m_time + one.late, one.seen.value(was), false, true});
        m_saves[nameOf(attributes)].append({one.vault.kept.value(now).was, one.vault.kept.value(now).item.changed, false, password.isEmpty()});
        saw(one);
        tell(QStringLiteral("%1 renames %2 to %3 %4").arg(numberOf(one)).arg(nameOf(old.item.attributes), user, QString::fromLatin1(password)));
    }
    // Another program: an entry changed, added or deleted, in its own way.
    void write(Device &phone)
    {
        tick(phone);
        const auto file = opened(bytesOf(main(phone)));
        if (!file)
            return;
        QList<kdbx::Place> all = kdbx::places(*file);
        all.removeIf([](const kdbx::Place &place) { return !place.usable; });
        const int what = m_random.bounded(10);
        const qint64 now = m_time + phone.late;
        if (what < 2 || all.isEmpty()) {
            const QString site = login(), address = site + (kind.accounts ? QStringList{QString(), QStringLiteral("/photos"), QStringLiteral("/mail")}.at(m_random.bounded(3)) : QString());
            const auto same = [&](const kdbx::Place &place) { return nameOf(*place.entry) == site + QStringLiteral(" ana") && (!kind.accounts || kdbx::field(*place.entry, kdbx::kUrl) == address.toUtf8()); };
            if (std::any_of(all.cbegin(), all.cend(), same))
                return;
            kdbx::Node *entry = kdbx::addEntry(*file, now);
            kdbx::setField(*entry, kdbx::kTitle, QUrl(site).host().toUtf8());
            kdbx::setField(*entry, kdbx::kUrl, address.toUtf8());
            kdbx::setField(*entry, kdbx::kUser, "ana");
            change(*entry, now, QStringLiteral("adds"));
        } else {
            const kdbx::Place place = all.at(m_random.bounded(int(all.size())));
            if (what < 8) {
                kdbx::remember(*file, *place.entry, kdbx::version(*place.entry));
                change(*place.entry, now, QStringLiteral("changes"));
            } else {
                // (to the recycle bin, which says what was there; else the date alone says it)
                Deletion deletion{now, {}, what != 8};
                if (what == 8) {
                    kdbx::setField(*place.entry, kdbx::kNotes, "a note");
                    deletion.seen.insert(kdbx::field(*place.entry, kdbx::kPassword));
                }
                m_deletions[nameOf(*place.entry)].append(deletion);
                tell(QStringLiteral("the phone deletes %1").arg(nameOf(*place.entry)));
                kdbx::removeEntry(*file, place, now);
            }
        }
        put(main(phone), file->write());
    }
    void change(kdbx::Node &entry, qint64 now, const QString &how)
    {
        const QByteArray password = next();
        kdbx::setField(entry, kdbx::kPassword, password, true);
        kdbx::setChanged(entry, now);
        m_saves[nameOf(entry)].append({password, now, true});
        tell(QStringLiteral("the phone %1 %2 %3").arg(how, nameOf(entry), QString::fromLatin1(password)));
    }

    // What the programs do -------------------------------------------------------------------

    // Somebody deleted the login who knew this password, or a later one, or one that had replaced it in an entry. (Another program does not say what it
    // knew: all that was there, for it.) Where logins get another name, those of a site are one. `orRenamed`: or gave it another name, with the one that they knew,
    // on a device that did not have this one: it is the password then, when that came later, and the other one is in the history.
    bool wasDeleted(const QByteArray &password, bool orRenamed = false) const
    {
        const auto loginOf = [this](const QString &name) { return kind.renames ? name.section(QLatin1Char(' '), 0, 0) : name; };
        QString login;
        qint64 time = 0;
        for (auto name = m_saves.cbegin(); name != m_saves.cend(); ++name) {
            for (const Save &save : *name) {
                // (the first time: a new name later on has the same one)
                if (save.password == password && (login.isEmpty() || save.time < time))
                    login = loginOf(name.key()), time = save.time;
            }
        }
        QSet<QByteArray> over = m_over.value(password); // what came after it
        over.insert(password);
        for (auto name = m_saves.cbegin(); name != m_saves.cend(); ++name) {
            for (const Save &save : *name) {
                if (loginOf(name.key()) == login && save.time >= time)
                    over.insert(save.password);
            }
        }
        for (auto name = m_deletions.cbegin(); name != m_deletions.cend(); ++name) {
            if (loginOf(name.key()) == login && std::any_of(name->cbegin(), name->cend(), [&](const Deletion &one) { return (!one.renamed || (orRenamed && one.time >= time && !one.seen.contains(password))) && (one.phone ? one.time >= time : one.seen.intersects(over)); }))
                return true;
        }
        return false;
    }
    // Somebody saved it, or it is all that is left of one.
    bool isSomebodys(const QByteArray &password) const
    {
        const bool saved = std::any_of(m_saves.cbegin(), m_saves.cend(), [&](const QList<Save> &all) { return std::any_of(all.cbegin(), all.cend(), [&](const Save &one) { return one.password == password; }); });
        return saved || std::any_of(m_lost.cbegin(), m_lost.cend(), [&](const QSet<QByteArray> &all) { return isLeftOf(all, password); });
    }
    // What such a Vault made of one from one session to the next, on the way to the last.
    bool isNobodys(const QByteArray &password) const
    {
        const bool saved = std::any_of(m_saves.cbegin(), m_saves.cend(), [&](const QList<Save> &all) { return std::any_of(all.cbegin(), all.cend(), [&](const Save &one) { return one.password == password; }); });
        return !saved && isSomebodys(password);
    }
    // (where logins get another name, those of a site are one)
    QSet<QByteArray> lostOf(const QString &name) const
    {
        QSet<QByteArray> out = m_lost.value(name);
        for (auto it = m_lost.cbegin(); kind.renames && it != m_lost.cend(); ++it) {
            if (it.key().section(QLatin1Char(' '), 0, 0) == name.section(QLatin1Char(' '), 0, 0))
                out.unite(*it);
        }
        return out;
    }
    static QString unfitOf(const QString &name, const QByteArray &password) { return name.section(QLatin1Char(' '), 0, 0) + QLatin1Char(' ') + QString::fromUtf8(password); }
    static bool isLeftOf(const QSet<QByteArray> &lost, const QByteArray &password)
    {
        return std::any_of(lost.cbegin(), lost.cend(), [&](const QByteArray &one) { return one == password || madeOf(one).contains(password); });
    }
    // What a file says: the logins, and every password that is in it or was.
    struct Said
    {
        QMap<QByteArray, QString> has;
        QSet<QByteArray> kept;
        QList<QPair<QString, QByteArray>> altered; // an entry had the right one, and says what a Vault makes of it
    };
    const Said &said(const QByteArray &bytes)
    {
        const auto known = m_said.constFind(bytes);
        if (known != m_said.constEnd())
            return *known;
        Said out;
        if (const auto file = opened(bytes)) {
            for (const kdbx::Place &place : kdbx::places(*file)) {
                const QByteArray password = kdbx::field(*place.entry, kdbx::kPassword);
                out.kept.insert(password);
                if (place.usable)
                    out.has.insert(password, nameOf(*place.entry));
                if (const kdbx::Node *history = place.entry->child(L("History"))) {
                    for (const auto &version : history->children) {
                        const QByteArray before = kdbx::field(*version, kdbx::kPassword);
                        out.kept.insert(before);
                        m_over[before].insert(password);
                        if (madeOf(before).contains(password))
                            out.altered.append({nameOf(*place.entry), password});
                    }
                }
            }
        }
        return *m_said.insert(bytes, out);
    }
    // Whether an entry of these files says it or said it, and none of them says that it was deleted since.
    bool isThere(const Device &one, const QByteArray &password)
    {
        QHash<QString, qint64> gone, there;
        const QDir cloud(one.folder + QStringLiteral("/cloud"));
        for (const QString &name : cloud.entryList(QDir::Files)) {
            const auto file = opened(bytesOf(cloud.filePath(name)));
            if (!file)
                continue;
            const QHash<QString, qint64> deleted = kdbx::gone(*file);
            for (auto it = deleted.cbegin(); it != deleted.cend(); ++it)
                gone[it.key()] = std::max(gone.value(it.key()), *it);
            for (const kdbx::Place &place : kdbx::places(*file)) {
                if (kdbx::holds(*place.entry, password))
                    there[place.uuid] = std::max(there.value(place.uuid), kdbx::lastOf(*place.entry));
            }
        }
        return std::any_of(there.keyValueBegin(), there.keyValueEnd(), [&](const auto &entry) { return gone.value(entry.first) <= entry.second; });
    }
    void show(const QString &what, const QByteArray &bytes)
    {
        const auto file = m_told ? opened(bytes) : nullptr;
        if (!file)
            return;
        const auto date = [](qint64 when) { return QString::number(when - kStart); };
        QStringList out;
        for (const kdbx::Place &place : kdbx::places(*file)) {
            QStringList history;
            if (const kdbx::Node *versions = place.entry->child(L("History"))) {
                for (const auto &one : versions->children)
                    history.append(QString::fromUtf8(kdbx::field(*one, kdbx::kPassword)) + QLatin1Char('@') + date(kdbx::changedAt(*one)));
            }
            out.append(QStringLiteral("%1%2 %3 %4@%5 placed %6 [%7]").arg(place.binned ? QStringLiteral("(bin) ") : QString(), place.uuid.left(4), nameOf(*place.entry).mid(8), QString::fromUtf8(kdbx::field(*place.entry, kdbx::kPassword)), date(kdbx::changedAt(*place.entry)), date(kdbx::placedAt(*place.entry)), history.join(QLatin1Char(' '))));
        }
        const QHash<QString, qint64> gone = kdbx::gone(*file);
        for (auto it = gone.cbegin(); it != gone.cend(); ++it)
            out.append(QStringLiteral("%1 gone %2").arg(it.key().left(4), date(*it)));
        out.sort();
        tell(QStringLiteral("    %1: %2").arg(what, out.join(QStringLiteral("; "))));
    }
    // What is on the disk and in the Vault when a process ends.
    struct Ended
    {
        QMap<QString, QByteArray> files;
        QByteArray state;
        QMap<QString, FakeVault::Kept> vault;
    };
    static Ended endOf(const Device &one)
    {
        Ended out{{}, bytesOf(one.folder + QStringLiteral("/state/sync.json")), one.vault.kept};
        const QDir cloud(one.folder + QStringLiteral("/cloud"));
        for (const QString &name : cloud.entryList(QDir::Files))
            out.files.insert(name, bytesOf(cloud.filePath(name)));
        return out;
    }
    void end(Device &one, const Ended &there)
    {
        for (auto it = there.files.cbegin(); it != there.files.cend(); ++it)
            put(one.folder + QStringLiteral("/cloud/") + it.key(), *it);
        put(one.folder + QStringLiteral("/state/sync.json"), there.state);
        one.vault.kept = there.vault;
        start(one);
        ++ends;
        tell(QStringLiteral("%1 ended before the run did").arg(numberOf(one)));
    }
    // One run, and what it did to the passwords that were there.
    void run(Device &one)
    {
        if (one.phone)
            return;
        tick(one);
        if (one.vault.text && m_random.bounded(3) == 0)
            session(one);
        else if (m_random.bounded(8) == 0)
            start(one); // another process
        const QDir cloud(one.folder + QStringLiteral("/cloud"));
        // (what the Vault made of one, when a file from before took the place of the one that had it: no program can tell that password any more)
        for (const FakeVault::Kept &kept : std::as_const(one.vault.kept)) {
            if (kept.secret != kept.was && !isThere(one, kept.was))
                m_lost[nameOf(kept.item.attributes)].insert(kept.was);
        }
        QMap<QByteArray, QString> there; // password -> login, wherever it is
        const auto takeStock = [&] {
            there.clear();
            const QMap<QString, QByteArray> had = logins(one, true);
            for (auto it = had.cbegin(); it != had.cend(); ++it)
                there.insert(it.value(), it.key());
            for (const QString &name : cloud.entryList(QDir::Files))
                there.insert(said(bytesOf(cloud.filePath(name))).has);
        };
        takeStock();
        const auto nothingVanished = [&] {
            const QMap<QString, QByteArray> has = logins(one, true);
            QSet<QByteArray> kept(has.cbegin(), has.cend());
            // (a copy that is still there still has what it says)
            for (const QString &name : cloud.entryList(QDir::Files))
                kept.unite(said(bytesOf(cloud.filePath(name))).kept);
            for (auto it = there.cbegin(); it != there.cend(); ++it) {
                // (nor what such a Vault had made of one that is there, when no file on that device told)
                if (!kind.brief && !kept.contains(it.key()) && !wasDeleted(it.key()) && !isNobodys(it.key()) && !isLeftOf(kept, it.key())) {
                    tell(QStringLiteral("%1 is nowhere").arg(QString::fromLatin1(it.key())));
                    wrong.append(QStringLiteral("vanished: %1 of %2").arg(QString::fromLatin1(it.key()), it.value()));
                }
            }
        };
        // The browser saves one while the Vault is being written.
        QString during;
        const bool saves = !m_settling && m_random.bounded(6) == 0;
        // It is stopped, or its process ends, after some of what it writes there.
        const int stops = !m_settling && kind.ends ? m_random.bounded(3) : 0; // 1: stopped; 2: ended
        int after = stops == 0 ? 0 : m_random.bounded(2);
        bool stopped = false;
        std::optional<Ended> ended;
        one.vault.meanwhile = [&] {
            if (saves && during.isEmpty()) {
                during = login();
                saveNow(one, during);
            }
            // (it reads its file again after a write, too)
            if (kind.names && one.vault.text && m_random.bounded(3) == 0 && readAgain(one))
                tell(QStringLiteral("the Vault of %1 reads its file again").arg(numberOf(one)));
            if (stops == 0 || after-- != 0)
                return;
            stopped = true;
            if (stops == 1) {
                tell(QStringLiteral("%1 is stopped").arg(numberOf(one)));
                one.sync->stop();
                ++ends;
            } else {
                ended = endOf(one);
            }
        };
        const QMap<QString, QByteArray> had = logins(one);
        for (auto it = one.written.cbegin(); it != one.written.cend(); ++it) {
            if (had.value(it.key()) == *it && !isThere(one, *it)) {
                tell(QStringLiteral("nothing tells that a run wrote %1").arg(QString::fromLatin1(*it)));
                m_untold[it.key()].insert(*it);
            }
        }
        tell(QStringLiteral("%1 runs (%2 files)").arg(numberOf(one)).arg(cloud.entryList(QDir::Files).size()));
        for (const QString &name : cloud.entryList(QDir::Files))
            show(name.section(QLatin1Char('-'), 4, 4), bytesOf(cloud.filePath(name)));
        Sync::Report report = go(one, SyncPlan::Gone::Ask);
        bool answered = false;
        const auto asks = [&report] { return report.problem == Sync::Problem::GoneFromFile || report.problem == Sync::Problem::GoneFromVault; };
        if (asks()) {
            const bool wanted = !one.restored;
            ++questions;
            answered = true;
            // What was deleted was, but the keyring or the file is another one by the time that the person says so: what it lacks too is no wish of theirs.
            const bool other = wanted && kind.late && !m_settling && !stopped && m_random.bounded(2) == 0;
            if (other) {
                nothingVanished();
                if (m_random.bounded(3) == 0)
                    older(one);
                else
                    putBack(one);
                takeStock();
                ++late;
            }
            tell(QStringLiteral("%1 says that it was %2").arg(numberOf(one)).arg(wanted ? QStringLiteral("wanted") : QStringLiteral("not wanted")));
            report = go(one, wanted ? SyncPlan::Gone::Delete : SyncPlan::Gone::Restore);
            answered = !other || !one.restored;
            if (other && asks() && !stopped) {
                tell(QStringLiteral("%1 is asked again, and says that it was not wanted").arg(numberOf(one)));
                ++again;
                answered = true;
                report = go(one, SyncPlan::Gone::Restore);
            }
        }
        if (asks() && !stopped && one.sync->gone() == 0)
            wrong.append(QStringLiteral("a question about none"));
        // (the answer is for a run that ends; and what is not in the file yet either is asked about once it comes)
        one.restored = one.restored && (stopped || !answered);
        one.vault.meanwhile = nullptr;
        if (ended)
            end(one, *ended);
        else if (!stopped)
            one.written.clear();
        if (!ended && !stopped && report.problem == Sync::Problem::None) {
            one.left.clear();
            list(one);
        }
        const QMap<QString, QByteArray> left = ended ? logins(one) : QMap<QString, QByteArray>();
        for (auto it = left.cbegin(); it != left.cend(); ++it) {
            if (*it != had.value(it.key()) && it.key() != during + QStringLiteral(" ana"))
                one.written.insert(it.key(), *it);
        }
        show(QStringLiteral("then"), bytesOf(main(one)));
        if (report.problem != Sync::Problem::None && !stopped && !(kind.older && report.problem == Sync::Problem::Behind) && report.problem != Sync::Problem::GoneFromFile && report.problem != Sync::Problem::GoneFromVault)
            wrong.append(QStringLiteral("problem %1").arg(int(report.problem)));
        saw(one);
        ++runs;

        nothingVanished();
        for (const auto &[name, password] : said(bytesOf(main(one))).altered) {
            if (!isSomebodys(password))
                wrong.append(QStringLiteral("altered: %1 is %2").arg(name, QString::fromLatin1(password)));
        }
        one.before.append(bytesOf(main(one)));
        // (what a process that ended had just written, nobody knows of)
        if (!ended)
            one.vaults.append(one.vault.kept);
    }
    Sync::Report go(Device &one, SyncPlan::Gone gone)
    {
        std::optional<Sync::Report> out;
        const auto connection = QObject::connect(one.sync.get(), &Sync::finished, [&](const Sync::Report &report) { out = report; });
        one.sync->run(gone);
        until([&] { return out.has_value() && !one.sync->running(); });
        QObject::disconnect(connection);
        return out.value_or(Sync::Report());
    }

    // What changed on the disk since the program looked last.
    void look(Device &one)
    {
        const int number = numberOf(one);
        const QDir cloud(one.folder + QStringLiteral("/cloud"));
        const QStringList names = cloud.entryList(QDir::Files);
        for (const QString &name : names) {
            const QByteArray bytes = bytesOf(cloud.filePath(name));
            Carried &known = one.carried[name];
            if (known.bytes != bytes) {
                known.bytes = bytes;
                ++known.writes[number];
                known.time = m_time;
            }
        }
        for (auto it = one.carried.begin(); it != one.carried.end(); ++it) {
            if (!it->bytes.isEmpty() && !names.contains(it.key())) {
                it->bytes.clear();
                ++it->writes[number];
                it->time = m_time;
            }
        }
    }
    void take(Device &one, const QString &name, const Carried &what)
    {
        const QString path = one.folder + QStringLiteral("/cloud/") + name;
        one.carried.insert(name, what);
        if (what.bytes.isEmpty())
            QFile::remove(path);
        else
            put(path, what.bytes);
    }
    // Two devices that are on at the same time. `all`: until both have the same; else some of it arrives later, in any order.
    bool exchange(Device &a, Device &b, bool all)
    {
        if (&a == &b)
            return false;
        bool moved = false;
        look(a);
        look(b);
        QStringList names = a.carried.keys();
        for (auto it = b.carried.cbegin(); it != b.carried.cend(); ++it) {
            if (!names.contains(it.key()))
                names.append(it.key());
        }
        std::shuffle(names.begin(), names.end(), m_random);
        for (const QString &name : std::as_const(names)) {
            if (!all && m_random.bounded(5) == 0)
                continue;
            const Carried one = a.carried.value(name), other = b.carried.value(name);
            const auto covers = [](const Carried &x, const Carried &y) {
                return std::all_of(y.writes.keyValueBegin(), y.writes.keyValueEnd(), [&](const auto &write) { return x.writes.value(write.first) >= write.second; });
            };
            if (covers(one, other) && covers(other, one))
                continue;
            moved = true;
            if (covers(one, other)) {
                take(b, name, one);
            } else if (covers(other, one)) {
                take(a, name, other);
            } else {
                // Both wrote it. The one that loses stays where it was written, under another name.
                const bool first = other.bytes.isEmpty() || (!one.bytes.isEmpty() && (m_random.bounded(4) == 0 ? m_random.bounded(2) == 0 : one.time > other.time));
                Carried winner = first ? one : other;
                const Carried &loser = first ? other : one;
                Device &at = first ? b : a;
                if (!loser.bytes.isEmpty() && loser.bytes != winner.bytes && name == kMain) {
                    ++conflicts;
                    const QString copy = QStringLiteral("Passwords.sync-conflict-20260102-%1-ABCDEF%2.kdbx").arg(++m_copies, 6, 10, QLatin1Char('0')).arg(numberOf(at));
                    take(at, copy, {loser.bytes, {{numberOf(at), 1}}, m_time});
                    tell(QStringLiteral("a conflict: what %1 wrote stays there as copy %2").arg(numberOf(at)).arg(m_copies));
                }
                for (auto it = loser.writes.cbegin(); it != loser.writes.cend(); ++it)
                    winner.writes[it.key()] = std::max(winner.writes.value(it.key()), it.value());
                take(a, name, winner);
                take(b, name, winner);
            }
            tell(QStringLiteral("%1 and %2 have the same %3").arg(numberOf(a)).arg(numberOf(b)).arg(name));
        }
        return moved;
    }
    void older(Device &one)
    {
        if (one.before.isEmpty())
            return;
        tick(one);
        const int at = m_random.bounded(int(one.before.size()));
        put(main(one), one.before.at(at));
        tell(QStringLiteral("%1 has the file of its run %2 again").arg(numberOf(one)).arg(at));
    }

    // It is seen when a login of it is older than it was at the last run, or when it lacks two or more. (One that lacks a single one looks like a login that was
    // deleted.)
    bool putBack(Device &one)
    {
        if (one.vaults.isEmpty())
            return false;
        tick(one);
        const QMap<QString, FakeVault::Kept> then = one.vaults.at(m_random.bounded(int(one.vaults.size()))), last = one.vaults.constLast(), now = one.vault.kept;
        one.vault.kept = then;
        // (somebody may save a login in it before the next run)
        const QString other = kind.many && m_random.bounded(3) == 0 ? login() : QString();
        QMap<QString, Item> had; // by name
        for (const FakeVault::Kept &kept : then) {
            if (isLogin(kept))
                had.insert(nameOf(kept.item.attributes), kept.item);
        }
        // (only what a run has ended with is known to the synchronisation: it can neither miss another login nor see that one is older than it was)
        QHash<QString, QJsonArray> known;
        for (const QJsonValue &pair : QJsonDocument::fromJson(bytesOf(one.folder + QStringLiteral("/state/sync.json"))).object().value(QStringLiteral("pairs")).toArray())
            known.insert(pair.toArray().at(1).toString(), pair.toArray());
        bool older = false;
        qsizetype lacks = 0, all = 0;
        for (const FakeVault::Kept &kept : last) {
            const QString name = nameOf(kept.item.attributes);
            if (!isLogin(kept) || name == other + QStringLiteral(" ana") || !known.contains(kept.item.id))
                continue;
            const Item &was = had.value(name);
            ++all;
            lacks += !had.contains(name);
            const QJsonArray pair = known.value(kept.item.id);
            older = older || (had.contains(name) && (was.changed < pair.at(2).toInteger() || (was.id != kept.item.id && was.made < pair.at(4).toInteger())));
        }
        if (!older && lacks < 2) {
            one.vault.kept = now;
            return false;
        }
        one.restored = true;
        restored.append(int(lacks * 100 / all));
        tell(QStringLiteral("%1 has the keyring of an earlier day again: %2 of %3 are missing").arg(numberOf(one)).arg(lacks).arg(all));
        if (!other.isEmpty())
            saveNow(one, other);
        return true;
    }

    Device &any(bool there)
    {
        const int away = kind.away ? kind.devices - 1 : -1;
        for (;;) {
            const int i = m_random.bounded(int(m_all.size()));
            if (!there || i != away || m_random.bounded(12) == 0)
                return *m_all[size_t(i)];
        }
    }
    void step()
    {
        Device &one = any(false);
        const int what = m_random.bounded(100);
        if (one.phone) {
            if (what < 50)
                write(one);
            else
                exchange(one, any(true), false);
        } else if (what < 25) {
            save(one);
        } else if (what < 32) {
            if (kind.late && m_random.bounded(3) == 0)
                removeMany(one);
            else
                remove(one);
        } else if (what < (kind.names ? 45 : 36)) {
            if (kind.renames)
                rename(one);
        } else if (what < 70) {
            run(one);
        } else if (what < 73) {
            if (kind.older)
                older(one);
        } else if (what < (kind.many ? 80 : 75)) {
            if (kind.restores && putBack(one))
                run(one);
        } else {
            exchange(any(true), any(true), false);
        }
    }

    // Nobody changes anything any more: how long until nothing moves.
    void settle()
    {
        tell(QStringLiteral("now everything is exchanged"));
        m_settling = true;
        for (turns = 1; turns <= 8; ++turns) {
            bool quiet = true;
            for (const auto &one : m_all) {
                if (one->phone)
                    continue;
                const QByteArray file = bytesOf(main(*one));
                const QMap<QString, QByteArray> had = logins(*one);
                run(*one);
                quiet = quiet && file == bytesOf(main(*one)) && had == logins(*one);
            }
            for (int i = 0; i < 2; ++i) {
                for (const auto &a : m_all) {
                    for (const auto &b : m_all)
                        quiet = !exchange(*a, *b, true) && quiet;
                }
            }
            if (quiet)
                return;
        }
        wrong.append(QStringLiteral("it does not settle"));
    }
    // Two passwords of one second, and an older file among those that were carried.
    bool areTwins(const QString &name, const QByteArray &a, const QByteArray &b) const
    {
        const QList<Save> saves = m_saves.value(name);
        const auto when = [&](const QByteArray &password) {
            const auto save = std::find_if(saves.cbegin(), saves.cend(), [&](const Save &one) { return one.password == password; });
            return save == saves.cend() ? 0 : save->time;
        };
        return kind.ties && kind.older && when(a) > 0 && when(a) == when(b);
    }
    void judge()
    {
        const QMap<QString, QByteArray> end = logins(*m_all[0]);
        const auto file = opened(bytesOf(main(*m_all[0])));
        // What an entry said before it had a password that a Vault without one would change: such a Vault still says it, under the name of then.
        // (A history of two versions may not have it any more: then the site tells.)
        QSet<QByteArray> earlier;
        QSet<QString> unfit, still;
        for (const kdbx::Place &place : kdbx::places(*file)) {
            if (!place.usable || grassfield::apps::keptByText(kdbx::field(*place.entry, kdbx::kPassword)))
                continue;
            unfit.insert(nameOf(*place.entry).section(QLatin1Char(' '), 0, 0));
            still.insert(unfitOf(nameOf(*place.entry), kdbx::field(*place.entry, kdbx::kPassword)));
            const kdbx::Node *history = place.entry->child(L("History"));
            for (size_t i = 0; history && i < history->children.size(); ++i)
                earlier.insert(kdbx::field(*history->children[i], kdbx::kPassword));
        }
        for (const auto &one : m_all) {
            const QMap<QString, QByteArray> has = one->phone ? end : logins(*one);
            if (has == end)
                continue;
            QStringList what, names = end.keys() + has.keys();
            names.removeDuplicates();
            for (const QString &name : std::as_const(names)) {
                if (one->vault.text && (!grassfield::apps::keptByText(end.value(name)) || (!end.contains(name) && (earlier.contains(has.value(name)) || (kind.brief && unfit.contains(name.section(QLatin1Char(' '), 0, 0)))))))
                    continue; // (such a Vault has it as a browser saved it there, or an earlier one, or none)
                // (what it made of one that no file has stays there, whatever it has since: nobody can tell that password)
                if (one->plain && !end.contains(name) && isLeftOf(lostOf(name), has.value(name)))
                    continue;
                // (a file from before has not the name that the login got here, and nobody sends the name alone)
                if (one->vault.text && kind.older && kind.renames && !end.contains(name) && still.contains(unfitOf(name, has.value(name))))
                    continue;
                // (a run that ended had to take this item away, and it got another name before the next one: a login that nobody knows, with what the Vault made of it)
                if (one->vault.text && kind.ends && kind.renames && madeOf(has.value(name)).contains(end.value(name)))
                    continue;
                if (areTwins(name, has.value(name), end.value(name)))
                    twins += has.value(name) != end.value(name);
                else if (has.value(name) != end.value(name))
                    what.append(QStringLiteral("%1 is %2, not %3").arg(name, QString::fromUtf8(has.value(name, "nothing")), QString::fromUtf8(end.value(name, "nothing"))));
            }
            if (!what.isEmpty())
                wrong.append(QStringLiteral("differs: device %1: %2").arg(numberOf(*one)).arg(what.join(QLatin1String(", "))));
        }
        QMap<QString, QByteArrayList> there;
        QMap<QString, int> own; // with a note, or an address that is more than the site: somebody made it
        for (const kdbx::Place &place : kdbx::places(*file)) {
            if (!place.usable)
                continue;
            there[nameOf(*place.entry)].append(kdbx::field(*place.entry, kdbx::kPassword));
            own[nameOf(*place.entry)] += !kdbx::field(*place.entry, kdbx::kNotes).isEmpty() || kind.accounts;
        }
        for (auto it = there.cbegin(); it != there.cend(); ++it) {
            if (it->size() > std::max(1, own.value(it.key())))
                wrong.append(QStringLiteral("double: %1 is %2 times in the file").arg(it.key()).arg(it->size()));
        }
        QMap<QString, QByteArray> filed;
        for (auto it = there.cbegin(); it != there.cend(); ++it)
            filed.insert(it.key(), areTwins(it.key(), it->first(), end.value(it.key())) ? end.value(it.key()) : it->first());
        if (wrong.isEmpty() && std::all_of(there.cbegin(), there.cend(), [](const QByteArrayList &one) { return one.size() == 1; }) && filed != end)
            wrong.append(QStringLiteral("differs: the file"));
        // A new name is no new password: the newest one that was saved for a site is still the password of one of its logins.
        if (kind.renames && !kind.clocks && !kind.restores && !kind.accounts && !kind.older && !kind.ends && !kind.brief) {
            QMap<QString, QList<Save>> bySite;
            const auto siteOf = [](const QString &name) { return name.section(QLatin1Char(' '), 0, 0); };
            for (auto it = m_saves.cbegin(); it != m_saves.cend(); ++it) {
                for (const Save &save : *it) {
                    if (!save.renamed && !m_lost.value(it.key()).contains(save.password))
                        bySite[siteOf(it.key())].append(save);
                }
            }
            for (auto it = bySite.cbegin(); it != bySite.cend(); ++it) {
                const qint64 newest = std::max_element(it->cbegin(), it->cend(), [](const Save &a, const Save &b) { return a.time < b.time; })->time;
                bool there = false;
                QByteArray last;
                for (const Save &save : *it) {
                    if (save.time < newest - (kind.ties ? 3 : 0))
                        continue;
                    last = save.password;
                    there = there || wasDeleted(save.password, true);
                    for (auto one = end.cbegin(); one != end.cend(); ++one)
                        there = there || (siteOf(one.key()) == it.key() && *one == save.password);
                }
                // (a later one that its Vault changed while a run was reading it has come after all)
                for (auto saves = m_saves.cbegin(); saves != m_saves.cend(); ++saves) {
                    for (const Save &save : *saves) {
                        for (auto one = end.cbegin(); one != end.cend(); ++one)
                            there = there || (save.time >= newest && !save.renamed && siteOf(saves.key()) == it.key() && siteOf(one.key()) == it.key() && *one == save.password);
                    }
                }
                if (!there)
                    wrong.append(QStringLiteral("a new name: %1 of %2 is not a password any more").arg(QString::fromLatin1(last), it.key()));
            }
        }
        // With clocks that differ the newest is what the dates say, a new name is another login, the second account of a site takes the place of the first one,
        // and a keyring from before has not what was saved since and has what was deleted: that they are the same everywhere, and that no run loses anything, is all.
        if (kind.clocks || kind.renames || kind.restores || kind.accounts)
            return;
        for (auto it = m_saves.cbegin(); it != m_saves.cend(); ++it) {
            const QByteArray left = end.value(it.key());
            if (m_untold.value(it.key()).contains(left)) {
                ++untold;
                continue;
            }
            // (without: what a Vault without a password changed, and no file on that device had any more)
            const QSet<QByteArray> lost = m_lost.value(it.key());
            bool deleted = false;
            const auto isRight = [&](const QSet<QByteArray> &without) {
                qint64 newest = 0, inVault = 0;
                for (const Save &save : *it) {
                    if (isLeftOf(without, save.password))
                        continue;
                    newest = std::max(newest, save.time);
                    const bool seen = std::any_of(m_all.cbegin(), m_all.cend(), [&](const auto &one) { return one->seen.value(it.key()).contains(save.password); });
                    inVault = seen ? std::max(inVault, save.time) : inVault;
                }
                QSet<QByteArray> best;
                for (const Save &save : *it) {
                    // (two of one second: the one or the other, and the date of the one that stays is a second later)
                    if (!isLeftOf(without, save.password) && (save.time >= newest - (kind.ties ? 3 : 0) || (kind.phone && kind.older && save.time == inVault)))
                        best.insert(save.password);
                }
                bool known = false;
                deleted = false;
                for (const Deletion &one : m_deletions.value(it.key())) {
                    const bool all = one.phone && one.time >= newest;
                    deleted = deleted || all || one.seen.intersects(best);
                    known = known || (one.seen.intersects(best) && one.seen.contains(left));
                }
                return left.isEmpty() ? deleted : best.contains(left) || (deleted && (!known || kind.older));
            };
            if (!(!lost.isEmpty() && (isLeftOf(lost, left) || isRight(lost))) && !isRight({}))
                wrong.append(QStringLiteral("not the newest: %1 is %2").arg(it.key(), left.isEmpty() ? QStringLiteral("gone") : QString::fromLatin1(left)));
            back += deleted && !left.isEmpty();
        }
    }

    static constexpr qint64 kStart = 1767090000;
    QRandomGenerator m_random;
    QString m_folder;
    bool m_told;
    qint64 m_time = kStart;
    int m_passwords = 0, m_copies = 0;
    bool m_settling = false;
    QHash<QByteArray, Said> m_said;
    QHash<QByteArray, QSet<QByteArray>> m_over; // password -> those that took its place: in a Vault, or in an entry that has it in its history
    std::vector<std::unique_ptr<Device>> m_all;
    QMap<QString, QList<Save>> m_saves;
    QMap<QString, QList<Deletion>> m_deletions;
    QMap<QString, QSet<QByteArray>> m_lost; // login -> what a Vault without a password changed, and no file on that device has
    QMap<QString, QSet<QByteArray>> m_untold; // login -> what a run wrote that nothing tells from a password that was saved
};

// Rounds where one rule of the synchronisation is needed that few others ask for.
constexpr quint32 kFound[] = {1, 749, 220076, 1002878}, kFoundEarlier[] = {3788, 310095}, kFoundPlain[] = {700079, 4001575, 5500288, 10000394, 10001598, 10003196, 11001444, 11001465, 20261326}, kFoundNames[] = {90010, 90047, 90099, 90326},
                  kFoundPlainNames[] = {90018, 90090, 90145, 90172};
constexpr int kRounds = 150, kRestores = 40, kFewest = 25;
constexpr qint64 kLong = 30'000; // ms

// `restores`: with tens of logins, and the keyring of an earlier day time and again.
// `plain`: with a Vault that has no password.
// `names`: with other names for logins, time and again.
void simulate(const QList<quint32> &found, int usual, bool restores, bool plain = false, bool names = false)
{
    // (in memory where that can be: each run writes and flushes three files)
    const QString shared = QStringLiteral("/dev/shm");
    QTemporaryDir dir(QFileInfo(shared).isWritable() ? shared + QStringLiteral("/gf-sync-XXXXXX") : QDir::tempPath() + QStringLiteral("/gf-sync-XXXXXX"));
    ASSERT_TRUE(dir.isValid());
    const QByteArray data = qgetenv("XDG_DATA_HOME");
    qputenv("XDG_DATA_HOME", QFile::encodeName(dir.filePath(QStringLiteral("data")))); // (the Trash)

    const quint32 first = qEnvironmentVariableIsSet("GF_SYNC_SEED") ? qEnvironmentVariable("GF_SYNC_SEED").toUInt() : 20261230;
    const bool asked = qEnvironmentVariableIsSet("GF_SYNC_ROUNDS");
    const int rounds = asked ? qEnvironmentVariableIntValue("GF_SYNC_ROUNDS") : usual;
    ASSERT_GT(rounds, 0);
    QElapsedTimer clock;
    clock.start();
    const bool find = qEnvironmentVariableIsSet("GF_SYNC_FIND");
    QList<quint32> seeds;
    if (!qEnvironmentVariableIsSet("GF_SYNC_SEED"))
        seeds.append(found);
    for (int i = 0; i < rounds; ++i)
        seeds.append(first + quint32(i));
    int played = 0, runs = 0, conflicts = 0, back = 0, turns = 0, ends = 0, questions = 0, late = 0, again = 0, untold = 0, twins = 0;
    QList<int> restored;
    quint32 longest = 0;
    QMap<QString, int> kinds;
    QStringList bad;
    for (int i = 0; i < seeds.size() && !(find && !bad.isEmpty()) && (asked || i < kFewest || clock.elapsed() < kLong); ++i, ++played) {
        const quint32 seed = seeds.at(i);
        const QString folder = dir.filePath(QString::number(i));
        QDir().mkpath(dir.filePath(QStringLiteral("data")));
        {
            World world(seed, folder, rounds == 1, restores, plain, names);
            world.play();
            runs += world.runs, conflicts += world.conflicts, back += world.back, ends += world.ends, questions += world.questions, late += world.late, again += world.again, untold += world.untold, twins += world.twins;
            restored += world.restored;
            if (world.turns > turns)
                turns = world.turns, longest = seed;
            QSet<QString> of;
            for (const QString &what : std::as_const(world.wrong))
                of.insert(what.section(QLatin1Char(':'), 0, 0));
            for (const QString &what : std::as_const(of))
                ++kinds[what];
            if (!world.wrong.isEmpty())
                bad.append(QStringLiteral("seed %1: %2").arg(seed).arg(world.wrong.join(QStringLiteral("; ")).left(400)));
        }
        QDir(folder).removeRecursively();
        QDir(dir.filePath(QStringLiteral("data"))).removeRecursively();
    }
    std::printf("%d of %d rounds from seed %u: %d runs (%d that did not end), %d conflicts, %d keyrings of an earlier day, %d questions, %d deleted logins came back, quiet after %d turns at most (seed %u), %lld ms\n", played, int(seeds.size()), first, runs, ends, conflicts, int(restored.size()), questions, back, turns, longest, static_cast<long long>(clock.elapsed()));
    if (restores && !restored.isEmpty())
        std::printf("  those keyrings lacked %d to %d percent of the logins\n", *std::min_element(restored.cbegin(), restored.cend()), *std::max_element(restored.cbegin(), restored.cend()));
    if (restores)
        std::printf("  before %d answers the keyring or the file was another one, and %d of them left a question about others\n", late, again);
    if (twins > 0)
        std::printf("  %d logins have one of two passwords of one second on one device, and the other one on another\n", twins);
    if (untold > 0)
        std::printf("  %d logins have a password that a run that ended had written, and that no entry had any more\n", untold);
    for (auto it = kinds.cbegin(); it != kinds.cend(); ++it)
        std::printf("  %s: %d rounds\n", qPrintable(it.key()), *it);
    EXPECT_TRUE(bad.isEmpty()) << bad.size() << " rounds\n" << qPrintable(bad.mid(0, 12).join(QLatin1Char('\n')));
    if (data.isNull())
        qunsetenv("XDG_DATA_HOME");
    else
        qputenv("XDG_DATA_HOME", data);
}

} // namespace

TEST(SyncSimulation, TheSameEverywhere)
{
    simulate(QList<quint32>(std::begin(kFound), std::end(kFound)), kRounds, false);
}

TEST(SyncSimulation, TheKeyringOfAnEarlierDay)
{
    simulate(QList<quint32>(std::begin(kFoundEarlier), std::end(kFoundEarlier)), kRestores, true);
}

TEST(SyncSimulation, OtherNames)
{
    simulate(QList<quint32>(std::begin(kFoundNames), std::end(kFoundNames)), kRestores, false, false, true);
}

TEST(SyncSimulation, OtherNamesInAVaultWithoutAPassword)
{
    simulate(QList<quint32>(std::begin(kFoundPlainNames), std::end(kFoundPlainNames)), kRestores, false, true, true);
}

TEST(SyncSimulation, AVaultWithoutAPassword)
{
    simulate(QList<quint32>(std::begin(kFoundPlain), std::end(kFoundPlain)), kRestores, false, true);
}
