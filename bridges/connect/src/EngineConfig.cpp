#include "EngineConfig.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QRegularExpression>
#include <QSettings>

namespace gf::connect {

    namespace {
        const QString kEnabled = QStringLiteral("Enabled");
        // Qt::Edge, as the engine writes it.
        const QMap<QString, int> kEdges{{QStringLiteral("above"), Qt::TopEdge}, {QStringLiteral("left"), Qt::LeftEdge}, {QStringLiteral("right"), Qt::RightEdge}, {QStringLiteral("below"), Qt::BottomEdge}};
        const QString            kPointer = QStringLiteral("/kdeconnect_shareinputdevices");
    }

    bool isDeviceId(const QString& id) {
        static const QRegularExpression form(QRegularExpression::anchoredPattern(QStringLiteral("[A-Za-z0-9_-]{32,38}")));
        return form.match(id).hasMatch();
    }

    EngineConfig::EngineConfig(const QString& configHome, const QString& pluginDir) : m_folder(configHome + QStringLiteral("/kdeconnect")), m_pluginDir(pluginDir) {}

    QString EngineConfig::deviceFile(const QString& id) const {
        return m_folder + QLatin1Char('/') + id + QStringLiteral("/config");
    }

    QStringList EngineConfig::pairedDevices() const {
        QStringList out = QSettings(m_folder + QStringLiteral("/trusted_devices"), QSettings::IniFormat).childGroups();
        out.removeIf([](const QString& id) { return !isDeviceId(id); });
        return out;
    }

    PluginStates EngineConfig::recorded(const QString& id) const {
        PluginStates out;
        if (!isDeviceId(id))
            return out;
        // Read as text: QSettings keeps a copy per process and can miss a change made within the clock's resolution, and what this
        // returns decides whether a device may be paired.
        QFile file(deviceFile(id));
        if (!file.open(QIODevice::ReadOnly))
            return out;
        bool inside = false;
        for (const QByteArray& raw : file.readAll().split('\n')) {
            const QByteArray line = raw.trimmed();
            if (line.startsWith('[')) {
                inside = line == "[Plugins]";
                continue;
            }
            const qsizetype equals = line.indexOf('=');
            const QString   key    = QString::fromLatin1(line.left(equals).trimmed());
            if (inside && equals > 0 && key.endsWith(kEnabled))
                out.insert(key.chopped(kEnabled.size()), line.mid(equals + 1).trimmed() == "true");
        }
        return out;
    }

    QStringList EngineConfig::installedPlugins() const {
        QStringList out;
        for (const QFileInfo& file : QDir(m_pluginDir).entryInfoList({QStringLiteral("kdeconnect_*.so")}, QDir::Files))
            out.append(file.completeBaseName());
        return out;
    }

    bool EngineConfig::applyPolicy(const QString& id) const {
        if (!isDeviceId(id) || !QDir().mkpath(m_folder + QLatin1Char('/') + id))
            return false;
        const PluginStates before = recorded(id);
        const PluginStates after  = policyFor(before, installedPlugins());
        if (before == after)
            return true;
        QSettings file(deviceFile(id), QSettings::IniFormat);
        file.beginGroup(QStringLiteral("Plugins"));
        for (auto it = after.cbegin(); it != after.cend(); ++it)
            file.setValue(it.key() + kEnabled, it.value());
        file.endGroup();
        file.sync();
        return file.status() == QSettings::NoError;
    }

    bool EngineConfig::quietClipboard(const QString& id) const {
        const QString folder = m_folder + QLatin1Char('/') + id + QStringLiteral("/kdeconnect_clipboard");
        if (!isDeviceId(id) || !QDir().mkpath(folder))
            return false;
        QSettings file(folder + QStringLiteral("/config"), QSettings::IniFormat);
        file.setValue(QStringLiteral("autoShare"), false);
        file.setValue(QStringLiteral("sendPassword"), false);
        file.sync();
        return file.status() == QSettings::NoError;
    }

    QString EngineConfig::pointerEdge(const QString& id) const {
        if (!isDeviceId(id))
            return {};
        return kEdges.key(QSettings(m_folder + QLatin1Char('/') + id + kPointer + QStringLiteral("/config"), QSettings::IniFormat).value(QStringLiteral("edge")).toInt());
    }

    bool EngineConfig::setPointerEdge(const QString& id, const QString& edge) const {
        const QString folder = m_folder + QLatin1Char('/') + id + kPointer;
        if (!isDeviceId(id) || !kEdges.contains(edge) || !QDir().mkpath(folder))
            return false;
        QSettings file(folder + QStringLiteral("/config"), QSettings::IniFormat);
        file.setValue(QStringLiteral("edge"), kEdges.value(edge));
        file.sync();
        return file.status() == QSettings::NoError;
    }

} // namespace gf::connect
