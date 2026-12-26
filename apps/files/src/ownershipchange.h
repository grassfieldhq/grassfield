#pragma once

#include "ownership.h"

#include <QObject>
#include <QUrl>

#include <atomic>
#include <memory>
#include <optional>

class QEventLoopLocker;

// One "Take Ownership…" (ADR-0092): the item pinned for as long as this lives, what Files found, the system's question, and what came of it.
// FilesApp makes it for a card's sheet; it ends itself after the change, or with close(). Tests: tests/unit/files/tst_ownershipchange.cpp.
class OwnershipChange : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString name READ name CONSTANT)
    // "looking", "ready", "refused", "asking"
    Q_PROPERTY(QString phase READ phase NOTIFY changed)
    Q_PROPERTY(bool folder READ folder NOTIFY changed)
    // The folder is the person's already: what it holds is what there is to take.
    Q_PROPERTY(bool mine READ mine NOTIFY changed)
    Q_PROPERTY(bool enclosed READ enclosed WRITE setEnclosed NOTIFY changed)
    Q_PROPERTY(QString owner READ owner NOTIFY changed)
    Q_PROPERTY(QString place READ place NOTIFY changed)
    Q_PROPERTY(QString countText READ countText NOTIFY changed)
    Q_PROPERTY(QString warning READ warning NOTIFY changed)
    Q_PROPERTY(QString reason READ reason NOTIFY changed)
    // A card is there to say what comes of it; without one FilesApp does.
    Q_PROPERTY(bool heard MEMBER m_heard NOTIFY heardChanged)

public:
    explicit OwnershipChange(const QUrl &url, QObject *parent = nullptr);
    ~OwnershipChange() override;

    // The program that asks for an administrator: pkexec, in a development session only the one GRASSFIELD_FILES_PKEXEC names. Empty: nothing is offered.
    static QString asker();
    static void setAskerForTests(const QString &program);
    // Tests: what surroundings() reads.
    static void setSurroundingsForTests(std::function<Ownership::Surroundings()> read);

    // Where the item was, and once ended() is said, where it is.
    QUrl url() const { return m_url; }
    QString name() const;
    QString phase() const { return m_phase; }
    bool folder() const { return m_look.folder; }
    bool mine() const { return m_known && m_look.state.uid == m_me.uid; }
    bool enclosed() const { return m_enclosed; }
    void setEnclosed(bool enclosed);
    QString owner() const;
    QString place() const;
    QString countText() const;
    QString warning() const;
    QString reason() const;
    bool heard() const { return m_heard; }

    // Looks once more, then asks. Answers "", or why it doesn't: one item at a time in this Files, and there has to be a way to ask.
    Q_INVOKABLE QString begin();
    // What to say of a change that has ended: the program's exit code, and whether the item is the person's now or as it was.
    static QString outcome(int code, bool taken, bool untouched, bool enclosed, const QString &name);

    // The sheet was put away. Nothing while the system asks or works.
    Q_INVOKABLE void close();

signals:
    void changed();
    void heardChanged();
    // `trouble`: what to tell the person, empty when all went well. This deletes itself afterwards.
    void ended(const QString &trouble);

private:
    struct Pin;
    void look(bool thenAsk);
    void ask();
    void after(int code);
    void setPhase(const QString &phase);
    static QString sentence(Ownership::Stop stop, const QByteArray &at);

    QUrl m_url;
    std::shared_ptr<Pin> m_pin;
    std::shared_ptr<std::atomic<bool>> m_interrupt;
    std::unique_ptr<QEventLoopLocker> m_keepsFiles;
    Ownership::Account m_me;
    Ownership::Look m_look;
    QString m_owner;
    QString m_phase = QStringLiteral("looking");
    bool m_known = false;
    bool m_heard = false;
    bool m_enclosed = false;
};
