#include "storesearch.h"

#include <QSet>

#include <algorithm>

namespace grassfield::store {

namespace {

constexpr qsizetype kInsideLength = 3;   // a word this long is also found inside the app's name ("office" of LibreOffice)
constexpr qsizetype kSlipLength = 4;     // a word this long forgives one letter,
constexpr qsizetype kTwoSlipsLength = 8; // and this long, two

// The words of a sentence that say nothing of what is looked for (SearchIndex.js STOP_WORDS).
const QSet<QString> &smallWords()
{
    static const QSet<QString> words{
        QStringLiteral("a"),   QStringLiteral("an"),  QStringLiteral("the"), QStringLiteral("of"),  QStringLiteral("to"),   QStringLiteral("on"),
        QStringLiteral("in"),  QStringLiteral("my"),  QStringLiteral("and"), QStringLiteral("or"),  QStringLiteral("for"),  QStringLiteral("le"),
        QStringLiteral("la"),  QStringLiteral("les"), QStringLiteral("l"),   QStringLiteral("un"),  QStringLiteral("une"),  QStringLiteral("des"),
        QStringLiteral("de"),  QStringLiteral("du"),  QStringLiteral("d"),   QStringLiteral("et"),  QStringLiteral("ou"),   QStringLiteral("mon"),
        QStringLiteral("ma"),  QStringLiteral("mes"), QStringLiteral("au"),  QStringLiteral("aux"), QStringLiteral("en"),   QStringLiteral("sur"),
        QStringLiteral("pour")};
    return words;
}

QStringList splitWords(const QString &text)
{
    return foldWords(text).split(QLatin1Char(' '), Qt::SkipEmptyParts);
}

// The words that carry a query's meaning: the small ones go, unless there is nothing else.
QStringList queryWords(const QString &query)
{
    const QStringList all = splitWords(query);
    QStringList kept;
    for (const QString &w : all) {
        if (!smallWords().contains(w))
            kept.append(w);
    }
    return kept.isEmpty() ? all : kept;
}

SearchText searchText(const QString &text)
{
    const QStringList words = splitWords(text);
    return {words, words.join(QString())};
}

void addText(QList<SearchText> *list, const QString &text)
{
    const SearchText t = searchText(text);
    if (!t.words.isEmpty() && std::none_of(list->cbegin(), list->cend(), [&t](const SearchText &o) { return o.words == t.words; }))
        list->append(t);
}

bool startsAWord(const QStringList &words, const QString &typed)
{
    return std::any_of(words.cbegin(), words.cend(), [&typed](const QString &w) { return w.startsWith(typed); });
}

// The query's words, together and in order, from the start of one of the text's words; its spaces do not count.
bool inARow(const SearchText &text, const QString &tight)
{
    qsizetype from = 0;
    for (const QString &w : text.words) {
        if (QStringView(text.tight).mid(from).startsWith(tight))
            return true;
        from += w.size();
    }
    return false;
}

template <typename Match> bool everyWord(const QStringList &typed, const QStringList &words, Match match)
{
    return std::all_of(typed.cbegin(), typed.cend(), [&](const QString &t) {
        return std::any_of(words.cbegin(), words.cend(), [&](const QString &w) { return match(w, t); });
    });
}

// How well an app answers, 0 the best, -1 not at all.
int rankOf(const SearchEntry &e, const QStringList &typed, const QString &tight)
{
    for (const SearchText &n : e.names) {
        if (n.tight.startsWith(tight))
            return 0;
    }
    for (const SearchText &n : e.names) {
        if (inARow(n, tight))
            return 1;
    }
    for (const SearchText &n : e.names) {
        if (std::all_of(typed.cbegin(), typed.cend(), [&n](const QString &t) { return startsAWord(n.words, t); }))
            return 2;
    }
    for (const SearchText &k : e.keywords) {
        if (inARow(k, tight))
            return 3;
    }
    for (const SearchText &n : e.names) { // inside a word of the name: under what the app says of itself ("word" of "Password")
        const auto inName = [&n](const QString &t) { return startsAWord(n.words, t) || (t.size() >= kInsideLength && n.tight.contains(t)); };
        if (n.tight.contains(tight) || std::all_of(typed.cbegin(), typed.cend(), inName))
            return 4;
    }
    for (const SearchText &s : e.summaries) {
        if (inARow(s, tight))
            return 5;
    }
    if (std::any_of(e.packages.cbegin(), e.packages.cend(), [&tight](const QString &p) { return p.contains(tight); }))
        return 6;
    return everyWord(typed, e.all, [](const QString &w, const QString &t) { return w.startsWith(t); }) ? 7 : -1;
}

// The same with a slip in the words: the name's first.
int closeRank(const SearchEntry &e, const QStringList &typed)
{
    for (const SearchText &n : e.names) {
        if (everyWord(typed, n.words, closeWord))
            return 0;
    }
    return everyWord(typed, e.all, closeWord) ? 1 : -1;
}

// The letters added, left out, changed or swapped with their neighbour between `a` and `b`; more than `max` reads max + 1.
int slips(QStringView a, QStringView b, int max)
{
    if (qAbs(a.size() - b.size()) > max)
        return max + 1;
    QList<int> before(b.size() + 1), last(b.size() + 1), row(b.size() + 1);
    for (qsizetype j = 0; j <= b.size(); ++j)
        last[j] = int(j);
    for (qsizetype i = 1; i <= a.size(); ++i) {
        row[0] = int(i);
        int best = row[0];
        for (qsizetype j = 1; j <= b.size(); ++j) {
            row[j] = std::min({last[j] + 1, row[j - 1] + 1, last[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1)});
            if (i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1])
                row[j] = std::min(row[j], before[j - 2] + 1);
            best = std::min(best, row[j]);
        }
        if (best > max)
            return max + 1;
        before = last;
        last = row;
    }
    return last[b.size()];
}

} // namespace

