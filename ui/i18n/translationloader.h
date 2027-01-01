// Shared by the Grassfield.I18n QML plugin and the three apps (R5: one loader, no copies).
// English is the source language; a missing catalog simply leaves the source strings.
#pragma once

#include <QCoreApplication>
#include <QDir>
#include <QJsonObject>
#include <QLibraryInfo>
#include <QFile>
#include <QHash>
#include <QLocale>
#include <QRegularExpression>
#include <QString>
#include <QTranslator>
#include <QtEndian>

#include <mutex>

namespace grassfield::i18n {

// A dev session: GRASSFIELD_DEV exactly "1" and GRASSFIELD_SESSION not "1". The one run-mode predicate of ADR-0019,
// written out here until the C++ header apps/runmode.h (refactor wave 2, slice M6) reaches main; shell/lib/RunMode.js
// holds the same rule and tests/fixtures/run-mode-vectors.json the shared vectors.
inline bool devSession()
{
    return qgetenv("GRASSFIELD_DEV") == "1" && qgetenv("GRASSFIELD_SESSION") != "1";
}

// The catalogs. GRASSFIELD_TRANSLATIONS_DIR is dev plumbing (ADR-0019): honoured only in a dev session, so outside it
// the lock screen's and the polkit sheet's strings (and the apps') come only from the system catalogs, never from a
// directory the environment picks (re-review of 2b8e13a; tests/security/translations_dir.sh).
inline QString translationsDir()
{
    const QString dir = devSession() ? qEnvironmentVariable("GRASSFIELD_TRANSLATIONS_DIR") : QString();
    return dir.isEmpty() ? QStringLiteral("/usr/share/grassfield/translations") : dir;
}

// The language Grassfield speaks for a session in `name` ("es_MX"): that one when it is English or has a catalogue, else English
// there ("en_MX"). Without a catalogue the words are English: the names of the days and months must be too, or the clock reads
// "Thu" in one place and "jue" in another (audit 2, A7-09).
inline QString spokenLanguage(const QString &name)
{
    const QString language = name.section(QLatin1Char('_'), 0, 0);
    if (language == QLatin1String("en"))
        return name;
    const QDir dir(translationsDir());
    for (const QString &candidate : {name, language}) {
        if (dir.exists(QStringLiteral("grassfield_%1.qm").arg(candidate)))
            return name;
    }
    const QString territory = name.contains(QLatin1Char('_')) ? name.section(QLatin1Char('_'), -1) : QString();
    return territory.isEmpty() ? QStringLiteral("en") : QStringLiteral("en_") + territory;
}

// GRASSFIELD_LANG (dev override) wins; otherwise the system locale (LC_ALL/LC_MESSAGES/LANG), as Grassfield speaks it.
inline QString systemLanguage()
{
    const QString forced = qEnvironmentVariable("GRASSFIELD_LANG");
    if (!forced.isEmpty())
        return forced;
    const QString name = QLocale::system().name(); // "fr_FR", or "C" when unset
    return name == QLatin1String("C") ? QStringLiteral("en") : spokenLanguage(name);
}

// The language of the words, as a locale: "fr_FR" for "fr". What names a language or picks a translated name (a desktop entry's
// Name[fr], a keyboard layout's) reads this one, never the default locale, whose formats may be another region's (applyRegion).
inline QLocale uiLocale()
{
    QString lang = systemLanguage();
    lang.replace(QLatin1Char('-'), QLatin1Char('_'));
    return QLocale(lang.section(QLatin1Char('.'), 0, 0).section(QLatin1Char('@'), 0, 0));
}

// The language another program's name is read in (a desktop entry's Name[de]): the session's own, spoken by Grassfield or not, as the
// Dock and Apps read it (Quickshell's DesktopEntries). One app has one name on the screen (tests/shell/apps_grid_vs_files.sh).
inline QLocale entryLocale()
{
    return qEnvironmentVariableIsEmpty("GRASSFIELD_LANG") ? QLocale(QLocale::system().name()) : uiLocale();
}

// The context of each English text of a compiled catalog, read from its file (Qt's own format, qtbase's qtranslator.cpp: a magic of
// 16 bytes, then sections of a tag, a length and data; the messages section 0x69 holds each message as tagged fields, big-endian).
// Empty for a file that is not one, or that was compiled without its contexts.
inline QHash<QByteArray, QByteArray> catalogContexts(const QString &path)
{
    QHash<QByteArray, QByteArray> contexts;
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly))
        return contexts;
    const QByteArray data = file.readAll();
    if (!data.startsWith(QByteArray::fromHex("3cb86418caef9c95cd211cbf60a1bddd")))
        return contexts;
    const auto length = [&data](qsizetype at) { return at + 4 <= data.size() ? qsizetype(qFromBigEndian<quint32>(data.constData() + at)) : data.size(); };
    qsizetype at = 16;
    while (at + 5 <= data.size() && quint8(data[at]) != 0x69)
        at += 5 + length(at + 1);
    if (at + 5 > data.size())
        return contexts;
    const qsizetype end = qMin(data.size(), at + 5 + length(at + 1));
    QByteArray source, context;
    for (at += 5; at < end;) {
        const quint8 tag = quint8(data[at++]);
        if (tag == 1) { // the message's end
            if (!source.isEmpty() && !context.isEmpty() && !contexts.contains(source))
                contexts.insert(source, context);
            source.clear();
            context.clear();
        } else if (tag == 3 || tag == 6 || tag == 7 || tag == 8) { // translation, source text, context, comment
            const qsizetype size = length(at);
            if (size > end - at - 4)
                break;
            if (tag == 6)
                source = data.mid(at + 4, size);
            else if (tag == 7)
                context = data.mid(at + 4, size);
            at += 4 + size;
        } else {
            break;
        }
    }
    return contexts;
}

