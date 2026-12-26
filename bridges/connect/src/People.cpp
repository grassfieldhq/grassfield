#include "People.h"

#include "Calls.h"
#include "Device.h"
#include "EngineConfig.h"

#include <QDir>
#include <QFile>

#include <algorithm>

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

        // What two ways to write a number have in common (Calls.h, sameNumber).
        QString endOf(const QString& number) {
            QString digits;
            for (const QChar c : number) {
                if (c >= QLatin1Char('0') && c <= QLatin1Char('9'))
                    digits += c;
            }
            return digits.right(9);
        }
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
            }
        }
        if (person.name.isEmpty())
            person.name = structured;
        return person;
    }

    People::People(const QString& dataHome) : m_dataHome(dataHome) {}

    QString People::folder(const QString& device) const {
        return isDeviceId(device) ? m_dataHome + QStringLiteral("/kpeoplevcard/kdeconnect-") + device : QString();
    }

    People::Known& People::known(const QString& device) {
        Known&         known = m_known[device];
        const QString  path  = folder(device);
        const QDateTime at   = path.isEmpty() ? QDateTime() : QFileInfo(path).lastModified();
        if (at == known.read)
            return known;
        known = {};
        known.read = at;
        const QFileInfoList files = QDir(path).entryInfoList({QStringLiteral("*.vcf"), QStringLiteral("*.vcard")}, QDir::Files | QDir::NoSymLinks);
        for (const QFileInfo& info : files.first(std::min<qsizetype>(files.size(), kMaxPeople))) {
            QFile file(info.filePath());
            if (info.size() > kMaxCard || !file.open(QIODevice::ReadOnly))
                continue;
            Person person = personOf(file.readAll());
            if (person.name.isEmpty() || person.numbers.isEmpty())
                continue;
            for (const QString& number : person.numbers) {
                if (const QString end = endOf(number); !end.isEmpty() && !known.names.contains(end))
                    known.names.insert(end, person.name);
            }
            known.people.append(std::move(person));
        }
        std::sort(known.people.begin(), known.people.end(), [](const Person& a, const Person& b) { return QString::localeAwareCompare(a.name, b.name) < 0; });
        return known;
    }

    const QList<Person>& People::of(const QString& device) { return known(device).people; }

    QString People::nameOf(const QString& device, const QString& number) { return known(device).names.value(endOf(number)); }

    void People::forget(const QString& device) {
        m_known.remove(device);
        if (const QString path = folder(device); !path.isEmpty())
            QDir(path).removeRecursively();
    }

} // namespace gf::connect
