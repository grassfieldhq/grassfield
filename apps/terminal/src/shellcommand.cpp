#include "shellcommand.h"

#include <pwd.h>
#include <unistd.h>

extern char **environ;

namespace terminal {

namespace {

qsizetype indexOfName(const Environment &env, const QByteArray &name)
{
    for (qsizetype i = 0; i < env.size(); ++i) {
        const QByteArray &e = env.at(i);
        if (e.size() > name.size() && e.at(name.size()) == '=' && e.startsWith(name))
            return i;
    }
    return -1;
}

QByteArray baseName(const QByteArray &path)
{
    return path.mid(path.lastIndexOf('/') + 1);
}

// Appends "NAME=value" pairs only when a shell's setup went through, so a refusal leaves the environment as it was.
struct Setup {
    QList<QByteArray> arguments; // argv[1…]
    QList<QPair<QByteArray, QByteArray>> set;
    bool ok = false;
};

// bash reads ENV at start only in POSIX mode; the script leaves that mode and reads the usual files itself. What the person
// asked of bash is handed to it in GHOSTTY_BASH_INJECT and GHOSTTY_BASH_RCFILE. A bash that runs one command (-c) or that was
// asked for POSIX mode is left alone.
Setup bashSetup(const ShellRequest &r, const QList<QByteArray> &args)
{
    Setup s;
    const QByteArray script = r.integration + "/shell-integration/bash/ghostty.bash";
    if (!r.readable(script))
        return s;
    QByteArray inject("1"), rcfile;
    s.arguments << "--posix";
    for (qsizetype i = 0; i < args.size(); ++i) {
        const QByteArray &a = args.at(i);
        if (a == "--posix")
            return {};
        if (a == "-" || a == "--") { // the rest are not options
            s.arguments += args.mid(i);
            break;
        }
        if (a == "--norc" || a == "--noprofile") {
            inject += ' ' + a;
        } else if (a == "--rcfile" || a == "--init-file") {
            if (i + 1 < args.size())
                rcfile = args.at(++i);
        } else if (a.size() > 1 && a.at(0) == '-' && a.at(1) != '-' && a.contains('c')) {
            return {};
        } else {
            s.arguments << a;
        }
    }
    s.set << qMakePair(QByteArray("GHOSTTY_BASH_INJECT"), inject);
    if (!rcfile.isEmpty())
        s.set << qMakePair(QByteArray("GHOSTTY_BASH_RCFILE"), rcfile);
    const QByteArray env = environmentValue(r.environment, "ENV");
    if (!env.isNull())
        s.set << qMakePair(QByteArray("GHOSTTY_BASH_ENV"), env);
    s.set << qMakePair(QByteArray("ENV"), script);
    // POSIX mode would use ~/.sh_history.
    const QByteArray home = environmentValue(r.environment, "HOME");
    if (environmentValue(r.environment, "HISTFILE").isNull() && !home.isEmpty()) {
        s.set << qMakePair(QByteArray("HISTFILE"), home + "/.bash_history");
        s.set << qMakePair(QByteArray("GHOSTTY_BASH_UNEXPORT_HISTFILE"), QByteArray("1"));
    }
    s.ok = true;
    return s;
}

// zsh reads its files from ZDOTDIR; the integration's own .zshenv puts the person's folder back and goes on.
Setup zshSetup(const ShellRequest &r, const QList<QByteArray> &args)
{
    Setup s;
    const QByteArray dir = r.integration + "/shell-integration/zsh";
    if (!r.readable(dir + "/.zshenv"))
        return s;
    s.arguments = args;
    const QByteArray old = environmentValue(r.environment, "ZDOTDIR");
    if (!old.isNull())
        s.set << qMakePair(QByteArray("GHOSTTY_ZSH_ZDOTDIR"), old);
    s.set << qMakePair(QByteArray("ZDOTDIR"), dir);
    s.ok = true;
    return s;
}

// fish, Elvish and Nushell load vendor files from the data folders: the integration's folder goes first, and its script takes
// it out again.
Setup dataDirsSetup(const ShellRequest &r, const QList<QByteArray> &args, const QByteArray &shell)
{
    Setup s;
    const QByteArray dir = r.integration + "/shell-integration";
    if (!r.readable(dir + '/' + shell))
        return s;
    if (shell == "nushell") {
        for (const QByteArray &a : args) {
            if (a == "--command" || a.startsWith("--command=") || a == "--lsp" || (a.size() > 1 && a.at(0) == '-' && a.at(1) != '-' && a.contains('c')))
                return {};
        }
        s.arguments << "--execute" << "use ghostty *";
    }
    s.arguments += args;
    s.set << qMakePair(QByteArray("GHOSTTY_SHELL_INTEGRATION_XDG_DIR"), dir);
    const QByteArray dirs = environmentValue(r.environment, "XDG_DATA_DIRS");
    s.set << qMakePair(QByteArray("XDG_DATA_DIRS"), dir + ':' + (dirs.isEmpty() ? QByteArray("/usr/local/share:/usr/share") : dirs));
    s.ok = true;
    return s;
}

} // namespace

QByteArray environmentValue(const Environment &env, const QByteArray &name)
{
    const qsizetype i = indexOfName(env, name);
    return i < 0 ? QByteArray() : QByteArray(env.at(i).constData() + name.size() + 1, env.at(i).size() - name.size() - 1);
}

void setEnvironmentValue(Environment &env, const QByteArray &name, const QByteArray &value)
{
    unsetEnvironmentValue(env, name);
    env << name + '=' + value;
}

void unsetEnvironmentValue(Environment &env, const QByteArray &name)
{
    for (qsizetype i = indexOfName(env, name); i >= 0; i = indexOfName(env, name))
        env.removeAt(i);
}

Environment processEnvironment()
{
    static const Environment atStart = [] {
        Environment env;
        for (char **e = environ; e && *e; ++e)
            env << QByteArray(*e);
        return env;
    }();
    return atStart;
}

ShellCommand prepareShell(const ShellRequest &r)
{
    ShellCommand c;
    c.environment = r.environment;
    c.arguments = r.command.isEmpty() ? QList<QByteArray>{r.shell} : r.command;
    c.program = c.arguments.constFirst();

    // Another terminal's traces, and this process's own launch.
    for (const char *name : {"VTE_VERSION", "WINDOWID", "TERMCAP", "COLUMNS", "LINES", "TERM_SESSION_ID", "OSC7577_TOKEN", "XDG_ACTIVATION_TOKEN", "DESKTOP_STARTUP_ID",
                             "GHOSTTY_RESOURCES_DIR", "GHOSTTY_BIN_DIR", "GHOSTTY_SHELL_FEATURES", "GHOSTTY_BASH_INJECT", "GHOSTTY_BASH_RCFILE", "GHOSTTY_BASH_ENV",
                             "GHOSTTY_BASH_UNEXPORT_HISTFILE", "GHOSTTY_ZSH_ZDOTDIR", "GHOSTTY_SHELL_INTEGRATION_XDG_DIR"})
        unsetEnvironmentValue(c.environment, name);
    setEnvironmentValue(c.environment, "TERM", r.ownTerminfo ? "xterm-ghostty" : "xterm-256color");
    setEnvironmentValue(c.environment, "COLORTERM", "truecolor");
    setEnvironmentValue(c.environment, "TERM_PROGRAM", "grassfield-terminal");
    setEnvironmentValue(c.environment, "TERM_PROGRAM_VERSION", r.version);

    if (r.integration.isEmpty() || !r.readable)
        return c;
    const QByteArray shell = baseName(c.program);
    const QList<QByteArray> args = c.arguments.mid(1);
    Setup s;
    if (shell == "bash")
        s = bashSetup(r, args);
    else if (shell == "zsh")
        s = zshSetup(r, args);
    else if (shell == "fish" || shell == "elvish")
        s = dataDirsSetup(r, args, shell);
    else if (shell == "nu")
        s = dataDirsSetup(r, args, "nushell");
    if (!s.ok)
        return c;
    c.arguments = QList<QByteArray>{c.arguments.constFirst()} + s.arguments;
    for (const auto &pair : std::as_const(s.set))
        setEnvironmentValue(c.environment, pair.first, pair.second);
    setEnvironmentValue(c.environment, "GHOSTTY_RESOURCES_DIR", r.integration);
    // A remote computer gets a TERM it knows; sudo keeps the terminfo entry. The cursor stays the person's choice (terminal.json)
    // and the pane's name is this app's work: a prompt that names the window keeps doing so, and nothing else pretends to.
    setEnvironmentValue(c.environment, "GHOSTTY_SHELL_FEATURES", "ssh-env,sudo");
    c.integrated = true;
    return c;
}

QList<QByteArray> programCandidates(const QByteArray &program, const Environment &environment)
{
    if (program.contains('/'))
        return {program};
    QByteArray path = environmentValue(environment, "PATH");
    if (path.isEmpty())
        path = "/usr/local/bin:/usr/bin:/bin";
    QList<QByteArray> out;
    const QList<QByteArray> folders = path.split(':');
    for (const QByteArray &folder : folders)
        out << (folder.isEmpty() ? QByteArray("./") + program : folder + '/' + program);
    return out;
}

QByteArray loginShell(const Environment &environment)
{
    const auto runs = [](const QByteArray &p) { return p.startsWith('/') && ::access(p.constData(), X_OK) == 0; };
    const QByteArray shell = environmentValue(environment, "SHELL");
    if (runs(shell))
        return shell;
    if (const passwd *entry = ::getpwuid(::getuid()); entry && entry->pw_shell && runs(entry->pw_shell))
        return entry->pw_shell;
    return "/bin/sh";
}

} // namespace terminal
