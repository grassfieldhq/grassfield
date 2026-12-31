#include "passwordsapp.h"

#include "appscope.h"
#include "foldtext.h"
#include "translationloader.h"

#include <QClipboard>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QDateTime>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QMessageAuthenticationCode>
#include <QSaveFile>
#include <QSet>

#include <algorithm>

namespace passwords {

namespace {
const QString kLogin = QStringLiteral("login");
const QString kCode = QStringLiteral("code");
const QString kSession = QStringLiteral("org.freedesktop.login1.Session");
// After the confirmation, the window has this long to take the keyboard back from the sheet.
constexpr int kGrantMs = 30 * 1000;
constexpr int kMaxQuery = 200;

// "example.com", without the "https://" that nearly all have. A code without a site has the name that the site gave, or its account.
QString titleOf(const Entry &entry)
{
    if (entry.kind == kCode && entry.site.isEmpty())
        return entry.issuer.isEmpty() ? entry.user : entry.issuer;
    return entry.kind == QLatin1String("network") ? entry.site : entry.site.section(QStringLiteral("://"), 1);
}

// What the window lists. The synchronisation asks for the logins alone (sync.cpp).
QList<Attributes> everything()
{
    return searches() << codeSearch();
}

// The order of the list: the websites, the codes that stand alone, then the network places; by name, "www." aside.
QString orderOf(const Entry &entry)
{
    QString title = titleOf(entry).toLower();
    if (title.startsWith(QLatin1String("www.")))
        title.remove(0, 4);
    return (entry.kind == kLogin ? QLatin1Char('0') : entry.kind == kCode ? QLatin1Char('1') : QLatin1Char('2')) + title + QChar(1) + entry.user.toLower() + QChar(1) + entry.profile;
}

// What holds passwords for a while overwrites them when its last user lets it go.
template <typename T, typename Wipe>
std::shared_ptr<T> wiped(T value, Wipe wipeIt)
{
    return std::shared_ptr<T>(new T(std::move(value)), [wipeIt](T *held) {
        wipeIt(*held);
        delete held;
    });
}

QString textOf(const QByteArray &secret)
{
    // A last line feed is not of the password (Sanaga's rule, for what secret-tool stored).
    const QByteArrayView view(secret);
    return QString::fromUtf8(view.endsWith('\n') ? view.chopped(1) : view);
}
} // namespace

PasswordsApp::PasswordsApp(Vault *vault, Confirmation *confirmation, const Places &places, QObject *parent)
    : AppearanceSettings(parent)
    , start(&grassfield::apps::startApplication)
    , m_vault(vault)
    , m_confirmation(confirmation)
    , m_passkeys(places.passkeys)
    , m_devices(vault, places.state, places.systemctl)
    , m_codes(vault)
{
    m_devices.confirmed = [this](Next next, Confirmation::What what) { confirmed(std::move(next), what); };
    m_devices.copied = [this](const QString &password) {
        if (m_front)
            copy(password, true, tr("Password copied. It leaves the clipboard in one minute."));
    };
    m_devices.momentText = [this](qint64 seconds) { return momentText(seconds); };
    connect(&m_devices, &Devices::failed, this, &PasswordsApp::failed);
    connect(&m_devices, &Devices::brought, this, &PasswordsApp::refresh);
    m_codes.confirmed = [this](Next next, Confirmation::What what) { confirmed(std::move(next), what); };
    m_codes.chosen = [this] {
        const Entry *entry = find(m_current);
        return entry ? *entry : Entry();
    };
    m_codes.code = [this] { return chosenCode(); };
    m_codes.busy = [this] { return m_working; };
    m_codes.copied = [this](const QString &text, const QString &said) {
        if (m_front)
            copy(text, true, said);
    };
    m_codes.say = [this](Result result) { say(result); };
    connect(&m_codes, &Codes::failed, this, &PasswordsApp::failed);
    connect(&m_codes, &Codes::added, this, [this](const Attributes &attributes, const QString &file) {
        m_wantedCode = attributes;
        m_file = file;
        refresh();
        if (file.isEmpty())
            emit told(tr("One-time code added."));
        emit codeKept(!file.isEmpty());
    });
    connect(&m_codes, &Codes::several, this, [this](const std::shared_ptr<Migration> &from, const QString &file) {
        m_codes.drop();
        dropPlan();
        m_file = file;
        m_planOfCodes = true;
        if (from->parts > 1)
            m_planNote = tr("This is code %1 of %2: give the others the same way afterwards.").arg(from->part).arg(from->parts);
        // (once the sheet that it was given to is closed: the next one takes the keyboard)
        QMetaObject::invokeMethod(
            this,
            [this, from, turn = m_turn] {
                if (turn == m_turn)
                    compare(std::shared_ptr<CsvLogins>(from, &from->found));
            },
            Qt::QueuedConnection);
    });
    m_passkeys.dateText = [this](qint64 seconds) { return dateText(seconds); };
    connect(&m_passkeys, &Passkeys::failed, this, &PasswordsApp::failed);
    connect(&m_passkeys, &Passkeys::told, this, &PasswordsApp::told);
    m_grantTimer.setSingleShot(true);
    m_grantTimer.setInterval(kGrantMs);
    connect(&m_grantTimer, &QTimer::timeout, this, [this] {
        m_next = nullptr;
        m_granted = false;
    });
    m_shownTimer.setSingleShot(true);
    connect(&m_shownTimer, &QTimer::timeout, this, &PasswordsApp::conceal);
    m_copyTimer.setSingleShot(true);
    connect(&m_copyTimer, &QTimer::timeout, this, &PasswordsApp::uncopy);
    refresh();
}

PasswordsApp::~PasswordsApp()
{
    dropPlan();
    conceal();
    uncopy();
}

// The list ---------------------------------------------------------------------------------------

void PasswordsApp::refresh()
{
    const int asked = ++m_list;
    m_vault->list(everything(), [this, asked](Result result, const Vault::Contents &contents) {
        if (asked != m_list)
            return;
        if (result == Result::Ok) {
            take(contents);
            return;
        }
        if (m_state == QLatin1String("ready") && result == Result::Failed) {
            say(result);
            return;
        }
        m_state = QStringLiteral("absent");
        m_entries.clear();
        m_loginCodes.clear();
        m_codes.setCount(0);
        m_checks.clear();
        m_checked = false;
        show();
    });
}

void PasswordsApp::take(const Vault::Contents &contents)
{
    QList<Entry> entries, codes;
    QSet<QString> seen;
    for (const Item &item : contents.items) {
        Entry entry;
        // (a locked item may give names that are not its own: it is listed once it is open; and two of the searches may have found the same one)
        if (item.locked || seen.contains(item.id) || !entryOf(item, &entry))
            continue;
        seen.insert(item.id);
        (entry.kind == kCode ? codes : entries).append(entry);
    }
    // A code goes with its login. One whose login is gone, or never was here, stands alone.
    QHash<QString, Entry> loginCodes;
    for (const Entry &code : std::as_const(codes)) {
        const auto login = std::find_if(entries.cbegin(), entries.cend(), [&](const Entry &entry) {
            return entry.kind == kLogin && !code.site.isEmpty() && entry.site == code.site && entry.user == code.user && entry.profile == code.profile;
        });
        if (login != entries.cend() && !loginCodes.contains(login->id))
            loginCodes.insert(login->id, code);
        else
            entries.append(code);
    }
    std::sort(entries.begin(), entries.end(), [](const Entry &a, const Entry &b) { return orderOf(a) < orderOf(b); });
    const auto same = [](const Entry &a, const Entry &b) { return a.id == b.id && a.changed == b.changed && a.attributes == b.attributes; };
    if (!std::equal(entries.cbegin(), entries.cend(), m_entries.cbegin(), m_entries.cend(), same)) {
        // What was checked is no longer what is there.
        m_checks.clear();
        m_checked = false;
        m_onlyFlagged = false;
    }
    m_entries = entries;
    m_loginCodes = loginCodes;
    m_codes.setCount(int(codes.size()));
    m_partly = contents.locked && !entries.isEmpty();
    m_state = contents.locked && entries.isEmpty() ? QStringLiteral("locked") : QStringLiteral("ready");
    if (const Entry *made = find(m_wanted.value(QStringLiteral("profile")), m_wanted.value(QStringLiteral("site")), m_wanted.value(QStringLiteral("user"))); made && !m_wanted.isEmpty()) {
        m_current = made->id;
        m_wanted.clear();
        concealAll();
        if (!m_renamed.id.isEmpty())
            m_devices.sync()->moved(std::exchange(m_renamed, Entry()), *made, m_renewed);
    } else if (!find(m_current)) {
        m_current.clear();
        concealAll();
    }
    if (!m_wantedCode.isEmpty()) {
        // (one of a login leaves the login chosen, as it was)
        Entry wanted;
        entryOf({{}, std::exchange(m_wantedCode, Attributes()), {}, 0, false}, &wanted);
        const auto made = std::find_if(m_entries.cbegin(), m_entries.cend(), [&](const Entry &entry) {
            return entry.kind == kCode && entry.site == wanted.site && entry.user == wanted.user && entry.profile == wanted.profile && entry.issuer == wanted.issuer;
        });
        if (made != m_entries.cend()) {
            m_current = made->id;
            concealAll();
        }
    }
    show();
    // What changed here goes to the other devices, and what they changed comes.
    if (m_state == QLatin1String("ready") && !contents.locked)
        m_devices.schedule();
}

void PasswordsApp::show()
{
    QVariantList rows;
    const QString words = grassfield::apps::foldText(m_query.trimmed());
    QString kind = kLogin;
    for (const Entry &entry : std::as_const(m_entries)) {
        const Check check = m_checks.value(entry.id);
        if (m_onlyFlagged && !check.easy && check.uses < 2)
            continue;
        if (!words.isEmpty() && !grassfield::apps::foldText(entry.site + QLatin1Char('\n') + entry.issuer + QLatin1Char('\n') + entry.user).contains(words))
            continue;
        // `first`: the group's name stands over this row.
        rows.append(QVariantMap{{QStringLiteral("key"), entry.id},
                                {QStringLiteral("kind"), entry.kind},
                                {QStringLiteral("title"), titleOf(entry)},
                                {QStringLiteral("user"), entry.user},
                                {QStringLiteral("first"), entry.kind != kind},
                                {QStringLiteral("easy"), check.easy},
                                {QStringLiteral("uses"), check.uses},
                                {QStringLiteral("code"), entry.kind == kCode || m_loginCodes.contains(entry.id)}});
        kind = entry.kind;
    }
    m_rows.setRows(rows);
    emit changed();
}

void PasswordsApp::setQuery(const QString &query)
{
    if (query.left(kMaxQuery) == m_query)
        return;
    m_query = query.left(kMaxQuery);
    show();
}

void PasswordsApp::setOnlyFlagged(bool only)
{
    m_onlyFlagged = only && m_checked;
    show();
}

int PasswordsApp::flagged() const
{
    return int(std::count_if(m_checks.cbegin(), m_checks.cend(), [](const Check &check) { return check.easy || check.uses > 1; }));
}

const Entry *PasswordsApp::find(const QString &id) const
{
    const auto it = std::find_if(m_entries.cbegin(), m_entries.cend(), [&](const Entry &entry) { return entry.id == id; });
    return id.isEmpty() || it == m_entries.cend() ? nullptr : &*it;
}

const Entry *PasswordsApp::find(const QString &profile, const QString &site, const QString &user) const
{
    const auto it = std::find_if(m_entries.cbegin(), m_entries.cend(), [&](const Entry &entry) {
        return entry.kind == kLogin && entry.profile == profile && entry.site == site && entry.user == user;
    });
    return it == m_entries.cend() ? nullptr : &*it;
}

const Entry *PasswordsApp::codeOf(const QString &profile, const QString &site, const QString &user) const
{
    const auto of = [&](const Entry &code) { return code.kind == kCode && code.site == site && code.user == user && code.profile == profile; };
    const auto held = std::find_if(m_loginCodes.cbegin(), m_loginCodes.cend(), of);
    if (held != m_loginCodes.cend())
        return &*held;
    const auto alone = std::find_if(m_entries.cbegin(), m_entries.cend(), of);
    return alone == m_entries.cend() ? nullptr : &*alone;
}

Entry PasswordsApp::chosenCode() const
{
    const Entry *entry = find(m_current);
    return !entry ? Entry() : entry->kind == kCode ? *entry : m_loginCodes.value(entry->id);
}

void PasswordsApp::setCurrent(const QString &id)
{
    if (id == m_current)
        return;
    concealAll();
    m_editing.clear();
    m_wanted.clear();
    m_current = find(id) ? id : QString();
    emit changed();
}

QVariantMap PasswordsApp::entry() const
{
    const Entry *entry = find(m_current);
    if (!entry)
        return {};
    const Check check = m_checks.value(entry->id);
    return {{QStringLiteral("key"), entry->id},
            {QStringLiteral("kind"), entry->kind},
            {QStringLiteral("site"), entry->site},
            {QStringLiteral("title"), titleOf(*entry)},
            {QStringLiteral("user"), entry->user},
            {QStringLiteral("profile"), entry->profile},
            {QStringLiteral("changed"), entry->changed > 0 ? dateText(entry->changed) : QString()},
            {QStringLiteral("easy"), check.easy},
            {QStringLiteral("uses"), check.uses},
            {QStringLiteral("code"), entry->kind == kCode || m_loginCodes.contains(entry->id)}};
}

QString PasswordsApp::dateText(qint64 seconds) const
{
    const QLocale locale = grassfield::i18n::formatsLocale(grassfield::i18n::systemLanguage(), formats());
    return locale.toString(QDateTime::fromSecsSinceEpoch(seconds).date(), QLocale::LongFormat);
}

QString PasswordsApp::momentText(qint64 seconds) const
{
    const QLocale locale = grassfield::i18n::formatsLocale(grassfield::i18n::systemLanguage(), formats());
    return locale.toString(QDateTime::fromSecsSinceEpoch(seconds), QLocale::ShortFormat);
}

void PasswordsApp::say(Result result)
{
    switch (result) {
    case Result::Ok:
        break;
    case Result::Absent:
        emit failed(tr("The Vault does not answer."));
        break;
    case Result::Locked:
        emit failed(tr("The Vault is locked."));
        break;
    case Result::Failed:
        emit failed(tr("The Vault could not do that."));
        break;
    }
}

void PasswordsApp::unlock()
{
    if (m_working)
        return;
    setWorking(true);
    m_vault->unlock([this](Result result) {
        setWorking(false);
        // (the person who closes the Vault's sheet knows that it stays locked)
        if (result != Result::Locked)
            say(result);
        refresh();
        if (m_passkeys.state() != QLatin1String("opening"))
            m_passkeys.refresh();
    });
}

void PasswordsApp::openSite()
{
    const Entry *entry = find(m_current);
    if (entry && entry->kind == kLogin && !start(QStringLiteral("xdg-open"), {entry->site}))
        emit failed(tr("The browser could not be opened."));
}

// The confirmation -------------------------------------------------------------------------------

void PasswordsApp::confirmed(Next next, Confirmation::What what)
{
    m_next = std::move(next);
    m_what = what;
    m_granted = false;
    if (!m_waiting)
        ask();
}

void PasswordsApp::ask()
{
    m_waiting = true;
    emit changed();
    m_confirmation->ask(m_what, [this, what = m_what, turn = m_turn](Confirmation::Answer answer) {
        // One question at a time. This yes or no was not about what waits now (an export asked for meanwhile, or after a lock): that one has its own.
        if (m_next && (what != m_what || turn != m_turn)) {
            ask();
            return;
        }
        m_waiting = false;
        emit changed();
        if (turn != m_turn)
            return;
        if (answer == Confirmation::Answer::Granted) {
            // The sheet took the keyboard: a password shows, and the clipboard takes it, once the window has it again.
            m_granted = true;
            m_grantTimer.start();
            runNext();
            return;
        }
        m_next = nullptr;
        if (what == Confirmation::What::SetupKey) {
            emit failed(answer == Confirmation::Answer::Closed ? tr("You closed the confirmation. The key stays hidden.") : tr("Grassfield could not confirm that it is you. The key stays hidden."));
            return;
        }
        if (what == Confirmation::What::Devices) {
            emit failed(answer == Confirmation::Answer::Closed ? tr("You closed the confirmation. Nothing was shown, and nothing was changed.")
                                                               : tr("Grassfield could not confirm that it is you. Nothing was shown, and nothing was changed."));
            return;
        }
        switch (answer) {
        case Confirmation::Answer::Closed:
            emit failed(tr("You closed the confirmation. The passwords stay hidden."));
            break;
        case Confirmation::Answer::NoSheet:
            emit failed(tr("Nothing in this session can ask you to confirm. The passwords stay hidden."));
            break;
        case Confirmation::Answer::Unavailable:
            emit failed(tr("The confirmation is not available on this computer. The passwords stay hidden."));
            break;
        default:
            emit failed(tr("The confirmation was refused. The passwords stay hidden."));
        }
    });
}

void PasswordsApp::runNext()
{
    if (!m_granted || !m_front || !m_next)
        return;
    m_granted = false;
    m_grantTimer.stop();
    std::exchange(m_next, nullptr)();
}

void PasswordsApp::setFront(bool front)
{
    if (front == m_front)
        return;
    m_front = front;
    emit changed();
    m_codes.setFront(front);
    if (!front) {
        conceal();
        m_devices.conceal();
        return;
    }
    // Sanaga, or the network, may have kept a password meanwhile.
    if (!m_working)
        refresh();
    runNext();
}

void PasswordsApp::followLock(const QDBusConnection &system)
{
    QDBusMessage call = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.login1"), QStringLiteral("/org/freedesktop/login1"),
                                                       QStringLiteral("org.freedesktop.login1.Manager"), QStringLiteral("GetSession"));
    call << QStringLiteral("auto");
    auto *watcher = new QDBusPendingCallWatcher(system.asyncCall(call), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher, system] {
        watcher->deleteLater();
        const QString path = watcher->isError() ? QString() : watcher->reply().arguments().value(0).value<QDBusObjectPath>().path();
        if (!path.isEmpty())
            QDBusConnection(system).connect(QStringLiteral("org.freedesktop.login1"), path, QStringLiteral("org.freedesktop.DBus.Properties"),
                                            QStringLiteral("PropertiesChanged"), this, SLOT(onSessionChanged(QString, QVariantMap)));
    });
}

