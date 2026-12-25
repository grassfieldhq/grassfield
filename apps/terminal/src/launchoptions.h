// The command line of grassfield-terminal (docs/specs/terminal.md, Interfaces). Read from the raw arguments, before Qt sees
// them: Qt takes its own options (-platform, -display…) out of the list wherever they stand, a command's own included.
#pragma once

#include <QByteArray>
#include <QList>
#include <QString>

namespace terminal {

struct LaunchOptions {
    QByteArray workingDirectory;
    QString appId;
    QString title;
    bool hold = false;     // keep the window when the command ends, whatever its result
    bool dropDown = false; // show or hide the drop-down terminal
    bool help = false;
    bool version = false;
    QList<QByteArray> command; // after -e: the arguments as they came (bytes, they need not be text)
    QString error;             // what is wrong with the line; empty when it can be run

    // A launch that names a command, an identity or --hold runs in a process of its own (ADR-0078 section 4).
    bool ownProcess() const { return !command.isEmpty() || !appId.isEmpty() || !title.isEmpty() || hold; }
};

// `arguments` without the program's own name.
LaunchOptions parseLaunchOptions(const QList<QByteArray> &arguments);

// The text of --help.
QString launchHelp();

// A desktop file name usable as a Wayland application id: letters, digits, '.', '_' and '-', at most 255 of them.
bool validAppId(const QString &id);

} // namespace terminal
