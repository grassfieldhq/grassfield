// The window's side of the synchronisation (sync.h; docs/specs/passwords.md section "Between devices"): what it says of it, when a run starts, and the
// two units of the session that run it while no window is open.
#pragma once

#include "confirmation.h"
#include "sync.h"

#include <QTimer>
#include <QUrl>

namespace passwords {

class Devices : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool on READ on NOTIFY changed)
    // The file's name and its folder, as they are said.
    Q_PROPERTY(QString file READ file NOTIFY changed)
    Q_PROPERTY(QString folder READ folder NOTIFY changed)
    // When both sides were last the same, "" when they never were.
    Q_PROPERTY(QString last READ last NOTIFY changed)
    Q_PROPERTY(bool running READ running NOTIFY changed)
    // It is being turned on or off.
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
    // What stands in the way, as a sentence; "" when nothing does.
    Q_PROPERTY(QString trouble READ trouble NOTIFY changed)
    // The trouble is the file's password: join() with the same file and the new one settles it.
    Q_PROPERTY(bool otherPassword READ otherPassword NOTIFY changed)
    Q_PROPERTY(QUrl url READ url NOTIFY changed)
    // The file was joined with a password that is easy to guess: said until the window closes, and kept nowhere.
    Q_PROPERTY(bool easy READ easy NOTIFY changed)
    // Most logins are gone at once from the "file" or from the "vault" ("" when not): how many, and answer() says what to do.
    Q_PROPERTY(QString goneFrom READ goneFrom NOTIFY changed)
    Q_PROPERTY(int gone READ gone NOTIFY changed)
    // How many passwords of the file the Vault of this computer would change (it has no password): they are right in the file alone.
    Q_PROPERTY(int unfit READ unfit NOTIFY changed)
    // The file's password while it is shown.
    Q_PROPERTY(QString shown READ shown NOTIFY changed)

public:
    // `systemctl`: "" when the units of the session are not to be touched (a development run).
    Devices(Vault *vault, const QString &folder, const QString &systemctl, QObject *parent = nullptr);

    bool on() const { return m_sync.on(); }
    QString file() const;
    QString folder() const;
    QString last() const;
    bool running() const { return m_sync.running(); }
    bool busy() const { return m_busy; }
    QString trouble() const;
    bool otherPassword() const { return m_sync.problem() == Sync::Problem::Password; }
    QUrl url() const { return on() ? QUrl::fromLocalFile(m_sync.file()) : QUrl(); }
    bool easy() const { return m_easy && on(); }
    QString goneFrom() const;
    int gone() const { return goneFrom().isEmpty() ? 0 : m_sync.gone(); }
    int unfit() const { return on() ? m_sync.unfit() : 0; }
    QString shown() const { return m_shown; }

    // How hard the file's password is to guess: "easy" (refused for a new file), "good" or "strong"; "" for none.
    Q_INVOKABLE QString strength(const QString &password) const;
    // One that is long and can be typed on a phone.
    Q_INVOKABLE QString propose() const { return typable(); }
    // Each asks the person first. on() follows, or refused().
    Q_INVOKABLE void create(const QUrl &file, const QString &password);
    Q_INVOKABLE void join(const QUrl &file, const QString &password);
    Q_INVOKABLE void leave();
    Q_INVOKABLE void reveal();
    Q_INVOKABLE void conceal();
    Q_INVOKABLE void copy();
    Q_INVOKABLE void now();
    // To the question of goneFrom().
    Q_INVOKABLE void answer(bool remove);

    // Soon: after the list was read, and after each change.
    void schedule();
    // The session locks.
    void stop();
    Sync *sync() { return &m_sync; }
    // The trouble in words.
    static QString said(Sync::Problem problem);

    // Given by the app: the confirmation, a password into the clipboard, how a moment is written.
    std::function<void(std::function<void()>, Confirmation::What)> confirmed;
    std::function<void(const QString &)> copied;
    std::function<QString(qint64)> momentText;
    // Tests only.
    int soonMs = 1000;
    int laterMs = 5000;
    int shownMs = 30 * 1000;

signals:
    void changed();
    void turnedOn();
    void turnedOff();
    // For the sheet that asked: why it is not on.
    void refused(const QString &message);
    void failed(const QString &message);
    // A run changed the Vault.
    void brought();

private:
    void begin(const QUrl &file, const QString &password, bool isNew);
    void password(std::function<void(const QString &)> then);
    void units(bool on);

    Vault *m_vault;
    QString m_systemctl;
    Sync m_sync;
    QTimer m_soon;
    QTimer m_shownTimer;
    QString m_shown;
    bool m_busy = false;
    bool m_easy = false;
    int m_look = 0;
};

// Whether the session on the screen is this person's and is open; anything that cannot be read is a no.
void sessionOpen(const QDBusConnection &system, QObject *owner, std::function<void(bool)> done);

} // namespace passwords
