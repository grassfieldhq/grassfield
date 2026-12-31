// Grassfield Passwords' backend (docs/specs/passwords.md; ADR-0114): the passwords that Sanaga and the network places keep in the Vault. A password is
// read from the Vault only after the person's confirmation, one at a time, and let go as soon as it has served; nothing is written but in the Vault,
// and nothing goes to the network.
#pragma once

#include "appearance.h"
#include "codes.h"
#include "confirmation.h"
#include "csv.h"
#include "devices.h"
#include "passkeys.h"
#include "rowmodel.h"
#include "vault.h"

#include <QDBusConnection>
#include <QHash>
#include <QMimeData>
#include <QPointer>
#include <QTimer>
#include <QUrl>
#include <QVariantMap>

#include <functional>
#include <memory>

namespace passwords {

using messages::RowModel;

class PasswordsApp : public AppearanceSettings
{
    Q_OBJECT
    // "opening" (the first answer is awaited), "absent" (no Vault in this session), "locked" or "ready".
    Q_PROPERTY(QString state READ state NOTIFY changed)
    // Part of the Vault is locked, though something of it is listed.
    Q_PROPERTY(bool partly READ partly NOTIFY changed)
    // The list, without any password or key: rows {key, kind, title, user, first, easy, uses, code}. `total`: before the search and the filter. `code`: the account has
    // one-time codes.
    Q_PROPERTY(messages::RowModel *entries READ entries CONSTANT)
    Q_PROPERTY(int total READ total NOTIFY changed)
    Q_PROPERTY(QString query READ query WRITE setQuery NOTIFY changed)
    // The one chosen: {key, kind, site, title, user, profile, changed, easy, uses, code}; empty when there is none.
    Q_PROPERTY(QString current READ current WRITE setCurrent NOTIFY changed)
    Q_PROPERTY(QVariantMap entry READ entry NOTIFY changed)
    // Its password while it is shown (kShownMs at most), else "".
    Q_PROPERTY(QString shown READ shown NOTIFY shownChanged)
    // The person's confirmation is awaited, or the Vault's answer to a long question (the check, an import, an export).
    Q_PROPERTY(bool waiting READ waiting NOTIFY changed)
    Q_PROPERTY(bool working READ working NOTIFY changed)
    // An import is being written: closing the window now would stop it halfway (Main.qml).
    Q_PROPERTY(bool importing READ importing NOTIFY changed)
    // The passwords were checked since the window opened: how many are to change, and the list of these alone.
    Q_PROPERTY(bool checked READ checked NOTIFY changed)
    Q_PROPERTY(int flagged READ flagged NOTIFY changed)
    Q_PROPERTY(bool onlyFlagged READ onlyFlagged WRITE setOnlyFlagged NOTIFY changed)
    // What the person is to know of a plan: the export code of another app is one of several.
    Q_PROPERTY(QString planNote READ planNote NOTIFY changed)
    // How many passwords of the file the import leaves out: said before it, and again before the file goes to the Trash.
    Q_PROPERTY(int passwordsLeft READ passwordsLeft NOTIFY changed)
    // Its codes that are not kept, and those that were not added because the Vault has one with their name: that one stays, and nothing says that it is the same.
    Q_PROPERTY(int codesLeft READ codesLeft NOTIFY changed)
    Q_PROPERTY(int codesThere READ codesThere NOTIFY changed)
    // What an import would do: rows {key, site, user, what, code}. `what`: "added", "changed", "none" (the line only has a code), "left" (it has a password too, without
    // a website), or why it is skipped (csv.h, or "same"). `code`: "added", "there" (the Vault has one with these names, which stays: it is not compared with the file’s), "other" (one that cannot be kept), or "".
    Q_PROPERTY(messages::RowModel *plan READ plan CONSTANT)
    // The window has the keyboard (Main.qml): a password shows only then.
    Q_PROPERTY(bool front READ front WRITE setFront NOTIFY changed)
    // The other part of the window.
    Q_PROPERTY(passwords::Passkeys *passkeys READ passkeys CONSTANT)
    // The file that carries the logins between the person's devices.
    Q_PROPERTY(passwords::Devices *devices READ devices CONSTANT)
    // The one-time codes: of the account chosen, and one that is being added.
    Q_PROPERTY(passwords::Codes *codes READ codes CONSTANT)

public:
    static constexpr int kShownMs = 30 * 1000;
    static constexpr int kCopiedMs = 60 * 1000;

