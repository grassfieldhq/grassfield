// One region for the whole session, and one language per screen (docs/specs/i18n.md; the audit of 2026-12-24, A7-40 and A7-44): the
// region chosen in Settings gives an app its dates and numbers, the words' language still names things.
#include "../../../ui/i18n/translationloader.h"

#include <QJsonObject>
#include <QLocale>

#include <gtest/gtest.h>

namespace
{
QJsonObject region(const char *formats)
{
    return QJsonObject{{QStringLiteral("region"), QJsonObject{{QStringLiteral("formats"), QString::fromLatin1(formats)}}}};
}

class Region : public testing::Test
{
protected:
    void SetUp() override
    {
        m_was = qgetenv("GRASSFIELD_LANG");
        qputenv("GRASSFIELD_LANG", "fr_FR");
    }
    void TearDown() override
    {
        m_was.isNull() ? qunsetenv("GRASSFIELD_LANG") : qputenv("GRASSFIELD_LANG", m_was);
        QLocale::setDefault(m_default);
    }
    QByteArray m_was;
    QLocale m_default;
};
} // namespace

TEST_F(Region, TheDatesAndTheNumbersFollowTheRegionChosen)
{
    grassfield::i18n::applyRegion(region("de_CH"));
    const QString swiss = QLocale().toString(1234.5, 'f', 1);
    grassfield::i18n::applyRegion(region("en_US"));
    EXPECT_EQ(QLocale().toString(1234.5, 'f', 1), QStringLiteral("1,234.5"));
    EXPECT_NE(swiss, QLocale().toString(1234.5, 'f', 1));
    grassfield::i18n::applyRegion(QJsonObject{});
    EXPECT_EQ(QLocale().decimalPoint(), QStringLiteral(",")) << "no region chosen: the language's own";
}

TEST_F(Region, TheLanguageOfTheWordsDoesNotFollowIt)
{
    grassfield::i18n::applyRegion(region("en_US"));
    EXPECT_EQ(grassfield::i18n::uiLocale().language(), QLocale::French);
}
