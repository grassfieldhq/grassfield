// The copies a Glance looks at (apps/files/src/glancecopies.h, R-6.13.5, ADR-0084): items that are not files of this computer's disks have a key, the one
// shown is copied and the copies go with the Glance. A real archive stands for the other place; part of files-kio-tests (main, tst_kiodialogs.cpp).
#include "archivefolder.h"
#include "filelogic.h"
#include "filesapp.h"
#include "foldermodel.h"
#include "glancecopies.h"
#include "localcopy.h"

#include <QCoreApplication>
#include <QDeadlineTimer>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QProcess>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QThread>

#include <gtest/gtest.h>

#include <algorithm>
#include <functional>

using grassfield::apps::glancewire::Away;

namespace
{
bool waitFor(const std::function<bool()> &done, int ms = 20000)
{
    QDeadlineTimer deadline(ms);
    while (!done() && !deadline.hasExpired()) {
        QCoreApplication::processEvents(QEventLoop::AllEvents, 50);
        QThread::msleep(5);
    }
    return done();
}

int copiesHeld()
{
    return int(QDir(LocalCopy::root()).entryList(QDir::Dirs | QDir::NoDotAndDotDot).size());
}

class GlanceCopiesTest : public ::testing::Test
{
protected:
    void SetUp() override
    {
        ASSERT_TRUE(m_dir.isValid());
        if (QStandardPaths::findExecutable(QStringLiteral("bsdtar")).isEmpty())
            GTEST_SKIP() << "bsdtar is not installed";
        ASSERT_TRUE(QDir().mkpath(d("In/Trip/Photos/More")));
        for (int i = 1; i <= 12; ++i)
            write(QStringLiteral("In/Trip/%1.txt").arg(i), "text " + QByteArray::number(i));
        for (const char *name : {"10.jpg", "9.jpg", "b.pdf", "a.txt", ".hidden", "c", "d"})
            write(QStringLiteral("In/Trip/Photos/") + QLatin1String(name), "x");
        QProcess tar;
        tar.start(QStringLiteral("bsdtar"), {QStringLiteral("--format"), QStringLiteral("zip"), QStringLiteral("-cf"), d("a.zip"), QStringLiteral("-C"), d("In"), QStringLiteral("Trip")});
        ASSERT_TRUE(tar.waitForFinished() && tar.exitCode() == 0);
        QObject::connect(&m_copies, &GlanceCopies::changed, &m_copies, [this](const Away &item, const QString &was) {
            m_told.append(item);
            m_was.append(was);
        });
        m_before = copiesHeld();
    }
    void write(const QString &name, const QByteArray &data)
    {
        QFile f(d(name));
        ASSERT_TRUE(f.open(QIODevice::WriteOnly));
        f.write(data);
    }
    QString d(const QString &name) const { return m_dir.filePath(name); }
    QUrl inside(const QString &path) const
    {
        QUrl url = ArchiveFolder::urlOf(d("a.zip"));
        url.setPath(d("a.zip") + QLatin1Char('/') + path);
        return url;
    }
    static QVariantMap facts(const QUrl &url, qint64 size = 6)
    {
        return {{QStringLiteral("name"), url.fileName()}, {QStringLiteral("mimeType"), QStringLiteral("text/plain")}, {QStringLiteral("size"), size},
                {QStringLiteral("folder"), url.fileName() == QLatin1String("Photos")}};
    }
    // The list FolderModel gives, as the Glance gets it.
    QVariantMap place(const QList<QUrl> &urls, int current = 0, qint64 size = 6)
    {
        QVariantList known;
        for (const QUrl &url : urls)
            known.append(facts(url, size));
        return m_copies.placed({{QStringLiteral("urls"), QVariant::fromValue(urls)}, {QStringLiteral("places"), QVariant::fromValue(urls)},
                                {QStringLiteral("facts"), known}, {QStringLiteral("current"), current}, {QStringLiteral("several"), false}});
    }
    static QList<Away> away(const QVariantMap &list) { return list.value(QStringLiteral("away")).value<QList<Away>>(); }
    bool got(int most = 20000)
    {
        return waitFor([this] { return !m_told.isEmpty() && !m_told.constLast().coming; }, most);
    }

