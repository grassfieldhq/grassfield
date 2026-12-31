#include "syncplan.h"

#include "kdbxentries.h"
#include "vaulttext.h"

#include <QUrl>

#include <algorithm>
#include <utility>

namespace passwords {

namespace {

// Two logins are one when these are the same.
QString keyOf(const QString &profile, const QString &site, const QString &user)
{
    return profile + QLatin1Char('\n') + site + QLatin1Char('\n') + user;
}

QString keyOf(const Entry &item)
{
    return keyOf(item.profile, siteOf(item.site), item.user);
}

QString keyOf(const FileLogin &login)
{
    return keyOf(login.profile, login.site, login.user);
}

QString text(const kdbx::Node &entry, QLatin1StringView key)
{
    return QString::fromUtf8(kdbx::field(entry, key));
}

QString keyOf(const kdbx::Node &version)
{
    return keyOf(text(version, kdbx::kProfile), siteOf(text(version, kdbx::kUrl)), text(version, kdbx::kUser));
}

// What an entry says, then what it said.
QList<const kdbx::Node *> versionsOf(const kdbx::Node &entry)
{
    QList<const kdbx::Node *> out{&entry};
    if (const kdbx::Node *history = entry.child(QLatin1StringView("History"))) {
        for (const auto &one : history->children)
            out.append(one.get());
    }
    return out;
}

// What an address says after the site: "" for the site alone.
QString pathOf(const kdbx::Node &entry)
{
    QString url = text(entry, kdbx::kUrl).trimmed();
    const qsizetype scheme = url.indexOf(QLatin1String("://"));
    url = url.mid(scheme < 0 ? 0 : scheme + 3);
    const auto path = std::find_if(url.cbegin(), url.cend(), [](QChar c) { return c == QLatin1Char('/') || c == QLatin1Char('?') || c == QLatin1Char('#'); });
    url = url.mid(path - url.cbegin());
    while (url.endsWith(QLatin1Char('/')))
        url.chop(1);
    return url;
}

} // namespace

std::optional<FileLogin> loginOf(const QString &uuid, kdbx::Node *entry)
{
    FileLogin out{uuid, siteOf(text(*entry, kdbx::kUrl)), text(*entry, kdbx::kUser), text(*entry, kdbx::kProfile), kdbx::changedAt(*entry), entry, kdbx::placedAt(*entry)};
    QString password = text(*entry, kdbx::kPassword);
    // A field that names another entry's ({REF:P@I:…}) means nothing without the program that wrote it.
    const auto refers = [](const QString &text) { return text.contains(QLatin1String("{REF:"), Qt::CaseInsensitive); };
    Entry login;
    const bool usable = !uuid.isEmpty() && !out.site.isEmpty() && !password.isEmpty() && keepable(password, kMaxPassword) && keepableUser(out.user) && keepableUser(out.profile) && !refers(password)
        && !refers(out.user) && entryOf({{}, loginAttributes(out.site, out.user), {}, 0, false}, &login);
    wipe(password);
    return usable ? std::optional(out) : std::nullopt;
}

SyncPlan::SyncPlan(kdbx::File &file, const QList<Entry> &items, const QList<Pair> &pairs, qint64 now, Gone gone, bool older, const QList<Pair> &begun, bool plain)
    : m_file(file)
    , m_now(now)
    , m_older(older)
    , m_plain(plain)
{
    QHash<QString, Entry> all;
    // Two items may be one login (two programs that name it with other attributes): the newest one is it.
    QHash<QString, QString> standsFor;
    for (const Entry &item : items) {
        all.insert(item.id, item);
        // (a name that no XML holds stays here)
        if (item.kind != QLatin1String("login") || !kdbx::writable(item.user) || !kdbx::writable(item.profile))
            continue;
        const QString key = keyOf(item), other = m_items.value(key);
        const bool newer = other.isEmpty() || m_here.value(other).item.changed < item.changed;
        if (!other.isEmpty())
            standsFor.insert(newer ? other : item.id, newer ? item.id : other);
        if (newer) {
            m_here.remove(other);
            m_here[item.id].item = item;
            m_items.insert(key, item.id);
        }
    }
    for (auto it = standsFor.cbegin(); it != standsFor.cend(); ++it) {
        QString item = it.value();
        while (standsFor.contains(item))
            item = standsFor.value(item);
        m_same.insert(item, it.key());
    }
    read();
    m_gone = kdbx::gone(file);

    // The item of a pair is the one it was made with, or it has the name of the entry, which makes them one login whatever its number was.
    const auto itself = [&](const Pair &pair) {
        const auto item = all.constFind(pair.item);
        const auto login = m_logins.constFind(pair.uuid);
        return item != all.constEnd() && ((pair.itemMade > 0 && item->made == pair.itemMade) || (login != m_logins.constEnd() && keyOf(*item) == keyOf(*login)));
    };

    // (an item is its number and when it was made)
    const auto itemOf = [](const Pair &pair) { return pair.item + QLatin1Char(' ') + QString::number(pair.itemMade); };
    QSet<QString> tookAway; // the items that a run that did not end removed for the file
    QSet<qint64> begunAt;
    for (const Pair &pair : begun) {
        if (pair.uuid.isEmpty()) {
            tookAway.insert(itemOf(pair));
            continue;
        }
        m_begun.insert(pair.uuid, pair);
        if (!pair.item.isEmpty())
            m_begun.insert(pair.item, pair);
        else
            m_added.insert(pair.entryChanged);
        begunAt.insert(pair.entryChanged);
    }
    for (auto login = m_logins.cbegin(); login != m_logins.cend() && !begunAt.isEmpty(); ++login) {
        for (const kdbx::Node *version : versionsOf(*login->entry)) {
            if (begunAt.contains(kdbx::changedAt(*version)))
                m_said.insert(keyOf(*version), {login.key(), kdbx::changedAt(*version)});
        }
    }

    // `doubtful`: traces too, of a Vault that was taken for another one; `answered`: those that a question named; `later`: deleted on both sides, there up to an
    // earlier version than the one that was known here
    QList<Pair> fromVault, traces, doubtful, answered, later;
    QList<qint64> missing; // of the pairs, not in the Vault: when their items were made
    qint64 latest = 0; // the last thing that is known to have happened in this Vault, of those that are there
    QSet<QString> met, namedHere;
    int left = 0; // of the pairs, in the Vault
    bool fileAsked = false, vaultAsked = false;
    bool before = false; // a login is older than it was: the Vault itself is one from before
    for (Pair pair : pairs) {
        const bool same = itself(pair), asked = std::exchange(pair.asked, false), named = std::exchange(pair.named, false) && gone == Gone::Delete;
        left += same;
        if (same) {
            while (standsFor.contains(pair.item)) {
                pair.item = standsFor.value(pair.item);
                pair.itemChanged = Pair::kSaved;
            }
            const auto here = m_here.find(pair.item);
            // (one item, one entry)
            if (here == m_here.end() || here->known || met.contains(pair.uuid))
                continue;
            met.insert(pair.uuid);
            // (kept under the name of before while its entry got another one, and saved under it since: that is another login, and what is known is of the entry)
            const auto own = m_logins.constFind(pair.uuid);
            if (pair.apart && pair.itemChanged > Pair::kSaved && here->item.changed > pair.itemChanged && own != m_logins.constEnd() && keyOf(*own) != keyOf(here->item))
                continue;
            here->known = true;
            here->old = here->item.changed < pair.itemChanged;
            here->moved = here->item.changed > pair.itemChanged;
            // (the last time it was gone from here, and it is there again as it was: another keyring took the place of that one)
            before = before || here->old || (asked && m_logins.contains(pair.uuid));
            // (one that was saved again since proves nothing of its change, which may be of today in a keyring of an earlier day; but it was there when it was made)
            latest = std::max(latest, !here->moved ? here->item.changed : here->item.made == pair.itemMade ? here->item.made : 0);
            pair.asked = asked;
            if (named)
                namedHere.insert(pair.item);
            here->pair = pair;
            continue;
        }
        // Deleted here. What changed there since stays, and comes back; a login that was saved again under that name meets the entry below.
        const auto login = m_logins.constFind(pair.uuid);
        if (login != m_logins.constEnd() && m_items.contains(keyOf(*login))) {
            // (an item of that name which is older than the one that was known, or whose last change was before that one's: the one that was known came after it)
            Here &here = m_here[m_items.value(keyOf(*login))];
            const bool earlier = here.item.changed < pair.itemChanged; // (and not saved again since)
            before = before || earlier || here.item.made < pair.itemMade;
            here.later = earlier ? std::max(here.later, pair.entryChanged) : here.later;
            continue;
        }
        // (one that is gone there too tells as much of this Vault as the others: its entry may have become one with another)
        missing.append(pair.itemMade);
        if (tookAway.contains(itemOf(pair)) || (login == m_logins.constEnd() && isThere(pair.uuid)))
            continue;
        if (login == m_logins.constEnd() && m_gone.contains(pair.uuid)) {
            if (!asked && m_gone.value(pair.uuid) <= std::max(pair.entryChanged, pair.entryPlaced))
                later.append(pair);
            continue;
        }
        if (login == m_logins.constEnd()) {
            (named ? answered : asked ? doubtful : traces).append(pair);
        } else if (m_logins.value(m_newest.value(keyOf(*login))).changed <= pair.entryChanged) {
            pair.named = named;
            fromVault.append(pair);
            vaultAsked = vaultAsked || asked;
        }
    }

    // Deleted there, up to what is known of it: one in the recycle bin says which version somebody put there, and it may be one from before the last.
    const auto isDeleted = [&](const Pair &pair) {
        const kdbx::Node *binned = m_places.value(pair.uuid).entry;
        return m_gone.value(pair.uuid) > std::max(pair.entryPlaced, pair.entryChanged) && (!binned || kdbx::changedAt(*binned) >= pair.entryChanged);
    };
    QStringList fromFile;
    for (auto here = m_here.begin(); here != m_here.end(); ++here) {
        if (!here->known)
            continue;
        const Pair &pair = here->pair;
        const auto login = m_logins.constFind(pair.uuid);
        const QString newest = m_newest.value(keyOf(here->item));
        if (login != m_logins.constEnd()) {
            here->elsewhere = keyOf(*login) != keyOf(here->item);
            // (not when the entry was changed there after that: it keeps its name)
            if (here->elsewhere && pair.itemChanged <= Pair::kSaved && std::max(here->item.changed, pair.entryChanged + 1) > login->changed)
                m_left.insert(pair.uuid);
            // (a Vault that had no password then, and has one now, may have made another one of it, which no date tells)
            const bool sure = plain || grassfield::apps::keptByText(kdbx::field(*login->entry, kdbx::kPassword));
            if (sure && !here->moved && !here->old && newest == pair.uuid && login->changed == pair.entryChanged && login->placed >= pair.entryPlaced && !kdbx::isOfOneSecond(*login->entry))
                here->fate = Here::Quiet;
        } else if (isThere(pair.uuid)) {
            // Its entry has no address or no password any more.
            if (newest.isEmpty() && !here->moved)
                here->fate = Here::Keep;
        } else {
            // Deleted there, and the login did not change here since. An entry that is only missing (an older copy of the file came back) was not deleted,
            // nor one that was seen there, or changed, after its deletion.
            here->deleted = !older && !here->moved && isDeleted(pair);
            if (here->deleted && newest.isEmpty()) {
                fromFile.append(here.key());
                fileAsked = fileAsked || pair.asked;
            }
        }
    }

    // Most of them at once is more often a file that went wrong than a wish. A question that waits still waits when other logins came meanwhile. (Those that are
    // on neither side are none that both had.)
    const bool many = fromFile.size() > kMany && fromFile.size() * 2 > pairs.size() - traces.size() - doubtful.size();
    const bool askFile = gone == Gone::Delete || (gone == Gone::Ask && (fileAsked || many));
    for (const QString &item : std::as_const(fromFile)) {
        Here &here = m_here[item];
        const bool waits = askFile && !namedHere.contains(item);
        goneFromFile += waits;
        here.pair.asked = here.pair.named = waits;
        here.deleted = gone != Gone::Restore;
        here.back = !here.deleted;
        here.fate = waits ? Here::Wait : here.deleted ? Here::Go : Here::Compare;
    }
    // The Vault does not say what was deleted in it: a login is there or it is not, and one that is made again, or comes from an earlier day, lacks some too.
    // It is taken for such a one, however few they are, when nothing that was known is in it, when a login is older than it was, or when two at least of those
    // that are missing were made after the last change of what is left. (Another one may have been deleted since that keyring came.) And many that are missing
    // are asked about, whichever they are.
    const bool since = std::count_if(missing.cbegin(), missing.cend(), [&](qint64 made) { return made > latest; }) > 1;
    const bool other = left == 0 || before || since || missing.size() > kMany;
    const bool askVault = gone == Gone::Delete || (gone == Gone::Ask && (vaultAsked || other));
    for (Pair &pair : fromVault) {
        if (askVault && !pair.named) {
            ++goneFromVault;
            pair.asked = pair.named = true;
            settled.append(pair);
            m_held.insert(keyOf(m_logins.value(pair.uuid)));
        } else if (gone != Gone::Restore) {
            m_leaveFile.append(pair);
        }
    }
    // What is in neither of the two was deleted here all the same, unless the Vault is such a one: then it is asked about once the file has it again, though
    // what told that Vault from the one before is put right by this run.
    if (gone != Gone::Restore && (other || vaultAsked || goneFromVault > 0))
        doubtful += std::exchange(traces, {});
    else if (gone != Gone::Restore)
        traces += later;
    traces += answered;
    // (nobody was shown them, so an answer to delete is not for them)
    if (gone != Gone::Restore) {
        for (Pair &pair : doubtful) {
            pair.asked = true;
            settled.append(pair);
        }
        m_traces = traces;
    } else {
        for (const Pair &pair : traces + doubtful)
            letGo.insert(pair.uuid);
    }
}

SyncPlan::~SyncPlan()
{
    for (Write &write : writes)
        wipe(write.secret);
}

// Of the entries that have one name the newest one stands for all, and every device takes the same one.
bool SyncPlan::isLater(const FileLogin &a, const FileLogin &b)
{
    const int one = kdbx::compare(*a.entry, *b.entry);
    return one != 0 ? one > 0 : a.uuid > b.uuid;
}

void SyncPlan::read()
{
    m_logins.clear();
    m_newest.clear();
    m_places.clear();
    m_several.clear();
    QHash<QString, QString> paths; // name -> what the addresses that have one say after the site
    for (const kdbx::Place &place : kdbx::places(m_file)) {
        // (a number that is there twice: the one that is not in the bin)
        if (const auto known = m_places.constFind(place.uuid); known == m_places.constEnd() || (known->binned && !place.binned))
            m_places.insert(place.uuid, place);
        const auto login = place.usable ? loginOf(place.uuid, place.entry) : std::nullopt;
        if (!login)
            continue;
        QString &newest = m_newest[keyOf(*login)];
        if (newest.isEmpty() || isLater(*login, m_logins.value(newest)))
            newest = place.uuid;
        m_logins.insert(place.uuid, *login);
        if (const QString path = pathOf(*place.entry); !path.isEmpty()) {
            QString &known = paths[keyOf(*login)];
            if (!known.isEmpty() && known != path)
                m_several.insert(keyOf(*login));
            known = path;
        }
    }
}

bool SyncPlan::isThere(const QString &uuid) const
{
    const auto place = m_places.constFind(uuid);
    return place != m_places.constEnd() && !place->binned;
}

// Two entries are one login when they have the same name. Where a person has several accounts of one site under one user name (/photos and /mail), only the
// addresses tell them apart, and each address is a login of its own in the file. (The Vault, which knows the site only, has the newest one.)
QString SyncPlan::accountOf(const FileLogin &login) const
{
    const QString name = keyOf(login);
    return m_several.contains(name) ? name + QLatin1Char('\n') + pathOf(*login.entry) : name;
}

// The entry that has the name of a login. One whose own login got another name here has its name no more: what took it since is a login of its own.
QString SyncPlan::newestFor(const Here &here) const
{
    const QString uuid = m_newest.value(keyOf(here.item));
    return !here.known && m_left.contains(uuid) ? QString() : uuid;
}

QStringList SyncPlan::needed() const
{
    QStringList out;
    for (auto here = m_here.cbegin(); here != m_here.cend(); ++here) {
        if (here->fate == Here::Compare)
            out.append(here.key());
    }
    return out;
}

void SyncPlan::run(const QHash<QString, QByteArray> &given)
{
    QHash<QString, QByteArray> secrets = given;
    QStringList others; // those that are not what the Vault gave
    for (auto here = m_here.begin(); here != m_here.end(); ++here) {
        if (here->fate != Here::Compare)
            continue;
        const auto secret = secrets.find(here.key());
        if (secret != secrets.end()) {
            *secret = asInFile(*here, *secret);
            if (here->altered || here->behind)
                others.append(here.key());
        }
        // (nobody can tell the password from what the Vault made of it: an entry that is only missing stays so, another device may have it)
        if (here->lost && !here->altered && !here->back) {
            here->fate = Here::Keep;
            continue;
        }
        // (it went away while the passwords were read; or no browser would fill it from the file: an empty password, one on two lines)
        if (secret == secrets.constEnd() || secret->isEmpty() || !kdbx::writable(QString::fromUtf8(*secret)))
            here->fate = Here::Leave;
        else if (!here->lost || here->back || here->moved)
            meet(*here, *secret);
    }
    leaveFile();
    // (the file is of now again: what is deleted in it from now on is news)
    if (m_older && fileChanged)
        kdbx::touch(m_file, m_now);
    fold();
    follow(secrets, given);
    for (const QString &item : std::as_const(others))
        wipe(secrets[item]);
}

// What the Vault had, when it made another password of it (keptByText()), and what is news in it. Nothing goes away for that: what a person may have typed is in
// the history of the entry before anything takes its place.
QByteArray SyncPlan::asInFile(Here &here, const QByteArray &secret)
{
    const Pair &pair = here.pair;
    const auto own = here.known ? m_logins.constFind(pair.uuid) : m_logins.constEnd(), newest = m_logins.constFind(newestFor(here));
    QList<kdbx::Node *> entries;
    for (const auto &login : {own, newest}) {
        if (login != m_logins.constEnd() && !entries.contains(login->entry))
            entries.append(login->entry);
    }
    const auto isMadeOf = [&](const QByteArray &password) { return !grassfield::apps::keptByText(password) && grassfield::apps::madeByText(password, secret); };

    // An item that did not change since the last time, or its name alone, has what the file said then: the version of that very date, and no other one that looks
    // like it. (A Vault that has a password now changes nothing any more, but still has what it made before.)
    if (here.known && !here.old && (!here.moved || pair.isRenamed(here.item))) {
        QByteArray out = secret;
        bool found = false, dated = false, earlier = false; // (what a password that the entry has under another date may have become)
        // (one in the recycle bin says it as well: what changed here since comes out of there)
        QList<const kdbx::Node *> all(entries.cbegin(), entries.cend());
        if (const kdbx::Node *binned = own == m_logins.constEnd() ? m_places.value(pair.uuid).entry : nullptr)
            all.prepend(binned);
        for (const kdbx::Node *entry : std::as_const(all)) {
            for (const kdbx::Node *version : versionsOf(*entry)) {
                earlier = earlier || isMadeOf(kdbx::field(*version, kdbx::kPassword));
                const QByteArray password = kdbx::changedAt(*version) == pair.entryChanged && !here.altered ? kdbx::field(*version, kdbx::kPassword) : QByteArray();
                dated = dated || !password.isEmpty();
                found = found || (!password.isEmpty() && password == secret);
                here.altered = here.altered || (!password.isEmpty() && isMadeOf(password));
                if (here.altered && !password.isEmpty())
                    out = password;
            }
        }
        here.lost = !here.altered && !found && (pair.unfit || (m_plain && secret.isEmpty())) && (earlier || grassfield::apps::keptByText(secret));
        // (the app gave it another name, and the file had another password on that date: this one was saved just before, which the app had not seen, or in that very
        // second. A file that keeps too few versions says nothing of it. The state of rc22 says another name of any that a person saved.)
        if (here.moved && (dated || pair.itemChanged == Pair::kRenamed) && !here.altered && !found && !here.lost)
            return secret;
        // What the file has now is as good as anything then. And a new name alone does not bring an older password back.
        here.behind = here.moved && own != m_logins.constEnd() && own->changed > pair.entryChanged && kdbx::field(*own->entry, kdbx::kPassword) != out;
        if (!entries.isEmpty() && (here.lost || here.behind)) {
            kdbx::Node &entry = *entries.constFirst();
            // (nor is it lost when the file does not say it any more)
            if (!here.altered && !found && !secret.isEmpty() && !kdbx::holds(entry, secret))
                remember(here, entry, secret, pair.entryChanged);
            here.said = pair.entryChanged;
            here.altered = here.altered || here.lost;
            out = kdbx::field(entry, kdbx::kPassword);
        }
        return out;
    }

    // One that was saved since, or that is of an earlier day. It is the one of the file only when this Vault would make it of what the entry says now, or said in
    // the days of that Vault. (A person who leaves out the space at the start of a password meant to.)
    const bool old = here.old || here.later > 0;
    for (kdbx::Node *entry : m_plain ? entries : QList<kdbx::Node *>()) {
        for (const kdbx::Node *version : versionsOf(*entry)) {
            const QByteArray password = version == entry || old ? kdbx::field(*version, kdbx::kPassword) : QByteArray();
            if (!(old || password.contains('\\')) || !isMadeOf(password))
                continue;
            if (!secret.isEmpty() && !kdbx::holds(*entry, secret))
                remember(here, *entry, secret, kdbx::changedAt(*entry) - 1);
            here.altered = true;
            return password;
        }
    }
    // (no password at all is what such a Vault leaves of one, and nobody's)
    here.altered = m_plain && secret.isEmpty() && !entries.isEmpty();
    return here.altered ? kdbx::field(*entries.constFirst(), kdbx::kPassword) : secret;
}

// What the Vault says of a login, in the file: as the entry when it is the later one, else in its history.
void SyncPlan::meet(Here &here, const QByteArray &secret)
{
    const Entry &item = here.item;
    const Pair &pair = here.pair;
    const auto own = here.known ? m_logins.constFind(pair.uuid) : m_logins.constEnd();
    const QString newest = newestFor(here);
    std::optional<FileLogin> login;
    // A run that did not end had begun to write an entry here, and what is here is what that entry said then: nothing changed here since. (The entry may have
    // become one with another since: then that one has it in its history.)
    const auto isAsBegun = [&](const QString &uuid, qint64 changed, std::optional<qint64> placed) {
        login = m_logins.value(uuid);
        here.known = true, here.moved = false, here.old = false, here.deleted = false;
        here.elsewhere = keyOf(*login) != keyOf(item);
        here.pair = {uuid, item.id, item.changed, changed, item.made, placed.value_or(login->placed)};
    };
    for (const QString &uuid : {newest, here.known ? pair.uuid : QString()}) {
        const auto entry = m_logins.constFind(uuid);
        const QList<Pair> all = entry != m_logins.constEnd() ? m_begun.values(uuid) + m_begun.values(item.id) : QList<Pair>();
        const auto begun = std::find_if(all.cbegin(), all.cend(), [&](const Pair &one) { return kdbx::holds(*entry->entry, secret, one.entryChanged); });
        if (begun == all.cend())
            continue;
        isAsBegun(uuid, begun->entryChanged, begun->uuid == uuid ? std::optional(begun->entryPlaced) : std::nullopt);
        break;
    }
    // Its entry may have another name since, and nobody knows the item of a login that such a run added: the version that it was made from tells it, by the
    // name, the password and the date that it had.
    if (!login) {
        const QList<Version> all = m_said.values(keyOf(item));
        const QList<Pair> ours = m_begun.values(item.id);
        QString uuid;
        qint64 changed = 0;
        for (const Version &one : all) {
            if (!(!here.known && m_added.contains(one.changed)) && std::none_of(ours.cbegin(), ours.cend(), [&](const Pair &begun) { return begun.entryChanged == one.changed; }))
                continue;
            const FileLogin &entry = *m_logins.constFind(one.uuid);
            const QList<const kdbx::Node *> versions = versionsOf(*entry.entry);
            const bool says = std::any_of(versions.cbegin(), versions.cend(), [&](const kdbx::Node *version) {
                return kdbx::changedAt(*version) == one.changed && kdbx::field(*version, kdbx::kPassword) == secret && keyOf(*version) == keyOf(item);
            });
            if (says && (uuid.isEmpty() || one.uuid == newest || (uuid != newest && isLater(entry, m_logins.value(uuid)))))
                uuid = one.uuid, changed = one.changed;
        }
        if (!uuid.isEmpty())
            isAsBegun(uuid, changed, std::nullopt);
    }
    const bool missing = here.known && own == m_logins.constEnd() && !here.deleted && !isThere(pair.uuid);
    if (!login && own != m_logins.constEnd() && (here.elsewhere || newest.isEmpty() || newest == pair.uuid))
        login = *own;
    else if (!login && !newest.isEmpty() && (!missing || here.old))
        login = m_logins.value(newest);
    // (an entry that is only missing comes back even when another one has its login: the other devices know it, and a deletion later on must reach them. Not from a
    // Vault from before, which has not what it said last: it would become one with the other here, and be deleted up to a version that nobody here has.)

    // Since when the Vault says it. What did not change here since the last time has the date that the entry had then, and what did is later than that.
    // (An older date with a password that the entry had is a Vault from before; with another one it is a clock that was put right, unless the file is from
    // before as well, which has not all that the entry had.)
    const qint64 changed = item.changed > 0 ? item.changed : m_now;
    const bool holds = login && kdbx::holds(*login->entry, secret), before = here.old && (!login || missing || m_older || holds);
    // (a password that the entry never had is kept beside the one that stays, and not under the date of a clock that was wrong: the history lets the oldest go first)
    const qint64 atLeast = login && !holds ? login->changed - 1 : 0;
    // (nor is the date of its item the one of its password: a run may have written it, when an earlier one of these Vaults was here)
    const bool written = !here.known && here.later > 0 && holds;
    const qint64 when = written ? std::min(changed, here.later - 1) : !here.known ? changed : before ? std::max(std::min(changed, pair.entryChanged - 1), atLeast) : here.moved || here.old ? std::max(changed, pair.entryChanged + 1) : pair.entryChanged;
    here.said = here.behind ? pair.entryChanged : when;
    if (!login) {
        // (a deletion that another copy still tells of covers what was there before its date)
        const qint64 went = m_gone.value(pair.uuid), placed = went > std::max(when, pair.entryPlaced) ? went : pair.entryPlaced;
        kdbx::Node *entry = !here.known ? kdbx::addEntry(m_file, when) : isThere(pair.uuid) ? m_places.value(pair.uuid).entry : kdbx::putBack(m_file, pair.uuid, m_places.value(pair.uuid), when, placed);
        if (!entry)
            return;
        // (one that comes out of the recycle bin has a password)
        login = loginOf(pair.uuid, entry);
        if (!login) {
            edit(*entry, item, secret, std::max(when, kdbx::changedAt(*entry)));
            return;
        }
        // (and the name that it had)
        here.elsewhere = keyOf(*login) != keyOf(item);
        fileChanged = true;
        m_written.insert(pair.uuid);
    }

    kdbx::Node &entry = *login->entry;
    if (here.known && login->uuid == pair.uuid && login->placed < pair.entryPlaced) {
        kdbx::setPlaced(entry, pair.entryPlaced);
        fileChanged = true;
        m_written.insert(login->uuid);
    }
    if (secret == kdbx::field(entry, kdbx::kPassword) && keyOf(item) == keyOf(*login)) {
        // (an older copy of the file, where only the date is another one: that of the password that is here. One of a Vault from before has the date that this
        // file says, and not the one that is known, which is that of a later password.)
        if (here.known && login->uuid == pair.uuid && login->changed < pair.entryChanged && !before) {
            here.moved ? kdbx::setEdited(entry, when) : kdbx::setChanged(entry, when);
            fileChanged = true;
            m_written.insert(login->uuid);
        }
        return;
    }
    // (deleted, and another entry has its name: that one is it now)
    if (when > login->changed && !here.deleted) {
        edit(entry, item, secret, when);
        // (what was known already is not news: whoever deleted the login knew it too)
        if (here.known && login->uuid == pair.uuid && when == pair.entryChanged)
            kdbx::setPlaced(entry, std::max(login->placed, pair.entryPlaced));
    } else if (!kdbx::holds(entry, secret)) {
        remember(here, entry, secret, when);
    }
}

// A password of the Vault that is not the entry's: in its history.
void SyncPlan::remember(Here &here, kdbx::Node &entry, const QByteArray &secret, qint64 when)
{
    std::unique_ptr<kdbx::Node> older = kdbx::version(entry);
    kdbx::setField(*older, kdbx::kPassword, secret, true);
    kdbx::setField(*older, kdbx::kUser, here.item.user.toUtf8());
    kdbx::setChanged(*older, when);
    here.needsFile = kdbx::remember(m_file, entry, std::move(older));
    fileChanged = fileChanged || here.needsFile;
}

void SyncPlan::edit(kdbx::Node &entry, const Entry &item, const QByteArray &secret, qint64 when)
{
    if (kdbx::field(entry, kdbx::kPassword).isEmpty()) {
        kdbx::setChanged(entry, when);
        if (kdbx::field(entry, kdbx::kTitle).isEmpty())
            kdbx::setField(entry, kdbx::kTitle, QUrl(item.site).host().toUtf8());
    } else {
        kdbx::remember(m_file, entry, kdbx::version(entry));
        kdbx::setEdited(entry, when);
    }
    kdbx::setField(entry, kdbx::kPassword, secret, true);
    if (item.user != text(entry, kdbx::kUser))
        kdbx::setField(entry, kdbx::kUser, item.user.toUtf8());
    if (siteOf(item.site) != siteOf(text(entry, kdbx::kUrl)))
        kdbx::setField(entry, kdbx::kUrl, item.site.toUtf8());
    if (item.profile != text(entry, kdbx::kProfile))
        kdbx::setField(entry, kdbx::kProfile, item.profile.toUtf8());
    m_written.insert(entry.value(QLatin1StringView("UUID")));
    fileChanged = true;
    ++sent;
}

// What was deleted here: every entry of that login, up to the version that was known.
void SyncPlan::leaveFile()
{
    QHash<QString, QList<kdbx::Place>> places; // by login
    for (const kdbx::Place &place : m_leaveFile.isEmpty() ? QList<kdbx::Place>() : kdbx::places(m_file)) {
        // (not one that this run gave another name: it is another login by now)
        if (const auto login = m_logins.constFind(place.uuid); login != m_logins.constEnd() && place.usable && keyOf(*place.entry) == keyOf(*login))
            places[accountOf(*login)].append(place);
    }
    QStringList accounts; // (before anything is removed: they are read in the entries)
    for (const Pair &pair : std::as_const(m_leaveFile))
        accounts.append(accountOf(m_logins.value(pair.uuid)));
    kdbx::Deletions deleted;
    for (qsizetype i = 0; i < m_leaveFile.size(); ++i) {
        const Pair &pair = m_leaveFile.at(i);
        // (once: what is removed is not there any more)
        const QList<kdbx::Place> all = places.take(accounts.at(i));
        for (const kdbx::Place &place : all) {
            const auto login = m_logins.constFind(place.uuid);
            if (login->changed > pair.entryChanged)
                continue;
            const qint64 known = place.uuid == pair.uuid ? std::max(pair.entryChanged, pair.entryPlaced) : 0;
            kdbx::removeEntry(m_file, place, std::max(kdbx::lastOf(*place.entry), known) + 1, &deleted);
        }
        ++removed;
    }
    // One that is not in the file either: another device may still have it, or a copy that arrives later.
    for (const Pair &pair : std::as_const(m_traces))
        deleted.insert(pair.uuid, std::max(pair.entryChanged, pair.entryPlaced) + 1);
    kdbx::markDeleted(m_file, deleted);
    if (!m_leaveFile.isEmpty() || !m_traces.isEmpty()) {
        kdbx::touch(m_file, m_now);
        fileChanged = true;
    }
}

// Two devices that saved the same login before they met made two entries of it: one stays, with the newest password. That is the newest one, or the one
// that a person made something of (a title, a note, an attachment). Two such ones stay, unless one has nothing but the same title; so do two accounts of a site.
void SyncPlan::fold()
{
    read();
    const auto title = [](const FileLogin &login) { return text(*login.entry, kdbx::kTitle); };
    const auto isBare = [&](const FileLogin &login) { return kdbx::isPlain(*login.entry) && (title(login).isEmpty() || title(login) == QUrl(login.site).host()); };
    QHash<QString, FileLogin> stays; // by login
    const QHash<QString, FileLogin> logins = m_logins;
    for (const FileLogin &login : logins) {
        const auto other = stays.constFind(accountOf(login));
        if (other == stays.constEnd() || (isBare(login) == isBare(*other) ? isLater(login, *other) : isBare(*other)))
            stays.insert(accountOf(login), login);
    }
    kdbx::Deletions folded;
    for (const kdbx::Place &place : kdbx::places(m_file)) {
        const auto login = logins.constFind(place.uuid);
        if (login == logins.constEnd() || !place.usable)
            continue;
        const FileLogin into = stays.value(accountOf(*login));
        if (into.uuid == place.uuid || !(isBare(*login) || (kdbx::isPlain(*place.entry) && title(*login) == title(into))))
            continue;
        if (isLater(*login, into)) {
            kdbx::remember(m_file, *into.entry, kdbx::version(*into.entry));
            kdbx::setField(*into.entry, kdbx::kPassword, kdbx::field(*place.entry, kdbx::kPassword), true);
            kdbx::setEdited(*into.entry, kdbx::changedAt(*place.entry));
        }
        kdbx::fold(m_file, *into.entry, place, &folded);
    }
    if (!folded.isEmpty()) {
        kdbx::markDeleted(m_file, folded);
        fileChanged = true;
        read();
    }
}

// The file says what the Vault has.
void SyncPlan::follow(const QHash<QString, QByteArray> &secrets, const QHash<QString, QByteArray> &given)
{
    QHash<QString, QString> itemOf; // entry -> the item it had
    for (auto here = m_here.cbegin(); here != m_here.cend(); ++here) {
        if (here->known && here->fate == Here::Compare)
            itemOf.insert(here->pair.uuid, here.key());
    }
    // One whose password stays in the file alone, with what is here instead: they are one login all the same, up to the version that is here. Deleted there, it
    // goes from here, and deleted here, the later one stays there.
    const auto tie = [&](const FileLogin &login, const QString &item) {
        const Here &here = m_here[item];
        const bool changes = here.altered || !grassfield::apps::keptByText(given.value(item)), apart = keyOf(login) != keyOf(here.item);
        (m_written.contains(login.uuid) || here.needsFile ? waiting : settled).append({login.uuid, item, here.item.changed, std::min(here.said, login.changed - 1), here.item.made, login.placed, false, false, changes, apart});
    };
    // (first the names that an item has here: none of these goes to a login that has another name by now)
    QStringList names = m_newest.keys();
    std::stable_partition(names.begin(), names.end(), [this](const QString &name) { return m_items.contains(name); });
    QSet<QString> done;
    for (const QString &name : std::as_const(names)) {
        const FileLogin login = m_logins.value(m_newest.value(name));
        const QByteArray password = kdbx::field(*login.entry, kdbx::kPassword);
        // (one that stays in the file alone: what is here stays as it is, under the name that it has, and so does what is known of it)
        const bool fits = !m_plain || grassfield::apps::keptByText(password);
        unfit += !fits;
        QString item = m_items.value(name);
        if (!item.isEmpty()) {
            const Here &here = m_here[item];
            if (here.fate != Here::Compare && here.fate != Here::Quiet)
                continue;
            done.insert(item);
            if (here.fate == Here::Quiet || (secrets.value(item) == password && !here.behind && !(here.altered && fits))) {
                (m_written.contains(login.uuid) || here.needsFile ? waiting : settled).append({login.uuid, item, here.item.changed, login.changed, here.item.made, login.placed, false, false, !fits});
            } else if (fits) {
                writes.append({login.uuid, item, here.item.changed, {}, password, here.needsFile, login.changed, login.placed});
                ++received;
            } else {
                tie(login, item);
            }
            continue;
        }
        if (m_held.contains(name))
            continue;
        Attributes attributes = loginAttributes(login.site, login.user);
        bool needsFile = false;
        item = itemOf.value(login.uuid);
        if (!fits) {
            // (under the name that it has here; and one that is not here, nor was deleted here, would count as one that is missing for ever)
            if (item.isEmpty())
                letGo.insert(login.uuid);
            else if (!done.contains(item))
                tie(login, item);
            done.insert(item);
            continue;
        }
        if (!item.isEmpty() && !done.contains(item)) {
            // Another name is another item for the Secret Service; what else this one says goes with it.
            attributes = m_here[item].item.attributes;
            attributes.insert(QStringLiteral("site"), login.site);
            attributes.insert(QStringLiteral("user"), login.user);
            needsFile = m_here[item].needsFile;
            done.insert(item);
        } else {
            item.clear();
        }
        attributes.insert(QStringLiteral("profile"), login.profile);
        writes.append({login.uuid, item, item.isEmpty() ? 0 : m_here[item].item.changed, attributes, password, needsFile, login.changed, login.placed});
        ++received;
    }
    for (auto here = m_here.cbegin(); here != m_here.cend(); ++here) {
        if (done.contains(here.key()))
            continue;
        if (here->fate == Here::Keep || here->fate == Here::Wait)
            settled.append(here->pair);
        // (its entry has another name now, which another item has)
        if (here->fate != Here::Go && !(here->fate == Here::Compare && here->elsewhere))
            continue;
        const QStringList same = m_same.values(here.key());
        for (const QString &item : QStringList{here.key()} + same)
            writes.append({{}, item, 0, {}, {}, here->needsFile, 0, 0});
        ++removed;
    }
}

} // namespace passwords
