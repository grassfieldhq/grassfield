// The translations of a gettext catalogue (.mo), read whole: {the source text: its translation}. For the names of keyboard layouts,
// which xkeyboard-config translates in its own catalogue and Qt cannot read. Every offset is checked against the bytes: a file cut
// short or made wrong gives fewer names, never a read outside it. Plural and contextual entries are left out (it has none).
#pragma once

#include <QByteArray>
#include <QVariantMap>
#include <QtEndian>

namespace grassfield::settings {

inline QVariantMap readMoCatalog(const QByteArray &bytes)
{
    QVariantMap out;
    const quint64 size = quint64(bytes.size());
    if (size < 20)
        return out;
    const auto *data = reinterpret_cast<const uchar *>(bytes.constData());
    const bool little = qFromLittleEndian<quint32>(data) == 0x950412deU;
    if (!little && qFromBigEndian<quint32>(data) != 0x950412deU)
        return out;
    const auto word = [data, little](quint64 at) { return little ? qFromLittleEndian<quint32>(data + at) : qFromBigEndian<quint32>(data + at); };
    const quint64 count = word(8), sources = word(12), targets = word(16);
    if (count > size / 16 || sources + count * 8 > size || targets + count * 8 > size)
        return out;
    const auto text = [&](quint64 entry) {
        const quint64 length = word(entry), at = word(entry + 4);
        return length > size || at + length > size ? QByteArray() : bytes.mid(qsizetype(at), qsizetype(length));
    };
    for (quint64 i = 0; i < count; ++i) {
        const QByteArray source = text(sources + i * 8), target = text(targets + i * 8);
        if (!source.isEmpty() && !target.isEmpty() && !source.contains('\0') && !source.contains('\4'))
            out.insert(QString::fromUtf8(source), QString::fromUtf8(target));
    }
    return out;
}

} // namespace grassfield::settings