void PasswordsApp::onSessionChanged(const QString &interface, const QVariantMap &values)
{
    if (interface != kSession || !values.contains(QStringLiteral("LockedHint")))
        return;
    if (!values.value(QStringLiteral("LockedHint")).toBool()) {
        if (std::exchange(m_stopped, false))
            emit failed(m_planOfCodes ? tr("The lock stopped the import. One-time codes added: %1.").arg(m_coded)
                                      : tr("The lock stopped the import after %1 added and %2 changed. The file is where it was, and still holds your passwords in clear.").arg(m_added).arg(m_altered));
        return;
    }
    ++m_turn;
    m_stopped = m_stopped || m_importing;
    m_importing = false;
    m_next = nullptr;
    m_granted = false;
    m_editing.clear();
    m_checks.clear();
    m_checked = false;
    m_onlyFlagged = false;
    m_working = false;
    conceal();
    uncopy();
    m_devices.stop();
    m_codes.stop();
    // (the name of a file just imported stays: the question about it holds no password, and waits for the person)
    wipePlan();
    emit lockedAway();
    show();
}

// One password -----------------------------------------------------------------------------------

bool PasswordsApp::isPassword(const QString &id) const
{
    const Entry *entry = find(id);
    return entry && entry->kind != kCode;
}

void PasswordsApp::reveal()
{
    // (what a code's item holds is its key: it has a question of its own)
    if (!isPassword(m_current))
        return;
    confirmed([this, id = m_current] {
        if (!isPassword(id))
            return;
        const int look = ++m_look;
        m_vault->secret(id, [this, id, look](Result result, QByteArray secret) {
            // It is of use only where it was asked for: the same item, still before the person.
            if (result == Result::Ok && look == m_look && id == m_current && m_front) {
                m_shown = textOf(secret);
                m_shownTimer.start(shownMs);
                emit shownChanged();
            } else if (result != Result::Ok) {
                say(result);
            }
            wipe(secret);
        });
    });
}

