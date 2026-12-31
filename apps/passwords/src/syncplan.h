// What a synchronisation does, without a Vault and without a disk (docs/specs/passwords.md section "Between devices"; ADR-0120): what changed in the Vault
// since the last time goes to the file, then the file says what the Vault has. Every device draws the same from the same file, so that they are the same
// once they have the same file, whatever happened before.
#pragma once

#include "kdbxentries.h"
#include "passwordlogic.h"

#include <QHash>
#include <QMap>
#include <QSet>

#include <optional>

namespace passwords {

// What is known of a login that is on both sides, from the last time they were the same: numbers and dates, never a name or a password.
struct Pair
{
    QString uuid; // the entry of the file
    QString item; // the item of the Vault: a number, which a Vault that is made again gives to another login
    qint64 itemChanged = 0; // kSaved, or below it: later than was known, whatever the date
    qint64 entryChanged = 0;
    qint64 itemMade = 0; // which tells the item from another one with its number
    qint64 entryPlaced = 0; // a deletion from before is no news
    bool asked = false; // it is gone from one side with others, and the person has not answered yet
    bool named = false; // it is one of those that the question counts: an answer to delete is for these alone
    bool unfit = false; // the Vault has no password, and changes the one that is there from one session to the next
    bool apart = false; // so the item stays under the name that it has, and the entry has another one by now

    static constexpr qint64 kSaved = 1; // it may have another password than the one that is known
    static constexpr qint64 kRenamed = 0; // the app gave it another name; before 1.0.0-rc23, with that password or not
    // The app gave it another name, with the password that is known, and the date of its item was this one then.
    static qint64 renamedAt(qint64 changed) { return -changed; }
    // Nothing but that happened to it.
    bool isRenamed(const Entry &one) const { return itemChanged <= kRenamed && one.changed == (itemChanged == kRenamed ? one.made : -itemChanged); }
};

// An entry of the file that a browser could fill: a website's address, a password, and nothing that only the program that wrote it understands.
struct FileLogin
{
    QString uuid;
    QString site;
    QString user;
    QString profile;
    qint64 changed = 0;
    kdbx::Node *entry = nullptr;
    qint64 placed = 0;
};
std::optional<FileLogin> loginOf(const QString &uuid, kdbx::Node *entry);

class SyncPlan
{
public:
    // What to do when logins that are gone from one side may not have been deleted. Delete: those of `pairs` that the question named; any other one that is missing
    // by now, in another Vault or another file than the ones it was about, is asked about.
    enum class Gone { Ask, Delete, Restore };
    static constexpr int kMany = 5;

    // To be done in the Vault, once the file is written when `needsFile`.
    struct Write
    {
        QString uuid;
        QString item; // the one that changes or goes; "" for a new one
        qint64 itemChanged = 0;
        Attributes attributes; // of the one that is added; empty when an item changes or goes
        QByteArray secret;
        bool needsFile = false;
        qint64 entryChanged = 0;
        qint64 entryPlaced = 0;

        bool removes() const { return attributes.isEmpty() && secret.isEmpty(); }
    };

    // `older`: the file is one from before the last that was seen. What it says was deleted may be there again since.
    // `begun`: what a run that did not end was about to write in the Vault: the entry, up to which date of it, and the item (none: a new one); without an
    // entry, an item that was to go.
    // `plain`: the Vault has no password (Vault::plain()). A password that it would change from one session to the next is never written there: it stays in the
    // file alone, and what the Vault made of one is still that one.
    SyncPlan(kdbx::File &file, const QList<Entry> &items, const QList<Pair> &pairs, qint64 now, Gone gone = Gone::Ask, bool older = false, const QList<Pair> &begun = {}, bool plain = false);
    ~SyncPlan();
    SyncPlan(const SyncPlan &) = delete;

    // The items whose passwords the comparison needs, then the comparison itself.
    QStringList needed() const;
    void run(const QHash<QString, QByteArray> &secrets);