    // Outside of the app: the program of the passkeys, the folder of the synchronisation's state ("": there is none) and systemctl ("": no unit is touched).
    struct Places
    {
        QString passkeys = QString::fromLatin1(Passkeys::kProgram);
        QString state;
        QString systemctl;
    };

    PasswordsApp(Vault *vault, Confirmation *confirmation, const Places &places, QObject *parent = nullptr);
    PasswordsApp(Vault *vault, Confirmation *confirmation)
        : PasswordsApp(vault, confirmation, Places())
    {
    }
    ~PasswordsApp() override;

    QString state() const { return m_state; }
    bool partly() const { return m_partly; }
    RowModel *entries() { return &m_rows; }
    int total() const { return m_entries.size(); }
    QString query() const { return m_query; }
    void setQuery(const QString &query);
    QString current() const { return m_current; }
    void setCurrent(const QString &id);
    QVariantMap entry() const;
    QString shown() const { return m_shown; }
    bool waiting() const { return m_waiting; }
    bool working() const { return m_working; }
    bool importing() const { return m_importing; }
    bool checked() const { return m_checked; }
    int flagged() const;
    bool onlyFlagged() const { return m_onlyFlagged; }
    void setOnlyFlagged(bool only);
    RowModel *plan() { return &m_planRows; }
    QString planNote() const { return m_planNote; }
    int passwordsLeft() const { return m_passwordsLeft; }
    int codesLeft() const { return m_codesLeft; }
    int codesThere() const { return m_codesThere; }
    bool front() const { return m_front; }
    void setFront(bool front);
    Passkeys *passkeys() { return &m_passkeys; }
    Devices *devices() { return &m_devices; }
    Codes *codes() { return &m_codes; }

    // The session's lock (logind's LockedHint, which the shell sets): everything read is let go, and the sheets close.
    void followLock(const QDBusConnection &system);

    Q_INVOKABLE void unlock();
    Q_INVOKABLE void openSite();
    Q_INVOKABLE void copyUser();
    // After the confirmation.
    Q_INVOKABLE void reveal();
    Q_INVOKABLE void conceal();
    // The password and the code: something else is chosen, or shows.
    Q_INVOKABLE void concealAll();
    Q_INVOKABLE void copyPassword();
    Q_INVOKABLE void check();
    // The confirmation, then editable(): save() is refused without it. An empty password stays the one there is.
    Q_INVOKABLE void edit();
    // The sheet was closed: what the confirmation allowed is over.
    Q_INVOKABLE void leaveEdit() { m_editing.clear(); }
    Q_INVOKABLE void save(const QString &user, const QString &password);
    // The login or the account chosen, with its code; or its code alone.
    Q_INVOKABLE void remove();
    Q_INVOKABLE void removeCode();
    // What is wrong with a login that would be added, "" when nothing is; then add() keeps it.
    Q_INVOKABLE QString problem(const QString &site, const QString &user) const;
    Q_INVOKABLE void add(const QString &site, const QString &user, const QString &password);
    Q_INVOKABLE QString generate(int length, bool symbols) const { return passwords::generate(length, symbols); }
    // A file: read, compared after the confirmation, then planned(); applyPlan() writes it; dropPlan() lets the passwords go, trash() moves the file.
    Q_INVOKABLE void readFile(const QUrl &file);
    Q_INVOKABLE void applyPlan();
    Q_INVOKABLE void dropPlan();
    Q_INVOKABLE void trashFile();
    Q_INVOKABLE void exportTo(const QUrl &file);