void PasswordsApp::conceal()
{
    ++m_look;
    m_shownTimer.stop();
    if (m_shown.isEmpty())
        return;
    wipe(m_shown);
    emit shownChanged();
}

void PasswordsApp::concealAll()
{
    conceal();
    m_codes.conceal();
}

void PasswordsApp::copyPassword()
{
    if (!isPassword(m_current))
        return;
    confirmed([this, id = m_current] {
        if (!isPassword(id))
            return;
        m_vault->secret(id, [this, turn = m_turn](Result result, QByteArray secret) {
            if (result != Result::Ok)
                say(result);
            else if (turn == m_turn && m_front)
                copy(textOf(secret), true, tr("Password copied. It leaves the clipboard in one minute."));
            wipe(secret);
        });
    });
}

void PasswordsApp::copyUser()
{
    if (const Entry *entry = find(m_current); entry && !entry->user.isEmpty())
        copy(entry->user, false, entry->kind == kCode ? tr("Account copied.") : tr("User name copied."));
}

void PasswordsApp::copy(const QString &text, bool secret, const QString &said)
{
    auto *data = new QMimeData;
    data->setText(text);
    // The word every clipboard history knows, Grassfield's too: this one is not kept.
    if (secret)
        data->setData(QStringLiteral("x-kde-passwordManagerHint"), QByteArrayLiteral("secret"));
    QGuiApplication::clipboard()->setMimeData(data);
    m_copied = secret ? data : nullptr;
    if (secret)
        m_copyTimer.start(copiedMs);
    else
        m_copyTimer.stop();
    emit told(said);
}

