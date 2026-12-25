// Unit tests for apps/files/src/templates.{h,cpp} (gtest): the person's templates, for New File (docs/specs/files.md, "New files"):
// which files are templates, their names in the menu, a folder on a share never read, the list read again when the folder changes.
// The folders are made only under GRASSFIELD_TEST_TMP (inside the repository's .dev/), the tests skip without it.
#include "templates.h"

#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>

#include <memory>

#include <gtest/gtest.h>

namespace
{
class TemplatesTest : public testing::Test
{
protected:
    void SetUp() override
    {
        static int argc = 1;
        static char name[] = "tst_templates";
        static char *argv[] = {name, nullptr};
        if (!QCoreApplication::instance())
            new QCoreApplication(argc, argv);
        const QString base = qEnvironmentVariable("GRASSFIELD_TEST_TMP");
        if (base.isEmpty() || !QDir::cleanPath(base).contains(QLatin1String("/.dev/")))
            GTEST_SKIP() << "GRASSFIELD_TEST_TMP (a directory under .dev/) is not set";
        QDir().mkpath(base);
        m_dir = std::make_unique<QTemporaryDir>(base + QStringLiteral("/templates-XXXXXX"));
        ASSERT_TRUE(m_dir->isValid());
        m_disk.mounted = {{QStringLiteral("/"), QStringLiteral("ext4")}};
    }

    void write(const QString &name) const
    {
        QFile file(m_dir->filePath(name));
        ASSERT_TRUE(file.open(QIODevice::WriteOnly));
    }

    static QStringList names(const QList<Templates::Template> &list)
    {
        QStringList out;
        for (const Templates::Template &one : list)
            out.append(one.name);
        return out;
    }

    std::unique_ptr<QTemporaryDir> m_dir;
    FolderStyleStore::Mounts m_disk;
};
}

TEST_F(TemplatesTest, TheFilesOfTheFolderByName)
{
    for (const char *name : {"Report 10.odt", "Report 2.odt", "letter.odt", "letter.txt", ".hidden.odt", "Notes.md~", "New.desktop"})
        write(QString::fromLatin1(name));
    ASSERT_TRUE(QDir(m_dir->path()).mkdir(QStringLiteral("Old")));
    ASSERT_TRUE(QFile::link(QStringLiteral("/nowhere"), m_dir->filePath(QStringLiteral("Broken.odt"))));
    ASSERT_TRUE(QFile::link(m_dir->filePath(QStringLiteral("Report 2.odt")), m_dir->filePath(QStringLiteral("Weekly.odt"))));
    const QList<Templates::Template> list = Templates::read(m_dir->path(), m_disk);
    // Two of one name keep their extension; numbers in their order; no hidden, backup, desktop entry, folder or broken link.
    EXPECT_EQ(names(list), QStringList({QStringLiteral("letter.odt"), QStringLiteral("letter.txt"), QStringLiteral("Report 2"), QStringLiteral("Report 10"), QStringLiteral("Weekly")}));
    // A link's file is copied, never the link; the new file takes the link's name.
    EXPECT_EQ(list.last().file, QStringLiteral("Weekly.odt"));
    EXPECT_EQ(QFileInfo(list.last().path).fileName(), QStringLiteral("Report 2.odt"));
}

TEST_F(TemplatesTest, AFolderOnAShareIsNeverRead)
{
    write(QStringLiteral("letter.odt"));
    FolderStyleStore::Mounts share;
    share.mounted = {{QStringLiteral("/"), QStringLiteral("nfs4")}};
    EXPECT_TRUE(Templates::read(m_dir->path(), share).isEmpty());
    EXPECT_TRUE(Templates::read({}, m_disk).isEmpty());
    EXPECT_TRUE(Templates::read(m_dir->filePath(QStringLiteral("missing")), m_disk).isEmpty());
}

TEST_F(TemplatesTest, TheListFollowsTheFolder)
{
    Templates templates(m_dir->path());
    templates.setMountsForTests(m_disk);
    QSignalSpy changed(&templates, &Templates::changed);
    EXPECT_TRUE(templates.list().isEmpty()) << "nothing is read before it is asked for";
    write(QStringLiteral("letter.odt"));
    templates.refresh();
    ASSERT_TRUE(QTest::qWaitFor([&] { return changed.count() == 1; }));
    write(QStringLiteral("report.odt"));
    ASSERT_TRUE(QTest::qWaitFor([&] { return templates.list().size() == 2; }));
    ASSERT_TRUE(QFile::remove(m_dir->filePath(QStringLiteral("letter.odt"))));
    ASSERT_TRUE(QTest::qWaitFor([&] { return names(templates.list()) == QStringList({QStringLiteral("report")}); }));
}
