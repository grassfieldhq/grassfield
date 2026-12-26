// Convert Images… of a selection through FilesApp (ConvertJob; R-6.14.6): the new pictures beside the originals, no name ever
// taken, a picture that can't be read named and the others made, Stop, and one undo step. The converter child is this binary.
#include "convertjob.h"
#include "filesapp.h"
#include "imageconvert.h"

#include <gtest/gtest.h>

#include <KIO/FileUndoManager>

#include <QCoreApplication>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QImage>
#include <QTemporaryDir>
#include <QThread>

#include <sys/stat.h>
#include <unistd.h>

namespace
{
const int convertChildHook = [] {
    QFile cmdline(QStringLiteral("/proc/self/cmdline"));
    if (!cmdline.open(QIODevice::ReadOnly))
        return 0;
    QList<QByteArray> parts = cmdline.readAll().split('\0');
    if (!parts.isEmpty() && parts.last().isEmpty())
        parts.removeLast();
    std::vector<char *> argv;
    for (QByteArray &a : parts)
        argv.push_back(a.data());
    argv.push_back(nullptr);
    if (!ImageConvert::isConvertChildInvocation(int(parts.size()), argv.data()))
        return 0;
    ::_exit(ImageConvert::convertChildMain(int(parts.size()), argv.data()));
}();

class ConvertImages : public ::testing::Test
{
protected:
    void SetUp() override
    {
        ASSERT_TRUE(m_dir.isValid());
        QObject::connect(&m_app, &FilesApp::operationFailed, &m_app, [this](const QString &message) { m_told << message; });
    }
    void TearDown() override { ImageConvert::setChildForTests({}, 0); }
    QString d(const char *name) const { return m_dir.filePath(QString::fromUtf8(name)); }
    QUrl url(const char *name) const { return QUrl::fromLocalFile(d(name)); }
    void picture(const char *name, int side = 40)
    {
        QImage image(side, side / 2, QImage::Format_RGB32);
        image.fill(Qt::darkGreen);
        ASSERT_TRUE(image.save(d(name)));
    }
    QByteArray bytes(const char *name) const
    {
        QFile f(d(name));
        return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray();
    }
    QStringList names() const { return QDir(m_dir.path()).entryList(QDir::Files | QDir::Hidden, QDir::Name); }
    template<typename Until>
    bool wait(Until until, int ms = 20000)
    {
        QElapsedTimer clock;
        clock.start();
        while (!until() && clock.elapsed() < ms) {
            QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
            QThread::msleep(5);
        }
        return until();
    }
    // The conversion runs and ends (its row leaves the Copy window's list).
    void convert(const QList<QUrl> &urls, const QVariantMap &options)
    {
        m_app.convertImages(urls, options, nullptr);
        ended();
    }
    void ended() { ASSERT_TRUE(wait([this] { return m_app.activity().isEmpty(); })); }

    QTemporaryDir m_dir;
    FilesApp m_app{QList<QUrl>{}};
    QStringList m_told;
    const QVariantMap m_png{{QStringLiteral("format"), 0}};
    const QVariantMap m_half{{QStringLiteral("format"), 1}, {QStringLiteral("resize"), 1}, {QStringLiteral("amount"), 50}};
};
} // namespace

TEST_F(ConvertImages, OffersPicturesOnThisComputerOnly)
{
    EXPECT_TRUE(m_app.convertibleImages({url("a.jpg"), url("B.PNG"), url("c.webp")}));
    EXPECT_FALSE(m_app.convertibleImages({url("a.jpg"), url("notes.txt")}));
    EXPECT_FALSE(m_app.convertibleImages({QUrl(QStringLiteral("smb://server/a.jpg"))}));
    EXPECT_FALSE(m_app.convertibleImages({url("drawing.svg")}));
    EXPECT_FALSE(m_app.convertibleImages({}));
}

TEST_F(ConvertImages, KeepsTheOriginalsAndTakesNoName)
{
    picture("a.jpg");
    picture("b.jpg");
    ASSERT_EQ(::chmod(QFile::encodeName(d("a.jpg")).constData(), 0600), 0);
    QFile taken(d("b.png"));
    ASSERT_TRUE(taken.open(QIODevice::WriteOnly));
    taken.write("the user's own");
    taken.close();
    const QByteArray original = bytes("a.jpg");
    convert({url("a.jpg"), url("b.jpg")}, m_png);
    EXPECT_TRUE(m_told.isEmpty()) << m_told.join(QLatin1Char(' ')).toStdString();
    EXPECT_EQ(names(), (QStringList{QStringLiteral("a.jpg"), QStringLiteral("a.png"), QStringLiteral("b 2.png"), QStringLiteral("b.jpg"), QStringLiteral("b.png")}))
        << "nothing hidden left either";
    EXPECT_EQ(bytes("a.jpg"), original);
    EXPECT_EQ(bytes("b.png"), QByteArray("the user's own"));
    EXPECT_EQ(QImage(d("a.png"), "PNG").size(), QSize(40, 20));
    struct stat st {};
    ASSERT_EQ(::stat(QFile::encodeName(d("a.png")).constData(), &st), 0);
    EXPECT_EQ(st.st_mode & 0777, 0600u) << "a private picture stays private";

    // To its own format: beside it, under the next name.
    convert({url("a.jpg")}, m_half);
    EXPECT_EQ(QImage(d("a 2.jpg")).size(), QSize(20, 10));
    EXPECT_EQ(bytes("a.jpg"), original);
}

