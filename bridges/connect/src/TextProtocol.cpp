#include "TextProtocol.h"

#include "Device.h"
#include "People.h"
#include "Texts.h"

#include <QCryptographicHash>
#include <QRegularExpression>
#include <QTimeZone>
#include <QtEndian>

#include <algorithm>

namespace gf::connect::mail {

    namespace {
        constexpr int       kNameLength    = 80;
        constexpr int       kAddressLength = 254;
        constexpr int       kLines         = 400;
        constexpr qsizetype kLongEnough    = 60; // the beginning of a text says which one it is

        QString text(const QVariantMap& properties, const char* name) { return properties.value(QLatin1String(name)).toString(); }

        // "20261226T142233", which is the phone's own hour, or with its distance from the universal one ("+0100").
        QDateTime timeOf(const QString& stamp) {
            QDateTime at = QDateTime::fromString(stamp.left(15), QStringLiteral("yyyyMMdd'T'HHmmss"));
            static const QRegularExpression offset(QRegularExpression::anchoredPattern(QStringLiteral("([+-])(\\d{2}):?(\\d{2})")));
            if (const auto match = offset.match(stamp.mid(15)); at.isValid() && match.hasMatch()) {
                const int seconds = 60 * (60 * match.capturedView(2).toInt() + match.capturedView(3).toInt());
                at.setTimeZone(QTimeZone::fromSecondsAheadOfUtc(match.capturedView(1) == QLatin1String("-") ? -seconds : seconds));
            } else if (stamp.size() == 16 && stamp.endsWith(QLatin1Char('Z'))) {
                at.setTimeZone(QTimeZone::UTC);
            }
            return at;
        }

        QStringList addressesIn(const QString& list) {
            static const QRegularExpression between(QStringLiteral("[;,]"));
            QStringList                     out;
            for (QString one : list.left(4 * kAddressLength * kMaxTo).split(between, Qt::SkipEmptyParts)) {
                one = cleanText(one, kAddressLength);
                for (const char* scheme : {"tel:", "mailto:"}) {
                    if (one.startsWith(QLatin1String(scheme), Qt::CaseInsensitive))
                        one = one.mid(int(qstrlen(scheme)));
                }
                const bool there = std::any_of(out.cbegin(), out.cend(), [&one](const QString& o) { return o == one || (!sameAs(o).isEmpty() && sameAs(o) == sameAs(one)); });
                if (!one.isEmpty() && !there && out.size() < kMaxTo)
                    out.append(one);
            }
            return out;
        }

        QStringList wordsOf(const QString& name) {
            static const QRegularExpression between(QStringLiteral("[^\\p{L}\\p{N}]+"));
            return name.toCaseFolded().split(between, Qt::SkipEmptyParts);
        }
    }

    std::optional<Entry> entryOf(const QString& path, const QVariantMap& properties, bool sent) {
        static const QRegularExpression own(QStringLiteral("/message(\\d{1,20})$"));
        static const QStringList        kinds{QStringLiteral("sms-gsm"), QStringLiteral("sms-cdma"), QStringLiteral("mms"), QStringLiteral("im")};
        const auto                      number = own.match(path);
        if (!number.hasMatch() || !kinds.contains(text(properties, "Type").toLower()))
            return {};
        Entry entry;
        entry.path      = path;
        entry.number    = qint64(number.captured(1).toULongLong() & 0x7fffffffffffffffULL);
        entry.sent      = sent;
        entry.name      = cleanText(text(properties, sent ? "Recipient" : "Sender"), kNameLength);
        entry.addresses = addressesIn(text(properties, sent ? "RecipientAddress" : "SenderAddress"));
        if (entry.addresses.isEmpty() && !entry.name.isEmpty())
            entry.addresses.append(entry.name);
        QString body = text(properties, "Subject");
        // Where a picture is in a text.
        const QChar object(0xfffc);
        entry.file = body.contains(object) || properties.value(QStringLiteral("AttachmentSize")).toULongLong() > 0;
        entry.cut  = body.size() >= kListed - 5 || body.toUtf8().size() >= kListed - 5;
        entry.text = cleanLines(body.remove(object), kMaxText, kLines);
        entry.read = sent || properties.value(QStringLiteral("Read"), true).toBool();
        entry.date = timeOf(text(properties, "Timestamp")).toMSecsSinceEpoch();
        // One with nothing to read has something else to it.
        entry.file = entry.file || entry.text.isEmpty();
        if (entry.addresses.isEmpty() || entry.date <= 0)
            return {};
        return entry;
    }

    QString writtenTo(const QString& address) {
        static const QRegularExpression email(QRegularExpression::anchoredPattern(QStringLiteral("[A-Za-z0-9._%+'-]{1,64}@[A-Za-z0-9-]{1,63}(\\.[A-Za-z0-9-]{1,63}){1,8}")));
        return email.match(address).hasMatch() ? address : writable(address);
    }

