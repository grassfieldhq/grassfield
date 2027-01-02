// apps/keywindow.h, shared by the five apps (ADR-0039 step 17; the integrator's decision on #88): a window keeps its key
// look while a shell menu or the Control Center holds the keyboard, and only another window taking the focus makes it inactive.
// Here because this binary is the apps' offscreen QML suite with Qt's private window-system API, which is how a test takes the
// focus away as the compositor does when a shell layer takes the keyboard. The shell's side: tests/unit/tst_keywindowfile.qml.
#include "dragpicture.h"
#include "inputcolors.h"
#include "inputsecrets.h"
#include "keywindow.h"

#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQuickWindow>
#include <QRasterWindow>
#include <QTemporaryDir>
#include <QtGui/qpa/qwindowsysteminterface.h>

#include <gtest/gtest.h>

#ifndef ACTIVITY_ROOT
#error "ACTIVITY_ROOT: the repository's root (build-direct.sh and CMakeLists.txt define it)"
#endif

namespace {

using grassfield::apps::heldKeyWindow;
using grassfield::apps::keyWindowNames;

void spin(int ms)
{
    QElapsedTimer t;
    t.start();
    while (t.elapsed() < ms)
        QCoreApplication::processEvents(QEventLoop::AllEvents, 10);
}

// As the shell writes it: a whole new file in its place (FileView's atomic write).
void replace(const QString &path, const QByteArray &text)
{
    QFile f(path + QStringLiteral(".tmp"));
    ASSERT_TRUE(f.open(QIODevice::WriteOnly));
    f.write(text);
    f.close();
    QFile::remove(path);
    ASSERT_TRUE(QFile::rename(path + QStringLiteral(".tmp"), path));
}

QByteArray naming(qint64 pid, const char *appId)
{
    return "{\"v\":1,\"pid\":" + QByteArray::number(pid) + ",\"appId\":\"" + appId + "\"}\n";
}

TEST(KeyWindow, TheFileNamesAClientByItsPidElseItsAppId)
{
    const qint64 me = 4242;
    const QString app = QStringLiteral("org.grassfield.Settings");
    EXPECT_TRUE(keyWindowNames(naming(me, "org.other"), me, app)) << "the pid when the shell knows it";
    EXPECT_FALSE(keyWindowNames(naming(1, "org.grassfield.Settings"), me, app)) << "a known pid wins over the app id";
    EXPECT_TRUE(keyWindowNames(naming(0, "org.grassfield.Settings"), me, app)) << "the app id while the pid is not known";
    EXPECT_FALSE(keyWindowNames(naming(0, ""), me, QString())) << "nobody";
    EXPECT_FALSE(keyWindowNames("{\"v\":2,\"pid\":4242,\"appId\":\"\"}", me, app)) << "another version";
    EXPECT_FALSE(keyWindowNames("{\"v\":1,\"pid\":\"4242\",\"appId\":\"\"}", me, app)) << "a pid that is not a number";
    EXPECT_FALSE(keyWindowNames("{\"v\":1,\"pid\":4242}", me, app)) << "no app id";
    EXPECT_FALSE(keyWindowNames("not json", me, app));
    EXPECT_FALSE(keyWindowNames(QByteArray(), me, app)) << "no file";
    // José beside a selected text (ADR-0127 D-7): the colour of her headscarf, and nothing that is not one word.
    EXPECT_EQ(grassfield::apps::joseBeside("{\"v\":1,\"pid\":0,\"appId\":\"\",\"jose\":\"gold\"}"), QStringLiteral("gold"));
    EXPECT_EQ(grassfield::apps::joseBeside(naming(me, "org.other")), QString());
    EXPECT_EQ(grassfield::apps::joseBeside("{\"v\":1,\"jose\":\"<b>x</b>\"}"), QString());
    EXPECT_EQ(grassfield::apps::joseBeside("{\"v\":2,\"jose\":\"gold\"}"), QString());
}

TEST(KeyWindow, OnlyTheLastWindowWhileNoneIsFocused)
{
    auto *a = reinterpret_cast<QWindow *>(0x10);
    auto *b = reinterpret_cast<QWindow *>(0x20);
    EXPECT_EQ(heldKeyWindow(nullptr, a, true), a);
    EXPECT_EQ(heldKeyWindow(b, a, true), nullptr) << "a focused window is key by itself";
    EXPECT_EQ(heldKeyWindow(nullptr, a, false), nullptr) << "the shell names another client";
    EXPECT_EQ(heldKeyWindow(nullptr, nullptr, true), nullptr);
}

// The whole path: the file, the app's focus, Appearance.heldKeyWindow and Appearance.looksKey in a real Grassfield.Ui window.
TEST(KeyWindow, TheWindowStaysKeyWhileTheShellHoldsTheKeyboardForIt)
{
    ASSERT_NE(qGuiApp, nullptr);
    QTemporaryDir state;
    ASSERT_TRUE(state.isValid());
    qputenv("GRASSFIELD_STATE_HOME", state.path().toUtf8());
    const QString oldName = QGuiApplication::desktopFileName();
    QGuiApplication::setDesktopFileName(QStringLiteral("org.grassfield.Test"));
    const QString path = state.path() + QStringLiteral("/keywindow.json");
    EXPECT_EQ(grassfield::apps::keyWindowFile(), path);
    const qint64 me = QCoreApplication::applicationPid();

    {
        QQmlApplicationEngine engine;
        new grassfield::apps::KeyWindow(&engine);
        engine.addImportPath(QStringLiteral(ACTIVITY_ROOT "/ui"));
        engine.loadData("import QtQuick\nimport Grassfield.Ui\nWindow { visible: true; width: 100; height: 100\n"
                        "    readonly property bool keyLook: Appearance.looksKey(this, active) }");
        auto *win = qobject_cast<QQuickWindow *>(engine.rootObjects().value(0));
        ASSERT_NE(win, nullptr);
        const auto keyLook = [win] { return win->property("keyLook").toBool(); };
        const auto focus = [](QWindow *w) {
            QWindowSystemInterface::handleFocusWindowChanged(w, Qt::ActiveWindowFocusReason);
            QWindowSystemInterface::flushWindowSystemEvents();
            spin(50);
        };
        focus(win);
        EXPECT_TRUE(win->isActive() && keyLook()) << "focused";
        focus(nullptr);
        EXPECT_TRUE(!win->isActive() && !keyLook()) << "no file: Window.active alone, as before";

        focus(win);
        replace(path, naming(me, "org.grassfield.Test"));
        spin(150);
        focus(nullptr);
        EXPECT_TRUE(!win->isActive() && keyLook()) << "a shell menu holds the keyboard: the window stays key";
        replace(path, naming(1, "org.other"));
        spin(150);
        EXPECT_FALSE(keyLook()) << "another window took the focus: inactive";
        replace(path, naming(me, "org.grassfield.Test"));
        spin(150);
        EXPECT_FALSE(keyLook()) << "named again without the focus coming back (a stale window): not key";

        focus(win);
        focus(nullptr);
        EXPECT_TRUE(keyLook()) << "a menu again";
        replace(path, naming(0, ""));
        spin(150);
        EXPECT_FALSE(keyLook()) << "Spotlight, a dialog or the desktop: nobody";

        focus(win);
        replace(path, naming(0, "org.grassfield.Test"));
        spin(150);
        focus(nullptr);
        EXPECT_TRUE(keyLook()) << "the app id while the shell has no pid";
        QFile::remove(path);
        spin(150);
        EXPECT_FALSE(keyLook()) << "the file gone: nobody";
    }
    QGuiApplication::setDesktopFileName(oldName);
    qunsetenv("GRASSFIELD_STATE_HOME");
}

// H1 of the 2026-11 audit: outside a dev session the file was in $XDG_RUNTIME_DIR itself, whose every entry (any program's
// socket, lock or pid file) made each running app read and parse it again. It lives in $XDG_RUNTIME_DIR/grassfield now; the
// runtime directory is watched only until that folder exists.
TEST(KeyWindow, OnlyGrassfieldsRuntimeFolderIsWatched)
{
    ASSERT_NE(qGuiApp, nullptr);
    QTemporaryDir runtime;
    ASSERT_TRUE(runtime.isValid());
    const QByteArray oldRuntime = qgetenv("XDG_RUNTIME_DIR");
    qunsetenv("GRASSFIELD_STATE_HOME");
    qputenv("XDG_RUNTIME_DIR", runtime.path().toUtf8());
    const QString folder = runtime.path() + QStringLiteral("/grassfield");
    const QString path = folder + QStringLiteral("/keywindow.json");
    EXPECT_EQ(grassfield::apps::keyWindowFile(), path);
    const auto touch = [](const QString &file) {
        QFile f(file);
        ASSERT_TRUE(f.open(QIODevice::WriteOnly));
        f.write("x");
    };
    {
        QQmlApplicationEngine engine;
        auto *watch = new grassfield::apps::KeyWindow(&engine);
        // No folder yet (the shell has not written): the runtime directory, until it appears.
        EXPECT_EQ(watch->watchedDirectories(), QStringList{runtime.path()});
        ASSERT_TRUE(QDir().mkpath(folder));
        spin(200);
        EXPECT_EQ(watch->watchedDirectories(), QStringList{folder}) << "the folder there: the runtime directory let go";

        // Other programs' files in the runtime directory: not one read.
        const int reads = watch->reads();
        for (int i = 0; i < 20; ++i) {
            touch(runtime.path() + QStringLiteral("/other-%1.sock").arg(i));
            QFile::remove(runtime.path() + QStringLiteral("/other-%1.sock").arg(i));
        }
        spin(200);
        EXPECT_EQ(watch->reads(), reads);

        // The shell's file in the folder: read.
        replace(path, naming(QCoreApplication::applicationPid(), ""));
        spin(200);
        EXPECT_GT(watch->reads(), reads);
    }
    if (oldRuntime.isEmpty())
        qunsetenv("XDG_RUNTIME_DIR");
    else
        qputenv("XDG_RUNTIME_DIR", oldRuntime);
}

// ui/i18n/inputcolors.h, shared the same way (audit A12-04): the text an input method holds back is painted with the palette's highlight,
// which takes the colours a field gives its selection when it takes the focus, and nothing else of the palette.
TEST(InputColors, TheWaitingTextWearsTheFieldsSelection)
{
    const QColor window = QGuiApplication::palette().color(QPalette::Window);
    QQmlApplicationEngine engine;
    engine.addImportPath(QStringLiteral(ACTIVITY_ROOT "/ui"));
    GrassfieldInput::followColors(&engine);
    engine.loadData("import QtQuick\nimport Grassfield.Ui\nWindow { width: 100; height: 100; visible: true\n"
                    "property color back: Appearance.highlight\nproperty color ink: Appearance.highlightText\nTextInput { focus: true } }");
    ASSERT_FALSE(engine.rootObjects().isEmpty());
    auto *root = qobject_cast<QWindow *>(engine.rootObjects().constFirst());
    ASSERT_TRUE(root);
    QWindowSystemInterface::handleFocusWindowChanged(root, Qt::ActiveWindowFocusReason);
    QWindowSystemInterface::flushWindowSystemEvents();
    spin(100);
    ASSERT_TRUE(QGuiApplication::focusObject());
    EXPECT_EQ(QGuiApplication::palette().color(QPalette::Active, QPalette::Highlight), root->property("back").value<QColor>());
    EXPECT_EQ(QGuiApplication::palette().color(QPalette::Active, QPalette::HighlightedText), root->property("ink").value<QColor>());
    EXPECT_EQ(QGuiApplication::palette().color(QPalette::Window), window);
}

// ui/i18n/inputsecrets.h: a key that Qt holds in its queue and a text the input method gives right after it reach a password field in
// that order. A field that closes itself on a key (its host takes it away) loses the text that followed, not the program.
TEST(InputSecrets, TheLettersOfAPasswordKeepTheirOrder)
{
    GrassfieldInput::keepSecrets();
    QQmlApplicationEngine engine;
    engine.loadData("import QtQuick\nWindow { id: w; width: 100; height: 100; visible: true\n"
                    "property string typed: loader.item ? loader.item.text : \"gone\"\n"
                    "Loader { id: loader; focus: true; sourceComponent: TextInput { focus: true; echoMode: TextInput.Password; onAccepted: loader.active = false } } }");
    ASSERT_FALSE(engine.rootObjects().isEmpty());
    auto *root = qobject_cast<QWindow *>(engine.rootObjects().constFirst());
    ASSERT_TRUE(root);
    QWindowSystemInterface::handleFocusWindowChanged(root, Qt::ActiveWindowFocusReason);
    QWindowSystemInterface::flushWindowSystemEvents();
    spin(100);
    ASSERT_TRUE(QGuiApplication::focusObject());
    const auto key = [root](int code, const QString &text) {
        QWindowSystemInterface::handleKeyEvent(root, QEvent::KeyPress, code, Qt::NoModifier, text);
        QWindowSystemInterface::handleKeyEvent(root, QEvent::KeyRelease, code, Qt::NoModifier, text);
    };
    const auto commit = [](const QString &text) {
        QInputMethodEvent event;
        event.setCommitString(text);
        QCoreApplication::sendEvent(QGuiApplication::focusObject(), &event);
    };
    key(Qt::Key_M, QStringLiteral("m"));
    commit(QStringLiteral("ê"));
    key(Qt::Key_T, QStringLiteral("t"));
    commit(QStringLiteral("é"));
    EXPECT_EQ(root->property("typed").toString(), QStringLiteral("mêté"));

    key(Qt::Key_Return, QStringLiteral("\r"));
    commit(QStringLiteral("ï"));
    EXPECT_EQ(root->property("typed").toString(), QStringLiteral("gone"));
}

// ui/i18n/dragpicture.h: Qt keeps where a drag's picture goes for the next time it paints it, so the picture is painted once more, and
// once only, after it opened. Another window is painted as it was.
class CountedWindow : public QRasterWindow
{
public:
    int paints = 0;

protected:
    void paintEvent(QPaintEvent *) override { ++paints; }
};

// Qt's window for that picture is a class it does not export: this one answers to its name.
class CountedPicture : public CountedWindow
{
public:
    void *qt_metacast(const char *name) override { return qstrcmp(name, "QShapedPixmapWindow") == 0 ? this : CountedWindow::qt_metacast(name); }
};

TEST(DragPicture, IsPaintedOnceMoreWhenItsDragRuns)
{
    GrassfieldDrag::keepPicture();
    CountedPicture picture;
    picture.resize(32, 32);
    picture.setVisible(true);
    QWindowSystemInterface::flushWindowSystemEvents();
    EXPECT_EQ(picture.paints, 1); // as Qt opens it, before the drag starts
    spin(200);
    EXPECT_EQ(picture.paints, 2);
    QWindowSystemInterface::handleExposeEvent(&picture, QRect(QPoint(), picture.size()));
    QWindowSystemInterface::flushWindowSystemEvents();
    spin(200);
    EXPECT_EQ(picture.paints, 3); // what Qt asks itself, and no more

    CountedWindow window;
    window.resize(32, 32);
    window.setVisible(true);
    spin(200);
    EXPECT_EQ(window.paints, 1);
}

} // namespace
