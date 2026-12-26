// The Store's search (spec SR6; audit 2, A6-02 and S2-18): everyday words, French beside English, in any order, with a slip.
#include "storesearch.h"
#include "storetest.h"

#include <gtest/gtest.h>

using namespace grassfield::store;

namespace {

StoreApp app(const char *name, const char *summary, const QStringList &keywords = {}, const char *summaryFr = "", const QStringList &keywordsFr = {},
             const char *package = "")
{
    StoreApp a;
    a.id = a.name.en = QString::fromUtf8(name);
    a.summary = {QString::fromUtf8(summary), QString::fromUtf8(summaryFr)};
    a.keywords = keywords;
    a.keywordsFr = keywordsFr;
    a.package = package[0] ? QString::fromLatin1(package) : a.id.toLower().remove(QLatin1Char(' '));
    a.packages = {a.package};
    return a;
}

// Names and words as Arch's data has them.
QList<StoreApp> apps()
{
    QList<StoreApp> all{
        app("LibreOffice", "Launch applications to create text documents, spreadsheets, presentations", {QStringLiteral("Microsoft Excel"), QStringLiteral("Microsoft Word"), QStringLiteral("OpenDocument Spreadsheet")}, "", {}, "libreoffice-fresh"),
        app("Gnumeric", "Calculation, analysis, and visualization of information", {QStringLiteral("spreadsheet")}),
        app("Firefox", "Fast, Private & Safe Web Browser", {QStringLiteral("web")}, "", {QStringLiteral("Navigateur")}),
        app("GNU Image Manipulation Program", "High-end image creation and manipulation", {QStringLiteral("GIMP"), QStringLiteral("Photoshop")}, "", {}, "gimp"),
        app("Secrets", "Manage your passwords", {}, "Gérez vos mots de passe", {QStringLiteral("mot de passe")}),
        app("Kdenlive", "Video Editor", {QStringLiteral("video")}, "Éditeur vidéo", {QStringLiteral("montage")}),
        app("VLC media player", "Read, capture, broadcast your multimedia streams"),
        app("Lollypop", "Music player"),
        app("Visual Studio Code", "Code editing", {}, "", {}, "visual-studio-code-bin"),
        app("Fire Station", "A game"),
    };
    all[6].name.fr = QStringLiteral("Lecteur multimédia VLC");
    all[0].others = {{QStringLiteral("LibreOffice Writer"), {}}, {QStringLiteral("LibreOffice Calc"), {}}};
    return all;
}

QStringList find(const char *query, const char *language = "fr")
{
    const QList<StoreApp> all = apps();
    QStringList out;
    for (const int i : searchApps(all, QString::fromUtf8(query), QString::fromLatin1(language)))
        out.append(all.at(i).id);
    return out;
}

} // namespace

TEST(StoreSearch, WordsInAnyOrderWithOrWithoutSpaces)
{
    EXPECT_EQ(find("libre office").value(0), QStringLiteral("LibreOffice"));
    EXPECT_EQ(find("office libre").value(0), QStringLiteral("LibreOffice")); // no word of it starts with "office", its name holds it
    EXPECT_EQ(find("LIBRE-OFFICE").value(0), QStringLiteral("LibreOffice"));
    EXPECT_EQ(find("gimp photo"), QStringList{QStringLiteral("GNU Image Manipulation Program")});
    EXPECT_EQ(find("writer").value(0), QStringLiteral("LibreOffice")); // an app of its package
    EXPECT_EQ(find("vs code"), QStringList{QStringLiteral("Visual Studio Code")});
    EXPECT_TRUE(find("").isEmpty());
    EXPECT_TRUE(find("zzzz").isEmpty());
}

TEST(StoreSearch, TheSessionsLanguageBesideEnglish)
{
    EXPECT_EQ(find("mot de passe"), QStringList{QStringLiteral("Secrets")});
    EXPECT_EQ(find("montage"), QStringList{QStringLiteral("Kdenlive")});
    EXPECT_EQ(find("editeur vidéo").value(0), QStringLiteral("Kdenlive"));
    EXPECT_EQ(find("password"), QStringList{QStringLiteral("Secrets")}) << "English is still understood";
    EXPECT_EQ(find("navigateur", "en"), QStringList{QStringLiteral("Firefox")}) << "an everyday word, whatever the session's language";
    EXPECT_TRUE(find("gérez", "en").isEmpty()) << "an English session is not answered by French summaries";
}

TEST(StoreSearch, EverydayWords)
{
    EXPECT_EQ(find("excel"), (QStringList{QStringLiteral("LibreOffice"), QStringLiteral("Gnumeric")}));
    EXPECT_EQ(find("un tableur").value(0), QStringLiteral("LibreOffice"));
    EXPECT_TRUE(find("tableur").contains(QStringLiteral("Gnumeric")));
    EXPECT_EQ(find("lecteur vidéo"), QStringList{QStringLiteral("VLC media player")});
    EXPECT_EQ(find("lecteur de musique"), QStringList{QStringLiteral("Lollypop")});
    EXPECT_EQ(everydayWords(QStringLiteral("montage vidéo")), QStringList{QStringLiteral("video editor")}) << "the longest phrase wins";
    EXPECT_TRUE(everydayWords(QStringLiteral("gimp")).isEmpty());
}

TEST(StoreSearch, ASlipOnlyWhenNothingMatches)
{
    EXPECT_EQ(find("firefoks"), QStringList{QStringLiteral("Firefox")});
    EXPECT_EQ(find("gmip"), QStringList{QStringLiteral("GNU Image Manipulation Program")});
    EXPECT_EQ(find("fierfox"), QStringList{QStringLiteral("Firefox")});
    EXPECT_EQ(find("fire").value(0), QStringLiteral("Firefox"));
    EXPECT_TRUE(closeWord(QStringLiteral("kdenlive"), QStringLiteral("kdnelive")));
    EXPECT_TRUE(closeWord(QStringLiteral("libreoffice"), QStringLiteral("libreofice")));
    EXPECT_FALSE(closeWord(QStringLiteral("wire"), QStringLiteral("fire"))) << "the first letter counts";
    EXPECT_FALSE(closeWord(QStringLiteral("cat"), QStringLiteral("car"))) << "too short";
    EXPECT_FALSE(closeWord(QStringLiteral("gnome"), QStringLiteral("games")));
}