// Grassfield's catalog. The QML engine gives a qsTr() the context of the first file of the call stack whose address it can read, and
// Quickshell's addresses (qs:…) are none it can read: a text evaluated again because a shared control was clicked was therefore
// looked up under that control's name ("Button"), not found, and turned back into English under the user's eyes. A text its context
// does not have is looked up under the first one that has it. A text with several French names its own file where it is written
// (`just check-i18n`, part h). Qt's own texts (the contexts of its classes, QFileDialog…) are left to Qt's catalogs.
class Catalog : public QTranslator
{
public:
    using QTranslator::QTranslator;

    QString translate(const char *context, const char *sourceText, const char *disambiguation = nullptr, int n = -1) const override
    {
        const QString found = QTranslator::translate(context, sourceText, disambiguation, n);
        if (!found.isEmpty() || !context || !sourceText || (context[0] == 'Q' && context[1] >= 'A' && context[1] <= 'Z'))
            return found;
        // Read at the first text that needs it (texts are looked up from any thread).
        std::call_once(m_read, [this] { m_contexts = catalogContexts(filePath()); });
        const auto owner = m_contexts.constFind(QByteArray(sourceText));
        return owner == m_contexts.constEnd() || *owner == context ? found : QTranslator::translate(owner->constData(), sourceText, disambiguation, n);
    }

private:
    mutable std::once_flag m_read;
    mutable QHash<QByteArray, QByteArray> m_contexts;
};

// Loads grassfield_<lang>.qm ("fr_FR" falls back to "fr") and installs it on the application.
// Returns the translator now installed (owned by the application), or nullptr for English / no catalog.
inline QTranslator *install(const QString &language, QTranslator *previous = nullptr)
{
    if (previous) {
        QCoreApplication::removeTranslator(previous);
        delete previous;
    }
    QString lang = language;
    lang.replace(QLatin1Char('-'), QLatin1Char('_'));
    lang = lang.section(QLatin1Char('.'), 0, 0).section(QLatin1Char('@'), 0, 0);
    if (lang.isEmpty())
        return nullptr;
    // Dates, numbers and Qt.locale() follow the UI language too (also with the GRASSFIELD_LANG override).
    QLocale::setDefault(QLocale(lang));
    if (lang.startsWith(QLatin1String("en")))
        return nullptr;

    const QDir dir(translationsDir());
    auto *translator = new Catalog(QCoreApplication::instance());
    for (const QString &candidate : {lang, lang.section(QLatin1Char('_'), 0, 0)}) {
        if (translator->load(dir.absoluteFilePath(QStringLiteral("grassfield_%1.qm").arg(candidate)))) {
            QCoreApplication::installTranslator(translator);
            return translator;
        }
    }
    delete translator;
    return nullptr;
}

// The locale whose formats dates, times and numbers use (`region.formats`, Settings > General > Language & Region). "auto" (or
// anything that is not a locale name, the contract's localeName rule): the language's own. A locale name such as "fr_CH": the
// language's words with that region's formats (the region changes the formats, never the words: docs/specs/i18n.md), i.e. the language in
// that territory when Qt has it ("en" + "fr_CH" = en_CH); else that region's own locale (Qt has no fr_US: the formats of en_US
// then come with its words).
inline QLocale formatsLocale(const QString &language, const QString &formats)
{
    static const QRegularExpression name(QRegularExpression::anchoredPattern(QStringLiteral("[a-z]{2,3}(_[A-Z][a-z]{3})?_([A-Z]{2}|[0-9]{3})")));
    QString lang = language;
    lang.replace(QLatin1Char('-'), QLatin1Char('_'));
    const QLocale words(lang.section(QLatin1Char('.'), 0, 0).section(QLatin1Char('@'), 0, 0));
    if (!name.match(formats).hasMatch())
        return words;
    const QLocale chosen(formats);
    const QLocale pair(words.language(), chosen.territory());
    return pair.language() == words.language() && pair.territory() == chosen.territory() ? pair : chosen;
}

// The region chosen in Settings (`region.formats` of grassfield.json, `config`) for the dates, the times and the numbers of an app:
// one region for the whole session, as the shell's Translator.formats. Each app calls it where it reads its settings, at its start
// and at every change of the file. What is already on screen follows when it is next drawn.
inline void applyRegion(const QJsonObject &config)
{
    const QString formats = config.value(QStringLiteral("region")).toObject().value(QStringLiteral("formats")).toString();
    QLocale::setDefault(formatsLocale(systemLanguage(), formats));
}

// Call before creating the QML engine. Qt's own words come with ours (the command line's help, Qt's dialogs): one language per
// screen.
inline void installForApplication()
{
    const QLocale language = uiLocale();
    if (language.language() != QLocale::English && language.language() != QLocale::C) {
        auto *qt = new QTranslator(QCoreApplication::instance());
        if (qt->load(language, QStringLiteral("qtbase"), QStringLiteral("_"), QLibraryInfo::path(QLibraryInfo::TranslationsPath)))
            QCoreApplication::installTranslator(qt);
        else
            delete qt;
    }
    install(systemLanguage());
}

} // namespace grassfield::i18n
