// Grassfield Preview's backend off the window's thread (2026-11 audit, round 2): a file is inspected on a worker (P4) and a
// huge vector picture refused before it is parsed, a long text comes in pieces (P7), the sidebar's snippets are read on a
// worker, and the two recognitions of an image share one decode and run at the lowest priority with one OpenMP thread (P5).
#include "previewapp.h"
#include "glancewire.h"
#include "previewlogic.h"

#include <QCoreApplication>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QImage>
#include <QTemporaryDir>

#include <gtest/gtest.h>

namespace {

void ensureApp()
{
    static int argc = 1;
    static char name[] = "preview-unit-tests";
    static char *argv[] = {name, nullptr};
    if (!QCoreApplication::instance()) {
        qputenv("QT_QPA_PLATFORM", "offscreen");
        new QGuiApplication(argc, argv);
    }
}

bool waitFor(const std::function<bool()> &done, int ms = 5000)
{
    QElapsedTimer t;
    t.start();
    while (!done() && t.elapsed() < ms)
        QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
    return done();
}

void write(const QString &path, const QByteArray &bytes)
{
    QFile f(path);
    ASSERT_TRUE(f.open(QIODevice::WriteOnly));
    f.write(bytes);
}

} // namespace

TEST(PreviewApp, InspectsOnAWorkerAndKeepsTheNewestAnswer)
{
    ensureApp();
    QTemporaryDir dir;
    QByteArray text;
    for (int i = 0; i < 6000; ++i)
        text += "line " + QByteArray::number(i) + " of a long log file, with a few words\n";
    write(dir.filePath(QStringLiteral("long.txt")), text);
    write(dir.filePath(QStringLiteral("short.txt")), "hello\n");
    // A vector picture over the bound: refused from its size alone, never parsed (a 50 MB SVG froze the window).
    write(dir.filePath(QStringLiteral("huge.svg")), "<svg xmlns=\"http://www.w3.org/2000/svg\">" + QByteArray(int(preview::kMaxVectorBytes) + 10, ' ') + "</svg>");
    PreviewApp app({dir.filePath(QStringLiteral("long.txt")), dir.filePath(QStringLiteral("short.txt")), dir.filePath(QStringLiteral("huge.svg"))},
                   {}, false);
    QHash<int, QVariantMap> answers;
    QObject::connect(&app, &PreviewApp::inspected, [&answers](int request, const QVariantMap &info) { answers.insert(request, info); });

    const int first = app.requestInspect(1);
    const int last = app.requestInspect(0);
    EXPECT_GT(last, first);
    EXPECT_TRUE(answers.isEmpty()) << "answered on the caller's thread";
    ASSERT_TRUE(waitFor([&] { return answers.contains(last); }));
    const QVariantMap info = answers.value(last);
    EXPECT_TRUE(info.value(QStringLiteral("ok")).toBool());
    EXPECT_EQ(info.value(QStringLiteral("kind")).toString(), QStringLiteral("text"));
    // P7: the long text in pieces of whole lines, which give it back whole.
    const QStringList chunks = info.value(QStringLiteral("chunks")).toStringList();
    EXPECT_GT(chunks.size(), 2);
    EXPECT_EQ(chunks.join(QString()), QString::fromUtf8(text));
    for (const QString &c : chunks)
        EXPECT_TRUE(c.endsWith(QLatin1Char('\n')));
    EXPECT_FALSE(app.inspect(1).contains(QStringLiteral("chunks"))) << "a short text stays whole";

    const int svg = app.requestInspect(2);
    ASSERT_TRUE(waitFor([&] { return answers.contains(svg); }));
    EXPECT_FALSE(answers.value(svg).value(QStringLiteral("ok")).toBool());
    EXPECT_FALSE(answers.value(svg).value(QStringLiteral("error")).toString().isEmpty());
}

TEST(PreviewApp, SidebarSnippetsAreReadOnAWorker)
{
    ensureApp();
    QTemporaryDir dir;
    write(dir.filePath(QStringLiteral("notes.txt")), "first line\nsecond line\n");
    PreviewApp app({dir.filePath(QStringLiteral("notes.txt"))}, {}, false);
    int changes = 0;
    QObject::connect(&app, &PreviewApp::snippetsChanged, [&changes] { ++changes; });
    EXPECT_EQ(app.snippetFor(0), QString()) << "nothing read on the window's thread";
    EXPECT_EQ(app.snippetRevision(), 0);
    ASSERT_TRUE(waitFor([&] { return changes > 0; }));
    EXPECT_TRUE(app.snippetFor(0).startsWith(QStringLiteral("first line")));
    EXPECT_EQ(app.snippetRevision(), 1);
    EXPECT_EQ(app.snippetFor(0), app.textSnippet(0));
}

