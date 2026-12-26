#include "AlertProtocol.h"

#include <QRegularExpression>
#include <QtEndian>

#include <array>

namespace gf::connect::alerts {

    namespace {
        enum Command : quint8 { AskNotification = 0, AskApp = 1, Perform = 2 };
        enum Attribute : quint8 { AppId = 0, Title = 1, Subtitle = 2, Message = 3, Date = 5, Positive = 6, Negative = 7 };
        constexpr quint8  kAppName         = 0;
        constexpr quint16 kTitleBytes      = 512;
        constexpr quint16 kSubtitleBytes   = 256;
        constexpr quint16 kMessageBytes    = 4096;
        constexpr quint8  kIncomingCall    = 1;

        template <typename T> QByteArray little(T value) {
            std::array<char, sizeof(T)> bytes;
            qToLittleEndian(value, bytes.data());
            return QByteArray(bytes.data(), bytes.size());
        }
    }

    std::optional<Event> readEvent(const QByteArray& packet) {
        if (packet.size() != 8 || quint8(packet[0]) > 2)
            return std::nullopt;
        const quint8 flags = quint8(packet[1]);
        Event        event;
        event.kind     = Event::Kind(packet[0]);
        event.silent   = flags & 1;
        event.earlier  = flags & 4;
        event.positive = flags & 8;
        event.negative = flags & 16;
        event.ringing  = quint8(packet[2]) == kIncomingCall;
        event.id       = qFromLittleEndian<quint32>(packet.constData() + 4);
        return event;
    }

    bool isAppId(const QString& id) {
        static const QRegularExpression form(QRegularExpression::anchoredPattern(QStringLiteral("[A-Za-z0-9._-]{1,255}")));
        return form.match(id).hasMatch();
    }

    QByteArray Question::bytes() const {
        if (!app.isEmpty())
            return QByteArray(1, char(AskApp)) + app.toUtf8() + '\0' + char(kAppName);
        return QByteArray(1, char(AskNotification)) + little(id) + char(AppId) + char(Title) + little(kTitleBytes) + char(Subtitle) + little(kSubtitleBytes) + char(Message)
            + little(kMessageBytes) + char(Date) + char(Positive) + char(Negative);
    }

    QByteArray action(quint32 id, bool positive) { return QByteArray(1, char(Perform)) + little(id) + char(positive ? 0 : 1); }

    Answer::Answer(const Question& question) : m_app(question.app) {
        if (question.app.isEmpty()) {
            m_head   = QByteArray(1, char(AskNotification)) + little(question.id);
            m_wanted = QByteArray{}.append(char(AppId)).append(char(Title)).append(char(Subtitle)).append(char(Message)).append(char(Date)).append(char(Positive)).append(char(Negative));
        } else {
            m_head   = QByteArray(1, char(AskApp)) + question.app.toUtf8() + '\0';
            m_wanted = QByteArray(1, char(kAppName));
        }
    }

    Answer::State Answer::add(const QByteArray& packet) {
        if (packet.isEmpty() || m_bytes.size() + packet.size() > kMaxBytes)
            return State::Wrong;
        // A first piece that is not this answer's is another one's: this one can still come.
        const QByteArray now      = m_bytes + packet;
        const qsizetype  headSeen = qMin(now.size(), m_head.size());
        if (now.first(headSeen) != m_head.first(headSeen))
            return State::Wrong;
        m_bytes = now;
        // Read again from the start each time: the length of what is still to come is not known.
        qsizetype at = m_head.size();
        for (const char wanted : std::as_const(m_wanted)) {
            if (m_bytes.size() < at + 3)
                return at < m_bytes.size() && m_bytes[at] != wanted ? State::Wrong : State::Partial;
            const qsizetype length = qFromLittleEndian<quint16>(m_bytes.constData() + at + 1);
            if (m_bytes[at] != wanted || at + 3 + length > kMaxBytes)
                return State::Wrong;
            if (m_bytes.size() < at + 3 + length)
                return State::Partial;
            m_values.insert(quint8(wanted), m_bytes.sliced(at + 3, length));
            at += 3 + length;
        }
        return at == m_bytes.size() ? State::Complete : State::Wrong;
    }

    Texts Answer::texts() const {
        const auto text = [this](Attribute a) { return QString::fromUtf8(m_values.value(a)); };
        return {text(AppId), text(Title), text(Subtitle), text(Message), text(Date), text(Positive), text(Negative)};
    }

    QString Answer::appName() const { return m_app.isEmpty() ? QString() : QString::fromUtf8(m_values.value(kAppName)); }

} // namespace gf::connect::alerts
