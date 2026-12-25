#include "terminalsettings.h"

#include "keys.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJSValue>
#include <QJsonArray>
#include <QJsonDocument>
#include <QSaveFile>

#include <algorithm>

namespace terminal {

namespace {

constexpr int kVersion = 1;
constexpr qint64 kFileMax = 1024 * 1024;

struct Setting {
    const char *name;
    QVariant byDefault;
    double minimum = 0, maximum = 0; // of a number
    QStringList choices = {};        // of a text that is one of them
};

const QList<Setting> &table()
{
    static const QList<Setting> settings{
        {"text.family", QString()}, // empty: the session's monospaced font
        {"text.size", 0.0, 8, 40}, // 0: the design's own, as for the height of a line
        {"text.lineHeight", 0.0, 1, 2},
        {"text.ligatures", true},
        {"colors.light", QString()}, // theme files; empty: Grassfield's
        {"colors.dark", QString()},
        {"cursor.shape", QStringLiteral("block"), 0, 0, {QStringLiteral("bar"), QStringLiteral("block"), QStringLiteral("underline")}},
        {"cursor.blinks", false},
        {"history.lines", 10000, 0, 1000000},
        {"history.bringBackText", false},
        {"commands.notify", true},
        {"bell.sound", false},
        {"clipboard.readAsks", false},
        {"close.asks", true},
        {"dropDown.height", 50, 20, 100}, // of the display, in per cent
        {"dropDown.hides", false},
        {"shader.file", QString()},
        {"keys", QVariantMap()}, // what a person changed: an action's id to its keys, none for an action without any
    };
    return settings;
}

const Setting *find(const QString &name)
{
    const auto it = std::find_if(table().cbegin(), table().cend(), [&](const Setting &s) { return name == QLatin1String(s.name); });
    return it == table().cend() ? nullptr : &*it;
}

QVariantMap cleanKeys(const QVariant &value)
{
    QVariantMap out;
    const QVariantMap map = value.toMap();
    for (auto i = map.cbegin(); i != map.cend(); ++i) {
        QStringList keys;
        const QStringList given = i.value().toStringList();
        for (const QString &text : given) {
            const QString clean = Keys::clean(text);
            if (!clean.isEmpty() && !keys.contains(clean))
                keys << clean;
        }
        // Keys that cannot be read are not the same as no keys.
        if (!keys.isEmpty() || given.isEmpty())
            out.insert(i.key(), keys);
    }
    return out;
}

// The nearest value a setting can have; its default for another kind of value.
QVariant clean(const Setting &s, const QVariant &value)
{
    switch (s.byDefault.typeId()) {
    case QMetaType::Bool:
        return value.typeId() == QMetaType::Bool ? value : s.byDefault;
    case QMetaType::Int:
    case QMetaType::Double: {
        const int type = value.typeId();
        if (type != QMetaType::Int && type != QMetaType::Double && type != QMetaType::LongLong)
            return s.byDefault;
        if (value.toDouble() == s.byDefault.toDouble())
            return s.byDefault;
        const double number = std::clamp(value.toDouble(), s.minimum, s.maximum);
        return s.byDefault.typeId() == QMetaType::Int ? QVariant(qRound(number)) : QVariant(number);
    }
    case QMetaType::QString:
        if (value.typeId() != QMetaType::QString || (!s.choices.isEmpty() && !s.choices.contains(value.toString())))
            return s.byDefault;
        return value;
    default:
        return cleanKeys(value);
    }
}

QVariant inside(const QJsonObject &root, const QString &name)
{
    const QString group = name.section(QLatin1Char('.'), 0, 0), key = name.section(QLatin1Char('.'), 1);
    return (key.isEmpty() ? root.value(group) : root.value(group).toObject().value(key)).toVariant();
}

void put(QJsonObject &root, const QString &name, const QJsonValue &value) // an undefined value takes the key away
{
    const QString group = name.section(QLatin1Char('.'), 0, 0), key = name.section(QLatin1Char('.'), 1);
    if (key.isEmpty()) {
        root.insert(group, value);
        return;
    }
    QJsonObject inner = root.value(group).toObject();
    inner.insert(key, value);
    root.insert(group, inner.isEmpty() ? QJsonValue(QJsonValue::Undefined) : QJsonValue(inner));
}

// The file's object; `problem` says why there is none.
QJsonObject load(const QString &path, QString *problem)
{
    problem->clear();
    QFile file(path);
    if (!file.exists())
        return {};
    QJsonParseError error{};
    const QByteArray bytes = file.open(QIODevice::ReadOnly) ? file.read(kFileMax + 1) : QByteArray();
    const QJsonDocument document = QJsonDocument::fromJson(bytes, &error);
    if (error.error != QJsonParseError::NoError || !document.isObject() || bytes.size() > kFileMax)
        *problem = QStringLiteral("unreadable");
    else if (document.object().value(QLatin1String("version")).toInt() != kVersion)
        *problem = QStringLiteral("newer");
    return problem->isEmpty() ? document.object() : QJsonObject();
}

} // namespace

TerminalSettings::TerminalSettings(const QString &file, QObject *parent)
    : QObject(parent)
    , m_file(file)
{
    connect(&m_watcher, &QFileSystemWatcher::fileChanged, this, &TerminalSettings::read);
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, &TerminalSettings::read);
    read();
}

void TerminalSettings::watch()
{
    const QString folder = QFileInfo(m_file).absolutePath();
    if (!m_watcher.directories().contains(folder) && QFileInfo(folder).isDir())
        m_watcher.addPath(folder);
    if (!m_watcher.files().contains(m_file) && QFileInfo::exists(m_file))
        m_watcher.addPath(m_file);
}

void TerminalSettings::read()
{
    watch();
    QString problem;
    const QJsonObject root = load(m_file, &problem);
    QVariantMap values;
    for (const Setting &s : table()) {
        const QString name = QLatin1String(s.name);
        const QVariant value = inside(root, name);
        values.insert(name, value.isValid() ? clean(s, value) : s.byDefault);
    }
    if (values == m_values && problem == m_problem)
        return;
    m_values = values;
    m_problem = problem;
    emit changed();
}

bool TerminalSettings::set(const QString &name, const QVariant &value)
{
    const Setting *setting = find(name);
    if (!setting)
        return false;
    // A script's list or object comes as it is.
    const QVariant wanted = clean(*setting, value.typeId() == qMetaTypeId<QJSValue>() ? value.value<QJSValue>().toVariant() : value);
    QString problem;
    QJsonObject root = load(m_file, &problem); // again: another process may have written since
    if (!problem.isEmpty())
        return false;
    root.insert(QStringLiteral("version"), kVersion);
    put(root, name, wanted == setting->byDefault ? QJsonValue(QJsonValue::Undefined) : QJsonValue::fromVariant(wanted));
    QDir().mkpath(QFileInfo(m_file).absolutePath());
    QSaveFile file(m_file);
    const QByteArray bytes = QJsonDocument(root).toJson(QJsonDocument::Indented);
    if (!file.open(QIODevice::WriteOnly) || file.write(bytes) != bytes.size() || !file.commit())
        return false;
    read();
    return true;
}

QVariant TerminalSettings::byDefault(const QString &name)
{
    const Setting *s = find(name);
    return s ? s->byDefault : QVariant();
}

QVariantMap TerminalSettings::range(const QString &name)
{
    const Setting *s = find(name);
    return s ? QVariantMap{{QStringLiteral("minimum"), s->minimum}, {QStringLiteral("maximum"), s->maximum}} : QVariantMap();
}

} // namespace terminal
