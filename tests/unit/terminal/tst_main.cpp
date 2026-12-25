// The Terminal unit tests' main (ADR-0078): a QGuiApplication around the cases (fonts, colours and images need one), always
// offscreen but for the GPU pass that tst_view.cpp starts under Xvfb, in a home of their own: no shell started here reads or writes
// the person's files.
#include "shellcommand.h"

#include <QDir>
#include <QGuiApplication>
#include <QTemporaryDir>

#include <gtest/gtest.h>

int main(int argc, char **argv)
{
    QTemporaryDir home;
    const bool gpu = qEnvironmentVariableIsSet("GRASSFIELD_TEST_XCB");
    qputenv("QT_QPA_PLATFORM", gpu ? "xcb" : "offscreen");
    if (gpu)
        qunsetenv("QT_QUICK_BACKEND"); // the first pass left it
    else
        qputenv("QT_QUICK_BACKEND", "software");
    qputenv("HOME", home.path().toLocal8Bit());
    for (const char *name : {"XDG_CONFIG_HOME", "XDG_DATA_HOME", "XDG_STATE_HOME", "XDG_CACHE_HOME", "ZDOTDIR", "ENV", "BASH_ENV", "HISTFILE", "PROMPT_COMMAND"})
        qunsetenv(name);
    qputenv("PATH", "/usr/local/bin:/usr/bin:/bin");
    qputenv("LANG", "C.UTF-8");
    // No case speaks to the session this runs in: the ones that need a bus start their own.
    qputenv("DBUS_SESSION_BUS_ADDRESS", "unix:path=/nonexistent");
    terminal::processEnvironment();
    QGuiApplication app(argc, argv);
    ::testing::InitGoogleTest(&argc, argv);
    return RUN_ALL_TESTS();
}
