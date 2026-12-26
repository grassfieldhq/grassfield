// How a time of day is written in the Grassfield apps: the region's own format, in 24 hours or in 12 with AM/PM when Settings > Date & Time
// says so (menubar.clockHours of grassfield.json: "24", "12", else "auto"), as in the shell. The C++ side of
// ui/Grassfield/Ui/ClockHours.js, held to the same vectors (tests/fixtures/clock-hours-vectors.json).
#pragma once

#include <QDateTime>
#include <QJsonObject>
#include <QLocale>
#include <QRegularExpression>
#include <QString>
#include <QStringList>

namespace grassfield::apps {

// The setting of this process, read by the app where it reads its appearance (GUI thread).
inline QString &clockHours()
{
    static QString hours = QStringLiteral("auto");
    return hours;
}

// Reads it from grassfield.json's root: true when it changed (the app then writes its dates again).
inline bool readClockHours(const QJsonObject &root)
{
    QString hours = root.value(QStringLiteral("menubar")).toObject().value(QStringLiteral("clockHours")).toString();
    if (hours != QLatin1String("24") && hours != QLatin1String("12"))
        hours = QStringLiteral("auto");
    if (hours == clockHours())
        return false;
    clockHours() = hours;
    return true;
}

// `pattern`: a Qt time or date and time pattern; text in quotes is left as it is.
inline QString clockPattern(const QString &pattern, const QString &hours)
{
    if (hours != QLatin1String("24") && hours != QLatin1String("12"))
        return pattern;
    static const QRegularExpression hourRun(QStringLiteral("[hH]+"));
    static const QRegularExpression longHours(QStringLiteral("H+"));
    static const QRegularExpression markBefore(QStringLiteral("(?:AP|Ap|aP|ap|A|a)\\s*(?=H)"), QRegularExpression::UseUnicodePropertiesOption);
    static const QRegularExpression markAfter(QStringLiteral("\\s*(?:AP|Ap|aP|ap|A|a)"), QRegularExpression::UseUnicodePropertiesOption);
    static const QRegularExpression minutes(QStringLiteral("(m+(?:[:.]s+(?:[.,]z+)?)?)"));
    const auto replaceFirst = [](QString &text, const QRegularExpression &what, const QString &with) {
        const QRegularExpressionMatch match = what.match(text);
        if (match.hasMatch())
            text.replace(match.capturedStart(), match.capturedLength(), with == QLatin1String("+AP") ? match.captured(1) + QStringLiteral(" AP") : with);
    };
    // Even parts are outside the quotes.
    QStringList parts = pattern.split(QLatin1Char('\''));
    bool marked = false;
    for (qsizetype i = 0; i < parts.size(); i += 2)
        marked = marked || parts.at(i).contains(QLatin1Char('a'), Qt::CaseInsensitive);
    bool done = false;
    for (qsizetype i = 0; i < parts.size(); i += 2) {
        QString &part = parts[i];
        if (hours == QLatin1String("24")) {
            part.replace(hourRun, QStringLiteral("HH"));
            replaceFirst(part, markBefore, QString());
            replaceFirst(part, markAfter, QString());
        } else {
            part.replace(longHours, QStringLiteral("h"));
            if (!marked && !done && part.contains(QLatin1Char('m')) && part.contains(QLatin1Char('h'))) {
                replaceFirst(part, minutes, QStringLiteral("+AP"));
                done = true;
            }
        }
    }
    return parts.join(QLatin1Char('\''));
}

inline QString shortTime(const QTime &time, const QLocale &locale = QLocale())
{
    return locale.toString(time, clockPattern(locale.timeFormat(QLocale::ShortFormat), clockHours()));
}

inline QString shortDateTime(const QDateTime &when, const QLocale &locale = QLocale())
{
    return locale.toString(when, clockPattern(locale.dateTimeFormat(QLocale::ShortFormat), clockHours()));
}

} // namespace grassfield::apps