    // The results.
    bool fileChanged = false;
    QList<Write> writes;
    // On both sides now, or once the file is written (`waiting`); those of `writes` are added when the Vault has them.
    QList<Pair> settled, waiting;
    int sent = 0; // to the file
    int received = 0; // to the Vault
    int removed = 0; // from one side
    int unfit = 0; // the logins of the file whose password this Vault would change: they stay there alone
    // How many are gone at once from the file, or from the Vault (one is enough there when nothing that was known is left): nothing of these was done,
    // and the person is asked.
    int goneFromFile = 0;
    int goneFromVault = 0;
    // The entries of which nothing is known any more: on neither side, and nobody deleted them, says the answer; or not here, where this Vault would change them.
    QSet<QString> letGo;

private:
    // A login of the Vault, and what is known of it from the last time.
    struct Here
    {
        enum Fate {
            Compare, // its password is read
            Quiet, // nothing changed on either side
            Keep, // neither side follows the other: the pair stays as it is
            Wait, // gone from the file with many others: the person is asked
            Leave, // the Vault does not give its password, or no file could hold it
            Go, // deleted there
        };
        Entry item;
        Pair pair;
        bool known = false; // there is a pair
        bool moved = true; // changed since, or never met
        bool old = false; // older than it was: a Vault from before
        qint64 later = 0; // such a Vault too, where another item had that name later: the date of what its entry said then
        bool deleted = false; // the entry of the pair was, up to what is known of it
        bool elsewhere = false; // the entry of the pair has another name now
        bool needsFile = false;
        bool back = false; // the entry of the pair was deleted, and the person wants it back
        bool altered = false; // the Vault made another password of the one that it had
        bool lost = false; // so it did, and the file does not have that one: what is here is nobody's password
        bool behind = false; // the entry of the pair has a later password: only the name is news here
        qint64 said = 0; // the date of what is here, for the file
        Fate fate = Compare;
    };

    void read();
    bool isThere(const QString &uuid) const;
    QString accountOf(const FileLogin &login) const;
    static bool isLater(const FileLogin &a, const FileLogin &b);
    QString newestFor(const Here &here) const;
    QByteArray asInFile(Here &here, const QByteArray &secret);
    void meet(Here &here, const QByteArray &secret);
    void edit(kdbx::Node &entry, const Entry &item, const QByteArray &secret, qint64 when);
    void remember(Here &here, kdbx::Node &entry, const QByteArray &secret, qint64 when);
    void leaveFile();
    void fold();
    void follow(const QHash<QString, QByteArray> &secrets, const QHash<QString, QByteArray> &given);

    kdbx::File &m_file;
    qint64 m_now;
    bool m_older;
    bool m_plain;
    QMap<QString, Here> m_here; // by item
    QHash<QString, QString> m_items; // name -> the item that has it
    QMultiHash<QString, QString> m_same; // item -> older ones of the same name
    // The file, as it is now.
    QHash<QString, FileLogin> m_logins; // by entry
    QMap<QString, QString> m_newest; // name -> the entry that stands for all that have it
    QHash<QString, kdbx::Place> m_places; // every entry, those of the recycle bin too
    QHash<QString, qint64> m_gone; // what the file said was deleted, when it came
    QSet<QString> m_left; // the entries whose login has another name here, which the file does not know yet
    QSet<QString> m_several; // the names that are more than one account of a site
    QMultiHash<QString, Pair> m_begun; // by entry, and by item; more than one when several runs did not end
    QSet<qint64> m_added; // the dates of those whose login was to be a new one
    struct Version
    {
        QString uuid;
        qint64 changed = 0;
    };
    QMultiHash<QString, Version> m_said; // name -> what the entries say of it, or said, with the date of one that was begun
    QSet<QString> m_written; // the entries that have something of the Vault that the file on the disk does not
    QList<Pair> m_leaveFile, m_traces;
    QSet<QString> m_held; // the names that wait for an answer
};

} // namespace passwords
