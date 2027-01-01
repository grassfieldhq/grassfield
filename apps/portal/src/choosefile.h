// A file the person gives to José (ADR-0127 D-9; docs/specs/jose.md section 4): run by the shell as "grassfield-portal --choose-file <title>", from "A File…" in her panel.
//
// It asks for the Open panel as any application does, through the portal's frontend (org.freedesktop.portal.FileChooser), and waits for
// the person. It opens nothing itself: the path of the one file goes on its output, and the shell reads it as one the person gave
// with Ask José… (docs/specs/jose.md section 7). It serves nobody and keeps nothing.
#pragma once

#include <QDBusConnection>
#include <QEventLoop>
#include <QObject>
#include <QString>
#include <QVariantMap>

namespace grassfield::portal {

// Its exits.
enum class ChooseExit {
    Chosen = 0,
    // No portal, or one that does not answer as it should.
    Failed = 1,
    Usage = 2,
    // The person closed the panel.
    GivenUp = 3,
};

class ChooseFile : public QObject
{
    Q_OBJECT

public:
    ChooseFile(const QDBusConnection &bus, const QString &title);

    // Until the person has chosen or given up. `path` is the file, when there is one.
    ChooseExit run(QString &path);

    // The object a request is answered on, known before it is made: the answer can come before the reply to the call does.
    static QString requestPath(const QString &sender, const QString &token);
    // What an answer says ("uris" of the portal's Response): one file of this computer.
    static ChooseExit read(uint code, const QVariantMap &results, QString &path);

private Q_SLOTS:
    void answered(uint code, const QVariantMap &results);

private:
    bool listen(const QString &path);
    void end(ChooseExit exit);

    QDBusConnection m_bus;
    QString m_title;
    QString m_listened;
    QString m_path;
    ChooseExit m_exit = ChooseExit::Failed;
    bool m_over = false;
    QEventLoop m_loop;
};

bool isChooseFileInvocation(int argc, char **argv);
int chooseFileMain(int argc, char **argv);

} // namespace grassfield::portal
