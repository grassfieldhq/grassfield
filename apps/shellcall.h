// Shared by the Grassfield apps: a request to the running shell whose answer nobody waits for (a menu row that opens one of the shell's
// panels). The shell is named by its directory (runmode.h), never by a configuration Quickshell would look up from QS_*.
#pragma once

#include "runmode.h"

#include <QClipboard>
#include <QGuiApplication>
#include <QProcess>
#include <QProcessEnvironment>
#include <QRegularExpression>
#include <QString>
#include <QStringList>

namespace grassfield::apps
{

// `qs ipc ... call <target> <function> <argument>...`. False when there is no shell to ask (a development session that names none) or no `qs`.
inline bool askShell(const QString &target, const QString &function, const QStringList &arguments = {})
{
    const QStringList ipc = runmode::shellIpcArgs();
    if (ipc.isEmpty()) {
        qWarning("grassfield: %s", qUtf8Printable(runmode::shellIpcRefusal()));
        return false;
    }
    QProcess process;
    QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
    for (const QString &key : env.keys()) {
        if (key.startsWith(QLatin1String("QS_")))
            env.remove(key);
    }
    process.setProcessEnvironment(env);
    process.setProgram(QStringLiteral("qs"));
    process.setArguments(ipc + QStringList{target, function} + arguments);
    process.setStandardInputFile(QProcess::nullDevice());
    process.setStandardOutputFile(QProcess::nullDevice());
    process.setStandardErrorFile(QProcess::nullDevice());
    return process.startDetached();
}

// The Edit menu's Emoji & Characters… (docs/specs/clipboard.md ES-10): the panel opens at the pointer, over the app's window, which gets
// the choice.
inline void openEmojiPanel()
{
    askShell(QStringLiteral("emoji"), QStringLiteral("toggle"));
}

// Ask José… (ADR-0123 D-7, docs/specs/jose.md section 7): José's panel opens over the app's window, with a file or with a text the person
// selected. The app learns nothing from it, and nothing is put to a model before the person asks.

// Whether José can read a file, by the end of its name: the same list as shell/search/Passages.js NAMES (tests/shell/jose_apps.sh).
inline bool joseReads(const QString &path)
{
    static const QRegularExpression names(
        QStringLiteral("\\.(pdf|docx|odt|txt|text|md|markdown|rst|org|tex|csv|tsv|log|srt|vtt|html?|xml|json|ya?ml|toml|ini|conf|cfg)$"), QRegularExpression::CaseInsensitiveOption);
    return names.match(path).hasMatch();
}

inline void askJoseAbout(const QString &path)
{
    if (joseReads(path))
        askShell(QStringLiteral("jose"), QStringLiteral("about"), {path});
}

// The text goes by the selection the middle button pastes, as any selected text does, and never in the arguments of a process, which other
// programs can read.
inline void askJoseOf(const QString &selected)
{
    QClipboard *clipboard = QGuiApplication::clipboard();
    if (selected.isEmpty() || !clipboard->supportsSelection())
        return;
    clipboard->setText(selected, QClipboard::Selection);
    askShell(QStringLiteral("jose"), QStringLiteral("selected"));
}

// A button of José's capsule beside a selection (ADR-0127 D-7; Grassfield.Ui JoseSelection): what it asks, and where the capsule stands in the window, for the
// answer to come in the same place. The text goes as above.
inline void askJoseBeside(const QString &what, const QString &selected, double x, double y, double top, bool writes)
{
    QClipboard *clipboard = QGuiApplication::clipboard();
    if (selected.isEmpty() || !clipboard->supportsSelection())
        return;
    clipboard->setText(selected, QClipboard::Selection);
    askShell(QStringLiteral("jose"), QStringLiteral("beside"),
        {what, QString::number(qRound(x)), QString::number(qRound(y)), QString::number(qRound(top)), writes ? QStringLiteral("true") : QStringLiteral("false")});
}

} // namespace grassfield::apps