// The clipboard is emptied only while it still holds the password this app put there.
void PasswordsApp::uncopy()
{
    m_copyTimer.stop();
    if (m_copied && QGuiApplication::clipboard()->mimeData() == m_copied)
        QGuiApplication::clipboard()->clear();
    m_copied = nullptr;
}

void PasswordsApp::edit()
{
    const Entry *entry = find(m_current);
    if (!entry || entry->kind != kLogin)
        return;
    confirmed([this, id = m_current] {
        if (id != m_current || !find(id))
            return;
        m_editing = id;
        emit editable();
    });
}

void PasswordsApp::save(const QString &user, const QString &password)
{
    const Entry *entry = find(m_current);
    if (!entry || entry->kind != kLogin || m_editing != m_current) {
        // (deleted elsewhere while the sheet was open)
        emit failed(tr("This password is no longer in the Vault."));
        return;
    }
    const Entry before = *entry;
    const auto finish = [this](Result result) {
        say(result);
        refresh();
        if (result != Result::Ok)
            return;
        m_editing.clear();
        emit kept();
    };
    // (a user name that is already there may be kept, whatever it holds)
    if (user != before.user && !keepableUser(user)) {
        emit failed(tr("The user name is too long, or holds a character that cannot be kept."));
        return;
    }
    if (!keepable(password, kMaxPassword)) {
        emit failed(tr("The password is too long, or holds a line break."));
        return;
    }
    if (m_vault->plain() && !survives(password)) {
        emit failed(tr("The Vault has no password of its own and would change this one: it holds “\\” or starts with a space. Choose another one."));
        return;
    }
    if (user == before.user) {
        // The password alone: the item keeps its attributes and its label.
        if (password.isEmpty())
            finish(Result::Ok);
        else
            m_vault->setSecret(before.id, password.toUtf8(), finish);
        return;
    }
    if (find(before.profile, before.site, user)) {
        emit failed(tr("There is already a password for this site and this user name."));
        return;
    }
    // Its code goes with it, and takes the place of no other: the key of one that is written over is gone.
    const Entry code = m_loginCodes.value(before.id);
    if (!code.id.isEmpty() && codeOf(before.profile, before.site, user)) {
        emit failed(tr("There is already a one-time code for this site and this user name. Delete one of the two first."));
        return;
    }
    // Another user is another item for the Secret Service: it is added with the other attributes as they were, then the old one goes.
    Attributes attributes = before.attributes;
    attributes.insert(QStringLiteral("user"), user);
    // Each is there under the new name before anything goes under the old one.
    const auto now = std::make_shared<Entry>(before); // as it is when its password is read
    const auto store = [this, attributes, before, now, code, finish, renewed = !password.isEmpty()](const QByteArray &secret, const QByteArray &key) {
        const auto leave = [this, attributes, before, now, code, finish, renewed] {
            m_wanted = attributes;
            m_renamed = *now;
            m_renewed = renewed;
            m_vault->remove(before.id, [this, code, finish](Result result) {
                if (result == Result::Ok && !code.id.isEmpty())
                    m_vault->remove(code.id, finish);
                else
                    finish(result);
            });
        };
        const Attributes names = codeAttributes(before.profile, before.site, attributes.value(QStringLiteral("user")));
        m_vault->add(loginLabel(attributes), attributes, secret, [this, leave, names, held = std::make_shared<QByteArray>(key), finish](Result result) {
            if (result != Result::Ok) {
                finish(result);
            } else if (held->isEmpty()) {
                leave();
            } else {
                m_vault->add(codeLabel(names), names, *held, [leave, held, finish](Result result) {
                    wipe(*held);
                    if (result == Result::Ok)
                        leave();
                    else
                        finish(result);
                });
            }
        });
    };
    const auto withKey = [this, code, store, finish](const QByteArray &secret) {
        if (code.id.isEmpty()) {
            store(secret, {});
            return;
        }
        m_vault->secret(code.id, [store, finish, held = std::make_shared<QByteArray>(secret)](Result result, QByteArray key) {
            // (an empty one would go nowhere, and the code with it)
            if (result == Result::Ok && !key.isEmpty())
                store(*held, key);
            else
                finish(result == Result::Ok ? Result::Failed : result);
            wipe(key);
            wipe(*held);
        });
    };
    if (!password.isEmpty()) {
        withKey(password.toUtf8());
        return;
    }
    // (a browser may have saved another one since the list was read, which the synchronisation is not to take for the one that it knows)
    loginsNow(m_vault, before.profile, before.site, before.user, [this, id = before.id, now, withKey, finish](Result, const QList<Entry> &found) {
        for (const Entry &one : found) {
            if (one.id == id)
                *now = one;
        }
        m_vault->secret(id, [withKey, finish](Result result, QByteArray secret) {
            if (result == Result::Ok)
                withKey(secret);
            else
                finish(result);
            wipe(secret);
        });
    });
}

