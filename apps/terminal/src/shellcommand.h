// What a pane runs and the environment it gets (docs/specs/terminal.md, "The program in the pane"; ADR-0078 section 5). Pure
// functions of their request: nothing here reads the process environment or starts anything.
//
// The shell integration (prompts, commands, folders and titles marked by the shell) comes from Ghostty's own package,
// ghostty-shell-integration: this file only sets the variables and arguments each shell needs to load those scripts. They are
// never copied (ADR-0078 section 2).
#pragma once

#include <QByteArray>
#include <QList>
#include <functional>

namespace terminal {

using Environment = QList<QByteArray>; // NAME=value, as execve takes it

QByteArray environmentValue(const Environment &env, const QByteArray &name); // null when unset
void setEnvironmentValue(Environment &env, const QByteArray &name, const QByteArray &value);
void unsetEnvironmentValue(Environment &env, const QByteArray &name);

// The environment this process was started with, read once in main() before Qt or the app changes it (QT_QUICK_CONTROLS_STYLE,
// the activation token…): programs in a pane get the session's own.
Environment processEnvironment();

struct ShellRequest {
    QList<QByteArray> command; // the person's command (-e); empty runs `shell`
    QByteArray shell;          // the person's login shell, an absolute path
    Environment environment;   // the session's
    QByteArray version;        // TERM_PROGRAM_VERSION
    QByteArray integration;    // the folder of the integration scripts (/usr/share/ghostty); empty for none
    bool ownTerminfo = false;  // the xterm-ghostty entry is installed
    // Tells whether a file can be read (tests give their own).
    std::function<bool(const QByteArray &)> readable;
};

struct ShellCommand {
    QByteArray program;         // what to look for: a path, or a name looked up in PATH
    QList<QByteArray> arguments; // argv, the first one included
    Environment environment;
    bool integrated = false;    // the integration scripts were set up
};

ShellCommand prepareShell(const ShellRequest &request);

// The files to try for `program`, in order: itself when it holds a '/', else each folder of the environment's PATH.
QList<QByteArray> programCandidates(const QByteArray &program, const Environment &environment);

// The login shell of the account: SHELL when it names a file that can be run, else the account's own, else /bin/sh.
QByteArray loginShell(const Environment &environment);

} // namespace terminal
