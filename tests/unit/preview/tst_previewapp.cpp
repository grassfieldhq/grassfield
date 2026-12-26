// Grassfield Preview's backend off the window's thread (2026-11 audit, round 2): a file is inspected on a worker (P4) and a
// huge vector picture refused before it is parsed, a long text comes in pieces (P7), the sidebar's snippets are read on a
// worker, and the two recognitions of an image share one decode and run at the lowest priority with one OpenMP thread (P5).
#include "previewapp.h"
#include "previewlogic.h"

#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusVirtualObject>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QFileInfo>
#include <QClipboard>
#include <QGuiApplication>
#include <QImage>
#include <QImageReader>
#include <QMimeData>
#include <QTemporaryDir>
#include <QWindow>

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

// ---- what is done with the file shown (audit of 2026-12-26, A5-46, A5-47, A5-50, A7-05, A7-06, A11-48, S2-09)

namespace {

// A picture with one red corner, so that a turn and a crop are seen.
QString picture(const QTemporaryDir &dir, const QString &name, const QSize &size = QSize(40, 30))
{
    QImage image(size, QImage::Format_RGB32);
    image.fill(Qt::white);
    for (int y = 0; y < size.height() / 3; ++y)
        for (int x = 0; x < size.width() / 4; ++x)
            image.setPixelColor(x, y, Qt::red);
    const QString path = dir.filePath(name);
    EXPECT_TRUE(image.save(path, nullptr, 100));
    return path;
}

QImage shown(const QString &path)
{
    QImageReader reader(path);
    reader.setAutoTransform(true);
    return reader.read();
}

bool reddish(const QColor &c)
{
    return c.red() > 200 && c.green() < 80;
}

} // namespace

TEST(PreviewApp, SaysOneWeightAndWhyThereIsNothing)
{
    ensureApp();
    QTemporaryDir dir;
    write(dir.filePath(QStringLiteral("a.txt")), QByteArray(3600 * 1000, 'x') + "\n");
    write(dir.filePath(QStringLiteral("empty.txt")), "");
    PreviewApp app({dir.filePath(QStringLiteral("a.txt")), dir.filePath(QStringLiteral("empty.txt")), dir.filePath(QStringLiteral("gone.txt"))}, {}, false);
    const QVariantMap info = app.inspect(0);
    EXPECT_EQ(info.value(QStringLiteral("size")).toString(), QStringLiteral("3.6 MB")) << "as Files writes it: units of 1000";
    // A long text shows its beginning, and says so; it is not printed as if it were whole.
    EXPECT_TRUE(info.value(QStringLiteral("ok")).toBool());
    EXPECT_LE(info.value(QStringLiteral("text")).toString().size(), preview::kMaxTextBytes);
    EXPECT_TRUE(info.value(QStringLiteral("note")).toString().contains(QStringLiteral("3.6 MB")));
    EXPECT_FALSE(app.canPrint(0));
    EXPECT_EQ(app.inspect(1).value(QStringLiteral("error")).toString(), QStringLiteral("This file is empty."));
    EXPECT_TRUE(app.inspect(2).value(QStringLiteral("error")).toString().contains(QStringLiteral("can’t be found")));
    PreviewApp none({}, {QStringLiteral("not a regular file: /x/absent.pdf")}, false);
    none.setRefusal(QStringLiteral("missing"), QStringLiteral("absent.pdf"));
    EXPECT_EQ(none.refusal().value(QStringLiteral("title")).toString(), QStringLiteral("absent.pdf"));
    EXPECT_FALSE(none.refusal().value(QStringLiteral("text")).toString().contains(QStringLiteral("regular file")));
}

TEST(PreviewApp, ALargeJpegShowsAndACutOneIsSaid)
{
    ensureApp();
    QTemporaryDir dir;
    QImage wide(preview::kMaxImageSide + 200, 40, QImage::Format_Grayscale8);
    wide.fill(120);
    ASSERT_TRUE(wide.save(dir.filePath(QStringLiteral("wide.jpg"))));
    const QString whole = picture(dir, QStringLiteral("cut.jpg"), QSize(400, 300));
    QFile file(whole);
    ASSERT_TRUE(file.open(QIODevice::ReadWrite));
    ASSERT_TRUE(file.resize(file.size() - 400));
    file.close();
    PreviewApp app({dir.filePath(QStringLiteral("wide.jpg")), whole}, {}, false);
    const QVariantMap info = app.inspect(0);
    EXPECT_TRUE(info.value(QStringLiteral("ok")).toBool()) << qPrintable(info.value(QStringLiteral("error")).toString());
    EXPECT_EQ(info.value(QStringLiteral("width")).toInt(), wide.width()) << "its true size is said";
    EXPECT_TRUE(info.value(QStringLiteral("reduced")).toBool());
    PreviewImageProvider provider(&app);
    const QImage read = provider.requestImage(QStringLiteral("0/%1").arg(app.tokenFor(app.pathAt(0))), nullptr, QSize());
    EXPECT_EQ(read.width(), wide.width() / 2);
    EXPECT_TRUE(app.inspect(1).value(QStringLiteral("note")).toString().contains(QStringLiteral("damaged")));
}