    // Tests only.
    std::function<bool(const QString &program, const QStringList &args)> start;
    int shownMs = kShownMs;
    int copiedMs = kCopiedMs;

public slots:
    void refresh();

signals:
    void changed();
    void shownChanged();
    // One sentence to show: something failed, or was done.
    void failed(const QString &message);
    void told(const QString &message);
    void editable();
    // A login was added or saved.
    void kept();
    // A code was. `fromFile`: the picture that it came from still holds its key, and trashFile() moves it.
    void codeKept(bool fromFile);
    // `codes`: the one-time codes that are added, with a password or not.
    void planned(int added, int changed, int skipped, int codes);
    // `left`: what the Vault holds of these changed after the plan was made, and stays as it is.
    void imported(int added, int changed, int left, int codes);
    // The accounts of an export code were, `codes` of them. `fromFile`: as with codeKept().
    void codesKept(int codes, bool fromFile);
    // The session locks: the window closes its sheets.
    void lockedAway();

private slots:
    void onSessionChanged(const QString &interface, const QVariantMap &values);

private:
    using Result = Vault::Result;
    using Next = std::function<void()>;
    struct Check
    {
        bool easy = false;
        int uses = 1;
    };
    struct Change
    {
        QString id; // "": added
        qint64 changed; // the item's date when the plan was made
        Login login;
        // What of it is written.
        bool password = true;
        bool code = false;
    };

    void confirmed(Next next, Confirmation::What what = Confirmation::What::Passwords);
    void ask();
    void runNext();
    void setWorking(bool working);
    void show();
    void take(const Vault::Contents &contents);
    const Entry *find(const QString &id) const;
    const Entry *find(const QString &profile, const QString &site, const QString &user) const;
    // Where the code of a line of a file goes, and the one that is there.
    static Attributes codePlace(const Login &login);
    const Entry *codeAt(const Login &login) const;
    // This item is in the list, and holds a password: not the key of a code.
    bool isPassword(const QString &id) const;
    // The code of this login, whether the login is there or not.
    const Entry *codeOf(const QString &profile, const QString &site, const QString &user) const;
    // The code of the one chosen, an empty one when it has none.
    Entry chosenCode() const;
    void say(Result result);
    // The passwords of these entries, one after the other; `each` takes one and may keep it; `done` at the end, or at the first failure.
    void read(const QStringList &ids, std::function<void(const QString &id, QByteArray &secret)> each, std::function<void(Result)> done, int at = 0);
    void compare(const std::shared_ptr<CsvLogins> &file);
    void applyNext(int at);
    void applyCode(int at);
    void applied(Result result);
    void wipePlan();
    QString dateText(qint64 seconds) const;
    QString momentText(qint64 seconds) const;
    void copy(const QString &text, bool secret, const QString &said);
    void uncopy();

    Vault *m_vault;
    Confirmation *m_confirmation;
    QString m_state = QStringLiteral("opening");
    bool m_partly = false;
    // The logins, the codes that stand alone, the network places; and the codes of the logins, by the login's item.
    QList<Entry> m_entries;
    QHash<QString, Entry> m_loginCodes;
    QHash<QString, Check> m_checks;
    RowModel m_rows;
    RowModel m_planRows;
    QString m_planNote;
    bool m_planOfCodes = false;
    int m_passwordsLeft = 0, m_codesLeft = 0, m_codesThere = 0;
    Passkeys m_passkeys;
    Devices m_devices;
    Codes m_codes;
    QString m_query;
    QString m_current;
    QString m_shown;
    QString m_editing;
    // The attributes of a login, or of a code, just kept: the next list chooses it.
    Attributes m_wanted;
    Attributes m_wantedCode;
    // The item it was before its user name changed.
    Entry m_renamed;
    bool m_renewed = false; // with a new password
    bool m_front = false;
    bool m_waiting = false;
    bool m_working = false;
    bool m_checked = false;
    bool m_onlyFlagged = false;
    Next m_next;
    Confirmation::What m_what = Confirmation::What::Passwords;
    bool m_granted = false;
    // Each lock of the session starts another turn; an answer asked for before it is dropped. m_look: the same for each password hidden.
    int m_turn = 0;
    int m_look = 0;
    int m_list = 0;
    QTimer m_grantTimer;
    QTimer m_shownTimer;
    QTimer m_copyTimer;
    QPointer<QMimeData> m_copied;
    QList<Change> m_changes;
    // The import under way, and one that a lock stopped: said when the person is back.
    bool m_importing = false;
    bool m_stopped = false;
    int m_added = 0;
    int m_altered = 0;
    int m_left = 0;
    int m_coded = 0;
    QString m_file;
};

} // namespace passwords
