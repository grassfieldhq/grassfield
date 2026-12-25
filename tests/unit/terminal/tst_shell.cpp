// The program in the pane (docs/specs/terminal.md): its environment, the variables each shell needs to load Ghostty's
// integration scripts, and the login shell. The scripts themselves are read by real shells in tst_session.cpp.
#include "print.h"
#include "shellcommand.h"
#include "shellscope.h"

#include <gtest/gtest.h>

using namespace terminal;

namespace {

const QByteArray kScripts("/usr/share/ghostty");

ShellRequest request(const QByteArray &shell, const QList<QByteArray> &command = {}, const Environment &more = {})
{
    ShellRequest r;
    r.shell = shell;
    r.command = command;
    r.environment = Environment{"HOME=/home/kira", "PATH=/usr/bin", "LANG=fr_FR.UTF-8"} + more;
    r.version = "1.0";
    r.integration = kScripts;
    r.ownTerminfo = true;
    r.readable = [](const QByteArray &) { return true; };
    return r;
}

} // namespace

TEST(Shell, ThePaneSaysWhatItIs)
{
    const ShellCommand c = prepareShell(request("/usr/bin/dash", {}, {"TERM=foot", "VTE_VERSION=7600", "WINDOWID=5", "COLUMNS=10", "XDG_ACTIVATION_TOKEN=x"}));
    EXPECT_EQ(environmentValue(c.environment, "TERM"), "xterm-ghostty");
    EXPECT_EQ(environmentValue(c.environment, "COLORTERM"), "truecolor");
    EXPECT_EQ(environmentValue(c.environment, "TERM_PROGRAM"), "grassfield-terminal");
    EXPECT_EQ(environmentValue(c.environment, "TERM_PROGRAM_VERSION"), "1.0");
    EXPECT_EQ(environmentValue(c.environment, "LANG"), "fr_FR.UTF-8");
    for (const char *gone : {"VTE_VERSION", "WINDOWID", "COLUMNS", "XDG_ACTIVATION_TOKEN"})
        EXPECT_TRUE(environmentValue(c.environment, gone).isNull()) << gone;
    EXPECT_EQ(c.environment.count(QByteArray("TERM=xterm-ghostty")), 1);
    EXPECT_FALSE(c.integrated);
    ShellRequest bare = request("/usr/bin/dash");
    bare.ownTerminfo = false;
    EXPECT_EQ(environmentValue(prepareShell(bare).environment, "TERM"), "xterm-256color");
}

TEST(Shell, BashLoadsTheScriptThroughPosixMode)
{
    const ShellCommand c = prepareShell(request("/usr/bin/bash", {"bash", "--norc", "--rcfile", "/x/rc", "-l"}, {"ENV=/mine"}));
    EXPECT_TRUE(c.integrated);
    EXPECT_EQ(c.arguments, (QList<QByteArray>{"bash", "--posix", "-l"}));
    EXPECT_EQ(environmentValue(c.environment, "ENV"), kScripts + "/shell-integration/bash/ghostty.bash");
    EXPECT_EQ(environmentValue(c.environment, "GHOSTTY_BASH_INJECT"), "1 --norc");
    EXPECT_EQ(environmentValue(c.environment, "GHOSTTY_BASH_RCFILE"), "/x/rc");
    EXPECT_EQ(environmentValue(c.environment, "GHOSTTY_BASH_ENV"), "/mine");
    EXPECT_EQ(environmentValue(c.environment, "HISTFILE"), "/home/kira/.bash_history");
    EXPECT_EQ(environmentValue(c.environment, "GHOSTTY_BASH_UNEXPORT_HISTFILE"), "1");
    // The person's own history file is not touched, and the arguments after "--" are not options.
    const ShellCommand own = prepareShell(request("/usr/bin/bash", {"/bin/bash", "--", "-c"}, {"HISTFILE=/h"}));
    EXPECT_TRUE(own.integrated);
    EXPECT_EQ(own.arguments, (QList<QByteArray>{"/bin/bash", "--posix", "--", "-c"}));
    EXPECT_EQ(environmentValue(own.environment, "HISTFILE"), "/h");
    EXPECT_TRUE(environmentValue(own.environment, "GHOSTTY_BASH_UNEXPORT_HISTFILE").isNull());
}