void PasswordsApp::remove()
{
    const Entry *entry = find(m_current);
    if (!entry)
        return;
    // The question named both. The password first: a code that stays is in the list, and one that is gone cannot be made again.
    const QString code = m_loginCodes.value(entry->id).id;
    m_vault->remove(m_current, [this, code](Result result) {
        if (result != Result::Ok || code.isEmpty()) {
            say(result);
            refresh();
            return;
        }
        m_vault->remove(code, [this](Result result) {
            if (result != Result::Ok)
                emit failed(tr("The password is deleted, but not its one-time code: it is in the list by itself."));
            refresh();
        });
    });
}

void PasswordsApp::removeCode()
{
    const QString code = chosenCode().id;
    if (code.isEmpty())
        return;
    m_codes.conceal();
    m_vault->remove(code, [this](Result result) {
        say(result);
        refresh();
    });
}

QString PasswordsApp::problem(const QString &site, const QString &user) const
{
    const QString origin = siteOf(site);
    Entry entry;
    if (!entryOf({{}, loginAttributes(origin, user), {}, 0, false}, &entry))
        return tr("Type the address of a website, such as example.com.");
    if (!keepableUser(user))
        return tr("The user name is too long, or holds a character that cannot be kept.");
    if (find(QString(), origin, user))
        return tr("There is already a password for this site and this user name.");
    return {};
}