    QTemporaryDir m_dir{QDir(qEnvironmentVariableIsEmpty("GRASSFIELD_TEST_TMP") ? QDir::tempPath() : qEnvironmentVariable("GRASSFIELD_TEST_TMP")).filePath(QStringLiteral("glancecopies-XXXXXX"))};
    GlanceCopies m_copies;
    QList<Away> m_told;
    QStringList m_was;
    int m_before = 0;
};
} // namespace

TEST_F(GlanceCopiesTest, AnItemComesWhenTheGlanceAsks)
{
    const QUrl one = inside(QStringLiteral("Trip/1.txt"));
    const QUrl here = QUrl::fromLocalFile(d("a.zip"));
    QVariantMap list = place({here, one}, 1);
    ASSERT_EQ(away(list).size(), 1) << "a file of this computer has no key";
    EXPECT_EQ(list.value(QStringLiteral("places")).value<QList<QUrl>>(), (QList<QUrl>{here, QUrl(away(list)[0].key)}));
    EXPECT_EQ(away(list)[0].name, QStringLiteral("1.txt"));
    EXPECT_TRUE(m_told.isEmpty()) << "nothing is copied before it is asked for";
    m_copies.get(one);
    ASSERT_EQ(m_told.size(), 1);
    EXPECT_TRUE(m_told[0].coming);
    ASSERT_TRUE(got());
    const QString path = m_told.constLast().path;
    EXPECT_EQ(m_was.constLast(), away(list)[0].key);
    QFile copy(path);
    ASSERT_TRUE(copy.open(QIODevice::ReadOnly)) << m_told.constLast().why.toStdString();
    EXPECT_EQ(copy.readAll(), QByteArray("text 1"));
    // It is known by its copy from now on, and is not got twice.
    list = place({here, one}, 1);
    EXPECT_EQ(list.value(QStringLiteral("places")).value<QList<QUrl>>()[1], QUrl::fromLocalFile(path));
    const qsizetype told = m_told.size();
    m_copies.get(one);
    EXPECT_EQ(m_told.size(), told);
    m_copies.clear();
    EXPECT_FALSE(QFileInfo::exists(path)) << "the copies go with the Glance";
    EXPECT_EQ(copiesHeld(), m_before);
}

TEST_F(GlanceCopiesTest, TheOldestCopyGoesFirst)
{
    QList<QUrl> urls;
    for (int i = 1; i <= GlanceCopies::kHeld + 2; ++i)
        urls.append(inside(QStringLiteral("Trip/%1.txt").arg(i)));
    for (int i = 0; i < urls.size(); ++i) {
        place(urls, i);
        m_told.clear();
        m_copies.get(urls[i]);
        ASSERT_TRUE(got());
        ASSERT_TRUE(waitFor([&] { return copiesHeld() <= m_before + GlanceCopies::kHeld; }));
    }
    const QList<QUrl> places = place(urls).value(QStringLiteral("places")).value<QList<QUrl>>();
    EXPECT_EQ(places[0].scheme(), QStringLiteral("away"));
    EXPECT_EQ(places[1].scheme(), QStringLiteral("away"));
    EXPECT_TRUE(places[2].isLocalFile());
    // One that is opened elsewhere stays.
    m_copies.keep(urls[2]);
    m_copies.clear();
    EXPECT_TRUE(QFileInfo::exists(places[2].toLocalFile()));
    EXPECT_EQ(copiesHeld(), m_before + 1);
    QDir(QFileInfo(places[2].toLocalFile()).path()).removeRecursively();
}

TEST_F(GlanceCopiesTest, TheOneThatIsLeftStops)
{
    const QList<QUrl> urls{inside(QStringLiteral("Trip/1.txt")), inside(QStringLiteral("Trip/2.txt"))};
    place(urls, 0);
    m_copies.get(urls[0]);
    place(urls, 1);
    ASSERT_EQ(m_told.size(), 2);
    EXPECT_FALSE(m_told[1].coming);
    EXPECT_TRUE(m_told[1].why.isEmpty()) << "it can be asked for again";
    waitFor([] { return false; }, 300);
    EXPECT_EQ(m_told.size(), 2);
    EXPECT_EQ(copiesHeld(), m_before);
}