QString foldWords(const QString &text)
{
    const QString decomposed = text.normalized(QString::NormalizationForm_KD).toCaseFolded();
    QString out;
    out.reserve(decomposed.size());
    for (const QChar c : decomposed) {
        if (c == QChar(u'œ')) {
            out += QLatin1String("oe");
        } else if (c == QChar(u'æ')) {
            out += QLatin1String("ae");
        } else if (c == QChar(u'ß')) {
            out += QLatin1String("ss");
        } else if (c.isLetterOrNumber() || c.isSurrogate()) {
            out += c;
        } else if (!c.isMark() && !out.isEmpty() && out.back() != QLatin1Char(' ')) {
            out += QLatin1Char(' ');
        }
    }
    return out.trimmed();
}

QList<SearchEntry> searchIndex(const QList<StoreApp> &apps, const QString &language)
{
    QList<SearchEntry> out;
    out.reserve(apps.size());
    const bool french = language == QLatin1String("fr");
    const auto texts = [french, &language](QList<SearchText> *list, const LocalizedText &t) {
        addText(list, t.pick(language));
        if (french)
            addText(list, t.en);
    };
    for (const StoreApp &a : apps) {
        SearchEntry e;
        texts(&e.names, a.name);
        texts(&e.summaries, a.summary);
        for (const LocalizedText &other : a.others)
            texts(&e.keywords, other);
        for (const QString &k : a.keywords)
            addText(&e.keywords, k);
        if (french) {
            for (const QString &k : a.keywordsFr)
                addText(&e.keywords, k);
        }
        for (const QString &p : a.packages.isEmpty() ? QStringList{a.package} : a.packages) {
            if (const QString tight = splitWords(p).join(QString()); !tight.isEmpty())
                e.packages.append(tight);
        }
        QSet<QString> seen;
        const auto add = [&e, &seen](const QStringList &words) {
            for (const QString &w : words) {
                if (!seen.contains(w)) {
                    seen.insert(w);
                    e.all.append(w);
                }
            }
        };
        for (const QList<SearchText> *list : {&e.names, &e.keywords, &e.summaries}) {
            for (const SearchText &t : *list)
                add(t.words);
        }
        add(e.packages);
        out.append(e);
    }
    return out;
}

bool closeWord(const QString &word, const QString &typed)
{
    if (word.startsWith(typed))
        return true;
    // The first letter counts: a slip on it is rare, and without it short words would find each other ("fire", "wire").
    if (typed.size() < kSlipLength || word.size() < kSlipLength - 1 || word.front() != typed.front())
        return false;
    const int max = typed.size() >= kTwoSlipsLength ? 2 : 1;
    // The whole word, or its beginning as long as what is typed (a letter more or less).
    if (slips(word, typed, max) <= max)
        return true;
    for (qsizetype length = typed.size() - max; length <= typed.size() + max; ++length) {
        if (length < word.size() && length >= kSlipLength - 1 && slips(QStringView(word).left(length), typed, max) <= max)
            return true;
    }
    return false;
}