void PasswordsApp::add(const QString &site, const QString &user, const QString &password)
{
    if (const QString why = problem(site, user); !why.isEmpty()) {
        emit failed(why);
        return;
    }
    if (password.isEmpty() || !keepable(password, kMaxPassword)) {
        emit failed(tr("The password is too long, or holds a line break."));
        return;
    }
    if (m_vault->plain() && !survives(password)) {
        emit failed(tr("The Vault has no password of its own and would change this one: it holds “\\” or starts with a space. Choose another one."));
        return;
    }
    const Attributes attributes = loginAttributes(siteOf(site), user);
    m_vault->add(loginLabel(attributes), attributes, password.toUtf8(), [this, attributes](Result result) {
        say(result);
        if (result == Result::Ok)
            m_wanted = attributes;
        refresh();
        if (result == Result::Ok)
            emit kept();
    });
}

// All of them ------------------------------------------------------------------------------------

void PasswordsApp::setWorking(bool working)
{
    m_working = working;
    emit changed();
}

void PasswordsApp::read(const QStringList &ids, std::function<void(const QString &, QByteArray &)> each, std::function<void(Result)> done, int at)
{
    if (at >= ids.size()) {
        done(Result::Ok);
        return;
    }
    m_vault->secret(ids.at(at), [this, ids, at, each = std::move(each), done = std::move(done), turn = m_turn](Result result, QByteArray secret) mutable {
        if (turn != m_turn || result != Result::Ok) {
            wipe(secret);
            // (after a lock nobody is there to be told)
            if (turn == m_turn)
                done(result);
            return;
        }
        each(ids.at(at), secret);
        wipe(secret);
        read(ids, std::move(each), std::move(done), at + 1);
    });
}

void PasswordsApp::check()
{
    if (m_working)
        return;
    confirmed([this] {
        struct Found
        {
            QByteArray key = QByteArray(32, '\0');
            QHash<QByteArray, QSet<QString>> sites;
            QHash<QString, QByteArray> marks;
            QHash<QString, Check> checks;
        };
        const auto found = std::make_shared<Found>();
        if (!systemRandom(found->key.data(), size_t(found->key.size())))
            return;
        QStringList ids;
        for (const Entry &entry : std::as_const(m_entries)) {
            if (entry.kind == kLogin)
                ids.append(entry.id);
        }
        setWorking(true);
        read(
            ids,
            [this, found](const QString &id, QByteArray &secret) {
                const Entry *entry = find(id);
                QString text = textOf(secret);
                if (!entry || text.isEmpty())
                    return;
                // Two passwords are compared by a mark made with a key that lives as long as this check.
                const QByteArray mark = QMessageAuthenticationCode::hash(text.toUtf8(), found->key, QCryptographicHash::Sha256);
                found->sites[mark].insert(entry->site);
                found->marks.insert(id, mark);
                found->checks.insert(id, {guessBits(text, entry->user, entry->site) < kEasyBits, 1});
                wipe(text);
            },
            [this, found](Result result) {
                m_working = false;
                say(result);
                if (result == Result::Ok) {
                    for (auto it = found->checks.begin(); it != found->checks.end(); ++it)
                        it->uses = int(found->sites.value(found->marks.value(it.key())).size());
                    m_checks = found->checks;
                    m_checked = true;
                    m_onlyFlagged = flagged() > 0;
                    if (!m_onlyFlagged)
                        emit told(tr("No password is easy to guess or used for several sites."));
                }
                show();
            });
    });
}

void PasswordsApp::readFile(const QUrl &file)
{
    if (m_working)
        return;
    dropPlan();
    const QString path = file.toLocalFile();
    QFile f(path);
    if (!QFileInfo(path).isFile() || !f.open(QIODevice::ReadOnly)) {
        emit failed(tr("This file could not be read."));
        return;
    }
    QByteArray bytes = f.read(kMaxFile + 1);
    const auto read = wiped(readCsv(bytes, m_vault->plain()), [](CsvLogins &file) { wipe(file.logins); });
    wipe(bytes);
    if (read->error == QLatin1String("big"))
        emit failed(tr("This file is too big to be a list of passwords."));
    else if (read->error == QLatin1String("columns"))
        emit failed(tr("This file has no columns of addresses and passwords. Export a CSV file from the other browser or password manager."));
    else if (!read->error.isEmpty())
        emit failed(tr("This is not a CSV file."));
    else if (read->logins.isEmpty() && read->skipped.isEmpty())
        emit failed(tr("There is no password in this file."));
    else {
        m_file = path;
        confirmed([this, read] { compare(read); });
    }
}

