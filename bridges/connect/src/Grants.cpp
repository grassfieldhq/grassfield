#include "Grants.h"

#include "EngineConfig.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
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
                if (known && known->whileUnlocked && !list.contains(known->id))
                    list.append(known->id);
            }
            if (isDeviceId(it.key()) && !list.isEmpty())
                m_granted.insert(it.key(), list);
        }
    }

    bool Grants::set(const QString& device, const QString& permission, bool on) {
        QMap<QString, QStringList> next = m_granted;
        QStringList&               list = next[device];
        list.removeAll(permission);
        if (on)
            list.append(permission);
        if (list.isEmpty())
            next.remove(device);
        return save(next);
    }

    bool Grants::forget(const QString& device) {
        QMap<QString, QStringList> next = m_granted;
        next.remove(device);
        return save(next);
    }

    bool Grants::save(const QMap<QString, QStringList>& granted) {
        if (granted == m_granted)
            return true;
        QJsonObject devices;
        for (auto it = granted.cbegin(); it != granted.cend(); ++it)
            devices.insert(it.key(), QJsonArray::fromStringList(it.value()));
        QDir().mkpath(QFileInfo(m_path).path());
        QSaveFile file(m_path);
        if (!file.open(QIODevice::WriteOnly) || !file.setPermissions(QFile::ReadOwner | QFile::WriteOwner))
            return false;
        file.write(QJsonDocument(QJsonObject{{QStringLiteral("version"), 1}, {QStringLiteral("granted"), devices}}).toJson());
        if (!file.commit())
            return false;
        m_granted = granted;
        return true;
    }

} // namespace gf::connect
