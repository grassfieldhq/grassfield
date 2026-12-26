#include "Activities.h"

#include <QDeadlineTimer>
#include <QJsonArray>
#include <QRandomGenerator>

#include <algorithm>

namespace gf::connect {

    namespace {
        qint64 monotonicMs() { return QDeadlineTimer::current().deadline(); }
    }

    Activities::Activities(QObject* parent) : QObject(parent) {
        m_timer.setSingleShot(true);
        connect(&m_timer, &QTimer::timeout, this, &Activities::flush);
    }

    void Activities::set(const QString& key, const Activity& activity) {
        Shown& shown = m_shown[key];
        if (shown.id.isEmpty())
            shown.id = QString::number(QRandomGenerator::system()->generate64(), 16).rightJustified(16, QLatin1Char('0'));
        shown.wanted = activity;
        flush();
    }

    // The last state goes before the end: the shell tells a transfer that was complete from one that stopped (ADR-0074).
    void Activities::end(const QString& key) {
        const auto found = m_shown.find(key);
        if (found == m_shown.end())
            return;
        if (found->told && found->sent != found->wanted)
            tell(*found);
        if (found->told)
            emit message({{QStringLiteral("type"), QStringLiteral("ongoing-end")}, {QStringLiteral("id"), found->id}});
        m_shown.erase(found);
    }

    void Activities::replay() {
        for (Shown& shown : m_shown)
            tell(shown);
    }

    QString Activities::keyOf(const QString& id) const {
        for (auto it = m_shown.cbegin(); it != m_shown.cend(); ++it) {
            if (it->id == id)
                return it.key();
        }
        return {};
    }

    void Activities::tell(Shown& shown) {
        QJsonArray actions;
        for (const Activity::Button& button : shown.wanted.actions)
            actions.append(QJsonObject{{QStringLiteral("id"), button.id}, {QStringLiteral("label"), button.label}});
        QJsonObject line{{QStringLiteral("type"), QStringLiteral("ongoing")}, {QStringLiteral("id"), shown.id},
                         {QStringLiteral("app"), QStringLiteral("org.grassfield.Connect")}, {QStringLiteral("kind"), shown.wanted.kind},
                         {QStringLiteral("title"), shown.wanted.title}, {QStringLiteral("subtitle"), shown.wanted.subtitle}, {QStringLiteral("actions"), actions}};
        if (shown.wanted.progress)
            line.insert(QStringLiteral("progress"), std::clamp(*shown.wanted.progress, 0.0, 1.0));
        if (shown.wanted.started > 0)
            line.insert(QStringLiteral("started"), shown.wanted.started);
        if (!shown.wanted.phase.isEmpty()) {
            line.insert(QStringLiteral("phase"), shown.wanted.phase);
            line.insert(QStringLiteral("here"), shown.wanted.here);
            line.insert(QStringLiteral("phone"), shown.wanted.address);
        }
        shown.sent = shown.wanted;
        shown.told = true;
        shown.at   = monotonicMs();
        emit message(line);
    }

    void Activities::flush() {
        const qint64 now  = monotonicMs();
        qint64       wait = -1;
        for (Shown& shown : m_shown) {
            if (shown.told && shown.sent == shown.wanted)
                continue;
            const qint64 left = shown.told && shown.sent.phase == shown.wanted.phase && shown.sent.here == shown.wanted.here ? shown.at + kIntervalMs - now : 0;
            if (left <= 0)
                tell(shown);
            else
                wait = wait < 0 ? left : std::min(wait, left);
        }
        if (wait >= 0 && !m_timer.isActive())
            m_timer.start(int(wait));
    }

} // namespace gf::connect
