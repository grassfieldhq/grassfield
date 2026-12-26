// An app in the person's language (audit 2, A6-17): on Arch Linux the translation of an app is often a package of its own,
// "<app>-i18n-<language>" (firefox-i18n-fr) or "<app>-<language>" (libreoffice-fresh-fr, -pt-br), and the spelling dictionaries
// are others (hunspell-fr-comprehensive). The Store adds them to the plan of a repository app, takes the translations away with
// it, and says which installed apps have one to add (`--translations`, Settings > General > Language & Region). The root helper
// checks the same names again (grassfield-store-helper, translation_of). Pure.
#pragma once

#include <QList>
#include <QSet>
#include <QString>
#include <QStringList>

namespace grassfield::store {

// The translation of `app` for a locale ("fr_FR"), among the names the repositories have; "" when there is none, or when the
// app already speaks it (English of the United States: what apps are written in).
QString translationPackage(const QString &app, const QString &locale, const QSet<QString> &repository);
// The spelling dictionary of that language, "" when there is none or one is installed already.
QString dictionaryPackage(const QString &locale, const QSet<QString> &repository, const QSet<QString> &installed);
// Whether `package` is named as a translation of `app`, in any language.
bool isTranslationOf(const QString &package, const QString &app);

struct MissingTranslation {
    QString app;     // the installed app's package
    QString package; // its translation, not installed
};
// The installed apps (`apps`: packages that own an application entry) whose translation is not installed, by package name.
QList<MissingTranslation> missingTranslations(const QStringList &apps, const QString &locale, const QSet<QString> &repository,
                                              const QSet<QString> &installed);

} // namespace grassfield::store
