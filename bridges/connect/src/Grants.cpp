#include "Grants.h"

#include "EngineConfig.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSaveFile>

namespace gf::connect {

    namespace {
        constexpr qint64 kMaxBytes = 64 * 1024;
    }

    // A file that is not ours grants nothing.
    Grants::Grants(const QString& configHome) : m_path(configHome + QStringLiteral("/grassfield/connect.json")) {
        QFile file(m_path);
        if (!file.open(QIODevice::ReadOnly) || file.size() > kMaxBytes)
            return;
        const QJsonObject root = QJsonDocument::fromJson(file.readAll()).object();
        if (root.value(QStringLiteral("version")).toInt() != 1)
            return;
        const QJsonObject granted = root.value(QStringLiteral("granted")).toObject();
        for (auto it = granted.begin(); it != granted.end(); ++it) {
            const Permission* known = nullptr;
            QStringList       list;
            for (const QJsonValue& value : it.value().toArray()) {
                known = permission(value.toString());
                if (known && known->kept && !list.contains(known->id))
                    list.append(known->id);
            }
            if (isDeviceId(it.key()) && !list.isEmpty())
                m_now.granted.insert(it.key(), list);
        }
        static const QRegularExpression address(QRegularExpression::anchoredPattern(QStringLiteral("([0-9A-F]{2}:){5}[0-9A-F]{2}")));
        for (const auto& [key, list] : {std::pair(QStringLiteral("withoutCalls"), &m_now.withoutCalls), std::pair(QStringLiteral("alerts"), &m_now.alerts), std::pair(QStringLiteral("texts"), &m_now.texts)}) {
            for (const QJsonValue& value : root.value(key).toArray()) {
                if (address.match(value.toString()).hasMatch() && !list->contains(value.toString()) && list->size() < kMaxPhones)
                    list->append(value.toString());
            }
        }
    }

    bool Grants::set(const QString& device, const QString& permission, bool on) {
        Said         next = m_now;
        QStringList& list = next.granted[device];
        list.removeAll(permission);
        if (on)
            list.append(permission);
        if (list.isEmpty())
            next.granted.remove(device);
        return save(next);
    }

    static void put(QStringList& phones, const QString& address, bool in) {
        phones.removeAll(address);
        if (in)
            phones.append(address);
        if (phones.size() > Grants::kMaxPhones)
            phones.removeFirst();
    }

    bool Grants::setCalls(const QString& address, bool on) {
        Said next = m_now;
        put(next.withoutCalls, address, !on);
        return save(next);
    }

    bool Grants::setAlerts(const QString& address, bool on) {
        Said next = m_now;
        put(next.alerts, address, on);
        return save(next);
    }

    bool Grants::setTexts(const QString& address, bool on) {
        Said next = m_now;
        put(next.texts, address, on);
        return save(next);
    }

    bool Grants::forget(const QString& device) {
        Said next = m_now;
        next.granted.remove(device);
        return save(next);
    }

    bool Grants::save(const Said& next) {
        if (next == m_now)
            return true;
        QJsonObject devices;
        for (auto it = next.granted.cbegin(); it != next.granted.cend(); ++it)
            devices.insert(it.key(), QJsonArray::fromStringList(it.value()));
        QDir().mkpath(QFileInfo(m_path).path());
        QSaveFile file(m_path);
        if (!file.open(QIODevice::WriteOnly) || !file.setPermissions(QFile::ReadOwner | QFile::WriteOwner))
            return false;
        file.write(QJsonDocument(QJsonObject{{QStringLiteral("version"), 1},
                                             {QStringLiteral("granted"), devices},
                                             {QStringLiteral("withoutCalls"), QJsonArray::fromStringList(next.withoutCalls)},
                                             {QStringLiteral("alerts"), QJsonArray::fromStringList(next.alerts)},
                                             {QStringLiteral("texts"), QJsonArray::fromStringList(next.texts)}})
                       .toJson());
        if (!file.commit())
            return false;
        m_now = next;
        return true;
    }

} // namespace gf::connect
