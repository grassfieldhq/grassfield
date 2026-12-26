#include "translations.h"

#include <QLocale>
#include <QRegularExpression>

#include <algorithm>

namespace grassfield::store {

namespace {

// "fr_FR.UTF-8" -> {"fr", "fr"}: the language and the region, lower case, "" when there is none.
struct Tongue {
    QString language, region;
};
Tongue tongue(const QString &locale)
{
    const QStringList parts = locale.section(QLatin1Char('.'), 0, 0).section(QLatin1Char('@'), 0, 0).toLower().replace(QLatin1Char('-'), QLatin1Char('_')).split(QLatin1Char('_'));
    static const QRegularExpression language(QStringLiteral(R"(\A[a-z]{2,3}\z)")), region(QStringLiteral(R"(\A[a-z]{2}\z)"));
    if (!language.match(parts.value(0)).hasMatch() || parts.value(0) == QLatin1String("c"))
        return {};
    return {parts.value(0), region.match(parts.value(1)).hasMatch() ? parts.value(1) : QString()};
}

} // namespace

QString translationPackage(const QString &app, const QString &locale, const QSet<QString> &repository)
{
    const Tongue t = tongue(locale);
    if (t.language.isEmpty() || (t.language == QLatin1String("en") && (t.region.isEmpty() || t.region == QLatin1String("us"))))
        return {};
    QStringList codes;
    if (!t.region.isEmpty())
        codes.append(t.language + QLatin1Char('-') + t.region);
    if (t.language != QLatin1String("en"))
        codes.append(t.language);
    for (const QString &code : std::as_const(codes)) {
        for (const QString &name : {app + QStringLiteral("-i18n-") + code, app + QLatin1Char('-') + code}) {
            if (repository.contains(name))
                return name;
        }
    }
    return {};
}

QString dictionaryPackage(const QString &locale, const QSet<QString> &repository, const QSet<QString> &installed)
{
    const Tongue t = tongue(locale);
    if (t.language.isEmpty())
        return {};
    const QString base = QStringLiteral("hunspell-") + t.language;
    const auto sameLanguage = [&base](const QString &name) {
        return name == base || name.startsWith(base + QLatin1Char('-')) || name.startsWith(base + QLatin1Char('_'));
    };
    if (std::any_of(installed.cbegin(), installed.cend(), sameLanguage))
        return {};
    // The region's own, the language's only one, then the widest: hunspell-fr-comprehensive takes both French spellings,
    // hunspell-es_any every country's words.
    QStringList names{base, base + QStringLiteral("-comprehensive"), base + QStringLiteral("_any")};
    if (!t.region.isEmpty())
        names.prepend(base + QLatin1Char('_') + t.region);
    for (const QString &name : std::as_const(names)) {
        if (repository.contains(name))
            return name;
    }
    return {};
}

bool isTranslationOf(const QString &package, const QString &app)
{
    static const QRegularExpression rest(QStringLiteral(R"(\A-(?:i18n-)?([a-z]{2,3})(?:-[a-z0-9]{2,8})?\z)"));
    if (app.isEmpty() || !package.startsWith(app + QLatin1Char('-')))
        return false;
    const QRegularExpressionMatch m = rest.match(package.mid(app.size()));
    return m.hasMatch() && QLocale(m.captured(1)).language() != QLocale::C;
}

QList<MissingTranslation> missingTranslations(const QStringList &apps, const QString &locale, const QSet<QString> &repository,
                                              const QSet<QString> &installed)
{
    QStringList sorted = apps;
    sorted.sort();
    sorted.removeDuplicates();
    QList<MissingTranslation> out;
    for (const QString &app : std::as_const(sorted)) {
        const QString package = translationPackage(app, locale, repository);
        if (!package.isEmpty() && !installed.contains(package))
            out.append({app, package});
    }
    return out;
}

} // namespace grassfield::store
