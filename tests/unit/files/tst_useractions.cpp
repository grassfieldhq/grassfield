// Unit tests for apps/files/src/useractions.{h,cpp} (gtest): the actions a person puts in their folder (ADR-0088, docs/specs/files.md "Actions of
// your own"): what a script says of itself, which files are actions, the items they take, and those that can't be trusted. The folders are made
// only under GRASSFIELD_TEST_TMP (inside the repository's .dev/), those tests skip without it.
#include "useractions.h"

#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>

#include <memory>

#include <gtest/gtest.h>

#include <sys/stat.h>

namespace
{
class UserActionsTest : public testing::Test
{
protected:
    void SetUp() override
    {
        static int argc = 1;
        static char name[] = "tst_useractions";
        static char *argv[] = {name, nullptr};
        if (!QCoreApplication::instance())
            new QCoreApplication(argc, argv);
        const QString base = qEnvironmentVariable("GRASSFIELD_TEST_TMP");
        if (base.isEmpty() || !QDir::cleanPath(base).contains(QLatin1String("/.dev/")))
            GTEST_SKIP() << "GRASSFIELD_TEST_TMP (a directory under .dev/) is not set";
        QDir().mkpath(base);
        m_dir = std::make_unique<QTemporaryDir>(base + QStringLiteral("/actions-XXXXXX"));
        ASSERT_TRUE(m_dir->isValid());
        m_disk.mounted = {{QStringLiteral("/"), QStringLiteral("ext4")}};
    }

    void write(const QString &name, const QByteArray &data, unsigned mode = 0755) const
    {
        QFile file(m_dir->filePath(name));
        ASSERT_TRUE(file.open(QIODevice::WriteOnly));
        file.write(data);
        file.close();
        ASSERT_EQ(::chmod(QFile::encodeName(file.fileName()).constData(), mode), 0);
    }

    UserActions::Action one(const QString &name) const
    {
        for (const UserActions::Action &a : UserActions::read(m_dir->path(), m_disk, QStringLiteral("en_US"))) {
            if (a.file == name)
                return a;
        }
        return {};
    }

    std::unique_ptr<QTemporaryDir> m_dir;
    FolderStyleStore::Mounts m_disk;
};

UserActions::Action declared(const QByteArray &head, const QString &language = QStringLiteral("en_US"))
{
    return UserActions::declared(QStringLiteral("make-small.sh"), head, language);
}
}

TEST(UserActionWords, WhatAScriptSaysOfItself)
{
    const QByteArray head = "#!/bin/sh\n# grassfield-name: Make Smaller\n# grassfield-name[fr]: Réduire\n#grassfield-types: image/*, Application/PDF\n"
                            "# grassfield-items: 2-5\necho grassfield-name: no\n";
    const UserActions::Action a = declared(head);
    EXPECT_EQ(a.name, QStringLiteral("Make Smaller"));
    EXPECT_EQ(a.types, (QStringList{QStringLiteral("image/*"), QStringLiteral("application/pdf")}));
    EXPECT_EQ(a.least, 2);
    EXPECT_EQ(a.most, 5);
    EXPECT_EQ(declared(head, QStringLiteral("fr_CM")).name, QStringLiteral("Réduire"));
    EXPECT_EQ(declared("#!/usr/bin/env node\n// grassfield-name: From Node\n").name, QStringLiteral("From Node"));
    EXPECT_EQ(declared("#!/bin/sh\n# grassfield-items: 1\n").most, 1);
    EXPECT_EQ(declared("#!/bin/sh\n# grassfield-items: 3+\n").least, 3);
    EXPECT_EQ(declared("#!/bin/sh\n# grassfield-items: 3+\n").most, 0);
}

TEST(UserActionWords, WithoutWordsItsNameIsItsFiles)
{
    EXPECT_EQ(declared("#!/bin/sh\n").name, QStringLiteral("make-small"));
    EXPECT_TRUE(declared("#!/bin/sh\n").types.isEmpty());
    EXPECT_EQ(declared("\x7F" "ELF\n# grassfield-name: No Words Here\n").name, QStringLiteral("make-small")) << "a program has no comments";
    // Past the first 4 KiB nothing is read.
    EXPECT_EQ(declared("#!/bin/sh\n" + QByteArray(5000, '#') + "\n# grassfield-name: Far\n").name, QStringLiteral("make-small"));
}

TEST(UserActionWords, WordsThatCantBeShownOrReadAreNotTaken)
{
    EXPECT_EQ(declared("#!/bin/sh\n# grassfield-name: Safe\u202Egnp.exe\n").name, QStringLiteral("make-small")) << "drawn in another order";
    EXPECT_EQ(declared("#!/bin/sh\n# grassfield-name: " + QByteArray(61, 'a') + "\n").name, QStringLiteral("make-small"));
    EXPECT_EQ(declared("#!/bin/sh\n# grassfield-name: A\x1b[31m  B\n").name, QStringLiteral("A[31m B"));
    // Kinds that can't be read: it takes nothing, not everything.
    const UserActions::Action a = declared("#!/bin/sh\n# grassfield-types: pictures\n");
    EXPECT_FALSE(UserActions::takes(a, {QStringLiteral("image/png")}, 1));
    EXPECT_EQ(declared("#!/bin/sh\n# grassfield-items: many\n").least, 1);
}