// The Trash takes the file, the list goes on without it.
TEST(PreviewApp, TheTrashTakesTheFileShown)
{
    ensureApp();
    QTemporaryDir dir;
    const QByteArray data = qgetenv("XDG_DATA_HOME"), dev = qgetenv("GRASSFIELD_DEV");
    qputenv("XDG_DATA_HOME", dir.filePath(QStringLiteral("data")).toUtf8());
    qunsetenv("GRASSFIELD_DEV");
    ASSERT_TRUE(QDir(dir.path()).mkdir(QStringLiteral("data")));
    const QString a = picture(dir, QStringLiteral("a.png")), b = picture(dir, QStringLiteral("b.png"));
    PreviewApp app({a, b}, {}, false);
    int changes = 0;
    QObject::connect(&app, &PreviewApp::filesChanged, [&changes] { ++changes; });
    EXPECT_TRUE(app.trashFile(0));
    EXPECT_FALSE(QFileInfo::exists(a));
    EXPECT_EQ(changes, 1);
    EXPECT_EQ(app.files().size(), 1);
    EXPECT_EQ(app.pathAt(0), b);
    EXPECT_EQ(QDir(dir.filePath(QStringLiteral("data/Trash/files"))).entryList(QDir::Files), QStringList{QStringLiteral("a.png")});
    // In a development session the person's own Trash is left alone (ADR-0019).
    qputenv("GRASSFIELD_DEV", "1");
    EXPECT_FALSE(app.trashFile(0));
    EXPECT_TRUE(QFileInfo::exists(b));
    dev.isNull() ? qunsetenv("GRASSFIELD_DEV") : qputenv("GRASSFIELD_DEV", dev);
    data.isNull() ? qunsetenv("XDG_DATA_HOME") : qputenv("XDG_DATA_HOME", data);
}

// A turn is written, as in Files; what cannot be turned without a loss is not touched.
TEST(PreviewApp, ATurnIsWrittenWhereNothingIsLost)
{
    ensureApp();
    QTemporaryDir dir;
    const QString jpeg = picture(dir, QStringLiteral("a.jpg")), png = picture(dir, QStringLiteral("b.png"));
    write(dir.filePath(QStringLiteral("c.svg")), "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"4\" height=\"4\"/>");
    PreviewApp app({jpeg, png, dir.filePath(QStringLiteral("c.svg"))}, {}, false);
    QStringList turned;
    QObject::connect(&app, &PreviewApp::rotated, [&turned](const QString &path, const QString &error) { turned << QFileInfo(path).fileName() + error; });
    EXPECT_TRUE(app.canRotateFile(0) && app.canRotateFile(1));
    EXPECT_FALSE(app.canRotateFile(2));
    app.rotateFile(0, true);
    app.rotateFile(1, true);
    app.rotateFile(1, true);
    ASSERT_TRUE(waitFor([&] { return turned.size() == 3; }));
    EXPECT_EQ(turned, (QStringList{QStringLiteral("a.jpg"), QStringLiteral("b.png"), QStringLiteral("b.png")}));
    EXPECT_EQ(shown(jpeg).size(), QSize(30, 40));
    EXPECT_TRUE(reddish(shown(jpeg).pixelColor(27, 3))) << "the red corner went to the right";
    EXPECT_TRUE(reddish(shown(png).pixelColor(37, 27)));
}

// A crop, another size, another format: always another file, and the picture itself is as it was, byte for byte.
TEST(PreviewApp, ACopyIsSavedBesideThePicture)
{
    ensureApp();
    QTemporaryDir dir;
    const QString path = picture(dir, QStringLiteral("photo.png"), QSize(400, 300));
    write(dir.filePath(QStringLiteral("photo 2.jpg")), "something else");
    QFile original(path);
    ASSERT_TRUE(original.open(QIODevice::ReadOnly));
    const QByteArray before = original.readAll();
    PreviewApp app({path}, {}, false);
    QStringList names;
    int at = -1, failures = 0;
    QObject::connect(&app, &PreviewApp::saved, [&](const QString &name, int index) {
        names << name;
        at = index;
    });
    QObject::connect(&app, &PreviewApp::actionFailed, [&failures](const QString &what, const QString &) { failures += what == QLatin1String("save"); });
    ASSERT_TRUE(app.imageFormats().contains(QStringLiteral("jpeg")) && app.imageFormats().contains(QStringLiteral("png")));
    app.saveCopy(0, {{QStringLiteral("x"), 0}, {QStringLiteral("y"), 0}, {QStringLiteral("w"), 100}, {QStringLiteral("h"), 100},
                     {QStringLiteral("width"), 50}, {QStringLiteral("format"), QStringLiteral("jpeg")}, {QStringLiteral("turns"), 0}});
    ASSERT_TRUE(waitFor([&] { return names.size() == 1; }));
    EXPECT_EQ(names.first(), QStringLiteral("photo 3.jpg")) << "a name that is taken is never written over";
    EXPECT_EQ(shown(dir.filePath(names.first())).size(), QSize(50, 50));
    EXPECT_TRUE(reddish(shown(dir.filePath(names.first())).pixelColor(10, 10)));
    EXPECT_EQ(at, 1);
    EXPECT_EQ(app.pathAt(1), dir.filePath(names.first())) << "it follows the picture in the list";
    original.seek(0);
    EXPECT_EQ(original.readAll(), before);
    // A folder that takes nothing: said, and nothing is left behind.
    const QStringList held = QDir(dir.path()).entryList(QDir::Files | QDir::Hidden);
    ASSERT_TRUE(QFile::setPermissions(dir.path(), QFileDevice::ReadOwner | QFileDevice::ExeOwner));
    if (!QFileInfo(dir.path()).isWritable()) {
        app.saveCopy(0, {{QStringLiteral("format"), QStringLiteral("png")}});
        EXPECT_TRUE(waitFor([&] { return failures == 1; }));
    }
    QFile::setPermissions(dir.path(), QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner);
    EXPECT_EQ(QDir(dir.path()).entryList(QDir::Files | QDir::Hidden), held);
}