TEST_F(ConvertImages, OneUndoStepThatKeepsWhatWasChanged)
{
    picture("a.jpg");
    picture("b.jpg");
    picture("c.jpg");
    convert({url("a.jpg"), url("b.jpg"), url("c.jpg")}, m_png);
    ASSERT_TRUE(QFile::exists(d("c.png")));
    ASSERT_TRUE(m_app.canUndo());
    EXPECT_TRUE(m_app.undoText().contains(QStringLiteral("Convert 3 Images"))) << m_app.undoText().toStdString();
    m_app.undo();
    EXPECT_EQ(names(), (QStringList{QStringLiteral("a.jpg"), QStringLiteral("b.jpg"), QStringLiteral("c.jpg")}));
    // Redo makes them again.
    ASSERT_TRUE(m_app.canRedo());
    m_app.redo();
    ended();
    EXPECT_TRUE(QFile::exists(d("a.png")) && QFile::exists(d("b.png")) && QFile::exists(d("c.png")));
    EXPECT_FALSE(m_app.canRedo());
    // One was drawn on since: Undo keeps it and says so.
    QFile edited(d("b.png"));
    ASSERT_TRUE(edited.open(QIODevice::Append));
    edited.write("edited");
    edited.close();
    m_app.undo();
    EXPECT_EQ(names(), (QStringList{QStringLiteral("a.jpg"), QStringLiteral("b.jpg"), QStringLiteral("b.png"), QStringLiteral("c.jpg")}));
    ASSERT_EQ(m_told.size(), 1);
    EXPECT_TRUE(m_told.first().contains(QStringLiteral("Undo kept “b.png”"))) << m_told.first().toStdString();
}

// The original deleted since: the new image is the only one left, and Undo never takes it.
TEST_F(ConvertImages, UndoKeepsAnImageWhoseOriginalIsGone)
{
    picture("a.jpg");
    picture("b.jpg");
    convert({url("a.jpg"), url("b.jpg")}, m_png);
    ASSERT_TRUE(QFile::exists(d("a.png")) && QFile::exists(d("b.png")));
    ASSERT_TRUE(QFile::remove(d("a.jpg")));
    m_app.undo();
    EXPECT_EQ(names(), (QStringList{QStringLiteral("a.png"), QStringLiteral("b.jpg")}));
    ASSERT_EQ(m_told.size(), 1);
    EXPECT_TRUE(m_told.first().contains(QStringLiteral("Undo kept “a.png”"))) << m_told.first().toStdString();
}

TEST_F(ConvertImages, APictureThatCantBeReadIsNamedAndTheOthersAreMade)
{
    picture("a.jpg");
    QFile text(d("b.jpg"));
    ASSERT_TRUE(text.open(QIODevice::WriteOnly));
    text.write("not a picture");
    text.close();
    ASSERT_EQ(::mkfifo(QFile::encodeName(d("c.jpg")).constData(), 0600), 0);
    convert({url("b.jpg"), url("a.jpg")}, m_png);
    EXPECT_TRUE(QFile::exists(d("a.png")));
    ASSERT_EQ(m_told.size(), 1);
    EXPECT_TRUE(m_told.first().contains(QStringLiteral("“b.jpg” couldn’t be converted"))) << m_told.first().toStdString();
    m_told.clear();
    convert({url("b.jpg"), url("c.jpg")}, m_png);
    ASSERT_EQ(m_told.size(), 1) << "a FIFO is never opened";
    EXPECT_TRUE(m_told.first().contains(QStringLiteral("2 images"))) << m_told.first().toStdString();
    EXPECT_FALSE(names().join(QLatin1Char(' ')).contains(QStringLiteral("grassfield"))) << "no hidden file left";
}

TEST_F(ConvertImages, StopKeepsWhatWasMade)
{
    picture("a.jpg");
    picture("b.jpg");
    // The first is made, the second would take a minute.
    const QString mark = d("first");
    ImageConvert::setChildForTests({QStringLiteral("/bin/sh"), QStringLiteral("-c"),
                                    QStringLiteral("if [ -e '%1' ]; then exec sleep 60; fi; touch '%1'; echo one").arg(mark), QStringLiteral("sh")}, 0);
    m_app.setProgressDelayForTests(1);
    m_app.convertImages({url("a.jpg"), url("b.jpg")}, m_png, nullptr);
    ASSERT_TRUE(wait([this] { return QFile::exists(d("a.png")) && !m_app.jobs().isEmpty(); }));
    const QVariantMap row = m_app.jobs().first().toMap();
    EXPECT_TRUE(row.value(QStringLiteral("title")).toString().contains(QStringLiteral("Converting 2 images")));
    m_app.cancelJob(row.value(QStringLiteral("id")).toInt());
    ended();
    EXPECT_TRUE(m_told.isEmpty()) << "a Stop is no failure";
    ASSERT_TRUE(wait([this] { return names().size() == 4; })) << names().join(QLatin1Char(' ')).toStdString();
    EXPECT_FALSE(QFile::exists(d("b.png")));
    m_app.undo();
    EXPECT_FALSE(QFile::exists(d("a.png"))) << "what was made is one undo step";
}
