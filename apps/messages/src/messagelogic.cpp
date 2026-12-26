#include "messagelogic.h"

#include <QCoreApplication>
#include <QJsonArray>
#include <QJsonDocument>
#include <QRegularExpression>
#include <QTimeZone>

#include <algorithm>

namespace messages {

namespace {

// Four phones' state and a few hundred conversations: more than this is not the service's answer.
constexpr qsizetype kMaxState = 256 * 1024;
constexpr int kMaxPhones = 16;
constexpr int kMaxNames = 4;
// Messages of one person within this time read as one run: the name and the gap are said once.
constexpr qint64 kRunMs = 5 * 60 * 1000;

QString plain(const QString &text, int most)
{
    static const QRegularExpression control(QStringLiteral("[\\p{Cc}\\x{200b}\\x{200e}\\x{200f}\\x{202a}-\\x{202e}\\x{2066}-\\x{2069}]"));
    QString out = text;
    return out.replace(control, QStringLiteral(" ")).simplified().left(most);
}

bool holds(const QString &text, const QString &query)
{
    return text.contains(query, Qt::CaseInsensitive);
}

QString digits(const QString &text)
{
    QString out;
    for (const QChar c : text) {
        if (c >= QLatin1Char('0') && c <= QLatin1Char('9'))
            out += c;
    }
    return out;
}

// The digits looked for in a number: "0612" is also the start of "+33 6 12".
QString soughtDigits(const QString &query)
{
    const QString all = digits(query);
    return all.size() > 2 && all.startsWith(QLatin1Char('0')) && !all.startsWith(QLatin1String("00")) ? all.mid(1) : all;
}

QString kindOf(const QString &mime)
{
    for (const QString &kind : {QStringLiteral("image"), QStringLiteral("video"), QStringLiteral("audio")}) {
        if (mime.startsWith(kind + QLatin1Char('/')))
            return kind;
    }
    return QStringLiteral("other");
}

// The small picture the phone sends with the message; only a JPEG or a PNG is given to the decoder.
QString picture(const QString &base64)
{
    static const QRegularExpression form(QRegularExpression::anchoredPattern(QStringLiteral("[A-Za-z0-9+/=\\s]+")));
    if (base64.isEmpty() || !form.match(base64).hasMatch())
        return {};
    const QByteArray start = QByteArray::fromBase64(base64.left(16).toLatin1());
    QString type;
    if (start.startsWith("\xff\xd8\xff"))
        type = QStringLiteral("jpeg");
    else if (start.startsWith("\x89PNG"))
        type = QStringLiteral("png");
    else
        return {};
    return QStringLiteral("data:image/") + type + QStringLiteral(";base64,") + QString(base64).remove(QRegularExpression(QStringLiteral("\\s")));
}

} // namespace

QList<Phone> phonesOf(const QByteArray &state)
{
    const QJsonObject root = state.size() <= kMaxState ? QJsonDocument::fromJson(state).object() : QJsonObject();
    QList<Phone> out;
    if (root.value(QLatin1String("version")).toInt() != 1)
        return out;
    const QJsonArray devices = root.value(QLatin1String("devices")).toArray();
    for (const QJsonValue &value : devices) {
        const QJsonObject d = value.toObject();
        Phone phone;
        phone.id = d.value(QLatin1String("id")).toString();
        phone.name = plain(d.value(QLatin1String("name")).toString(), 128);
        phone.reachable = d.value(QLatin1String("reachable")).toBool();
        phone.usable = d.value(QLatin1String("usable")).toArray().contains(QStringLiteral("messages"));
        phone.allowed = d.value(QLatin1String("allowed")).toObject().value(QLatin1String("messages")).toBool();
        if (phone.id.isEmpty() || phone.name.isEmpty() || d.value(QLatin1String("pairing")).toString() != QLatin1String("paired")
            || (d.value(QLatin1String("kind")).toString() != QLatin1String("phone") && !phone.usable))
            continue;
        out.append(phone);
        if (out.size() == kMaxPhones)
            break;
    }
    const QJsonArray near = root.value(QLatin1String("alerts")).toObject().value(QLatin1String("phones")).toArray();
    for (const QJsonValue &value : near) {
        const QJsonObject d = value.toObject();
        const Phone phone{d.value(QLatin1String("address")).toString(), plain(d.value(QLatin1String("name")).toString(), 128), d.value(QLatin1String("connected")).toBool(), true,
                          d.value(QLatin1String("messages")).toBool(), true};
        if (phone.id.isEmpty() || phone.name.isEmpty())
            continue;
        // The same one with KDE Connect's app, which has no messages to give there.
        out.removeIf([&phone](const Phone &other) { return !other.bluetooth && !other.usable && other.name == phone.name; });
        if (out.size() < kMaxPhones)
            out.append(phone);
    }
    std::sort(out.begin(), out.end(), [](const Phone &a, const Phone &b) {
        if (a.reachable != b.reachable)
            return a.reachable;
        const int order = a.name.localeAwareCompare(b.name);
        return order != 0 ? order < 0 : a.id < b.id;
    });
    return out;
}

QString titleOf(const QJsonArray &people)
{
    QStringList names;
    for (const QJsonValue &value : people) {
        const QString name = plain(value.toObject().value(QLatin1String("name")).toString(), 80);
        const QString shown = name.isEmpty() ? plain(value.toObject().value(QLatin1String("number")).toString(), 80) : name;
        if (!shown.isEmpty() && !names.contains(shown))
            names.append(shown);
    }
    const int more = names.size() - kMaxNames;
    if (more > 0)
        return QCoreApplication::translate("Messages", "%1 and %n more", nullptr, more).arg(names.mid(0, kMaxNames).join(QStringLiteral(", ")));
    return names.join(QStringLiteral(", "));
}

QString shortTime(qint64 date, const QDateTime &now, const QLocale &locale)
{
    const QDateTime at = QDateTime::fromMSecsSinceEpoch(date, now.timeZone());
    const qint64 days = at.date().daysTo(now.date());
    if (days <= 0)
        return locale.toString(at.time(), QLocale::ShortFormat);
    if (days == 1)
        return QCoreApplication::translate("Messages", "Yesterday");
    if (days < 7)
        return locale.standaloneDayName(at.date().dayOfWeek(), QLocale::ShortFormat);
    return locale.toString(at.date(), QLocale::ShortFormat);
}

QString dayTitle(qint64 date, const QDateTime &now, const QLocale &locale)
{
    const QDate day = QDateTime::fromMSecsSinceEpoch(date, now.timeZone()).date();
    const qint64 days = day.daysTo(now.date());
    if (days <= 0)
        return QCoreApplication::translate("Messages", "Today");
    if (days == 1)
        return QCoreApplication::translate("Messages", "Yesterday");
    if (days < 7)
        return locale.standaloneDayName(day.dayOfWeek(), QLocale::LongFormat);
    return locale.toString(day, QLocale::LongFormat);
}

QVariantList threadRows(const QJsonObject &answer, const QString &query, const QDateTime &now, const QLocale &locale)
{
    QVariantList out;
    const QString sought = query.simplified();
    const QString number = soughtDigits(sought);
    const QJsonArray threads = answer.value(QLatin1String("threads")).toArray();
    for (const QJsonValue &value : threads) {
        const QJsonObject one = value.toObject();
        const QJsonArray people = one.value(QLatin1String("people")).toArray();
        const QString title = titleOf(people);
        QString text = plain(one.value(QLatin1String("text")).toString(), 200);
        bool found = sought.isEmpty() || holds(title, sought) || holds(text, sought);
        for (const QJsonValue &person : people)
            found = found || (number.size() >= 2 && digits(person.toObject().value(QLatin1String("number")).toString()).contains(number));
        if (!found || title.isEmpty())
            continue;
        const int files = one.value(QLatin1String("files")).toInt();
        if (text.isEmpty() && files > 0)
            text = files == 1 ? QCoreApplication::translate("Messages", "1 attachment") : QCoreApplication::translate("Messages", "%n attachments", nullptr, files);
        const QString state = one.value(QLatin1String("state")).toString();
        if (state == QLatin1String("failed"))
            text = QCoreApplication::translate("Messages", "Not sent: %1").arg(text);
        else if (state != QLatin1String("received"))
            text = QCoreApplication::translate("Messages", "You: %1").arg(text);
        // As text: a thread's number is 64 bits wide, a JavaScript number is not.
        const QString thread = QString::number(one.value(QLatin1String("thread")).toInteger());
        out.append(QVariantMap{{QStringLiteral("key"), thread},
                               {QStringLiteral("thread"), thread},
                               {QStringLiteral("title"), title},
                               {QStringLiteral("text"), text},
                               {QStringLiteral("time"), shortTime(one.value(QLatin1String("date")).toInteger(), now, locale)},
                               {QStringLiteral("read"), one.value(QLatin1String("read")).toBool(true)}});
    }
    return out;
}

QVariantList messageRows(const QJsonObject &answer, const QList<Pending> &pending, const QDateTime &now, const QLocale &locale)
{
    QVariantList out;
    QDate day;
    QString who;
    qint64 before = 0;
    const auto append = [&](QVariantMap row, qint64 date) {
        const QDateTime at = QDateTime::fromMSecsSinceEpoch(date, now.timeZone());
        const QString writer = row.value(QStringLiteral("mine")).toBool() ? QLatin1Char('\n') + row.value(QStringLiteral("to")).toString() : row.value(QStringLiteral("from")).toString();
        const bool newDay = at.date() != day;
        row.insert(QStringLiteral("time"), locale.toString(at.time(), QLocale::ShortFormat));
        row.insert(QStringLiteral("day"), newDay ? dayTitle(date, now, locale) : QString());
        row.insert(QStringLiteral("first"), newDay || writer != who || date - before > kRunMs);
        day = at.date();
        who = writer;
        before = date;
        out.prepend(row);
    };
    const QJsonArray list = answer.value(QLatin1String("messages")).toArray();
    for (const QJsonValue &value : list) {
        const QJsonObject one = value.toObject();
        QVariantList parts;
        const QJsonArray files = one.value(QLatin1String("parts")).toArray();
        for (const QJsonValue &file : files) {
            const QJsonObject f = file.toObject();
            parts.append(QVariantMap{{QStringLiteral("part"), QString::number(f.value(QLatin1String("part")).toInteger())},
                                     {QStringLiteral("file"), f.value(QLatin1String("file")).toString()},
                                     {QStringLiteral("kind"), kindOf(f.value(QLatin1String("mime")).toString())},
                                     {QStringLiteral("picture"), picture(f.value(QLatin1String("thumbnail")).toString())}});
        }
        const QString state = one.value(QLatin1String("state")).toString();
        append({{QStringLiteral("key"), QStringLiteral("m%1").arg(one.value(QLatin1String("number")).toInteger())},
                {QStringLiteral("mine"), state != QLatin1String("received")},
                {QStringLiteral("from"), plain(one.value(QLatin1String("from")).toString(), 80)},
                {QStringLiteral("to"), QString()},
                {QStringLiteral("text"), one.value(QLatin1String("text")).toString()},
                {QStringLiteral("state"), state},
                {QStringLiteral("pending"), 0},
                {QStringLiteral("parts"), parts}},
               one.value(QLatin1String("date")).toInteger());
    }
    for (const Pending &p : pending) {
        static const QStringList states{QStringLiteral("sending"), QStringLiteral("unconfirmed"), QStringLiteral("failed")};
        append({{QStringLiteral("key"), QStringLiteral("p%1").arg(p.key)},
                {QStringLiteral("mine"), true},
                {QStringLiteral("from"), QString()},
                {QStringLiteral("to"), p.thread < 0 ? p.to : QString()},
                {QStringLiteral("text"), p.text},
                {QStringLiteral("state"), states.at(int(p.state))},
                {QStringLiteral("pending"), p.key},
                {QStringLiteral("parts"), QVariantList()}},
               p.date);
    }
    return out;
}

void settle(QList<Pending> &pending, const QString &phone, qint64 thread, const QJsonArray &messages)
{
    const auto its = [&](const Pending &p, const QString &text) { return p.phone == phone && p.thread == thread && p.text.simplified() == text; };
    QStringList texts;
    for (const Pending &p : std::as_const(pending)) {
        if (its(p, p.text.simplified()) && !texts.contains(p.text.simplified()))
            texts.append(p.text.simplified());
    }
    for (const QString &text : std::as_const(texts)) {
        QList<qint64> given;
        for (const QJsonValue &value : messages) {
            const QJsonObject one = value.toObject();
            if (one.value(QLatin1String("state")).toString() != QLatin1String("received") && one.value(QLatin1String("text")).toString().simplified() == text)
                given.append(one.value(QLatin1String("date")).toInteger());
        }
        std::sort(given.begin(), given.end());
        // Those that came back before take theirs first. By their number would not do: the phone's own copy of an iPhone's message has another
        // one than the first that grassfield-connect shows.
        for (const bool before : {true, false}) {
            for (Pending &p : pending) {
                if (!its(p, text) || (p.state == Pending::State::Given) != before || !p.handed || p.state == Pending::State::Failed)
                    continue;
                const auto one = std::upper_bound(given.begin(), given.end(), p.newest);
                if (one == given.end())
                    continue;
                given.erase(one);
                p.state = Pending::State::Given;
            }
        }
        const bool all = std::all_of(pending.cbegin(), pending.cend(), [&](const Pending &p) { return !its(p, text) || p.state == Pending::State::Given; });
        if (all)
            pending.removeIf([&](const Pending &p) { return its(p, text); });
    }
}

QVariantList suggestions(const QJsonArray &people, const QString &query, int most)
{
    QVariantList out;
    const QString sought = query.simplified();
    const QString number = soughtDigits(sought);
    if (sought.isEmpty())
        return out;
    for (const QJsonValue &value : people) {
        const QString name = plain(value.toObject().value(QLatin1String("name")).toString(), 80);
        const QString at = plain(value.toObject().value(QLatin1String("number")).toString(), 254);
        const bool there = at.contains(QLatin1Char('@')) ? holds(at, sought) : number.size() >= 2 && digits(at).contains(number);
        if (out.size() < most && !at.isEmpty() && (holds(name, sought) || there))
            out.append(QVariantMap{{QStringLiteral("name"), name}, {QStringLiteral("number"), at}});
    }
    return out;
}

bool samePerson(const QString &one, const QString &other)
{
    const auto isNumber = [](const QString &text) {
        static const QRegularExpression form(QRegularExpression::anchoredPattern(QStringLiteral("[0-9\\s\\p{Z}\\p{Pd}+*#().,/]*[0-9][0-9\\s\\p{Z}\\p{Pd}+*#().,/]*")));
        return form.match(text).hasMatch();
    };
    if (!isNumber(one) || !isNumber(other))
        return !one.trimmed().isEmpty() && one.trimmed().compare(other.trimmed(), Qt::CaseInsensitive) == 0;
    // The end of both: one may have its country before it.
    return digits(one).right(8) == digits(other).right(8);
}

QString numberOf(const QJsonArray &people, const QString &typed, bool mail)
{
    const QString text = typed.simplified();
    static const QRegularExpression address(QRegularExpression::anchoredPattern(QStringLiteral("[^\\s@<>\"]+@[^\\s@<>\"]+\\.[^\\s@<>\"]+")));
    if (mail && text.size() <= 254 && address.match(text).hasMatch())
        return text;
    static const QRegularExpression form(QRegularExpression::anchoredPattern(QStringLiteral("\\+?[0-9*#][0-9*# ().\\-/]*")));
    if (form.match(text).hasMatch() && digits(text).size() >= 2 && digits(text).size() <= 20)
        return text;
    // A name typed whole, with one number.
    QStringList numbers;
    for (const QJsonValue &value : people) {
        if (value.toObject().value(QLatin1String("name")).toString().compare(text, Qt::CaseInsensitive) == 0)
            numbers.append(value.toObject().value(QLatin1String("number")).toString());
    }
    return numbers.size() == 1 ? numbers.first() : QString();
}

} // namespace messages
