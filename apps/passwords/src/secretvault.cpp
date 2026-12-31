#include "secretvault.h"

#include "vaulttext.h"

#include <QStringList>

#include <algorithm>
#include <cstdio>

#undef signals
// The calls that take an item's path, which libsecret asks to name on purpose: with them nothing of ours holds a loaded item.
#define SECRET_API_SUBJECT_TO_CHANGE
#include <libsecret/secret.h>

namespace passwords {

struct SecretVault::Private
{
    // What the last list found locked: the paths unlock() asks for.
    QStringList locked;
    // The keyrings that a list found an item in, since the start: the one where new secrets go is not always the only one, and a list of something else says nothing
    // of these.
    QStringList keyrings;
};

namespace {

using Result = Vault::Result;
using Then = std::function<void(GAsyncResult *)>;

// One call under way. Nothing cancels it: an answer that comes when the Vault's object is gone is dropped.
struct Call
{
    std::weak_ptr<SecretVault::Private> owner;
    Then then;
};

void answered(GObject *, GAsyncResult *result, gpointer data)
{
    const std::unique_ptr<Call> call(static_cast<Call *>(data));
    if (!call->owner.expired())
        call->then(result);
}

gpointer call(const std::shared_ptr<SecretVault::Private> &owner, Then then)
{
    return new Call{owner, std::move(then)};
}

// The error's words may name the item: only its code is worth a line.
Result failure(const char *what, GError *error)
{
    if (!error)
        return Result::Locked;
    const bool locked = g_error_matches(error, SECRET_ERROR, SECRET_ERROR_IS_LOCKED);
    std::fprintf(stderr, "grassfield-passwords: the Vault did not %s (%s %d)\n", what, g_quark_to_string(error->domain), error->code);
    g_error_free(error);
    return locked ? Result::Locked : Result::Failed;
}

GHashTable *table(const Attributes &attributes)
{
    GHashTable *out = g_hash_table_new_full(g_str_hash, g_str_equal, g_free, g_free);
    for (auto it = attributes.cbegin(); it != attributes.cend(); ++it)
        g_hash_table_insert(out, g_strdup(it.key().toUtf8().constData()), g_strdup(it.value().toUtf8().constData()));
    return out;
}

Item itemOf(SecretItem *item)
{
    Item out;
    out.id = QString::fromUtf8(g_dbus_proxy_get_object_path(G_DBUS_PROXY(item)));
    out.changed = qint64(secret_item_get_modified(item));
    out.made = qint64(secret_item_get_created(item));
    out.locked = secret_item_get_locked(item);
    if (gchar *label = secret_item_get_label(item)) {
        out.label = QString::fromUtf8(label);
        g_free(label);
    }
    if (GHashTable *attributes = secret_item_get_attributes(item)) {
        GHashTableIter it;
        gpointer key = nullptr, value = nullptr;
        g_hash_table_iter_init(&it, attributes);
        while (g_hash_table_iter_next(&it, &key, &value))
            out.attributes.insert(QString::fromUtf8(static_cast<char *>(key)), QString::fromUtf8(static_cast<char *>(value)));
        g_hash_table_unref(attributes);
    }
    return out;
}

SecretValue *valueOf(const QByteArray &secret)
{
    return secret_value_new(secret.constData(), secret.size(), "text/plain");
}

// The service, with the session that carries passwords encrypted over the bus. Asked for each time: libsecret keeps it while its owner stays.
void withService(const std::shared_ptr<SecretVault::Private> &owner, std::function<void(SecretService *)> then)
{
    secret_service_get(SECRET_SERVICE_OPEN_SESSION, nullptr, answered, call(owner, [then = std::move(then)](GAsyncResult *result) {
                           GError *error = nullptr;
                           SecretService *service = secret_service_get_finish(result, &error);
                           if (!service && error)
                               failure("answer", error);
                           then(service);
                           g_clear_object(&service);
                       }));
}

struct Listing
{
    QList<Attributes> left;
    Vault::Contents contents;
    QStringList locked;
    std::function<void(Result, const Vault::Contents &)> done;
};

void listNext(const std::shared_ptr<SecretVault::Private> &owner, SecretService *service, const std::shared_ptr<Listing> &listing)
{
    const std::weak_ptr<SecretVault::Private> weak = owner;
    if (listing->left.isEmpty()) {
        // The Vault itself may be locked and hold nothing of ours, or not be there yet (a new account: it is made with the first password).
        secret_collection_for_alias(service, SECRET_COLLECTION_DEFAULT, SECRET_COLLECTION_NONE, nullptr, answered, call(owner, [weak, listing](GAsyncResult *result) {
                                        GError *error = nullptr;
                                        SecretCollection *vault = secret_collection_for_alias_finish(result, &error);
                                        if (error)
                                            failure("say whether it is locked", error);
                                        if (vault && secret_collection_get_locked(vault))
                                            listing->locked.append(QString::fromUtf8(g_dbus_proxy_get_object_path(G_DBUS_PROXY(vault))));
                                        g_clear_object(&vault);
                                        listing->contents.locked = !listing->locked.isEmpty();
                                        const std::shared_ptr<SecretVault::Private> d = weak.lock();
                                        d->locked = listing->locked;
                                        for (const Item &item : std::as_const(listing->contents.items)) {
                                            if (const QString keyring = grassfield::apps::keyringOf(item.id); !keyring.isEmpty() && !d->keyrings.contains(keyring))
                                                d->keyrings.append(keyring);
                                        }
                                        listing->done(Result::Ok, listing->contents);
                                    }));
        return;
    }
    GHashTable *attributes = table(listing->left.takeFirst());
    g_object_ref(service);
    secret_service_search(service, nullptr, attributes, SECRET_SEARCH_ALL, nullptr, answered, call(owner, [weak, service, listing](GAsyncResult *result) {
                              GError *error = nullptr;
                              GList *found = secret_service_search_finish(service, result, &error);
                              if (error) {
                                  g_object_unref(service);
                                  listing->done(failure("list its items", error), {});
                                  return;
                              }
                              for (GList *at = found; at; at = at->next) {
                                  const Item item = itemOf(static_cast<SecretItem *>(at->data));
                                  if (item.locked)
                                      listing->locked.append(item.id);
                                  listing->contents.items.append(item);
                              }
                              g_list_free_full(found, g_object_unref);
                              listNext(weak.lock(), service, listing);
                              g_object_unref(service);
                          }));
    g_hash_table_unref(attributes);
}

} // namespace

SecretVault::SecretVault()
    : d(std::make_shared<Private>())
{
}

SecretVault::~SecretVault() = default;

void SecretVault::list(const QList<Attributes> &searches, std::function<void(Result, const Contents &)> done)
{
    const std::weak_ptr<Private> weak = d;
    withService(d, [weak, searches, done = std::move(done)](SecretService *service) {
        if (!service) {
            done(Result::Absent, {});
            return;
        }
        auto listing = std::make_shared<Listing>();
        listing->left = searches;
        listing->done = done;
        listNext(weak.lock(), service, listing);
    });
}

void SecretVault::unlock(Done done)
{
    const std::weak_ptr<Private> weak = d;
    withService(d, [weak, done = std::move(done)](SecretService *service) {
        const std::shared_ptr<Private> d = weak.lock();
        if (!service || d->locked.isEmpty()) {
            done(service ? Result::Ok : Result::Absent);
            return;
        }
        QList<QByteArray> bytes;
        QList<const gchar *> paths;
        for (const QString &path : std::as_const(d->locked))
            bytes.append(path.toUtf8());
        for (const QByteArray &path : std::as_const(bytes))
            paths.append(path.constData());
        paths.append(nullptr);
        g_object_ref(service);
        secret_service_unlock_dbus_paths(service, paths.data(), nullptr, answered, call(d, [service, done](GAsyncResult *result) {
                                             GError *error = nullptr;
                                             const int opened = secret_service_unlock_dbus_paths_finish(service, result, nullptr, &error);
                                             g_object_unref(service);
                                             done(opened > 0 ? Result::Ok : failure("unlock", error));
                                         }));
    });
}

void SecretVault::secret(const QString &id, std::function<void(Result, QByteArray)> done)
{
    const std::weak_ptr<Private> weak = d;
    withService(d, [weak, id, done = std::move(done)](SecretService *service) {
        if (!service) {
            done(Result::Absent, {});
            return;
        }
        g_object_ref(service);
        secret_service_get_secret_for_dbus_path(service, id.toUtf8().constData(), nullptr, answered, call(weak.lock(), [service, done](GAsyncResult *result) {
                                                    GError *error = nullptr;
                                                    SecretValue *value = secret_service_get_secret_for_dbus_path_finish(service, result, &error);
                                                    g_object_unref(service);
                                                    if (!value) {
                                                        done(failure("give a password", error), {});
                                                        return;
                                                    }
                                                    gsize size = 0;
                                                    const gchar *text = secret_value_get(value, &size);
                                                    done(Result::Ok, QByteArray(text, qsizetype(size)));
                                                    // Its last holder: libsecret clears its locked memory.
                                                    secret_value_unref(value);
                                                }));
    });
}

bool SecretVault::plain() const
{
    return grassfield::apps::vaultIsText() || std::any_of(d->keyrings.cbegin(), d->keyrings.cend(), grassfield::apps::keyringIsText);
}

void SecretVault::add(const QString &label, const Attributes &attributes, const QByteArray &secret, Done done)
{
    const std::weak_ptr<Private> weak = d;
    const std::shared_ptr<SecretValue> value(valueOf(secret), secret_value_unref);
    withService(d, [weak, label, attributes, value, done = std::move(done)](SecretService *service) {
        if (!service) {
            done(Result::Absent);
            return;
        }
        GHashTable *names = table(attributes);
        g_object_ref(service);
        // No schema, as secret-tool, with which Sanaga stores its own: the same item for both.
        secret_service_store(service, nullptr, names, SECRET_COLLECTION_DEFAULT, label.toUtf8().constData(), value.get(), nullptr, answered,
                             call(weak.lock(), [service, done](GAsyncResult *result) {
                                 GError *error = nullptr;
                                 const bool ok = secret_service_store_finish(service, result, &error);
                                 g_object_unref(service);
                                 done(ok ? Result::Ok : failure("keep a password", error));
                             }));
        g_hash_table_unref(names);
    });
}

void SecretVault::setSecret(const QString &id, const QByteArray &secret, Done done)
{
    const std::weak_ptr<Private> weak = d;
    const std::shared_ptr<SecretValue> value(valueOf(secret), secret_value_unref);
    withService(d, [weak, id, value, done = std::move(done)](SecretService *service) {
        if (!service) {
            done(Result::Absent);
            return;
        }
        secret_item_new_for_dbus_path(service, id.toUtf8().constData(), SECRET_ITEM_NONE, nullptr, answered, call(weak.lock(), [weak, value, done](GAsyncResult *result) {
                                          GError *error = nullptr;
                                          SecretItem *item = secret_item_new_for_dbus_path_finish(result, &error);
                                          if (!item) {
                                              done(failure("find an item", error));
                                              return;
                                          }
                                          secret_item_set_secret(item, value.get(), nullptr, answered, call(weak.lock(), [item, done](GAsyncResult *result) {
                                                                     GError *error = nullptr;
                                                                     const bool ok = secret_item_set_secret_finish(item, result, &error);
                                                                     g_object_unref(item);
                                                                     done(ok ? Result::Ok : failure("change a password", error));
                                                                 }));
                                      }));
    });
}

void SecretVault::remove(const QString &id, Done done)
{
    const std::weak_ptr<Private> weak = d;
    withService(d, [weak, id, done = std::move(done)](SecretService *service) {
        if (!service) {
            done(Result::Absent);
            return;
        }
        g_object_ref(service);
        secret_service_delete_item_dbus_path(service, id.toUtf8().constData(), nullptr, answered, call(weak.lock(), [service, done](GAsyncResult *result) {
                                                 GError *error = nullptr;
                                                 const bool ok = secret_service_delete_item_dbus_path_finish(service, result, &error);
                                                 g_object_unref(service);
                                                 done(ok ? Result::Ok : failure("delete an item", error));
                                             }));
    });
}

} // namespace passwords
