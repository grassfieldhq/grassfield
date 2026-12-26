#include "Shown.h"

#include "Device.h"

#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>

#include <memory>

namespace gf::connect {

    QList<ShownWindow> shownWindows(const QString& json) {
        QList<ShownWindow> out;
        for (const QJsonValue& value : QJsonDocument::fromJson(json.toUtf8()).array()) {
            const QJsonObject object = value.toObject();
            if (out.size() >= Shown::kMaxWindows)
                break;
            out.append({object.value(QStringLiteral("title")).toString().left(1000), object.value(QStringLiteral("url")).toString().left(8192),
                        object.value(QStringLiteral("page")).toInt(), object.value(QStringLiteral("key")).toBool()});
        }
        return out;
    }

    void Shown::ask(const QList<qint64>& pids, const Answer& answer) {
        struct Round {
            QHash<qint64, QList<ShownWindow>> windows;
            qsizetype                         left = 0;
        };
        const auto round = std::make_shared<Round>();
        round->left      = pids.size();
        if (pids.isEmpty())
            return answer({});
        for (const qint64 pid : pids) {
            QDBusMessage call = QDBusMessage::createMethodCall(QStringLiteral("org.grassfield.Shown.p%1").arg(pid), QStringLiteral("/org/grassfield/Shown"),
                                                               QStringLiteral("org.grassfield.Shown1"), QStringLiteral("Windows"));
            call.setAutoStartService(false);
            auto* watcher = new QDBusPendingCallWatcher(m_bus.asyncCall(call, kWaitMs), this);
            connect(watcher, &QDBusPendingCallWatcher::finished, this, [round, answer, pid](QDBusPendingCallWatcher* done) {
                done->deleteLater();
                if (!done->isError())
                    round->windows.insert(pid, shownWindows(done->reply().arguments().value(0).toString()));
                if (--round->left == 0)
                    answer(round->windows);
            });
        }
    }

} // namespace gf::connect
