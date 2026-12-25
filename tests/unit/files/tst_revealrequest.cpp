// ADR-0082: what an org.freedesktop.FileManager1 call becomes. The addresses come from other applications.
#include "revealrequest.h"

#include <gtest/gtest.h>

using namespace RevealRequest;

namespace
{
const QString kHost = QStringLiteral("meadow");
const QString kInvalid = QStringLiteral("org.freedesktop.DBus.Error.InvalidArgs");
const QString kLimits = QStringLiteral("org.freedesktop.DBus.Error.LimitsExceeded");
QStringList list(std::initializer_list<const char *> items)
{
    QStringList out;
    for (const char *item : items)
        out << QString::fromUtf8(item);
    return out;
}
}

TEST(RevealRequest, EachMethodShowsAndNothingOpens)
{
    const QStringList file = list({"file:///home/u/T%C3%A9l%C3%A9chargements/a%20b.pdf"});
    EXPECT_EQ(plan(Method::Items, file, kHost).arguments, list({"--select", "--", "file:///home/u/T%C3%A9l%C3%A9chargements/a%20b.pdf"}));
    EXPECT_EQ(plan(Method::Properties, file, kHost).arguments, list({"--info", "--", "file:///home/u/T%C3%A9l%C3%A9chargements/a%20b.pdf"}));
    EXPECT_EQ(plan(Method::Folders, list({"file:///home/u/"}), kHost).arguments, list({"--", "file:///home/u"}));
}

TEST(RevealRequest, OnlyThisComputersFiles)
{
    for (const char *bad : {"", "/home/u/a", "a.pdf", "http://example.org/a", "smb://nas/a", "sftp://nas/a", "trash:/a", "file:a", "file://nas/share/a", "file://u@localhost/a",
                            "file:///home/u/a%00b", "javascript:alert(1)", "--select", "file:"})
        EXPECT_EQ(plan(Method::Items, list({bad}), kHost).errorName, kInvalid) << bad;
    EXPECT_EQ(plan(Method::Items, {}, kHost).errorName, kInvalid);
    // The computer's own name, as GLib writes it.
    EXPECT_EQ(plan(Method::Items, list({"file://localhost/a", "file://Meadow/b"}), kHost).arguments, list({"--select", "--", "file:///a", "file:///b"}));
    // What can be shown is shown, the rest is left out; each address once; the path is cleaned.
    EXPECT_EQ(plan(Method::Items, list({"http://example.org/a", "file:///home/u/../u/a", "file:///home/u/a"}), kHost).arguments, list({"--select", "--", "file:///home/u/a"}));
    // A "#" an application did not encode belongs to the name.
    EXPECT_EQ(plan(Method::Items, list({"file:///home/u/C# notes?.txt"}), kHost).arguments, list({"--select", "--", "file:///home/u/C%23%20notes%3F.txt"}));
}

TEST(RevealRequest, ACallIsBounded)
{
    QStringList same, apart;
    for (int i = 0; i < kMaxAddresses; ++i) {
        same << QStringLiteral("file:///d/%1").arg(i);
        apart << QStringLiteral("file:///d%1/a").arg(i);
    }
    EXPECT_EQ(plan(Method::Items, same, kHost).arguments.size(), kMaxAddresses + 2) << "one folder: one window";
    EXPECT_EQ(plan(Method::Items, apart, kHost).errorName, kLimits);
    EXPECT_EQ(plan(Method::Properties, same, kHost).errorName, kLimits) << "a card each";
    EXPECT_EQ(plan(Method::Items, apart.mid(0, kMaxWindows), kHost).arguments.size(), kMaxWindows + 2);
    EXPECT_EQ(plan(Method::Items, same + list({"file:///d/x"}), kHost).errorName, kLimits);
    EXPECT_EQ(plan(Method::Items, {QStringLiteral("file:///") + QString(kMaxAddressLength, QLatin1Char('a'))}, kHost).errorName, kInvalid);
}

TEST(RevealRequest, FilesIsAUnitOfItsOwn)
{
    const QStringList show = list({"--select", "--", "file:///a"});
    const QStringList plain = command(show, QString());
    EXPECT_EQ(plain.first(), QStringLiteral("systemd-run"));
    EXPECT_TRUE(plain.contains(QStringLiteral("--expand-environment=no"))) << "a \"$\" in a name is a character";
    EXPECT_EQ(plain.mid(plain.indexOf(QStringLiteral("--"))), list({"--", "grassfield-files"}) + show);
    EXPECT_TRUE(command(show, QStringLiteral("wl-token_42")).contains(QStringLiteral("--setenv=XDG_ACTIVATION_TOKEN=wl-token_42")));
    for (const QString &bad : {QStringLiteral("a b"), QStringLiteral("a\nb"), QStringLiteral("é"), QString(kMaxTokenLength + 1, QLatin1Char('a'))})
        EXPECT_EQ(command(show, bad), plain);
}