void PasswordsApp::compare(const std::shared_ptr<CsvLogins> &file)
{
    // The passwords that are there already, for the same site and user, are read to know which ones change.
    QHash<QString, int> at;
    QHash<QString, qint64> dates;
    for (int i = 0; i < file->logins.size(); ++i) {
        if (const Entry *entry = file->logins.at(i).password.isEmpty() ? nullptr : find(QString(), file->logins.at(i).site, file->logins.at(i).user)) {
            at.insert(entry->id, i);
            dates.insert(entry->id, entry->changed);
        }
    }
    const auto same = std::make_shared<QSet<int>>();
    m_passwordsLeft = int(std::count_if(file->logins.cbegin(), file->logins.cend(), [](const Login &login) { return login.passwordLeft; })
                          + std::count_if(file->skipped.cbegin(), file->skipped.cend(), [](const CsvLogins::Skipped &line) { return line.password; }));
    m_codesLeft = int(std::count_if(file->logins.cbegin(), file->logins.cend(), [](const Login &login) { return login.otherCode; })
                      + std::count_if(file->skipped.cbegin(), file->skipped.cend(), [](const CsvLogins::Skipped &line) { return line.code; }));
    m_codesThere = 0;
    setWorking(true);
    this->read(
        at.keys(),
        [file, at, same](const QString &id, QByteArray &secret) {
            QString text = textOf(secret);
            if (text == file->logins.at(at.value(id)).password)
                same->insert(at.value(id));
            wipe(text);
        },
        [this, file, at, dates, same](Result result) {
            m_working = false;
            emit changed();
            if (result != Result::Ok) {
                say(result);
                return;
            }
            QHash<int, QString> ids;
            for (auto it = at.cbegin(); it != at.cend(); ++it)
                ids.insert(it.value(), it.key());
            QVariantList added, altered, coded, skipped;
            const auto row = [](const QString &site, const QString &user, const QString &what, int key) {
                return QVariantMap{{QStringLiteral("key"), what + QString::number(key)},
                                   {QStringLiteral("site"), site},
                                   {QStringLiteral("user"), user},
                                   {QStringLiteral("what"), what},
                                   {QStringLiteral("code"), QString()}};
            };
            int codes = 0;
            for (int i = 0; i < file->logins.size(); ++i) {
                const Login &login = file->logins.at(i);
                // The key that is here is never written over: the file may be of the day before the site gave a new one.
                const bool there = !login.code.isEmpty() && codeAt(login) != nullptr, code = !login.code.isEmpty() && !there;
                const QString id = ids.value(i);
                const bool password = !login.password.isEmpty() && !same->contains(i);
                const QString what = login.passwordLeft ? QStringLiteral("left") : login.password.isEmpty() ? QStringLiteral("none") : !password ? QStringLiteral("same") : id.isEmpty() ? QStringLiteral("added") : QStringLiteral("changed");
                QVariantMap line = row(login.site.isEmpty() ? login.issuer : login.site, login.user, what, i);
                line.insert(QStringLiteral("code"), code ? QStringLiteral("added") : there ? QStringLiteral("there") : login.otherCode ? QStringLiteral("other") : QString());
                (!password ? (code ? coded : skipped) : id.isEmpty() ? added : altered).append(line);
                codes += code;
                m_codesThere += there;
                if (password || code)
                    m_changes.append({id, dates.value(id), login, password, code});
            }
            for (int i = 0; i < file->skipped.size(); ++i)
                skipped.append(row(file->skipped.at(i).site, file->skipped.at(i).user, file->skipped.at(i).why, i));
            m_planRows.setRows(altered + added + coded + skipped);
            emit changed();
            emit planned(int(added.size()), int(altered.size()), int(skipped.size()), codes);
        });
}

void PasswordsApp::applyPlan()
{
    if (m_working)
        return;
    m_importing = true;
    m_stopped = false;
    m_added = m_altered = m_left = m_coded = 0;
    setWorking(true);
    // The browser may have saved a password while the plan was on screen: what it kept stays, and the result says how many.
    m_vault->list(everything(), [this, turn = m_turn](Result result, const Vault::Contents &contents) {
        if (turn != m_turn)
            return;
        if (result != Result::Ok) {
            applied(result);
            return;
        }
        take(contents);
        QList<Change> planned;
        for (Change &change : m_changes) {
            const Entry *now = change.password ? find(QString(), change.login.site, change.login.user) : nullptr;
            // (one that only brings a code is looked at just before it is written)
            if (!change.password || change.id.isEmpty() ? !now : now && now->id == change.id && now->changed == change.changed) {
                planned.append(std::move(change));
            } else {
                wipe(change.login.password);
                wipe(change.login.code);
                ++m_left;
                m_codesLeft += change.code;
            }
        }
        m_changes = std::move(planned);
        applyNext(0);
    });
}

void PasswordsApp::applyNext(int at)
{
    if (at >= m_changes.size()) {
        applied(Result::Ok);
        return;
    }
    const Change &change = m_changes.at(at);
    if (!change.password) {
        applyCode(at);
        return;
    }
    const auto next = [this, at, isNew = change.id.isEmpty(), turn = m_turn](Result result) {
        // (the one the Vault was writing when the session locked counts too)
        if (result == Result::Ok && (turn == m_turn || m_stopped))
            ++(isNew ? m_added : m_altered);
        if (turn != m_turn)
            return;
        if (result == Result::Ok)
            applyCode(at);
        else
            applied(result);
    };
    // The list was read before the first one: this one may be another since.
    loginsNow(m_vault, QString(), change.login.site, change.login.user, [this, at, next, turn = m_turn](Result result, const QList<Entry> &found) {
        if (turn != m_turn)
            return;
        if (result != Result::Ok) {
            next(result);
            return;
        }
        const Change &change = m_changes.at(at);
        const bool same = change.id.isEmpty() ? found.isEmpty() : std::any_of(found.cbegin(), found.cend(), [&](const Entry &entry) { return entry.id == change.id && entry.changed == change.changed; });
        if (!same) {
            // (its code too: the browser's login may be another account than the file's)
            ++m_left;
            m_codesLeft += change.code;
            emit changed();
            applyNext(at + 1);
        } else if (change.id.isEmpty()) {
            const Attributes attributes = loginAttributes(change.login.site, change.login.user);
            m_vault->add(loginLabel(attributes), attributes, change.login.password.toUtf8(), next);
        } else {
            m_vault->setSecret(change.id, change.login.password.toUtf8(), next);
        }
    });
}

