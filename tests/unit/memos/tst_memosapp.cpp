// Grassfield Memos' backend (ADR-0051): the memos handed to the windows, a new memo near the front one, changes saved after
// the debounce with the positions Hyprland reports (a fake here), the tag, the refusal of a newer store.
#include "memosapp.h"

#include <QCoreApplication>
#include <QElapsedTimer>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QTemporaryDir>
#include <QThread>

#include <gtest/gtest.h>

#include <atomic>

#include <csignal>
#include <sys/resource.h>

using namespace memos;

namespace {

struct Fixture
{
    QTemporaryDir config;
    QTemporaryDir data;
    QHash<QString, Frame> frames;
    int reads = 0;
    Fixture() { qputenv("GRASSFIELD_CONFIG_HOME", config.path().toUtf8()); }
    std::function<QHash<QString, Frame>()> reader()
    {
        return [this] {
            ++reads;
            return frames;
        };
    }
    QJsonArray written() const
    {
        QFile f(data.path() + QStringLiteral("/memos.json"));
        return f.open(QIODevice::ReadOnly) ? QJsonDocument::fromJson(f.readAll()).object().value(QStringLiteral("memos")).toArray() : QJsonArray();
    }
};

bool waitFor(const std::function<bool()> &done, int ms = 3000)
{
    QElapsedTimer t;
    t.start();
    while (!done() && t.elapsed() < ms)
        QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
    return done();
}

} // namespace

// A disk that takes no byte (a file size limit of zero stands for it): the memos open and say so, nothing is written without the
// store's lock, and the first save that can takes it (audit of 2026-12-26, A9-06).
TEST(MemosApp, AFullDiskOpensTheMemosAndSaysSo)
{
    Fixture fx;
    {
        MemosApp before(fx.data.path(), fx.reader());
        before.open(240, 200);
        before.createMemo({}, 240, 200, 20);
        ASSERT_TRUE(before.saveNow());
    }
    struct rlimit was{};
    ASSERT_EQ(::getrlimit(RLIMIT_FSIZE, &was), 0);
    const auto handler = std::signal(SIGXFSZ, SIG_IGN);
    struct rlimit none = was;
    none.rlim_cur = 0;
    ASSERT_EQ(::setrlimit(RLIMIT_FSIZE, &none), 0);
    qint64 holder = -1;
    bool taken = true;
    const auto lock = lockStore(fx.data.path(), &holder, &taken);
    MemosApp app(fx.data.path(), fx.reader());
    app.lockAtSave();
    const qsizetype shown = app.open(240, 200).size();
    const QString error = app.saveError();
    const bool leaves = app.saveNow(); // nothing new: Quit asks nothing
    const QVariantMap made = app.createMemo({}, 240, 200, 20);
    const bool saved = app.saveNow();
    const QString kept = app.saveError();
    ::setrlimit(RLIMIT_FSIZE, &was);
    std::signal(SIGXFSZ, handler);
    EXPECT_FALSE(lock);
    EXPECT_FALSE(taken) << "nobody has the store";
    EXPECT_EQ(shown, 1);
    EXPECT_FALSE(error.isEmpty());
    EXPECT_TRUE(leaves);
    EXPECT_FALSE(made.isEmpty());
    EXPECT_FALSE(saved);
    EXPECT_FALSE(kept.isEmpty());
    // Room again: the write passes by itself, with the lock.
    EXPECT_TRUE(waitFor([&] { return app.saveError().isEmpty(); }, 6000));
    EXPECT_EQ(fx.written().size(), 2);
    EXPECT_FALSE(lockStore(fx.data.path(), &holder, &taken));
    EXPECT_TRUE(taken) << "this Memos has it now";
}

