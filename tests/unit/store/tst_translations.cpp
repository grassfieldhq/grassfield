// An app's translation, a package of its own on Arch Linux (audit 2, A6-17): found by its name, with that language's dictionary.
#include "translations.h"

#include <gtest/gtest.h>

using namespace grassfield::store;

namespace {
const QSet<QString> kRepository{QStringLiteral("firefox"), QStringLiteral("firefox-i18n-fr"), QStringLiteral("firefox-i18n-pt-br"), QStringLiteral("firefox-i18n-en-gb"),
                                QStringLiteral("libreoffice-fresh"), QStringLiteral("libreoffice-fresh-fr"), QStringLiteral("libreoffice-fresh-pt"), QStringLiteral("libreoffice-fresh-pt-br"),
                                QStringLiteral("gimp"), QStringLiteral("hunspell-fr-classical"), QStringLiteral("hunspell-fr-comprehensive"), QStringLiteral("hunspell-de"),
                                QStringLiteral("hunspell-es_any"), QStringLiteral("hunspell-es_mx"), QStringLiteral("hunspell-en_gb")};
QString of(const char *app, const char *locale) { return translationPackage(QString::fromLatin1(app), QString::fromLatin1(locale), kRepository); }
QString words(const char *locale, const QSet<QString> &installed = {}) { return dictionaryPackage(QString::fromLatin1(locale), kRepository, installed); }
} // namespace

TEST(Translations, TheAppsOwnPackage)
{
    EXPECT_EQ(of("firefox", "fr_FR"), QStringLiteral("firefox-i18n-fr"));
    EXPECT_EQ(of("firefox", "fr_FR.UTF-8"), QStringLiteral("firefox-i18n-fr"));
    EXPECT_EQ(of("libreoffice-fresh", "fr_CA"), QStringLiteral("libreoffice-fresh-fr"));
    EXPECT_EQ(of("libreoffice-fresh", "pt_BR"), QStringLiteral("libreoffice-fresh-pt-br")) << "the region's first";
    EXPECT_EQ(of("libreoffice-fresh", "pt_PT"), QStringLiteral("libreoffice-fresh-pt"));
    EXPECT_EQ(of("firefox", "en_GB"), QStringLiteral("firefox-i18n-en-gb"));
    for (const char *locale : {"en_US", "en", "C", "", "--help", "../x"})
        EXPECT_EQ(of("firefox", locale), QString()) << locale;
    EXPECT_EQ(of("gimp", "fr_FR"), QString()) << "it speaks French by itself";
}

TEST(Translations, TheDictionary)
{
    EXPECT_EQ(words("fr_FR"), QStringLiteral("hunspell-fr-comprehensive"));
    EXPECT_EQ(words("de_DE"), QStringLiteral("hunspell-de"));
    EXPECT_EQ(words("es_MX"), QStringLiteral("hunspell-es_mx"));
    EXPECT_EQ(words("es_ES"), QStringLiteral("hunspell-es_any"));
    EXPECT_EQ(words("fr_FR", {QStringLiteral("hunspell-fr-classical")}), QString()) << "the one the person chose stays";
    EXPECT_EQ(words("it_IT"), QString());
}

TEST(Translations, WhatIsATranslation)
{
    const auto is = [](const char *p, const char *a) { return isTranslationOf(QString::fromLatin1(p), QString::fromLatin1(a)); };
    EXPECT_TRUE(is("firefox-i18n-fr", "firefox"));
    EXPECT_TRUE(is("libreoffice-fresh-pt-br", "libreoffice-fresh"));
    EXPECT_FALSE(is("libreoffice-fresh-fr", "libreoffice"));
    EXPECT_FALSE(is("foo-cli", "foo"));
    EXPECT_FALSE(is("foo-gtk", "foo"));
    EXPECT_FALSE(is("firefox", "firefox"));
}

TEST(Translations, WhatTheInstalledAppsLack)
{
    const auto lack = [](const QStringList &apps, const QSet<QString> &installed) {
        QStringList out;
        for (const MissingTranslation &t : missingTranslations(apps, QStringLiteral("fr_FR"), kRepository, installed))
            out.append(t.package);
        return out;
    };
    const QStringList apps{QStringLiteral("libreoffice-fresh"), QStringLiteral("gimp"), QStringLiteral("firefox")};
    EXPECT_EQ(lack(apps, {}), (QStringList{QStringLiteral("firefox-i18n-fr"), QStringLiteral("libreoffice-fresh-fr")}));
    EXPECT_EQ(lack(apps, {QStringLiteral("firefox-i18n-fr")}), QStringList{QStringLiteral("libreoffice-fresh-fr")});
}
