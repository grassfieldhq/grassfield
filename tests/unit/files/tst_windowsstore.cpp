// The windows and tabs kept for the next start of Files (apps/files/src/windowsstore.{h,cpp}, ADR-0086 B): what is written, what a damaged
// or hostile file gives, no password, and windows that stopped Files are not opened twice. Its files are made only under
// GRASSFIELD_TEST_TMP (inside the repository's .dev/).
#include "windowsstore.h"

#include <QDir>
#include <QFile>
#include <QTemporaryDir>

#include <memory>

#include <gtest/gtest.h>

namespace
{
QVariantMap tab(const QString &url, const QString &view = QStringLiteral("icons"))
{
    return {{QStringLiteral("url"), url}, {QStringLiteral("view"), view}};
}

QVariantMap window(const QVariantList &tabs, int current = 0, int width = 920, int height = 560)
{
    return {{QStringLiteral("width"), width}, {QStringLiteral("height"), height}, {QStringLiteral("current"), current}, {QStringLiteral("tabs"), tabs}};
}

QStringList urls(const QVariantMap &window)
{
    QStringList out;
    for (const QVariant &t : window.value(QStringLiteral("tabs")).toList())
        out << t.toMap().value(QStringLiteral("url")).toString();
    return out;
}

class WindowsStoreTest : public testing::Test
{
protected:
    void SetUp() override
    {
        const QString base = qEnvironmentVariable("GRASSFIELD_TEST_TMP");
        if (base.isEmpty() || !QDir::cleanPath(base).contains(QLatin1String("/.dev/")))
            GTEST_SKIP() << "GRASSFIELD_TEST_TMP (a directory under .dev/) is not set";
        QDir().mkpath(base);
        m_dir = std::make_unique<QTemporaryDir>(base + QStringLiteral("/windowsstore-XXXXXX"));
        ASSERT_TRUE(m_dir->isValid());
        m_file = m_dir->filePath(QStringLiteral("state/files-windows.json"));
    }

    void write(const QByteArray &text)
    {
        QDir().mkpath(QFileInfo(m_file).path());
        QFile f(m_file);
        ASSERT_TRUE(f.open(QIODevice::WriteOnly));
        f.write(text);
    }

    std::unique_ptr<QTemporaryDir> m_dir;
    QString m_file;
};
} // namespace

TEST_F(WindowsStoreTest, TheWindowsAreReadAsTheyWereWritten)
{
    const QVariantList two{window({tab(QStringLiteral("file:///home/u/a%20b%23"), QStringLiteral("list")), tab(QStringLiteral("trash:/"))}, 1, 1000, 700),
                           window({tab(QStringLiteral("sftp://host/folder"), QStringLiteral("columns"))})};
    EXPECT_TRUE(WindowsStore(m_file).windows().isEmpty()); // no file yet
    ASSERT_TRUE(WindowsStore(m_file).save(two)); // its folder is made
    EXPECT_EQ(WindowsStore(m_file).windows(), two);
    EXPECT_EQ(QFile::permissions(m_file) & (QFileDevice::ReadGroup | QFileDevice::WriteGroup | QFileDevice::ReadOther | QFileDevice::WriteOther), QFileDevice::Permissions());
    ASSERT_TRUE(WindowsStore(m_file).save({}));
    EXPECT_TRUE(WindowsStore(m_file).windows().isEmpty());
}

// A folder that stops Files each time it is shown must not stop it at every start.
TEST_F(WindowsStoreTest, WindowsThatStoppedFilesAreNotOpenedAgain)
{
    const QVariantList one{window({tab(QStringLiteral("file:///home/u"))})};
    ASSERT_TRUE(WindowsStore(m_file).save(one));
    EXPECT_EQ(WindowsStore(m_file).open(), one);
    // Files stopped before it wrote them again.
    EXPECT_TRUE(WindowsStore(m_file).open().isEmpty());
    EXPECT_TRUE(WindowsStore(m_file).windows().isEmpty());
    // It did not: they are good.
    ASSERT_TRUE(WindowsStore(m_file).save(one));
    EXPECT_EQ(WindowsStore(m_file).open(), one);
}

TEST_F(WindowsStoreTest, NoPasswordIsWritten)
{
    ASSERT_TRUE(WindowsStore(m_file).save({window({tab(QStringLiteral("sftp://me:secret@host/folder"))})}));
    QFile f(m_file);
    ASSERT_TRUE(f.open(QIODevice::ReadOnly));
    const QByteArray text = f.readAll();
    EXPECT_FALSE(text.contains("secret")) << text.constData();
    EXPECT_TRUE(text.contains("sftp://me@host/folder")) << text.constData();
}