QStringList everydayWords(const QString &query)
{
    // Few on purpose: words people say in French or by a well-known app's name, that AppStream's data says otherwise. Folded.
    static const struct {
        const char *said;
        const char *means; // one or more, separated by |
    } kWords[] = {
        {"excel", "spreadsheet"},
        {"tableur", "spreadsheet"},
        {"feuille calcul", "spreadsheet"},
        {"word", "word processor"},
        {"traitement texte", "word processor"},
        {"powerpoint", "presentation"},
        {"bureautique", "office suite|office"},
        {"diaporama", "presentation|slideshow"},
        {"outlook", "email"},
        {"courrier", "email|mail client"},
        {"messagerie", "email|instant messaging"},
        {"mot passe", "password"},
        {"mots passe", "password"},
        {"photoshop", "image editor|image manipulation"},
        {"retouche photo", "image editor|photo editor|image manipulation"},
        {"dessin", "drawing|painting"},
        {"illustrator", "vector graphics"},
        {"montage", "video editor"},
        {"montage video", "video editor"},
        {"lecteur video", "video player|media player"},
        {"lecteur musique", "music player"},
        {"lecteur pdf", "pdf viewer|document viewer"},
        {"enregistrer ecran", "screen recorder|screencast"},
        {"navigateur", "web browser"},
        {"vs code", "visual studio code"},
        {"vscode", "visual studio code"},
        {"calculatrice", "calculator"},
        {"agenda", "calendar"},
        {"calendrier", "calendar"},
        {"sauvegarde", "backup"},
        {"numeriser", "scanner"},
        {"graver", "burn"},
        {"echecs", "chess"},
        {"visio", "video conferencing|video call"},
        {"visioconference", "video conferencing|video call"},
        {"livre numerique", "ebook|e-book"},
        {"liseuse", "ebook|e-book"},
        {"comptabilite", "accounting|finance"},
        {"dictaphone", "audio recorder|sound recorder"},
        {"telecharger", "download manager"},
        {"zip", "archive manager|archiving tool"},
        {"jeu", "game"},
        {"jeux", "game"},
    };
    const QStringList typed = queryWords(query);
    const QString padded = QLatin1Char(' ') + typed.join(QLatin1Char(' ')) + QLatin1Char(' ');
    QStringList out;
    // The longest phrase first ("montage video" before "montage").
    qsizetype longest = 0;
    for (const auto &w : kWords) {
        const QString said = QLatin1Char(' ') + QLatin1String(w.said) + QLatin1Char(' ');
        const qsizetype at = padded.indexOf(said);
        if (at < 0 || said.size() < longest)
            continue;
        if (said.size() > longest)
            out.clear();
        longest = said.size();
        const QStringList meanings = QString::fromLatin1(w.means).split(QLatin1Char('|'));
        for (const QString &means : meanings)
            out.append((padded.left(at) + QLatin1Char(' ') + means + QLatin1Char(' ') + padded.mid(at + said.size())).simplified());
    }
    return out;
}

QList<int> searchApps(const QList<SearchEntry> &index, const QString &query, int limit)
{
    const QStringList typed = queryWords(query);
    if (typed.isEmpty())
        return {};
    QList<QPair<int, int>> ranked; // rank, index
    struct Meaning {
        QStringList words;
        QString tight;
    };
    QList<Meaning> meanings{{typed, typed.join(QString())}};
    for (const QString &other : everydayWords(query)) {
        const QStringList words = queryWords(other);
        meanings.append({words, words.join(QString())});
    }
    for (int i = 0; i < index.size(); ++i) {
        int best = -1;
        for (qsizetype m = 0; m < meanings.size() && best < 0; ++m) {
            const int rank = rankOf(index.at(i), meanings.at(m).words, meanings.at(m).tight);
            if (rank >= 0)
                best = rank + (m == 0 ? 0 : 10); // what the words were taken to mean, after what they say
        }
        if (best >= 0)
            ranked.append({best, i});
    }
    if (ranked.isEmpty()) {
        for (int i = 0; i < index.size(); ++i) {
            if (const int rank = closeRank(index.at(i), typed); rank >= 0)
                ranked.append({rank, i});
        }
    }
    std::stable_sort(ranked.begin(), ranked.end(), [](const auto &x, const auto &y) { return x.first < y.first; });
    QList<int> out;
    for (const auto &r : ranked) {
        if (out.size() >= limit)
            break;
        out.append(r.second);
    }
    return out;
}

QList<int> searchApps(const QList<StoreApp> &apps, const QString &query, const QString &language, int limit)
{
    return searchApps(searchIndex(apps, language), query, limit);
}

} // namespace grassfield::store
