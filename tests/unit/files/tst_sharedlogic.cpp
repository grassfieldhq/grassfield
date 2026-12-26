// The card of several items (SharedLogic; audit of 25 December 2026, E1.6; R-6.13.8): what they have in common, or that they differ.
#include "sharedlogic.h"

#include <gtest/gtest.h>

using namespace SharedLogic;
using PermissionLogic::Access;

namespace
{
const QDateTime kNow(QDate(2026, 12, 25), QTime(12, 0));

QDateTime at(int day, int hour)
{
    return QDateTime(QDate(2026, 12, day), QTime(hour, 0));
}
}

TEST(Shared, WhatTheItemsHaveInCommon)
{
    const Common same = common({{"PNG image", "/home/me", false, at(1, 9), at(3, 9)}, {"PNG image", "/home/me", false, at(2, 9), at(2, 9)}});
    EXPECT_EQ(same.files, 2);
    EXPECT_EQ(same.folders, 0);
    EXPECT_EQ(same.kind, "PNG image");
    EXPECT_EQ(same.where, "/home/me");
    EXPECT_EQ(same.created.first, at(1, 9));
    EXPECT_EQ(same.created.last, at(2, 9));
    EXPECT_EQ(same.modified.first, at(2, 9));
    EXPECT_EQ(same.modified.last, at(3, 9));

    // A third item like the first does not hide that the second differs.
    const Common mixed = common({{"PNG image", "/a", false, {}, at(3, 9)}, {"Folder", "/b", true, at(5, 9), {}}, {"PNG image", "/a", false, {}, at(4, 9)}});
    EXPECT_EQ(mixed.files, 2);
    EXPECT_EQ(mixed.folders, 1);
    EXPECT_EQ(mixed.kind, "");
    EXPECT_EQ(mixed.where, "");
    EXPECT_EQ(mixed.created.first, at(5, 9)) << "a file system without creation dates is left aside";
    EXPECT_EQ(mixed.modified.last, at(4, 9));
    EXPECT_FALSE(common({}).created.first.isValid());
}

TEST(Shared, TheTexts)
{
    const QLocale en(QLocale::English, QLocale::UnitedStates);
    EXPECT_EQ(contents(64, 1), "1 folder, 64 files");
    EXPECT_EQ(contents(1, 0), "1 file");
    EXPECT_EQ(contents(0, 3), "3 folders");
    EXPECT_EQ(spanText({}, kNow, en), "");
    const QString one = spanText({at(25, 9), at(25, 9)}, kNow, en);
    EXPECT_TRUE(one.startsWith("Today at ")) << one.toStdString();
    EXPECT_FALSE(one.contains(QStringLiteral(" – ")));
    const QString two = spanText({at(24, 9), at(25, 9)}, kNow, en);
    EXPECT_TRUE(two.startsWith("Yesterday at ")) << two.toStdString();
    EXPECT_TRUE(two.contains(QStringLiteral(" – Today at "))) << two.toStdString();
}

TEST(Shared, PermissionsAreSharedOrMixed)
{
    const CommonAccess same = commonAccess({{1000, 100, 0644, Refusal::None}, {1000, 100, 0744, Refusal::None}});
    EXPECT_EQ(same.owner, std::optional<uint>(1000));
    EXPECT_EQ(same.group, std::optional<uint>(100));
    EXPECT_EQ(same.access[0], std::optional<Access>(Access::ReadWrite)) << "the execute bit is not part of the privilege";
    EXPECT_EQ(same.access[2], std::optional<Access>(Access::ReadOnly));
    EXPECT_EQ(same.refusal, Refusal::None);

    const CommonAccess mixed = commonAccess({{1000, 100, 0644, Refusal::None}, {0, 100, 0600, Refusal::NotOwned}, {1000, 100, 0644, Refusal::None}});
    EXPECT_FALSE(mixed.owner.has_value());
    EXPECT_EQ(mixed.group, std::optional<uint>(100));
    EXPECT_EQ(mixed.access[0], std::optional<Access>(Access::ReadWrite));
    EXPECT_FALSE(mixed.access[1].has_value());
    EXPECT_EQ(mixed.refusal, Refusal::NotOwned) << "one item that can't be changed: none is";

    // An item gone since the listing says so; the others still tell what they share.
    const CommonAccess gone = commonAccess({{0, 0, 0, Refusal::Gone}, {1000, 100, 0644, Refusal::None}});
    EXPECT_EQ(gone.refusal, Refusal::Gone);
    EXPECT_EQ(gone.owner, std::optional<uint>(1000));
}

TEST(Shared, TagsOfAllAndOfSome)
{
    const CommonTags tags = commonTags({{"Work", "Red"}, {"red", "Work", "Home"}, {"Work", "Red", "Red"}});
    EXPECT_EQ(tags.all, QStringList({"Red", "Work"})) << "another application's red is Red";
    EXPECT_EQ(tags.some, QStringList({"Home"}));
    EXPECT_TRUE(commonTags({{}, {}}).all.isEmpty());
    EXPECT_EQ(commonTags({{"Work"}, {}}).some, QStringList({"Work"}));
}
