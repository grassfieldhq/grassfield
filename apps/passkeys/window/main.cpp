// grassfield-passkeys-window: the window that asks before a passkey is made or used (docs/specs/passkeys.md; ADR-0117). Started by
// grassfield-passkeys for one question, which it reads on its standard input as JSON; a "yes" is one line on the standard output, "yes" and the place
// of the account. Anything else (refused, closed, stopped) says nothing and ends with 1.
//
// It holds no secret and decides nothing: the proof that it is the person comes after it, from polkit.
#include "appearance.h"
#include "inputcolors.h"
#include "inputsecrets.h"
#include "runmode.h"
#include "textrender.h"
#include "translationloader.h"
#include "windowchrome.h"

#include <QDir>
#include <QGuiApplication>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QQmlApplicationEngine>
#include <QUrl>

#include <cstdio>

#include <poll.h>
#include <unistd.h>

#ifndef GRASSFIELD_PASSKEYS_QML_DIR
#define GRASSFIELD_PASSKEYS_QML_DIR "/usr/share/grassfield/passkeys/qml"
#endif

namespace {

constexpr qsizetype kLongestQuestion = 64 * 1024;
constexpr int kQuestionMs = 5000;

// Whole, or nothing: a bounded read, in a bounded time.
QByteArray question()
{
    QByteArray text;
    char piece[4096];
    pollfd input{STDIN_FILENO, POLLIN, 0};
    while (text.size() <= kLongestQuestion && ::poll(&input, 1, kQuestionMs) == 1) {
        const ssize_t size = ::read(STDIN_FILENO, piece, sizeof piece);
        if (size == 0)
            return text;
        if (size < 0)
            return {};
        text.append(piece, size);
    }
    return {};
}

} // namespace

class Asker : public QObject
{
    Q_OBJECT

public:
    // -1: no.
    Q_INVOKABLE void answer(int account)
    {
        if (m_answered)
            return;
        m_answered = true;
        if (account >= 0) {
            std::printf("yes %d\n", account);
            std::fflush(stdout);
        }
        QCoreApplication::exit(account >= 0 ? 0 : 1);
    }

private:
    bool m_answered = false;
};

int main(int argc, char **argv)
{
    const QJsonObject asked = QJsonDocument::fromJson(question()).object();
    if (asked.isEmpty()) {
        std::fputs("grassfield-passkeys-window: started by grassfield-passkeys, with a question\n", stderr);
        return 2;
    }
    // One small window for a few seconds: no compiler for its QML.
    qputenv("QV4_FORCE_INTERPRETER", "1");
    QGuiApplication app(argc, argv);
    grassfield::apps::applyTextRenderType();
    new grassfield::apps::ChromeTagger(&app);
    grassfield::i18n::installForApplication();
    QCoreApplication::setApplicationName(QStringLiteral("grassfield-passkeys-window"));
    QCoreApplication::setOrganizationName(QStringLiteral("Grassfield"));
    // An id of its own: the shell shows it as Passwords and gives it no tile (PK14, WindowTiling.js `questionOf`).
    QGuiApplication::setDesktopFileName(QStringLiteral("org.grassfield.Passkeys"));

    Asker asker;
    AppearanceSettings look;
    QQmlApplicationEngine engine;
    GrassfieldInput::keepSecrets();
    GrassfieldInput::followColors(&engine);
    engine.addImportPath(QStringLiteral("/usr/lib/qt6/qml"));
    const QStringList devPaths = qEnvironmentVariable("QML_IMPORT_PATH").split(QDir::listSeparator(), Qt::SkipEmptyParts);
    for (auto it = devPaths.crbegin(); it != devPaths.crend(); ++it)
        engine.addImportPath(*it);
    engine.setInitialProperties({{QStringLiteral("asker"), QVariant::fromValue(&asker)},
                                 {QStringLiteral("look"), QVariant::fromValue(&look)},
                                 {QStringLiteral("question"), asked.toVariantMap()},
                                 {QStringLiteral("testAnswer"), grassfield::apps::runmode::devValue("PASSKEYS_TEST_ANSWER")}});
    QObject::connect(
        &engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.load(QUrl::fromLocalFile(QStringLiteral(GRASSFIELD_PASSKEYS_QML_DIR "/PasskeyAlert.qml")));
    if (engine.rootObjects().isEmpty())
        return 1;
    return QGuiApplication::exec();
}

#include "main.moc"
