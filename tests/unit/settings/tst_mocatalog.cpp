// The layouts' names in the person's language (apps/settings/src/mocatalog.h): a gettext catalogue read whole, both byte orders, and a
// file cut short, with offsets or a count that point outside it, or that is something else gives fewer names or none.
#include <gtest/gtest.h>

#include <QtEndian>

#include "mocatalog.h"

using grassfield::settings::readMoCatalog;

namespace {

// A catalogue of these pairs, in the order given.
QByteArray catalog(const QList<QPair<QByteArray, QByteArray>> &pairs, bool little = true)
{
    QByteArray head, sources, targets, texts;
    const auto put = [little](QByteArray &to, quint32 v) {
        char b[4];
        little ? qToLittleEndian(v, b) : qToBigEndian(v, b);
        to.append(b, 4);
    };
    const quint32 n = quint32(pairs.size()), start = 28 + n * 16;
    for (const auto &[source, target] : pairs) {
        put(sources, quint32(source.size()));
        put(sources, start + quint32(texts.size()));
        texts += source + '\0';
        put(targets, quint32(target.size()));
        put(targets, start + quint32(texts.size()));
        texts += target + '\0';
    }
    for (const quint32 v : {0x950412deU, 0U, n, 28U, 28U + n * 8, 0U, 0U})
        put(head, v);
    return head + sources + targets + texts;
}

} // namespace

TEST(MoCatalog, NamesInEitherByteOrder)
{
    for (const bool little : {true, false}) {
        const QVariantMap m = readMoCatalog(catalog({{"", "Content-Type: text/plain"}, {"French", "Français"}, {"English (US)", "Anglais (US)"}}, little));
        EXPECT_EQ(m.size(), 2);
        EXPECT_EQ(m.value(QStringLiteral("French")).toString(), QStringLiteral("Français"));
        EXPECT_EQ(m.value(QStringLiteral("English (US)")).toString(), QStringLiteral("Anglais (US)"));
    }
}

TEST(MoCatalog, EveryCutIsSafe)
{
    const QByteArray whole = catalog({{"French", "Français"}, {"Belgian", "Belge"}, {"German", "Allemand"}});
    for (qsizetype n = 0; n < whole.size(); ++n)
        EXPECT_LE(readMoCatalog(whole.left(n)).size(), 3) << n;
    EXPECT_EQ(readMoCatalog(whole).size(), 3);
}

TEST(MoCatalog, WrongNumbersGiveNothing)
{
    const QByteArray good = catalog({{"French", "Français"}});
    for (const int at : {8, 12, 16, 28, 32, 36, 40}) {
        for (const quint32 v : {0xffffffffU, 0x7fffffffU, 0x10000000U}) {
            QByteArray bad = good;
            qToLittleEndian(v, bad.data() + at);
            EXPECT_TRUE(readMoCatalog(bad).isEmpty()) << at << " " << v;
        }
    }
    EXPECT_TRUE(readMoCatalog(QByteArray(4096, 'x')).isEmpty());
    EXPECT_TRUE(readMoCatalog({}).isEmpty());
}

TEST(MoCatalog, ContextsAndPluralsAreLeftOut)
{
    EXPECT_TRUE(readMoCatalog(catalog({{QByteArray("menu\4Open"), "Ouvrir"}, {QByteArray("file\0files", 10), "fichier"}})).isEmpty());
}