TEST(MemosApp, OpensCreatesNearTheFrontMemoAndSavesAfterTheDebounce)
{
    Fixture fx;
    MemosApp app(fx.data.path(), fx.reader());
    EXPECT_TRUE(app.open(240, 200).isEmpty());
    EXPECT_EQ(app.refusal(), QString());

    const QVariantMap first = app.createMemo(QString(), 240, 200, 22);
    const QString a = first.value(QStringLiteral("id")).toString();
    EXPECT_TRUE(isId(a));
    EXPECT_EQ(first.value(QStringLiteral("color")).toString(), QStringLiteral("gold"));
    EXPECT_EQ(first.value(QStringLiteral("tag")).toString(), QStringLiteral("memo:") + a); // no position known yet

    // Hyprland reports where the first one is: the next one opens down and to the right of it (the frames are read on the
    // worker first, as Main.qml does).
    fx.frames.insert(a, Frame{300, 120, 240, 200});
    int framesRead = 0;
    QObject::connect(&app, &MemosApp::framesRead, [&framesRead] { ++framesRead; });
    app.refreshFrames();
    ASSERT_TRUE(waitFor([&] { return framesRead > 0; }));
    const QVariantMap second = app.createMemo(a, 240, 200, 22);
    const QString b = second.value(QStringLiteral("id")).toString();
    EXPECT_EQ(second.value(QStringLiteral("tag")).toString(), QStringLiteral("memo:%1@322,142").arg(b));

    app.update(a, {{QStringLiteral("html"), QStringLiteral("<p>milk</p>")}, {QStringLiteral("color"), QStringLiteral("sage")},
                   {QStringLiteral("width"), 10}, {QStringLiteral("floating"), true}, {QStringLiteral("unknown"), 1}});
    app.update(b, {{QStringLiteral("color"), QStringLiteral("magenta")}});
    EXPECT_EQ(app.tagFor(a), QStringLiteral("memo:%1@300,120").arg(a));
    // Nothing written before the debounce...
    EXPECT_TRUE(fx.written().isEmpty());
    int saved = 0;
    QObject::connect(&app, &MemosApp::saved, [&saved](bool ok) { saved += ok ? 1 : 0; });
    ASSERT_TRUE(waitFor([&] { return saved > 0; }));
    const QJsonArray list = fx.written();
    ASSERT_EQ(list.size(), 2);
    const QJsonObject wa = list.at(0).toObject();
    EXPECT_EQ(wa.value(QStringLiteral("id")).toString(), a);
    EXPECT_EQ(wa.value(QStringLiteral("color")).toString(), QStringLiteral("sage"));
    EXPECT_EQ(wa.value(QStringLiteral("html")).toString(), QStringLiteral("<p>milk</p>"));
    EXPECT_EQ(wa.value(QStringLiteral("width")).toInt(), kMinSide);
    EXPECT_FALSE(wa.contains(QStringLiteral("floating"))); // Float on Top is gone (ADR-0051 D-6): the key is ignored and not written
    EXPECT_EQ(wa.value(QStringLiteral("x")).toInt(), 300);
    EXPECT_FALSE(wa.contains(QStringLiteral("unknown")));
    EXPECT_EQ(list.at(1).toObject().value(QStringLiteral("color")).toString(), QStringLiteral("gold")); // magenta refused

    // Moved, then quit: the save reads the positions again.
    fx.frames.insert(a, Frame{10, 20, 240, 200});
    fx.frames.insert(b, Frame{-5, 900, 240, 200});
    ASSERT_TRUE(app.saveNow());
    EXPECT_EQ(fx.written().at(0).toObject().value(QStringLiteral("y")).toInt(), 20);
    EXPECT_EQ(fx.written().at(1).toObject().value(QStringLiteral("x")).toInt(), -5);

    // A window the compositor does not report (minimized elsewhere, no answer) keeps its last position.
    fx.frames.clear();
    app.remove(b);
    ASSERT_TRUE(app.saveNow());
    ASSERT_EQ(fx.written().size(), 1);
    EXPECT_EQ(fx.written().at(0).toObject().value(QStringLiteral("x")).toInt(), 10);
}

TEST(MemosApp, StoredMemosComeBackCleanedInOrder)
{
    Fixture fx;
    {
        MemosApp app(fx.data.path(), fx.reader());
        app.open(240, 200);
        const QString a = app.createMemo(QString(), 250, 210, 22).value(QStringLiteral("id")).toString();
        app.createMemo(QString(), 240, 200, 22);
        app.update(a, {{QStringLiteral("html"), QStringLiteral("<p>hi <img src=\"http://x.invalid/p.png\"></p>")},
                       {QStringLiteral("collapsed"), true}, {QStringLiteral("translucent"), true}});
        ASSERT_TRUE(app.saveNow());
    }
    MemosApp again(fx.data.path(), fx.reader());
    const QVariantList memos = again.open(240, 200);
    ASSERT_EQ(memos.size(), 2);
    const QVariantMap first = memos.at(0).toMap();
    EXPECT_EQ(first.value(QStringLiteral("width")).toInt(), 250);
    EXPECT_TRUE(first.value(QStringLiteral("collapsed")).toBool());
    EXPECT_TRUE(first.value(QStringLiteral("translucent")).toBool());
    EXPECT_FALSE(first.value(QStringLiteral("html")).toString().contains(QStringLiteral("<img")));
    EXPECT_EQ(again.firstLine(first.value(QStringLiteral("html")).toString()), QStringLiteral("hi"));
}