TEST(UserActionWords, TheItemsItTakes)
{
    UserActions::Action a;
    a.types = {QStringLiteral("image/*"), QStringLiteral("text/plain")};
    const QString png = QStringLiteral("image/png"), cpp = QStringLiteral("text/x-c++src"), pdf = QStringLiteral("application/pdf"), folder = QStringLiteral("inode/directory");
    EXPECT_TRUE(UserActions::takes(a, {png}, 3));
    EXPECT_TRUE(UserActions::takes(a, {png, cpp}, 3)) << "source code is text";
    EXPECT_FALSE(UserActions::takes(a, {png, pdf}, 2)) << "all of them, or none";
    EXPECT_FALSE(UserActions::takes(a, {folder}, 1));
    a.types.clear();
    a.most = 2;
    EXPECT_TRUE(UserActions::takes(a, {folder, pdf}, 2));
    EXPECT_FALSE(UserActions::takes(a, {folder, pdf}, 3));
}

TEST_F(UserActionsTest, TheProgramsOfTheFolder)
{
    write(QStringLiteral("b.sh"), "#!/bin/sh\n# grassfield-name: Zip It\n");
    write(QStringLiteral("a.py"), "#!/usr/bin/env python3\n", 0644);
    write(QStringLiteral("Read Me.txt"), "#grassfield-name: no\n", 0644);
    write(QStringLiteral("old.sh~"), "#!/bin/sh\n");
    write(QStringLiteral(".hidden.sh"), "#!/bin/sh\n");
    ASSERT_TRUE(QDir(m_dir->path()).mkdir(QStringLiteral("folder.sh")));
    QStringList names;
    for (const UserActions::Action &a : UserActions::read(m_dir->path(), m_disk, QStringLiteral("en_US")))
        names << a.name;
    EXPECT_EQ(names, (QStringList{QStringLiteral("a"), QStringLiteral("Zip It")}));
    // A folder on a share is never read.
    FolderStyleStore::Mounts share;
    share.mounted = {{QStringLiteral("/"), QStringLiteral("nfs4")}};
    EXPECT_TRUE(UserActions::read(m_dir->path(), share, {}).isEmpty());
}

TEST_F(UserActionsTest, WhatOthersCanChangeIsNotTrusted)
{
    ASSERT_EQ(::chmod(QFile::encodeName(m_dir->path()).constData(), 0700), 0);
    write(QStringLiteral("a.sh"), "#!/bin/sh\n");
    const UserActions::Action a = one(QStringLiteral("a.sh"));
    LaunchGuard::Facts facts;
    EXPECT_EQ(UserActions::look(a, m_dir->path(), &facts), UserActions::Trouble::None);
    write(QStringLiteral("a.sh"), "#!/bin/sh\n", 0757);
    EXPECT_EQ(UserActions::look(a, m_dir->path(), &facts), UserActions::Trouble::Unsafe);
    write(QStringLiteral("a.sh"), "#!/bin/sh\n", 0644);
    EXPECT_EQ(UserActions::look(a, m_dir->path(), &facts), UserActions::Trouble::None) << "its bit is set with the answer";
    ASSERT_EQ(::chmod(QFile::encodeName(m_dir->path()).constData(), 0777), 0);
    EXPECT_EQ(UserActions::look(a, m_dir->path(), &facts), UserActions::Trouble::Unsafe) << "another file could take its place";
    ASSERT_EQ(::chmod(QFile::encodeName(m_dir->path()).constData(), 0700), 0);
    write(QStringLiteral("a.sh"), "#!/bin/sh\n", 04755);
    EXPECT_NE(UserActions::look(a, m_dir->path(), &facts), UserActions::Trouble::None) << "the rights of someone else";
    ASSERT_TRUE(QFile::remove(m_dir->filePath(QStringLiteral("a.sh"))));
    EXPECT_EQ(UserActions::look(a, m_dir->path(), &facts), UserActions::Trouble::Gone);
}

TEST_F(UserActionsTest, TheListFollowsTheFolder)
{
    UserActions actions(m_dir->path());
    actions.setMountsForTests(m_disk);
    QSignalSpy changed(&actions, &UserActions::changed);
    actions.refresh();
    QTest::qWait(50);
    EXPECT_EQ(changed.count(), 0) << "still none";
    write(QStringLiteral("a.sh"), "#!/bin/sh\n");
    ASSERT_TRUE(QTest::qWaitFor([&] { return actions.list().size() == 1; }));
    ASSERT_TRUE(QFile::remove(m_dir->filePath(QStringLiteral("a.sh"))));
    ASSERT_TRUE(QTest::qWaitFor([&] { return actions.list().isEmpty(); }));
}
