#include "renamelogic.h"

#include "filelogic.h"

#include <QHash>
#include <QLocale>
#include <QRegularExpression>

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

QRegularExpression expressionOf(const Options &options)
{
    // The bound goes first in the pattern (PCRE's own syntax); it counts for what it finds, not for its groups or its length.
    static const QString bound = QStringLiteral("(*LIMIT_MATCH=%1)").arg(kMatchSteps);
    return QRegularExpression(bound + options.find, options.matchCase ? QRegularExpression::NoPatternOption : QRegularExpression::CaseInsensitiveOption);
}

QString lettersOf(const QString &text, Case letters)
{
    const QLocale locale;
    switch (letters) {
    case Case::Lower:
        return locale.toLower(text);
    case Case::Upper:
        return locale.toUpper(text);
    case Case::Words:
    case Case::First:
        break;
    }
    QString out;
    bool inWord = false;
    bool first = true;
    for (const QChar c : locale.toLower(text)) {
        // "l’été" is one word, and so is what a mark (a combining accent) or a digit is part of.
        const bool part = c.isLetterOrNumber() || c.isMark() || c.isSurrogate() || c == QLatin1Char('\'') || c == QChar(0x2019);
        out += c.isLetter() && !inWord && (first || letters == Case::Words) ? locale.toUpper(QString(c)) : QString(c);
        first = first && !c.isLetter();
        inWord = part;
    }
    return out;
}

// `change` on the part asked for. An extension is what follows the dot; a name without one has none to change.
QString changed(const QString &stem, const QString &ext, Part part, const std::function<QString(const QString &)> &change)
{
    switch (part) {
    case Part::Name:
        return change(stem) + ext;
    case Part::Extension:
        return ext.isEmpty() ? stem : stem + QLatin1Char('.') + change(ext.mid(1));
    case Part::All:
        break;
    }
    return change(stem + ext);
}
} // namespace

int expressionError(const Options &options)
{
    if (options.mode != Mode::Replace || !options.expression || options.find.isEmpty())
        return -1;
    const QRegularExpression re = expressionOf(options);
    const auto bound = expressionOf(Options{}).pattern().size();
    return re.isValid() ? -1 : qMax<int>(0, int(re.patternErrorOffset() - bound));
}

QStringList newNames(const QStringList &names, const QList<bool> &isDir, const Options &options, const QDateTime &now, const QList<QDateTime> &taken, bool *tooLong)
{
    bool givenUp = false;
    QStringList out;
    out.reserve(names.size());
    const bool usable = expressionError(options) < 0;
    const QRegularExpression re = options.expression && usable ? expressionOf(options) : QRegularExpression();
    // The names given for one second, in one form for all cases.
    QHash<QString, int> seconds;
    for (int i = 0; i < names.size(); ++i) {
        const auto [stem, ext] = split(names.at(i), i < isDir.size() && isDir.at(i));
        switch (options.mode) {
        case Mode::Replace:
            if (options.find.isEmpty() || !usable) {
                out.append(names.at(i));
                break;
            }
            out.append(changed(stem, ext, options.part, [&](const QString &text) {
                if (options.expression) {
                    // One pass to know that it ends: replace() would keep what it found before it gave up.
                    auto it = re.globalMatch(text);
                    while (!givenUp && it.hasNext())
                        it.next();
                    givenUp = givenUp || !it.isValid();
                    if (givenUp)
                        return text;
                    return QString(text).replace(re, options.replaceWith);
                }
                return QString(text).replace(options.find, options.replaceWith, options.matchCase ? Qt::CaseSensitive : Qt::CaseInsensitive);
            }));
            break;
        case Mode::Case:
            out.append(changed(stem, ext, options.part, [&](const QString &text) { return lettersOf(text, options.letters); }));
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
            case Format::NameAndTaken: {
                // Its date, in a form that sorts as time goes; one that is not known yet keeps its name.
                const QDateTime when = i < taken.size() ? taken.at(i) : QDateTime();
                if (!when.isValid())
                    break;
                mark = when.toString(QStringLiteral("yyyy-MM-dd HH.mm.ss"));
                if (const int again = ++seconds[mark + ext.toLower()]; again > 1)
                    mark += QLatin1Char(' ') + QString::number(again);
                break;
            }
            }
            if (mark.isEmpty()) {
                out.append(names.at(i));
                break;
            }
            const QString base = options.customFormat;
            const QString name = base.isEmpty() ? mark : options.where == Where::BeforeName ? mark + QLatin1Char(' ') + base : base + QLatin1Char(' ') + mark;
            out.append(name + ext);
            break;
        }
        }
    }
    if (tooLong)
        *tooLong = givenUp;
    return givenUp ? names : out;
}

QList<Problem> problems(const QStringList &newNames, const QStringList &folders)
{
    QList<Problem> out(newNames.size(), Problem::None);
    QHash<QString, int> first;
    for (int i = 0; i < newNames.size(); ++i) {
        const QString &n = newNames.at(i);
        if (!FileLogic::isValidFileName(n)) {
            out[i] = Problem::InvalidName;
            continue;
        }
        const QString target = folders.value(i) + QLatin1Char('/') + n;
        if (const auto it = first.constFind(target); it != first.cend()) {
            out[i] = Problem::Duplicate;
            out[*it] = Problem::Duplicate;
        } else {
            first.insert(target, i);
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
    const QList<Problem> each = problems(newNames, folders);
    for (int i = 0; i < each.size(); ++i) {
        if (each.at(i) != Problem::None)
            return report(each.at(i), newNames.at(i));
    }
    return oldNames == newNames ? report(Problem::NothingChanges, QString()) : Problem::None;
}

QList<QPair<QString, QString>> inOrder(const QStringList &from, const QStringList &to, const std::function<QString(const QString &, int)> &through)
{
    QList<QPair<QString, QString>> out;
    const int n = int(qMin(from.size(), to.size()));
    // Who has each name now, among those that change.
    QHash<QString, int> holder;
    for (int i = 0; i < n; ++i) {
        if (from.at(i) != to.at(i))
            holder.insert(from.at(i), i);
    }
    QStringList now = from;
    QList<bool> waiting(n, false);
    QList<bool> done(n, false);
    int passages = 0;
    for (int i = 0; i < n; ++i) {
        if (from.at(i) == to.at(i) || done.at(i))
            continue;
        // The one whose name it takes goes first, and so on: a chain as long as the list (a renumbering), so a stack of its own.
        QList<int> chain{i};
        waiting[i] = true;
        while (!chain.isEmpty()) {
            const int k = chain.constLast();
            const int other = holder.value(to.at(k), -1);
            if (other >= 0 && other != k && waiting.at(other)) {
                // They exchange their names: that one steps aside.
                const QString aside = through(from.at(other), ++passages);
                out.append({now.at(other), aside});
                now[other] = aside;
                holder.remove(from.at(other));
                continue;
            }
            if (other >= 0 && other != k) {
                chain.append(other);
                waiting[other] = true;
                continue;
            }
            out.append({now.at(k), to.at(k)});
            holder.remove(from.at(k));
            done[k] = true;
            chain.removeLast();
        }
    }
    return out;
}

} // namespace RenameLogic
