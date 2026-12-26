#include "People.h"

#include "Calls.h"
#include "Device.h"
#include "EngineConfig.h"

#include <QDir>
#include <QFile>
#include <QRegularExpression>

#include <algorithm>
#include <numeric>
#include <utility>

namespace gf::connect {

    namespace {
        constexpr int kNameLength = 80;

        // The lines of a card, joined again where they were folded (RFC 6350 3.2, and the soft breaks of quoted-printable).
        QList<QByteArray> linesOf(const QByteArray& card) {
            QList<QByteArray> out;
            bool              soft = false;
            for (QByteArray line : card.split('\n')) {
                if (line.endsWith('\r'))
                    line.chop(1);
                if (soft && !out.isEmpty())
                    out.last() += line;
                else if ((line.startsWith(' ') || line.startsWith('\t')) && !out.isEmpty())
                    out.last() += line.mid(1);
                else
                    out.append(line);
                soft = out.last().endsWith('=') && out.last().toUpper().contains("QUOTED-PRINTABLE");
                if (soft)
                    out.last().chop(1);
            }
            return out;
        }

        QString valueOf(const QByteArray& parameters, const QByteArray& value) {
            QByteArray bytes = value;
            if (parameters.toUpper().contains("QUOTED-PRINTABLE"))
                bytes = QByteArray::fromPercentEncoding(QByteArray(value).replace('%', "=25").replace('=', '%'));
            QString text = QString::fromUtf8(bytes);
            return text.replace(QLatin1String("\\,"), QLatin1String(",")).replace(QLatin1String("\\;"), QLatin1String(";")).replace(QLatin1String("\\n"), QLatin1String(" "));
        }
    }

    // For a number, its last nine digits (Calls.h, sameNumber).
    QString sameAs(const QString& address) {
        // A phone writes them with spaces, hyphens and signs of its own.
        static const QRegularExpression between(QStringLiteral("[\\s\\p{Z}\\p{Pd}+*#().,/]"));
        QString                         digits = address;
        digits.remove(between);
        const bool number = !digits.isEmpty() && std::all_of(digits.cbegin(), digits.cend(), [](QChar c) { return c >= QLatin1Char('0') && c <= QLatin1Char('9'); });
        return number ? digits.right(9) : address.trimmed().toCaseFolded();
    }

    Person personOf(const QByteArray& card) {
        Person  person;
        QString structured;
        for (const QByteArray& line : linesOf(card)) {
            const qsizetype colon = line.indexOf(':');
            if (colon <= 0)
                continue;
            const QByteArray left       = line.left(colon);
            const qsizetype  semicolon  = left.indexOf(';');
            const QByteArray parameters = semicolon < 0 ? QByteArray() : left.mid(semicolon);
            // "item1.TEL" is a TEL of a group.
            const QByteArray property = left.left(semicolon < 0 ? left.size() : semicolon).split('.').last().toUpper();
            if (property == "FN" && person.name.isEmpty()) {
                person.name = cleanText(valueOf(parameters, line.mid(colon + 1)), kNameLength);
            } else if (property == "N" && structured.isEmpty()) {
                const QStringList parts = valueOf(parameters, line.mid(colon + 1)).split(QLatin1Char(';'));
                structured              = cleanText(parts.value(1) + QLatin1Char(' ') + parts.value(0), kNameLength);
            } else if (property == "TEL" && person.numbers.size() < People::kMaxNumbers) {
                QString number = cleanText(valueOf(parameters, line.mid(colon + 1)), 40);
                if (number.startsWith(QLatin1String("tel:"), Qt::CaseInsensitive))
                    number = number.mid(4);
                if (!number.isEmpty() && !person.numbers.contains(number))
                    person.numbers.append(number);
            } else if (property == "EMAIL" && person.emails.size() < People::kMaxNumbers) {
                const QString email = cleanText(valueOf(parameters, line.mid(colon + 1)), 254);
                if (email.contains(QLatin1Char('@')) && !person.emails.contains(email))
                    person.emails.append(email);
            } else if (property == "NICKNAME" && person.nickname.isEmpty()) {
                person.nickname = cleanText(valueOf(parameters, line.mid(colon + 1)), kNameLength);
            }
        }
        if (person.name.isEmpty())
            person.name = structured;
        return person;
    }

    void Contacts::add(Person person) {
        if (person.name.isEmpty() || (person.numbers.isEmpty() && person.emails.isEmpty()) || m_people.size() >= People::kMaxPeople)
            return;
        for (const QString& address : person.numbers + person.emails) {
            if (const QString same = sameAs(address); !same.isEmpty() && !m_whose.contains(same))
                m_whose.insert(same, m_people.size());
        }
        m_people.append(std::move(person));
    }

    void Contacts::sort() {
        QList<qsizetype> order(m_people.size());
        std::iota(order.begin(), order.end(), 0);
        std::sort(order.begin(), order.end(), [this](qsizetype a, qsizetype b) { return QString::localeAwareCompare(m_people.at(a).name, m_people.at(b).name) < 0; });
        QList<Person>    sorted;
        QList<qsizetype> now(m_people.size());
        for (const qsizetype was : std::as_const(order)) {
            now[was] = sorted.size();
            sorted.append(m_people.at(was));
        }
        m_people = std::move(sorted);
        for (qsizetype& whose : m_whose)
            whose = now.at(whose);
    }

    const Person* Contacts::whose(const QString& address) const {
        const auto found = m_whose.constFind(sameAs(address));
        return found == m_whose.cend() ? nullptr : &m_people.at(*found);
    }

    Contacts contactsOf(const QByteArray& cards) {
        static const QByteArray kBegin = "BEGIN:VCARD", kEnd = "END:VCARD";
        Contacts                out;
        for (qsizetype at = cards.indexOf(kBegin); at >= 0;) {
            const qsizetype end = cards.indexOf(kEnd, at);
            if (end < 0)
                break;
            if (end - at <= People::kMaxCard)
                out.add(personOf(cards.mid(at, end - at)));
            at = cards.indexOf(kBegin, end);
        }
        out.sort();
        return out;
    }

    People::People(const QString& dataHome) : m_dataHome(dataHome) {}

    QString People::folder(const QString& device) const {
        return isDeviceId(device) ? m_dataHome + QStringLiteral("/kpeoplevcard/kdeconnect-") + device : QString();
    }

    const Contacts& People::known(const QString& device) {
        Known&         known = m_known[device];
        const QString  path  = folder(device);
        const QDateTime at   = path.isEmpty() ? QDateTime() : QFileInfo(path).lastModified();
        if (at == known.read)
            return known.contacts;
        known      = {};
        known.read = at;
        const QFileInfoList files = QDir(path).entryInfoList({QStringLiteral("*.vcf"), QStringLiteral("*.vcard")}, QDir::Files | QDir::NoSymLinks);
        for (const QFileInfo& info : files.first(std::min<qsizetype>(files.size(), kMaxPeople))) {
            QFile file(info.filePath());
            if (info.size() > kMaxCard || !file.open(QIODevice::ReadOnly))
                continue;
            known.contacts.add(personOf(file.readAll()));
        }
        known.contacts.sort();
        return known.contacts;
    }

    QString People::nameOf(const QString& device, const QString& number) {
        const Person* person = known(device).whose(number);
        return person ? person->name : QString();
    }

    void People::forget(const QString& device) {
        m_known.remove(device);
        if (const QString path = folder(device); !path.isEmpty())
            QDir(path).removeRecursively();
    }

} // namespace gf::connect