Attributes PasswordsApp::codePlace(const Login &login)
{
    return login.site.isEmpty() ? codeAttributes(login.issuer, login.user) : codeAttributes(QString(), login.site, login.user);
}

const Entry *PasswordsApp::codeAt(const Login &login) const
{
    if (!login.site.isEmpty())
        return codeOf(QString(), login.site, login.user);
    const auto it = std::find_if(m_entries.cbegin(), m_entries.cend(), [&](const Entry &entry) { return entry.kind == kCode && entry.site.isEmpty() && entry.issuer == login.issuer && entry.user == login.user; });
    return it == m_entries.cend() ? nullptr : &*it;
}

void PasswordsApp::applyCode(int at)
{
    const Change &change = m_changes.at(at);
    if (!change.code) {
        applyNext(at + 1);
        return;
    }
    // An item with the same names would be written over, with the key it holds.
    const Attributes names = codePlace(change.login);
    m_vault->list({names}, [this, at, names, turn = m_turn](Result result, const Vault::Contents &contents) {
        if (turn != m_turn)
            return;
        if (result != Result::Ok || contents.locked) {
            applied(contents.locked ? Result::Locked : result);
            return;
        }
        if (!contents.items.isEmpty()) {
            // (it came since the plan was on screen)
            ++m_codesThere;
            emit changed();
            applyNext(at + 1);
            return;
        }
        m_vault->add(codeLabel(names), names, m_changes.at(at).login.code.toUtf8(), [this, at, turn](Result result) {
            if (result == Result::Ok && (turn == m_turn || m_stopped))
                ++m_coded;
            if (turn != m_turn)
                return;
            if (result == Result::Ok)
                applyNext(at + 1);
            else
                applied(result);
        });
    });
}

void PasswordsApp::applied(Result result)
{
    wipePlan();
    m_importing = false;
    m_working = false;
    refresh();
    // The file is offered to the Trash only when the Vault took everything it was given.
    if (result == Result::Ok && m_planOfCodes) {
        // (the picture still holds the keys of all of them)
        if (m_file.isEmpty())
            emit told(tr("One-time codes added: %1.").arg(m_coded));
        emit codesKept(m_coded, !m_file.isEmpty());
    } else if (result == Result::Ok)
        emit imported(m_added, m_altered, m_left, m_coded);
    else if (m_planOfCodes)
        emit failed(tr("The Vault refused a code: the import stopped. One-time codes added: %1.").arg(m_coded));
    else
        emit failed(tr("The Vault refused a password: the import stopped after %1 added and %2 changed. The file is where it was.").arg(m_added).arg(m_altered));
}

void PasswordsApp::wipePlan()
{
    for (Change &change : m_changes) {
        wipe(change.login.password);
        wipe(change.login.code);
    }
    m_changes.clear();
    m_planRows.setRows({});
    m_planNote.clear();
}

void PasswordsApp::dropPlan()
{
    wipePlan();
    m_planOfCodes = false;
    m_passwordsLeft = m_codesLeft = m_codesThere = 0;
    m_file.clear();
}

void PasswordsApp::trashFile()
{
    m_passwordsLeft = m_codesLeft = m_codesThere = 0;
    if (m_file.isEmpty())
        return;
    if (QFile::moveToTrash(m_file))
        emit told(tr("The file is in the Trash. Empty the Trash to delete what it holds."));
    else
        emit failed(tr("The file could not be moved to Trash. It still holds your secrets in clear."));
    m_file.clear();
}

void PasswordsApp::exportTo(const QUrl &file)
{
    const QString path = file.toLocalFile();
    if (m_working || path.isEmpty())
        return;
    confirmed([this, path] {
        QStringList ids;
        for (const Entry &entry : std::as_const(m_entries)) {
            if (entry.kind == kLogin)
                ids.append(entry.id);
        }
        const auto logins = wiped(QList<Login>(), [](QList<Login> &list) { wipe(list); });
        setWorking(true);
        read(
            ids,
            [this, logins](const QString &id, QByteArray &secret) {
                if (const Entry *entry = find(id))
                    logins->append({entry->site, entry->user, textOf(secret), {}, false, {}});
            },
            [this, logins, path](Result result) {
                setWorking(false);
                bool written = false;
                if (result == Result::Ok) {
                    QByteArray text = writeCsv(*logins);
                    QSaveFile out(path);
                    // For its owner alone, before the first byte.
                    written = out.open(QIODevice::WriteOnly) && out.setPermissions(QFile::ReadOwner | QFile::WriteOwner) && out.write(text) == text.size() && out.commit();
                    wipe(text);
                }
                if (written && logins->size() == 1)
                    emit told(tr("1 password exported. The file holds it in clear: delete it once it has served."));
                else if (written)
                    emit told(tr("%n passwords exported. The file holds them in clear: delete it once it has served.", nullptr, int(logins->size())));
                else if (result == Result::Ok)
                    emit failed(tr("The file could not be written."));
                else
                    say(result);
            });
    }, Confirmation::What::Export);
}

} // namespace passwords
