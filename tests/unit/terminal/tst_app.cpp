// The Terminal's core around its panes (docs/specs/terminal.md): keys, settings, the windows to bring back, what is told to the rest of
// the desktop, the one instance. On a session bus of the test's own, where there is a dbus-daemon.
#include "announcer.h"
#include "droppedfiles.h"
#include "keys.h"
#include "print.h"
#include "session.h"
#include "terminalapp.h"
#include "terminalinstance.h"
#include "terminalsettings.h"
#include "windowstate.h"

#include <QClipboard>
#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusReply>
#include <QDeadlineTimer>
#include <QDropEvent>
#include <QElapsedTimer>
#include <QEventLoop>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMimeData>
#include <QProcess>
#include <QQmlComponent>
#include <QQmlEngine>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QWindow>

#include <gtest/gtest.h>

#include <thread>

#include <fcntl.h>
#include <sys/file.h>
#include <unistd.h>

using namespace terminal;

namespace {

bool waitFor(const std::function<bool()> &done, int ms = 10000)
{
    QDeadlineTimer limit(ms);
    while (!done() && !limit.hasExpired())
        QCoreApplication::processEvents(QEventLoop::AllEvents | QEventLoop::WaitForMoreEvents, 20);
    return done();
}

void write(const QString &path, const QByteArray &bytes)
{
    QFile file(path);
    ASSERT_TRUE(file.open(QIODevice::WriteOnly));
    file.write(bytes);
}

QByteArray read(const QString &path)
{
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? file.readAll() : QByteArray();
}

QKeyEvent press(int key, Qt::KeyboardModifiers modifiers, const QString &text = {}, quint32 scan = 0)
{
    return QKeyEvent(QEvent::KeyPress, key, modifiers, scan, 0, 0, text);
}

// A private session bus for one case, stopped with it; `address` is empty where there is no dbus-daemon.
struct PrivateBus {
    PrivateBus()
    {
        daemon.start(QStringLiteral("dbus-daemon"), {QStringLiteral("--session"), QStringLiteral("--nofork"), QStringLiteral("--print-address=1")});
        if (daemon.waitForStarted(5000) && daemon.waitForReadyRead(5000))
            address = QString::fromUtf8(daemon.readLine()).trimmed();
    }
    ~PrivateBus()
    {
        for (const QString &name : std::as_const(names))
            QDBusConnection::disconnectFromBus(name);
        daemon.terminate();
        daemon.waitForFinished(3000);
    }
    QDBusConnection connection(const char *name)
    {
        names << QLatin1String(name);
        return QDBusConnection::connectToBus(address, QLatin1String(name));
    }
    QProcess daemon;
    QString address;
    QStringList names;
};

// The desktop's notification server and whoever listens to the Dock's signals.
class Desktop : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.Notifications") // i18n-ignore: a class info key
public:
    struct Notice {
        QString title, body;
        QStringList actions;
    };
    QList<Notice> notices;
    QList<uint> closed;
    QList<QVariantMap> dock;

public slots:
    Q_SCRIPTABLE uint Notify(const QString &, uint, const QString &, const QString &title, const QString &body, const QStringList &actions, const QVariantMap &, int)
    {
        notices << Notice{title, body, actions};
        return uint(notices.size());
    }
    Q_SCRIPTABLE void CloseNotification(uint id) { closed << id; }
    void onUpdate(const QString &, const QVariantMap &properties) { dock << properties; }

signals:
    Q_SCRIPTABLE void ActionInvoked(uint id, const QString &action);
};

Session::Request request(const QList<QByteArray> &command = {})
{
    Session::Request r;
    r.command = command;
    r.directory = "/tmp";
    r.environment = processEnvironment();
    return r;
}

} // namespace

// --- keys ----------------------------------------------------------------------------------------------------------------

TEST(Keys, OneNameForAKeyAndNoneForWhatTypes)
{
    EXPECT_EQ(Keys::clean(QStringLiteral("ctrl+shift+t")), QStringLiteral("Ctrl+Shift+T"));
    EXPECT_EQ(Keys::clean(QStringLiteral("Meta+F")), QStringLiteral("Meta+F"));
    EXPECT_EQ(Keys::clean(QStringLiteral("Ctrl+Shift+Backtab")), QStringLiteral("Ctrl+Shift+Tab"));
    EXPECT_EQ(Keys::clean(QStringLiteral("Shift+PgUp")), QStringLiteral("Shift+PgUp"));
    EXPECT_EQ(Keys::clean(QStringLiteral("F5")), QStringLiteral("F5"));
    for (const char *none : {"a", "Shift+A", "Return", "Tab", "Shift+Tab", "Esc", "Backspace", "Up", "PgUp", "Ctrl+Shift", "Ctrl+K, Ctrl+C", "", "nonsense"})
        EXPECT_EQ(Keys::clean(QString::fromLatin1(none)), QString()) << none;
}

TEST(Keys, ShownAsAPersonReadsThem)
{
    EXPECT_EQ(Keys::shown(QStringLiteral("Meta+Shift+D")), QStringLiteral("Super+Shift+D"));
    EXPECT_EQ(Keys::shown(QStringLiteral("Ctrl+Shift+PgDown")), QStringLiteral("Ctrl+Shift+PageDown"));
    EXPECT_EQ(Keys::shown(QStringLiteral("Ctrl++")), QStringLiteral("Ctrl++"));
    EXPECT_EQ(Keys::shown(QStringLiteral("F5")), QStringLiteral("F5"));
}

TEST(Keys, APressFindsItsAction)
{
    Keys keys;
    keys.setBindings({{QStringLiteral("new-tab"), QStringList{QStringLiteral("Ctrl+Shift+T")}},
                      {QStringLiteral("bigger"), QStringList{QStringLiteral("Ctrl+="), QStringLiteral("Ctrl++")}},
                      {QStringLiteral("smaller"), QStringList{QStringLiteral("Ctrl+-")}},
                      {QStringLiteral("tab-1"), QStringList{QStringLiteral("Ctrl+1")}},
                      {QStringLiteral("last-tab"), QStringList{QStringLiteral("Ctrl+9")}},
                      {QStringLiteral("previous-tab"), QStringList{QStringLiteral("Ctrl+Shift+Tab")}},
                      {QStringLiteral("zoom-pane"), QStringList{QStringLiteral("Ctrl+Shift+Return")}}});
    const Qt::KeyboardModifiers ctrl = Qt::ControlModifier, shift = Qt::ShiftModifier;
    EXPECT_EQ(keys.actionOf(press(Qt::Key_T, ctrl | shift)), QStringLiteral("new-tab"));
    EXPECT_EQ(keys.actionOf(press(Qt::Key_T, ctrl)), QString()) << "plain Ctrl is the program's";
    EXPECT_EQ(keys.actionOf(press(Qt::Key_T, ctrl | shift | Qt::AltModifier)), QString());
    EXPECT_EQ(keys.actionOf(press(Qt::Key_Backtab, ctrl | shift)), QStringLiteral("previous-tab"));
    EXPECT_EQ(keys.actionOf(press(Qt::Key_Enter, ctrl | shift | Qt::KeypadModifier)), QStringLiteral("zoom-pane"));
    EXPECT_EQ(keys.actionOf(press(Qt::Key_Plus, ctrl | shift)), QStringLiteral("bigger")) << "Shift that only made the sign";
    EXPECT_EQ(keys.actionOf(press(Qt::Key_Ampersand, ctrl, {}, 10)), QStringLiteral("tab-1")) << "AZERTY's first digit key";
    EXPECT_EQ(keys.actionOf(press(Qt::Key_Ccedilla, ctrl, {}, 18)), QStringLiteral("last-tab"));
    EXPECT_EQ(keys.actionOf(press(Qt::Key_Minus, ctrl, {}, 15)), QStringLiteral("smaller")) << "AZERTY's 6 key says minus: the sign wins";
}