TEST_F(WindowsStoreTest, WhatIsNotAWindowIsLeftOut)
{
    // The tab shown stays the same one when a tab before it goes; a window without a tab is none.
    const QVariantList kept = WindowsStore::clean({window({tab(QStringLiteral("relative")), tab(QStringLiteral("file:///a")), tab(QStringLiteral("file:///b"))}, 2),
                                                   window({tab(QString())}), window({}), QStringLiteral("text"),
                                                   window({tab(QStringLiteral("file:///c")), tab(QStringLiteral("file:///d%zz"))}, 40, -5, 1000000)});
    ASSERT_EQ(kept.size(), 2);
    EXPECT_EQ(urls(kept[0].toMap()), (QStringList{QStringLiteral("file:///a"), QStringLiteral("file:///b")}));
    EXPECT_EQ(kept[0].toMap().value(QStringLiteral("current")).toInt(), 1);
    EXPECT_EQ(urls(kept[1].toMap()), QStringList{QStringLiteral("file:///c")});
    EXPECT_EQ(kept[1].toMap().value(QStringLiteral("current")).toInt(), 0);
    EXPECT_EQ(kept[1].toMap().value(QStringLiteral("width")).toInt(), 0);
    EXPECT_EQ(kept[1].toMap().value(QStringLiteral("height")).toInt(), 0);
}

// The folder beside the one shown is the same one when a tab before it goes; none when it goes, or when the file names the tab shown.
TEST_F(WindowsStoreTest, TheTwoFoldersOfAWindow)
{
    const QVariantList tabs{tab(QStringLiteral("relative")), tab(QStringLiteral("file:///a")), tab(QStringLiteral("file:///b"))};
    const auto facing = [&tabs](int current, const QVariant &beside) {
        QVariantMap w = window(tabs, current);
        if (beside.isValid())
            w.insert(QStringLiteral("facing"), beside);
        const QVariantList kept = WindowsStore::clean({w});
        return kept.isEmpty() ? -2 : kept.constFirst().toMap().value(QStringLiteral("facing"), -1).toInt();
    };
    EXPECT_EQ(facing(1, 2), 1);
    EXPECT_EQ(facing(2, 1), 0);
    EXPECT_EQ(facing(2, 0), -1) << "that tab is not kept";
    EXPECT_EQ(facing(2, 2), -1);
    EXPECT_EQ(facing(2, 40), -1);
    EXPECT_EQ(facing(2, {}), -1) << "a file of before";
}

TEST_F(WindowsStoreTest, ManyWindowsAreBounded)
{
    QVariantList tabs, windows;
    for (int i = 0; i < WindowsStore::kMaxTabs + 5; ++i)
        tabs << tab(QStringLiteral("file:///%1").arg(i));
    for (int i = 0; i < WindowsStore::kMaxWindows + 5; ++i)
        windows << window(tabs);
    const QVariantList kept = WindowsStore::clean(windows);
    ASSERT_EQ(kept.size(), WindowsStore::kMaxWindows);
    EXPECT_EQ(urls(kept.constFirst().toMap()).size(), WindowsStore::kMaxTabs);
    // Very long addresses: what is written can be read again.
    QVariantList longTabs;
    for (int i = 0; i < WindowsStore::kMaxTabs; ++i)
        longTabs << tab(QStringLiteral("file:///") + QString(WindowsStore::kMaxAddressLength - 8, QLatin1Char('x')));
    ASSERT_TRUE(WindowsStore(m_file).save(QVariantList(WindowsStore::kMaxWindows, window(longTabs))));
    EXPECT_FALSE(WindowsStore(m_file).windows().isEmpty());
}

TEST_F(WindowsStoreTest, ADamagedFileGivesNoWindow)
{
    for (const QByteArray &text : {QByteArray(), QByteArray("{"), QByteArray("[]"), QByteArray("{\"version\": 2, \"windows\": [{\"tabs\": [{\"url\": \"file:///a\"}]}]}"),
                                   QByteArray("{\"version\": 1, \"windows\": \"x\"}"), QByteArray("{\"version\": 1, \"windows\": [[], 3, null]}"), QByteArray("\xff\xfe\0\1", 4)}) {
        write(text);
        EXPECT_TRUE(WindowsStore(m_file).windows().isEmpty()) << text.constData();
        EXPECT_TRUE(WindowsStore(m_file).open().isEmpty()) << text.constData();
    }
    write("{\"version\": 1, \"windows\": [{\"tabs\": [{\"url\": \"file:///a\"}]}]}" + QByteArray(WindowsStore::kMaxFileSize, ' '));
    EXPECT_TRUE(WindowsStore(m_file).windows().isEmpty()); // too large
    QFile::remove(m_file);
    ASSERT_TRUE(QDir().mkpath(m_file)); // a folder in its place
    EXPECT_TRUE(WindowsStore(m_file).windows().isEmpty());
    EXPECT_FALSE(WindowsStore(m_file).save({window({tab(QStringLiteral("file:///a"))})}));
}