TEST(Shell, ABashThatRunsOneCommandIsLeftAlone)
{
    for (const QList<QByteArray> &command : {QList<QByteArray>{"bash", "-c", "ls"}, QList<QByteArray>{"bash", "-lc", "ls"}, QList<QByteArray>{"bash", "--posix"}}) {
        const ShellCommand c = prepareShell(request("/usr/bin/zsh", command));
        EXPECT_FALSE(c.integrated);
        EXPECT_EQ(c.arguments, command);
        EXPECT_TRUE(environmentValue(c.environment, "ENV").isNull());
        EXPECT_TRUE(environmentValue(c.environment, "GHOSTTY_SHELL_FEATURES").isNull());
    }
}

TEST(Shell, ZshFishElvishAndNushellFindTheirs)
{
    const QByteArray dir = kScripts + "/shell-integration";
    const ShellCommand zsh = prepareShell(request("/usr/bin/zsh", {}, {"ZDOTDIR=/z"}));
    EXPECT_TRUE(zsh.integrated);
    EXPECT_EQ(environmentValue(zsh.environment, "ZDOTDIR"), dir + "/zsh");
    EXPECT_EQ(environmentValue(zsh.environment, "GHOSTTY_ZSH_ZDOTDIR"), "/z");
    EXPECT_TRUE(environmentValue(prepareShell(request("/usr/bin/zsh")).environment, "GHOSTTY_ZSH_ZDOTDIR").isNull());
    for (const char *shell : {"/usr/bin/fish", "/usr/bin/elvish", "/usr/bin/nu"}) {
        const ShellCommand c = prepareShell(request(shell, {}, {"XDG_DATA_DIRS=/a:/b"}));
        EXPECT_TRUE(c.integrated) << shell;
        EXPECT_EQ(environmentValue(c.environment, "XDG_DATA_DIRS"), dir + ":/a:/b");
        EXPECT_EQ(environmentValue(c.environment, "GHOSTTY_SHELL_INTEGRATION_XDG_DIR"), dir);
    }
    EXPECT_EQ(prepareShell(request("/usr/bin/nu")).arguments, (QList<QByteArray>{"/usr/bin/nu", "--execute", "use ghostty *"}));
    EXPECT_EQ(environmentValue(prepareShell(request("/usr/bin/fish")).environment, "XDG_DATA_DIRS"), dir + ":/usr/local/share:/usr/share");
}

TEST(Shell, NoScriptsNoIntegration)
{
    ShellRequest r = request("/usr/bin/bash");
    r.readable = [](const QByteArray &) { return false; };
    EXPECT_FALSE(prepareShell(r).integrated);
    r = request("/usr/bin/bash");
    r.integration.clear();
    const ShellCommand c = prepareShell(r);
    EXPECT_FALSE(c.integrated);
    EXPECT_EQ(c.arguments, QList<QByteArray>{"/usr/bin/bash"});
}

TEST(Shell, APaneInsideAPaneStartsClean)
{
    const ShellCommand first = prepareShell(request("/usr/bin/zsh"));
    ShellRequest second = request("/usr/bin/fish");
    second.environment = first.environment;
    const ShellCommand c = prepareShell(second);
    EXPECT_TRUE(environmentValue(c.environment, "GHOSTTY_ZSH_ZDOTDIR").isNull());
}

TEST(Shell, ProgramsAreFoundAsAShellFindsThem)
{
    const Environment env{"PATH=/a::/b"};
    EXPECT_EQ(programCandidates("vim", env), (QList<QByteArray>{"/a/vim", "./vim", "/b/vim"}));
    EXPECT_EQ(programCandidates("./vim", env), QList<QByteArray>{"./vim"});
    EXPECT_EQ(programCandidates("vim", {}).size(), 3);
}

TEST(Shell, TheLoginShellIsOneThatRuns)
{
    EXPECT_EQ(loginShell({"SHELL=/bin/sh"}), "/bin/sh");
    EXPECT_NE(loginShell({"SHELL=/nowhere/fish"}), "/nowhere/fish");
    EXPECT_TRUE(loginShell({"SHELL=fish"}).startsWith('/'));
}

TEST(Shell, AShellsScopeCarriesTheAppsName)
{
    EXPECT_EQ(ShellScopes::scopeName(QStringLiteral("Grassfield:Hyprland"), 0x1a2b), QStringLiteral("app-Grassfield-org.grassfield.Terminal-00001a2b.scope"));
    EXPECT_EQ(ShellScopes::scopeName(QStringLiteral("my-desk"), 1), QStringLiteral("app-my\\x2ddesk-org.grassfield.Terminal-00000001.scope"));
}
