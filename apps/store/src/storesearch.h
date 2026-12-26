// The Store's search (spec SR6): words typed as a person types them, read as the shell's Search and Settings read them
// (ui/Grassfield/Ui/SearchIndex.js, the one matcher of the product; its rules are repeated here because the Store searches a
// few thousand apps on a worker thread, in C++). Pure.
//   - case, accents, hyphens, apostrophes and spaces do not count ("libre office" is "LibreOffice"); the words come in any
//     order; the small words of a sentence ("de", "the") are dropped; a word matches at the start of a word, and inside one
//     in the app's own name only;
//   - every word is looked for in the name, the keywords, the summary and the package's name, those of the session's language
//     beside the English ones, and those of the other apps the package holds;
//   - a few everyday words ask for what AppStream says in others ("tableur", "excel": spreadsheet): everydayWords;
//   - only when nothing at all matches, a slip is forgiven: one letter in a word of four or more, two in one of eight or more.
#pragma once

#include "storemodel.h"

namespace grassfield::store {

// A text's words, folded and separated by single spaces (lower case, no accents, no punctuation).
QString foldWords(const QString &text);

// One app's texts as the search reads them, made once per snapshot (searchIndex): folding them at each key would take longer
// than the search.
struct SearchText {
    QStringList words;
    QString tight; // the words without their spaces
};
struct SearchEntry {
    QList<SearchText> names;     // the session's language's name, the English one
    QList<SearchText> keywords;  // and the names of the package's other apps
    QList<SearchText> summaries;
    QStringList packages; // without punctuation
    QStringList all;      // every word of the above, once
};
QList<SearchEntry> searchIndex(const QList<StoreApp> &apps, const QString &language);

// Whether the word `typed` is `word`, or its beginning, but for a slip (above).
bool closeWord(const QString &word, const QString &typed);

// What an everyday word or phrase asks for, in AppStream's words: `query` with it replaced, one per meaning ({} for none).
QStringList everydayWords(const QString &query);

// Indexes into the list the index was made of, best first (name prefixes first), at most `limit`.
QList<int> searchApps(const QList<SearchEntry> &index, const QString &query, int limit = 200);
// The same, its index made for this one search.
QList<int> searchApps(const QList<StoreApp> &apps, const QString &query, const QString &language, int limit = 200);

} // namespace grassfield::store
