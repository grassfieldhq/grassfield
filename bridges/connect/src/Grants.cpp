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
                if (known && known->whileUnlocked && !list.contains(known->id))
                    list.append(known->id);
            }
            if (isDeviceId(it.key()) && !list.isEmpty())
                m_granted.insert(it.key(), list);
        }
        static const QRegularExpression address(QRegularExpression::anchoredPattern(QStringLiteral("([0-9A-F]{2}:){5}[0-9A-F]{2}")));
        for (const QJsonValue& value : root.value(QStringLiteral("withoutCalls")).toArray()) {
            if (address.match(value.toString()).hasMatch() && calls(value.toString()) && m_withoutCalls.size() < kMaxWithoutCalls)
                m_withoutCalls.append(value.toString());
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
        return save(next, m_withoutCalls);
    }

    bool Grants::setCalls(const QString& address, bool on) {
        QStringList next = m_withoutCalls;
        next.removeAll(address);
        if (!on) {
            next.append(address);
            if (next.size() > kMaxWithoutCalls)
                next.removeFirst();
        }
        return save(m_granted, next);
    }

    bool Grants::forget(const QString& device) {
        QMap<QString, QStringList> next = m_granted;
        next.remove(device);
        return save(next, m_withoutCalls);
    }

    bool Grants::save(const QMap<QString, QStringList>& granted, const QStringList& withoutCalls) {
        if (granted == m_granted && withoutCalls == m_withoutCalls)
            return true;
        QJsonObject devices;
        for (auto it = granted.cbegin(); it != granted.cend(); ++it)
            devices.insert(it.key(), QJsonArray::fromStringList(it.value()));
        QDir().mkpath(QFileInfo(m_path).path());
        QSaveFile file(m_path);
        if (!file.open(QIODevice::WriteOnly) || !file.setPermissions(QFile::ReadOwner | QFile::WriteOwner))
            return false;
        file.write(QJsonDocument(QJsonObject{{QStringLiteral("version"), 1}, {QStringLiteral("granted"), devices}, {QStringLiteral("withoutCalls"), QJsonArray::fromStringList(withoutCalls)}}).toJson());
        if (!file.commit())
            return false;
        m_granted      = granted;
        m_withoutCalls = withoutCalls;
        return true;
    }

} // namespace gf::connect