TEST(Keys, AnActionTakesThePressAndTheRestGoesOn)
{
    Keys keys;
    keys.setBindings({{QStringLiteral("next-tab"), QStringList{QStringLiteral("Ctrl+Tab")}}});
    QStringList done;
    bool can = true;
    keys.setAct([&](QWindow *, const QString &action, bool repeated) {
        done << action + (repeated ? QStringLiteral("+") : QString());
        return can;
    });
    QWindow window;
    QKeyEvent ours = press(Qt::Key_Tab, Qt::ControlModifier), other = press(Qt::Key_C, Qt::ControlModifier);
    EXPECT_TRUE(keys.eventFilter(&window, &ours));
    EXPECT_FALSE(keys.eventFilter(&window, &other));
    can = false;
    EXPECT_FALSE(keys.eventFilter(&window, &ours)) << "nothing to do: the program in the pane gets it";
    QKeyEvent held(QEvent::KeyPress, Qt::Key_Tab, Qt::ControlModifier, QString(), true);
    keys.eventFilter(&window, &held);
    EXPECT_EQ(done, (QStringList{QStringLiteral("next-tab"), QStringLiteral("next-tab"), QStringLiteral("next-tab+")}));

    QObject field; // a text field, not a pane
    QKeyEvent asked(QEvent::ShortcutOverride, Qt::Key_Tab, Qt::ControlModifier), theirs(QEvent::ShortcutOverride, Qt::Key_F, Qt::ControlModifier);
    asked.ignore();
    theirs.ignore();
    EXPECT_TRUE(keys.eventFilter(&field, &asked)) << "no menu may take our key";
    EXPECT_TRUE(asked.isAccepted());
    EXPECT_FALSE(keys.eventFilter(&field, &theirs));
}

TEST(Keys, WhatIsRecordedDoesNothingElse)
{
    Keys keys;
    keys.setBindings({{QStringLiteral("next-tab"), QStringList{QStringLiteral("Ctrl+Tab")}}});
    int acted = 0;
    QStringList told;
    keys.setAct([&](QWindow *, const QString &, bool) { return ++acted > 0; });
    QObject::connect(&keys, &Keys::recorded, [&](const QString &text) { told << text; });
    QWindow window;
    keys.setRecording(true);
    QKeyEvent tab = press(Qt::Key_Tab, Qt::ControlModifier), held(QEvent::KeyPress, Qt::Key_Tab, Qt::ControlModifier, QString(), true);
    EXPECT_TRUE(keys.eventFilter(&window, &tab));
    EXPECT_TRUE(keys.eventFilter(&window, &held));
    // A modifier alone, and the keys that go from button to button and close the window that asks.
    for (const QKeyCombination other : {QKeyCombination(Qt::ControlModifier, Qt::Key_Control), QKeyCombination(Qt::Key_Tab), QKeyCombination(Qt::Key_Return),
                                        QKeyCombination(Qt::Key_Escape), QKeyCombination(Qt::Key_A)}) {
        QKeyEvent passes = press(other.key(), other.keyboardModifiers());
        EXPECT_FALSE(keys.eventFilter(&window, &passes));
    }
    QObject button;
    QKeyEvent escape(QEvent::ShortcutOverride, Qt::Key_Escape, Qt::NoModifier), close(QEvent::ShortcutOverride, Qt::Key_W, Qt::ControlModifier);
    EXPECT_FALSE(keys.eventFilter(&button, &escape));
    EXPECT_TRUE(keys.eventFilter(&button, &close)) << "Ctrl+W is being recorded, not closing the window";
    EXPECT_EQ(told, QStringList{QStringLiteral("Ctrl+Tab")});
    EXPECT_EQ(acted, 0);
}

// --- settings ------------------------------------------------------------------------------------------------------------

TEST(Settings, DefaultsAndTheNearestValue)
{
    QTemporaryDir dir;
    const QString file = dir.filePath(QStringLiteral("grassfield/terminal.json"));
    TerminalSettings settings(file);
    EXPECT_EQ(settings.value(QStringLiteral("text.size")).toDouble(), 0) << "the design's own";
    EXPECT_FALSE(settings.value(QStringLiteral("clipboard.readAsks")).toBool());
    EXPECT_TRUE(settings.set(QStringLiteral("text.size"), 200));
    EXPECT_EQ(settings.value(QStringLiteral("text.size")).toDouble(), 40);
    EXPECT_TRUE(settings.set(QStringLiteral("cursor.shape"), QStringLiteral("star")));
    EXPECT_EQ(settings.value(QStringLiteral("cursor.shape")).toString(), QStringLiteral("block"));
    EXPECT_FALSE(settings.set(QStringLiteral("no.such"), 1));
    EXPECT_TRUE(settings.set(QStringLiteral("text.size"), 0));
    EXPECT_EQ(QJsonDocument::fromJson(read(file)).object(), (QJsonObject{{QStringLiteral("version"), 1}})) << "a default is written as an absence";
}

TEST(Settings, KeepsWhatItDoesNotKnow)
{
    QTemporaryDir dir;
    const QString file = dir.filePath(QStringLiteral("terminal.json"));
    write(file, R"({"version":1,"text":{"size":15,"later":[1]},"later":{"a":true},"keys":{"new-tab":["ctrl+shift+y","x"],"clear":[],"find":["x"]}})");
    TerminalSettings settings(file);
    EXPECT_EQ(settings.value(QStringLiteral("text.size")).toDouble(), 15);
    const QVariantMap keys = settings.value(QStringLiteral("keys")).toMap();
    EXPECT_EQ(keys.value(QStringLiteral("new-tab")).toStringList(), QStringList{QStringLiteral("Ctrl+Shift+Y")});
    EXPECT_TRUE(keys.contains(QStringLiteral("clear"))) << "an action without keys";
    EXPECT_FALSE(keys.contains(QStringLiteral("find"))) << "keys that cannot be read are the default's";
    EXPECT_TRUE(settings.set(QStringLiteral("bell.sound"), true));
    const QJsonObject root = QJsonDocument::fromJson(read(file)).object();
    EXPECT_TRUE(root.value(QStringLiteral("later")).toObject().value(QStringLiteral("a")).toBool());
    EXPECT_TRUE(root.value(QStringLiteral("text")).toObject().contains(QStringLiteral("later")));
    EXPECT_EQ(root.value(QStringLiteral("text")).toObject().value(QStringLiteral("size")).toInt(), 15);
}

