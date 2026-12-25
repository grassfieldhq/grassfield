// The command line (docs/specs/terminal.md, Interfaces): what xdg-terminal-exec and scripts give, and nothing taken from a
// command's own arguments.
#include "print.h"
#include "launchoptions.h"

#include <gtest/gtest.h>

using namespace terminal;

namespace {

LaunchOptions parse(std::initializer_list<const char *> arguments)
{
    QList<QByteArray> list;
    for (const char *a : arguments)
        list << QByteArray(a);
    return parseLaunchOptions(list);
}

} // namespace

TEST(Launch, NothingOpensAShellInTheRunningApp)
{
    const LaunchOptions o = parse({});
    EXPECT_TRUE(o.error.isEmpty());
    EXPECT_TRUE(o.command.isEmpty());
    EXPECT_FALSE(o.ownProcess());
}

TEST(Launch, EverythingAfterEIsTheCommand)
{
    // Options of the command that look like ours, or like Qt's, are left where they stand.
    const LaunchOptions o = parse({"--hold", "-e", "bash", "-c", "echo --title=x", "--platform", "offscreen", "-e", "--hold"});
    EXPECT_TRUE(o.error.isEmpty());
    EXPECT_TRUE(o.hold);
    EXPECT_EQ(o.command, (QList<QByteArray>{"bash", "-c", "echo --title=x", "--platform", "offscreen", "-e", "--hold"}));
    EXPECT_TRUE(o.title.isEmpty());
    EXPECT_TRUE(o.ownProcess());
    EXPECT_EQ(parse({"--", "htop", "-d", "10"}).command, (QList<QByteArray>{"htop", "-d", "10"}));
}

TEST(Launch, ACommandNeedNotBeText)
{
    const LaunchOptions o = parse({"-e", "cat", "\xff\xfe.txt"});
    EXPECT_EQ(o.command.at(1), QByteArray("\xff\xfe.txt"));
}

TEST(Launch, ValuesComeWithAnEqualsSignOrAfter)
{
    for (const LaunchOptions &o : {parse({"--working-directory=/tmp/a=b", "--app-id=org.omarchy.btop", "--title=Big Top"}),
                                   parse({"--working-directory", "/tmp/a=b", "--app-id", "org.omarchy.btop", "--title", "Big Top"})}) {
        EXPECT_TRUE(o.error.isEmpty());
        EXPECT_EQ(o.workingDirectory, QByteArray("/tmp/a=b"));
        EXPECT_EQ(o.appId, QStringLiteral("org.omarchy.btop"));
        EXPECT_EQ(o.title, QStringLiteral("Big Top"));
        EXPECT_TRUE(o.ownProcess());
    }
    EXPECT_FALSE(parse({"--working-directory=/tmp"}).ownProcess()); // New Terminal at Folder is one more window
    EXPECT_FALSE(parse({"--drop-down"}).ownProcess());
    EXPECT_TRUE(parse({"--drop-down"}).dropDown);
}

TEST(Launch, WrongLinesAreRefusedWithAReason)
{
    EXPECT_FALSE(parse({"-e"}).error.isEmpty());
    EXPECT_FALSE(parse({"-e", ""}).error.isEmpty());
    EXPECT_FALSE(parse({"--title"}).error.isEmpty());
    EXPECT_FALSE(parse({"--frobnicate"}).error.isEmpty());
    EXPECT_FALSE(parse({"--app-id=has space"}).error.isEmpty());
    EXPECT_FALSE(parse({"--app-id="}).error.isEmpty());
    EXPECT_TRUE(parse({"--help"}).help);
    EXPECT_TRUE(parse({"-v"}).version);
    EXPECT_TRUE(launchHelp().contains(QStringLiteral("--working-directory")));
}

TEST(Launch, AnApplicationIdIsAFileName)
{
    EXPECT_TRUE(validAppId(QStringLiteral("org.omarchy.bash_2-x")));
    EXPECT_FALSE(validAppId(QStringLiteral("../x/y")));
    EXPECT_FALSE(validAppId(QStringLiteral("é")));
    EXPECT_FALSE(validAppId(QString(256, QLatin1Char('a'))));
}
