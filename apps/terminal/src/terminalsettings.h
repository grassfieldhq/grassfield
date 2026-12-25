// terminal.json, the Terminal's own settings (docs/specs/terminal.md, Interfaces; ADR-0020; ADR-0078 section 10). This class is the
// file's only writer; a change made by another Terminal process or by hand is read as it comes.
#pragma once

#include <QFileSystemWatcher>
#include <QJsonObject>
#include <QObject>
#include <QStringList>
#include <QVariantMap>

namespace terminal {

class TerminalSettings : public QObject
{
    Q_OBJECT
    // Every setting by its dotted name ("text.size"), its default where the file says nothing or something that cannot be.
    Q_PROPERTY(QVariantMap values READ values NOTIFY changed)
    // The file cannot be used and is left as it is: "newer" (another version's), "unreadable" (not JSON); empty when all is well.
    Q_PROPERTY(QString problem READ problem NOTIFY changed)

public:
    explicit TerminalSettings(const QString &file, QObject *parent = nullptr);

    QVariantMap values() const { return m_values; }
    QVariant value(const QString &name) const { return m_values.value(name); }
    QString problem() const { return m_problem; }

    // Writes one setting; false when it was not (the value then stays what it was). The default is written as an absence.
    Q_INVOKABLE bool set(const QString &name, const QVariant &value);
    Q_INVOKABLE static QVariant byDefault(const QString &name);
    // {"minimum", "maximum"} of a number.
    Q_INVOKABLE static QVariantMap range(const QString &name);

signals:
    void changed();

private:
    void read();
    void watch();

    QString m_file, m_problem;
    QVariantMap m_values;
    QFileSystemWatcher m_watcher;
};

} // namespace terminal
