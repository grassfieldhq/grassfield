// The Terminal unit tests' main (ADR-0078): a QGuiApplication around the cases (fonts, colours and images need one), always
// offscreen, in a home and a runtime folder of their own: no shell started here reads or writes the person's files.
#include "shellcommand.h"

#include <QDir>
#include <QGuiApplication>
#include <QTemporaryDir>

#include <gtest/gtest.h>

int main(int argc, char **argv)
{
    QTemporaryDir home;
    qputenv("QT_QPA_PLATFORM", "offscreen");
    qputenv("HOME", home.path().toLocal8Bit());
    for (const char *name : {"XDG_CONFIG_HOME", "XDG_DATA_HOME", "XDG_STATE_HOME", "XDG_CACHE_HOME", "ZDOTDIR", "ENV", "BASH_ENV", "HISTFILE", "PROMPT_COMMAND"})
        qunsetenv(name);
    qputenv("PATH", "/usr/local/bin:/usr/bin:/bin");
    qputenv("LANG", "C.UTF-8");
    terminal::processEnvironment();
    QGuiApplication app(argc, argv);
    ::testing::InitGoogleTest(&argc, argv);
    return RUN_ALL_TESTS();
}
