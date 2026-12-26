// Text folded for a match a person types (S2-14 of the audit of 2026-12-24; ADR-0080): without case and without accents, so
// "editeur" finds "Éditeur de texte" as Search and Settings' search do (ui/Grassfield/Ui/SearchIndex.js, TypeAhead.js). Only for
// comparing: what is shown keeps its own letters.
#pragma once

#include <QString>

namespace grassfield::apps {

inline QString foldText(const QString &text)
{
    const QString decomposed = text.normalized(QString::NormalizationForm_D);
    QString out;
    out.reserve(decomposed.size());
    for (const QChar c : decomposed) {
        const QChar::Category cat = c.category();
        if (cat != QChar::Mark_NonSpacing && cat != QChar::Mark_SpacingCombining && cat != QChar::Mark_Enclosing)
            out.append(c);
    }
    return out.toCaseFolded().normalized(QString::NormalizationForm_C);
}

} // namespace grassfield::apps
