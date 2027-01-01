// A pretend Vault for the tests of Grassfield Passwords.
#pragma once

#include "vault.h"
#include "vaulttext.h"

#include <QCoreApplication>

#include <algorithm>
#include <gtest/gtest.h>

namespace passwords {

inline QString s(const char *text)
{
    return QString::fromUtf8(text);
}

// Where a pretend thing posts its answers: one that has not arrived when the thing goes, at the end of its test, never does. (Posted to
// the application, it arrives in the next test, for what is not there any more.) A copy has its own.
class Desk
{
public:
    Desk() = default;
    Desk(const Desk & /*unused*/) {}
    Desk &operator=(const Desk & /*unused*/) { return *this; }
    ~Desk() = default;
    void later(std::function<void()> what) { QMetaObject::invokeMethod(&m_here, std::move(what), Qt::QueuedConnection); }

private:
    QObject m_here;
};

// Answers later, as the real one; counts what is read.
class FakeVault : public Vault
{
public:
    struct Kept
    {
        Item item;
        QByteArray secret;
        QByteArray was; // as it was saved, whatever the Vault made of it since
    };
    QMap<QString, Kept> kept;
    bool locked = false, text = false; // `text`: a Vault without a password
    bool plain() const override { return text; }
    Result next = Result::Ok;
    QStringList log;
    int last = 0;
    std::function<void()> held; // the answer of a slow secret(), or of the write that comes after `quick` ones
    bool slow = false;
    int quick = -1;
    Result then = Result::Ok; // what that write answers
    std::function<void()> meanwhile; // after each write: what somebody else does then

    QString keep(const Attributes &attributes, const QByteArray &secret, const char *label = "")
    {
        for (auto it = kept.begin(); it != kept.end(); ++it) {
            if (it->item.attributes == attributes) {
                it->secret = it->was = secret;
                it->item.changed = ++last;
                return it.key();
            }
        }
        const QString id = QStringLiteral("/item/%1").arg(++last);
        kept.insert(id, {{id, attributes, s(label), last, false, last}, secret, secret});
        return id;
    }
    // The next session: what a Vault without a password makes of its secrets (tests/integration/passwords_vault.sh has the real one do it, in the same session too,
    // where it reads its file again once another secret was saved). False: one of them
    // was on two lines when its file was written, and the whole file is refused.
    bool nextSession()
    {
        if (!text)
            return true;
        if (std::any_of(kept.cbegin(), kept.cend(), [](const Kept &one) { return one.secret.trimmed().contains('\n') || one.secret.startsWith('\n'); })) {
            kept.clear();
            return false;
        }
        for (Kept &one : kept)
            one.secret = grassfield::apps::readByText(one.secret);
        return true;
    }
    // A keyring that was made again gives the numbers of the one before to others.
    void renumber(const QStringList &ids)
    {
        const QList<Kept> all = kept.values();
        kept.clear();
        for (int i = 0; i < all.size(); ++i) {
            Kept one = all.at(i);
            one.item.id = i < ids.size() ? ids.at(i) : one.item.id;
            kept.insert(one.item.id, one);
        }
    }
    QString login(const char *site, const char *user, const char *secret, const char *profile = "")
    {
        Attributes a = loginAttributes(s(site), s(user));
        a.insert(s("profile"), s(profile));
        a.insert(s("xdg:schema"), s("org.freedesktop.Secret.Generic"));
        return keep(a, secret);
    }

    void list(const QList<Attributes> &searches, std::function<void(Result, const Contents &)> done) override
    {
        later([this, searches, done] {
            Contents contents;
            contents.locked = locked;
            const auto has = [](const Attributes &all, const Attributes &wanted) {
                return std::all_of(wanted.keyBegin(), wanted.keyEnd(), [&](const QString &key) { return all.value(key) == wanted.value(key); });
            };
            for (const Kept &one : std::as_const(kept)) {
                if (std::none_of(searches.cbegin(), searches.cend(), [&](const Attributes &wanted) { return has(one.item.attributes, wanted); }))
                    continue;
                contents.items.append(one.item);
                contents.items.last().locked = locked;
            }
            done(next == Result::Absent ? next : Result::Ok, contents);
        });
    }
    void unlock(Done done) override
    {
        later([this, done] {
            locked = locked && next != Result::Ok;
            done(next);
        });
    }
    void secret(const QString &id, std::function<void(Result, QByteArray)> done) override
    {
        log.append(s("read ") + id);
        const auto answer = [this, id, done] { done(next, next == Result::Ok ? kept.value(id).secret : QByteArray()); };
        if (slow)
            held = answer;
        else
            later(answer);
    }
    void add(const QString &label, const Attributes &attributes, const QByteArray &secret, Done done) override
    {
        log.append(s("add"));
        const auto write = [this, label, attributes, secret, done](Result result) {
            if (result == Result::Ok)
                keep(attributes, secret, label.toUtf8().constData());
            if (meanwhile)
                meanwhile();
            done(result);
        };
        if (quick == 0)
            held = [this, write] { write(then); };
        else
            later([this, write] { write(next); });
        if (quick >= 0)
            --quick;
    }
    void setSecret(const QString &id, const QByteArray &secret, Done done) override
    {
        log.append(s("set ") + id);
        later([this, id, secret, done] {
            if (next == Result::Ok) {
                kept[id].secret = kept[id].was = secret;
                kept[id].item.changed = ++last;
            }
            if (meanwhile)
                meanwhile();
            done(next);
        });
    }
    void remove(const QString &id, Done done) override
    {
        log.append(s("remove ") + id);
        later([this, id, done] {
            if (next == Result::Ok)
                kept.remove(id);
            if (meanwhile)
                meanwhile();
            done(next);
        });
    }

private:
    void later(std::function<void()> what) { m_desk.later(std::move(what)); }

    Desk m_desk;
};

} // namespace passwords
