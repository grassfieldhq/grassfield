#include "renamelogic.h"

#include "filelogic.h"

#include <QDeadlineTimer>
#include <QHash>
#include <QRegularExpression>
#include <QSet>

namespace RenameLogic
{
namespace
{
// The name's stem and its extension with the dot (".txt"; "" for a folder, a dot file without another dot, no dot).
QPair<QString, QString> split(const QString &name, bool isDir)
{
    const int stem = FileLogic::baseNameLength(name, isDir);
    return {name.left(stem), name.mid(stem)};
}

// The replacement of one match: `\1` to `\99` are the pattern's groups, read as QString::replace(QRegularExpression)
// reads them (two digits when that group exists), and everything else is itself.
void appendReplacement(QString &out, const QString &with, const QRegularExpressionMatch &match, int groups)
{
    for (qsizetype i = 0; i < with.size(); ++i) {
        if (with.at(i) == QLatin1Char('\\') && i + 1 < with.size()) {
            int group = with.at(i + 1).digitValue();
            if (group > 0 && group <= groups) {
                qsizetype used = 1;
                const int second = i + 2 < with.size() ? with.at(i + 2).digitValue() : -1;
                if (second >= 0 && group * 10 + second <= groups) {
                    group = group * 10 + second;
                    used = 2;
                }
                out += match.capturedView(group);
                i += used;
                continue;
            }
        }
        out += with.at(i);
    }
}

// `text` with every match replaced; false when the engine gave up (its match limit) or `end` came. QString::replace says nothing
// of the first: it would rename with what was matched before.
bool replaceMatches(const QString &text, const QRegularExpression &re, const QString &with, const QDeadlineTimer &end, QString *out)
{
    out->clear();
    qsizetype from = 0;
    bool endsEmpty = false;
    QRegularExpressionMatchIterator it = re.globalMatch(text);
    while (it.hasNext()) {
        if (end.hasExpired())
            return false;
        const QRegularExpressionMatch match = it.next();
        endsEmpty = match.capturedLength() == 0 && match.capturedEnd() == text.size();
        *out += QStringView(text).mid(from, match.capturedStart() - from);
        appendReplacement(*out, with, match, re.captureCount());
        from = match.capturedEnd();
    }
    *out += QStringView(text).mid(from);
    // After an empty match at the end of the text Qt looks past it, which leaves the iterator not valid: nothing was cut short.
    return it.isValid() || endsEmpty;
}
} // namespace

QStringList newNames(const QStringList &names, const QList<bool> &isDir, const Options &options, const QDateTime &now, PatternProblem *problem)
{
    QStringList out;
    out.reserve(names.size());
    const bool pattern = options.mode == Mode::Replace && options.pattern && !options.find.isEmpty();
    // Letters, digits and word boundaries of every script (é is a letter).
    const QRegularExpression re = pattern ? QRegularExpression(options.find, QRegularExpression::UseUnicodePropertiesOption
                                                                   | (options.matchCase ? QRegularExpression::NoPatternOption : QRegularExpression::CaseInsensitiveOption))
                                          : QRegularExpression();
    if (pattern && !re.isValid()) {
        if (problem)
            *problem = {PatternProblem::Kind::Invalid, re.errorString(), re.patternErrorOffset(), QString()};
        return {};
    }
    const QDeadlineTimer end(patternBudgetMs);
    for (int i = 0; i < names.size(); ++i) {
        const auto [stem, ext] = split(names.at(i), i < isDir.size() && isDir.at(i));
        switch (options.mode) {
        case Mode::Replace:
            if (options.find.isEmpty()) {
                out.append(names.at(i));
            } else if (pattern) {
                QString replaced;
                if (end.hasExpired() || !replaceMatches(stem, re, options.replaceWith, end, &replaced)) {
                    if (problem)
                        *problem = {PatternProblem::Kind::MatchLimit, QString(), -1, names.at(i)};
                    return {};
                }
                out.append(replaced + ext);
            } else {
                out.append(QString(stem).replace(options.find, options.replaceWith, options.matchCase ? Qt::CaseSensitive : Qt::CaseInsensitive) + ext);
            }
            break;
        case Mode::Add:
            out.append(options.where == Where::BeforeName ? options.addText + stem + ext : stem + options.addText + ext);
            break;
        case Mode::Format: {
            const int n = options.startAt + i;
            QString mark;
            switch (options.format) {
            case Format::NameAndIndex:
                mark = QString::number(n);
                break;
            case Format::NameAndCounter:
                mark = QStringLiteral("%1").arg(n, 5, 10, QLatin1Char('0'));
                break;
            case Format::NameAndDate:
                // A date per item would give every item the same name: the date, then the index after the first.
                mark = now.toString(QStringLiteral("yyyy-MM-dd 'at' HH.mm.ss")) + (i > 0 ? QStringLiteral(" ") + QString::number(i + 1) : QString());
                break;
            }
            const QString base = options.customFormat;
            const QString name = base.isEmpty() ? mark : options.where == Where::BeforeName ? mark + QLatin1Char(' ') + base : base + QLatin1Char(' ') + mark;
            out.append(name + ext);
            break;
        }
        }
    }
    return out;
}

Problem check(const QStringList &oldNames, const QStringList &newNames, const QStringList &folders, QString *name)
{
    auto report = [name](Problem p, const QString &which) {
        if (name)
            *name = which;
        return p;
    };
    if (oldNames.size() != newNames.size() || oldNames.size() != folders.size())
        return report(Problem::InvalidName, QString());
    bool changes = false;
    QSet<QString> seen;
    QSet<QString> sources;
    for (int i = 0; i < oldNames.size(); ++i)
        sources.insert(folders.at(i) + QLatin1Char('/') + oldNames.at(i));
    for (int i = 0; i < newNames.size(); ++i) {
        const QString &n = newNames.at(i);
        if (!FileLogic::isValidFileName(n))
            return report(Problem::InvalidName, n);
        const QString target = folders.at(i) + QLatin1Char('/') + n;
        if (seen.contains(target))
            return report(Problem::Duplicate, n);
        seen.insert(target);
        if (n != oldNames.at(i)) {
            changes = true;
            if (sources.contains(target))
                return report(Problem::TakenInBatch, n);
        }
    }
    return changes ? Problem::None : report(Problem::NothingChanges, QString());
}

} // namespace RenameLogic