TEST(Settings, LeavesAFileItCannotUse)
{
    QTemporaryDir dir;
    const QString file = dir.filePath(QStringLiteral("terminal.json"));
    for (const auto &[bytes, problem] : {std::pair{QByteArray(R"({"version":2,"text":{"size":20}})"), "newer"}, std::pair{QByteArray("{ not json"), "unreadable"}}) {
        write(file, bytes);
        TerminalSettings settings(file);
        EXPECT_EQ(settings.problem(), QLatin1String(problem));
        EXPECT_EQ(settings.value(QStringLiteral("text.size")).toDouble(), 0);
        EXPECT_FALSE(settings.set(QStringLiteral("text.size"), 20));
        EXPECT_EQ(read(file), bytes);
    }
}

TEST(Settings, StartsAgainBesideAFileItCannotRead)
{
    QTemporaryDir dir;
    const QString file = dir.filePath(QStringLiteral("terminal.json"));
    TerminalSettings settings(file);
    EXPECT_EQ(settings.startAgain(), QString()) << "there is nothing to put aside";
    ASSERT_TRUE(settings.set(QStringLiteral("text.size"), 20));
    EXPECT_EQ(settings.startAgain(), QString()) << "nor when all is well";
    write(file, R"({"version":1,"text":{"si)");
    const QString aside = settings.startAgain();
    EXPECT_TRUE(aside.startsWith(file + QLatin1Char('.'))) << qPrintable(aside);
    EXPECT_EQ(read(aside), QByteArray(R"({"version":1,"text":{"si)")) << "what the person had is kept";
    EXPECT_EQ(settings.problem(), QString());
    EXPECT_EQ(settings.value(QStringLiteral("text.size")).toDouble(), 0);
    EXPECT_TRUE(settings.set(QStringLiteral("text.size"), 18));
    // A newer version's settings are not a damaged file.
    write(file, R"({"version":2})");
    EXPECT_EQ(settings.startAgain(), QString());
    EXPECT_EQ(read(file), QByteArray(R"({"version":2})"));
}

TEST(Settings, AChangeByHandIsReadAsItComes)
{
    QTemporaryDir dir;
    const QString file = dir.filePath(QStringLiteral("terminal.json"));
    TerminalSettings settings(file);
    write(file, R"({"version":1,"text":{"size":18}})");
    EXPECT_TRUE(waitFor([&] { return settings.value(QStringLiteral("text.size")).toDouble() == 18; }));
}

// --- the windows to bring back -------------------------------------------------------------------------------------------

namespace {
QVariantList oneWindow(const QVariantMap &tree)
{
    return {QVariantMap{{QStringLiteral("width"), 900},
                        {QStringLiteral("height"), 600},
                        {QStringLiteral("current"), 0},
                        {QStringLiteral("tabs"), QVariantList{QVariantMap{{QStringLiteral("name"), QStringLiteral("work")}, {QStringLiteral("focus"), 1}, {QStringLiteral("tree"), tree}}}}}};
}
const QVariantMap kPane{{QStringLiteral("directory"), QStringLiteral("/tmp")}};
bool saved(const QString &file, const QVariantList &windows)
{
    WindowState state(file);
    state.save(windows);
    return state.finish();
}
} // namespace

TEST(WindowState, ComesBackAsItWas)
{
    QTemporaryDir dir;
    const QString file = dir.filePath(QStringLiteral("grassfield/terminal-windows.json"));
    const QVariantList windows = oneWindow({{QStringLiteral("direction"), QStringLiteral("column")}, {QStringLiteral("ratio"), 0.25}, {QStringLiteral("first"), kPane}, {QStringLiteral("second"), kPane}});
    EXPECT_TRUE(saved(file, windows));
    EXPECT_EQ(QFileInfo(file).permissions() & (QFile::ReadGroup | QFile::ReadOther | QFile::WriteGroup | QFile::WriteOther), QFile::Permissions());
    EXPECT_EQ(QJsonDocument::fromVariant(WindowState(file).load()), QJsonDocument::fromVariant(windows));
    EXPECT_TRUE(saved(file, {}));
    EXPECT_FALSE(QFile::exists(file)) << "closed by the person: nothing to bring back";
    EXPECT_TRUE(WindowState(file).load().isEmpty());
}

TEST(WindowState, NothingChangedNothingWritten)
{
    QTemporaryDir dir;
    const QString file = dir.filePath(QStringLiteral("terminal-windows.json"));
    WindowState state(file);
    state.save(oneWindow(kPane));
    ASSERT_TRUE(state.finish());
    write(file, "ours is not written again");
    state.save(oneWindow(kPane));
    EXPECT_TRUE(state.finish());
    EXPECT_TRUE(WindowState(file).load().isEmpty());
    QVariantList other = oneWindow(kPane);
    other += oneWindow(kPane);
    state.save(other);
    EXPECT_EQ(state.load().size(), 2) << "a load waits for what is being written";
    state.save(other);
    EXPECT_TRUE(state.finish()) << "after a load, the count of attempts starts again";
    EXPECT_EQ(WindowState(file).load().size(), 2);
    EXPECT_EQ(WindowState(file).load().size(), 2);
}

TEST(WindowState, TheLastWindowsWinAndAFailureIsTriedAgain)
{
    QTemporaryDir dir;
    const QString file = dir.filePath(QStringLiteral("terminal-windows.json"));
    QVariantList windows;
    {
        WindowState state(file);
        for (int i = 0; i < 20; ++i) {
            windows += oneWindow(kPane);
            state.save(windows);
        }
    }
    EXPECT_EQ(WindowState(file).load().size(), 20) << "the end waits for the last ones";
    // A folder where the file should be: the write fails, and the same windows are written once it is gone.
    const QString other = dir.filePath(QStringLiteral("other.json"));
    ASSERT_TRUE(QDir().mkpath(other + QStringLiteral("/in the way")));
    WindowState state(other);
    state.save(windows);
    EXPECT_FALSE(state.finish());
    ASSERT_TRUE(QDir(other).removeRecursively());
    state.save(windows);
    EXPECT_TRUE(state.finish());
    EXPECT_EQ(WindowState(other).load().size(), 20);
}

TEST(WindowState, WindowsThatBringTheAppDownStayAway)
{
    QTemporaryDir dir;
    const QString file = dir.filePath(QStringLiteral("terminal-windows.json"));
    WindowState(file).save(oneWindow(kPane));
    EXPECT_EQ(WindowState(file).load().size(), 1);
    EXPECT_EQ(WindowState(file).load().size(), 1);
    EXPECT_TRUE(WindowState(file).load().isEmpty()) << "twice brought back and never saved again";
    WindowState(file).save(oneWindow(kPane));
    EXPECT_EQ(WindowState(file).load().size(), 1);
}

TEST(WindowState, OnlyWhatCanBeAWindow)
{
    QVariantMap deep = kPane;
    for (int i = 0; i < 200; ++i)
        deep = {{QStringLiteral("direction"), QStringLiteral("sideways")}, {QStringLiteral("ratio"), 7}, {QStringLiteral("first"), kPane}, {QStringLiteral("second"), deep}};
    const QVariantList clean = WindowState::clean(oneWindow(deep));
    int depth = 0;
    QVariantMap tree = clean.constFirst().toMap().value(QStringLiteral("tabs")).toList().constFirst().toMap().value(QStringLiteral("tree")).toMap();
    EXPECT_EQ(tree.value(QStringLiteral("direction")).toString(), QStringLiteral("row"));
    EXPECT_EQ(tree.value(QStringLiteral("ratio")).toDouble(), 0.95);
    for (; tree.contains(QStringLiteral("second")); ++depth)
        tree = tree.value(QStringLiteral("second")).toMap();
    EXPECT_LE(depth, WindowState::kDepth);
    const QVariantMap relative = {{QStringLiteral("directory"), QStringLiteral("../etc")}, {QStringLiteral("text"), QString(3 * WindowState::kTextMax, QLatin1Char('x'))}};
    const QVariantMap pane = WindowState::clean(oneWindow(relative)).constFirst().toMap().value(QStringLiteral("tabs")).toList().constFirst().toMap().value(QStringLiteral("tree")).toMap();
    EXPECT_EQ(pane.value(QStringLiteral("directory")).toString(), QString());
    EXPECT_EQ(pane.value(QStringLiteral("text")).toString().size(), WindowState::kTextMax);
    EXPECT_TRUE(WindowState::clean({QVariantMap{{QStringLiteral("tabs"), QVariantList()}}, 3, QStringLiteral("x")}).isEmpty());
    QVariantList many;
    for (int i = 0; i < 20; ++i)
        many += QVariantMap{{QStringLiteral("tabs"), QVariantList(20, oneWindow(kPane).constFirst().toMap().value(QStringLiteral("tabs")).toList().constFirst())}};
    int tabs = 0;
    for (const QVariant &w : WindowState::clean(many))
        tabs += int(w.toMap().value(QStringLiteral("tabs")).toList().size());
    EXPECT_EQ(tabs, WindowState::kPanes) << "a damaged file does not start a shell without end";
}

TEST(WindowState, TooMuchTextIsLeftOut)
{
    QTemporaryDir dir;
    const QString file = dir.filePath(QStringLiteral("terminal-windows.json"));
    QVariantMap pane = kPane;
    pane.insert(QStringLiteral("text"), QString(WindowState::kTextMax, QLatin1Char('x')));
    QVariantList windows;
    for (int i = 0; i < 26; ++i)
        windows += QVariantMap{{QStringLiteral("tabs"), QVariantList(5, oneWindow(pane).constFirst().toMap().value(QStringLiteral("tabs")).toList().constFirst())}};
    ASSERT_TRUE(saved(file, windows));
    EXPECT_LT(QFileInfo(file).size(), 1 << 20);
    EXPECT_EQ(WindowState(file).load().size(), 26) << "the windows come back without it";
}

// --- what is told to the desktop -----------------------------------------------------------------------------------------

TEST(Announcer, HowLongACommandTook)
{
    EXPECT_EQ(Announcer::duration(12400), QStringLiteral("12 s"));
    EXPECT_EQ(Announcer::duration(125000), QStringLiteral("2 min 5 s"));
    EXPECT_EQ(Announcer::duration(3 * 3600000 + 5 * 60000), QStringLiteral("3 h 5 min"));
}

TEST(Announcer, SaysWhatEndedOutOfSight)
{
    PrivateBus bus;
    if (bus.address.isEmpty())
        GTEST_SKIP() << "no dbus-daemon here";
    Desktop desktop;
    QDBusConnection server = bus.connection("server"), client = bus.connection("client");
    ASSERT_TRUE(server.registerObject(QStringLiteral("/org/freedesktop/Notifications"), &desktop, QDBusConnection::ExportScriptableContents));
    ASSERT_TRUE(server.registerService(QStringLiteral("org.freedesktop.Notifications")));
    server.connect(QString(), QString(), QStringLiteral("com.canonical.Unity.LauncherEntry"), QStringLiteral("Update"), &desktop, SLOT(onUpdate(QString, QVariantMap)));

    Announcer announcer(client);
    Session session(request());
    announcer.watch(&session);
    Session *shown = nullptr;
    QObject::connect(&announcer, &Announcer::paneAsked, [&](Session *s) { shown = s; });

    emit session.commandFinished(QStringLiteral("ls"), 0, 900);
    session.setSeen(true);
    emit session.commandFinished(QStringLiteral("make"), 0, 60000);
    session.setSeen(false);
    emit session.commandFinished(QStringLiteral("make -j8"), 2, 65000);
    emit session.notified(QStringLiteral("again"), QStringLiteral("too soon"));
    ASSERT_TRUE(waitFor([&] { return !desktop.notices.isEmpty(); }));
    EXPECT_EQ(desktop.notices.constFirst().title, QStringLiteral("make -j8"));
    EXPECT_EQ(desktop.notices.constFirst().body, QStringLiteral("Ended with an error (2) after 1 min 5 s."));
    waitFor([] { return false; }, Announcer::kPaceMs + 100);
    ASSERT_EQ(desktop.notices.size(), 1) << "short, in sight, or too soon after another";
    emit session.notified(QString(), QStringLiteral("<b>bold</b> & <a href=\"file:///etc\">x</a>"));
    ASSERT_TRUE(waitFor([&] { return desktop.notices.size() == 2; }));
    EXPECT_FALSE(desktop.notices.at(1).body.contains(QLatin1Char('<'))) << qPrintable(desktop.notices.at(1).body);

    emit desktop.ActionInvoked(1, QStringLiteral("default"));
    EXPECT_TRUE(waitFor([&] { return shown == &session; }));

    desktop.dock.clear();
    session.feed("\a");
    ASSERT_TRUE(waitFor([&] { return !desktop.dock.isEmpty(); }));
    EXPECT_TRUE(desktop.dock.constLast().value(QStringLiteral("urgent")).toBool());
    session.feed("\x1b]9;4;1;40\x1b\\");
    ASSERT_TRUE(waitFor([&] { return desktop.dock.constLast().value(QStringLiteral("progress-visible")).toBool(); }));
    EXPECT_DOUBLE_EQ(desktop.dock.constLast().value(QStringLiteral("progress")).toDouble(), 0.4);
    session.setSeen(true);
    EXPECT_TRUE(waitFor([&] { return !desktop.dock.constLast().value(QStringLiteral("urgent")).toBool() && desktop.closed.size() == 2; })) << "looked at: its notices go";
    session.feed("\x1b]9;4;0\x1b\\");
    EXPECT_TRUE(waitFor([&] { return !desktop.dock.constLast().value(QStringLiteral("progress-visible")).toBool(); }));
}

TEST(Instance, OneProcessAndNoCommand)
{
    PrivateBus bus;
    if (bus.address.isEmpty())
        GTEST_SKIP() << "no dbus-daemon here";
    EXPECT_TRUE(TerminalInstance::serviceName().startsWith(QStringLiteral("org.grassfield.Terminal")));
    TerminalInstance running;
    QStringList asked;
    QObject::connect(&running, &TerminalInstance::windowRequested, [&](const QString &directory, const QString &token) { asked << directory + QLatin1Char('|') + token; });
    QObject::connect(&running, &TerminalInstance::dropDownRequested, [&](const QString &) { asked << QStringLiteral("drop-down"); });
    QDBusConnection first = bus.connection("first");
    ASSERT_EQ(claimOrHandOver(first, &running, false, QString(), QString()), Claim::Run);

    // Other processes: dbus-send, since a blocking call from this thread would never be answered by it.
    const auto call = [&](const QStringList &arguments) {
        QProcess send;
        send.start(QStringLiteral("dbus-send"), QStringList{QStringLiteral("--bus=") + bus.address, QStringLiteral("--print-reply"), QStringLiteral("--dest=") + TerminalInstance::serviceName(),
                                                            TerminalInstance::objectPath()}
                       + arguments);
        waitFor([&] { return send.state() == QProcess::NotRunning; });
        return QString::fromUtf8(send.readAllStandardError());
    };
    const QString method = QStringLiteral("org.grassfield.Terminal.");
    EXPECT_EQ(call({method + QStringLiteral("NewWindow"), QStringLiteral("string:/tmp"), QStringLiteral("string:abc")}), QString());
    EXPECT_TRUE(call({method + QStringLiteral("NewWindow"), QStringLiteral("string:tmp"), QStringLiteral("string:")}).contains(QStringLiteral("InvalidArgs")));
    EXPECT_TRUE(call({method + QStringLiteral("NewWindow"), QStringLiteral("string:/nowhere/at/all"), QStringLiteral("string:")}).contains(QStringLiteral("InvalidArgs")));
    EXPECT_EQ(call({method + QStringLiteral("NewWindow"), QStringLiteral("string:"), QStringLiteral("string:with space")}), QString());
    EXPECT_EQ(call({method + QStringLiteral("ToggleDropDown"), QStringLiteral("string:")}), QString());
    EXPECT_TRUE(call({method + QStringLiteral("Run"), QStringLiteral("string:ls")}).contains(QStringLiteral("UnknownMethod")));
    EXPECT_EQ(asked, (QStringList{QStringLiteral("/tmp|abc"), QStringLiteral("|"), QStringLiteral("drop-down")}));
}

// ST-A03: a second start whose running Terminal says nothing gives up after its short wait, not the bus's 25 s. One that has been
// running for a while is Silent, and the person is told; one that only just started is still starting: the start leaves, its
// request queued. A Terminal that answers with an error of its own is there.
TEST(Instance, ARunningTerminalThatSaysNothingIsSaidSoWithinTheWait)
{
    namespace secondstart = grassfield::apps::secondstart;
    PrivateBus bus;
    if (bus.address.isEmpty())
        GTEST_SKIP() << "no dbus-daemon here";
    EXPECT_EQ(secondstart::kAnswerMs, 2000) << "the wait of a second start";
    TerminalInstance running, late;
    QStringList asked;
    QObject::connect(&running, &TerminalInstance::windowRequested, [&](const QString &directory, const QString &token) { asked << directory + QLatin1Char('|') + token; });
    QDBusConnection first = bus.connection("silent-first"), second = bus.connection("silent-second");
    ASSERT_EQ(claimOrHandOver(first, &running, false, QString(), QString()), Claim::Run);

    // The running Terminal is this thread, which answers nothing while it waits in the call below.
    constexpr int kWaitMs = 300, kNever = 0, kAlways = 24 * 3600 * 1000;
    QElapsedTimer took;
    took.start();
    EXPECT_EQ(claimOrHandOver(second, &late, false, QStringLiteral("/tmp"), QStringLiteral("t1"), kWaitMs, kNever), Claim::Silent);
    EXPECT_GE(took.elapsed(), kWaitMs - 50);
    EXPECT_LT(took.elapsed(), 5000) << "the wait given, not the bus's own";
    EXPECT_EQ(claimOrHandOver(second, &late, true, QString(), QString(), kWaitMs, kNever), Claim::Silent) << "the drop-down too";
    EXPECT_EQ(claimOrHandOver(second, &late, false, QStringLiteral("/tmp"), QStringLiteral("t2"), kWaitMs, kAlways), Claim::Leave) << "a Terminal that only just started";
    // What was asked is queued for the running Terminal: it opens once it answers again.
    EXPECT_TRUE(waitFor([&] { return asked.size() == 2; }));
    EXPECT_EQ(asked, (QStringList{QStringLiteral("/tmp|t1"), QStringLiteral("/tmp|t2")}));

    // The age the bus's owner is judged by: this process's, and none for a process that is not there.
    const qint64 age = secondstart::processAgeMs(::getpid());
    EXPECT_GE(age, 0);
    EXPECT_LT(age, 3600 * 1000);
    EXPECT_EQ(secondstart::processAgeMs(-1), -1);
    EXPECT_EQ(secondstart::processAgeMs(0x3fffffff), -1);

    // The notice: the app's name in the title, the entry that gives it its icon, never a server started for it.
    const QDBusMessage notice = secondstart::notice(QStringLiteral("Terminal"), QStringLiteral("org.grassfield.Terminal"));
    EXPECT_EQ(notice.service(), QStringLiteral("org.freedesktop.Notifications"));
    EXPECT_EQ(notice.member(), QStringLiteral("Notify"));
    EXPECT_FALSE(notice.autoStartService());
    ASSERT_EQ(notice.arguments().size(), 8);
    EXPECT_EQ(notice.arguments().at(3).toString(), QStringLiteral("Terminal is not answering"));
    EXPECT_TRUE(notice.arguments().at(4).toString().contains(QStringLiteral("Stop an App")));
    EXPECT_EQ(notice.arguments().at(6).toMap().value(QStringLiteral("desktop-entry")).toString(), QStringLiteral("org.grassfield.Terminal"));

    // It reaches the session's notification server (here answered late: the server is this thread), and the start's status is
    // not 0. A development session notifies nobody.
    Desktop desktop;
    QDBusConnection server = bus.connection("silent-server");
    ASSERT_TRUE(server.registerObject(QStringLiteral("/org/freedesktop/Notifications"), &desktop, QDBusConnection::ExportScriptableContents));
    ASSERT_TRUE(server.registerService(QStringLiteral("org.freedesktop.Notifications")));
    const QByteArray dev = qgetenv("GRASSFIELD_DEV"), session = qgetenv("GRASSFIELD_SESSION");
    qputenv("GRASSFIELD_DEV", "1");
    qunsetenv("GRASSFIELD_SESSION");
    EXPECT_EQ(secondstart::sayNotAnswering(second, QStringLiteral("Terminal"), QStringLiteral("org.grassfield.Terminal"), kWaitMs), secondstart::kExitNotAnswering);
    qunsetenv("GRASSFIELD_DEV");
    EXPECT_NE(secondstart::sayNotAnswering(second, QStringLiteral("Terminal"), QStringLiteral("org.grassfield.Terminal"), kWaitMs), 0);
    EXPECT_TRUE(waitFor([&] { return !desktop.notices.isEmpty(); }));
    waitFor([] { return false; }, 200);
    ASSERT_EQ(desktop.notices.size(), 1) << "once, and not from the development session";
    EXPECT_EQ(desktop.notices.first().title, QStringLiteral("Terminal is not answering"));
    dev.isNull() ? qunsetenv("GRASSFIELD_DEV") : qputenv("GRASSFIELD_DEV", dev);
    session.isNull() ? qunsetenv("GRASSFIELD_SESSION") : qputenv("GRASSFIELD_SESSION", session);
}

// --- shaders -------------------------------------------------------------------------------------------------------------

TEST(Shader, AFileInTheKnownFormIsCompiledOnce)
{
    if (!QFileInfo(ShaderFile::installedCompiler()).isExecutable())
        GTEST_SKIP() << "no qsb here";
    QTemporaryDir dir;
    const QString file = dir.filePath(QStringLiteral("tint.glsl")), cache = dir.filePath(QStringLiteral("cache/shaders"));
    // Every input a file may name.
    write(file, "void mainImage(out vec4 fragColor, in vec2 fragCoord)\n{\n"
                "    vec2 uv = fragCoord / iResolution.xy;\n"
                "    vec4 c = texture2D(iChannel0, uv) + iCurrentCursor * iTimeCursorChange + iPreviousCursor + iMouse + iDate;\n"
                "    c.rgb += iPalette[3] * iBackgroundColor + iForegroundColor * iCursorColor + iCursorText + iSelectionBackgroundColor * iSelectionForegroundColor;\n"
                "    c.r += iChannelResolution[0].x + iChannelTime[0] + iTimeDelta + iFrameRate + float(iFrame + iFocus + iCursorVisible) + iTimeFocus + iSampleRate;\n"
                "    if (iCurrentCursorStyle == CURSORSTYLE_BAR || iPreviousCursorStyle == CURSORSTYLE_BLOCK_HOLLOW)\n"
                "        c *= iCurrentCursorColor + iPreviousCursorColor;\n"
                "    fragColor = c;\n}\n");
    ShaderFile shader(cache, ShaderFile::installedCompiler());
    shader.load(file);
    ASSERT_TRUE(waitFor([&] { return !shader.url().isEmpty() || !shader.problem().isEmpty(); }, 30000));
    EXPECT_EQ(shader.problem(), QString());
    EXPECT_TRUE(shader.moves());
    EXPECT_EQ(QDir(cache).entryList(QDir::AllEntries | QDir::NoDotAndDotDot).size(), 1) << "nothing is left beside the compiled file";

    ShaderFile again(cache, QStringLiteral("/no/compiler"));
    again.load(file);
    EXPECT_EQ(again.url(), shader.url()) << "from the cache, at once";
    again.setPalette(QList<QColor>(16, QColor(Qt::red)));
    EXPECT_TRUE(again.url().isEmpty()) << "the palette is part of it";
    EXPECT_TRUE(again.problem().contains(QStringLiteral("qt6-shadertools")));
    again.load(QString());
    EXPECT_TRUE(again.problem().isEmpty());
}

TEST(Shader, AFileThatCannotBeUsedSaysWhy)
{
    QTemporaryDir dir;
    ShaderFile shader(dir.filePath(QStringLiteral("cache")), ShaderFile::installedCompiler());
    shader.load(dir.filePath(QStringLiteral("none.glsl")));
    EXPECT_FALSE(shader.problem().isEmpty());
    const QString other = dir.filePath(QStringLiteral("other.glsl"));
    write(other, "void main() {}");
    shader.load(other);
    EXPECT_TRUE(shader.problem().contains(QStringLiteral("mainImage")));
    EXPECT_FALSE(shader.moves());
    if (!QFileInfo(ShaderFile::installedCompiler()).isExecutable())
        GTEST_SKIP() << "no qsb here";
    const QString wrong = dir.filePath(QStringLiteral("wrong.glsl"));
    write(wrong, "void mainImage(out vec4 fragColor, in vec2 fragCoord)\n{\n    fragColor = colour;\n}\n");
    shader.load(wrong);
    ASSERT_TRUE(waitFor([&] { return shader.problem().contains(QStringLiteral("colour")); }, 30000)) << qPrintable(shader.problem());
    EXPECT_TRUE(shader.problem().startsWith(QStringLiteral("Line 3: "))) << qPrintable(shader.problem());
    EXPECT_TRUE(shader.url().isEmpty());
    // Corrected in an editor: it is read again.
    write(wrong, "void mainImage(out vec4 fragColor, in vec2 fragCoord)\n{\n    fragColor = texture(iChannel0, fragCoord / iResolution.xy);\n}\n");
    ASSERT_TRUE(waitFor([&] { return !shader.url().isEmpty(); }, 30000)) << qPrintable(shader.problem());
    EXPECT_FALSE(shader.moves());
}

// --- the backend ---------------------------------------------------------------------------------------------------------

namespace {
struct Backend {
    explicit Backend(const QList<QByteArray> &command = {})
    {
        qputenv("GRASSFIELD_CONFIG_HOME", home.filePath(QStringLiteral("config")).toLocal8Bit());
        qputenv("GRASSFIELD_STATE_HOME", home.filePath(QStringLiteral("state")).toLocal8Bit());
        Launch launch;
        launch.environment = processEnvironment();
        launch.command = command;
        launch.single = !command.isEmpty();
        app = std::make_unique<TerminalApp>(launch);
    }
    ~Backend()
    {
        qunsetenv("GRASSFIELD_CONFIG_HOME");
        qunsetenv("GRASSFIELD_STATE_HOME");
    }
    QTemporaryDir home;
    std::unique_ptr<TerminalApp> app;
};

const QVariantMap kColors{{QStringLiteral("foreground"), QColor(0x1D, 0x1B, 0x18)}, {QStringLiteral("background"), QColor(0xFB, 0xFC, 0xFA)}, {QStringLiteral("cursor"), QColor(0x27, 0x72, 0x3F)},
                          {QStringLiteral("cursorText"), QColor(0xFB, 0xFC, 0xFA)}, {QStringLiteral("selection"), QColor(0xD9, 0xE0, 0xDA)}, {QStringLiteral("selectedText"), QColor(Qt::transparent)},
                          {QStringLiteral("dark"), false}, {QStringLiteral("ansi"), QVariantList(16, QColor(Qt::gray))}};
} // namespace

TEST(Backend, PathsAreQuotedForAShell)
{
    EXPECT_EQ(TerminalApp::quotedPath(QStringLiteral("/home/a/notes.txt")), QStringLiteral("/home/a/notes.txt"));
    EXPECT_EQ(TerminalApp::quotedPath(QStringLiteral("/home/a/été")), QStringLiteral("/home/a/été"));
    EXPECT_EQ(TerminalApp::quotedPath(QStringLiteral("/a b")), QStringLiteral("'/a b'"));
    EXPECT_EQ(TerminalApp::quotedPath(QStringLiteral("/it's")), QStringLiteral("'/it'\\''s'"));
    EXPECT_EQ(TerminalApp::quotedPath(QStringLiteral("-rf")), QStringLiteral("'-rf'"));
    for (const QString &path : {QStringLiteral("/$(id)"), QStringLiteral("/a;b"), QStringLiteral("/a\nb"), QStringLiteral("/`x`"), QStringLiteral("/~x"), QStringLiteral("/a\"b"), QStringLiteral("/*")}) {
        // What the shell makes of it is the path itself.
        QProcess shell;
        shell.start(QStringLiteral("sh"), {QStringLiteral("-c"), QStringLiteral("printf %s ") + TerminalApp::quotedPath(path)});
        ASSERT_TRUE(shell.waitForFinished());
        EXPECT_EQ(QString::fromUtf8(shell.readAllStandardOutput()), path);
    }
    // fish reads \' and \\ between single quotes as well: a name must not end its own quotes there.
    EXPECT_EQ(TerminalApp::quotedPath(QStringLiteral("/a\\';id;#")), QStringLiteral("'/a'\\\\''\\'';id;#'"));
    for (const char *name : {"sh", "bash", "zsh", "fish"}) {
        const QString program = QStandardPaths::findExecutable(QString::fromLatin1(name));
        for (const QString &path : program.isEmpty() ? QStringList() : QStringList{QStringLiteral("/a\\';id;#"), QStringLiteral("/a\\\\'b\\"), QStringLiteral("/'"), QStringLiteral("/\\n $HOME")}) {
            QProcess shell;
            shell.start(program, {QStringLiteral("-c"), QStringLiteral("printf %s ") + TerminalApp::quotedPath(path, QString::fromLatin1(name))});
            ASSERT_TRUE(shell.waitForFinished());
            EXPECT_EQ(QString::fromUtf8(shell.readAllStandardOutput()), path) << name;
        }
    }
    // Two shells with rules of their own.
    EXPECT_EQ(TerminalApp::quotedPath(QStringLiteral("/it's \\"), QStringLiteral("elvish")), QStringLiteral("'/it''s \\'"));
    EXPECT_EQ(TerminalApp::quotedPath(QStringLiteral("/a \\"), QStringLiteral("nu")), QStringLiteral("'/a \\'"));
    EXPECT_EQ(TerminalApp::quotedPath(QStringLiteral("/it's \\ \""), QStringLiteral("nu")), QStringLiteral("\"/it's \\\\ \\\"\""));
}

// A drop is read from the drag itself (apps/droppedfiles.h): Qt may hand over the documents portal's key in place of the files of another app, and
// the key was pasted into the pane as if it were a path.
TEST(Backend, ADropNeverPastesThePortalsKey)
{
    Backend b;
    std::unique_ptr<Session> session(b.app->newSession(QString(), false, QString()));
    QQmlEngine engine;
    QQmlComponent component(&engine);
    component.setData("import QtQml\nQtObject {\n property string read: \"-\"\n function dropRead(text: string): void { read = text; }\n}\n", QUrl());
    std::unique_ptr<QObject> pane(component.create());
    ASSERT_TRUE(pane) << component.errorString().toStdString();
    const auto read = [&] { return pane->property("read").toString(); };
    QWindow window;
    const auto drop = [&](QMimeData &data, const QList<QUrl> &qtRead) {
        pane->setProperty("read", QStringLiteral("-"));
        QDropEvent dropped(QPointF(1, 1), Qt::CopyAction, &data, Qt::LeftButton, Qt::NoModifier);
        QCoreApplication::sendEvent(&window, &dropped);
        b.app->dropFiles(qtRead, session.get(), pane.get());
    };
    const QList<QUrl> key{QUrl(QStringLiteral("aaaa-bbbb_cccc-dddd_22"))};
    // One of our own apps: its list under its own name, whatever Qt made of the other one.
    QMimeData own;
    own.setUrls(key);
    own.setData(grassfield::apps::DroppedFiles::ownUriList(), "file:///home/a/two%20words.txt\r\nfile:///b\r\n");
    drop(own, key);
    EXPECT_EQ(read(), QStringLiteral("'/home/a/two words.txt' /b"));
    // Another app's, known to the portal, which is not there: nothing is pasted, and the pane is told so, without waiting here.
    QMimeData theirs;
    theirs.setUrls(key);
    theirs.setData(grassfield::apps::DroppedFiles::portalTransfer(), QByteArray("aaaa-bbbb_cccc-dddd_22\0", 23));
    drop(theirs, key);
    EXPECT_EQ(read(), QString()) << "no session bus here: said at once, not waited for";
    // Another app's that the portal does not know: as Qt read it, a web address too.
    QMimeData plain;
    plain.setUrls({QUrl(QStringLiteral("file:///c")), QUrl(QStringLiteral("https://example.com/d"))});
    drop(plain, plain.urls());
    EXPECT_EQ(read(), QStringLiteral("/c https://example.com/d"));
}

TEST(Backend, KnowsWhenTheSessionIsEnding)
{
    // The way packaging/bin/grassfield-session-end says that it runs.
    QTemporaryDir dir;
    const QByteArray before = qgetenv("XDG_RUNTIME_DIR");
    qputenv("XDG_RUNTIME_DIR", QFile::encodeName(dir.path()));
    EXPECT_FALSE(TerminalApp::sessionEnding());
    const int fd = ::open((dir.path().toLocal8Bit() + "/grassfield-session-end.lock").constData(), O_CREAT | O_RDWR | O_CLOEXEC, 0600);
    ASSERT_GE(fd, 0);
    EXPECT_FALSE(TerminalApp::sessionEnding()) << "the file stays behind";
    ASSERT_EQ(::flock(fd, LOCK_EX | LOCK_NB), 0);
    EXPECT_TRUE(TerminalApp::sessionEnding());
    ::close(fd);
    EXPECT_FALSE(TerminalApp::sessionEnding());
    qputenv("XDG_RUNTIME_DIR", before);
}

// ST-A07: a print takes the end of the text, a bounded number of lines, and its PDF is made away from the interface's thread.
TEST(Backend, APrintTakesTheEndOfALongTextAndIsMadeOnAWorker)
{
    bool cut = true;
    EXPECT_EQ(TerminalApp::printedText(QStringLiteral("one\ntwo  \n\n"), &cut), QStringLiteral("one\ntwo"));
    EXPECT_FALSE(cut);
    EXPECT_TRUE(TerminalApp::printedText(QStringLiteral(" \n\n")).isEmpty());
    QString longText;
    for (int i = 0; i < TerminalApp::kPrintLines + 500; ++i)
        longText += QStringLiteral("line %1\n").arg(i);
    const QString printed = TerminalApp::printedText(longText, &cut);
    EXPECT_TRUE(cut);
    EXPECT_EQ(printed.count(QLatin1Char('\n')), TerminalApp::kPrintLines - 1);
    EXPECT_TRUE(printed.startsWith(QStringLiteral("line 500\n")));
    EXPECT_TRUE(printed.endsWith(QStringLiteral("line %1").arg(TerminalApp::kPrintLines + 499)));
    QString exact;
    for (int i = 0; i < TerminalApp::kPrintLines; ++i)
        exact += QStringLiteral("x\n");
    TerminalApp::printedText(exact, &cut);
    EXPECT_FALSE(cut) << "exactly the limit is whole";

    // The PDF is made on a thread that is not this one.
    QByteArray pdf;
    std::thread maker([&pdf] { pdf = TerminalApp::printedPdf(QStringLiteral("first\nsecond"), QStringLiteral("a title")); });
    maker.join();
    EXPECT_TRUE(pdf.startsWith("%PDF-"));

    // Asked of a pane: true at once, and the interface is told when the end only is printed. A development session sends
    // nothing to the portal, which it says as a print that could not be made.
    const QByteArray dev = qgetenv("GRASSFIELD_DEV"), session = qgetenv("GRASSFIELD_SESSION");
    qputenv("GRASSFIELD_DEV", "1");
    qunsetenv("GRASSFIELD_SESSION");
    Backend b;
    std::unique_ptr<Session> pane(b.app->newSession(QString(), false, QString()));
    QStringList said;
    QObject::connect(b.app.get(), &TerminalApp::failed, [&](const QString &message) { said << message; });
    pane->setHistory(100000);
    QByteArray rows;
    for (int i = 0; i < TerminalApp::kPrintLines + 50; ++i)
        rows += "r" + QByteArray::number(i) + "\r\n";
    pane->feed(rows);
    EXPECT_TRUE(b.app->printText(pane.get()));
    EXPECT_FALSE(said.isEmpty());
    EXPECT_TRUE(said.value(0).contains(QStringLiteral("20,000")) || said.value(0).contains(QStringLiteral("20000"))) << qPrintable(said.value(0));
    EXPECT_TRUE(waitFor([&] { return said.size() >= 2; }, 60000)) << "the worker's answer comes back to this thread";
    dev.isNull() ? qunsetenv("GRASSFIELD_DEV") : qputenv("GRASSFIELD_DEV", dev);
    session.isNull() ? qunsetenv("GRASSFIELD_SESSION") : qputenv("GRASSFIELD_SESSION", session);
}

TEST(Backend, CopiedFilesArePastedAsPaths)
{
    Backend b;
    auto *data = new QMimeData;
    data->setUrls({QUrl::fromLocalFile(QStringLiteral("/tmp/a b")), QUrl::fromLocalFile(QStringLiteral("/tmp/c"))});
    QGuiApplication::clipboard()->setMimeData(data);
    EXPECT_EQ(b.app->clipboardText(), QStringLiteral("'/tmp/a b' /tmp/c"));
    b.app->copyText(QStringLiteral("text"));
    EXPECT_EQ(b.app->clipboardText(), QStringLiteral("text"));
}

TEST(Backend, APaneOpensWhereItIsAskedAndAtHomeOtherwise)
{
    Backend b;
    std::unique_ptr<Session> here(b.app->newSession(QStringLiteral("/usr"), false, QString())), nowhere(b.app->newSession(QString(), false, QString())),
        gone(b.app->newSession(QStringLiteral("/no/such/folder"), false, QStringLiteral("\x1b[31mlast\x1b[0m week")));
    EXPECT_EQ(here->currentDirectory(), QStringLiteral("/usr"));
    EXPECT_EQ(nowhere->currentDirectory(), QDir::homePath());
    EXPECT_EQ(gone->currentDirectory(), QDir::homePath());
    EXPECT_EQ(gone->plainText().trimmed(), QStringLiteral("last week\nText from an earlier session"));
    EXPECT_EQ(TerminalApp::shownPath(QDir::homePath()), QStringLiteral("~"));
    EXPECT_EQ(TerminalApp::shownPath(QDir::homePath() + QStringLiteral("/a b")), QStringLiteral("~/a b"));
    EXPECT_EQ(TerminalApp::shownPath(QDir::homePath() + QStringLiteral("2/a\nb")), QDir::homePath() + QStringLiteral("2/a b"));
}

TEST(Backend, GoesWithAllItsPanes)
{
    Backend b;
    for (int i = 0; i < 5; ++i)
        b.app->newSession(QString(), false, QString());
    b.app.reset(); // the sanitizers look at this one
}

TEST(Backend, OnlyKnownLinksAreFollowed)
{
    Backend b;
    qputenv("GRASSFIELD_DEV", "1"); // nothing is ever opened from here
    EXPECT_EQ(b.app->followLink(QStringLiteral("https://example.org/a")), QString());
    EXPECT_EQ(b.app->followLink(QStringLiteral("ssh://host")), QStringLiteral("copied"));
    EXPECT_EQ(b.app->clipboardText(), QStringLiteral("ssh://host"));
    qunsetenv("GRASSFIELD_DEV");
}

TEST(Backend, AThemeFileTakesThePlaceOfTheColoursItHas)
{
    Backend b;
    const QVariantMap own = b.app->setColors(kColors, QString());
    EXPECT_EQ(own, kColors);
    const QString file = b.home.filePath(QStringLiteral("Night"));
    write(file, "background = #101010\nforeground=eeeeee\npalette = 1=#ff0000\npalette = 200=#123456\nselection-background = #333333\n");
    EXPECT_TRUE(b.app->isTheme(file));
    EXPECT_FALSE(b.app->isTheme(b.home.filePath(QStringLiteral("none"))));
    const QVariantMap used = b.app->setColors(kColors, file);
    EXPECT_EQ(used.value(QStringLiteral("background")).value<QColor>(), QColor(0x10, 0x10, 0x10));
    EXPECT_EQ(used.value(QStringLiteral("cursor")).value<QColor>(), QColor(0xee, 0xee, 0xee));
    EXPECT_EQ(used.value(QStringLiteral("selection")).value<QColor>(), QColor(0x33, 0x33, 0x33));
    EXPECT_TRUE(b.app->isDark(file, false)) << "a dark theme is dark, whatever the appearance";
    EXPECT_TRUE(b.app->isDark(QString(), true));
    EXPECT_FALSE(b.app->isDark(b.home.filePath(QStringLiteral("none")), false));
    // A session made now has them.
    std::unique_ptr<Session> s(b.app->newSession(QStringLiteral("/tmp"), false, QString()));
    QByteArray answer;
    s->feed("\x1b[?996n");
    EXPECT_EQ(b.app->themes().size(), 0) << "no folder of themes in this home";
}

TEST(Backend, TheStatusIsTheCommandsOwn)
{
    Backend b({"sh", "-c", "exit 7"});
    Session *s = b.app->newSession(QString(), true, QString());
    s->resize(80, 24, 8, 16);
    EXPECT_TRUE(waitFor([&] { return b.app->exitCode() == 7; }));
    EXPECT_TRUE(b.app->savedWindows().isEmpty());
    Session *other = b.app->newSession(QString(), false, QString());
    b.app->endSession(other);
    EXPECT_EQ(b.app->exitCode(), 7);
}

TEST(Backend, TheAppearanceIsTheDesktops)
{
    Backend b;
    EXPECT_TRUE(b.app->appearance().value(QStringLiteral("dark")).toBool()) << "Grassfield's default";
    const QString folder = b.home.filePath(QStringLiteral("config"));
    ASSERT_TRUE(QDir().mkpath(folder));
    write(folder + QStringLiteral("/grassfield.json"), R"({"appearance":"light","accessibility":{"reduceMotion":true,"textSize":1.2}})");
    Launch launch;
    launch.environment = processEnvironment();
    TerminalApp app(launch);
    EXPECT_FALSE(app.appearance().value(QStringLiteral("dark")).toBool());
    EXPECT_TRUE(app.appearance().value(QStringLiteral("reduceMotion")).toBool());
    EXPECT_DOUBLE_EQ(app.appearance().value(QStringLiteral("textScale")).toDouble(), 1.2);
    write(folder + QStringLiteral("/grassfield.json"), R"({"appearance":"dark"})");
    EXPECT_TRUE(waitFor([&] { return app.appearance().value(QStringLiteral("dark")).toBool(); }));
}

#include "tst_app.moc"