TEST(MemosApp, ANewerStoreOpensNothingAndWritesNothing)
{
    Fixture fx;
    const QByteArray newer = QByteArrayLiteral("{\"schema\": 5, \"memos\": []}");
    {
        QFile f(fx.data.path() + QStringLiteral("/memos.json"));
        ASSERT_TRUE(f.open(QIODevice::WriteOnly));
        f.write(newer);
    }
    MemosApp app(fx.data.path(), fx.reader());
    EXPECT_TRUE(app.open(240, 200).isEmpty());
    EXPECT_EQ(app.refusal(), QStringLiteral("newer"));
    EXPECT_TRUE(app.createMemo(QString(), 240, 200, 22).isEmpty());
    EXPECT_FALSE(app.saveNow());
    QFile f(fx.data.path() + QStringLiteral("/memos.json"));
    ASSERT_TRUE(f.open(QIODevice::ReadOnly));
    EXPECT_EQ(f.readAll(), newer);
}

TEST(MemosApp, RemoveIsSavedAfterTheDebounce)
{
    Fixture fx;
    MemosApp app(fx.data.path(), fx.reader());
    app.open(240, 200);
    const QString a = app.createMemo(QString(), 240, 200, 22).value(QStringLiteral("id")).toString();
    ASSERT_TRUE(app.saveNow());
    ASSERT_EQ(fx.written().size(), 1);
    int saved = 0;
    QObject::connect(&app, &MemosApp::saved, [&saved](bool ok) { saved += ok ? 1 : 0; });
    app.remove(a);
    ASSERT_TRUE(waitFor([&] { return saved > 0; }));
    EXPECT_TRUE(fx.written().isEmpty());
}

TEST(MemosApp, PendingChangesAreWrittenWhenTheAppGoes)
{
    Fixture fx;
    {
        MemosApp app(fx.data.path(), fx.reader());
        app.open(240, 200);
        app.createMemo(QString(), 240, 200, 22);
        // Destroyed before the debounce: the destructor writes.
    }
    EXPECT_EQ(fx.written().size(), 1);
}

TEST(MemosApp, AFailedSaveIsTriedAgainUntilItPasses)
{
    // Audit M1: a failed write was forgotten until the next edit, focus loss or Quit. It is retried by itself.
    Fixture fx;
    MemosApp app(fx.data.path(), fx.reader());
    app.open(240, 200);
    int failed = 0;
    int saved = 0;
    QObject::connect(&app, &MemosApp::saved, [&](bool ok) { ++(ok ? saved : failed); });
    app.injectWriteFault(true);
    app.createMemo(QString(), 240, 200, 22);
    EXPECT_FALSE(app.saveNow());
    EXPECT_EQ(failed, 1);
    EXPECT_TRUE(fx.written().isEmpty());
    // No edit, no focus change: the retry alone writes once the fault is gone.
    app.injectWriteFault(false);
    ASSERT_TRUE(waitFor([&] { return saved > 0; }, MemosApp::kRetryMinMs + 3000));
    EXPECT_EQ(fx.written().size(), 1);
}

TEST(MemosApp, SaveNowLetsTheWindowsPushTheirTextFirst)
{
    // Review of the memos slice: text typed in the window's last 300 ms was still in the window when Quit or SIGTERM saved.
    // saveNow() asks the windows first (aboutToSave, a direct call), then writes what they pushed.
    Fixture fx;
    MemosApp app(fx.data.path(), fx.reader());
    app.open(240, 200);
    const QString a = app.createMemo(QString(), 240, 200, 22).value(QStringLiteral("id")).toString();
    QObject::connect(&app, &MemosApp::aboutToSave, [&] { app.update(a, {{QStringLiteral("html"), QStringLiteral("<p>late</p>")}}); });
    ASSERT_TRUE(app.saveNow());
    EXPECT_EQ(fx.written().at(0).toObject().value(QStringLiteral("html")).toString(), QStringLiteral("<p>late</p>"));
}