TEST(PreviewApp, RecognitionsShareOneDecodeAndRunInTheBackground)
{
    ensureApp();
    QTemporaryDir dir;
    QImage image(600, 400, QImage::Format_RGB32);
    image.fill(Qt::white);
    ASSERT_TRUE(image.save(dir.filePath(QStringLiteral("photo.png"))));
    // A zbarimg that tells its niceness and its OpenMP limit, and how many bytes of picture it got.
    QDir().mkpath(dir.filePath(QStringLiteral("bin")));
    const QString tool = dir.filePath(QStringLiteral("bin/zbarimg"));
    write(tool, "#!/bin/sh\nbytes=$(wc -c)\nnice=$(cut -d' ' -f19 /proc/$$/stat)\necho \"$nice $OMP_THREAD_LIMIT $bytes\"\n");
    QFile::setPermissions(tool, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
    const QByteArray oldPath = qgetenv("PATH");
    qputenv("PATH", dir.filePath(QStringLiteral("bin")).toUtf8() + ":" + oldPath);
    {
        PreviewApp app({dir.filePath(QStringLiteral("photo.png"))}, {}, false);
        QHash<int, QString> answers;
        QObject::connect(&app, &PreviewApp::recognized, [&answers](int request, const QString &, int code, const QString &out) {
            answers.insert(request, code == 0 ? out.trimmed() : QStringLiteral("failed"));
        });
        const int a = app.recognize(QStringLiteral("qr"), 0);
        const int b = app.recognize(QStringLiteral("qr"), 0);
        ASSERT_GT(a, 0);
        ASSERT_GT(b, 0);
        ASSERT_TRUE(waitFor([&] { return answers.size() == 2; }, 10000));
        EXPECT_EQ(app.recognitionDecodes(), 1) << "one decode for both";
        for (const QString &out : answers) {
            const QStringList f = out.split(QLatin1Char(' '));
            ASSERT_EQ(f.size(), 3) << out.toStdString();
            EXPECT_EQ(f[0], QStringLiteral("19")) << "the lowest CPU priority";
            EXPECT_EQ(f[1], QStringLiteral("1")) << "one OpenMP thread";
            EXPECT_GT(f[2].toInt(), 600 * 400) << "the decoded picture on its input";
        }
        // A third look at the same image: the picture kept is handed out again.
        const int c = app.recognize(QStringLiteral("qr"), 0);
        ASSERT_TRUE(waitFor([&] { return answers.contains(c); }, 10000));
        EXPECT_EQ(app.recognitionDecodes(), 1);
    }
    qputenv("PATH", oldPath);
}

// Owner report on 1.0.0-rc9: a Markdown file is inspected as text with its rendered HTML; its picture is served by the image
// provider under a token (never by its path), and a document past the bound shows its source only.
TEST(PreviewApp, MarkdownIsRenderedWithItsPicturesFromTheProvider)
{
    ensureApp();
    QTemporaryDir dir;
    ASSERT_TRUE(QImage(30, 10, QImage::Format_RGB32).save(dir.filePath(QStringLiteral("pic.png"))));
    write(dir.filePath(QStringLiteral("doc.md")), "# Hello\n\n![a picture](pic.png) ![web](https://example.com/w.png)\n");
    QByteArray big = "# Big\n\n";
    for (int i = 0; i < preview::kMaxMarkdownChars / 50 + 10; ++i)
        big += "a line of a long Markdown document, to be shown as source.\n";
    write(dir.filePath(QStringLiteral("big.md")), big);
    write(dir.filePath(QStringLiteral("plain.txt")), "# not markdown\n");
    PreviewApp app({dir.filePath(QStringLiteral("doc.md")), dir.filePath(QStringLiteral("big.md")), dir.filePath(QStringLiteral("plain.txt"))}, {}, false);
    const QVariantMap doc = app.inspect(0);
    EXPECT_TRUE(doc.value(QStringLiteral("ok")).toBool());
    EXPECT_EQ(doc.value(QStringLiteral("kind")).toString(), QStringLiteral("text"));
    EXPECT_TRUE(doc.value(QStringLiteral("markdown")).toBool());
    EXPECT_EQ(doc.value(QStringLiteral("text")).toString().left(7), QStringLiteral("# Hello"));
    const QString html = doc.value(QStringLiteral("html")).toString();
    const int token = app.tokenFor(QFileInfo(dir.filePath(QStringLiteral("pic.png"))).canonicalFilePath());
    EXPECT_TRUE(html.contains(QStringLiteral("<img src=\"image://preview/fit/30x10/%1\"").arg(token))) << qPrintable(html);
    EXPECT_FALSE(html.contains(QStringLiteral("example.com")));
    const QVariantMap large = app.inspect(1);
    EXPECT_TRUE(large.value(QStringLiteral("ok")).toBool());
    EXPECT_TRUE(large.value(QStringLiteral("markdown")).toBool());
    EXPECT_FALSE(large.contains(QStringLiteral("html")));
    EXPECT_FALSE(large.value(QStringLiteral("chunks")).toStringList().isEmpty());
    const QVariantMap plain = app.inspect(2);
    EXPECT_FALSE(plain.contains(QStringLiteral("markdown")));
    EXPECT_FALSE(plain.contains(QStringLiteral("html")));
}

// Review 2026-11-22 (MEDIUM): a document's picture is decoded at its served size ("fit/<w>x<h>/<token>"), never at the
// file's; a size past kMarkdownImageMaxSide or an unknown token gives nothing.
TEST(PreviewApp, MarkdownPicturesAreDecodedAtTheirServedSize)
{
    ensureApp();
    QTemporaryDir dir;
    ASSERT_TRUE(QImage(3000, 1000, QImage::Format_RGB32).save(dir.filePath(QStringLiteral("wide.png"))));
    PreviewApp app({dir.filePath(QStringLiteral("wide.png"))}, {}, false);
    const int token = app.tokenFor(dir.filePath(QStringLiteral("wide.png")));
    PreviewImageProvider provider(&app);
    // Off the window's thread even for a rich-text picture (a TextEdit asks a plain provider on the GUI thread).
    EXPECT_TRUE(provider.flags() & QQmlImageProviderBase::ForceAsynchronousImageLoading);
    QSize size;
    const QImage image = provider.requestImage(QStringLiteral("fit/600x200/%1").arg(token), &size, QSize());
    EXPECT_EQ(image.size(), QSize(600, 200));
    EXPECT_EQ(size, QSize(600, 200));
    // Whatever the rich text asks for, the served size bounds it.
    EXPECT_EQ(provider.requestImage(QStringLiteral("fit/600x200/%1").arg(token), &size, QSize(3000, 1000)).size(), QSize(600, 200));
    EXPECT_TRUE(provider.requestImage(QStringLiteral("fit/%1x10/%2").arg(preview::kMarkdownImageMaxSide + 1).arg(token), &size, QSize()).isNull());
    EXPECT_TRUE(provider.requestImage(QStringLiteral("fit/600x200/999"), &size, QSize()).isNull());
    EXPECT_TRUE(provider.requestImage(QStringLiteral("fit/0x200/%1").arg(token), &size, QSize()).isNull());
    EXPECT_TRUE(provider.requestImage(QStringLiteral("fit/600x200/%1/x").arg(token), &size, QSize()).isNull());
}

// Review 2026-11-22 (LOW-MEDIUM): the Glance sized its window from inspectFirst(), on the window's thread, which read the
// whole first text and rendered its Markdown (pictures probed). It now gives the kind (and a picture's size) only.
TEST(PreviewApp, InspectFirstReadsNoTextAndRendersNoMarkdown)
{
    ensureApp();
    QTemporaryDir dir;
    write(dir.filePath(QStringLiteral("doc.md")), "# Hello\n\n![p](pic.png)\n");
    ASSERT_TRUE(QImage(30, 10, QImage::Format_RGB32).save(dir.filePath(QStringLiteral("pic.png"))));
    PreviewApp md({dir.filePath(QStringLiteral("doc.md"))}, {}, true);
    const QVariantMap first = md.inspectFirst();
    EXPECT_TRUE(first.value(QStringLiteral("ok")).toBool());
    EXPECT_EQ(first.value(QStringLiteral("kind")).toString(), QStringLiteral("text"));
    EXPECT_FALSE(first.contains(QStringLiteral("text")));
    EXPECT_FALSE(first.contains(QStringLiteral("html")));
    EXPECT_EQ(md.tokenFor(QStringLiteral("/a/new/path")), 1) << "no picture of the document was given a token";
    PreviewApp picture({dir.filePath(QStringLiteral("pic.png"))}, {}, true);
    const QVariantMap p = picture.inspectFirst();
    EXPECT_TRUE(p.value(QStringLiteral("ok")).toBool());
    EXPECT_EQ(p.value(QStringLiteral("width")).toInt(), 30);
    EXPECT_EQ(p.value(QStringLiteral("height")).toInt(), 10);
}

// File > Print… (owner decision Q-32, docs/specs/preview.md P14): a picture, a PDF or a text can be printed, a sound or a file of
// another kind cannot; in a dev session nothing reaches the session's Print portal (ADR-0019), and the window hears of it
// (printFailed), after the picture was made into a PDF on a worker thread.
// What cannot show has what its card says instead (R-6.13.5, ADR-0083), and is handed to Files, never opened here.
TEST(PreviewApp, AnItemWithoutAPreviewHasItsCard)
{
    ensureApp();
    QTemporaryDir dir;
    write(dir.filePath(QStringLiteral("budget.xlsx")), QByteArray(1500, 'x'));
    write(dir.filePath(QStringLiteral("broken.png")), "not a picture");
    QDir(dir.path()).mkpath(QStringLiteral("folder/sub"));
    write(dir.filePath(QStringLiteral("folder/a.txt")), QByteArray(2000, 'a'));
    const QString files = dir.filePath(QStringLiteral("files.sh"));
    write(files, "#!/bin/sh\nprintf '%s\\n' \"$@\" >\"$0.new\" && mv \"$0.new\" \"$0.args\"\n");
    QFile::setPermissions(files, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
    PreviewApp app({dir.filePath(QStringLiteral("budget.xlsx")), dir.filePath(QStringLiteral("broken.png")), dir.filePath(QStringLiteral("folder"))}, {}, true);
    const QVariantMap document = app.inspect(0);
    EXPECT_FALSE(document.value(QStringLiteral("ok")).toBool());
    // Its pages can be asked for, or the card says why not (LibreOffice and bubblewrap are not on every machine).
    EXPECT_NE(document.value(QStringLiteral("office")).toBool(), document.contains(QStringLiteral("error")));
    EXPECT_EQ(document.value(QStringLiteral("error")).toString(), OfficePreview::missing());
    EXPECT_FALSE(app.canPrint(0)) << "its first pages only: it prints from its application";
    EXPECT_EQ(document.value(QStringLiteral("action")).toString(), "open");
    EXPECT_EQ(document.value(QStringLiteral("weight")).toString(), "2 KB") << "as Files writes it";
    EXPECT_TRUE(document.value(QStringLiteral("icon")).toString().startsWith(QLatin1String("image://typeicon/")));
    const QVariantMap broken = app.inspect(1);
    EXPECT_FALSE(broken.value(QStringLiteral("ok")).toBool());
    EXPECT_EQ(broken.value(QStringLiteral("action")).toString(), "open") << "a picture that cannot be decoded: another application may";
    EXPECT_FALSE(broken.value(QStringLiteral("error")).toString().isEmpty());
    const QVariantMap folder = app.inspect(2);
    EXPECT_EQ(folder.value(QStringLiteral("kind")).toString(), "folder");
    EXPECT_FALSE(folder.contains(QStringLiteral("error")));
    EXPECT_EQ(folder.value(QStringLiteral("items")).toInt(), 2);
    ASSERT_EQ(folder.value(QStringLiteral("first")).toList().size(), 2);
    EXPECT_EQ(folder.value(QStringLiteral("first")).toList().first().toMap().value(QStringLiteral("name")).toString(), "sub");
    // The weight comes from a worker; a request the card no longer wants gives none.
    QHash<int, QString> weights;
    QObject::connect(&app, &PreviewApp::weighed, [&weights](int request, const QString &text, bool complete) { weights.insert(request, complete ? text : QStringLiteral("partial")); });
    const int dropped = app.requestWeight(2);
    const int asked = app.requestWeight(2);
    ASSERT_TRUE(waitFor([&] { return weights.contains(asked); }));
    EXPECT_EQ(weights.value(asked), "2 KB");
    EXPECT_FALSE(weights.contains(dropped));
    // Files is asked with the option of the action, the path one argument after "--".
    qputenv("GRASSFIELD_DEV", "1");
    qputenv("GRASSFIELD_FILES_CMD", files.toUtf8());
    const auto handed = [&](int index, const char *action) {
        QFile::remove(files + QStringLiteral(".args"));
        EXPECT_TRUE(app.openItem(index, QString::fromLatin1(action)));
        EXPECT_TRUE(waitFor([&] { return QFile::exists(files + QStringLiteral(".args")); }));
        QFile args(files + QStringLiteral(".args"));
        return args.open(QIODevice::ReadOnly) ? QString::fromUtf8(args.readAll()).trimmed().split(QLatin1Char('\n')) : QStringList();
    };
    EXPECT_EQ(handed(0, "open"), (QStringList{QStringLiteral("--open"), QStringLiteral("--"), dir.filePath(QStringLiteral("budget.xlsx"))}));
    EXPECT_EQ(handed(1, "show"), (QStringList{QStringLiteral("--select"), QStringLiteral("--"), dir.filePath(QStringLiteral("broken.png"))}));
    EXPECT_EQ(handed(2, "folder"), (QStringList{QStringLiteral("--"), dir.filePath(QStringLiteral("folder"))}));
    EXPECT_FALSE(app.openItem(0, QStringLiteral("run"))) << "no other action";
    EXPECT_FALSE(app.openItem(9, QStringLiteral("open")));
    qunsetenv("GRASSFIELD_FILES_CMD");
    qunsetenv("GRASSFIELD_DEV");
}

TEST(PreviewApp, PrintsPicturesPdfsAndTextsOnly)
{
    ensureApp();
    QTemporaryDir dir;
    QImage picture(64, 48, QImage::Format_RGB32);
    picture.fill(Qt::darkGreen);
    ASSERT_TRUE(picture.save(dir.filePath(QStringLiteral("picture.png"))));
    write(dir.filePath(QStringLiteral("notes.md")), "# Notes\n\n![remote](https://example.org/x.png) and *words*\n");
    write(dir.filePath(QStringLiteral("song.mp3")), QByteArray("ID3") + QByteArray(64, '\0'));
    PreviewApp app({dir.filePath(QStringLiteral("picture.png")), dir.filePath(QStringLiteral("notes.md")), dir.filePath(QStringLiteral("song.mp3"))},
                   {}, false);
    EXPECT_TRUE(app.canPrint(0));
    EXPECT_TRUE(app.canPrint(1));
    EXPECT_FALSE(app.canPrint(2)) << "a sound";
    EXPECT_FALSE(app.canPrint(7)) << "no such file";
    EXPECT_FALSE(app.printFile(2));
    const QByteArray dev = qgetenv("GRASSFIELD_DEV");
    const QByteArray session = qgetenv("GRASSFIELD_SESSION");
    qputenv("GRASSFIELD_DEV", "1");
    qunsetenv("GRASSFIELD_SESSION");
    QStringList failed;
    QObject::connect(&app, &PreviewApp::printFailed, &app, [&failed](const QString &name) { failed.append(name); });
    EXPECT_TRUE(app.printFile(0));
    EXPECT_TRUE(waitFor([&] { return failed.size() == 1; })) << "made into a PDF, then refused by the dev guard";
    EXPECT_EQ(failed.value(0), QStringLiteral("picture.png"));
    EXPECT_TRUE(app.printFile(1));
    EXPECT_TRUE(waitFor([&] { return failed.size() == 2; })) << "a Markdown document too";
    if (dev.isNull())
        qunsetenv("GRASSFIELD_DEV");
    else
        qputenv("GRASSFIELD_DEV", dev);
    if (!session.isNull())
        qputenv("GRASSFIELD_SESSION", session);
}

// A Glance that Files opened (ADR-0084): Files' items take the place of the folder, one it has already shows at once, and only
// where the Glance's own arrows went is said back.
TEST(PreviewApp, GoesThroughTheItemsFilesGives)
{
    ensureApp();
    QTemporaryDir dir;
    QStringList paths;
    for (const char *name : {"a.txt", "b.txt", "c.txt", "d.txt"}) {
        paths << dir.filePath(QString::fromLatin1(name));
        write(paths.constLast(), name);
    }
    PreviewApp app({paths[1]}, {}, true, 0, true);
    int lists = 0;
    QList<int> asked;
    QStringList looked;
    QObject::connect(&app, &PreviewApp::filesChanged, &app, [&] { ++lists; });
    QObject::connect(&app, &PreviewApp::asked, &app, [&](int index) { asked << index; });
    QObject::connect(&app, &PreviewApp::looked, &app, [&](const QString &path) { looked << path; });
    app.setItems(paths, paths[1], true);
    EXPECT_EQ(lists, 0) << "the kinds are read on a worker";
    ASSERT_TRUE(waitFor([&] { return lists == 1; }));
    EXPECT_EQ(app.files().size(), 4);
    EXPECT_EQ(app.startIndex(), 1);
    EXPECT_FALSE(app.files().at(2).toMap().value(QStringLiteral("icon")).toString().isEmpty());
    app.look(1);
    EXPECT_TRUE(looked.isEmpty()) << "what Files asked for is not said back to it";
    app.look(2);
    EXPECT_EQ(looked, QStringList{paths[2]});
    // What is around it changes: it stays.
    app.setItems({paths[2], paths[3]}, QString(), true);
    ASSERT_TRUE(waitFor([&] { return lists == 2; }));
    EXPECT_EQ(app.startIndex(), 0);
    EXPECT_EQ(app.pathAt(app.startIndex()), paths[2]);
    // An item asked for, then only what is around: the item is not lost.
    app.setItems(paths, paths[0], false);
    app.setItems({paths[0], paths[1]}, QString(), false);
    ASSERT_TRUE(waitFor([&] { return lists == 3; }));
    EXPECT_EQ(app.pathAt(app.startIndex()), paths[0]);
    EXPECT_FALSE(app.browsing());
    asked.clear();
    app.setItems({paths[0], paths[1]}, paths[1], false);
    EXPECT_EQ(asked, QList<int>{1}) << "at once: it has it";
    EXPECT_EQ(looked.size(), 1);
    // A list without what is shown says nothing of it.
    app.setItems({paths[3]}, QString(), true);
    waitFor([] { return false; }, 100);
    EXPECT_EQ(app.files().size(), 2);
}

// Items that are not on this computer (ADR-0084): each is known by its key and has its card; the one whose content could show is asked for, and
// its copy takes its place.
TEST(PreviewApp, AnItemOfAnotherPlaceComesWhenItIsAskedFor)
{
    namespace wire = grassfield::apps::glancewire;
    ensureApp();
    QTemporaryDir dir;
    const QString here = dir.filePath(QStringLiteral("here.txt"));
    const QString copy = dir.filePath(QStringLiteral("note.txt"));
    write(here, "here");
    write(copy, "from afar");
    const auto item = [](int n, const QString &name, const QString &type, qint64 size) {
        wire::Away away;
        away.key = QStringLiteral("away:%1").arg(n);
        away.name = name;
        away.mimeType = type;
        away.size = size;
        away.folder = type.isEmpty();
        away.changed = QStringLiteral("Yesterday");
        return away;
    };
    wire::Away note = item(1, QStringLiteral("note.txt"), QStringLiteral("text/plain"), 9);
    wire::Away trip = item(2, QStringLiteral("Trip"), {}, -1);
    const wire::Away program = item(3, QStringLiteral("tool"), QStringLiteral("application/x-executable"), 10);
    const wire::Away log = item(4, QStringLiteral("long.log"), QStringLiteral("text/x-log"), preview::kMaxTextBytes + 1);
    PreviewApp app({note.key}, {}, true, 0, true, nullptr, {note});
    QList<QPair<QString, QString>> asks;
    QList<int> told;
    int lists = 0;
    int arrived = 0;
    QObject::connect(&app, &PreviewApp::asks, &app, [&](const QString &path, const QString &what) { asks.append({path, what}); });
    QObject::connect(&app, &PreviewApp::awayChanged, &app, [&](int index) { told << index; });
    QObject::connect(&app, &PreviewApp::filesChanged, &app, [&] { ++lists; });
    QObject::connect(&app, &PreviewApp::firstArrived, &app, [&] { ++arrived; });

    QVariantMap first = app.inspectFirst();
    EXPECT_EQ(first.value(QStringLiteral("kind")).toString(), QStringLiteral("text")) << "the window has the size of what will show";
    EXPECT_TRUE(first.value(QStringLiteral("ok")).toBool());
    app.setAway({note, trip, program, log});
    app.setItems({here, note.key, trip.key, program.key, log.key}, note.key, true);
    ASSERT_TRUE(waitFor([&] { return lists == 1; }));
    EXPECT_EQ(app.startIndex(), 1);
    EXPECT_EQ(arrived, 0);
    EXPECT_EQ(app.files().at(2).toMap().value(QStringLiteral("kind")).toString(), QStringLiteral("folder"));
    EXPECT_EQ(app.files().at(1).toMap().value(QStringLiteral("name")).toString(), QStringLiteral("note.txt"));

    QVariantMap card = app.inspect(1);
    EXPECT_FALSE(card.value(QStringLiteral("ok")).toBool());
    EXPECT_TRUE(card.value(QStringLiteral("wanted")).toBool());
    EXPECT_EQ(card.value(QStringLiteral("changed")).toString(), QStringLiteral("Yesterday"));
    EXPECT_FALSE(card.value(QStringLiteral("weight")).toString().isEmpty());
    EXPECT_FALSE(card.contains(QStringLiteral("error")));
    EXPECT_TRUE(app.inspect(2).value(QStringLiteral("wanted")).toBool());
    for (const int no : {3, 4}) {
        EXPECT_FALSE(app.inspect(no).value(QStringLiteral("wanted")).toBool()) << "nothing is got that would not show: " << no;
        EXPECT_FALSE(app.inspect(no).value(QStringLiteral("error")).toString().isEmpty());
    }
    told.clear();
    app.fetch(1);
    app.fetch(0);
    EXPECT_EQ(asks, (QList<QPair<QString, QString>>{{note.key, QStringLiteral("get")}})) << "a file of this computer is not asked for";

    note.coming = true;
    note.progress = 0.5;
    trip.count = 12;
    trip.first = {{QStringLiteral("a.png"), QStringLiteral("image/png"), false}};
    app.setAway({note, trip});
    EXPECT_EQ(told, (QList<int>{1, 2}));
    card = app.inspect(1);
    EXPECT_TRUE(card.value(QStringLiteral("coming")).toBool());
    EXPECT_FALSE(card.value(QStringLiteral("wanted")).toBool());
    EXPECT_DOUBLE_EQ(card.value(QStringLiteral("progress")).toDouble(), 0.5);
    EXPECT_EQ(app.inspect(2).value(QStringLiteral("items")).toInt(), 12);
    EXPECT_EQ(app.inspect(2).value(QStringLiteral("first")).toList().size(), 1);

    // It is there: its copy shows in its place, and the list goes on. A list on its way with its key is one with its copy.
    app.setItems({note.key, here}, QString(), true);
    note.coming = false;
    note.path = copy;
    app.setAway({note});
    EXPECT_EQ(arrived, 1);
    EXPECT_EQ(app.pathAt(app.startIndex()), copy);
    EXPECT_EQ(app.inspect(app.startIndex()).value(QStringLiteral("text")).toString(), QStringLiteral("from afar"));
    EXPECT_EQ(app.inspectFirst().value(QStringLiteral("name")).toString(), QStringLiteral("note.txt"));
    ASSERT_TRUE(waitFor([&] { return app.files().size() == 2; }));
    EXPECT_EQ(app.pathAt(0), copy);

    // Its button opens the item, not the copy.
    asks.clear();
    EXPECT_TRUE(app.openItem(0, QStringLiteral("open")));
    EXPECT_EQ(asks, (QList<QPair<QString, QString>>{{copy, QStringLiteral("open")}}));
    // The copy goes, for another: its card is back.
    note.path.clear();
    app.setAway({note});
    EXPECT_EQ(app.pathAt(0), note.key);
    EXPECT_TRUE(app.inspect(0).value(QStringLiteral("wanted")).toBool());
}
