#include "Device.h"

#include <QRegularExpression>

namespace gf::connect {

    QString cleanText(const QString& text, qsizetype max) {
        QString out;
        // Four times the length is enough to find `max` characters to keep in anything but a hostile text.
        for (const char32_t c : text.left(4 * max).toUcs4()) {
            switch (QChar::category(c)) {
                case QChar::Other_Control: out += QLatin1Char(' '); break;
                case QChar::Other_Format:
                case QChar::Other_Surrogate:
                case QChar::Other_PrivateUse:
                case QChar::Other_NotAssigned: break;
                default: out += QString::fromUcs4(&c, 1);
            }
        }
        out = out.simplified();
        if (out.size() <= max)
            return out;
        out.truncate(max - 1);
        if (out.back().isHighSurrogate())
            out.chop(1);
        return out.trimmed() + QChar(0x2026);
    }

    QString cleanLines(const QString& text, qsizetype max, qsizetype lines) {
        QStringList out;
        qsizetype   left = max;
        for (const QString& line : text.left(4 * max).split(QLatin1Char('\n'))) {
            if (out.size() >= lines || left < 2)
                break;
            const QString clean = cleanText(line, left);
            if (clean.isEmpty())
                continue;
            out.append(clean);
            left -= clean.size() + 1;
        }
        return out.join(QLatin1Char('\n'));
    }

    QString kindOf(const QString& engineType) {
        static const QStringList known{QStringLiteral("phone"), QStringLiteral("tablet"), QStringLiteral("laptop"), QStringLiteral("desktop"), QStringLiteral("tv")};
        return known.contains(engineType) ? engineType : QStringLiteral("other");
    }

    QString codeOf(const QString& text) {
        static const QRegularExpression form(QRegularExpression::anchoredPattern(QStringLiteral("[0-9A-F]{8}")));
        return form.match(text).hasMatch() ? text : QString();
    }

    QJsonObject toJson(const Device& device, const QStringList& impossible) {
        static const QStringList pairing{QStringLiteral("none"), QStringLiteral("asked"), QStringLiteral("asking"), QStringLiteral("paired")};
        QJsonObject              allowedNow;
        for (const Permission& p : permissions())
            allowedNow.insert(p.id, p.kept ? device.granted.contains(p.id) : allowed(device.plugins, p));
        QStringList can = usable(device.supported);
        can.removeIf([&impossible](const QString& id) { return impossible.contains(id); });
        return {{QStringLiteral("id"), device.id},
                {QStringLiteral("name"), device.name},
                {QStringLiteral("kind"), device.kind},
                {QStringLiteral("pairing"), pairing.at(int(device.pairing))},
                {QStringLiteral("reachable"), device.reachable},
                {QStringLiteral("code"), device.code},
                {QStringLiteral("failure"), device.failure},
                {QStringLiteral("battery"), device.battery},
                {QStringLiteral("charging"), device.charging},
                {QStringLiteral("lastSeen"), device.lastSeen},
                {QStringLiteral("canRing"), device.supported.contains(QStringLiteral("kdeconnect_findmyphone"))},
                {QStringLiteral("edge"), device.edge},
                {QStringLiteral("usable"), QJsonArray::fromStringList(can)},
                {QStringLiteral("allowed"), allowedNow}};
    }

} // namespace gf::connect