    QByteArray letterTo(const QString& to, const QString& text) {
        const QString address = writtenTo(to);
        if (address.isEmpty() || text.trimmed().isEmpty() || text.size() > kMaxText)
            return {};
        QStringList lines = QString(text).replace(QLatin1String("\r\n"), QLatin1String("\n")).replace(QLatin1Char('\r'), QLatin1Char('\n')).split(QLatin1Char('\n'));
        // A line that would end the letter is marked, as the profile asks.
        static const QRegularExpression ends(QStringLiteral("^/*END:MSG"));
        for (QString& line : lines) {
            if (ends.match(line).hasMatch())
                line.prepend(QLatin1Char('/'));
        }
        const QByteArray body = lines.join(QStringLiteral("\r\n")).toUtf8();
        const QByteArray at   = (address.contains(QLatin1Char('@')) ? "EMAIL:" : "TEL:") + address.toUtf8();
        const auto       card = [](const QByteArray& line) { return QByteArray("BEGIN:VCARD\r\nVERSION:2.1\r\nN:\r\n") + line + "\r\nEND:VCARD\r\n"; };
        const QByteArray message = "BEGIN:MSG\r\n" + body + "\r\nEND:MSG\r\n";
        return "BEGIN:BMSG\r\nVERSION:1.0\r\nSTATUS:UNREAD\r\nTYPE:SMS_GSM\r\nFOLDER:telecom/msg/outbox\r\n" + card("TEL:") + "BEGIN:BENV\r\n" + card(at)
            + "BEGIN:BBODY\r\nCHARSET:UTF-8\r\nLENGTH:" + QByteArray::number(message.size()) + "\r\n" + message + "END:BBODY\r\nEND:BENV\r\nEND:BMSG\r\n";
    }

    std::optional<QString> textIn(const QByteArray& letter) {
        if (letter.size() > kMaxBytes || !letter.startsWith("BEGIN:BMSG"))
            return {};
        QStringList lines;
        bool        body = false, message = false, any = false;
        for (QByteArray line : letter.split('\n')) {
            if (line.endsWith('\r'))
                line.chop(1);
            if (!message) {
                if (line == "BEGIN:BBODY")
                    body = true;
                else if (line == "END:BBODY" && any)
                    break;
                else if (body && line == "BEGIN:MSG")
                    message = any = true;
                continue;
            }
            if (line == "END:MSG") {
                message = false;
                continue;
            }
            static const QRegularExpression marked(QStringLiteral("^/+END:MSG"));
            QString                         words = QString::fromUtf8(line);
            if (marked.match(words).hasMatch())
                words.remove(0, 1);
            lines.append(words);
        }
        if (!any || message)
            return {};
        return cleanLines(lines.join(QLatin1Char('\n')).remove(QChar(0xfffc)), kMaxText, kLines);
    }

    qint64 threadOf(const QStringList& addresses) {
        QStringList keys;
        for (const QString& address : addresses)
            keys.append(sameAs(address).isEmpty() ? address.toCaseFolded() : sameAs(address));
        keys.sort();
        const QByteArray hash = QCryptographicHash::hash(keys.join(QLatin1Char('\n')).toUtf8(), QCryptographicHash::Sha256);
        return qFromLittleEndian<qint64>(hash.constData()) & 0x3fffffffffffffffLL;
    }

    bool isThat(const Entry& entry, const Heard& heard, const QStringList& names) {
        if (entry.sent || entry.addresses.size() != 1 || !heard.date.isValid() || std::abs(heard.date.toMSecsSinceEpoch() - entry.date) > 1000LL * kSameSeconds)
            return false;
        QString said = cleanText(heard.text, kMaxText), whole = cleanText(entry.text, kMaxText);
        while (said.endsWith(QChar(0x2026)) || said.endsWith(QChar(0xfffd)))
            said.chop(1);
        said = said.trimmed();
        const qsizetype common = std::min(said.size(), whole.size());
        if (common == 0 || (said != whole && (common < kLongEnough || said.left(common) != whole.left(common))))
            return false;
        // Two people can write the same word in the same minute: the name has to agree too. A phone can show a first name alone.
        const QString address = entry.addresses.first();
        if (heard.title.compare(address, Qt::CaseInsensitive) == 0 || (!sameAs(address).isEmpty() && writtenTo(heard.title) != QString() && sameAs(heard.title) == sameAs(address)))
            return true;
        const QStringList shown = wordsOf(heard.title);
        return !shown.isEmpty() && std::any_of(names.cbegin(), names.cend(), [&shown](const QString& name) {
            const QStringList known = wordsOf(name);
            return std::all_of(shown.cbegin(), shown.cend(), [&known](const QString& word) { return known.contains(word); });
        });
    }

} // namespace gf::connect::mail