TEST(PreviewApp, CopyHasThePictureAndTheFile)
{
    ensureApp();
    QTemporaryDir dir;
    const QString path = picture(dir, QStringLiteral("a.png"));
    PreviewApp app({path}, {}, false);
    bool copied = false;
    QObject::connect(&app, &PreviewApp::copied, [&copied] { copied = true; });
    app.copyImage(0, 1);
    ASSERT_TRUE(waitFor([&] { return copied; }));
    const QMimeData *data = QGuiApplication::clipboard()->mimeData();
    ASSERT_NE(data, nullptr);
    EXPECT_EQ(qvariant_cast<QImage>(data->imageData()).size(), QSize(30, 40)) << "as it is turned on the screen";
    EXPECT_EQ(data->urls(), QList<QUrl>{QUrl::fromLocalFile(path)});
}

namespace {
// The session's org.freedesktop.ScreenSaver (the menu bridge's), its cookies counted.
class FakeSaver : public QDBusVirtualObject
{
public:
    QSet<quint32> held;
    quint32 last = 0;
    QString introspect(const QString &) const override { return {}; }
    bool handleMessage(const QDBusMessage &m, const QDBusConnection &bus) override
    {
        if (m.member() == QLatin1String("Inhibit")) {
            held.insert(++last);
            bus.send(m.createReply(last));
            return true;
        }
        if (m.member() == QLatin1String("UnInhibit")) {
            held.remove(m.arguments().value(0).toUInt());
            bus.send(m.createReply());
            return true;
        }
        return false;
    }
};
} // namespace

// A slideshow and a film keep the displays on, and let go in every case: stopped, the window hidden or minimized, the window gone.
TEST(PreviewApp, KeepsTheDisplaysOnWhileItPlaysOnScreen)
{
    ensureApp();
    QDBusConnection service = QDBusConnection::connectToBus(QDBusConnection::SessionBus, QStringLiteral("saver"));
    if (!service.isConnected())
        GTEST_SKIP() << "no session bus";
    FakeSaver saver;
    ASSERT_TRUE(service.registerVirtualObject(QStringLiteral("/org/freedesktop/ScreenSaver"), &saver));
    ASSERT_TRUE(service.registerService(QStringLiteral("org.freedesktop.ScreenSaver")));
    {
        PreviewApp app({}, {}, false);
        auto window = std::make_unique<QWindow>();
        window->resize(100, 100);
        window->show();
        ASSERT_TRUE(waitFor([&] { return window->isExposed(); }));
        app.keepAwake(window.get(), true);
        EXPECT_TRUE(waitFor([&] { return saver.held.size() == 1; }));
        app.keepAwake(window.get(), false);
        EXPECT_TRUE(waitFor([&] { return saver.held.isEmpty(); })) << "paused";
        app.keepAwake(window.get(), true);
        app.keepAwake(window.get(), false);
        app.keepAwake(window.get(), true); // while the first answer is on its way
        EXPECT_TRUE(waitFor([&] { return saver.held.size() == 1; }));
        window->hide();
        EXPECT_TRUE(waitFor([&] { return saver.held.isEmpty(); })) << "nobody looks at it";
        window->show();
        EXPECT_TRUE(waitFor([&] { return saver.held.size() == 1; }));
        window->showMinimized();
        EXPECT_TRUE(waitFor([&] { return saver.held.isEmpty(); }));
        window->showNormal();
        EXPECT_TRUE(waitFor([&] { return saver.held.size() == 1; }));
        window.reset();
        EXPECT_TRUE(waitFor([&] { return saver.held.isEmpty(); })) << "the window is gone";
    }
    service.unregisterService(QStringLiteral("org.freedesktop.ScreenSaver"));
    QDBusConnection::disconnectFromBus(QStringLiteral("saver"));
}