TEST(MemosApp, WritesAndReadsFramesOffTheGuiThread)
{
    // Audit M3: the fsync and the Hyprland round trip ran on the GUI thread at each autosave, focus change and collapse.
    Fixture fx;
    QThread *gui = QThread::currentThread();
    QThread *readOn = nullptr;
    std::atomic<QThread *> writtenOn{nullptr};
    MemosApp app(fx.data.path(), [&] {
        readOn = QThread::currentThread();
        return fx.frames;
    });
    app.open(240, 200);
    // A slow disk: the write takes 400 ms; save() comes back at once.
    app.setWriteHook([&writtenOn] {
        writtenOn = QThread::currentThread();
        QThread::msleep(400);
        return true;
    });
    const QString a = app.createMemo(QString(), 240, 200, 22).value(QStringLiteral("id")).toString();
    EXPECT_TRUE(app.dirty());
    int saved = 0;
    QObject::connect(&app, &MemosApp::saved, [&saved](bool ok) { saved += ok ? 1 : 0; });
    QElapsedTimer t;
    t.start();
    app.save();
    EXPECT_LT(t.elapsed(), 200) << "save() waited for the write";
    EXPECT_EQ(saved, 0);
    ASSERT_TRUE(waitFor([&] { return saved > 0; }));
    EXPECT_NE(writtenOn.load(), gui);
    EXPECT_NE(writtenOn.load(), nullptr);
    EXPECT_NE(readOn, gui);
    EXPECT_FALSE(app.dirty());
    EXPECT_EQ(fx.written().size(), 1);

    // Two saves while one is on its way: the second waits and writes what is there then (nothing lost, nothing doubled).
    saved = 0;
    app.update(a, {{QStringLiteral("html"), QStringLiteral("<p>one</p>")}});
    app.save();
    app.update(a, {{QStringLiteral("html"), QStringLiteral("<p>two</p>")}});
    app.save();
    ASSERT_TRUE(waitFor([&] { return saved >= 2; }));
    EXPECT_EQ(fx.written().at(0).toObject().value(QStringLiteral("html")).toString(), QStringLiteral("<p>two</p>"));
    EXPECT_FALSE(app.dirty());

    // The frames: read on the worker too.
    readOn = nullptr;
    int framesRead = 0;
    QObject::connect(&app, &MemosApp::framesRead, [&framesRead] { ++framesRead; });
    fx.frames.insert(a, Frame{7, 8, 240, 200});
    app.refreshFrames();
    EXPECT_EQ(framesRead, 0) << "refreshFrames() waited for the compositor";
    ASSERT_TRUE(waitFor([&] { return framesRead > 0; }));
    EXPECT_NE(readOn, gui);
    EXPECT_EQ(app.tagFor(a), QStringLiteral("memo:%1@7,8").arg(a));
    app.setWriteHook(nullptr);
}

TEST(MemosApp, AFailedWriteIsSaidUntilOnePasses)
{
    // Audit M1: nothing on screen said a write failed. saveError() says why; it clears once a write passes.
    Fixture fx;
    MemosApp app(fx.data.path(), fx.reader());
    app.open(240, 200);
    int changes = 0;
    QObject::connect(&app, &MemosApp::saveStateChanged, [&changes] { ++changes; });
    EXPECT_EQ(app.saveError(), QString());
    app.injectWriteFault(true);
    app.createMemo(QString(), 240, 200, 22);
    EXPECT_FALSE(app.saveNow());
    EXPECT_EQ(app.saveError(), MemosApp::failureText(WriteFailure::Other));
    EXPECT_FALSE(app.saveError().isEmpty());
    EXPECT_TRUE(app.dirty());
    EXPECT_GT(changes, 0);
    app.injectWriteFault(false);
    EXPECT_TRUE(app.saveNow());
    EXPECT_EQ(app.saveError(), QString());
    EXPECT_FALSE(app.dirty());
}

TEST(MemosApp, TooMuchTextIsSaidAndNotWritten)
{
    // Audit M2: a store larger than the bound open() reads with is refused at the next launch. It is not written; the memos
    // say why.
    Fixture fx;
    MemosApp app(fx.data.path(), fx.reader());
    app.open(240, 200);
    const QString a = app.createMemo(QString(), 240, 200, 22).value(QStringLiteral("id")).toString();
    ASSERT_TRUE(app.saveNow());
    app.update(a, {{QStringLiteral("html"), QString(int(kMaxFileBytes) + 16, QLatin1Char('x'))}});
    EXPECT_FALSE(app.saveNow());
    EXPECT_EQ(app.saveError(), MemosApp::failureText(WriteFailure::TooLarge));
    EXPECT_NE(MemosApp::failureText(WriteFailure::TooLarge), MemosApp::failureText(WriteFailure::Other));
    EXPECT_EQ(fx.written().at(0).toObject().value(QStringLiteral("html")).toString(), QString()); // the file as it was
    // Shortened: written, and the memos say nothing any more.
    app.update(a, {{QStringLiteral("html"), QStringLiteral("<p>short</p>")}});
    EXPECT_TRUE(app.saveNow());
    EXPECT_EQ(app.saveError(), QString());
}
