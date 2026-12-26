// Shared by the Grassfield apps: a request to the running shell whose answer nobody waits for (a menu row that opens one of the shell's
// panels). The shell is named by its directory (runmode.h), never by a configuration Quickshell would look up from QS_*.
#pragma once

#include "runmode.h"

#include <QProcess>
#include <QProcessEnvironment>
#include <QString>
#include <QStringList>

namespace grassfield::apps
{

// `qs ipc ... call <target> <function>`. False when there is no shell to ask (a development session that names none) or no `qs`.
inline bool askShell(const QString &target, const QString &function)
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
    process.setArguments(ipc + QStringList{target, function});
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

} // namespace grassfield::apps