TEST_F(GlanceCopiesTest, NothingLargeComesByItself)
{
    const QUrl one = inside(QStringLiteral("Trip/1.txt"));
    place({one}, 0, GlanceCopies::kMost + 1);
    m_copies.get(one);
    ASSERT_EQ(m_told.size(), 1);
    EXPECT_FALSE(m_told[0].coming);
    EXPECT_TRUE(m_told[0].why.contains(FileLogic::formatSize(GlanceCopies::kMost))) << m_told[0].why.toStdString();
    // One that says it is small, and is not.
    LocalCopy copy(inside(QStringLiteral("Trip/2.txt")));
    copy.setAutoDelete(false);
    copy.setMost(3, QStringLiteral("too much"));
    bool ended = false;
    QObject::connect(&copy, &KJob::result, &copy, [&] { ended = true; });
    copy.start();
    ASSERT_TRUE(waitFor([&] { return ended; }));
    EXPECT_EQ(copy.errorText(), QStringLiteral("too much"));
    EXPECT_EQ(copiesHeld(), m_before);
}

TEST_F(GlanceCopiesTest, AFolderSaysWhatItHolds)
{
    const QUrl folder = inside(QStringLiteral("Trip/Photos"));
    place({folder});
    m_copies.get(folder);
    ASSERT_TRUE(got());
    const Away item = m_told.constLast();
    EXPECT_EQ(item.count, 7) << "hidden items are not counted";
    QStringList first;
    for (const Away::Inside &one : item.first)
        first << one.name;
    EXPECT_EQ(first, (QStringList{QStringLiteral("More"), QStringLiteral("9.jpg"), QStringLiteral("10.jpg"), QStringLiteral("a.txt"), QStringLiteral("b.pdf")}));
    EXPECT_TRUE(item.first[0].folder);
    EXPECT_EQ(item.first[1].mimeType, QStringLiteral("image/jpeg"));
    EXPECT_EQ(copiesHeld(), m_before);
}

TEST_F(GlanceCopiesTest, OneThatWasWrittenAgainIsGotAgain)
{
    const QUrl one = inside(QStringLiteral("Trip/1.txt"));
    place({one});
    m_copies.get(one);
    ASSERT_TRUE(got());
    const QString path = m_told.constLast().path;
    const QVariantMap list = place({one}, 0, 7);
    EXPECT_EQ(away(list)[0].place(), away(list)[0].key);
    EXPECT_FALSE(QFileInfo::exists(path));
}

TEST_F(GlanceCopiesTest, OneThatCantBeReadSaysWhy)
{
    const QUrl none = inside(QStringLiteral("Trip/none.txt"));
    place({none});
    m_copies.get(none);
    ASSERT_TRUE(got());
    EXPECT_FALSE(m_told.constLast().why.isEmpty());
    EXPECT_TRUE(m_told.constLast().path.isEmpty());
    EXPECT_EQ(copiesHeld(), m_before);
}

// What the window's list says of them: enough for a card.
TEST_F(GlanceCopiesTest, TheListSaysWhatIsKnownOfThem)
{
    FolderModel folder;
    folder.setUrl(inside(QStringLiteral("Trip")));
    ASSERT_TRUE(waitFor([&] { return !folder.loading() && folder.rowCount() == 13; })) << folder.error().toStdString();
    folder.selectUrls({inside(QStringLiteral("Trip/12.txt"))});
    const QVariantMap list = m_copies.placed(folder.glanceList());
    const QList<Away> items = away(list);
    ASSERT_EQ(items.size(), 13);
    const Away item = items.value(list.value(QStringLiteral("current")).toInt());
    EXPECT_EQ(item.name, QStringLiteral("12.txt"));
    EXPECT_EQ(item.mimeType, QStringLiteral("text/plain"));
    EXPECT_EQ(item.size, 7);
    EXPECT_FALSE(item.changed.isEmpty());
    EXPECT_TRUE(std::any_of(items.cbegin(), items.cend(), [](const Away &one) { return one.folder && one.name == QLatin1String("Photos"); }));
}
